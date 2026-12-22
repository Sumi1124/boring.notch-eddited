import AppKit
import SwiftUI
import TimeCardCore
import UniformTypeIdentifiers

struct PayView: View {
    @EnvironmentObject var store: Store
    @State private var offset = 0
    @State private var paying: Staff?
    @State private var undoing: Staff?

    var body: some View {
        let period = PeriodPicker.period(offset, store.data.settings)
        let range = period.range(closingDay: store.data.settings.closingDay)
        let shifts = store.shifts(in: range)
        let people = store.data.staff.filter { s in shifts.contains { $0.staffID == s.id } }

        TimelineView(.everyMinute) { context in
            let pays = store.pay(for: shifts, now: context.date)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    PeriodPicker(offset: $offset)
                    Spacer()
                    Button { exportCSV(period, shifts) } label: { Label("CSVに書き出す", systemImage: "square.and.arrow.up") }
                        .disabled(shifts.isEmpty)
                }
                .padding()
                Divider()
                VStack(alignment: .leading, spacing: 2) {
                    Text("これから渡す金額").foregroundStyle(.secondary)
                    Text(Format.yen(total(shifts.filter { !$0.isPaid }, pays)))
                        .font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("支払い済み \(Format.yen(total(shifts.filter(\.isPaid), pays)))").foregroundStyle(.secondary)
                }
                .padding(20)
                Divider()
                if people.isEmpty {
                    EmptyState(icon: "yensign.circle", title: "この期間の給料はありません",
                               message: "勤務が記録されると、渡す金額を自動で計算します。")
                } else {
                    List(people) { staff in
                        row(staff, shifts.filter { $0.staffID == staff.id }, pays)
                    }
                }
            }
        }
        .confirmationDialog("\(paying?.name ?? "")さんに渡しましたか？", isPresented: isSet($paying), presenting: paying) { staff in
            Button("支払い済みにする") { store.markPaid(staff.id, in: range) }
        } message: { _ in
            Text("退勤済みの勤務の金額を確定します。勤務中の分は含みません。")
        }
        .confirmationDialog("\(undoing?.name ?? "")さんの支払いを取り消しますか？", isPresented: isSet($undoing), presenting: undoing) { staff in
            Button("未払いに戻す", role: .destructive) { store.markUnpaid(staff.id, in: range) }
        } message: { _ in
            Text("この期間の支払い済みの勤務が、すべて未払いに戻ります。")
        }
    }

    private func isSet(_ value: Binding<Staff?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    private func total(_ shifts: [Shift], _ pays: [UUID: ShiftPay]) -> Int {
        shifts.reduce(0) { $0 + (pays[$1.id]?.total ?? 0) }
    }

    @ViewBuilder
    private func row(_ staff: Staff, _ shifts: [Shift], _ pays: [UUID: ShiftPay]) -> some View {
        let sum = shifts.compactMap { pays[$0.id] }.reduce(ShiftPay(), +)
        let unpaid = shifts.filter { !$0.isPaid }
        let ready = unpaid.filter { !$0.isOpen }
        let running = total(unpaid.filter(\.isOpen), pays)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(staff.name).font(.title3.bold())
                Text(detail(sum)).foregroundStyle(.secondary)
                if running > 0 {
                    Text("うち勤務中 \(Format.yen(running))").font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(Format.yen(unpaid.isEmpty ? sum.total : total(unpaid, pays)))
                    .font(.title2.bold()).monospacedDigit()
                Text(unpaid.isEmpty ? "支払い済み" : "未払い").font(.callout)
                    .foregroundStyle(unpaid.isEmpty ? Color.green : Color.orange)
            }
            VStack {
                if !ready.isEmpty {
                    Button("支払った") { paying = staff }.buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("pay-mark")
                }
                if shifts.contains(where: \.isPaid) {
                    Button("支払いを取り消す") { undoing = staff }.buttonStyle(.link)
                }
            }
            .frame(width: 120)
        }
        .padding(.vertical, 8)
    }

    private func detail(_ p: ShiftPay) -> String {
        var parts = ["実働 \(Format.duration(p.workMinutes))"]
        if p.overtimeMinutes > 0 { parts.append("残業 \(Format.duration(p.overtimeMinutes))") }
        if p.nightMinutes > 0 { parts.append("深夜 \(Format.duration(p.nightMinutes))") }
        if p.transport > 0 { parts.append("交通費 \(Format.yen(p.transport))") }
        return parts.joined(separator: "・")
    }

    private func exportCSV(_ period: PayPeriod, _ shifts: [Shift]) {
        let pays = store.pay(for: shifts, now: Date())
        var rows = [["名前", "日付", "出勤", "退勤", "休憩(分)", "実働(分)", "残業(分)", "深夜(分)", "時給", "交通費", "金額", "支払い"]]
        for s in shifts.reversed() {
            let p = pays[s.id] ?? ShiftPay()
            rows.append([
                store.staff(s.staffID)?.name ?? "", Format.csvDay.string(from: s.start),
                Format.time.string(from: s.start), s.end.map(Format.time.string) ?? "勤務中",
                "\(p.breakMinutes)", "\(p.workMinutes)", "\(p.overtimeMinutes)", "\(p.nightMinutes)",
                "\(s.hourlyWage)", "\(p.transport)", "\(p.total)", s.isPaid ? "済" : "未",
            ])
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "給料_\(period.year)年\(period.month)月分.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try CSV.make(rows).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            store.errorMessage = "書き出せませんでした。\n\(error.localizedDescription)"
        }
    }
}
