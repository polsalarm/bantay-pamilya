import Foundation

// Status, alerts and insights from FIXED RULES (same as derive() in web/app/page.jsx).
// AI never decides when to alert.

enum Level: String { case ok, warn, danger }

struct AlertInfo: Identifiable, Hashable {
    var event: FamilyEvent
    var ack: FamilyEvent?
    var consult: FamilyEvent?
    var escalated: Bool
    var deadline: Date
    var id: String { event.id }
}

struct Insight: Hashable { var icon: String; var bad: Bool; var text: String }
struct LowMed: Hashable { var med: Med; var daysLeft: Int }

struct Derived {
    static let escalateAfter: TimeInterval = 120 // demo: 2 min (15 min in real life)

    var today: [FamilyEvent] = []
    var taken: [String: String] = [:]
    var schedule: [Slot] = []
    var nextDue: Slot?
    var morning: Slot?
    var moodEvent: FamilyEvent?
    var bp: BPReading?
    var bpHigh = false
    var alerts: [AlertInfo] = []
    var activeAlert: AlertInfo?
    var adherence: Int?
    var missedCount = 0
    var lowMeds: [LowMed] = []
    var insights: [Insight] = []
    var level = Level.ok
    var title = ""
    var why = ""

    var takenCount: Int { taken.count }
    var hm = "" // now, on the member's clock
    var nextIsDue: Bool { nextDue.map { $0.time <= hm } ?? false }
    var moodText: String? {
        guard let e = moodEvent else { return nil }
        return e.type == "unwell" ? "😣 Masama" : e.detail
    }

    init(_ m: Member, now: Date = .now) {
        let cal = m.calendar
        today = m.events.filter { cal.isDate($0.date, inSameDayAs: now) }
        taken = m.takenToday
        schedule = m.schedule
        let hm = nowHM(now, cal)
        self.hm = hm
        nextDue = schedule.first { taken[$0.time] == nil && $0.time <= hm } ?? schedule.first { taken[$0.time] == nil }
        morning = schedule.first
        let morningTaken = morning.flatMap { taken[$0.time] }
        moodEvent = today.first { $0.type == "mood" || $0.type == "unwell" }
        bp = m.bp.last
        bpHigh = bp.map { $0.sys >= 140 || $0.dia >= 90 } ?? false

        alerts = m.events.filter { $0.type == "unwell" }.map { a in
            let ack = m.events.first { $0.type == "ack" && $0.detail == a.id }
            let consult = m.events.first { $0.type == "consult" && $0.date > a.date }
            let deadline = a.date.addingTimeInterval(Derived.escalateAfter)
            return AlertInfo(event: a, ack: ack, consult: consult, escalated: ack == nil && now >= deadline, deadline: deadline)
        }
        activeAlert = alerts.first { $0.ack == nil && cal.isDate($0.event.date, inSameDayAs: now) }

        let takenDoses = m.doses.filter(\.taken).count
        adherence = m.doses.isEmpty ? nil : Int((Double(takenDoses) / Double(m.doses.count) * 100).rounded())
        missedCount = m.doses.count - takenDoses
        lowMeds = m.meds.filter { !$0.isAsNeeded && $0.days == nil && !$0.times.isEmpty }
            .map { LowMed(med: $0, daysLeft: $0.left / $0.times.count) }
            .filter { $0.daysLeft <= 5 }

        // Insights: simple rules over the synthetic week, only from data this viewer can see.
        var ins: [Insight] = []
        if m.bp.count == 7 {
            let after = m.doses.filter { $0.time >= "18:00" && !$0.taken }.compactMap { x -> BPReading? in
                let i = 6 - (x.daysAgo - 1); return m.bp.indices.contains(i) ? m.bp[i] : nil
            }
            let high = after.filter { $0.sys >= 140 }.count
            if !after.isEmpty && high > 0 { ins.append(Insight(icon: "📈", bad: false, text: "BP was above 140 on \(high) of \(after.count) mornings after a missed evening dose.")) }
        }
        if m.bp.count == 7 && m.sleep.count == 7 {
            let short = m.sleep.indices.filter { m.sleep[$0].value < 5.5 }
            let rest = m.sleep.indices.filter { m.sleep[$0].value >= 5.5 }
            if !short.isEmpty && !rest.isEmpty {
                let a = Int((Double(short.map { m.bp[$0].sys }.reduce(0, +)) / Double(short.count)).rounded())
                let b = Int((Double(rest.map { m.bp[$0].sys }.reduce(0, +)) / Double(rest.count)).rounded())
                if a - b >= 5 { ins.append(Insight(icon: "😴", bad: false, text: "After nights under 5.5h of sleep, morning BP averaged \(a) vs \(b) on other days.")) }
            }
        }
        if m.steps.count == 7 {
            let first = (m.steps[0].value + m.steps[1].value + m.steps[2].value) / 3
            let last = (m.steps[4].value + m.steps[5].value + m.steps[6].value) / 3
            if last < first * 0.8 { ins.append(Insight(icon: "👣", bad: false, text: "Steps are down \(Int(((1 - last / first) * 100).rounded()))% compared to early this week.")) }
        }
        for x in lowMeds {
            let refill = fmtDate(now.addingTimeInterval(Double(x.daysLeft) * 86400))
            ins.append(Insight(icon: "💊", bad: true, text: "\(x.med.name) runs out in \(x.daysLeft) days (\(x.med.left) left). Refill before \(refill)."))
        }
        insights = ins

        level = .ok; title = "Okay si \(m.short) ngayon"; why = "Walang babala (no warnings)."
        if let a = activeAlert {
            level = .danger
            title = "Masama ang pakiramdam ni \(m.short)"
            why = "Reported at \(fmtTime(a.event.date)) from \(m.hasWatch ? "their watch" : "their phone")" + (bpHigh && bp != nil ? ". BP this morning was high (\(bp!.sys)/\(bp!.dia))." : ".")
        } else if let r = m.relay {
            level = .warn
            title = "Hindi pa naka-log ang \(fmtHM(r.time)) na gamot \(m.isSelf ? "mo" : "ni \(m.short)")"
            why = relayWhy(r) + (bpHigh && bp != nil ? " Mataas din ang huling BP: \(bp!.sys)/\(bp!.dia)." : "")
        } else if bpHigh, let bp, let morning, morningTaken == nil, morning.time <= hm {
            level = .warn
            title = "Bantayan: \(m.short)'s BP is high and the morning dose isn't logged"
            why = "BP \(bp.sys)/\(bp.dia) this morning. The \(morning.label) medicines aren't marked as taken."
        } else if bpHigh, let bp {
            level = .warn
            title = "Bantayan: \(m.short)'s BP is trending up"
            why = "BP \(bp.sys)/\(bp.dia) this morning."
        } else if let low = lowMeds.first {
            level = .warn
            title = "\(m.short)'s \(low.med.name) is running out"
            why = "\(low.med.left) left, about \(low.daysLeft) days."
        }
    }
}

/// "Not logged" is all we know until someone has checked. Same wording as relayWhy() on the web.
func relayWhy(_ r: Relay) -> String {
    let by = r.by?.short ?? "Pamilya"
    switch r.status {
    case "checked": return "Na-check ni \(by): hindi pa nainom. Kung hindi sigurado kung iinom pa, itanong muna sa doktor o pharmacist."
    case "claimed": return "Tinitingnan na ni \(by)."
    default: return r.everyone ? "Tinanong na ang buong pamilya." : "Tinanong na si \(r.asked.compactMap(\.short).joined(separator: " at si "))."
    }
}

func feedText(_ e: FamilyEvent, _ m: Member) -> String {
    switch e.type {
    case "tasks": return "Natapos ang lahat ng gawain ngayon"
    case "cheer": return "Pinalakpakan ni \(e.by) 👏"
    case "claim": return "Titingnan ni \(e.by) ang \(fmtHM(e.detail)) na gamot"
    case "checked": return "Na-check ni \(e.by): hindi pa nainom ang \(fmtHM(e.detail)) na gamot"
    case "ack": return "\(e.by.isEmpty ? "Family" : e.by) is calling \(m.short)"
    case "dose" where e.detail.count == 5 && e.detail.contains(":"): return "\(e.label) (\(fmtHM(e.detail)))" + (e.byId?.isEmpty == false && e.byId != m.id ? " · ni-log ni \(e.by)" : "")
    case "rx": return e.label + (e.by.isEmpty ? "" : " by \(e.by)") + ": \(e.detail)"
    default: return e.label + (e.detail.isEmpty ? "" : " · \(e.detail)")
    }
}

func eventIcon(_ type: String) -> String {
    ["dose": "💊", "unwell": "😣", "snooze": "⏰", "rx": "🧾", "ack": "📞", "consult": "🩺", "mood": "🙂", "claim": "👀", "checked": "👀", "tasks": "🥭", "cheer": "👏"][type] ?? "•"
}
