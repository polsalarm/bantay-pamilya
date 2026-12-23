import SwiftUI

// MARK: - Gamot

struct DoseButton: View {
    @EnvironmentObject private var model: AppModel
    let m: Member
    let slot: Slot
    var body: some View {
        BigButton(title: m.isSelf ? "Nainom ko na ✓" : "Mark as taken ✓", color: .okGreen, prominent: m.isSelf) {
            model.take(m, slot)
        }
        .disabled(model.savingDose)
    }
}

struct DoseSchedule: View {
    @EnvironmentObject private var model: AppModel
    var m: Member
    var d: Derived
    @State private var day = 0
    @Environment(\.dynamicTypeSize) private var size

    private var dayStrip: some View {
        HStack(spacing: 6) {
            ForEach((0...6).reversed(), id: \.self) { distance in
                let date = Calendar.current.date(byAdding: .day, value: -distance, to: model.now) ?? model.now
                Button { day = distance } label: {
                    VStack(spacing: 4) {
                        Text(fmtDay(date)).font(.footnote).opacity(0.8)
                        Text(date.formatted(.dateTime.day())).font(.title3.weight(.semibold))
                        Circle().fill(distance == 0 ? Color.brand : .clear).frame(width: 5, height: 5)
                    }
                    .frame(maxWidth: .infinity, minHeight: 74)
                    .foregroundStyle(day == distance ? Color.white : Color.ink)
                    .background(day == distance ? Color.ink : .white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel((distance == 0 ? "Today, " : "") + fmtDate(date))
                .accessibilityAddTraits(day == distance ? .isSelected : [])
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // All seven days fit on one row; only very large text needs to scroll.
            if size >= .xxLarge {
                ScrollView(.horizontal, showsIndicators: false) { dayStrip.frame(minWidth: 620) }.defaultScrollAnchor(.trailing)
            } else { dayStrip }
            if day == 0 {
                if d.schedule.isEmpty { Text("Walang gamot na naka-schedule.").card() }
                ForEach(d.schedule) { slot in
                    let current = d.nextDue?.time == slot.time
                    let done = d.taken[slot.time]
                    let due = done == nil && slot.time <= d.hm
                    VStack(alignment: .leading, spacing: 9) {
                        AdaptiveRow {
                            Text(slot.label).font(.title3.weight(.semibold))
                            if let done {
                                Chip(text: ISO8601DateFormatter.frac.date(from: done).map { "✓ Nainom \(fmtTime($0))" } ?? "✓ Nainom", color: .okGreen)
                            } else {
                                Chip(text: due ? "Due na" : current ? "Susunod" : "Mamaya", color: due ? .warnAmber : .mutedInk)
                            }
                        }
                        Text(slot.full).font(.body)
                        if done == nil && (m.isSelf || due) { DoseButton(m: m, slot: slot) }
                    }
                    .timelineCard(current: current)
                }
            } else {
                let history = m.doses.filter { $0.daysAgo == day }
                if history.isEmpty { Text("Walang dose record sa araw na ito.").card() }
                ForEach(history, id: \.self) { dose in
                    AdaptiveRow {
                        Text(fmtHM(dose.time)).font(.title3.weight(.semibold))
                        Chip(text: dose.taken ? "✓ Nainom" : "Walang log", color: dose.taken ? .okGreen : .mutedInk)
                    }.card()
                }
            }
        }
    }
}

struct GamotTab: View {
    @EnvironmentObject var model: AppModel
    var m: Member
    var d: Derived

    var body: some View {
        VStack(spacing: 14) {
            DoseSchedule(m: m, d: d)

            Button { model.scan(m) } label: {
                HStack(spacing: 14) {
                    Image(systemName: "doc.viewfinder").font(.title2).foregroundStyle(Color.blueGrey)
                        .frame(width: 52, height: 52).background(Color.inset, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("I-scan ang reseta").font(.title3.weight(.semibold)).foregroundStyle(Color.ink)
                        Text("AI reads it. You review each medicine before updating \(m.short)’s \(m.deviceName).")
                            .font(.subheadline).foregroundStyle(Color.mutedInk)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Color.mutedInk)
                }
                .card(.brand)
            }
            .buttonStyle(.plain)

            ForEach(m.meds) { x in MedCard(m: m, x: x) }

            if let adh = d.adherence {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Doses logged").foregroundStyle(Color.mutedInk)
                    Text("\(adh)%").font(.largeTitle.bold()).foregroundStyle(Color.ink)
                    Text("Naitala sa nakaraang 6 na araw").foregroundStyle(Color.mutedInk)
                }
                .card()
            }

            AdherenceGrid(m: m, d: d)
        }
    }
}

extension ISO8601DateFormatter {
    static let frac: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
}

struct MedCard: View {
    @EnvironmentObject var model: AppModel
    var m: Member
    var x: Med
    var body: some View {
        let daysLeft = x.left / max(1, x.times.count)
        let low = !x.isAsNeeded && x.days == nil && daysLeft <= 5
        let allergy = Allergy.warning(med: x.name, allergies: m.allergies, who: m.short)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Image(systemName: "pills.fill").foregroundStyle(Color.blueGrey)
                    .frame(width: 44, height: 44).background(Color.inset, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(x.name) \(x.dose)").font(.title3.weight(.semibold))
                    Text(x.purpose?.isEmpty == false ? x.purpose! : "—").foregroundStyle(Color.mutedInk)
                }
                Spacer()
                if x.isPrescription { Chip(text: "Bago", color: .blueGrey) }
            }
            FlowLayout {
                if x.isAsNeeded { Chip(text: "Kapag kailangan") }
                else { ForEach(x.times, id: \.self) { Chip(text: fmtHM($0), color: .blueGrey) } }
            }
            if !x.isAsNeeded {
                ProgressView(value: min(1, Double(x.left) / 30)).tint(low ? .dangerRed : .okGreen)
                HStack {
                    Text("\(x.left) natira")
                    Spacer()
                    Text(x.endsAt.map { "until \(fmtDate($0))" } ?? "\(daysLeft) araw pa").foregroundStyle(low ? Color.dangerRed : .secondary)
                }
                .font(.subheadline)
            }
            if let allergy {
                Text("🚫 \(allergy)").font(.subheadline).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.dangerRed.opacity(0.12), in: RoundedRectangle(cornerRadius: 12)).foregroundStyle(Color.dangerRed)
            }
            if low { BigButton(title: "Order refill (demo)", prominent: false) { model.show("Refill request is a demo; nothing was ordered.") } }
            if x.isPrescription {
                Button("Remove", role: .destructive) { model.removeMed(m, x) }.frame(maxWidth: .infinity, minHeight: 40)
            }
        }
        .card()
    }
}

/// Count complete days independently, so a gap never erases past progress.
struct CareWeek: View {
    var m: Member
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let history = Dictionary(grouping: m.doses, by: \.daysAgo)
        let complete = (0...6).reversed().filter { day in
            if day == 0 {
                return !m.schedule.isEmpty && m.schedule.allSatisfy { m.takenToday[$0.time] != nil }
            }
            guard let entries = history[day] else { return false }
            return entries.allSatisfy(\.taken)
        }
        // Keep yesterday's run visible while today's schedule is in progress.
        let start = complete.contains(0) ? 0 : 1
        let streak = (start...6).prefix { complete.contains($0) }.count
        VStack(alignment: .leading, spacing: 8) {
            if streak > 1 {
                HStack(spacing: 10) {
                    if streak == 7 { Sticker(name: "pitong-araw", size: 56) }
                    Label("\(streak) araw na sunod-sunod", systemImage: "heart.fill")
                        .font(.headline).foregroundStyle(Color.okGreen)
                }
            }
            HStack(spacing: 6) {
                ForEach((0...6).reversed(), id: \.self) { day in
                    VStack(spacing: 5) {
                        Image(systemName: complete.contains(day) ? "checkmark.circle.fill" : "circle")
                            .resizable().scaledToFit().frame(maxWidth: 36)
                            .foregroundStyle(complete.contains(day) ? Color.okGreen : Color(rgb: 0xbfcfe0))
                        Text(fmtDay(Calendar.current.date(byAdding: .day, value: -day, to: .now) ?? .now))
                            .font(.caption.weight(day == 0 ? .bold : .regular)).foregroundStyle(Color.mutedInk).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.5), value: complete)
            Text("Kumpletong log · \(complete.count) of 7 days")
                .font(.footnote).foregroundStyle(Color.mutedInk)
        }
    }
}

struct AdherenceGrid: View {
    var m: Member
    var d: Derived
    var body: some View {
        let days = Dictionary(grouping: m.doses, by: \.daysAgo).sorted { $0.key > $1.key }
        let rows = Array(Set(m.doses.map(\.time) + d.schedule.map(\.time))).sorted()
        if !days.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Last 7 days")
                ScrollView(.horizontal) {
                    Grid(horizontalSpacing: 6, verticalSpacing: 8) {
                        GridRow {
                            Text("")
                            ForEach(days, id: \.key) { Text(fmtDay($0.value[0].date)).font(.caption).foregroundStyle(Color.mutedInk) }
                            Text("Today").font(.caption.bold())
                        }
                        ForEach(rows, id: \.self) { t in
                            GridRow {
                                Text(fmtHM(t)).font(.caption).foregroundStyle(Color.mutedInk)
                                ForEach(days, id: \.key) { day in
                                    if let dose = day.value.first(where: { $0.time == t }) { dot(dose.taken ? "✓" : "○", dose.taken ? .okGreen : .secondary) }
                                    else { dot("–", .secondary) }
                                }
                                if d.schedule.contains(where: { $0.time == t }) { dot(d.taken[t] != nil ? "✓" : "·", d.taken[t] != nil ? .okGreen : .secondary) }
                                else { dot("–", .secondary) }
                            }
                        }
                    }
                }
                Text("✓ Nainom   ○ Walang log   – Walang schedule").font(.footnote).foregroundStyle(Color.mutedInk)
            }
            .card()
        }
    }
    func dot(_ s: String, _ c: Color) -> some View {
        Text(s).font(.caption.bold()).foregroundStyle(c == .secondary ? Color.mutedInk : Color.paper)
            .frame(minWidth: 28, minHeight: 28).background(c == .secondary ? Color.secondary.opacity(0.12) : c, in: Circle())
    }
}

// MARK: - Vitals

struct VitalsTab: View {
    var m: Member
    var d: Derived
    var body: some View {
        VStack(spacing: 14) {
            if m.bp.isEmpty && m.steps.isEmpty {
                Text("No readings yet. Connect Apple Health in the Ako tab.").foregroundStyle(Color.mutedInk).card()
            }
            if m.bp.count > 1, let bp = d.bp {
                VStack(alignment: .leading, spacing: 10) {
                    AdaptiveRow { SectionTitle("Blood pressure"); Chip(text: "\(bp.sys)/\(bp.dia) today", color: d.bpHigh ? .warnAmber : .okGreen) }
                    BPChart(data: m.bp)
                }
                .card()
            }
            vital("Resting heart rate", m.hr, unit: "bpm", warnAbove: 80)
            vital("Sleep", m.sleep, unit: "h", warnBelow: 5.5)
            vital("Steps", m.steps, unit: "", warnBelow: 1500)
            Text(m.vitalsSource == "healthkit"
                 ? "Source: Apple Health on \(m.short)'s iPhone (synthetic samples in the simulator)."
                 : "Source: Apple Health via \(m.short)'s \(m.hasWatch ? "iPhone and Watch" : "phone") (simulated readings).")
                .font(.footnote).foregroundStyle(Color.mutedInk)
        }
    }

    @ViewBuilder
    func vital(_ title: String, _ data: [Reading], unit: String, warnAbove: Double? = nil, warnBelow: Double? = nil) -> some View {
        if !data.isEmpty {
            let avg = data.map(\.value).reduce(0, +) / Double(data.count)
            VStack(alignment: .leading, spacing: 10) {
                AdaptiveRow {
                    SectionTitle(title)
                    Text("avg " + (unit == "h" ? String(format: "%.1f", avg) : Int(avg.rounded()).formatted()) + (unit.isEmpty ? "" : " \(unit)"))
                        .font(.subheadline).foregroundStyle(Color.mutedInk)
                }
                BarsChart(data: data, warnAbove: warnAbove, warnBelow: warnBelow)
            }
            .card()
        }
    }
}

// MARK: - Alerts

struct AlertsTab: View {
    @EnvironmentObject var model: AppModel
    var m: Member
    var d: Derived
    var showRules = true
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("Alert history")
            if d.alerts.isEmpty { Text("No alerts yet. When \(m.short) taps “Masama pakiramdam ko”, it shows here.").foregroundStyle(Color.mutedInk) }
            ForEach(d.alerts) { a in
                VStack(alignment: .leading, spacing: 6) {
                    Text("😣 Masama ang pakiramdam").font(.headline)
                    Text("\(fmtDate(a.event.date)) · \(fmtTime(a.event.date)) · from \(a.event.source == "watch" ? "watch ⌚" : a.event.source)")
                        .font(.subheadline).foregroundStyle(Color.mutedInk)
                    Group {
                        if let ack = a.ack {
                            Text("✓ \(ack.by.isEmpty ? "Family" : ack.by) responded at \(fmtTime(ack.date)) (\(max(1, Int(ack.date.timeIntervalSince(a.event.date))))s later)")
                        } else if a.escalated {
                            Text("⚠ No response: teleconsult suggested")
                        } else {
                            Text("Waiting for a response · teleconsult in ") + Text(timerInterval: Date.now...max(Date.now, a.deadline), countsDown: true).monospacedDigit()
                        }
                    }
                    .font(.subheadline)
                    if a.consult != nil { Text("🩺 teleconsult requested").font(.subheadline) }
                    if a.ack == nil && !m.isSelf {
                        BigButton(title: "Tatawagan ko", systemImage: "phone.fill", color: .okGreen) { model.ack(m, alert: a.id) }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((a.ack == nil ? Color.dangerRed : Color.okGreen).opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
            }
            if showRules {
                SectionTitle("Alert rules").padding(.top, 8)
                VStack(alignment: .leading, spacing: 8) {
                    Text("**Red:** \(m.short) taps “Masama pakiramdam ko” → everyone in the family is notified immediately.")
                    Text("**Escalation:** no response in 2 min (demo; 15 min in real life) → suggest a teleconsult.")
                    Text("**Missed dose:** not logged 30 min after its time → the first helper is asked, then the next one every 15 min, then the whole family. Times follow \(m.short)'s own clock.")
                    Text("**Amber:** a dose not logged, BP ≥ 140/90, or medicine running out within 5 days.")
                    Text("Rules are fixed and reviewable. AI never decides when to alert.")
                }
                .font(.subheadline)
            }
        }
        .card()
    }
}

// MARK: - Visit brief

struct BriefTab: View {
    @EnvironmentObject var model: AppModel
    var m: Member
    var d: Derived

    var questions: [String] {
        var q: [String] = []
        if d.bpHigh { q.append("Should the BP medicine change since BP is trending up?") }
        if d.missedCount > 0 { q.append("What should we do when a dose is missed?") }
        if d.insights.contains(where: { $0.icon == "😴" }) { q.append("Could poor sleep be affecting BP?") }
        if d.today.contains(where: { $0.type == "unwell" }) { q.append("Is today's “feeling unwell” related to the readings above?") }
        if q.isEmpty { q.append("Is the current treatment still right, or can anything be reduced?") }
        return q
    }

    var facts: [String] {
        var f: [String] = []
        if m.bp.count > 1, let first = m.bp.first, let bp = d.bp {
            f.append("BP went from \(first.sys)/\(first.dia) to \(bp.sys)/\(bp.dia); \(m.bp.filter { $0.sys >= 140 }.count) of \(m.bp.count) readings ≥ 140.")
        }
        if let a = d.adherence { f.append("\(a)% of doses taken; \(d.missedCount) missed.") }
        f += d.insights.map(\.text)
        if d.today.contains(where: { $0.type == "unwell" }) { f.append("Today: reported feeling unwell.") }
        return f
    }

    var medsText: String {
        m.meds.map { "\($0.name) \($0.dose) (\($0.isAsNeeded ? "as needed" : $0.times.map(fmtHM).joined(separator: ", ")))\($0.isPrescription ? " · new" : "")" }.joined(separator: "; ")
    }

    var plain: String {
        var s = "VISIT BRIEF (draft, needs a doctor's review) · \(fmtDate(.now))\nPatient: \(m.name)\(m.age.map { ", \($0)" } ?? "")\n"
        if !m.hidden.meds { s += "Conditions: \(m.conditions.joined(separator: ", "))\nAllergies: \(m.allergies ?? "—")\nMedicines: \(medsText)\n" }
        s += "\nLast 7 days:\n" + facts.map { "• \($0)" }.joined(separator: "\n")
        s += "\n\nQuestions for the doctor:\n" + questions.map { "• \($0)" }.joined(separator: "\n")
        s += "\n\nPrototype with synthetic data. Not medical advice."
        return s
    }

    var body: some View {
        if m.hidden.meds && m.hidden.vitals { LockedView(m: m, what: .meds) } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack { SectionTitle("Visit brief · \(fmtDate(.now))") }
                Chip(text: "Draft · needs a doctor's review", color: .warnAmber)
                KV(key: "Patient", value: m.name + (m.age.map { ", \($0)" } ?? "") + (m.conditions.isEmpty ? "" : " · \(m.conditions.joined(separator: ", "))"))
                if !m.hidden.meds {
                    KV(key: "Allergies", value: m.allergies ?? "—")
                    KV(key: "Medicines", value: m.meds.isEmpty ? "None" : medsText)
                }
                Text("Last 7 days").font(.headline).padding(.top, 6)
                ForEach(facts, id: \.self) { Text("• \($0)") }
                if m.hidden.meds || m.hidden.vitals { Text("🔒 Some details are private, so they're left out of this brief.").foregroundStyle(Color.mutedInk) }
                Text("Questions for the doctor").font(.headline).padding(.top, 6)
                ForEach(questions, id: \.self) { Text("• \($0)") }
                BigButton(title: "Request teleconsult with this brief", systemImage: "stethoscope", color: .blueGrey) { model.consult(m) }
                ShareLink(item: plain, subject: Text("Visit brief: \(m.name)")) {
                    PillLabel(title: "Share / print", systemImage: "square.and.arrow.up", prominent: false)
                }
                .buttonStyle(PressStyle())
                Text("Fixed-rule summary · Ipakita muna sa doktor.")
                    .font(.footnote).foregroundStyle(Color.mutedInk)
            }
            .card()
        }
    }
}

// MARK: - Privacy

struct PrivacyTab: View {
    @EnvironmentObject var model: AppModel
    var m: Member
    var body: some View {
        let others = (model.fam?.roster ?? []).filter { $0.id != m.id }
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(m.isSelf ? "What you share with the family" : "What \(m.short) shares with the family")
                ForEach(ShareKey.allCases) { key in
                    let on = m.sharing[key]
                    VStack(alignment: .leading, spacing: 6) {
                        AdaptiveRow {
                            Text(key.icon).font(.title2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(key.title).font(.headline)
                                Text(key.detail).font(.subheadline).foregroundStyle(Color.mutedInk)
                            }
                            Spacer()
                            if m.isSelf {
                                Toggle(key.title, isOn: Binding(get: { on }, set: { model.setSharing(key, $0) }))
                                    .labelsHidden().tint(.okGreen)
                            } else {
                                Chip(text: on ? "Shared" : "🔒 Private", color: on ? .okGreen : .secondary)
                            }
                        }
                        if m.isSelf && key == .alerts && !on {
                            Text("If this is off, no one is notified when you feel unwell.").font(.subheadline).padding(8)
                                .background(Color.warnAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(.vertical, 4)
                }
                Text(m.isSelf ? "Changes apply right away. Only you can change these." : "Only \(m.short) can change these. You're viewing as \(model.me?.short ?? "").")
                    .font(.footnote).foregroundStyle(Color.mutedInk)
            }
            .card()
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Who can see \(m.isSelf ? "your" : "\(m.short)'s") shared info")
                FlowChips(items: others.map { "\($0.avatar) \($0.short)" })
                Text("Everyone in \(model.fam?.family.name ?? "the family"). People outside the family never see anything.").font(.footnote).foregroundStyle(Color.mutedInk)
            }
            .card()
        }
    }
}

struct FlowChips: View {
    var items: [String]
    var body: some View {
        FlowLayout {
            ForEach(items, id: \.self) { Chip(text: $0, color: .blueGrey) }
        }
    }
}
