import SwiftUI
import WidgetKit

@main
struct BantayPamilyaApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var health = HealthStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(health)
                .tint(.ink)
                .preferredColorScheme(.light)
                .onOpenURL { model.open($0) }
        }
    }
}

enum MemberTab: String, CaseIterable, Identifiable, Hashable {
    case overview, gamot, vitals, alerts, brief, privacy
    var id: String { rawValue }
    var icon: String { ["house.fill", "pills.fill", "heart.fill", "bell.fill", "doc.text.fill", "lock.fill"][Self.allCases.firstIndex(of: self)!] }
    /// Fits six tabs in one row.
    var short: String { ["Lahat", "Gamot", "Vitals", "Alerts", "Brief", "Privacy"][Self.allCases.firstIndex(of: self)!] }
    var title: String { ["Overview", "Gamot", "Vitals", "Alerts", "Visit brief", "Privacy"][Self.allCases.firstIndex(of: self)!] }
}

struct MemberRoute: Hashable { var id: String; var tab: MemberTab = .overview }

@MainActor
final class AppModel: ObservableObject {
    @Published var fam: FamilyResponse?
    @Published var error: String?
    @Published var now = Date()
    @Published var toast: String?
    @Published var flash = false
    @Published var savingDose = false
    @Published var reward = 0
    @Published var celebrating = false
    @Published var sticker: String?
    struct Prize: Equatable { var sticker: String; var level: String?; var news: String? = nil }
    @Published var prize: Prize?
    private(set) var gardenToast = false
    private var hideToast: Task<Void, Never>?
    @Published var viewer = Shared.viewer
    @Published var scanFor: Member?
    @Published var scanSample = false
    @Published var tab = 0
    @Published var homePath = NavigationPath()

    private var lastServer: String?
    private var lastEventId: String?
    private var widgetSignature = ""
    private var loop: Task<Void, Never>?

    init() {
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.load()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    var me: Member? { fam?.members.first(where: \.isSelf) }
    func member(_ id: String) -> Member? { fam?.members.first { $0.id == id } }

    func load() async {
        now = .now
        do {
            let server = Shared.server
            var next = try await API.family(viewer: viewer)
            guard next.viewer == viewer, server == Shared.server else { return }
            let newest = next.members.flatMap(\.events).max { $0.date < $1.date }?.id
            if lastEventId != nil, let newest, newest != lastEventId {
                flash = true
                Task { try? await Task.sleep(for: .seconds(1.6)); flash = false }
            }
            lastEventId = newest
            let old = lastServer == server && fam?.demoKey == next.demoKey && fam?.family.code == next.family.code ? fam : nil
            // Undo corrects the counts without taking away a milestone seen this session.
            if let before = old?.garden, var g = next.garden {
                if g.stage < before.stage {
                    g.stage = before.stage
                    g.name = before.name
                    g.from = before.from
                    g.next = before.next
                }
                if let decor = g.decor, let unlocked = before.decor, decor.count < unlocked.count {
                    g.decor = unlocked
                    g.nextDecor = before.nextDecor
                }
                next.garden = g
            }
            lastServer = server
            fam = next
            if let old, old.viewer == next.viewer { celebrate(from: old, to: next) }
            else { prize = nil }
            error = nil
            if let me = next.members.first(where: \.isSelf) { Shared.viewerShort = me.short }
            await LiveActivities.sync(next)
            // Reload widgets only when something they show changed.
            let sig = next.members.map { "\($0.id):\($0.events.first?.id ?? ""):\($0.takenToday.count):\($0.schedule.count):\($0.hidden):\($0.relay?.status ?? "")\($0.relay?.asked.count ?? 0)" }.joined()
            if sig != widgetSignature { widgetSignature = sig; WidgetCenter.shared.reloadAllTimelines() }
        } catch {
            if (error as? APIError)?.message.contains("Unknown viewer") == true { switchViewer("ana") }
            self.error = error.localizedDescription
        }
    }

    /// A new sticker or a taller tree since the last look. Never over an active alert.
    private func celebrate(from old: FamilyResponse, to next: FamilyResponse) {
        guard !next.members.contains(where: { Derived($0).activeAlert != nil || ($0.isSelf && $0.routine?.resting == true) }) else {
            prize = nil
            if gardenToast { toast = nil }
            celebrating = false
            sticker = nil
            return
        }
        func mine(_ f: FamilyResponse) -> [String] { f.members.first(where: \.isSelf)?.routine?.stickers ?? [] }
        let level = (next.garden?.stage ?? 0) > (old.garden?.stage ?? 0) ? next.garden?.name : nil
        let added = old.garden?.decor.flatMap { before in
            next.garden?.decor?.first { item in !before.contains { $0.id == item.id } }
        }
        let news = added.map { "Bagong dekorasyon: \($0.name)!" }
        if mine(next).count > mine(old).count, let new = mine(next).last {
            prize = Prize(sticker: new, level: level, news: news); reward += 1
        } else if let news {
            show(news)
            gardenToast = true
        } else if let level {
            show("Lumaki ang Punong Mangga: \(level) na siya!", thankYou: true, sticker: "pamilya")
            gardenToast = true
        }
    }
    func doTask(_ t: RoutineTask) {
        run {
            try await API.task(t.id, delta: t.done ? -1 : 1)
            if !t.done { await MainActor.run { self.reward += 1 } }
        }
    }
    func hideTask(_ id: String?) { run { try await API.task(id, off: id != nil) } }
    func cheer(_ m: Member) {
        run { try await API.event(member: m.id, type: "cheer"); self.show("Napalakpakan mo si \(m.short)!", thankYou: true, sticker: "salamat") }
    }

    func refresh() { Task { await load() } }

    func show(_ text: String, thankYou: Bool = false, sticker art: String? = nil) {
        hideToast?.cancel()
        gardenToast = false
        // No cute art while someone in the family needs help.
        let calm = !(fam?.members ?? []).contains { Derived($0).activeAlert != nil }
        celebrating = calm && thankYou
        sticker = calm ? art : nil
        if thankYou { reward += 1 }
        toast = text
        hideToast = Task {
            try? await Task.sleep(for: .seconds(thankYou ? 2.4 : 4))
            if !Task.isCancelled { toast = nil }
        }
    }

    func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { show(error.localizedDescription) }
            await load()
        }
    }

    // MARK: actions (same as the web dashboard)

    func ack(_ m: Member, alert: String) {
        guard let me else { return }
        run {
            try await API.event(member: m.id, type: "ack", detail: alert)
            self.show("Salamat, \(me.short)! Tatawagan mo si \(m.short).", thankYou: true)
        }
    }
    func consult(_ m: Member) {
        run { try await API.event(member: m.id, type: "consult", detail: "Visit brief attached") }
        show("Teleconsult request sent with the visit brief (demo; nothing was actually sent).")
    }
    func take(_ m: Member, _ slot: Slot) {
        guard !savingDose, m.takenToday[slot.time] == nil else { return }
        savingDose = true
        Task {
            defer { savingDose = false }
            do {
                try await API.event(member: m.id, type: "dose", detail: slot.time)
                show("Naitala ang \(slot.label) na gamot. Salamat!", thankYou: true, sticker: "nainom-na")
            } catch { show(error.localizedDescription) }
            await load()
        }
    }
    func mood(_ emoji: String, _ label: String) {
        guard let me else { return }
        run {
            try await API.event(member: me.id, type: "mood", detail: "\(emoji) \(label)")
            self.show("Salamat sa pag-check in, \(me.short)!", thankYou: true, sticker: emoji == "😣" ? nil : "salamat")
        }
    }
    func unwell() {
        guard let me else { return }
        run {
            try await API.event(member: me.id, type: "unwell")
            self.show(me.sharing.alerts ? "Na-abisuhan ang pamilya." : "🔒 Private · Hindi naabisuhan ang pamilya. Change alert sharing in Privacy.")
        }
    }
    /// Answer to the missed-dose relay: "claim", "checked" (not taken yet) or "dose".
    func answer(_ m: Member, _ type: String) {
        guard let me, let r = m.relay else { return }
        run {
            try await API.event(member: m.id, type: type, detail: r.time)
            switch type {
            case "claim": self.show("Salamat, \(me.short)! Alam na ng pamilya na ikaw ang titingin kay \(m.short).", thankYou: true)
            case "dose": self.show(m.isSelf ? "Naitala na. Salamat!" : "Naitala na nainom ni \(m.short) ang gamot.", thankYou: true)
            default: self.show("Naitala. Alam na ng pamilya.")
            }
        }
    }
    func toggleHelper(_ m: Member, _ id: String) {
        let now = m.helpers ?? []
        run { try await API.setHelpers(member: m.id, now.contains(id) ? now.filter { $0 != id } : now + [id]) }
    }
    func simulateMiss(_ m: Member) {
        run { try await API.simulateMiss(member: m.id); self.tab = 0; self.homePath = NavigationPath() }
    }
    func removeMed(_ m: Member, _ med: Med) { run { try await API.removeMed(member: m.id, id: med.id) } }
    func setSharing(_ key: ShareKey, _ on: Bool) {
        guard let me else { return }
        run { try await API.setSharing(member: me.id, [key.rawValue: on]) }
    }
    func switchViewer(_ id: String) {
        if id != viewer { fam = nil; toast = nil }
        viewer = id
        Shared.viewer = id
        lastEventId = nil
        homePath = NavigationPath()
        refresh()
    }
    func resetDemo() {
        run {
            try await API.resetDemo()
            await MainActor.run { self.lastServer = nil }
        }
        switchViewer("ana")
        show("Demo reset to the starting data.")
    }
    func scan(_ m: Member, sample: Bool = false) { scanSample = sample; scanFor = m }

    /// bantaypamilya://member/lola/gamot, bantaypamilya://scan-sample
    func open(_ url: URL) {
        guard url.scheme == "bantaypamilya" else { return }
        let parts = ([url.host ?? ""] + url.pathComponents.filter { $0 != "/" }).filter { !$0.isEmpty }
        tab = 0
        switch parts.first {
        case "member" where parts.count > 1:
            homePath = NavigationPath()
            homePath.append(MemberRoute(id: parts[1], tab: parts.count > 2 ? MemberTab(rawValue: parts[2]) ?? .overview : .overview))
        case "scan", "scan-sample":
            if let lola = member("lola") { scan(lola, sample: parts.first == "scan-sample") }
        case "me": tab = 1
        default: break
        }
    }
}

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView(selection: $model.tab) {
            NavigationStack(path: $model.homePath) {
                HomeView()
                    .navigationDestination(for: MemberRoute.self) { MemberPage(route: $0) }
            }
            .tint(.ink)
            .tabItem { Label("Pamilya", systemImage: "house.fill") }
            .tag(0)

            NavigationStack {
                if let me = model.me {
                    ScrollView {
                        VStack(spacing: 12) {
                            ScreenTitle(me: me, subtitle: "Gamot")
                            ErrorBanner()
                            GamotTab(m: me, d: Derived(me, now: model.now))
                            Footer()
                        }.padding()
                    }
                    .background(IceBackground())
                    .toolbar(.hidden, for: .navigationBar)
                } else { ErrorBanner() }
            }
            .tint(.ink)
            .tabItem { Label("Gamot", systemImage: "pills.fill") }
            .tag(3)

            NavigationStack {
                MeView()
                    .navigationDestination(for: MemberRoute.self) { MemberPage(route: $0) }
            }
            .tint(.ink)
            .tabItem { Label("Ako", systemImage: "person.crop.circle.fill") }
            .tag(1)

            NavigationStack { SettingsView() }
                .tint(.ink)
            .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .tint(.brand) // selected tab in rose, like the original tab bar; content stays .ink
        .overlay(alignment: .bottom) {
            if let t = model.toast {
                HStack(spacing: 12) {
                    if let art = model.sticker {
                        Sticker(name: art, size: 56).id(model.reward)
                    } else if model.celebrating {
                        ThankYouLight().id(model.reward)
                    }
                    Text(t).font(.headline).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(.white)
                .padding(16)
                .background(Color.ink, in: RoundedRectangle(cornerRadius: 25))
                .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
                .padding(.horizontal, 16)
                .padding(.bottom, 96) // sits above the tab bar
                .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
                .onTapGesture { model.toast = nil }
                .allowsHitTesting(!model.gardenToast)
            }
        }
        .overlay { if let p = model.prize { PrizeView(prize: p) { model.prize = nil } } }
        .sensoryFeedback(.success, trigger: model.reward)
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: model.toast)
        .onChange(of: model.toast) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
        .sheet(item: $model.scanFor) { m in
            RxScanView(member: m, viewerName: model.me?.short ?? "", autoSample: model.scanSample)
        }
    }
}

private struct ThankYouLight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false
    var body: some View {
        Image(systemName: "heart.fill")
            .font(.title)
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(Color.brand, in: Circle())
            .shadow(color: Color.brand.opacity(lit ? 0.75 : 0.25), radius: lit ? 12 : 4)
            .scaleEffect(reduceMotion || lit ? 1 : 0.65)
            .rotationEffect(.degrees(reduceMotion || lit ? 0 : -20))
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.58, bounce: 0.44)) { lit = true }
            }
    }
}
