import SwiftUI

struct MemberPage: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dynamicTypeSize) private var size
    var route: MemberRoute
    @State private var tab: MemberTab = .overview
    @Namespace private var tabSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let m = model.member(route.id) {
                let d = Derived(m, now: model.now)
                ScrollView {
                    VStack(spacing: 14) {
                        header(m)
                        tabBar(m, d)
                        switch tab {
                        case .overview: OverviewTab(m: m, d: d) { tab = $0 }
                        case .gamot: if m.hidden.meds { LockedView(m: m, what: .meds) } else { GamotTab(m: m, d: d) }
                        case .vitals: if m.hidden.vitals { LockedView(m: m, what: .vitals) } else { VitalsTab(m: m, d: d) }
                        case .alerts: if m.hidden.alerts { LockedView(m: m, what: .alerts) } else { AlertsTab(m: m, d: d) }
                        case .brief: BriefTab(m: m, d: d)
                        case .privacy: PrivacyTab(m: m)
                        }
                        Footer()
                    }
                    .padding(16)
                }
                .background(IceBackground())
                .navigationTitle(m.short)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } // name is right below
                    ToolbarItem(placement: .topBarTrailing) { LiveDot() }
                }
                .refreshable { await model.load() }
            } else {
                ContentUnavailableView("Not found", systemImage: "person.fill.questionmark", description: Text("This family member isn't in the family anymore."))
            }
        }
        .onAppear { tab = route.tab }
        .onChange(of: route) { _, r in tab = r.tab } // deep link while a member page is already open
    }

    func header(_ m: Member) -> some View {
        HStack(spacing: 14) {
            if !size.isAccessibilitySize { Avatar(m: m, diameter: 64) }
            VStack(alignment: .leading, spacing: 4) {
                Text(m.name + (m.isSelf ? " · Ako" : "")).font(.title2.bold())
                Text([m.relation == m.short ? nil : m.relation, m.age.map { "\($0) taong gulang" }, m.place].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(Color.mutedInk)
                Label(m.hasWatch ? "Apple Watch" : "Phone", systemImage: m.hasWatch ? "applewatch" : "iphone")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.blueGrey)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.ink)
        .padding(.bottom, 4)
    }

    func tabBar(_ m: Member, _ d: Derived) -> some View {
        let tabs = MemberTab.allCases
        return Group {
            if size >= .xxLarge {
                Menu {
                    ForEach(tabs) { t in
                        Button { tab = t } label: { tabLabel(t, m, d) }
                    }
                } label: {
                    HStack {
                        tabLabel(tab, m, d)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                    }
                    .font(.headline).padding(.horizontal, 16).frame(minHeight: 56)
                    .foregroundStyle(.white).background(Color.ink, in: RoundedRectangle(cornerRadius: 18))
                }
                .accessibilityHint("Choose a section")
            } else {
                HStack(spacing: 2) {
                    ForEach(tabs) { t in
                        let locked = isLocked(t, m)
                        Button { tab = t } label: {
                            VStack(spacing: 5) {
                                Image(systemName: locked ? "lock.fill" : t.icon).font(.system(size: 17)).frame(height: 20)
                                    .overlay(alignment: .topTrailing) {
                                        if t == .alerts && d.activeAlert != nil { Circle().fill(Color.brand).frame(width: 9, height: 9).offset(x: 5, y: -3) }
                                    }
                                Text(t.short).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity, minHeight: 60)
                            .foregroundStyle(tab == t ? .white : Color.mutedInk)
                            .background { if tab == t { RoundedRectangle(cornerRadius: 19, style: .continuous).fill(Color.ink).matchedGeometryEffect(id: "tab", in: tabSpace) } }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(t.title + (locked ? " · Private" : ""))
                        .accessibilityAddTraits(tab == t ? .isSelected : [])
                    }
                }
                .padding(5)
                .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .animation(reduceMotion ? nil : .spring(duration: 0.3), value: tab)
            }
        }
    }

    func isLocked(_ t: MemberTab, _ m: Member) -> Bool {
        (t == .gamot && m.hidden.meds) || (t == .vitals && m.hidden.vitals) || (t == .alerts && m.hidden.alerts)
    }

    func tabLabel(_ t: MemberTab, _ m: Member, _ d: Derived) -> some View {
        let locked = isLocked(t, m)
        return HStack(spacing: 5) {
            Image(systemName: locked ? "lock.fill" : t.icon)
            Text(t.title)
            if t == .alerts && d.activeAlert != nil { Circle().fill(Color.brand).frame(width: 9, height: 9) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(t.title + (locked ? " · Private" : ""))
    }
}

// MARK: - Overview

struct OverviewTab: View {
    @EnvironmentObject var model: AppModel
    var m: Member
    var d: Derived
    var go: (MemberTab) -> Void

    var body: some View {
        VStack(spacing: 14) {
            if m.hidden.alerts {
                HStack(alignment: .top, spacing: 12) {
                    Text("🔒 Private").font(.headline)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Alerts are private").font(.title3.bold())
                        Text("\(m.short) has turned off alert sharing, so the family isn't notified when they feel unwell.").foregroundStyle(Color.mutedInk)
                    }
                }
                .card()
            } else if m.relay == nil || d.activeAlert != nil {
                AlertBanner(m: m, d: d)
            }
            if m.relay != nil { RelayCard(m: m) }

            TileRow {
                if m.hidden.meds { lockTile("Gamot ngayon", .meds) } else {
                    Button { go(.gamot) } label: {
                        Tile(label: "Gamot ngayon", value: d.schedule.isEmpty ? "Wala" : "\(d.takenCount)/\(d.schedule.count) nainom",
                             sub: d.nextDue.map { "\(d.nextIsDue ? "Due na" : "Susunod"): \($0.label)" } ?? (d.schedule.isEmpty ? "Walang schedule" : "Tapos na lahat ngayon"),
                             icon: "pills.fill", tone: d.nextIsDue ? .warnAmber : d.nextDue == nil && !d.schedule.isEmpty ? .okGreen : nil)
                    }
                }
                if m.hidden.checkins { lockTile("Pakiramdam", .checkins) } else {
                    Tile(label: "Pakiramdam", value: d.moodText ?? "Wala pa", sub: d.moodEvent.map { fmtTime($0.date) } ?? "Hindi pa nag-check in",
                         icon: "face.smiling", tone: d.moodEvent?.type == "unwell" ? .dangerRed : d.moodEvent != nil ? .okGreen : nil)
                }
            }
            .buttonStyle(PressStyle())
            if m.hidden.vitals { lockTile("Vitals", .vitals) } else {
                TileRow {
                    Button { go(.vitals) } label: {
                        Tile(label: "Blood pressure", value: d.bp.map { "\($0.sys)/\($0.dia)" } ?? "—",
                             sub: d.bp == nil ? "No readings yet" : d.bpHigh ? "Mataas · 140/90 pataas" : "Below 140/90",
                             icon: "waveform.path.ecg", tone: d.bpHigh ? .warnAmber : nil, spark: m.bp.map { Double($0.sys) })
                    }
                    Button { go(.vitals) } label: {
                        Tile(label: "Heart rate", value: m.hr.last.map { "\(Int($0.value)) bpm" } ?? "—",
                             sub: "Resting", icon: "heart.fill", spark: m.hr.map(\.value))
                    }
                }
                .buttonStyle(PressStyle())
                TileRow {
                    Button { go(.vitals) } label: {
                        Tile(label: "Tulog", value: m.sleep.last.map { String(format: "%.1f h", $0.value) } ?? "—",
                             sub: "Kagabi", icon: "bed.double.fill", spark: m.sleep.map(\.value))
                    }
                    Button { go(.vitals) } label: {
                        Tile(label: "Steps", value: m.steps.last.map { Int($0.value).formatted() } ?? "—",
                             sub: m.steps.isEmpty ? "No data yet" : "Avg \(Int(m.steps.map(\.value).reduce(0, +) / Double(m.steps.count)).formatted()) / day",
                             icon: "figure.walk", spark: m.steps.map(\.value))
                    }
                }
                .buttonStyle(PressStyle())
            }

            HelpersCard(m: m)

            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("Araw ni \(m.short)")
                DayTimeline(m: m, d: d)
            }
            .card()

            VStack(alignment: .leading, spacing: 10) {
                if !d.insights.isEmpty {
                    SectionTitle("Napansin namin ngayong linggo")
                    ForEach(d.insights, id: \.self) { i in
                        HStack(alignment: .top, spacing: 10) {
                            Text(i.icon).font(.title3)
                            Text(i.text).foregroundStyle(i.bad ? Color.dangerRed : .primary)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background((i.bad ? Color.dangerRed : Color.warnAmber).opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    Text("Patterns from simple rules, not a diagnosis.").font(.footnote).foregroundStyle(Color.mutedInk)
                } else {
                    SectionTitle("Medical ID")
                    if m.hidden.meds { Text("🔒 Private · \(m.short) doesn't share medical details.").foregroundStyle(Color.mutedInk) } else {
                        KV(key: "Conditions", value: m.conditions.isEmpty ? "None listed" : m.conditions.joined(separator: ", "))
                        KV(key: "Allergies", value: m.allergies ?? "—")
                        KV(key: "Medicines", value: m.meds.isEmpty ? "None" : m.meds.map(\.name).joined(separator: ", "))
                    }
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 10) {
                if let visit = m.nextVisit {
                    SectionTitle("Next consult")
                    Text(fmtDate(visit)).font(.title.bold())
                    Text("10:00 AM · Teleconsult with Dr. Reyes (sample)").foregroundStyle(Color.mutedInk)
                    BigButton(title: "Prepare visit brief", systemImage: "doc.text") { go(.brief) }
                }
                if !m.hidden.meds {
                    BigButton(title: "New prescription? Scan it", systemImage: "camera.fill", color: .brand, prominent: m.nextVisit == nil) { model.scan(m) }
                }
            }
            .card()
        }
    }

    func lockTile(_ label: String, _ what: ShareKey) -> some View {
        Tile(label: label, value: "Private", sub: "Hindi ibinabahagi ni \(m.short)", icon: "lock.fill")
    }
}

struct DayTimeline: View {
    var m: Member
    var d: Derived
    struct Item: Hashable { var time: Date; var icon: String; var text: String; var color: Color?; var watch: Bool }

    var body: some View {
        var items: [Item] = []
        if let bp = d.bp, m.calendar.isDateInToday(bp.date) {
            items.append(Item(time: bp.date, icon: "🩺", text: "BP reading \(bp.sys)/\(bp.dia)", color: d.bpHigh ? .warnAmber : nil, watch: false))
        }
        items += d.today.filter { $0.type != "consult" }.map {
            Item(time: $0.date, icon: eventIcon($0.type), text: feedText($0, m),
                 color: $0.type == "unwell" ? .dangerRed : ($0.type == "dose" || $0.type == "ack") ? .okGreen : nil, watch: $0.source == "watch")
        }
        items.sort { $0.time < $1.time }
        let upcoming = d.schedule.filter { d.taken[$0.time] == nil }

        return VStack(alignment: .leading, spacing: 12) {
            if items.isEmpty && upcoming.isEmpty {
                Text(m.hidden.meds && m.hidden.checkins ? "🔒 \(m.short) doesn't share daily activity." : "Nothing yet today.").foregroundStyle(Color.mutedInk)
            }
            ForEach(items, id: \.self) { i in
                AdaptiveRow {
                    Text(fmtTime(i.time)).font(.subheadline.monospacedDigit()).foregroundStyle(Color.mutedInk)
                    Text(i.icon)
                    Text(i.text).foregroundStyle(i.color ?? .primary)
                    Spacer(minLength: 0)
                    if i.watch { Image(systemName: "applewatch").foregroundStyle(Color.mutedInk) }
                }
            }
            ForEach(upcoming) { s in
                AdaptiveRow {
                    Text(s.label).font(.subheadline.monospacedDigit()).foregroundStyle(Color.mutedInk)
                    Text("○").foregroundStyle(Color.mutedInk)
                    Text(s.full).foregroundStyle(Color.mutedInk) + Text(" · scheduled").font(.footnote).foregroundStyle(Color.mutedInk)
                }
            }
        }
    }
}
