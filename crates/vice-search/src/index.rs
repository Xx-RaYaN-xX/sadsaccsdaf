//! In-memory search index over catalog text fields.

use std::collections::{HashMap, HashSet};

use vice_core::{Category, Marker};

/// Normalize text for matching: lowercase + strip Spanish/European accents.
pub fn normalize(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        let c = match ch {
            'Á' | 'À' | 'Â' | 'Ä' => 'a',
            'É' | 'È' | 'Ê' | 'Ë' => 'e',
            'Í' | 'Ì' | 'Î' | 'Ï' => 'i',
            'Ó' | 'Ò' | 'Ô' | 'Ö' => 'o',
            'Ú' | 'Ù' | 'Û' | 'Ü' => 'u',
            'Ñ' => 'n',
            'Ç' => 'c',
            'á' | 'à' | 'â' | 'ä' => 'a',
            'é' | 'è' | 'ê' | 'ë' => 'e',
            'í' | 'ì' | 'î' | 'ï' => 'i',
            'ó' | 'ò' | 'ô' | 'ö' => 'o',
            'ú' | 'ù' | 'û' | 'ü' => 'u',
            'ñ' => 'n',
            'ç' => 'c',
            _ => ch,
        };
        out.push(c.to_ascii_lowercase());
    }
    out
}

fn tokens(text: &str) -> Vec<String> {
    normalize(text)
        .split(|c: char| !c.is_alphanumeric())
        .filter(|s| s.chars().any(|c| c.is_alphanumeric()))
        .map(|s| s.to_string())
        .collect()
}

/// One search result.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SearchHit {
    pub source_id: String,
    pub score: u32,
}

/// Token index over markers. Field weights: name > category > description.
#[derive(Debug, Default)]
pub struct SearchIndex {
    /// marker slot -> source id
    ids: Vec<String>,
    /// token -> marker slots
    token_index: HashMap<String, HashSet<usize>>,
    /// normalized name per slot (for substring fallback)
    names: Vec<String>,
}

impl SearchIndex {
    pub fn build(markers: &[Marker], categories: &[Category]) -> Self {
        let mut category_labels: HashMap<&str, String> = HashMap::new();
        for c in categories {
            category_labels.insert(
                c.source_id.as_str(),
                format!("{} {}", c.name_en, c.name_es.as_deref().unwrap_or("")),
            );
        }
        let mut index = Self {
            ids: Vec::with_capacity(markers.len()),
            token_index: HashMap::new(),
            names: Vec::with_capacity(markers.len()),
        };
        for (slot, m) in markers.iter().enumerate() {
            index.ids.push(m.source_id.clone());
            let name = format!("{} {}", m.name_en, m.name_es.as_deref().unwrap_or(""));
            index.names.push(normalize(&name));
            let desc = format!(
                "{} {}",
                m.description_en.as_deref().unwrap_or(""),
                m.description_es.as_deref().unwrap_or("")
            );
            let detail = format!(
                "{} {}",
                m.detail_en.as_deref().unwrap_or(""),
                m.detail_es.as_deref().unwrap_or("")
            );
            let cat_label = category_labels
                .get(m.category_id.as_str())
                .cloned()
                .unwrap_or_default();
            let mut weight_tokens: Vec<String> = Vec::new();
            weight_tokens.extend(tokens(&name)); // weight 8 (highest)
            weight_tokens.extend(tokens(&cat_label)); // weight 6
            weight_tokens.extend(tokens(&m.category_id)); // weight 4
            weight_tokens.extend(tokens(&desc)); // weight 2
            weight_tokens.extend(tokens(&detail)); // weight 1
            for t in weight_tokens {
                index.token_index.entry(t).or_default().insert(slot);
            }
        }
        index
    }

    pub fn len(&self) -> usize {
        self.ids.len()
    }

    pub fn is_empty(&self) -> bool {
        self.ids.is_empty()
    }

    /// AND semantics over query tokens, ranked by matched-token count.
    /// If token search is empty, falls back to substring match on names.
    pub fn search(&self, query: &str, limit: usize) -> Vec<SearchHit> {
        let q_tokens = tokens(query);
        if q_tokens.is_empty() {
            return Vec::new();
        }
        let mut sets: Vec<&HashSet<usize>> = Vec::new();
        for t in &q_tokens {
            match self.token_index.get(t) {
                Some(s) => sets.push(s),
                // Unknown token: try prefix match over index keys.
                None => {
                    let prefix_hits: HashSet<usize> = self
                        .token_index
                        .iter()
                        .filter(|(k, _)| k.starts_with(t.as_str()))
                        .flat_map(|(_, v)| v.iter().copied())
                        .collect();
                    if prefix_hits.is_empty() {
                        return self.substring_fallback(query, limit);
                    }
                    return self.ranked_from_sets(&[&prefix_hits], limit);
                }
            }
        }
        self.ranked_from_sets(sets.as_slice(), limit)
    }

    fn ranked_from_sets(&self, sets: &[&HashSet<usize>], limit: usize) -> Vec<SearchHit> {
        if sets.is_empty() {
            return Vec::new();
        }
        let mut intersection: HashSet<usize> = sets[0].clone();
        for s in &sets[1..] {
            intersection = intersection.intersection(s).copied().collect();
        }
        let mut hits: Vec<SearchHit> = intersection
            .into_iter()
            .map(|slot| SearchHit {
                source_id: self.ids[slot].clone(),
                score: sets.len() as u32,
            })
            .collect();
        hits.sort_by(|a, b| b.score.cmp(&a.score).then(a.source_id.cmp(&b.source_id)));
        hits.truncate(limit);
        hits
    }

    fn substring_fallback(&self, query: &str, limit: usize) -> Vec<SearchHit> {
        let needle = normalize(query);
        let mut hits: Vec<SearchHit> = Vec::new();
        for (slot, name) in self.names.iter().enumerate() {
            if name.contains(&needle) {
                hits.push(SearchHit {
                    source_id: self.ids[slot].clone(),
                    score: 1,
                });
                if hits.len() >= limit {
                    break;
                }
            }
        }
        hits
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalize_strips_accents_and_case() {
        assert_eq!(normalize("Peluquería y Belleza"), "peluqueria y belleza");
        assert_eq!(normalize("NIÑO Ñandú Çedro"), "nino nandu cedro");
    }

    #[test]
    fn search_is_empty_for_blank_query() {
        let index = SearchIndex::build(&[], &[]);
        assert!(index.search("   ", 10).is_empty());
        assert!(index.is_empty());
    }
}
