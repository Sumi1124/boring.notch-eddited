import Foundation

public struct Staff: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var name: String
    public var hourlyWage: Int
    public var transportPerDay: Int
    public var archived = false

    public init(name: String = "", hourlyWage: Int = 1200, transportPerDay: Int = 0) {
        self.name = name
        self.hourlyWage = hourlyWage
        self.transportPerDay = transportPerDay
    }
}

public struct BreakSpan: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var start: Date
    public var end: Date?

    public init(start: Date, end: Date? = nil) {
        self.start = start
        self.end = end
    }
}

public struct Shift: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var staffID: UUID
    public var start: Date
    public var end: Date?
    public var breaks: [BreakSpan] = []
    /// Copied from the staff member at clock-in, so a raise never rewrites past work.
    public var hourlyWage: Int
    public var transportPerDay: Int
    public var paidAt: Date?
    /// Frozen when paid, so later settings changes never alter money already handed over.
    public var paidAmount: Int?

    public init(staff: Staff, start: Date, end: Date? = nil, breaks: [BreakSpan] = []) {
        staffID = staff.id
        self.start = start
        self.end = end
        self.breaks = breaks
        hourlyWage = staff.hourlyWage
        transportPerDay = staff.transportPerDay
    }

    public var isOpen: Bool { end == nil }
    public var isPaid: Bool { paidAt != nil }
    public var isOnBreak: Bool { isOpen && breaks.contains { $0.end == nil } }
}

public struct PaySettings: Codable, Equatable {
    public var overtimeEnabled = true
    public var nightEnabled = true
    /// Last day of a pay period. 31 means the end of the month.
    public var closingDay = 31

    public init() {}
}

public struct AppData: Codable {
    public var staff: [Staff] = []
    public var shifts: [Shift] = []
    public var settings = PaySettings()

    public init() {}
}

public extension Date {
    var flooredToMinute: Date {
        Date(timeIntervalSince1970: (timeIntervalSince1970 / 60).rounded(.down) * 60)
    }
}
