import WidgetKit
import SwiftUI
import AppIntents

@main
struct BantayWidgets: WidgetBundle {
    var body: some Widget {
        MemberWidget()
        FamilyWidget()
        NextMedWidget()
        UnwellLiveActivity()
    }
}

extension Color {
    static let brand = Color(red: 0.878, green: 0.278, blue: 0.357)
    static let ink = Color(red: 0.06, green: 0.065, blue: 0.08)
    static let ice = Color(red: 0.84, green: 0.9, blue: 0.97)
    static let steel = Color(red: 0.26, green: 0.34, blue: 0.43)
    static let okGreen = Color(red: 0.05, green: 0.39, blue: 0.29)
    static let warnAmber = Color(red: 0.52, green: 0.27, blue: 0)
    static let dangerRed = Color(red: 0.69, green: 0.10, blue: 0.18)
}
extension Level {
    var color: Color { switch self { case .ok: .okGreen; case .warn: .warnAmber; case .danger: .dangerRed } }
    var short: String { switch self { case .ok: "Okay"; case .warn: "Bantayan"; case .danger: "Needs help" } }
}

// MARK: - Member picker (widget configuration)

struct MemberEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Kapamilya"
    static var defaultQuery = MemberQuery()
    var id: String
    var name: String
    var avatar: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(avatar) \(name)") }
    static let lola = MemberEntity(id: "lola", name: "Lola Remedios", avatar: "👵🏽")
}

struct MemberQuery: EntityQuery {
    func all() async -> [MemberEntity] {
        (try? await API.family().roster.map { MemberEntity(id: $0.id, name: $0.name, avatar: $0.avatar) }) ?? [.lola]
    }
    func entities(for identifiers: [String]) async throws -> [MemberEntity] { await all().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [MemberEntity] { await all() }
    func defaultResult() async -> MemberEntity? { await all().first { $0.id == "lola" } ?? .lola }
}

struct SelectMemberIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Pumili ng kapamilya"
    static var description = IntentDescription("Whose status and medicines to show.")
    @Parameter(title: "Kapamilya") var member: MemberEntity?
    init() {}
    init(member: MemberEntity) { self.member = member }
}

// MARK: - Timeline

struct FamilyEntry: TimelineEntry {
    var date: Date
    var fam: FamilyResponse?
    var memberId: String
    var error: String?
    var member: Member? { fam?.members.first { $0.id == memberId } }
}

enum Loader {
    static func load(memberId: String) async -> FamilyEntry {
        do {
            let fam = try await API.family()
            return FamilyEntry(date: .now, fam: fam, memberId: memberId)
        }
        catch { return FamilyEntry(date: .now, fam: nil, memberId: memberId, error: error.localizedDescription) }
    }
    /// Refresh at the next dose time (status changes then) or in 15 minutes.
    static func policy(_ e: FamilyEntry) -> TimelineReloadPolicy {
        var next = Date.now.addingTimeInterval(15 * 60)
        if let m = e.member, let slot = m.schedule.first(where: { m.takenToday[$0.time] == nil && $0.time > nowHM(.now, m.calendar) }) {
            var c = m.calendar.dateComponents([.year, .month, .day], from: .now)
            c.hour = Int(slot.time.prefix(2)); c.minute = Int(slot.time.suffix(2))
            if let d = m.calendar.date(from: c), d < next { next = d }
        }
        // While a dose is being asked about, also refresh when the next person is asked.
        if let at = e.member?.relay?.next?.at, at > .now, at < next { next = at }
        return .after(next)
    }
}

struct MemberProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FamilyEntry { Sample.entry }
    func snapshot(for configuration: SelectMemberIntent, in context: Context) async -> FamilyEntry {
        context.isPreview ? Sample.entry : await Loader.load(memberId: configuration.member?.id ?? "lola")
    }
    func timeline(for configuration: SelectMemberIntent, in context: Context) async -> WidgetKit.Timeline<FamilyEntry> {
        let e = await Loader.load(memberId: configuration.member?.id ?? "lola")
        return .init(entries: [e], policy: Loader.policy(e))
    }
}

struct FamilyProvider: TimelineProvider {
    func placeholder(in context: Context) -> FamilyEntry { Sample.entry }
    func getSnapshot(in context: Context, completion: @escaping (FamilyEntry) -> Void) {
        Task { completion(context.isPreview ? Sample.entry : await Loader.load(memberId: "lola")) }
    }
    func getTimeline(in context: Context, completion: @escaping (WidgetKit.Timeline<FamilyEntry>) -> Void) {
        Task { let e = await Loader.load(memberId: "lola"); completion(.init(entries: [e], policy: .after(.now.addingTimeInterval(15 * 60)))) }
    }
}

// MARK: - Small: one member + "Nainom ko na ✓"

struct WidgetGlass: View {
    var body: some View {
        LinearGradient(colors: [.white, .ice], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                ContainerRelativeShape().stroke(Color.steel.opacity(0.42), lineWidth: 7).blur(radius: 9)
            }
    }
}

struct MemberWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "member", intent: SelectMemberIntent.self, provider: MemberProvider()) { e in
            MemberWidgetView(e: e)
                .padding(10)
                .foregroundStyle(Color.ink)
                .containerBackground(for: .widget) { WidgetGlass() }
        }
        .contentMarginsDisabled()
        .configurationDisplayName("Kapamilya")
        .description("One family member's status and next medicine, with a “Nainom ko na ✓” button.")
        .supportedFamilies([.systemSmall])
    }
}

struct MemberWidgetView: View {
    var e: FamilyEntry
    var body: some View {
        if let m = e.member {
            let d = Derived(m)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(m.avatar).font(.title3)
                    Text(m.short).font(.headline).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "cross.case").font(.title3).foregroundStyle(Color.steel)
                }
                Text(d.level == .danger ? "Masama pakiramdam" : d.level.short)
                    .font(.caption.bold()).foregroundStyle(d.level.color).lineLimit(1)
                Spacer(minLength: 0)
                if m.hidden.meds {
                    Text("🔒 Private").font(.caption).foregroundStyle(Color.steel)
                } else if let slot = d.nextDue {
                    Text((d.nextIsDue ? "Oras na · " : "Susunod · ") + slot.label).font(.caption2.bold()).foregroundStyle(d.nextIsDue ? Color.warnAmber : .steel)
                    Text(slot.names).font(.caption).lineLimit(1)
                    Button(intent: TakeDoseIntent(member: m.id, time: slot.time)) {
                        Text(m.isSelf ? "Nainom ko na ✓" : "Nainom na ✓")
                            .font(.caption.bold()).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color.ink, in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else if d.schedule.isEmpty {
                    Text("Walang schedule").font(.caption)
                } else {
                    // Fills the space the dose button leaves, so the done state doesn't look empty.
                    VStack(spacing: 5) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 34)).foregroundStyle(Color.okGreen)
                        Text("Tapos na lahat").font(.subheadline.bold())
                        Text("\(d.takenCount)/\(d.schedule.count) nainom ngayon").font(.caption).foregroundStyle(Color.steel)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                }
            }
            .widgetURL(URL(string: "bantaypamilya://member/\(m.id)"))
            .id("\(m.id)-\(d.takenCount)-\(d.nextDue?.time ?? "done")-\(d.level.rawValue)")
        } else {
            OfflineView(error: e.error)
        }
    }
}

// MARK: - Medium: the whole family

struct FamilyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "family", provider: FamilyProvider()) { e in
            FamilyWidgetView(e: e)
                .foregroundStyle(Color.ink)
                .containerBackground(for: .widget) { WidgetGlass() }
        }
        .configurationDisplayName("Pamilya")
        .description("The whole family at a glance.")
        .supportedFamilies([.systemMedium])
    }
}

struct FamilyWidgetView: View {
    var e: FamilyEntry
    var body: some View {
        if let fam = e.fam {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "cross.case").font(.title3).foregroundStyle(Color.steel)
                    Text(fam.family.name).font(.headline.bold())
                    Spacer()
                    Text(e.date, style: .time).font(.caption2).foregroundStyle(Color.steel)
                }
                HStack(alignment: .top, spacing: 6) {
                    ForEach(fam.members.prefix(4)) { m in
                        let d = Derived(m)
                        Link(destination: URL(string: "bantaypamilya://member/\(m.id)")!) {
                            VStack(spacing: 3) {
                                Text(m.avatar).font(.title).frame(width: 42, height: 42).background(.white.opacity(0.8), in: Circle())
                                Text(m.short).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
                                Text(d.level == .danger ? "😣 Tulong" : d.level.short)
                                    .font(.caption2.bold()).foregroundStyle(.white)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(d.level.color, in: Capsule())
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                Text(m.hidden.meds ? "🔒 Private" : d.schedule.isEmpty ? "💊 —" : "💊 \(d.takenCount)/\(d.schedule.count)")
                                    .font(.caption2).foregroundStyle(Color.steel)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        } else {
            OfflineView(error: e.error)
        }
    }
}

// MARK: - Lock Screen: next medicine

struct NextMedWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "nextmed", intent: SelectMemberIntent.self, provider: MemberProvider()) { e in
            NextMedView(e: e).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Susunod na gamot")
        .description("The next medicine, on the Lock Screen.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct NextMedView: View {
    @Environment(\.widgetFamily) var family
    var e: FamilyEntry
    var body: some View {
        let m = e.member
        let d = m.map { Derived($0) }
        let slot = m?.hidden.meds == false ? d?.nextDue : nil
        let fallback = m == nil ? "Offline" : m?.hidden.meds == true ? "🔒 Private" : m?.schedule.isEmpty == true ? "Walang schedule" : "✓ Tapos na lahat"
        switch family {
        case .accessoryInline:
            if let m, let slot { Text("💊 \(m.short) \(slot.label) · \(slot.names)") } else { Text(fallback) }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "pills.fill").font(.caption)
                    Text(slot.map { fmtHM($0.time).replacingOccurrences(of: " ", with: "\n") } ?? (m == nil ? "—" : m?.hidden.meds == true ? "🔒" : m?.schedule.isEmpty == true ? "—" : "✓")).font(.caption2.bold()).multilineTextAlignment(.center)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 1) {
                if let m, let slot, let d {
                    Text("\(m.avatar) \(m.short) · \(d.nextIsDue ? "Oras na" : slot.label)").font(.headline).widgetAccentable()
                    Text(slot.full).font(.caption).lineLimit(2)
                } else if let m {
                    Text("\(m.avatar) \(m.short)").font(.headline).widgetAccentable()
                    Text(fallback).font(.caption)
                } else {
                    Text("Bantay Pamilya").font(.headline)
                    Text("Offline").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct OfflineView: View {
    var error: String?
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "wifi.exclamationmark").foregroundStyle(Color.steel)
            Text("Bantay Pamilya").font(.caption.bold())
            Text("Can't reach the family server.").font(.caption2).foregroundStyle(Color.steel).multilineTextAlignment(.center)
        }
    }
}

// MARK: - Placeholder data for the widget gallery (synthetic)

enum Sample {
    static var entry: FamilyEntry {
        let share = Sharing(meds: true, vitals: true, checkins: true, alerts: true)
        let none = Sharing(meds: false, vitals: false, checkins: false, alerts: false)
        func mem(_ id: String, _ short: String, _ avatar: String, _ slots: [Slot], taken: [String: String] = [:]) -> Member {
            Member(id: id, name: short, short: short, relation: "", age: nil, avatar: avatar, place: nil, device: "phone", isSelf: false,
                   sharing: share, hidden: none, conditions: [], allergies: nil, meds: [], doses: [], schedule: slots, takenToday: taken,
                   bp: [], hr: [], sleep: [], steps: [], events: [], nextVisit: nil, vitalsSource: nil)
        }
        let s = [Slot(time: "08:00", meds: [SlotMed(id: nil, name: "Losartan", dose: "50mg", note: nil)]),
                 Slot(time: "20:00", meds: [SlotMed(id: nil, name: "Metformin", dose: "500mg", note: nil)])]
        let fam = FamilyResponse(family: FamilyInfo(name: "Pamilya Santos", code: "SANTOS-4821"), viewer: "ana", roster: [],
                                 members: [mem("lola", "Lola", "👵🏽", s, taken: ["08:00": ""]), mem("lolo", "Lolo Ben", "👴🏽", s),
                                           mem("tita", "Tita Baby", "👩🏽", s), mem("ana", "Ana", "👩🏻", [])])
        return FamilyEntry(date: .now, fam: fam, memberId: "lola")
    }
}
