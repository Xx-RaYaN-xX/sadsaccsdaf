import SwiftUI

/// Biblioteca tab: vehicles grouped by family, with spawn points.
/// Weapons and missions are honest "Próximamente" empty states (no fake data).
struct LibraryView: View {
    @Environment(AppState.self) private var app

    @State private var vehicles: [VehicleDto] = []
    @State private var errorMessage: String?

    private var familyNames: [String] {
        Array(Set(vehicles.map { $0.family })).sorted()
    }

    var body: some View {
        NavigationStack {
            List {
                if vehicles.isEmpty {
                    Section("Vehículos") {
                        EmptyStateView(
                            symbolName: "car",
                            title: "Sin vehículos",
                            message: errorMessage ?? "El catálogo todavía no tiene vehículos importados.")
                            .listRowBackground(Theme.background)
                    }
                } else {
                    ForEach(familyNames, id: \.self) { family in
                        Section {
                            ForEach(vehicles.filter { $0.family == family }, id: \.sourceId) { vehicle in
                                NavigationLink {
                                    VehicleDetailView(vehicle: vehicle)
                                } label: {
                                    VehicleRow(vehicle: vehicle)
                                }
                            }
                        } header: {
                            Text("Vehículos · \(family)")
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }

                Section("Armas") {
                    EmptyStateView(
                        symbolName: "shield.lefthalf.filled",
                        title: "Próximamente",
                        message: "La sección de armas se añadirá cuando el catálogo incluya esos datos.")
                        .listRowBackground(Theme.background)
                }

                Section("Misiones") {
                    EmptyStateView(
                        symbolName: "flag",
                        title: "Próximamente",
                        message: "La sección de misiones se añadirá cuando el catálogo incluya esos datos.")
                        .listRowBackground(Theme.background)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Biblioteca")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SearchToolbarButton()
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        do {
            vehicles = try await app.engine.vehicles()
            errorMessage = nil
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }
}

private struct VehicleRow: View {
    let vehicle: VehicleDto

    var body: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: "car.fill")
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(CatalogNames.displayName(en: vehicle.nameEn, es: vehicle.nameEs))
                    .font(Typography.body)
                    .foregroundStyle(Theme.textPrimary)
                Text("\(vehicle.spawnPoints.count) punto(s) de aparición")
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct VehicleDetailView: View {
    let vehicle: VehicleDto

    var body: some View {
        List {
            Section("Datos") {
                LabeledContent("Nombre") {
                    Text(CatalogNames.displayName(en: vehicle.nameEn, es: vehicle.nameEs))
                        .foregroundStyle(Theme.textSecondary)
                }
                LabeledContent("Familia") {
                    Text(vehicle.family)
                        .foregroundStyle(Theme.textSecondary)
                }
                LabeledContent("Página de origen") {
                    Text(vehicle.page)
                        .font(Typography.mono)
                        .foregroundStyle(Theme.textTertiary)
                }
            }

            Section("Puntos de aparición (\(vehicle.spawnPoints.count))") {
                if vehicle.spawnPoints.isEmpty {
                    EmptyStateView(
                        symbolName: "mappin.slash",
                        title: "Sin puntos de aparición",
                        message: "Este vehículo no tiene coordenadas registradas.")
                        .listRowBackground(Theme.background)
                } else {
                    ForEach(Array(vehicle.spawnPoints.enumerated()), id: \.offset) { index, spawn in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Punto \(index + 1)")
                                .font(Typography.footnote)
                                .foregroundStyle(Theme.textSecondary)
                            Text("x: \(Int(spawn.x)) · y: \(Int(spawn.y))")
                                .font(Typography.mono)
                                .foregroundStyle(Theme.textPrimary)
                            Text("este: \(spawn.eastDm) dm · norte: \(spawn.northDm) dm")
                                .font(Typography.mono)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(CatalogNames.displayName(en: vehicle.nameEn, es: vehicle.nameEs))
        .navigationBarTitleDisplayMode(.inline)
    }
}
