import SwiftUI

/// A panel section that opens and closes with a click anywhere on its title
/// row, not only on the arrow, and unfolds on a spring. While it's open, an
/// accessory, such as a button, can sit at the right end of the title row.
struct PanelSectionStyle: DisclosureGroupStyle {
    var accessory: AnyView?

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                titleButton(configuration)
                if configuration.isExpanded, let accessory {
                    accessory.transition(.opacity)
                }
            }
            if configuration.isExpanded {
                configuration.content
                    .transition(.unroll)
            }
        }
        .clipped()
    }

    private func titleButton(_ configuration: Configuration) -> some View {
        Button {
            withAnimation(.snappy) { configuration.isExpanded.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                    .frame(width: 10)
                configuration.label
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
    }
}

extension DisclosureGroupStyle where Self == PanelSectionStyle {
    static var panelSection: PanelSectionStyle { PanelSectionStyle() }

    static func panelSection(@ViewBuilder accessory: () -> some View) -> PanelSectionStyle {
        PanelSectionStyle(accessory: AnyView(accessory()))
    }
}

extension AnyTransition {
    /// Reveals a view from its top edge down, fading it in; it doesn't
    /// move, so it never passes over what's above it.
    static var unroll: AnyTransition {
        .modifier(active: Unroll(progress: 0), identity: Unroll(progress: 1))
    }
}

private struct Unroll: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .mask(alignment: .top) {
                Rectangle().scaleEffect(x: 1, y: progress, anchor: .top)
            }
            .opacity(progress)
    }
}

/// A setting's name on the left and its control on the right, so that the
/// controls of a section line up along its right edge.
struct PanelRow<Control: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let control: Control

    init(_ title: LocalizedStringKey, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 8)
            control
                .labelsHidden()
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Buttons in rows, of which only the first shows until a small arrow under
/// it unfolds the rest. While folded, the item in use takes the first row's
/// last place if it's in a row below, so it's always in sight.
struct FoldingGrid<ID: Hashable, Cell: View>: View {
    let ids: [ID]
    let selected: ID?
    var columns = 4
    var spacing: (horizontal: CGFloat, vertical: CGFloat) = (4, 10)
    @Binding var isExpanded: Bool
    @ViewBuilder let cell: (ID) -> Cell

    var body: some View {
        VStack(spacing: 0) {
            row(firstRow)
            if isExpanded {
                VStack(spacing: spacing.vertical) {
                    ForEach(Array(laterRows.enumerated()), id: \.offset) { _, ids in row(ids) }
                }
                .padding(.top, spacing.vertical)
                .transition(.unroll)
            }
            if ids.count > columns {
                FoldArrow(isExpanded: $isExpanded)
            }
        }
        .clipped()
    }

    private var firstRow: [ID] {
        var row = Array(ids.prefix(columns))
        if !isExpanded, let selected, ids.contains(selected), !row.contains(selected) {
            row[row.count - 1] = selected
        }
        return row
    }

    private var laterRows: [[ID]] {
        stride(from: columns, to: ids.count, by: columns).map { Array(ids[$0..<min($0 + columns, ids.count)]) }
    }

    private func row(_ ids: [ID]) -> some View {
        HStack(alignment: .top, spacing: spacing.horizontal) {
            ForEach(ids, id: \.self) { cell($0).frame(maxWidth: .infinity) }
            // Keeps a short row's buttons as wide as a full row's.
            ForEach(ids.count..<columns, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
        }
    }
}

/// A small arrow on a strip as wide as the grid, so it's easy to hit; the
/// strip shows when the pointer is over it.
private struct FoldArrow: View {
    @Binding var isExpanded: Bool
    @State private var isHovered = false

    var body: some View {
        Button {
            withAnimation(.snappy) { isExpanded.toggle() }
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .bold))
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .foregroundStyle(isHovered ? .secondary : .tertiary)
                .frame(maxWidth: .infinity, minHeight: 20)
                .background(
                    Color.primary.opacity(isHovered ? 0.07 : 0),
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
                .contentShape(Rectangle())
                .padding(.top, 2)
        }
        .buttonStyle(.plain)
        .onHover { hovering in withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering } }
        .help(isExpanded ? "Show Less" : "Show More")
    }
}
