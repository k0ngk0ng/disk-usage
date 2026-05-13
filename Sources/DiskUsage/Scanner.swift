import Foundation

final class DirectoryScanner {
    typealias ProgressHandler = (_ current: Int, _ total: Int, _ path: String) -> Void

    private let keys: Set<URLResourceKey> = [
        .isDirectoryKey,
        .isRegularFileKey,
        .isSymbolicLinkKey,
        .fileSizeKey,
        .fileAllocatedSizeKey,
        .totalFileAllocatedSizeKey,
        .contentModificationDateKey,
        .fileResourceIdentifierKey,
        .volumeIdentifierKey
    ]

    func quickFingerprint(for url: URL) -> DirectoryQuickFingerprint {
        let values = try? url.resourceValues(forKeys: [
            .contentModificationDateKey,
            .fileResourceIdentifierKey,
            .volumeIdentifierKey
        ])
        return DirectoryQuickFingerprint(
            modificationTime: values?.contentModificationDate?.timeIntervalSince1970 ?? 0,
            fileResourceIdentifier: values?.fileResourceIdentifier.map { String(describing: $0) },
            volumeIdentifier: values?.volumeIdentifier.map { String(describing: $0) }
        )
    }

    func countEntries(at rootURL: URL, progress: ProgressHandler? = nil) throws -> Int {
        var count = 1
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return count
        }

        for case let url as URL in enumerator {
            count += 1
            if count % 500 == 0 {
                progress?(count, 0, url.path)
            }
        }
        progress?(count, 0, rootURL.path)
        return count
    }

    func scan(rootURL: URL, total: Int, progress: ProgressHandler? = nil) throws -> DiskItem {
        var scanned = 0
        var root = try scanItem(url: rootURL, rootURL: rootURL, scanned: &scanned, total: total, progress: progress)
        root.recalculateTotals()
        return root
    }

    private func scanItem(
        url: URL,
        rootURL: URL,
        scanned: inout Int,
        total: Int,
        progress: ProgressHandler?
    ) throws -> DiskItem {
        let values = try? url.resourceValues(forKeys: keys)
        let isSymlink = values?.isSymbolicLink ?? false
        let isDirectory = (values?.isDirectory ?? false) && !isSymlink
        let isFile = values?.isRegularFile ?? false

        let kind: DiskItemKind
        if isDirectory {
            kind = .directory
        } else if isSymlink {
            kind = .symlink
        } else if isFile {
            kind = .file
        } else {
            kind = .other
        }

        let ownBytes = allocatedSize(from: values)
        let ownLogicalBytes = Int64(values?.fileSize ?? 0)
        let relativePath = makeRelativePath(for: url, rootURL: rootURL)
        var children: [DiskItem] = []

        if isDirectory {
            let childURLs = (try? FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Array(keys),
                options: []
            )) ?? []

            for childURL in childURLs.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
                let child = try scanItem(url: childURL, rootURL: rootURL, scanned: &scanned, total: total, progress: progress)
                children.append(child)
            }
        }

        scanned += 1
        if scanned == total || scanned % 100 == 0 {
            progress?(scanned, total, url.path)
        }

        return DiskItem(
            name: relativePath == "." ? rootURL.lastPathComponent : url.lastPathComponent,
            path: relativePath,
            kind: kind,
            bytes: ownBytes + children.reduce(Int64(0)) { $0 + $1.bytes },
            logicalBytes: ownLogicalBytes + children.reduce(Int64(0)) { $0 + $1.logicalBytes },
            ownBytes: ownBytes,
            ownLogicalBytes: ownLogicalBytes,
            children: children.sorted { lhs, rhs in
                if lhs.bytes == rhs.bytes {
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                }
                return lhs.bytes > rhs.bytes
            }
        )
    }

    private func makeRelativePath(for url: URL, rootURL: URL) -> String {
        let rootPath = rootURL.standardizedFileURL.path
        let itemPath = url.standardizedFileURL.path
        if itemPath == rootPath {
            return "."
        }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        if itemPath.hasPrefix(prefix) {
            return String(itemPath.dropFirst(prefix.count))
        }
        return url.lastPathComponent
    }

    private func allocatedSize(from values: URLResourceValues?) -> Int64 {
        if let total = values?.totalFileAllocatedSize {
            return Int64(total)
        }
        if let allocated = values?.fileAllocatedSize {
            return Int64(allocated)
        }
        if let size = values?.fileSize {
            return Int64(size)
        }
        return 0
    }
}
