import SwiftUI

/// "Ako": this phone's owner. Their own doses, check-in, the unwell button and Apple Health.
struct MeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var health: HealthStore
    @State private var confirmUnwell = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        ScrollView {
            if let me = model.me {
                let d = Derived(me, now: model.now)
                VStack(spacing: 14) {
                    ErrorBanner()
                    ScreenTitle(me: me, subtitle: fmtDate(model.now))
                    doseCard(me, d)

                    VStack(spacing: 14) {
                        SectionTitle("Kumusta ka?")
                        if !size.isAccessibilitySize { MoodPicker(me: me, d: d) }
                        if let a = d.activeAlert {
                            Label(me.sharing.alerts ? "Na-abisuhan ang pamilya at \(fmtTime(a.event.date))" : "🔒 Private · Alert sharing is off.", systemImage: "bell.fill")
                                .font(.headline).foregroundStyle(Color.warnAmber)
                        } else {
                            BigButton(title: "Masama pakiramdam ko", systemImage: "exclamationmark.triangle.fill", color: .dangerRed) { confirmUnwell = true }
                        }
                        if size.isAccessibilitySize { MoodPicker(me: me, d: d) }
                    }
                    .card()

                    if let r = me.routine, let g = model.fam?.garden { RoutineCard(me: me, r: r, g: g) }

                    if !me.doses.isEmpty || !me.schedule.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle("Gamot · Last 7 days")
                            CareWeek(m: me)
                        }
                        .card()
                    }
                    HelpersCard(m: me)
                    RecordsList(me: me)
                    HealthCard(me: me)
                    Footer()
                }
                .padding(16)
                .confirmationDialog(me.sharing.alerts ? "Aabisuhan ang buong pamilya. Sigurado ka?" : "🔒 Private · Hindi maaabisuhan ang pamilya. Ituloy ang pag-log?", isPresented: $confirmUnwell, titleVisibility: .visible) {
                    Button("Oo, masama pakiramdam ko", role: .destructive) { model.unwell() }
                    Button("Hindi, okay lang ako", role: .cancel) {}
                }
            } else {
                ProgressView().padding(.top, 80)
            }
        }
        .background(IceBackground())
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await model.load(); await health.load() }
    }

    @ViewBuilder
    func doseCard(_ me: Member, _ d: Derived) -> some View {
        GlassHero(kind: .capsules, sticker: d.nextDue == nil && !d.schedule.isEmpty && d.activeAlert == nil ? "tapos-ngayon" : nil) {
            VStack(alignment: .leading, spacing: 11) {
                if let slot = d.nextDue {
                    Text(d.nextIsDue ? "Oras na ng gamot" : "Susunod na gamot")
                        .font(.title2.weight(.semibold)).tracking(-0.55)
                    Text(slot.label).font(.headline)
                    ForEach(slot.meds, id: \.self) { Text("\($0.name) \($0.dose)").font(.body) }
                    DoseButton(m: me, slot: slot)
                } else if d.schedule.isEmpty {
                    Text("Walang gamot na naka-schedule.").font(.title3)
                } else {
                    Label("Tapos na lahat ngayong araw", systemImage: "checkmark.seal.fill").font(.title2.weight(.semibold))
                }
                if !d.schedule.isEmpty {
                    Text("\(d.takenCount) of \(d.schedule.count) nainom today").font(.subheadline).foregroundStyle(Color.mutedInk)
                }
            }
        }
    }

}

struct MoodPicker: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var size
    let me: Member
    let d: Derived
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AdaptiveRow {
                mood("😊", "Mabuti", "mabuti", d)
                mood("😐", "Okay lang", "okay-lang", d)
                mood("😣", "Hindi maganda", "hindi-maganda", d)
            }
            Label(me.sharing.checkins ? "Makikita ng pamilya ang check-in mo." : "🔒 Private · Ikaw lang ang makakakita.", systemImage: "person.2.fill")
                .font(.footnote).foregroundStyle(Color.mutedInk)
        }
    }

    func mood(_ emoji: String, _ label: String, _ art: String, _ d: Derived) -> some View {
        let picked = d.moodEvent?.detail.hasPrefix(emoji) == true
        return Button { model.mood(emoji, label) } label: {
            let layout = size >= .xxLarge ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout(spacing: 4))
            layout { Image(art).resizable().scaledToFit().frame(width: 56, height: 56).accessibilityHidden(true); Text(label).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center).minimumScaleFactor(0.85) }
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, minHeight: size >= .xxLarge ? 64 : 100)
                .background(picked ? Color(rgb: 0xd8e7fa) : Color.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(picked ? Color.ink : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

struct HealthCard: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var health: HealthStore
    var me: Member

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Image(systemName: "heart.fill").foregroundStyle(.pink); SectionTitle("Apple Health") }
            if !health.available {
                Text("Apple Health isn't available on this device.").foregroundStyle(Color.mutedInk)
            } else if !health.connected {
                Text("Read your blood pressure, heart rate, steps and sleep from Apple Health, then choose to share them with the family.").foregroundStyle(Color.mutedInk)
                BigButton(title: "Connect Apple Health", systemImage: "heart.text.square") { Task { await health.connect() } }
            } else if let w = health.week {
                TileRow {
                    Tile(label: "Blood pressure", value: w.bp.last.map { "\($0.sys)/\($0.dia)" } ?? "—", sub: w.bp.last.map { fmtDate($0.date) } ?? "No readings",
                         tone: (w.bp.last.map { $0.sys >= 140 || $0.dia >= 90 } ?? false) ? .warnAmber : nil, spark: w.bp.map { Double($0.sys) }, inset: true)
                    Tile(label: "Heart rate", value: w.hr.last.map { "\(Int($0.value)) bpm" } ?? "—", sub: w.hr.last.map { "avg · " + dayName($0.date) } ?? "No data", spark: w.hr.map(\.value), inset: true)
                }
                TileRow {
                    Tile(label: "Sleep", value: w.sleep.last.map { String(format: "%.1f h", $0.value) } ?? "—", sub: w.sleep.last.map { Calendar.current.isDateInToday($0.date) ? "last night" : "night before " + fmtDay($0.date) } ?? "No data", spark: w.sleep.map(\.value), inset: true)
                    Tile(label: "Steps", value: w.steps.last.map { Int($0.value).formatted() } ?? "—", sub: w.steps.last.map { dayName($0.date) } ?? "No data", spark: w.steps.map(\.value), inset: true)
                }
                BigButton(title: me.sharing.vitals ? "Ibahagi sa pamilya (share)" : "Save to my record", systemImage: "arrow.up.heart.fill") {
                    model.run {
                        try await health.upload(member: me.id)
                        await MainActor.run { model.show(me.sharing.vitals ? "Shared your Apple Health week with the family." : "Saved. Your vitals stay private: only you can see them.") }
                    }
                }
                Text(me.sharing.vitals ? "Your family can see vitals you share. Change this in Privacy." : "🔒 Vitals sharing is off, so only you see these, even after saving.")
                    .font(.footnote).foregroundStyle(Color.mutedInk)
            } else {
                ProgressView()
            }
            if let s = health.status { Text(s).font(.footnote).foregroundStyle(Color.mutedInk) }
            if health.available {
                Divider()
                Button { Task { await health.seedDemo() } } label: {
                    Label("Seed demo data (synthetic, debug)", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Color.blueGrey).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(PressStyle())
                .disabled(health.busy)
            }
        }
        .card()
        .task { await health.load() }
    }
}

private func dayName(_ d: Date) -> String {
    Calendar.current.isDateInToday(d) ? "today" : Calendar.current.isDateInYesterday(d) ? "yesterday" : fmtDay(d)
}


private struct RecordsList: View {
    @EnvironmentObject private var model: AppModel
    let me: Member

    var body: some View {
        VStack(spacing: 0) {
            NavigationLink(value: MemberRoute(id: me.id, tab: .gamot)) {
                row("Gamot", "pills.fill", me.meds.count)
            }
            Divider()
            Button { model.scan(me) } label: {
                row("Scan prescription", "doc.viewfinder")
            }
            Divider()
            NavigationLink(value: MemberRoute(id: me.id)) {
                row("My overview", "person.text.rectangle.fill")
            }
            Divider()
            NavigationLink(value: MemberRoute(id: me.id, tab: .vitals)) {
                row("Vitals", "heart.fill")
            }
            Divider()
            NavigationLink(value: MemberRoute(id: me.id, tab: .privacy)) {
                row("Privacy", "lock.shield.fill")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20).padding(.vertical, 6)
        .background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    func row(_ title: String, _ symbol: String, _ count: Int? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.blueGrey).frame(width: 25)
            Text(title)
            Spacer(minLength: 0)
            if let count {
                Text("\(count)").font(.subheadline).padding(5)
                    .frame(minWidth: 28).background(Color(rgb: 0xe9eef6), in: Circle())
            }
            Image(systemName: "chevron.right").font(.subheadline).foregroundStyle(Color.mutedInk)
        }
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }
}
