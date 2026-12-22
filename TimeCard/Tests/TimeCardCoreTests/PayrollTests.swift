import XCTest
@testable import TimeCardCore

final class PayrollTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }()
    let staff = Staff(name: "A", hourlyWage: 1200, transportPerDay: 500)

    func at(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    func pay(_ shifts: [Shift], _ settings: PaySettings = PaySettings(), now: Date? = nil) -> ShiftPay {
        Payroll.calculate(shifts, settings: settings, now: now ?? at(31, 0), calendar: cal)
            .values.reduce(ShiftPay(), +)
    }

    func testPlainDayWithBreak() {
        let p = pay([Shift(staff: staff, start: at(1, 9), end: at(1, 17),
                           breaks: [BreakSpan(start: at(1, 12), end: at(1, 13))])])
        XCTAssertEqual(p.workMinutes, 420)
        XCTAssertEqual(p.total, 8400 + 500)
    }

    func testOvertimeAndNight() {
        // 13:00-24:00, 1h break: 10h work, 2h overtime, 2h night.
        let shift = Shift(staff: staff, start: at(1, 13), end: at(2, 0),
                          breaks: [BreakSpan(start: at(1, 17), end: at(1, 18))])
        let p = pay([shift])
        XCTAssertEqual(p.overtimeMinutes, 120)
        XCTAssertEqual(p.nightMinutes, 120)
        XCTAssertEqual(p.total, 12000 + 600 + 600 + 500)
        var off = PaySettings()
        off.overtimeEnabled = false
        off.nightEnabled = false
        XCTAssertEqual(pay([shift], off).total, 12500)
    }

    func testNightEndsAtFive() {
        XCTAssertEqual(pay([Shift(staff: staff, start: at(1, 21), end: at(2, 6))]).nightMinutes, 420)
    }

    func testTwoShiftsShareDailyLimitAndTransport() {
        let p = pay([Shift(staff: staff, start: at(1, 8), end: at(1, 13)),
                     Shift(staff: staff, start: at(1, 14), end: at(1, 18))])
        XCTAssertEqual(p.overtimeMinutes, 60)
        XCTAssertEqual(p.total, 10800 + 300 + 500)
    }

    func testRoundsUpToYen() {
        XCTAssertEqual(pay([Shift(staff: Staff(hourlyWage: 1001), start: at(1, 9), end: at(1, 9, 1))]).total, 17)
    }

    func testOpenShiftUsesNowAndPaidAmountIsFrozen() {
        let open = Shift(staff: staff, start: at(1, 9), breaks: [BreakSpan(start: at(1, 10))])
        XCTAssertEqual(pay([open], now: at(1, 11)).workMinutes, 60)
        var paid = Shift(staff: staff, start: at(1, 9), end: at(1, 10))
        paid.paidAt = at(2, 0)
        paid.paidAmount = 9999
        XCTAssertEqual(pay([paid]).total, 9999)
    }

    func testPeriods() {
        XCTAssertEqual(PayPeriod.containing(at(21, 9), closingDay: 20, calendar: cal), PayPeriod(year: 2027, month: 1))
        XCTAssertEqual(PayPeriod.containing(at(20, 23), closingDay: 20, calendar: cal), PayPeriod(year: 2026, month: 12))
        let feb = PayPeriod(year: 2026, month: 2).range(closingDay: 31, calendar: cal)
        XCTAssertEqual(feb, at(1, 0, month: 2)..<at(1, 0, month: 3))
        let jan = PayPeriod(year: 2026, month: 1).range(closingDay: 20, calendar: cal)
        XCTAssertEqual(jan.upperBound, at(21, 0, month: 1))
    }

    func testValidation() {
        let now = at(10, 0)
        let a = Shift(staff: staff, start: at(1, 9), end: at(1, 17))
        XCTAssertNil(Payroll.validate(a, against: [a], now: now))
        XCTAssertNil(Payroll.validate(Shift(staff: staff, start: at(1, 17), end: at(1, 18)), against: [a], now: now))
        XCTAssertNotNil(Payroll.validate(Shift(staff: staff, start: at(1, 16), end: at(1, 18)), against: [a], now: now))
        XCTAssertNotNil(Payroll.validate(Shift(staff: staff, start: at(2, 9), end: at(2, 8)), against: [], now: now))
        XCTAssertNotNil(Payroll.validate(Shift(staff: staff, start: at(1, 8)), against: [a], now: now))
        var b = a
        b.breaks = [BreakSpan(start: at(1, 8), end: at(1, 10))]
        XCTAssertNotNil(Payroll.validate(b, against: [], now: now))
    }

    func testCSVEscapes() {
        XCTAssertEqual(CSV.field("a\"b"), "\"a\"\"b\"")
        XCTAssertEqual(CSV.field("=1+1"), "\"'=1+1\"")
    }
}
