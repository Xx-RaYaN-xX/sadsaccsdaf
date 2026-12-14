import SwiftUI

@main
struct VICELifeApp: App {
    @State private var appState: AppState?

    var body: some Scene {
        WindowGroup {
            Group {
                if let appState {
                    RootTabView()
                        .environment(appState)
                        .tint(Theme.accent)
                        .task {
                            // First launch: import the bundled gta6map dump if the DB is empty.
                            await appState.bootstrap(resourceURL: Bundle.main.resourceURL)
                        }
                } else {
                    splash
                }
            }
            .preferredColorScheme(.dark)
            .task {
                guard appState == nil else { return }
                do {
                    let engine = try await LiveEngine.open(dbPath: AppState.defaultDatabasePath())
                    appState = AppState(engine: engine)
                } catch {
                    // Fall back to the in-memory mock so the UI stays usable and honest.
                    appState = AppState(engine: MockEngine())
                }
            }
        }
    }

    private var splash: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: Spacing.lg) {
                Image(systemName: "map.fill")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text("VICE LIFE")
                    .font(Typography.display)
                    .foregroundStyle(Theme.textPrimary)
                Text("Preparando el catálogo…")
                    .font(Typography.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                ProgressView()
                    .tint(Theme.accent)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
