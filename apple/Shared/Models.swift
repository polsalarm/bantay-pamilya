import Foundation

// Shapes returned by the web API (web/lib/view.js). All data is synthetic.

struct FamilyInfo: Codable, Hashable { var name: String; var code: String }
struct RosterEntry: Codable, Hashable, Identifiable { var id: String; var name: String; var short: String; var avatar: String }

struct FamilyResponse: Codable {
    var family: FamilyInfo
    var viewer: String
    var roster: [RosterEntry]
    var members: [Member]
    var garden: Garden? = nil
    var demoKey: String? = nil
}

/// "Punong Mangga": the tree the whole family grows (web/lib/tasks.js).
struct Garden: Codable, Hashable {
    struct Next: Codable, Hashable { var name: String; var at: Int }
    struct Detail: Codable, Hashable { var id, name: String; var at: Int? }
    struct Flower: Codable, Hashable {
        var member: String?
        var short, day: String
        var label: String { "\(member == nil ? "Kapamilya" : short), \(day)" }
    }
    var week: Int?
    var decor: [Detail]?
    var nextDecor, season: Detail?
    var flowers: [Flower]?
    var today: Int; var total: Int; var stage: Int; var name: String; var from: Int; var next: Next?
}
struct RoutineTask: Codable, Hashable, Identifiable {
    var id: String; var icon: String; var title: String; var note: String; var goal: Int; var count: Int; var auto: Bool; var done: Bool
}
/// `list` is only sent to the person themselves; others see the count.
struct Routine: Codable, Hashable {
    var done: Int; var total: Int; var allDone: Bool; var resting: Bool; var stickers: [String]
    var list: [RoutineTask]?
    var someOff: Bool?
}

struct Sharing: Codable, Hashable {
    var meds: Bool
    var vitals: Bool
    var checkins: Bool
    var alerts: Bool
    subscript(key: ShareKey) -> Bool {
        get { switch key { case .meds: meds; case .vitals: vitals; case .checkins: checkins; case .alerts: alerts } }
        set { switch key { case .meds: meds = newValue; case .vitals: vitals = newValue; case .checkins: checkins = newValue; case .alerts: alerts = newValue } }
    }
}

enum ShareKey: String, CaseIterable, Identifiable {
    case meds, vitals, checkins, alerts
    var id: String { rawValue }
    var icon: String { ["💊", "❤️", "🙂", "🔔"][Self.allCases.firstIndex(of: self)!] }
    var title: String { ["Medicines & conditions", "Vitals", "Daily check-ins", "Alerts"][Self.allCases.firstIndex(of: self)!] }
    var label: String { ["medicines", "vitals", "check-ins", "alerts"][Self.allCases.firstIndex(of: self)!] }
    var detail: String {
        switch self {
        case .meds: "Medicines, dose log, prescriptions, conditions and allergies."
        case .vitals: "Blood pressure, heart rate, sleep and steps."
        case .checkins: "How you're feeling each day (😊 😐 😣)."
        case .alerts: "When you tap “Masama pakiramdam ko”, the family is notified and can respond."
        }
    }
}

struct Med: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var dose: String
    var purpose: String?
    var times: [String]
    var left: Int
    var source: String
    var asNeeded: Bool?
    var days: Int?
    var endsAt: Date?
    var instructions: String?
    var isPrescription: Bool { source == "prescription" }
    var isAsNeeded: Bool { asNeeded ?? times.isEmpty }
}

struct Dose: Codable, Hashable { var date: Date; var daysAgo: Int; var time: String; var taken: Bool }
struct SlotMed: Codable, Hashable { var id: String?; var name: String; var dose: String; var note: String? }
struct Slot: Codable, Hashable, Identifiable {
    var time: String
    var meds: [SlotMed]
    var id: String { time }
    var label: String { fmtHM(time) }
    var names: String { meds.map(\.name).joined(separator: ", ") }
    var full: String { meds.map { "\($0.name) \($0.dose)" }.joined(separator: " + ") }
}
struct BPReading: Codable, Hashable { var date: Date; var sys: Int; var dia: Int }
struct Reading: Codable, Hashable { var date: Date; var value: Double }

struct FamilyEvent: Codable, Hashable, Identifiable {
    var id: String
    var member: String
    var type: String
    var label: String
    var detail: String
    var by: String
    var source: String
    var date: Date
    var byId: String? = nil
}

/// Who is being asked about a dose that isn't logged. Worked out on the server (web/lib/relay.js).
struct Relay: Codable, Hashable {
    struct Person: Codable, Hashable { var id: String?; var short: String?; var at: Date } // no id = the whole family
    var time: String
    var demo: Bool
    var status: String // asked | claimed | checked
    var asked: [Person]
    var everyone: Bool
    var next: Person?
    var by: Person?
    var youAsked: Bool
}

struct Member: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var short: String
    var relation: String
    var age: Int?
    var avatar: String
    var place: String?
    var device: String
    var isSelf: Bool
    var sharing: Sharing
    var hidden: Sharing
    var conditions: [String]
    var allergies: String?
    var meds: [Med]
    var doses: [Dose]
    var schedule: [Slot]
    var takenToday: [String: String]
    var bp: [BPReading]
    var hr: [Reading]
    var sleep: [Reading]
    var steps: [Reading]
    var events: [FamilyEvent]
    var nextVisit: Date?
    var vitalsSource: String?
    var timeZone: String? = nil
    var helpers: [String]? = nil
    var relay: Relay? = nil
    var routine: Routine? = nil

    /// The member's own clock: "8:00 AM" and "today" are theirs, not the viewer's.
    var zone: TimeZone { timeZone.flatMap(TimeZone.init(identifier:)) ?? TimeZone(identifier: "Asia/Manila")! }
    var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }
    /// "Lipa, Batangas" -> "Lipa", "Dubai (UTC+4)" -> "Dubai"
    var city: String {
        let p = place?.isEmpty == false ? place! : (zone.identifier.split(separator: "/").last.map(String.init) ?? "").replacingOccurrences(of: "_", with: " ")
        return p.components(separatedBy: ",")[0].components(separatedBy: " (")[0]
    }

    var hasWatch: Bool { device == "watch" }
    var deviceName: String { hasWatch ? "watch" : "phone" }
}

// MARK: - Prescription reading (POST /api/prescription)

struct RxMedicine: Codable, Hashable {
    var name: String
    var strength: String
    var quantity: Int?
    var instructions_original: String
    var times_per_day: Int
    var suggested_times: [String]
    var duration_days: Int?
    var purpose_tagalog: String
    var uncertain: Bool
    var uncertain_reason: String
}
struct RxResult: Codable, Hashable {
    var readable: Bool
    var doctor: String?
    var date: String?
    var medicines: [RxMedicine]
    var notes: String
}
struct RxRead: Codable { var mode: String; var reason: String?; var result: RxResult }

// MARK: - Formatting helpers (shared by app and widgets)

/// "20:00" -> "8:00 PM" in the phone's locale.
func fmtHM(_ hm: String) -> String {
    var c = DateComponents()
    c.hour = Int(hm.prefix(2)); c.minute = Int(hm.suffix(2))
    guard let d = Calendar.current.date(from: c) else { return hm }
    return d.formatted(date: .omitted, time: .shortened)
}

func nowHM(_ date: Date = .now, _ calendar: Calendar = .current) -> String {
    let c = calendar.dateComponents([.hour, .minute], from: date)
    return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
}

func fmtTime(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
func fmtDate(_ d: Date) -> String { d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
func fmtDay(_ d: Date) -> String { d.formatted(.dateTime.weekday(.abbreviated)) }

extension JSONDecoder {
    static let api: JSONDecoder = {
        let d = JSONDecoder()
        let frac = ISO8601DateFormatter(); frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let date = frac.date(from: s) ?? plain.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Bad date \(s)"))
        }
        return d
    }()
}
