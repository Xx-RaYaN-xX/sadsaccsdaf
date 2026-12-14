import SwiftUI

// MARK: - CategoryBadge

/// Small badge showing a category name (ES preferred) and an SF Symbol derived
/// from the catalog group. The raw `icon` path is metadata (remote asset), so it
/// is exposed to VoiceOver rather than rendered.
public struct CategoryBadge: View {
    let nameEn: String
    let nameEs: String?
    let groupSlug: String
    var iconPath: String? = nil

    public init(nameEn: String, nameEs: String?, groupSlug: String, iconPath: String? = nil) {
        self.nameEn = nameEn
        self.nameEs = nameEs
        self.groupSlug = groupSlug
        self.iconPath = iconPath
    }

    private var group: GroupSlug { GroupSlug(raw: groupSlug) }

    public var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: group.symbolName)
                .font(Typography.caption)
                .foregroundStyle(group.mapColor)
                .accessibilityHidden(true)
            Text(CatalogNames.displayName(en: nameEn, es: nameEs))
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .background(
            Capsule(style: .continuous)
                .fill(group.mapColor.opacity(0.16))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(group.mapColor.opacity(0.28), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Categoría: \(CatalogNames.displayName(en: nameEn, es: nameEs))")
    }
}

// MARK: - ProgressPill

/// Pill for a marker's progress state.
public struct ProgressPill: View {
    let state: ProgressState
    var compact: Bool = false

    public init(state: ProgressState, compact: Bool = false) {
        self.state = state
        self.compact = compact
    }

    public var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(state.color)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            if !compact {
                Text(state.titleEs)
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textPrimary)
            }
        }
        .padding(.horizontal, compact ? Spacing.sm : Spacing.sm + 2)
        .padding(.vertical, Spacing.xs)
        .background(
            Capsule(style: .continuous)
                .fill(state.color.opacity(0.18))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Estado: \(state.titleEs)")
    }
}

// MARK: - SearchBar

/// Lightweight search field (no .searchable, so it can be reused in sheets).
public struct SearchBar: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: (() -> Void)? = nil

    public init(placeholder: String, text: Binding<String>, onSubmit: (() -> Void)? = nil) {
        self.placeholder = placeholder
        self._text = text
        self.onSubmit = onSubmit
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .font(Typography.body)
                .foregroundStyle(Theme.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit { onSubmit?() }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Borrar búsqueda")
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm + 2)
        .background(
            RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                .strokeBorder(Theme.separator, lineWidth: 1)
        )
    }
}

// MARK: - EmptyStateView

/// Honest empty state: icon + title + message, never fake content.
public struct EmptyStateView: View {
    let symbolName: String
    let title: String
    let message: String

    public init(symbolName: String, title: String, message: String) {
        self.symbolName = symbolName
        self.title = title
        self.message = message
    }

    public var body: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: symbolName)
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
            Text(title)
                .font(Typography.title)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(Typography.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xl)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xxl)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Bottom sheet styling

public enum BottomSheet {
    /// Standard detents + translucent background for POI/detail sheets.
    public static let detents: Set<PresentationDetent> = [.medium, .large]
}

public extension View {
    /// Applies VICE LIFE bottom-sheet chrome (detents, corner radius, material).
    func viceBottomSheetStyle() -> some View {
        self
            .presentationDetents(BottomSheet.detents)
            .presentationDragIndicator(.visible)
            .presentationBackground(.ultraThinMaterial)
            .presentationContentInteraction(.scrolls)
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }
}

// MARK: - Card container

public struct SurfaceCard<Content: View>: View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(Spacing.lg)
            .background(
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                    .strokeBorder(Theme.separator, lineWidth: 1)
            )
    }
}
