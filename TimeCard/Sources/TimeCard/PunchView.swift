import SwiftUI
import TimeCardCore

struct PunchView: View {
    @EnvironmentObject var store: Store
    let openStaff: () -> Void

    /// Archived staff who are still clocked in stay visible so they can clock out.
    private var people: [Staff] {
        store.data.staff.filter { !$0.archived || store.openShift($0.id) != nil }
    }

    var body: some View {
        if people.isEmpty {
            VStack(spacing: 0) {
                EmptyState(icon: "person.badge.plus", title: "まずスタッフを追加しましょう",
                           message: "名前と時給を登録すると、ここで出勤・退勤を押せます。")
                    .fixedSize(horizontal: false, vertical: true)
                Button("スタッフを追加", action: openStaff).buttonStyle(.borderedProminent).controlSize(.large)
            }
        } else {
            TimelineView(.periodic(from: Date(), by: 1)) { context in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Format.fullDay.string(from: context.date)).foregroundStyle(.secondary)
                            Text(Format.clock.string(from: context.date))
                                .font(.system(size: 54, weight: .semibold, design: .rounded)).monospacedDigit()
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 16)], spacing: 16) {
                            ForEach(people) { PunchCard(staff: $0, now: context.date) }
                        }
                    }
                    .padding(24)
                }
            }
        }
    }
}

struct PunchCard: View {
    @EnvironmentObject var store: Store
    let staff: Staff
    let now: Date

    var body: some View {
        let open = store.openShift(staff.id)
        let today = Calendar.current.startOfDay(for: now)
        // An overnight shift started yesterday still belongs on the card while it runs.
        let from = open.map { min(today, Calendar.current.startOfDay(for: $0.start)) } ?? today
        let shifts = store.data.shifts.filter { $0.staffID == staff.id && $0.start >= from }
        let sum = store.pay(for: shifts, now: now).values.reduce(ShiftPay(), +)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(staff.name).font(.title3.bold()).lineLimit(1)
                Spacer()
                status(open)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(Format.yen(sum.total)).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                Spacer()
                Text(Format.duration(sum.workMinutes)).monospacedDigit().foregroundStyle(.secondary)
            }
            note(open)
            HStack {
                if let open {
                    if open.isOnBreak {
                        big("休憩終わり") { store.endBreak(staff.id) }
                    } else {
                        big("休憩") { store.startBreak(staff.id) }
                    }
                    big("退勤") { store.clockOut(staff.id) }.buttonStyle(.borderedProminent).tint(.red)
                } else {
                    big("出勤") { store.clockIn(staff) }.buttonStyle(.borderedProminent)
                }
            }
            .controlSize(.large)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(nsColor: .separatorColor)))
    }

    private func big(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .accessibilityLabel("\(staff.name) \(title)")
    }

    private func status(_ open: Shift?) -> some View {
        let (text, color): (String, Color) =
            open == nil ? ("勤務外", .secondary) : open!.isOnBreak ? ("休憩中", .orange) : ("勤務中", .green)
        return HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.callout)
        }
    }

    @ViewBuilder private func note(_ open: Shift?) -> some View {
        if let open {
            if now.timeIntervalSince(open.start) > 16 * 3600 {
                Label("\(Format.day.string(from: open.start)) から出勤中。押し忘れなら勤務記録で直せます", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
            } else {
                Text("\(Format.time.string(from: open.start)) に出勤").font(.callout).foregroundStyle(.secondary)
            }
        } else {
            Text("時給 \(Format.yen(staff.hourlyWage))").font(.callout).foregroundStyle(.secondary)
        }
    }
}
