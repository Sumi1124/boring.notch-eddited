import SwiftUI
import TimeCardCore

@main
struct TimeCardApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        Window("タイムカード", id: "main") {
            RootView()
                .environmentObject(store)
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .frame(minWidth: 820, minHeight: 540)
        }
        .defaultSize(width: 1000, height: 680)
    }
}

enum Page: String, CaseIterable, Identifiable {
    case punch, records, pay, staff, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .punch: return "打刻"
        case .records: return "勤務記録"
        case .pay: return "給料"
        case .staff: return "スタッフ"
        case .settings: return "設定"
        }
    }

    var icon: String {
        switch self {
        case .punch: return "clock"
        case .records: return "list.bullet.rectangle"
        case .pay: return "yensign.circle"
        case .staff: return "person.2"
        case .settings: return "gearshape"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @AppStorage("page") private var page = Page.punch

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: Binding(get: { page }, set: { page = $0 ?? page })) { p in
                Label(p.title, systemImage: p.icon).tag(p)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
        } detail: {
            Group {
                switch page {
                case .punch: PunchView(openStaff: { page = .staff })
                case .records: RecordsView()
                case .pay: PayView()
                case .staff: StaffView()
                case .settings: SettingsView()
                }
            }
            .navigationTitle(page.title)
        }
        .alert("お知らせ", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}

// MARK: Shared pieces

enum Format {
    private static func make(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = pattern
        return f
    }
    static let time = make("H:mm")
    static let day = make("M/d (E)")
    static let fullDay = make("yyyy年M月d日 (E)")
    static let csvDay = make("yyyy-MM-dd")
    static let clock = make("H:mm:ss")

    static func yen(_ value: Int) -> String {
        "¥" + value.formatted(.number.locale(Locale(identifier: "ja_JP")))
    }

    static func duration(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)分" : "\(minutes / 60)時間\(minutes % 60)分"
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 40)).foregroundStyle(.secondary)
            Text(title).font(.title3.bold())
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 8)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PeriodPicker: View {
    @EnvironmentObject var store: Store
    @Binding var offset: Int

    static func period(_ offset: Int, _ settings: PaySettings) -> PayPeriod {
        PayPeriod.containing(Date(), closingDay: settings.closingDay).moved(by: offset)
    }

    var body: some View {
        let period = Self.period(offset, store.data.settings)
        let range = period.range(closingDay: store.data.settings.closingDay)
        HStack(spacing: 10) {
            Button { offset -= 1 } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("前の月")
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "\(period.year)年\(period.month)月分").font(.headline)
                Text("\(Format.day.string(from: range.lowerBound)) 〜 \(Format.day.string(from: range.upperBound.addingTimeInterval(-1)))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(minWidth: 150, alignment: .leading)
            Button { offset += 1 } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("次の月")
                .disabled(offset >= 0)
        }
    }
}
