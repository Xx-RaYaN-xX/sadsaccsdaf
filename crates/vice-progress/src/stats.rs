//! Progress rollups for the UI (global / per category / per group).

use std::collections::BTreeMap;

use vice_core::ProgressState;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CategoryProgress {
    pub category_id: String,
    pub name_en: String,
    pub total: usize,
    pub found: usize,
    pub completed: usize,
    pub skipped: usize,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GroupProgress {
    pub group: String,
    pub total: usize,
    pub done: usize,
}

#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct ProgressRollup {
    pub total: usize,
    pub pending: usize,
    pub found: usize,
    pub completed: usize,
    pub skipped: usize,
    pub per_category: Vec<CategoryProgress>,
    pub per_group: Vec<GroupProgress>,
}

/// One input row: (category_id, category_name_en, group, state).
pub fn rollup<'a, I>(rows: I) -> ProgressRollup
where
    I: IntoIterator<Item = (&'a str, &'a str, &'a str, ProgressState)>,
{
    let mut cat: BTreeMap<String, (String, [usize; 4])> = BTreeMap::new();
    let mut grp: BTreeMap<String, [usize; 2]> = BTreeMap::new();
    let mut totals = [0usize; 4];

    for (category_id, name_en, group, state) in rows {
        let idx = match state {
            ProgressState::Pending => 0,
            ProgressState::Found => 1,
            ProgressState::Completed => 2,
            ProgressState::Skipped => 3,
        };
        totals[idx] += 1;
        let entry = cat
            .entry(category_id.to_string())
            .or_insert_with(|| (name_en.to_string(), [0; 4]));
        entry.1[idx] += 1;
        let g = grp.entry(group.to_string()).or_insert([0; 2]);
        g[0] += 1;
        if matches!(
            state,
            ProgressState::Found | ProgressState::Completed | ProgressState::Skipped
        ) {
            g[1] += 1;
        }
    }

    let total = totals.iter().sum();
    let mut out = ProgressRollup {
        total,
        pending: totals[0],
        found: totals[1],
        completed: totals[2],
        skipped: totals[3],
        per_category: Vec::new(),
        per_group: Vec::new(),
    };
    for (category_id, (name_en, c)) in cat {
        out.per_category.push(CategoryProgress {
            category_id,
            name_en,
            total: c.iter().sum(),
            found: c[1],
            completed: c[2],
            skipped: c[3],
        });
    }
    for (group, g) in grp {
        out.per_group.push(GroupProgress {
            group,
            total: g[0],
            done: g[1],
        });
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rollup_counts_states() {
        let rows = [
            (
                "flamingo",
                "Cocaine Flamingos",
                "collectibles",
                ProgressState::Found,
            ),
            (
                "flamingo",
                "Cocaine Flamingos",
                "collectibles",
                ProgressState::Pending,
            ),
            ("atm", "ATM", "robberies", ProgressState::Completed),
        ];
        let r = rollup(rows);
        assert_eq!(r.total, 3);
        assert_eq!(r.pending, 1);
        assert_eq!(r.found, 1);
        assert_eq!(r.completed, 1);
        assert_eq!(r.per_category.len(), 2);
        assert_eq!(r.per_group.len(), 2);
    }
}
