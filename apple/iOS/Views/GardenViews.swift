import SwiftUI

/// The family's mango tree. It only ever grows; one mango for each task finished today.
struct MangoTree: View {
    let g: Garden
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let crown: [(CGFloat, CGFloat, CGFloat)] = [(112, 96, 38), (188, 94, 38), (150, 104, 42), (128, 62, 36), (174, 62, 36), (150, 40, 32)]
    private static let fruit: [(CGFloat, CGFloat)] = [(150, 92), (118, 112), (184, 108), (138, 62), (172, 74), (104, 84), (196, 82), (152, 122), (126, 88), (166, 100), (150, 40), (186, 58)]

    var body: some View {
        let scale: CGFloat = [0.001, 0.4, 0.62, 0.82, 1][min(max(g.stage, 0), 4)]
        ZStack {
            Ellipse().fill(Color(rgb: 0xb9cce2).opacity(0.7)).frame(width: 192, height: 26).position(x: 150, y: 200)
            Ellipse().fill(Color(rgb: 0x8a6a50)).frame(width: 88, height: 18).position(x: 150, y: 197)
            if g.stage == 0 { Ellipse().fill(Color(rgb: 0xe8a832)).frame(width: 26, height: 18).position(x: 150, y: 190) }
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: 141, y: 198))
                    p.addCurve(to: CGPoint(x: 138, y: 112), control1: CGPoint(x: 144, y: 160), control2: CGPoint(x: 143, y: 140))
                    p.addLine(to: CGPoint(x: 150, y: 128)); p.addLine(to: CGPoint(x: 164, y: 108))
                    p.addCurve(to: CGPoint(x: 160, y: 198), control1: CGPoint(x: 158, y: 140), control2: CGPoint(x: 157, y: 160))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Color(rgb: 0x8a5a3a), Color(rgb: 0x5f3b25)], startPoint: .leading, endPoint: .trailing))
                ForEach(Self.crown.indices, id: \.self) { i in
                    let c = Self.crown[i]
                    Circle().fill(RadialGradient(colors: [Color(rgb: 0x5fc59a), Color(rgb: 0x17785a)], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: c.2 * 1.5))
                        .frame(width: c.2 * 2, height: c.2 * 2).position(x: c.0, y: c.1)
                }
                ForEach(0..<min(g.today, Self.fruit.count), id: \.self) { i in
                    Image("mabuti").resizable().scaledToFit().frame(width: 32, height: 32)
                        .position(x: Self.fruit[i].0, y: Self.fruit[i].1)
                        .transition(reduceMotion ? .opacity : .scale)
                }
            }
            .frame(width: 300, height: 220)
            .scaleEffect(scale, anchor: UnitPoint(x: 0.5, y: 0.9))
        }
        .frame(width: 300, height: 220)
        .animation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.4), value: g)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Punong Mangga: \(g.name), \(g.today) mangga ngayong araw")
    }
}

struct TreeMeter: View {
    let g: Garden
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(g.name).font(.title3.weight(.semibold))
                Spacer()
                Text("\(g.today) mangga ngayon").font(.subheadline).foregroundStyle(Color.mutedInk)
            }
            GeometryReader { geo in
                let part = g.next.map { CGFloat(g.total - g.from) / CGFloat(max(1, $0.at - g.from)) } ?? 1
                Capsule().fill(Color(rgb: 0xd5e1ee))
                Capsule().fill(LinearGradient(colors: [Color(rgb: 0xffc53d), Color(rgb: 0xf08c1a)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(12, geo.size.width * part))
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            Text(g.next.map { "\($0.at - g.total) gawain na lang, \($0.name) na! Hindi ito nalalanta." } ?? "Hitik sa bunga! Salamat sa buong pamilya.")
                .font(.footnote).foregroundStyle(Color.mutedInk)
        }
    }
}

/// Home: the tree, and how everyone is doing. No ranking.
struct GardenCard: View {
    @EnvironmentObject private var model: AppModel
    let fam: FamilyResponse
    let g: Garden
    var body: some View {
        VStack(spacing: 12) {
            SectionTitle("Punong Mangga ng pamilya")
            MangoTree(g: g).frame(maxWidth: .infinity)
            TreeMeter(g: g)
            VStack(spacing: 0) {
                ForEach(fam.members) { m in
                    Divider()
                    HStack(spacing: 12) {
                        Avatar(m: m, diameter: 36)
                        Text(m.isSelf ? "Ikaw" : m.short).font(.body.weight(.medium))
                        Spacer(minLength: 0)
                        if let r = m.routine {
                            Text(r.resting ? "Nagpapahinga" : "\(r.done)/\(r.total)").font(.subheadline.weight(.semibold)).foregroundStyle(r.allDone ? Color.okGreen : Color.mutedInk)
                            if !m.isSelf && r.done > 0 && !r.resting {
                                let sent = m.events.contains { $0.type == "cheer" && $0.byId == model.viewer && m.calendar.isDate($0.date, inSameDayAs: model.now) }
                                Button { model.cheer(m) } label: {
                                    Image(systemName: sent ? "hands.clap.fill" : "hands.clap").font(.body)
                                        .foregroundStyle(sent ? Color(rgb: 0xb86800) : Color.ink)
                                        .frame(width: 48, height: 44).background(sent ? Color(rgb: 0xfff0d2) : Color.inset, in: Capsule())
                                }
                                .buttonStyle(PressStyle()).disabled(sent)
                                .accessibilityLabel(sent ? "Napalakpakan na si \(m.short)" : "Palakpakan si \(m.short)")
                            }
                        } else {
                            Label("Private", systemImage: "lock.fill").font(.footnote).foregroundStyle(Color.mutedInk)
                        }
                    }
                    .frame(minHeight: 56)
                }
            }
        }
        .card()
    }
}

/// Ako: today's small tasks, picked for this person, and their sticker album.
struct RoutineCard: View {
    @EnvironmentObject private var model: AppModel
    let me: Member
    let r: Routine
    let g: Garden
    static let album = ["mabuti", "pamilya", "salamat", "pahinga", "tatawag-ako", "ako-ang-titingin", "wala-pang-balita", "okay-lang", "tapos-ngayon", "nainom-na", "pitong-araw"]
    private static let icons = ["smile": "face.smiling", "water": "drop.fill", "pulse": "waveform.path.ecg", "foot": "shoeprints.fill", "stretch": "figure.flexibility",
                                "leaf": "leaf.fill", "rest": "cup.and.saucer.fill", "phone": "phone.fill", "walk": "figure.walk", "chat": "bubble.left.and.bubble.right.fill"]

    var body: some View {
        if r.resting {
            HStack(spacing: 14) {
                Image("pahinga").resizable().scaledToFit().frame(width: 84, height: 84).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pahinga muna ngayon").font(.title3.weight(.semibold))
                    Text("Walang gawain ngayong araw. Hindi mawawala ang puno at mga sticker mo.").font(.subheadline).foregroundStyle(Color.mutedInk)
                }
            }
            .card()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack { SectionTitle("Mga gawain ko ngayon"); Chip(text: "\(r.done)/\(r.total)", color: r.allDone ? .okGreen : .blueGrey) }
                let cheers = me.events.filter { $0.type == "cheer" && me.calendar.isDate($0.date, inSameDayAs: model.now) }.map(\.by)
                if !cheers.isEmpty {
                    Label("Pumalakpak sa'yo: \(cheers.joined(separator: ", "))", systemImage: "hands.clap.fill")
                        .font(.subheadline.weight(.medium)).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(rgb: 0xfff0d2), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                ForEach(r.list ?? []) { row($0) }
                TreeMeter(g: g).padding(.top, 4)
                Divider()
                Text("Sticker album · \(r.stickers.count) sa \(Self.album.count)").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 8) {
                    ForEach(Self.album, id: \.self) { s in
                        let got = r.stickers.contains(s)
                        Image(s).renderingMode(got ? .original : .template).resizable().scaledToFit().frame(height: 46)
                            .foregroundStyle(Color(rgb: 0xd3deea))
                            .accessibilityLabel(got ? s.replacingOccurrences(of: "-", with: " ") : "Hindi pa nakukuha")
                    }
                }
                Text("Tapusin lahat para sa bagong sticker. Walang puntos ang gamot: inumin lang ito ayon sa reseta.").font(.footnote).foregroundStyle(Color.mutedInk)
                if r.someOff == true {
                    Button("Ibalik ang mga inalis na gawain") { model.hideTask(nil) }.font(.subheadline.weight(.medium)).frame(minHeight: 44)
                }
            }
            .card()
        }
    }

    private func row(_ t: RoutineTask) -> some View {
        HStack(spacing: 4) {
            Button { model.doTask(t) } label: {
                HStack(spacing: 12) {
                    Image(systemName: Self.icons[t.icon] ?? "circle").font(.title3).foregroundStyle(t.done ? Color.okGreen : Color.blueGrey).frame(width: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                        if !t.done {
                            let note = t.auto ? "Sagutin ang “Kumusta ka?” sa itaas." : t.note
                            if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Color.mutedInk).multilineTextAlignment(.leading) }
                        }
                        if t.goal > 1 {
                            HStack(spacing: 5) {
                                ForEach(0..<t.goal, id: \.self) { i in Capsule().fill(i < t.count ? Color(rgb: 0x3d8fd9) : Color(rgb: 0xcfdae6)).frame(width: 28, height: 8) }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(t.done ? Color.okGreen : Color(rgb: 0xa9bacd))
                        .contentTransition(.symbolEffect(.replace))
                }
                .padding(.vertical, 12).padding(.leading, 12).frame(minHeight: 60).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).disabled(t.auto)
            .accessibilityValue(t.done ? "Tapos na" : "\(t.count) sa \(t.goal)")
            if t.auto { Color.clear.frame(width: 40, height: 1) } else {
                Menu { Button("Hindi para sa akin", systemImage: "arrow.triangle.2.circlepath") { model.hideTask(t.id) } } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Color.mutedInk).frame(width: 40, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Iba pa: \(t.title)")
            }
        }
        .background(t.done ? Color(rgb: 0xe5f1eb) : Color.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// A new sticker, shown once.
struct PrizeView: View {
    let prize: AppModel.Prize
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    var body: some View {
        ZStack {
            Color.ink.opacity(0.45).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 14) {
                Image(prize.sticker).resizable().scaledToFit().frame(width: 180, height: 180)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.4).rotationEffect(.degrees(shown || reduceMotion ? 0 : -18))
                    .accessibilityHidden(true)
                Text("Tapos lahat! Bagong sticker!").font(.title2.bold()).multilineTextAlignment(.center)
                Text(prize.level.map { "Lumaki rin ang puno: \($0) na siya!" } ?? "Nadiligan mo ang puno ng pamilya.").foregroundStyle(Color.mutedInk).multilineTextAlignment(.center)
                BigButton(title: "Ayos!", action: close)
            }
            .padding(24).frame(maxWidth: 340)
            .background(.white, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .accessibilityAddTraits(.isModal)
        }
        .foregroundStyle(Color.ink)
        .onAppear { withAnimation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.5)) { shown = true } }
    }
}
