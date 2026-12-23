import SwiftUI

/// A dose that isn't logged: who has been asked, and what this person can do about it.
struct RelayCard: View {
    @EnvironmentObject private var model: AppModel
    var m: Member
    var showOpen = false

    var body: some View {
        if let r = m.relay {
            let mine = r.by?.id == model.viewer
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Avatar(m: m, diameter: 48)
                    VStack(alignment: .leading, spacing: 5) {
                        if r.youAsked && r.status == "asked" { Chip(text: "Ikaw ang tinatanong", color: .ink, filled: true) }
                        Text("Hindi pa naka-log ang \(fmtHM(r.time)) na gamot \(m.isSelf ? "mo" : "ni \(m.short)")")
                            .font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        if let slot = m.schedule.first(where: { $0.time == r.time }) {
                            Text(slot.full).font(.subheadline).foregroundStyle(Color.mutedInk)
                        }
                    }
                }
                steps(r)
                if let clocks {
                    Label(clocks, systemImage: "clock").font(.subheadline).foregroundStyle(Color.mutedInk)
                }
                if m.isSelf {
                    BigButton(title: "Nainom ko na ✓") { model.answer(m, "dose") }
                } else {
                    if r.status == "asked" { BigButton(title: "Ako ang titingin", systemImage: "hand.raised.fill") { model.answer(m, "claim") } }
                    BigButton(title: "Nainom na niya ✓", prominent: r.status != "asked") { model.answer(m, "dose") }
                    if r.status == "claimed" && mine { BigButton(title: "Hindi pa nainom", prominent: false) { model.answer(m, "checked") } }
                }
                if showOpen {
                    NavigationLink(value: MemberRoute(id: m.id)) {
                        Text("Buksan ang page \(m.isSelf ? "ko" : "ni \(m.short)") →").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                if r.demo { Text("Demo: 30 segundo bawat hakbang (30 at 15 minuto sa totoo).").font(.footnote).foregroundStyle(Color.mutedInk) }
            }
            .card()
        }
    }

    /// One line per person asked, then who is next.
    @ViewBuilder
    private func steps(_ r: Relay) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(r.asked, id: \.self) { p in
                let answered = r.by?.id == p.id
                step(answered ? "checkmark.circle.fill" : "bell.fill", answered ? .okGreen : .warnAmber,
                     Text(answered ? result(r) : "Tinanong si \(p.id == model.viewer ? "ikaw" : p.short ?? "")".replacingOccurrences(of: "si ikaw", with: "ka")), p.at)
            }
            if r.everyone { step("person.3.fill", .warnAmber, Text("Tinanong ang buong pamilya"), nil) }
            if let by = r.by, !r.asked.contains(where: { $0.id == by.id }) { step("checkmark.circle.fill", .okGreen, Text(result(r)), by.at) }
            if let n = r.next, r.status == "asked" {
                step("hourglass", .mutedInk, Text("Susunod: \(n.id == model.viewer ? "ikaw" : n.short ?? "buong pamilya"), sa ")
                     + Text(timerInterval: Date.now...max(Date.now, n.at), countsDown: true).monospacedDigit().bold(), nil)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        if r.status == "checked" {
            Text("Kung hindi sigurado kung iinom pa, itanong muna sa doktor o pharmacist.").font(.subheadline).foregroundStyle(Color.mutedInk)
        }
    }

    private func result(_ r: Relay) -> String {
        let me = r.by?.id == model.viewer, name = r.by?.short ?? "Pamilya"
        return r.status == "checked" ? "Na-check \(me ? "mo" : "ni \(name)"): hindi pa nainom" : "\(me ? "Ikaw ang titingin" : "Titingnan ni \(name)")"
    }

    private func step(_ icon: String, _ color: Color, _ text: Text, _ time: Date?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).font(.subheadline).foregroundStyle(color).frame(width: 24)
            text.font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let time { Text(fmtTime(time)).font(.footnote).foregroundStyle(Color.mutedInk) }
        }
    }

    /// Shown only when the two people are on different clocks.
    private var clocks: String? {
        guard let me = model.me, me.id != m.id, me.zone.secondsFromGMT(for: model.now) != m.zone.secondsFromGMT(for: model.now) else { return nil }
        return "\(fmtHM(nowHM(model.now, m.calendar))) sa \(m.city) · \(fmtHM(nowHM(model.now, me.calendar))) sa \(me.city)"
    }
}

/// Who is asked, and in what order, when this member's dose isn't logged.
struct HelpersCard: View {
    @EnvironmentObject private var model: AppModel
    var m: Member

    var body: some View {
        let roster = model.fam?.roster ?? []
        let helpers = m.helpers ?? []
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Mga katuwang \(m.isSelf ? "ko" : "ni \(m.short)")")
            Text(!m.sharing.meds ? "Naka-private ang gamot, kaya walang tatanungin." : helpers.isEmpty
                 ? "Wala pa. Kapag hindi naka-log ang gamot, ang buong pamilya ang tatanungin."
                 : "Kapag hindi naka-log ang gamot, sila ang tatanungin, ayon sa pagkakasunod.")
                .font(.subheadline).foregroundStyle(Color.mutedInk)
            FlowLayout {
                if m.isSelf {
                    ForEach(roster.filter { $0.id != m.id }) { r in
                        Button { model.toggleHelper(m, r.id) } label: { pill(r, helpers.firstIndex(of: r.id)) }
                            .buttonStyle(PressStyle())
                            .accessibilityAddTraits(helpers.contains(r.id) ? .isSelected : [])
                    }
                } else {
                    ForEach(helpers.compactMap { id in roster.first { $0.id == id } }) { r in pill(r, helpers.firstIndex(of: r.id)) }
                }
            }
            if m.isSelf {
                Text("I-tap para idagdag o alisin. Ang una mong pinili ang unang tatanungin.").font(.footnote).foregroundStyle(Color.mutedInk)
                let helping = (model.fam?.members ?? []).filter { $0.helpers?.contains(m.id) == true }
                if !helping.isEmpty {
                    Label("Tinutulungan mo: \(helping.map(\.short).joined(separator: ", "))", systemImage: "heart.fill")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Color.okGreen)
                }
            } else if let me = model.me {
                let on = helpers.contains(me.id)
                BigButton(title: on ? "Alisin ako bilang katuwang" : "Tutulong ako kay \(m.short)", prominent: !on) { model.toggleHelper(m, me.id) }
            }
        }
        .card()
    }

    private func pill(_ r: RosterEntry, _ i: Int?) -> some View {
        HStack(spacing: 8) {
            Text(r.avatar)
            Text(r.short).font(.subheadline.weight(.semibold))
            if let i {
                Text("\(i + 1)").font(.footnote.bold()).foregroundStyle(.white).frame(width: 22, height: 22).background(Color.okGreen, in: Circle())
            } else {
                Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(Color.mutedInk)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 14).frame(minHeight: 48)
        .background(i == nil ? Color.inset : Color(rgb: 0xe5f1eb), in: Capsule())
    }
}
