import SwiftUI

/// Attribution strings for third-party map data shown in the Atlas.
public enum MapAttribution {
    /// gtadb.org tile credit (CC BY 4.0 data). Keep small and unobtrusive.
    public static let gtadbTileCredit = "Mapa base: gtadb.org (CC BY 4.0)"
}

/// Unobtrusive credit line, bottom corner of the Atlas.
struct MapAttributionFooter: View {
    var body: some View {
        Text(MapAttribution.gtadbTileCredit)
            .font(Typography.caption)
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(Theme.background.opacity(0.55))
            )
            .accessibilityLabel("Crédito del mapa base: gtadb.org, licencia CC BY 4.0")
    }
}
