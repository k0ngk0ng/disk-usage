import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var history: [ScanHistoryEntry] = []
    @Published var selectedHistoryID: UUID?
    @Published var rootItem: DiskItem?
    @Published var currentPath: String = "."
    @Published var progress = ScanProgress()
    @Published var isScanning = false
    @Published var searchText = ""
    @Published var statusText = L10n.string("status.choose_directory")
    @Published var alert: AppAlert?

    private let scanner = DirectoryScanner()
    private let store = HistoryStore()
    private var activeScanID = UUID()

    init() {
        do {
            try store.prepare()
        } catch {
            statusText = L10n.string("status.cache_directory_failed.format", error.localizedDescription)
        }
        history = store.loadHistory().sorted { $0.scannedAt > $1.scannedAt }
    }

    var selectedHistory: ScanHistoryEntry? {
        guard let selectedHistoryID else { return nil }
        return history.first { $0.id == selectedHistoryID }
    }

    var currentItem: DiskItem? {
        guard let rootItem else { return nil }
        return findItem(path: currentPath, in: rootItem)
    }

    var currentChildren: [DiskItem] {
        let children = currentItem?.children ?? []
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return children
        }
        let needle = searchText.lowercased()
        return children.filter {
            $0.name.lowercased().contains(needle) || $0.path.lowercased().contains(needle)
        }
    }

    func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.title = L10n.string("panel.title")
        panel.prompt = L10n.string("panel.prompt")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }
        openDirectory(url)
    }

    func openHistory(_ entry: ScanHistoryEntry) {
        selectedHistoryID = entry.id
        loadCachedEntry(entry)
    }

    func openDirectory(_ url: URL) {
        let standardized = url.standardizedFileURL
        if let existing = history.first(where: { $0.path == standardized.path }) {
            selectedHistoryID = existing.id
            loadCachedEntry(existing)
            return
        }
        scanDirectory(standardized)
    }

    func rescanSelectedDirectory() {
        guard let selectedHistory else {
            chooseDirectory()
            return
        }
        scanDirectory(URL(fileURLWithPath: selectedHistory.path))
    }

    func goToRoot() {
        currentPath = "."
    }

    func goUp() {
        guard currentPath != "." else { return }
        var parts = currentPath.split(separator: "/").map(String.init)
        guard !parts.isEmpty else {
            currentPath = "."
            return
        }
        parts.removeLast()
        currentPath = parts.isEmpty ? "." : parts.joined(separator: "/")
    }

    func openItem(_ item: DiskItem) {
        if item.canOpen {
            currentPath = item.path
            searchText = ""
        }
    }

    func askToTrash(_ item: DiskItem) {
        guard !item.isRoot else { return }
        alert = AppAlert(
            title: L10n.string("alert.trash.title"),
            message: L10n.string("alert.trash.message.format", item.name, absolutePath(for: item)),
            kind: .confirmTrash(item)
        )
    }

    func trashConfirmed(_ item: DiskItem) {
        guard let rootItem, let entry = selectedHistory else { return }
        let url = URL(fileURLWithPath: entry.path).appendingPathComponent(item.path == "." ? "" : item.path)
        do {
            var trashedURL: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &trashedURL)

            var updatedRoot = rootItem
            if removeItem(path: item.path, from: &updatedRoot) {
                updatedRoot.recalculateTotals()
                self.rootItem = updatedRoot
                if findItem(path: currentPath, in: updatedRoot) == nil {
                    currentPath = "."
                }
                updateHistoryAfterTreeChange(updatedRoot)
                statusText = L10n.string("status.trash_success.format", item.name)
            } else {
                statusText = L10n.string("status.trash_missing")
            }
        } catch {
            alert = AppAlert(
                title: L10n.string("alert.trash_failed.title"),
                message: "\(item.name)\n\(error.localizedDescription)",
                kind: .message
            )
        }
    }

    func absolutePath(for item: DiskItem) -> String {
        guard let entry = selectedHistory else { return item.path }
        if item.path == "." {
            return entry.path
        }
        return URL(fileURLWithPath: entry.path).appendingPathComponent(item.path).path
    }

    func breadcrumbItems() -> [DiskItem] {
        guard let rootItem else { return [] }
        var result: [DiskItem] = []
        var parts: [String] = []
        if currentPath != "." {
            parts = currentPath.split(separator: "/").map(String.init)
        }
        result.append(rootItem)
        var path = ""
        for part in parts {
            path = path.isEmpty ? part : path + "/" + part
            if let item = findItem(path: path, in: rootItem) {
                result.append(item)
            }
        }
        return result
    }

    func loadCachedEntry(_ entry: ScanHistoryEntry) {
        progress = ScanProgress(phase: .loadingCache, current: 0, total: 0, message: L10n.string("progress.message.loading_cache"))
        do {
            let tree = try store.loadTree(cacheFile: entry.cacheFile)
            rootItem = tree
            currentPath = "."
            searchText = ""
            progress = ScanProgress(phase: .completed, current: 1, total: 1, message: L10n.string("progress.message.cache_loaded"))

            let currentFingerprint = scanner.quickFingerprint(for: URL(fileURLWithPath: entry.path))
            let freshness = currentFingerprint == entry.quickFingerprint ? L10n.string("status.cache_fresh") : L10n.string("status.cache_stale")
            statusText = L10n.string("status.cache_loaded.format", entry.displayName, freshness)
        } catch {
            rootItem = nil
            statusText = L10n.string("status.cache_load_failed.format", error.localizedDescription)
            scanDirectory(URL(fileURLWithPath: entry.path))
        }
    }

    private func scanDirectory(_ url: URL) {
        let scanID = UUID()
        activeScanID = scanID
        isScanning = true
        rootItem = nil
        currentPath = "."
        searchText = ""
        progress = ScanProgress(phase: .counting, current: 0, total: 0, message: L10n.string("progress.message.counting_entries"))
        statusText = L10n.string("status.scanning.format", url.path)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let backgroundScanner = DirectoryScanner()
                let total = try backgroundScanner.countEntries(at: url) { current, _, path in
                    DispatchQueue.main.async {
                        guard self.activeScanID == scanID else { return }
                        self.progress = ScanProgress(phase: .counting, current: current, total: 0, message: L10n.string("progress.message.counting_path.format", path))
                    }
                }

                DispatchQueue.main.async {
                    guard self.activeScanID == scanID else { return }
                    self.progress = ScanProgress(phase: .scanning, current: 0, total: total, message: L10n.string("progress.message.scanning_sizes"))
                }

                let tree = try backgroundScanner.scan(rootURL: url, total: total) { current, total, path in
                    DispatchQueue.main.async {
                        guard self.activeScanID == scanID else { return }
                        self.progress = ScanProgress(phase: .scanning, current: current, total: total, message: path)
                    }
                }

                DispatchQueue.main.async {
                    guard self.activeScanID == scanID else { return }
                    self.finishScan(url: url, tree: tree, total: total)
                }
            } catch {
                DispatchQueue.main.async {
                    guard self.activeScanID == scanID else { return }
                    self.isScanning = false
                    self.progress = ScanProgress(phase: .failed, current: 0, total: 0, message: error.localizedDescription)
                    self.alert = AppAlert(title: L10n.string("alert.scan_failed.title"), message: error.localizedDescription, kind: .message)
                    self.statusText = L10n.string("status.scan_failed.format", error.localizedDescription)
                }
            }
        }
    }

    private func finishScan(url: URL, tree: DiskItem, total: Int) {
        let standardized = url.standardizedFileURL
        let existing = history.first { $0.path == standardized.path }
        let id = existing?.id ?? UUID()
        let cacheFile = existing?.cacheFile ?? store.cacheFileName(for: id)
        let fileCount = countFiles(in: tree)
        let entry = ScanHistoryEntry(
            id: id,
            path: standardized.path,
            displayName: standardized.lastPathComponent,
            scannedAt: Date(),
            totalBytes: tree.bytes,
            fileCount: fileCount,
            cacheFile: cacheFile,
            quickFingerprint: scanner.quickFingerprint(for: standardized)
        )

        do {
            try store.saveTree(tree, cacheFile: cacheFile)
            upsertHistory(entry)
            try store.saveHistory(history)
        } catch {
            alert = AppAlert(title: L10n.string("alert.cache_save_failed.title"), message: error.localizedDescription, kind: .message)
        }

        selectedHistoryID = entry.id
        rootItem = tree
        currentPath = "."
        isScanning = false
        progress = ScanProgress(phase: .completed, current: total, total: total, message: L10n.string("progress.message.scan_completed"))
        statusText = L10n.string("status.scan_completed.format", entry.displayName, tree.bytes.humanSize, fileCount)
    }

    private func updateHistoryAfterTreeChange(_ tree: DiskItem) {
        guard let selectedHistoryID, let index = history.firstIndex(where: { $0.id == selectedHistoryID }) else {
            return
        }
        history[index].totalBytes = tree.bytes
        history[index].fileCount = countFiles(in: tree)
        history[index].scannedAt = Date()
        do {
            try store.saveTree(tree, cacheFile: history[index].cacheFile)
            try store.saveHistory(history)
        } catch {
            alert = AppAlert(title: L10n.string("alert.cache_update_failed.title"), message: error.localizedDescription, kind: .message)
        }
    }

    private func upsertHistory(_ entry: ScanHistoryEntry) {
        if let index = history.firstIndex(where: { $0.id == entry.id }) {
            history[index] = entry
        } else {
            history.insert(entry, at: 0)
        }
        history.sort { $0.scannedAt > $1.scannedAt }
    }

    private func findItem(path: String, in item: DiskItem) -> DiskItem? {
        if item.path == path {
            return item
        }
        for child in item.children {
            if let found = findItem(path: path, in: child) {
                return found
            }
        }
        return nil
    }

    private func removeItem(path: String, from item: inout DiskItem) -> Bool {
        if let index = item.children.firstIndex(where: { $0.path == path }) {
            item.children.remove(at: index)
            return true
        }
        for index in item.children.indices {
            if removeItem(path: path, from: &item.children[index]) {
                return true
            }
        }
        return false
    }

    private func countFiles(in item: DiskItem) -> Int {
        let selfCount = item.kind == .file ? 1 : 0
        return selfCount + item.children.reduce(0) { $0 + countFiles(in: $1) }
    }
}
