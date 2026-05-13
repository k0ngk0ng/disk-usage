import Foundation

final class HistoryStore {
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    let rootURL: URL
    let cacheURL: URL
    let historyURL: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        rootURL = appSupport.appendingPathComponent("DiskUsage", isDirectory: true)
        cacheURL = rootURL.appendingPathComponent("Caches", isDirectory: true)
        historyURL = rootURL.appendingPathComponent("history.json")

        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    func prepare() throws {
        try FileManager.default.createDirectory(at: cacheURL, withIntermediateDirectories: true)
    }

    func loadHistory() -> [ScanHistoryEntry] {
        guard let data = try? Data(contentsOf: historyURL) else {
            return []
        }
        return (try? decoder.decode([ScanHistoryEntry].self, from: data)) ?? []
    }

    func saveHistory(_ history: [ScanHistoryEntry]) throws {
        try prepare()
        let data = try encoder.encode(history)
        try data.write(to: historyURL, options: .atomic)
    }

    func loadTree(cacheFile: String) throws -> DiskItem {
        let url = cacheURL.appendingPathComponent(cacheFile)
        let data = try Data(contentsOf: url)
        return try decoder.decode(DiskItem.self, from: data)
    }

    func saveTree(_ tree: DiskItem, cacheFile: String) throws {
        try prepare()
        let url = cacheURL.appendingPathComponent(cacheFile)
        let data = try encoder.encode(tree)
        try data.write(to: url, options: .atomic)
    }

    func cacheFileName(for entryID: UUID) -> String {
        "\(entryID.uuidString).json"
    }

    func removeCache(cacheFile: String) {
        let url = cacheURL.appendingPathComponent(cacheFile)
        try? FileManager.default.removeItem(at: url)
    }
}
