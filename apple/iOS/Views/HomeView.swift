import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var checkingIn = false

    private var greeting: String {
        switch Calendar.current.component(.hour, from: model.now) {
        case ..<12: "Magandang umaga"
        case 12: "Magandang tanghali"
        case 13..<18: "Magandang hapon"
        default: "Magandang gabi"
        }
    }

    var body: some View {
        ScrollView {
            if let fam = model.fam, let me = model.me {
                content(fam, me)
            } else if model.error == nil {
                ProgressView("Loading…").padding(.top, 80)
            } else {
                VStack { ErrorBanner() }.padding()
            }
        }
        .background(IceBackground())
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await model.load() }
    }

    @ViewBuilder
    func content(_ fam: FamilyResponse, _ me: Member) -> some View {
        let active = fam.members.filter { Derived($0, now: model.now).activeAlert != nil }
        let sharing = fam.members.filter { $0.sharing.checkins && !$0.hidden.checkins }
        let count = sharing.filter { member in
            member.events.contains { $0.type == "mood" && member.calendar.isDate($0.date, inSameDayAs: model.now) }
        }.count
        // Doses this viewer is being asked about come first.
        let relays = fam.members.filter { m in m.relay != nil && !active.contains { $0.id == m.id } }
            .sorted { ($0.relay!.youAsked ? 0 : 1) < ($1.relay!.youAsked ? 0 : 1) }
        let checkedIn = Derived(me, now: model.now).moodEvent != nil
        VStack(spacing: 14) {
            ScreenTitle(me: me, title: "\(greeting), \(me.short)", subtitle: fam.family.name)
            ErrorBanner()
            ForEach(active) { m in
                AlertBanner(m: m, d: Derived(m, now: model.now), showOpen: true)
            }
            ForEach(relays) { m in RelayCard(m: m, showOpen: true) }
            GlassHero {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Kumustahan").font(.title2.weight(.semibold)).tracking(-0.4)
                        Text(sharing.isEmpty ? "Private ang check-in ng lahat" : "\(count) sa \(sharing.count) nag-check in ngayon")
                            .font(.subheadline).foregroundStyle(Color.mutedInk).fixedSize(horizontal: false, vertical: true)
                    }
                    CheckInRow(members: sharing, now: model.now)
                    BigButton(title: checkingIn ? "Isara" : checkedIn ? "Palitan ang sagot" : "Mag-check in", prominent: !checkedIn) {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.35)) { checkingIn.toggle() }
                    }
                }
            }
            if checkingIn {
                MoodPicker(me: me, d: Derived(me, now: model.now)).card()
            }

            // A relative with a warning gets one card that says why. Active alerts already have the banner.
            if active.isEmpty, relays.isEmpty, let focus = fam.members.first(where: { Derived($0, now: model.now).level == .warn }) {
                FocusCard(m: focus, d: Derived(focus, now: model.now))
            }

            SectionTitle("Ang pamilya").padding(.horizontal, 6).padding(.top, 8)
            VStack(spacing: 0) {
                ForEach(fam.members) { m in
                    NavigationLink(value: MemberRoute(id: m.id)) {
                        MemberCard(m: m, d: Derived(m, now: model.now))
                    }
                    .buttonStyle(PressStyle())
                    if m.id != fam.members.last?.id { Divider().padding(.leading, 60) }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))

            if me.routine?.resting != true, let g = fam.garden { GardenCard(fam: fam, g: g) }
            ActivityFeed(fam: fam)
            InviteCard(fam: fam)
            Footer()
        }
        .foregroundStyle(Color.ink)
        .padding(16)
    }
}

/// Everyone who shares check-ins, with a green tick once they've answered today.
struct CheckInRow: View {
    var members: [Member]
    var now: Date
    var body: some View {
        HStack(spacing: 8) {
            ForEach(members.prefix(5)) { m in
                let done = m.events.contains { $0.type == "mood" && m.calendar.isDate($0.date, inSameDayAs: now) }
                Avatar(m: m, diameter: 40)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(done ? Color.okGreen : .white, lineWidth: 2))
                    .overlay(alignment: .bottomTrailing) {
                        if done {
                            Image(systemName: "checkmark.circle.fill").font(.subheadline)
                                .symbolRenderingMode(.palette).foregroundStyle(.white, Color.okGreen)
                                .offset(x: 5, y: 5)
                        }
                    }
                    .accessibilityHidden(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(m.short), \(done ? "nag-check in na" : "wala pang check-in")")
            }
        }
    }
}

/// Why this relative needs a look today, with the readings behind it.
struct FocusCard: View {
    var m: Member
    var d: Derived
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink(value: MemberRoute(id: m.id)) {
                HStack(spacing: 12) {
                    Avatar(m: m, diameter: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(m.short).font(.title3.weight(.semibold))
                        Text("Kailangan ng pansin ngayon").font(.subheadline).foregroundStyle(Color.mutedInk)
                    }
                    Spacer(minLength: 0)
                    Chip(text: d.level.status, color: d.level.color)
                }
                .contentShape(Rectangle())
            }
            Text(d.why).font(.body).fixedSize(horizontal: false, vertical: true)
            if !m.hidden.vitals {
                TileRow {
                    NavigationLink(value: MemberRoute(id: m.id, tab: .vitals)) {
                        Tile(label: "Blood pressure", value: d.bp.map { "\($0.sys)/\($0.dia)" } ?? "—",
                             sub: d.bpHigh ? "Mataas · 140/90 pataas" : "mmHg", icon: "waveform.path.ecg",
                             tone: d.bpHigh ? .warnAmber : nil, spark: m.bp.map { Double($0.sys) }, inset: true)
                    }
                    NavigationLink(value: MemberRoute(id: m.id, tab: .vitals)) {
                        Tile(label: "Heart rate", value: m.hr.last.map { "\(Int($0.value)) bpm" } ?? "—",
                             sub: "Resting", icon: "heart.fill", spark: m.hr.map(\.value), inset: true)
                    }
                }
            }
        }
        .buttonStyle(PressStyle())
        .card()
    }
}

struct MemberCard: View {
    var m: Member
    var d: Derived

    var body: some View {
        AdaptiveRow {
            HStack(spacing: 12) {
                Avatar(m: m, diameter: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.short + (m.isSelf ? " · Ako" : "")).font(.headline)
                    Text(m.hidden.meds ? "Gamot · 🔒 Private" : d.schedule.isEmpty ? "Walang schedule" : "Gamot · \(d.takenCount)/\(d.schedule.count) today")
                        .font(.subheadline).foregroundStyle(Color.mutedInk)
                    if m.hidden.vitals || m.hidden.checkins {
                        Label([m.hidden.vitals ? "Vitals" : nil, m.hidden.checkins ? "Check-in" : nil].compactMap { $0 }.joined(separator: ", ") + " · Private", systemImage: "lock.fill")
                            .font(.footnote).foregroundStyle(Color.mutedInk)
                    }
                    if !m.hidden.checkins, let mood = d.moodText { Text(mood).font(.footnote) }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 9) {
                Chip(text: d.level.status, color: d.level.color)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct AlertBanner: View {
    @EnvironmentObject var model: AppModel
    var m: Member
    var d: Derived
    var showOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: d.level.symbol).font(.title3).foregroundStyle(d.level.color)
                    .frame(width: 44, height: 44).background(d.level.color.opacity(0.11), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(d.title).font(.title3.weight(.semibold))
                    Text(d.why).foregroundStyle(Color.mutedInk)
                }
            }
            if let a = d.activeAlert {
                let others = (model.fam?.roster ?? []).filter { $0.id != m.id }.map(\.short)
                VStack(alignment: .leading, spacing: 8) {
                    Step(done: true, text: m.sharing.alerts ? "Family notified: \(others.joined(separator: ", "))" : "🔒 Private · Alert sharing is off", time: fmtTime(a.event.date))
                    if a.escalated {
                        Step(done: true, text: "No response yet: suggest a teleconsult")
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("…").bold().frame(width: 22)
                            Text("Suggests a teleconsult in ") + Text(timerInterval: Date.now...max(Date.now, a.deadline), countsDown: true).monospacedDigit().bold() + Text(" if no one responds")
                        }
                        .font(.subheadline)
                    }
                }
                if !m.isSelf {
                    BigButton(title: "Tatawagan ko si \(m.short)", systemImage: "phone.fill", color: .okGreen) { model.ack(m, alert: a.id) }
                }
                BigButton(title: "Request teleconsult", systemImage: "stethoscope", color: .blueGrey, prominent: false) { model.consult(m) }
                if showOpen {
                    NavigationLink(value: MemberRoute(id: m.id)) {
                        Text("Open \(m.short)'s page →").font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                    }
                }
            }
        }
        .card(d.level.color)
    }
}

struct Step: View {
    var done: Bool
    var text: String
    var time: String? = nil
    var body: some View {
        AdaptiveRow {
            Text(done ? "✓" : "…").bold().foregroundStyle(done ? Color.okGreen : .secondary).frame(width: 22)
            Text(text)
            Spacer()
            if let time { Text(time).foregroundStyle(Color.mutedInk) }
        }
        .font(.subheadline)
    }
}

struct ActivityFeed: View {
    @EnvironmentObject var model: AppModel
    var fam: FamilyResponse
    var body: some View {
        let feed = Array(fam.members.flatMap { m in m.events.map { (e: $0, m: m) } }.sorted { $0.e.date > $1.e.date }.prefix(8))
        VStack(alignment: .leading, spacing: 14) {
            HStack { SectionTitle("Balita sa pamilya"); LiveDot() }.padding(.horizontal, 6).padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                if feed.isEmpty {
                    HStack(spacing: 14) {
                        Sticker(name: "wala-pang-balita", size: 72)
                        Text("Wala pang balita ngayon. Lalabas dito ang mga tap mula sa relo at phone.").foregroundStyle(Color.mutedInk)
                    }
                    .padding(.vertical, 12)
                }
                ForEach(feed, id: \.e.id) { item in
                    NavigationLink(value: MemberRoute(id: item.m.id)) {
                        HStack(spacing: 12) {
                            Avatar(m: item.m, diameter: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                (Text(item.m.short).bold() + Text(" · " + feedText(item.e, item.m)))
                                    .foregroundStyle(item.e.type == "unwell" ? Color.dangerRed : Color.ink)
                                    .multilineTextAlignment(.leading)
                                Text(fmtTime(item.e.date) + (item.e.source == "watch" ? " · Apple Watch" : item.e.source == "widget" ? " · widget" : ""))
                                    .font(.footnote).foregroundStyle(Color.mutedInk)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    if item.e.id != feed.last?.e.id { Divider().padding(.leading, 52) }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            Text("Makikita mo lang ang pinili nilang ibahagi.").font(.footnote).foregroundStyle(Color.mutedInk).padding(.horizontal, 6)
        }
    }
}

struct InviteCard: View {
    @EnvironmentObject var model: AppModel
    var fam: FamilyResponse
    @State private var open = false
    @State private var name = ""
    @State private var relation = "Apo (grandchild)"
    @State private var avatar = "👦🏽"
    @State private var code = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { SectionTitle("Mag-imbita ng kapamilya"); Sticker(name: "pamilya", size: 72) }
            Text(fam.family.code).font(.system(.title, design: .monospaced).bold()).frame(maxWidth: .infinity)
                .padding(.vertical, 12).background(Color.inset, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text("Share this code. New members can change what they share in Privacy.")
                .font(.subheadline).foregroundStyle(Color.mutedInk)
            ShareLink(item: "Join \(fam.family.name) on Bantay Pamilya with code \(fam.family.code) (prototype).") {
                PillLabel(title: "Ibahagi ang code", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(PressStyle())
            if !open {
                Button("Simulate someone joining (demo)") { code = fam.family.code; open = true }
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.blueGrey)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                TextField("Name, e.g. Mark Santos", text: $name).font(.title3).insetField()
                Picker("Relation", selection: $relation) {
                    ForEach(["Apo (grandchild)", "Anak (child)", "Kapatid (sibling)", "Pamangkin (niece/nephew)", "Asawa (spouse)", "Caregiver"], id: \.self) { Text($0) }
                }
                FlowLayout {
                    ForEach(["👦🏽", "👧🏽", "🧑🏽", "👨🏽", "👩🏽", "🧓🏽"], id: \.self) { a in
                        Button { avatar = a } label: { Text(a).font(.title) }
                            .padding(4)
                            .background(avatar == a ? Color.blueGrey.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                TextField("Family code", text: $code).font(.title3.monospaced()).textInputAutocapitalization(.characters).insetField()
                BigButton(title: "Join \(fam.family.name)") {
                    let (n, r, a, c) = (name, relation, avatar, code)
                    model.run {
                        try await API.join(name: n, relation: r, avatar: a, code: c)
                        await MainActor.run {
                            model.show("\(n) joined \(fam.family.name). They share medicines, check-ins and alerts by default, not vitals.")
                            open = false; name = ""
                        }
                    }
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .card()
    }
}
