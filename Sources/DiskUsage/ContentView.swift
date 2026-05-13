import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        HStack(spacing: 0) {
            SidebarView()
                .frame(width: 286)

            Divider()

            MainPanel()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .alert(item: $state.alert) { alert in
            switch alert.kind {
            case .message:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text(L10n.string("button.ok")))
                )
            case .confirmTrash(let item):
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .destructive(Text(L10n.string("button.trash"))) {
                        state.trashConfirmed(item)
                    },
                    secondaryButton: .cancel(Text(L10n.string("button.cancel")))
                )
            }
        }
    }
}

private struct SidebarView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L10n.string("app.name"))
                        .font(.title3.weight(.semibold))
                    Spacer()
                    Button {
                        state.chooseDirectory()
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.string("help.choose_directory"))
                }

                Button {
                    state.chooseDirectory()
                } label: {
                    Label(L10n.string("button.choose_directory_analyze"), systemImage: "folder")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
            }
            .padding(16)

            Divider()

            if state.history.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                    Text(L10n.string("empty.history"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $state.selectedHistoryID) {
                    ForEach(state.history) { entry in
                        HistoryRow(entry: entry)
                            .tag(entry.id)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                state.openHistory(entry)
                            }
                    }
                }
                .listStyle(.sidebar)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct HistoryRow: View {
    let entry: ScanHistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(entry.displayName)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            Text(entry.path)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack {
                Text(entry.totalBytes.humanSize)
                Text("·")
                Text(L10n.string("history.file_count.format", entry.fileCount))
                Spacer()
                Text(entry.scannedAt, style: .relative)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 5)
    }
}

private struct MainPanel: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar()
            Divider()

            if state.rootItem == nil && !state.isScanning {
                EmptyStateView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 12) {
                    if state.isScanning || state.progress.phase == .counting || state.progress.phase == .scanning {
                        ProgressStrip()
                    }

                    BreadcrumbBar()

                    HStack(alignment: .top, spacing: 12) {
                        TreemapView(
                            items: state.currentChildren,
                            rootBytes: state.rootItem?.bytes ?? 0
                        )
                        .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)

                        DetailList()
                            .frame(width: 390)
                    }
                }
                .padding(16)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }
}

private struct HeaderBar: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(state.selectedHistory?.displayName ?? L10n.string("header.choose_directory"))
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                Text(state.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if let root = state.rootItem {
                StatPill(title: L10n.string("stat.total_usage"), value: root.bytes.humanSize)
                StatPill(title: L10n.string("stat.file_count"), value: "\(state.selectedHistory?.fileCount ?? 0)")
            }

            Button {
                state.rescanSelectedDirectory()
            } label: {
                Label(L10n.string("button.rescan"), systemImage: "arrow.clockwise")
            }
            .disabled(state.isScanning)

            Button {
                state.chooseDirectory()
            } label: {
                Label(L10n.string("button.choose_directory"), systemImage: "folder")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct StatPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 13, weight: .semibold))
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct ProgressStrip: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(progressTitle)
                    .font(.callout.weight(.medium))
                Spacer()
                if let fraction = state.progress.fraction {
                    Text("\(Int(fraction * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if let fraction = state.progress.fraction {
                ProgressView(value: fraction)
            } else {
                ProgressView()
            }

            Text(state.progress.message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var progressTitle: String {
        switch state.progress.phase {
        case .counting: return L10n.string("progress.counting")
        case .scanning: return L10n.string("progress.scanning")
        case .loadingCache: return L10n.string("progress.loading_cache")
        case .completed: return L10n.string("progress.completed")
        case .failed: return L10n.string("progress.failed")
        case .idle: return L10n.string("progress.idle")
        }
    }
}

private struct BreadcrumbBar: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        HStack(spacing: 8) {
            Button {
                state.goUp()
            } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(state.currentPath == ".")
            .help(L10n.string("help.go_up"))

            ForEach(state.breadcrumbItems()) { item in
                Button {
                    state.currentPath = item.path
                } label: {
                    Text(item.isRoot ? L10n.string("breadcrumb.root") : item.name)
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
            }

            Spacer()

            TextField(L10n.string("search.placeholder"), text: $state.searchText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 230)
        }
    }
}

private struct DetailList: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.string("detail.current_level"))
                        .font(.headline)
                    if let current = state.currentItem {
                        Text(L10n.string("detail.item_count.format", current.children.count, current.bytes.humanSize))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .padding(12)

            Divider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(state.currentChildren) { item in
                        ItemRow(item: item)
                        Divider()
                    }
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
        )
    }
}

private struct ItemRow: View {
    @EnvironmentObject private var state: AppState

    let item: DiskItem

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: iconName)
                .frame(width: 18)
                .foregroundStyle(item.isDirectory ? Color.accentColor : Color.secondary)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(item.path)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(item.bytes.humanSize)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                Text(item.kind.label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Button {
                state.askToTrash(item)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.red)
            .help(L10n.string("help.trash"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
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
    }

    private var iconName: String {
        switch item.kind {
        case .directory: return "folder"
        case .file: return "doc"
        case .symlink: return "link"
        case .other: return "questionmark.square"
        }
    }
}

private struct EmptyStateView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.dots.scatter")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(L10n.string("empty.title"))
                .font(.title3.weight(.semibold))
            Text(L10n.string("empty.subtitle"))
                .font(.callout)
                .foregroundStyle(.secondary)
            Button {
                state.chooseDirectory()
            } label: {
                Label(L10n.string("button.choose_directory"), systemImage: "folder")
            }
            .controlSize(.large)
        }
    }
}
