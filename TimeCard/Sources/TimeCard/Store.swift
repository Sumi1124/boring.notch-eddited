import Foundation
import TimeCardCore

@MainActor
final class Store: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var errorMessage: String?

    private let url: URL
    /// Set when the existing file could not be read or set aside; saving would destroy it.
    private var readOnly = false

    init() {
        if let path = ProcessInfo.processInfo.environment["TIMECARD_DATA"] {
            url = URL(fileURLWithPath: path)
        } else {
            url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("TimeCard/data.json")
        }
        load()
    }

    var folder: URL { url.deletingLastPathComponent() }
    var activeStaff: [Staff] { data.staff.filter { !$0.archived } }

    func staff(_ id: UUID) -> Staff? { data.staff.first { $0.id == id } }
    func openShift(_ staffID: UUID) -> Shift? { data.shifts.first { $0.staffID == staffID && $0.isOpen } }

    func shifts(in range: Range<Date>) -> [Shift] {
        data.shifts.filter { range.contains($0.start) }.sorted { $0.start > $1.start }
    }

    func pay(for shifts: [Shift], now: Date) -> [UUID: ShiftPay] {
        Payroll.calculate(shifts, settings: data.settings, now: now)
    }

    // MARK: Punching

    func clockIn(_ staff: Staff) {
        guard openShift(staff.id) == nil else { return }
        let shift = Shift(staff: staff, start: Date().flooredToMinute)
        if let problem = Payroll.validate(shift, against: data.shifts, now: Date()) {
            errorMessage = problem
            return
        }
        change { $0.shifts.append(shift) }
    }

    func startBreak(_ staffID: UUID) {
        updateOpenShift(staffID) { shift, now in
            if !shift.isOnBreak { shift.breaks.append(BreakSpan(start: now)) }
        }
    }

    func endBreak(_ staffID: UUID) {
        updateOpenShift(staffID, Self.closeBreaks)
    }

    func clockOut(_ staffID: UUID) {
        updateOpenShift(staffID) { shift, now in
            Self.closeBreaks(&shift, now)
            shift.end = now
        }
    }

    private static func closeBreaks(_ shift: inout Shift, _ now: Date) {
        for i in shift.breaks.indices where shift.breaks[i].end == nil { shift.breaks[i].end = now }
        shift.breaks.removeAll { $0.end == $0.start }
    }

    private func updateOpenShift(_ staffID: UUID, _ body: (inout Shift, Date) -> Void) {
        guard let i = data.shifts.firstIndex(where: { $0.staffID == staffID && $0.isOpen }) else { return }
        change { body(&$0.shifts[i], Date().flooredToMinute) }
    }

    // MARK: Editing

    /// Returns a message when the shift cannot be saved.
    func save(_ shift: Shift) -> String? {
        if let problem = Payroll.validate(shift, against: data.shifts, now: Date()) { return problem }
        change { d in
            if let i = d.shifts.firstIndex(where: { $0.id == shift.id }) { d.shifts[i] = shift } else { d.shifts.append(shift) }
        }
        return nil
    }

    func delete(_ shift: Shift) { change { $0.shifts.removeAll { $0.id == shift.id } } }

    func save(_ staff: Staff) {
        change { d in
            if let i = d.staff.firstIndex(where: { $0.id == staff.id }) { d.staff[i] = staff } else { d.staff.append(staff) }
        }
    }

    func update(_ settings: PaySettings) { change { $0.settings = settings } }

    // MARK: Paying

    func markPaid(_ staffID: UUID, in range: Range<Date>) {
        let own = data.shifts.filter { $0.staffID == staffID && range.contains($0.start) }
        let pays = pay(for: own, now: Date())
        change { d in
            for i in d.shifts.indices {
                let s = d.shifts[i]
                guard let p = pays[s.id], !s.isOpen, !s.isPaid else { continue }
                d.shifts[i].paidAt = Date()
                d.shifts[i].paidAmount = p.total
            }
        }
    }

    func markUnpaid(_ staffID: UUID, in range: Range<Date>) {
        change { d in
            for i in d.shifts.indices where d.shifts[i].staffID == staffID && range.contains(d.shifts[i].start) {
                d.shifts[i].paidAt = nil
                d.shifts[i].paidAmount = nil
            }
        }
    }

    // MARK: File

    private func change(_ body: (inout AppData) -> Void) {
        guard !readOnly else {
            errorMessage = "データファイルを読めないため、変更を保存できません。\n\(url.path)"
            return
        }
        var next = data
        body(&next)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(next).write(to: url, options: .atomic)
            data = next
        } catch {
            errorMessage = "保存できませんでした。\n\(error.localizedDescription)"
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            data = try decoder.decode(AppData.self, from: Data(contentsOf: url))
        } catch {
            let backup = folder.appendingPathComponent("data-broken-\(Int(Date().timeIntervalSince1970)).json")
            do {
                try FileManager.default.moveItem(at: url, to: backup)
                errorMessage = "データを読み込めなかったため、別名で残して新しく始めます。\n\(backup.path)"
            } catch {
                readOnly = true
                errorMessage = "データファイルを読み込めませんでした。\n\(url.path)"
            }
        }
    }
}
