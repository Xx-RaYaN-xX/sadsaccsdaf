import Foundation

/// Display helpers: Spanish names preferred, English fallback.
/// User-facing copy is Spanish; this file only centralizes naming.
public enum CatalogNames {
    public static func displayName(en: String, es: String?) -> String {
        if let es, !es.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return es
        }
        return en
    }
}

/// Catalog group slugs as stored by the Rust core.
public enum GroupSlug: String, CaseIterable, Sendable {
    case important
    case missions
    case robberies
    case activities
    case collectibles
    case cards
    case vehicles
    case weapons
    case style
    case foodDrink = "food-drink"
    case localPlaces = "local-places"

    public init(raw: String) {
        self = GroupSlug(rawValue: raw) ?? .important
    }

    public var titleEs: String {
        switch self {
        case .important: return "Importantes"
        case .missions: return "Misiones"
        case .robberies: return "Atracos"
        case .activities: return "Actividades"
        case .collectibles: return "Coleccionables"
        case .cards: return "Cartas"
        case .vehicles: return "Vehículos"
        case .weapons: return "Armas"
        case .style: return "Estilo"
        case .foodDrink: return "Comida y bebida"
        case .localPlaces: return "Lugares locales"
        }
    }

    public var symbolName: String {
        switch self {
        case .important: return "star.fill"
        case .missions: return "flag.fill"
        case .robberies: return "bag.fill"
        case .activities: return "figure.run"
        case .collectibles: return "circle.grid.2x2.fill"
        case .cards: return "rectangle.portrait.on.rectangle.portrait.fill"
        case .vehicles: return "car.fill"
        case .weapons: return "shield.lefthalf.filled"
        case .style: return "tshirt.fill"
        case .foodDrink: return "cup.and.saucer.fill"
        case .localPlaces: return "mappin.and.ellipse"
        }
    }
}

/// Progress states as stored by the Rust core ("pending" | "found" | "completed" | "skipped").
public enum ProgressState: String, CaseIterable, Sendable {
    case pending
    case found
    case completed
    case skipped

    public init(raw: String) {
        self = ProgressState(rawValue: raw) ?? .pending
    }

    public var titleEs: String {
        switch self {
        case .pending: return "Pendiente"
        case .found: return "Encontrado"
        case .completed: return "Completado"
        case .skipped: return "Ignorado"
        }
    }
}

extension ViceError {
    /// Short Spanish message for alerts.
    public var messageEs: String {
        switch self {
        case .Io(let message):
            return "Error de almacenamiento: \(message)"
        case .Data(let message):
            return "Error de datos: \(message)"
        case .UnknownMarker(let markerId):
            return "Marcador desconocido: \(markerId)"
        }
    }
}

public enum EngineErrorMapper {
    public static func message(_ error: Error) -> String {
        if let viceError = error as? ViceError {
            return viceError.messageEs
        }
        return error.localizedDescription
    }
}
