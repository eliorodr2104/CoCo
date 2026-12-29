import SwiftUI

/// Distributes items into balanced rows that always stretch edge-to-edge so grids never leave
/// trailing empty slots (for example, avoiding a 5+1 layout for 6 themes).
struct BalancedCardGrid<Item: Identifiable, Content: View>: View {

    let items         : [Item]
    let minColumnWidth: CGFloat
    let spacing       : CGFloat
    var defaultColumns: Int = 3

    @ViewBuilder
    let content       : (Item) -> Content

    @State
    private var availableWidth: CGFloat = 0

    var body: some View {
        let rows = balancedRows()

        VStack(
            alignment: .leading,
            spacing  : spacing
        ) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(
                    alignment: .top,
                    spacing  : spacing
                ) {
                    ForEach(row) { item in
                        content(item)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if abs(newWidth - availableWidth) > 0.5 {
                availableWidth = newWidth
            }
        }
    }

    private func balancedRows() -> [[Item]] {
        let count = items.count
        guard count > 0 else { return [] }

        let maxFitting: Int
        if availableWidth > 0 {
            maxFitting = max(1, Int(floor((availableWidth + spacing) / (minColumnWidth + spacing))))
        } else {
            maxFitting = max(1, min(count, defaultColumns))
        }

        let clampedMax = min(maxFitting, count)
        let rowCount   = Int(ceil(Double(count) / Double(clampedMax)))
        let baseSize   = count / rowCount
        let remainder  = count % rowCount

        var rows: [[Item]] = []
        rows.reserveCapacity(rowCount)
        var start = 0
        for rowIndex in 0..<rowCount {
            let size = baseSize + (rowIndex < remainder ? 1 : 0)
            rows.append(Array(items[start..<(start + size)]))
            start += size
        }
        return rows
    }
}

#Preview("BalancedCardGrid · 6 items") {
    struct PreviewItem: Identifiable {
        let id   : Int
        let title: String
    }

    let items = (1...6).map { PreviewItem(id: $0, title: "Theme \($0)") }

    return VStack(spacing: 20) {
        BalancedCardGrid(items: items, minColumnWidth: 152, spacing: 12) { item in
            Text(item.title)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        }
        .frame(width: 820)

        BalancedCardGrid(items: Array(items.prefix(5)), minColumnWidth: 96, spacing: 8, defaultColumns: 5) { item in
            Text(item.title)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        }
        .frame(width: 820)
    }
    .padding(20)
}
