import AppKit

struct LibraryFile: Codable {
    var schemaVersion = 1
    var layouts: [Desk] = []
    var shortcuts: [String: Shortcut]? = nil

    func checked() throws -> Self {
        let ids = layouts.map(\.id) + layouts.flatMap { $0.slots.map(\.id) }
        guard schemaVersion == 1, layouts.count <= 500, ids.count < 10000, Set(ids).count == ids.count,
            layouts.allSatisfy({ d in
                !d.name.isEmpty && d.name.count < 256 && d.slots.allSatisfy(\.valid)
                    && (d.topology?.screens.allSatisfy { s in
                        [s.bounds.minX, s.bounds.minY, s.bounds.width, s.bounds.height, s.area.width, s.area.height]
                            .allSatisfy { abs($0) < 1_000_000 } && !s.area.isEmpty
                    } ?? true)
            }),
            shortcuts?.values.allSatisfy({ (0...127).contains($0.keyCode) && $0.modifierFlags & 0x1c0000 != 0 })
                != false
        else { throw CocoaError(.fileReadCorruptFile) }
        return self
    }
}

struct LayoutRepository {
    var directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "local.janelinhas.windows", isDirectory: true)
    func url(_ name: String) -> URL { directory.appendingPathComponent(name + ".json") }
    func read(_ path: URL) throws -> LibraryFile {
        let size = try path.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max
        guard size <= 8_388_608 else { throw CocoaError(.fileReadTooLarge) }
        return try JSONDecoder().decode(LibraryFile.self, from: Data(contentsOf: path)).checked()
    }
    func save(_ file: LibraryFile, as name: String, backup: Bool = false) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(file.checked())
        guard data.count <= 8_388_608 else { throw CocoaError(.fileWriteOutOfSpace) }
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if backup && fm.fileExists(atPath: url(name).path) {
            try fm.copyItem(at: url(name), to: url(name + "-" + UUID().uuidString))
        }
        try data.write(to: url(name), options: .atomic)
    }
}

enum ArrowPolicy: String, CaseIterable { case cycle, cross, stay }
struct ArrowMachine {
    private var previous: Int?
    private var key = ""
    private var date = -Double.infinity
    private var count = 0

    mutating func step(_ code: Int, window: String, time: Double, policy: ArrowPolicy, corners: Bool, timeout: Double)
        -> WindowAction?
    {
        if time - date > timeout || window != key { previous = nil }
        count = previous == code ? count + 1 : 0
        key = window
        date = time
        defer { previous = code }
        if code == 123 || code == 124 {
            let left = code == 123
            if count > 0 {
                switch policy {
                case .stay: return nil
                case .cross: return left ? .previousDisplay : .nextDisplay
                case .cycle:
                    if count % 3 == 1 { return left ? .firstTwoThirds : .lastTwoThirds }
                    if count % 3 == 2 { return left ? .firstThird : .lastThird }
                }
            }
            return left ? .leftHalf : .rightHalf
        }
        if corners && previous == 123 { return code == 126 ? .topLeft : .bottomLeft }
        if corners && previous == 124 { return code == 126 ? .topRight : .bottomRight }
        return code == 126 ? .maximize : .restore
    }
}

struct ExecutionReport {
    enum Outcome: String { case applied, skipped, limited, failed, absent, cancelled }
    var results = [(UUID, Outcome)]()
    var moved = [Placement]()
}

enum LayoutExecutor {
    static func run(_ plan: LayoutPlan, cancelled: () -> Bool, write: (Placement) -> CGRect?) -> ExecutionReport {
        var report = ExecutionReport()
        for id in plan.missing { report.results.append((id, .absent)) }
        for m in plan.moves {
            if cancelled() {
                report.results.append((m.slot, .cancelled))
                break
            }
            if m.equivalent || !m.window.resizable {
                report.results.append((m.slot, .skipped))
                continue
            }
            guard let actual = write(m), !actual.isNull else {
                report.results.append((m.slot, .failed))
                continue
            }
            if !Placement.close(actual, m.window.rect) { report.moved.append(m) }
            report.results.append((m.slot, Placement.close(actual, m.frame) ? .applied : .limited))
        }
        return report
    }
}

extension ExecutionReport.Outcome {
    var label: String {
        switch self {
        case .applied: return localizedUI("aplicada", "applied")
        case .skipped: return localizedUI("inalterada ou ignorada", "unchanged or skipped")
        case .limited: return localizedUI("limitada pelo aplicativo", "limited by app")
        case .failed: return localizedUI("falha recuperável", "recoverable failure")
        case .absent: return localizedUI("ausente ou indisponível", "absent or unavailable")
        case .cancelled: return localizedUI("cancelada", "cancelled")
        }
    }
}
