import Foundation

enum DiskItemKind: String, Codable {
    case directory
    case file
    case symlink
    case other

    var label: String {
        switch self {
        case .directory: return L10n.string("kind.directory")
        case .file: return L10n.string("kind.file")
        case .symlink: return L10n.string("kind.symlink")
        case .other: return L10n.string("kind.other")
        }
    }
}

struct DiskItem: Identifiable, Codable, Equatable {
    var id: String { path }

    var name: String
    var path: String
    var kind: DiskItemKind
    var bytes: Int64
    var logicalBytes: Int64
    var ownBytes: Int64
    var ownLogicalBytes: Int64
    var children: [DiskItem]

    var isDirectory: Bool {
        kind == .directory
    }

    var canOpen: Bool {
        isDirectory && !children.isEmpty
    }

    var isRoot: Bool {
        path == "."
    }

    mutating func sortChildren() {
        children.sort { lhs, rhs in
            if lhs.bytes == rhs.bytes {
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            return lhs.bytes > rhs.bytes
        }
        for index in children.indices {
            children[index].sortChildren()
        }
    }

    mutating func recalculateTotals() {
        for index in children.indices {
            children[index].recalculateTotals()
        }
        bytes = ownBytes + children.reduce(Int64(0)) { $0 + $1.bytes }
        logicalBytes = ownLogicalBytes + children.reduce(Int64(0)) { $0 + $1.logicalBytes }
        sortChildren()
    }
}

struct ScanHistoryEntry: Identifiable, Codable, Equatable {
    var id: UUID
    var path: String
    var displayName: String
    var scannedAt: Date
    var totalBytes: Int64
    var fileCount: Int
    var cacheFile: String
    var quickFingerprint: DirectoryQuickFingerprint
}

struct DirectoryQuickFingerprint: Codable, Equatable {
    var modificationTime: TimeInterval
    var fileResourceIdentifier: String?
    var volumeIdentifier: String?
}

struct ScanProgress: Equatable {
    enum Phase: Equatable {
        case idle
        case counting
        case scanning
        case loadingCache
        case completed
        case failed
    }

    var phase: Phase = .idle
    var current: Int = 0
    var total: Int = 0
    var message: String = ""

    var fraction: Double? {
        guard total > 0 else { return nil }
        return min(1, max(0, Double(current) / Double(total)))
    }
}

struct AppAlert: Identifiable {
    enum Kind {
        case message
        case confirmTrash(DiskItem)
    }

    var id = UUID()
    var title: String
    var message: String
    var kind: Kind
}

extension Int64 {
    var humanSize: String {
        ByteCountFormatter.diskUsage.string(fromByteCount: self)
    }
}

extension ByteCountFormatter {
    static var diskUsage: ByteCountFormatter {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter
    }
}
