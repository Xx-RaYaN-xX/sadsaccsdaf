import SwiftUI

/// Root shell with the five main tabs.
/// Icons are SF Symbols only (no emoji).
struct RootTabView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        TabView {
            AtlasView()
                .tabItem {
                    Label("Atlas", systemImage: "map.fill")
                }

            ExplorerView()
                .tabItem {
                    Label("Explorador", systemImage: "compass.drawing")
                }

            CollectionView()
                .tabItem {
                    Label("Colección", systemImage: "star.circle.fill")
                }

            LibraryView()
                .tabItem {
                    Label("Biblioteca", systemImage: "books.vertical.fill")
                }

            StatisticsView()
                .tabItem {
                    Label("Estadísticas", systemImage: "chart.bar.fill")
                }
        }
        .tint(Theme.accent)
        .safeAreaInset(edge: .top, spacing: 0) {
            if case .failed(let message) = app.phase {
                HStack(spacing: Spacing.sm) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(ProgressState.skipped.color)
                        .accessibilityHidden(true)
                    Text("No se pudo preparar el catálogo: \(message)")
                        .font(Typography.caption)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                }
                .padding(Spacing.sm)
                .frame(maxWidth: .infinity)
                .background(Theme.surface)
            }
        }
    }
}
