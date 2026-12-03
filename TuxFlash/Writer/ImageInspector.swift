import Foundation

/// Random-access reads from an image. Returns fewer bytes (possibly none) past the end.
protocol ImageReading {
    var size: Int64 { get }
    func read(at offset: Int64, count: Int) throws -> Data
}

struct FileImageReader: ImageReading {
    let url: URL
    let size: Int64

    init(url: URL) throws {
        self.url = url
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        self.size = Int64(values.fileSize ?? 0)
    }

    func read(at offset: Int64, count: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(offset))
        return try handle.read(upToCount: count) ?? Data()
    }
}

struct DataImageReader: ImageReading {
    let data: Data
    var size: Int64 { Int64(data.count) }

    func read(at offset: Int64, count: Int) throws -> Data {
        let start = Int(min(offset, size))
        let end = min(start + count, data.count)
        return data.subdata(in: start..<end)
    }
}

/// What `ImageInspector` learned about an image (п.5.1).
struct ImageReport: Equatable {
    enum Kind: Equatable {
        /// ISO 9660 with an MBR and/or GPT — boots from USB.
        case hybridISO
        /// ISO 9660 without a partition table — CD/DVD only, most likely.
        case plainISO
        /// Disk image with MBR and/or GPT (`.img`).
        case rawImage
        /// No recognizable structure.
        case unknown
    }

    let kind: Kind
    let hasMBR: Bool
    let hasGPT: Bool
    let volumeLabel: String?
    let isWindows: Bool

    var typeDescription: String {
        let tables = [hasMBR ? "MBR" : nil, hasGPT ? "GPT" : nil].compactMap { $0 }.joined(separator: " + ")
        switch kind {
        case .hybridISO: return "hybrid ISO (\(tables))"
        case .plainISO: return "ISO 9660"
        case .rawImage: return L("raw-образ (%@)", tables)
        case .unknown: return L("невідомий формат")
        }
    }

    /// Writing must not start.
    var blockingReason: String? {
        isWindows ? L("Windows-образи не підтримуються — TuxFlash записує лише Linux-образи") : nil
    }

    /// Writing is allowed, but the user should know.
    var warning: String? {
        guard !isWindows else { return nil }
        switch kind {
        case .plainISO: return L("Образ не схожий на hybrid ISO і може не завантажитись з USB")
        case .unknown: return L("У образі не знайдено таблиці розділів — він може не завантажитись")
        case .hybridISO, .rawImage: return nil
        }
    }
}

enum ImageInspector {
    static let isoSector = 2048
    static let pvdOffset: Int64 = 0x8000

    /// Volume-label prefixes of Microsoft-made Windows ISOs.
    static let windowsLabelPrefixes = [
        "CCCOMA_", "CPBA_", "CCSA_", "CENA_", "CPRA_", "CTRA_", "J_CCSA", "GRMC", "IR3_", "IR4_", "IR5_", "IRM_", "ESD-ISO",
    ]

    static func inspect(url: URL) throws -> ImageReport {
        try inspect(FileImageReader(url: url))
    }

    static func inspect(_ image: ImageReading) throws -> ImageReport {
        let head = try image.read(at: 0, count: 1024)
        let hasMBR = head.count >= 512 && head[510] == 0x55 && head[511] == 0xAA
        let hasGPT = head.count >= 520 && head[512..<520].elementsEqual("EFI PART".utf8)

        let pvd = try image.read(at: pvdOffset, count: isoSector)
        let isISO = pvd.count == isoSector && pvd[0] == 1 && pvd[1..<6].elementsEqual("CD001".utf8)

        var label: String?
        var isWindows = false
        if isISO {
            // Padded with spaces by the standard, with NULs by some tools (e.g. hdiutil).
            label = String(decoding: pvd[40..<72], as: UTF8.self)
                .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\0")))
            if label?.isEmpty == true { label = nil }
            if let label, windowsLabelPrefixes.contains(where: { label.uppercased().hasPrefix($0) }) {
                isWindows = true
            } else {
                isWindows = (try? containsWindowsInstaller(image, pvd: pvd)) ?? false
            }
        }

        let kind: ImageReport.Kind
        switch (isISO, hasMBR || hasGPT) {
        case (true, true): kind = .hybridISO
        case (true, false): kind = .plainISO
        case (false, true): kind = .rawImage
        case (false, false): kind = .unknown
        }
        return ImageReport(kind: kind, hasMBR: hasMBR, hasGPT: hasGPT, volumeLabel: label, isWindows: isWindows)
    }

    // MARK: ISO 9660 directory walk

    struct DirectoryEntry: Equatable {
        let name: String
        let extent: Int64
        let length: Int
        let isDirectory: Bool
    }

    /// Looks for `/sources/install.wim` or `/sources/install.esd`.
    static func containsWindowsInstaller(_ image: ImageReading, pvd: Data) throws -> Bool {
        let blockSize = Int(UInt16(pvd[128]) | UInt16(pvd[129]) << 8)
        guard blockSize > 0, let root = parseRecord(pvd, at: 156, isRoot: true) else { return false }
        let rootEntries = try readDirectory(image, root, blockSize: blockSize)
        guard let sources = rootEntries.first(where: { $0.isDirectory && $0.name == "SOURCES" }) else { return false }
        let files = try readDirectory(image, sources, blockSize: blockSize)
        return files.contains { $0.name == "INSTALL.WIM" || $0.name == "INSTALL.ESD" }
    }

    static func readDirectory(_ image: ImageReading, _ dir: DirectoryEntry, blockSize: Int) throws -> [DirectoryEntry] {
        let length = min(dir.length, 1024 * 1024) // sanity cap
        let data = try image.read(at: dir.extent * Int64(blockSize), count: length)
        var entries: [DirectoryEntry] = []
        var offset = 0
        while offset < data.count {
            let recordLength = Int(data[data.startIndex + offset])
            if recordLength == 0 {
                // Records never cross a sector; zero means "skip to the next sector".
                offset = (offset / isoSector + 1) * isoSector
                continue
            }
            if let entry = parseRecord(data, at: offset) { entries.append(entry) }
            offset += recordLength
        }
        return entries
    }

    /// Parses one directory record; nil for `.`/`..` and malformed records.
    /// `isRoot` accepts the root record embedded in the PVD (its name is `\0`).
    static func parseRecord(_ data: Data, at offset: Int, isRoot: Bool = false) -> DirectoryEntry? {
        let base = data.startIndex + offset
        guard offset + 34 <= data.count else { return nil }
        let recordLength = Int(data[base])
        let nameLength = Int(data[base + 32])
        guard recordLength >= 33 + nameLength, offset + 33 + nameLength <= data.count else { return nil }
        func le32(_ at: Int) -> UInt32 {
            (0..<4).reduce(UInt32(0)) { $0 | UInt32(data[base + at + $1]) << (8 * $1) }
        }
        let nameBytes = data[(base + 33)..<(base + 33 + nameLength)]
        if nameLength == 1, nameBytes.first == 0 || nameBytes.first == 1 {
            guard isRoot else { return nil }
            return DirectoryEntry(name: "", extent: Int64(le32(2)), length: Int(le32(10)), isDirectory: true)
        }
        var name = String(decoding: nameBytes, as: UTF8.self).uppercased()
        if let semicolon = name.firstIndex(of: ";") { name = String(name[..<semicolon]) }
        if name.hasSuffix(".") { name.removeLast() }
        return DirectoryEntry(
            name: name,
            extent: Int64(le32(2)),
            length: Int(le32(10)),
            isDirectory: data[base + 25] & 0x02 != 0
        )
    }
}
