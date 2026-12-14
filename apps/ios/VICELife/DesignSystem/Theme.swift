import SwiftUI

/// Design tokens: colors, spacing, typography.
public enum Theme {
    /// Carbon black app background (#0B0D10).
    public static let background = Color(red: 11 / 255.0, green: 13 / 255.0, blue: 16 / 255.0)
    /// Anthracite surfaces (#161A1D).
    public static let surface = Color(red: 22 / 255.0, green: 26 / 255.0, blue: 29 / 255.0)
    /// Emerald accent (#10B981).
    public static let accent = Color(red: 16 / 255.0, green: 185 / 255.0, blue: 129 / 255.0)

    public static let textPrimary = Color.white
    public static let textSecondary = Color.white.opacity(0.72)
    public static let textTertiary = Color.white.opacity(0.48)
    public static let separator = Color.white.opacity(0.10)

    public static let surfaceElevated = Color.white.opacity(0.06)
}

public enum Spacing {
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 32
}

public enum Radius {
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 18
    public static let pill: CGFloat = 999
}

/// SF Pro type scale, relative to text styles so Dynamic Type works.
public enum Typography {
    public static let display = Font.system(.largeTitle, design: .default).weight(.bold)
    public static let title = Font.system(.title2, design: .default).weight(.semibold)
    public static let headline = Font.system(.headline, design: .default)
    public static let body = Font.system(.body, design: .default)
    public static let callout = Font.system(.callout, design: .default)
    public static let subheadline = Font.system(.subheadline, design: .default)
    public static let footnote = Font.system(.footnote, design: .default)
    public static let caption = Font.system(.caption, design: .default)
    public static let mono = Font.system(.footnote, design: .monospaced)
}

extension ProgressState {
    public var color: Color {
        switch self {
        case .pending: return Color.white.opacity(0.45)
        case .found: return Theme.accent
        case .completed: return Color(red: 96 / 255.0, green: 165 / 255.0, blue: 250 / 255.0)
        case .skipped: return Color(red: 251 / 255.0, green: 146 / 255.0, blue: 60 / 255.0)
        }
    }
}

extension GroupSlug {
    /// Color used to plot the group on the Atlas.
    public var mapColor: Color {
        switch self {
        case .important: return Color(red: 250 / 255.0, green: 204 / 255.0, blue: 21 / 255.0)
        case .missions: return Color(red: 248 / 255.0, green: 113 / 255.0, blue: 113 / 255.0)
        case .robberies: return Color(red: 251 / 255.0, green: 146 / 255.0, blue: 60 / 255.0)
        case .activities: return Color(red: 96 / 255.0, green: 165 / 255.0, blue: 250 / 255.0)
        case .collectibles: return Theme.accent
        case .cards: return Color(red: 192 / 255.0, green: 132 / 255.0, blue: 252 / 255.0)
        case .vehicles: return Color(red: 45 / 255.0, green: 212 / 255.0, blue: 191 / 255.0)
        case .weapons: return Color(red: 244 / 255.0, green: 114 / 255.0, blue: 182 / 255.0)
        case .style: return Color(red: 147 / 255.0, green: 197 / 255.0, blue: 253 / 255.0)
        case .foodDrink: return Color(red: 232 / 255.0, green: 121 / 255.0, blue: 249 / 255.0)
        case .localPlaces: return Color(red: 253 / 255.0, green: 224 / 255.0, blue: 71 / 255.0)
        }
    }
}
