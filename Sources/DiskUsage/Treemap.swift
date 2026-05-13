import SwiftUI

struct TreemapCell: Identifiable {
    var id: String { item.id }
    var item: DiskItem
    var rect: CGRect
    var rank: Int
}

enum TreemapLayoutEngine {
    static func layout(items: [DiskItem], in bounds: CGRect) -> [TreemapCell] {
        let weighted = items.filter { $0.bytes > 0 }
        guard !weighted.isEmpty, bounds.width > 0, bounds.height > 0 else {
            return []
        }

        var result: [TreemapCell] = []
        split(items: weighted, rect: bounds, rankOffset: 0, into: &result)
        return result
    }

    private static func split(items: [DiskItem], rect: CGRect, rankOffset: Int, into result: inout [TreemapCell]) {
        guard !items.isEmpty, rect.width > 0, rect.height > 0 else { return }
        if items.count == 1 {
            result.append(TreemapCell(item: items[0], rect: rect, rank: rankOffset))
            return
        }

        let total = items.reduce(Int64(0)) { $0 + max(0, $1.bytes) }
        guard total > 0 else { return }

        var accumulator: Int64 = 0
        var splitIndex = 0
        for index in items.indices {
            if index > 0 && accumulator + items[index].bytes > total / 2 {
                break
            }
            accumulator += items[index].bytes
            splitIndex = index + 1
        }

        splitIndex = max(1, min(items.count - 1, splitIndex))
        let left = Array(items[..<splitIndex])
        let right = Array(items[splitIndex...])
        let leftTotal = left.reduce(Int64(0)) { $0 + $1.bytes }
        let ratio = CGFloat(leftTotal) / CGFloat(total)

        if rect.width >= rect.height {
            let leftWidth = rect.width * ratio
            let leftRect = CGRect(x: rect.minX, y: rect.minY, width: leftWidth, height: rect.height)
            let rightRect = CGRect(x: rect.minX + leftWidth, y: rect.minY, width: rect.width - leftWidth, height: rect.height)
            split(items: left, rect: leftRect, rankOffset: rankOffset, into: &result)
            split(items: right, rect: rightRect, rankOffset: rankOffset + left.count, into: &result)
        } else {
            let leftHeight = rect.height * ratio
            let topRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: leftHeight)
            let bottomRect = CGRect(x: rect.minX, y: rect.minY + leftHeight, width: rect.width, height: rect.height - leftHeight)
            split(items: left, rect: topRect, rankOffset: rankOffset, into: &result)
            split(items: right, rect: bottomRect, rankOffset: rankOffset + left.count, into: &result)
        }
    }
}

struct TreemapView: View {
    @EnvironmentObject private var state: AppState

    let items: [DiskItem]
    let rootBytes: Int64

    private let colors: [Color] = [
        Color(red: 0.12, green: 0.36, blue: 0.82),
        Color(red: 0.78, green: 0.16, blue: 0.18),
        Color(red: 0.06, green: 0.52, blue: 0.37),
        Color(red: 0.45, green: 0.24, blue: 0.78),
        Color(red: 0.82, green: 0.34, blue: 0.08),
        Color(red: 0.04, green: 0.50, blue: 0.62),
        Color(red: 0.72, green: 0.12, blue: 0.32),
        Color(red: 0.39, green: 0.58, blue: 0.12),
        Color(red: 0.55, green: 0.24, blue: 0.75),
        Color(red: 0.08, green: 0.45, blue: 0.41)
    ]

    var body: some View {
        GeometryReader { proxy in
            let cells = TreemapLayoutEngine.layout(
                items: items,
                in: CGRect(origin: .zero, size: proxy.size)
            )

            ZStack(alignment: .topLeading) {
                Color(nsColor: .controlBackgroundColor)

                if cells.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "square.dashed")
                            .font(.system(size: 34))
                            .foregroundStyle(.secondary)
                        Text(L10n.string("treemap.empty"))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ForEach(cells) { cell in
                        TreemapBlock(
                            cell: cell,
                            color: colors[cell.rank % colors.count],
                            rootBytes: rootBytes
                        )
                        .frame(width: max(0, cell.rect.width - 2), height: max(0, cell.rect.height - 2))
                        .position(x: cell.rect.midX, y: cell.rect.midY)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
            )
        }
    }
}

private struct TreemapBlock: View {
    @EnvironmentObject private var state: AppState

    let cell: TreemapCell
    let color: Color
    let rootBytes: Int64

    var body: some View {
        let item = cell.item

        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(color.gradient)

            if cell.rect.width > 86, cell.rect.height > 42 {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    if cell.rect.height > 64 {
                        Text("\(item.bytes.humanSize) · \(shareText(for: item))")
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                            .opacity(0.9)
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.32), radius: 2, x: 0, y: 1)
                .padding(8)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            state.openItem(item)
        }
        .contextMenu {
            if item.canOpen {
                Button(L10n.string("button.open")) {
                    state.openItem(item)
                }
            }
            Button(L10n.string("button.show_in_finder")) {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: state.absolutePath(for: item))])
            }
            Divider()
            Button(L10n.string("button.trash_ellipsis"), role: .destructive) {
                state.askToTrash(item)
            }
        }
        .help("\(item.path)\n\(item.kind.label) · \(item.bytes.humanSize) · \(shareText(for: item))")
    }

    private func shareText(for item: DiskItem) -> String {
        guard rootBytes > 0 else { return "0%" }
        let percent = Double(item.bytes) / Double(rootBytes) * 100
        if percent >= 10 {
            return String(format: "%.1f%%", percent)
        }
        return String(format: "%.2f%%", percent)
    }
}
