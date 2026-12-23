import SwiftUI
import Charts

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
    static let brand = Color(rgb: 0xe0475b)
    static let blueGrey = Color(rgb: 0x476684)
    static let okGreen = Color(rgb: 0x126449)
    static let warnAmber = Color(rgb: 0x894800)
    static let dangerRed = Color(rgb: 0xb12133)
    static let paper = Color.white
    static let ink = Color(rgb: 0x101114)
    static let mutedInk = Color(rgb: 0x485669)
    /// Fields, inset tiles and secondary buttons on white cards.
    static let inset = Color(rgb: 0xeef3f9)
}

extension Level {
    var color: Color { switch self { case .ok: .okGreen; case .warn: .warnAmber; case .danger: .dangerRed } }
    var status: String { switch self { case .ok: "Okay"; case .warn: "Bantayan"; case .danger: "Tulong" } }
    var symbol: String { switch self { case .ok: "checkmark.circle.fill"; case .warn: "eye.fill"; case .danger: "bell.fill" } }
}

struct Avatar: View {
    let m: Member
    var diameter: CGFloat = 56
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: diameter * 0.4, style: .continuous)
        Text(m.avatar).font(.system(size: diameter * 0.69))
            .frame(width: diameter, height: diameter)
            .background(LinearGradient(colors: [Color(rgb: 0xb8cce2), Color(rgb: 0xe9f1fc)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: shape)
            .clipShape(shape)
            .accessibilityHidden(true)
    }
}

struct ScreenTitle: View {
    var me: Member
    var title: String? = nil
    var subtitle: String
    @EnvironmentObject private var model: AppModel
    @State private var showAlerts = false
    var body: some View {
        let members = model.fam?.members ?? []
        let alerts = members.filter { Derived($0, now: model.now).activeAlert != nil }
        HStack(spacing: 12) {
            Avatar(m: me, diameter: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(title ?? me.name).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.subheadline).foregroundStyle(Color.mutedInk)
            }
            Spacer(minLength: 0)
            Button { showAlerts = true } label: {
                Image(systemName: alerts.isEmpty ? "bell" : "bell.badge.fill")
                    .font(.title3).foregroundStyle(alerts.isEmpty ? Color.ink : Color.dangerRed)
                    .frame(width: 52, height: 52).background(.white, in: Circle())
            }
            .accessibilityLabel("Family alerts, \(alerts.count) active")
        }
        .foregroundStyle(Color.ink)
        .padding(.bottom, 4)
        .sheet(isPresented: $showAlerts) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 12) {
                        ErrorBanner()
                        if alerts.isEmpty { Text("Walang active alert").font(.headline).card() }
                        ForEach(members) { m in
                            if m.hidden.alerts { Text("\(m.short) · 🔒 Private").card() }
                            else {
                                let d = Derived(m, now: model.now)
                                if !d.alerts.isEmpty {
                                    SectionTitle(m.short)
                                    AlertsTab(m: m, d: d, showRules: false)
                                }
                            }
                        }
                        Footer()
                    }.padding()
                }
                .background(IceBackground())
                .navigationTitle("Family alerts")
                .toolbar { Button("Done") { showAlerts = false } }
            }
        }
    }
}

struct AdaptiveRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    @ViewBuilder var content: () -> Content
    var body: some View {
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        layout { content() }
    }
}

struct CardStyle: ViewModifier {
    var tint: Color? = nil
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(Color.paper)
                    .overlay(shape.stroke(tint == .dangerRed ? Color.dangerRed.opacity(0.5) : .clear, lineWidth: 1.5))
                    .shadow(color: Color.blueGrey.opacity(0.08), radius: 14, y: 6)
            }
    }
}
extension View {
    func card(_ tint: Color? = nil) -> some View { modifier(CardStyle(tint: tint)) }
}

struct SectionTitle: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.title3.weight(.semibold)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading) }
}

struct Chip: View {
    var text: String
    var color: Color = .mutedInk
    var filled = false
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 11).padding(.vertical, 5)
            .foregroundStyle(filled ? .white : color)
            .background(filled ? color : color.opacity(0.11), in: Capsule())
    }
}

/// Dips slightly while pressed. Unlike `.plain`, it doesn't wash out disabled labels.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.25), value: configuration.isPressed)
    }
}

/// The one pill look, shared by buttons, share links and photo pickers.
struct PillLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    var title: String
    var systemImage: String? = nil
    var color: Color = .ink
    var prominent = true
    var body: some View {
        Group {
            if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
        }
        .font(.headline)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 56)
        .foregroundStyle(!isEnabled ? Color.mutedInk : prominent ? Color.white : Color.ink)
        .background(!isEnabled ? Color(rgb: 0xdde5ef) : prominent ? color : Color.inset, in: Capsule())
        .contentShape(Capsule())
    }
}

/// Big, senior-friendly button.
struct BigButton: View {
    var title: String
    var systemImage: String? = nil
    var color: Color = .brand
    var prominent = true
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            PillLabel(title: title, systemImage: systemImage, color: color == .dangerRed ? .dangerRed : .ink, prominent: prominent)
        }
        .buttonStyle(PressStyle())
    }
}

/// Text field on a soft inset, tall enough for a thumb.
struct InsetField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(Color.inset, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}
extension View {
    func insetField() -> some View { modifier(InsetField()) }
}

struct KV: View {
    var key: String; var value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(key).font(.subheadline).foregroundStyle(Color.mutedInk)
            Text(value).font(.body.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }
}

struct LockedView: View {
    var m: Member; var what: ShareKey
    var body: some View {
        VStack(spacing: 10) {
            Text("🔒 Private").font(.title.bold())
            Text("\(m.short) keeps their \(what.label) private.").font(.title3.bold()).multilineTextAlignment(.center)
            Text("Only \(m.short) can change this in their Privacy settings.").foregroundStyle(Color.mutedInk).multilineTextAlignment(.center)
        }
        .padding(.vertical, 30)
        .card()
    }
}

/// Two tiles per row with equal heights (LazyVGrid centres short tiles next to tall ones).
struct TileRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    @ViewBuilder var content: () -> Content
    var body: some View {
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout { content() }.fixedSize(horizontal: false, vertical: true)
    }
}

struct Tile: View {
    var label: String
    var value: String
    var sub: String
    var icon: String? = nil
    var tone: Color? = nil
    var spark: [Double]? = nil
    /// Sits inside a white card instead of being one.
    var inset = false
    var body: some View {
        let content = VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.footnote).foregroundStyle(tone ?? .blueGrey) }
                Text(label).font(.subheadline.weight(.medium)).foregroundStyle(Color.mutedInk).lineLimit(1).minimumScaleFactor(0.85)
            }
            Text(value).font(.title2.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
            if !sub.isEmpty {
                Text(sub).font(.footnote.weight(tone == nil ? .regular : .semibold)).foregroundStyle(tone ?? .mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let spark, spark.count > 1 {
                Spacer(minLength: 4)
                Spark(values: spark, color: tone ?? .blueGrey).frame(height: 38)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        if inset {
            content.padding(14).background(Color.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        } else {
            content.card()
        }
    }
}

/// Seven-day trend: soft fill, and a dot on the latest reading.
struct Spark: View {
    var values: [Double]
    var color: Color = .blueGrey
    var body: some View {
        let low = values.min() ?? 0, high = max(values.max() ?? 1, low + 1)
        let pad = (high - low) * 0.18
        Chart(Array(values.enumerated()), id: \.offset) { i, v in
            AreaMark(x: .value("i", i), yStart: .value("low", low - pad), yEnd: .value("v", v)).interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.22), color.opacity(0)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("i", i), y: .value("v", v)).interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round)).foregroundStyle(color)
            if i == values.count - 1 {
                PointMark(x: .value("i", i), y: .value("v", v)).symbolSize(46).foregroundStyle(color)
            }
        }
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .chartXScale(domain: 0...(Double(values.count) - 0.8))
        .chartYScale(domain: (low - pad)...(high + pad))
        .accessibilityHidden(true)
    }
}

struct BPChart: View {
    @Environment(\.dynamicTypeSize) private var size
    var data: [BPReading]
    var body: some View {
        if size >= .xxLarge {
            ForEach(Array(data.enumerated()), id: \.offset) { _, d in
                LabeledContent(fmtDate(d.date)) { Text("\(d.sys)/\(d.dia)").foregroundStyle(Color.ink) }
                    .font(.body.weight(.semibold))
            }
        } else {
            chart
        }
    }

    private var chart: some View {
        Chart {
            RectangleMark(yStart: .value("", 140), yEnd: .value("", 175)).foregroundStyle(Color.dangerRed.opacity(0.07))
            RuleMark(y: .value("Limit", 140)).foregroundStyle(Color.dangerRed.opacity(0.5)).lineStyle(.init(lineWidth: 1, dash: [4, 4]))
            ForEach(Array(data.enumerated()), id: \.offset) { i, d in
                LineMark(x: .value("Day", label(i, d)), y: .value("mmHg", d.sys), series: .value("", "Systolic"))
                    .foregroundStyle(Color.ink).symbol(.circle)
                PointMark(x: .value("Day", label(i, d)), y: .value("mmHg", d.sys))
                    .foregroundStyle(d.sys >= 140 ? Color.warnAmber : Color.ink)
                    .annotation(position: .top) { Text("\(d.sys)").font(.caption2.weight(d.sys >= 140 ? .bold : .regular)) }
                LineMark(x: .value("Day", label(i, d)), y: .value("mmHg", d.dia), series: .value("", "Diastolic"))
                    .foregroundStyle(Color.blueGrey).symbol(.circle)
            }
        }
        .chartYScale(domain: 60...175)
        .chartXAxis { AxisMarks { AxisValueLabel() } }
        .frame(height: 200)
        .accessibilityLabel("Blood pressure, last \(data.count) readings")
    }
    func label(_ i: Int, _ d: BPReading) -> String { i == data.count - 1 ? "Today" : fmtDay(d.date) }
}

struct BarsChart: View {
    @Environment(\.dynamicTypeSize) private var size
    var data: [Reading]
    var warnAbove: Double? = nil
    var warnBelow: Double? = nil
    var body: some View {
        if size >= .xxLarge {
            ForEach(Array(data.enumerated()), id: \.offset) { _, reading in
                LabeledContent(fmtDate(reading.date)) { Text(reading.value.formatted(.number.precision(.fractionLength(0...1)))).foregroundStyle(Color.ink) }
            }
        } else {
            chart
        }
    }

    private var chart: some View {
        Chart(Array(data.enumerated()), id: \.offset) { i, x in
            let warn = (warnAbove.map { x.value > $0 } ?? false) || (warnBelow.map { x.value < $0 } ?? false)
            BarMark(x: .value("Day", i == data.count - 1 ? "Today" : fmtDay(x.date)), y: .value("Value", x.value))
                .foregroundStyle(warn ? Color.warnAmber : Color.blueGrey.opacity(0.75))
                .cornerRadius(5)
                .annotation(position: .top) {
                    Text(x.value >= 1000 ? String(format: "%.1fk", x.value / 1000) : (x.value == x.value.rounded() ? "\(Int(x.value))" : String(format: "%.1f", x.value)))
                        .font(.caption2)
                }
        }
        .chartYAxis(.hidden)
        .chartXAxis { AxisMarks { AxisValueLabel() } }
        .frame(height: 150)
    }
}

struct Footer: View {
    var body: some View {
        Text("Prototype · Synthetic data · Not medical advice.\nFixed-rule alerts. Summaries need a doctor’s review.")
            .font(.footnote)
            .foregroundStyle(Color.mutedInk)
            .multilineTextAlignment(.center)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
    }
}

struct LiveDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(model.error == nil ? Color.okGreen : .gray).frame(width: 9, height: 9)
                .scaleEffect(model.flash && !reduceMotion ? 1.45 : 1)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: model.flash)
            Text(model.error == nil ? "Live" : "Offline").font(.subheadline.bold()).foregroundStyle(model.error == nil ? Color.okGreen : .mutedInk)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background((model.error == nil ? Color.okGreen : .mutedInk).opacity(0.1), in: Capsule())
        .fixedSize()
    }
}

struct ErrorBanner: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if let e = model.error {
            Label(e, systemImage: "wifi.exclamationmark")
                .font(.subheadline)
                .card(.warnAmber)
        }
    }
}
