import Foundation

public struct ShiftPay: Equatable {
    public var workMinutes = 0
    public var breakMinutes = 0
    public var overtimeMinutes = 0
    public var nightMinutes = 0
    public var transport = 0
    /// Wage + premiums + transport, in yen.
    public var total = 0

    public init() {}

    public static func + (a: ShiftPay, b: ShiftPay) -> ShiftPay {
        var r = a
        r.workMinutes += b.workMinutes
        r.breakMinutes += b.breakMinutes
        r.overtimeMinutes += b.overtimeMinutes
        r.nightMinutes += b.nightMinutes
        r.transport += b.transport
        r.total += b.total
        return r
    }

    /// Minimum break under Article 34 of the Labor Standards Act.
    public var isBreakTooShort: Bool {
        (workMinutes > 480 && breakMinutes < 60) || (workMinutes > 360 && breakMinutes < 45)
    }
}

public enum Payroll {
    static let dailyLimit = 480

    /// Pay per shift. Overtime (over 8h) and transport are counted per calendar day of clock-in,
    /// so two shifts on one day share the 8-hour limit and a single transport allowance.
    public static func calculate(
        _ shifts: [Shift], settings: PaySettings, now: Date, calendar: Calendar = .current
    ) -> [UUID: ShiftPay] {
        var result: [UUID: ShiftPay] = [:]
        let groups = Dictionary(grouping: shifts) {
            DayKey(staff: $0.staffID, day: calendar.startOfDay(for: $0.start))
        }
        for group in groups.values {
            // Paid shifts go first: they already used their share of the day.
            let ordered = group.sorted {
                $0.isPaid != $1.isPaid ? $0.isPaid : $0.start < $1.start
            }
            var workedToday = 0
            for (index, shift) in ordered.enumerated() {
                var pay = measure(shift, workedToday: workedToday, settings: settings, now: now, calendar: calendar)
                workedToday += pay.workMinutes
                pay.transport = index == 0 ? shift.transportPerDay : 0
                // Units of 1/6000 yen (60 minutes x 100 percent), rounded up per shift.
                let units = shift.hourlyWage
                    * (100 * pay.workMinutes + 25 * pay.overtimeMinutes + 25 * pay.nightMinutes)
                pay.total = (units + 5999) / 6000 + pay.transport
                if let paid = shift.paidAmount { pay.total = paid }
                result[shift.id] = pay
            }
        }
        return result
    }

    private struct DayKey: Hashable {
        let staff: UUID
        let day: Date
    }

    private static func measure(
        _ shift: Shift, workedToday: Int, settings: PaySettings, now: Date, calendar: Calendar
    ) -> ShiftPay {
        func minute(_ date: Date) -> Int { Int((date.timeIntervalSince1970 / 60).rounded(.down)) }
        let start = minute(shift.start)
        let end = max(start, minute(shift.end ?? now))
        let breaks = shift.breaks.map { (minute($0.start), minute($0.end ?? shift.end ?? now)) }
        let offset = calendar.timeZone.secondsFromGMT(for: shift.start) / 60

        var pay = ShiftPay()
        for m in start..<end {
            if breaks.contains(where: { $0.0 <= m && m < $0.1 }) {
                pay.breakMinutes += 1
                continue
            }
            pay.workMinutes += 1
            if settings.overtimeEnabled && workedToday + pay.workMinutes > dailyLimit {
                pay.overtimeMinutes += 1
            }
            let hour = (m + offset) % 1440 / 60
            if settings.nightEnabled && (hour >= 22 || hour < 5) { pay.nightMinutes += 1 }
        }
        return pay
    }

    /// Returns a message for the user, or nil when the shift is fine to save.
    public static func validate(_ shift: Shift, against all: [Shift], now: Date) -> String? {
        if shift.start > now { return "出勤時刻が未来になっています。" }
        if let end = shift.end {
            if end <= shift.start { return "退勤は出勤より後の時刻にしてください。" }
            if end > now { return "退勤時刻が未来になっています。" }
            if end.timeIntervalSince(shift.start) > 24 * 3600 { return "1回の勤務は24時間以内にしてください。" }
        }
        let limit = shift.end ?? now
        let breaks = shift.breaks.sorted { $0.start < $1.start }
        for (i, b) in breaks.enumerated() {
            if b.end == nil && shift.end != nil { return "休憩の終了時刻を入れてください。" }
            let end = b.end ?? now
            if end < b.start { return "休憩の終了は開始より後の時刻にしてください。" }
            if b.start < shift.start || end > limit { return "休憩は勤務時間の中に入れてください。" }
            if i > 0, breaks[i - 1].end ?? now > b.start { return "休憩どうしの時間が重なっています。" }
        }
        for other in all where other.staffID == shift.staffID && other.id != shift.id {
            if other.isOpen && shift.isOpen { return "この人はすでに出勤中です。" }
            if shift.start < other.end ?? .distantFuture && other.start < shift.end ?? .distantFuture {
                return "同じ人の別の勤務と時間が重なっています。"
            }
        }
        return nil
    }
}

/// A pay period, named after the month it closes in.
public struct PayPeriod: Equatable {
    public var year: Int
    public var month: Int

    public static func containing(_ date: Date, closingDay: Int, calendar: Calendar = .current) -> PayPeriod {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        let period = PayPeriod(year: c.year!, month: c.month!)
        return c.day! <= period.lastDay(closingDay, calendar) ? period : period.moved(by: 1)
    }

    public func moved(by months: Int) -> PayPeriod {
        let n = year * 12 + month - 1 + months
        return PayPeriod(year: n / 12, month: n % 12 + 1)
    }

    private func lastDay(_ closingDay: Int, _ calendar: Calendar) -> Int {
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        return min(closingDay, calendar.range(of: .day, in: .month, for: first)!.count)
    }

    private func dayAfterClose(_ closingDay: Int, _ calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: lastDay(closingDay, calendar) + 1))!
    }

    /// Half-open: the end is midnight after the closing day.
    public func range(closingDay: Int, calendar: Calendar = .current) -> Range<Date> {
        moved(by: -1).dayAfterClose(closingDay, calendar)..<dayAfterClose(closingDay, calendar)
    }
}
