import SwiftUI
import WatchKit
import UserNotifications

// MARK: - Dashboard sync
// Talks to the deployed web app's shared "main" family. For local dev use http://localhost:3000/api/events.
enum Dashboard {
    static let url = URL(string: "https://bantay-pamilya.vercel.app/api/events")!

    static func send(_ type: String, detail: String = "") {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["type": type, "detail": detail, "source": "watch"])
        URLSession.shared.dataTask(with: req) { _, _, error in
            if let error { print("Dashboard sync failed: \(error.localizedDescription)") }
        }.resume()
    }

    static func fetch() async -> Remote? {
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        do { return try JSONDecoder().decode(Remote.self, from: data) }
        catch { print("Dashboard decode failed: \(error)"); return nil }
    }
}

struct SlotMed: Codable, Hashable { var name: String; var dose: String }
struct Slot: Codable, Hashable, Identifiable {
    var time: String // "HH:MM"
    var meds: [SlotMed]
    var id: String { time }
    var label: String { Slot.format(time) }
    var hour: Int { Int(time.prefix(2)) ?? 0 }
    var minute: Int { Int(time.suffix(2)) ?? 0 }

    static func format(_ hm: String) -> String {
        var c = DateComponents(); c.hour = Int(hm.prefix(2)); c.minute = Int(hm.suffix(2))
        guard let d = Calendar.current.date(from: c) else { return hm }
        return d.formatted(date: .omitted, time: .shortened)
    }
}
struct NewMed: Codable, Hashable { var name: String; var dose: String; var times: [String] }
struct LastAdded: Codable, Hashable { var at: String; var meds: [NewMed] }
struct RemoteEvent: Codable { var id: String; var type: String; var by: String? }
struct Remote: Codable {
    var schedule: [Slot]
    var takenToday: [String: String]
    var scheduleVersion: Int
    var lastAdded: LastAdded?
    var events: [RemoteEvent]
}

// MARK: - Model

struct LogEntry: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var text: String
    var icon: String
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var log: [LogEntry] = [] { didSet { save() } }
    @Published var schedule: [Slot] = [] { didSet { save() } }
    @Published var taken: Set<String> = [] { didSet { save() } }
    @Published var mood: String? = nil
    @Published var caller: String? = nil
    @Published var newRx: LastAdded? = nil
    @Published var justTook: Slot? = nil
    @Published var online = false

    private var lastAckId: String? = nil
    private var lastVersion: Int { get { UserDefaults.standard.integer(forKey: "bl.version") } set { UserDefaults.standard.set(newValue, forKey: "bl.version") } }
    private var pollTask: Task<Void, Never>? = nil
    private let notifications = NotificationDelegate()

    private init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "bl.log"), let saved = try? JSONDecoder().decode([LogEntry].self, from: data) {
            log = saved.filter { Calendar.current.isDateInToday($0.date) }
        }
        if let data = d.data(forKey: "bl.schedule"), let saved = try? JSONDecoder().decode([Slot].self, from: data) {
            schedule = saved
        }
        if d.string(forKey: "bl.takenDay") == Store.todayKey, let saved = d.stringArray(forKey: "bl.taken") {
            taken = Set(saved)
        }
        if schedule.isEmpty { // first launch before the dashboard answers
            schedule = [Slot(time: "08:00", meds: [SlotMed(name: "Losartan", dose: "50mg")])]
        }
        notifications.setUp()
        startPolling()
    }

    private static var todayKey: String { Date.now.formatted(.iso8601.year().month().day()) }

    // The slot to show: the earliest one that is due and not taken, else the next upcoming one.
    var currentSlot: (slot: Slot, due: Bool)? {
        let now = Calendar.current.dateComponents([.hour, .minute], from: .now)
        let nowHM = String(format: "%02d:%02d", now.hour ?? 0, now.minute ?? 0)
        if let s = schedule.first(where: { !taken.contains($0.time) && $0.time <= nowHM }) { return (s, true) }
        if let s = schedule.first(where: { !taken.contains($0.time) }) { return (s, false) }
        return nil
    }

    private func startPolling() {
        pollTask = Task { [weak self] in
            var first = true
            while !Task.isCancelled {
                if let remote = await Dashboard.fetch() { self?.apply(remote, first: first) }
                else { self?.online = false }
                first = false
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func apply(_ r: Remote, first: Bool) {
        online = true
        if r.schedule != schedule { schedule = r.schedule }
        let merged = taken.union(r.takenToday.keys)
        if merged != taken { taken = merged }

        if r.scheduleVersion != lastVersion {
            let isFirstEver = lastVersion == 0
            lastVersion = r.scheduleVersion
            notifications.scheduleReminders(for: r.schedule)
            if !isFirstEver, let added = r.lastAdded {
                newRx = added
                log.insert(LogEntry(date: .now, text: "Bagong reseta: \(added.meds.map(\.name).joined(separator: ", "))", icon: "doc.text.fill"), at: 0)
                WKInterfaceDevice.current().play(.notification)
            }
        } else if first {
            notifications.scheduleReminders(for: r.schedule)
        }

        // Family response to the latest alert (events are newest first).
        var responder: (String, String)? = nil
        for e in r.events {
            if e.type == "unwell" { break }
            if e.type == "ack" { responder = (e.id, (e.by?.isEmpty == false ? e.by! : "Pamilya")); break }
        }
        if let (id, name) = responder {
            if id != lastAckId {
                lastAckId = id
                if !first { caller = name; WKInterfaceDevice.current().play(.notification) }
            }
        } else if !first {
            caller = nil
        }
    }

    func take(_ slot: Slot) {
        guard !taken.contains(slot.time) else { return }
        taken.insert(slot.time)
        log.insert(LogEntry(date: .now, text: "Nainom (\(slot.label)): \(slot.meds.map(\.name).joined(separator: ", "))", icon: "pills.fill"), at: 0)
        WKInterfaceDevice.current().play(.success)
        Dashboard.send("dose", detail: slot.time)
        justTook = slot
        Task { try? await Task.sleep(for: .seconds(2.5)); if justTook == slot { justTook = nil } }
    }

    func take(time: String) {
        if let slot = schedule.first(where: { $0.time == time }) { take(slot) }
    }

    func snooze(_ slot: Slot) {
        log.insert(LogEntry(date: .now, text: "Mamaya na (\(slot.label))", icon: "clock.fill"), at: 0)
        WKInterfaceDevice.current().play(.click)
        Dashboard.send("snooze", detail: slot.time)
        notifications.remindSoon(slot, after: 10 * 60)
    }

    func checkIn(_ emoji: String, _ label: String) {
        mood = emoji
        Dashboard.send("mood", detail: "\(emoji) \(label)")
        log.insert(LogEntry(date: .now, text: "Pakiramdam: \(emoji) \(label)", icon: "face.smiling"), at: 0)
        WKInterfaceDevice.current().play(.click)
    }

    func feelUnwell() {
        mood = "😣"
        caller = nil
        log.insert(LogEntry(date: .now, text: "Masama pakiramdam - na-abisuhan ang pamilya", icon: "exclamationmark.triangle.fill"), at: 0)
        WKInterfaceDevice.current().play(.notification)
        Dashboard.send("unwell")
    }

    func testReminder() {
        if let s = currentSlot?.slot { notifications.remindSoon(s, after: 5) }
    }

    func reset() {
        log = []; taken = []; mood = nil; caller = nil; newRx = nil
    }

    private func save() {
        let d = UserDefaults.standard
        if let data = try? JSONEncoder().encode(log) { d.set(data, forKey: "bl.log") }
        if let data = try? JSONEncoder().encode(schedule) { d.set(data, forKey: "bl.schedule") }
        d.set(Array(taken), forKey: "bl.taken")
        d.set(Store.todayKey, forKey: "bl.takenDay")
    }
}

// MARK: - Notifications

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()

    func setUp() {
        center.delegate = self
        let took = UNNotificationAction(identifier: "TAKEN", title: "Nainom ko na ✓", options: [])
        let later = UNNotificationAction(identifier: "LATER", title: "Mamaya (10 min)", options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: "DOSE", actions: [took, later], intentIdentifiers: [])])
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error { print("Notification permission error: \(error)") }
            print("Notifications allowed: \(granted)")
        }
    }

    private func content(for slot: Slot) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = "💊 Oras na ng gamot"
        c.subtitle = slot.label
        c.body = slot.meds.map { "\($0.name) \($0.dose)" }.joined(separator: "\n")
        c.sound = .default
        c.categoryIdentifier = "DOSE"
        c.userInfo = ["time": slot.time]
        return c
    }

    /// One repeating daily reminder per schedule time.
    func scheduleReminders(for schedule: [Slot]) {
        center.getPendingNotificationRequests { [center] pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("dose-") })
            for slot in schedule {
                var when = DateComponents(); when.hour = slot.hour; when.minute = slot.minute
                let req = UNNotificationRequest(identifier: "dose-\(slot.time)", content: self.content(for: slot),
                                                trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
                center.add(req)
            }
        }
    }

    func remindSoon(_ slot: Slot, after seconds: TimeInterval) {
        let req = UNNotificationRequest(identifier: "soon-\(slot.time)-\(UUID().uuidString.prefix(4))", content: content(for: slot),
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false))
        center.add(req)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let time = response.notification.request.content.userInfo["time"] as? String else { return }
        await MainActor.run {
            let store = Store.shared
            switch response.actionIdentifier {
            case "TAKEN": store.take(time: time)
            case "LATER": if let s = store.schedule.first(where: { $0.time == time }) { store.snooze(s) }
            default: break
            }
        }
    }
}

// MARK: - App

@main
struct BantayLolaApp: App {
    @StateObject private var store = Store.shared
    var body: some Scene {
        WindowGroup {
            TabView {
                DoseView()
                CheckInView()
                LogView()
            }
            .tabViewStyle(.verticalPage)
            .overlay {
                if let rx = store.newRx {
                    NewRxView(rx: rx) { store.newRx = nil }.transition(.opacity)
                } else if let caller = store.caller {
                    CallerView(name: caller) { store.caller = nil }.transition(.opacity)
                }
            }
            .animation(.easeInOut, value: store.caller)
            .animation(.easeInOut, value: store.newRx)
            .environmentObject(store)
        }
    }
}

// MARK: - Overlays

struct NewRxView: View {
    let rx: LastAdded
    let dismiss: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Label("Bagong reseta!", systemImage: "doc.text.fill")
                    .font(.headline)
                    .foregroundStyle(.purple)
                ForEach(rx.meds, id: \.self) { m in
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(m.name) \(m.dose)").font(.footnote.bold())
                        Text(m.times.isEmpty ? "Kapag kailangan" : m.times.map(Slot.format).joined(separator: " · "))
                            .font(.caption2)
                            .foregroundStyle(.cyan)
                    }
                }
                Text("Ipapaalala ko sa'yo, Lola.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Button("OK", action: dismiss)
                    .tint(.purple)
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6)
        .background(.black)
    }
}

struct CallerView: View {
    let name: String
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "phone.fill")
                .font(.system(size: 40))
                .foregroundStyle(.green)
            Text("Tatawag si \(name)")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text("Sandali lang, Lola.")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Button("OK", action: dismiss)
                .tint(.green)
                .buttonStyle(.borderedProminent)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }
}

// MARK: - Screen 1: Dose reminder

struct DoseView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let slot = store.justTook {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 50))
                        .foregroundStyle(.green)
                    Text("Salamat, Lola!").font(.headline)
                    Text("Nainom na ang \(slot.label) na gamot")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else if let (slot, due) = store.currentSlot {
                    HStack {
                        Text(due ? "Oras na · \(slot.label)" : "Susunod · \(slot.label)")
                            .font(.caption2)
                            .foregroundStyle(due ? .orange : .cyan)
                        Spacer()
                        Circle().fill(store.online ? .green : .gray).frame(width: 6, height: 6)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(slot.meds, id: \.self) { m in
                            Text("\(m.name) \(m.dose)")
                                .font(slot.meds.count > 2 ? .footnote.bold() : .headline)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        withAnimation(.spring) { store.take(slot) }
                    } label: {
                        Label("Nainom ko na", systemImage: "checkmark")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .tint(.green)
                    .buttonStyle(.borderedProminent)
                    if due {
                        Button("Mamaya") { store.snooze(slot) }
                            .buttonStyle(.bordered)
                    }
                } else {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.green)
                    Text("Tapos na lahat ngayong araw")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Screen 2: Check-in

struct CheckInView: View {
    @EnvironmentObject var store: Store
    @State private var alerted = false

    var body: some View {
        VStack(spacing: 10) {
            Text("Kumusta ka?")
                .font(.headline)
            HStack(spacing: 6) {
                mood("😊", "Mabuti")
                mood("😐", "Okay lang")
                mood("😣", "Hindi maganda")
            }
            if alerted {
                Label("Na-abisuhan na ang pamilya", systemImage: "bell.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            } else {
                Button {
                    store.feelUnwell()
                    withAnimation { alerted = true }
                } label: {
                    Text("Masama pakiramdam ko")
                        .font(.footnote.bold())
                        .frame(maxWidth: .infinity)
                }
                .tint(.red)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 4)
    }

    private func mood(_ emoji: String, _ label: String) -> some View {
        Button { store.checkIn(emoji, label) } label: {
            Text(emoji).font(.title2)
        }
        .buttonStyle(.bordered)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(store.mood == emoji ? Color.cyan : .clear, lineWidth: 2)
        )
    }
}

// MARK: - Screen 3: Today's schedule and log

struct LogView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        List {
            Section("Iskedyul ngayon") {
                ForEach(store.schedule) { slot in
                    HStack {
                        Image(systemName: store.taken.contains(slot.time) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(store.taken.contains(slot.time) ? .green : .secondary)
                        VStack(alignment: .leading) {
                            Text(slot.label).font(.footnote.bold())
                            Text(slot.meds.map(\.name).joined(separator: ", ")).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Tala") {
                if store.log.isEmpty {
                    Text("Wala pang tala").foregroundStyle(.secondary)
                }
                ForEach(store.log) { entry in
                    HStack(alignment: .top) {
                        Image(systemName: entry.icon).foregroundStyle(.cyan)
                        VStack(alignment: .leading) {
                            Text(entry.text).font(.footnote)
                            Text(entry.date, style: .time).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Demo") {
                Button("Test reminder in 5s") { store.testReminder() }
                Button("Reset demo", role: .destructive) { store.reset() }
            }
        }
    }
}
