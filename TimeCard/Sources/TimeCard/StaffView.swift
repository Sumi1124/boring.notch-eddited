import AppKit
import SwiftUI
import TimeCardCore

struct StaffView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Staff?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(store.activeStaff.count)人").foregroundStyle(.secondary)
                Spacer()
                Button { editing = Staff() } label: { Label("スタッフを追加", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("staff-add")
            }
            .padding()
            Divider()
            if store.data.staff.isEmpty {
                EmptyState(icon: "person.2", title: "スタッフがいません", message: "名前・時給・交通費を登録してください。")
            } else {
                List {
                    ForEach(store.activeStaff) { row($0) }
                    let archived = store.data.staff.filter(\.archived)
                    if !archived.isEmpty {
                        Section("非表示") { ForEach(archived) { row($0) } }
                    }
                }
            }
        }
        .sheet(item: $editing) { StaffEditor(staff: $0) }
    }

    private func row(_ staff: Staff) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(staff.name).font(.title3.bold())
                Text("時給 \(Format.yen(staff.hourlyWage))・交通費 \(Format.yen(staff.transportPerDay))/日").foregroundStyle(.secondary)
            }
            Spacer()
            Button(staff.archived ? "元に戻す" : "非表示") {
                var s = staff
                s.archived.toggle()
                store.save(s)
            }
            .help("非表示にしても、勤務記録と給料は残ります")
            Button("編集") { editing = staff }
        }
        .padding(.vertical, 6)
    }
}

struct StaffEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var staff: Staff

    private var name: String { staff.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool {
        !name.isEmpty && (1...1_000_000).contains(staff.hourlyWage) && (0...1_000_000).contains(staff.transportPerDay)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                TextField("名前", text: $staff.name)
                TextField("時給 (円)", value: $staff.hourlyWage, format: .number)
                TextField("交通費 (円/日)", value: $staff.transportPerDay, format: .number)
                Text("時給の変更は、次の出勤から反映されます。").font(.callout).foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("キャンセル") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") {
                    guard valid else { return }
                    staff.name = name
                    store.save(staff)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction).disabled(!valid)
                .accessibilityIdentifier("staff-save")
            }
            .padding(20)
        }
        .frame(width: 400, height: 290)
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store

    private func bind<T>(_ key: WritableKeyPath<PaySettings, T>) -> Binding<T> {
        Binding(get: { store.data.settings[keyPath: key] }, set: { value in
            var s = store.data.settings
            s[keyPath: key] = value
            store.update(s)
        })
    }

    var body: some View {
        Form {
            Section("給料の計算") {
                Toggle("残業の割増 (1日8時間を超えた分 +25%)", isOn: bind(\.overtimeEnabled))
                Toggle("深夜の割増 (22時〜翌5時 +25%)", isOn: bind(\.nightEnabled))
                Picker("締め日", selection: bind(\.closingDay)) {
                    ForEach([5, 10, 15, 20, 25], id: \.self) { Text("毎月\($0)日").tag($0) }
                    Text("月末").tag(31)
                }
            }
            Section {
                Text("1分単位で計算し、1回の勤務ごとに1円未満を切り上げます。変更は未払いの勤務すべてに反映され、支払い済みの金額は変わりません。")
                Text("週40時間超・月60時間超・休日の割増、税金、社会保険は計算に入っていません。")
            }
            .foregroundStyle(.secondary)
            Section("データ") {
                LabeledContent("このMacの中だけに保存しています") {
                    Button("保存場所を開く") {
                        try? FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(store.folder)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
