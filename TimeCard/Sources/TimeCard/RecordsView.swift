import SwiftUI
import TimeCardCore

struct RecordsView: View {
    @EnvironmentObject var store: Store
    @State private var offset = 0
    @State private var staffFilter: UUID?
    @State private var editing: Shift?

    var body: some View {
        let range = PeriodPicker.period(offset, store.data.settings).range(closingDay: store.data.settings.closingDay)
        let all = store.shifts(in: range)
        let shown = all.filter { staffFilter == nil || $0.staffID == staffFilter }

        VStack(spacing: 0) {
            HStack {
                PeriodPicker(offset: $offset)
                Spacer()
                Picker("スタッフ", selection: $staffFilter) {
                    Text("全員").tag(UUID?.none)
                    ForEach(store.data.staff) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                .labelsHidden().frame(maxWidth: 160)
                Button { addShift() } label: { Label("勤務を追加", systemImage: "plus") }
                    .disabled(store.activeStaff.isEmpty)
            }
            .padding()
            Divider()
            if shown.isEmpty {
                EmptyState(icon: "list.bullet.rectangle", title: "この期間の勤務はありません",
                           message: "打刻するとここに記録されます。押し忘れは「勤務を追加」から入れられます。")
            } else {
                TimelineView(.everyMinute) { context in
                    let pays = store.pay(for: all, now: context.date)
                    List(shown) { shift in
                        ShiftRow(shift: shift, pay: pays[shift.id] ?? ShiftPay()) { editing = shift }
                    }
                }
            }
        }
        .sheet(item: $editing) { ShiftEditor(shift: $0) }
    }

    private func addShift() {
        guard let staff = store.activeStaff.first(where: { $0.id == staffFilter }) ?? store.activeStaff.first else { return }
        let end = Date().flooredToMinute
        editing = Shift(staff: staff, start: end.addingTimeInterval(-3600), end: end)
    }
}

struct ShiftRow: View {
    @EnvironmentObject var store: Store
    let shift: Shift
    let pay: ShiftPay
    let edit: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading) {
                Text(store.staff(shift.staffID)?.name ?? "").bold().lineLimit(1)
                Text(Format.day.string(from: shift.start)).font(.callout).foregroundStyle(.secondary)
            }
            .frame(width: 130, alignment: .leading)
            VStack(alignment: .leading) {
                Text("\(Format.time.string(from: shift.start)) 〜 \(shift.end.map(Format.time.string) ?? "勤務中")").monospacedDigit()
                Text(detail).font(.callout).foregroundStyle(.secondary)
                if pay.isBreakTooShort {
                    Label("休憩が法律の基準より短いです", systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.orange)
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(Format.yen(pay.total)).bold().monospacedDigit()
                if shift.isPaid { Text("支払い済み").font(.callout).foregroundStyle(.green) }
            }
            Button("編集", action: edit)
                .accessibilityIdentifier("shift-edit")
                .disabled(shift.isPaid)
                .help(shift.isPaid ? "支払い済みの勤務は、給料の画面で支払いを取り消すと編集できます" : "")
        }
        .padding(.vertical, 5)
    }

    private var detail: String {
        var parts = ["実働 \(Format.duration(pay.workMinutes))", "休憩 \(Format.duration(pay.breakMinutes))"]
        if pay.overtimeMinutes > 0 { parts.append("残業 \(Format.duration(pay.overtimeMinutes))") }
        if pay.nightMinutes > 0 { parts.append("深夜 \(Format.duration(pay.nightMinutes))") }
        return parts.joined(separator: "・")
    }
}

struct ShiftEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var shift: Shift
    @State private var problem: String?
    @State private var confirmDelete = false

    private var isNew: Bool { !store.data.shifts.contains { $0.id == shift.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section {
                    if isNew {
                        Picker("スタッフ", selection: $shift.staffID) {
                            ForEach(store.activeStaff) { Text($0.name).tag($0.id) }
                        }
                    } else {
                        LabeledContent("スタッフ", value: store.staff(shift.staffID)?.name ?? "")
                    }
                    DatePicker("出勤", selection: $shift.start)
                    Toggle("退勤済み", isOn: Binding(
                        get: { shift.end != nil },
                        set: { shift.end = $0 ? max(shift.start, Date().flooredToMinute) : nil }
                    ))
                    if shift.end != nil {
                        DatePicker("退勤", selection: Binding(get: { shift.end ?? Date() }, set: { shift.end = $0 }))
                    }
                    if !isNew {
                        TextField("時給 (円)", value: $shift.hourlyWage, format: .number)
                        TextField("交通費 (円/日)", value: $shift.transportPerDay, format: .number)
                    }
                }
                Section("休憩") {
                    ForEach($shift.breaks) { $item in
                        HStack {
                            DatePicker("開始", selection: $item.start)
                            if item.end != nil {
                                DatePicker("終了", selection: Binding(get: { item.end ?? item.start }, set: { item.end = $0 }))
                            } else {
                                Button("休憩を終える") { item.end = Date().flooredToMinute }
                            }
                            Button { shift.breaks.removeAll { $0.id == item.id } } label: { Image(systemName: "trash") }
                                .accessibilityLabel("この休憩を削除")
                        }
                        .labelsHidden()
                    }
                    Button { addBreak() } label: { Label("休憩を追加", systemImage: "plus") }
                        .accessibilityIdentifier("break-add")
                }
            }
            .formStyle(.grouped)
            if let problem {
                Label(problem, systemImage: "exclamationmark.circle").foregroundStyle(.red).padding(.horizontal, 20)
            }
            HStack {
                if !isNew { Button("削除", role: .destructive) { confirmDelete = true } }
                Spacer()
                Button("キャンセル") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存", action: save).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("shift-save")
            }
            .padding(20)
        }
        .frame(width: 520, height: 520)
        .confirmationDialog("この勤務を削除しますか？", isPresented: $confirmDelete) {
            Button("削除", role: .destructive) { store.delete(shift); dismiss() }
        } message: {
            Text("元に戻せません。")
        }
    }

    private func addBreak() {
        let start = shift.breaks.compactMap(\.end).max() ?? shift.start
        shift.breaks.append(BreakSpan(start: start, end: min(start.addingTimeInterval(3600), shift.end ?? Date().flooredToMinute)))
    }

    private func save() {
        var s = shift
        if isNew, let staff = store.staff(s.staffID) {
            s.hourlyWage = staff.hourlyWage
            s.transportPerDay = staff.transportPerDay
        }
        s.start = s.start.flooredToMinute
        s.end = s.end?.flooredToMinute
        for i in s.breaks.indices {
            s.breaks[i].start = s.breaks[i].start.flooredToMinute
            s.breaks[i].end = s.breaks[i].end?.flooredToMinute
        }
        s.breaks.removeAll { $0.end == $0.start }
        guard (0...1_000_000).contains(s.hourlyWage), (0...1_000_000).contains(s.transportPerDay) else {
            problem = "時給と交通費は0〜1,000,000円で入れてください。"
            return
        }
        problem = store.save(s)
        if problem == nil { dismiss() }
    }
}
