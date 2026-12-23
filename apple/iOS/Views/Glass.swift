import SwiftUI

struct IceBackground: View {
    var body: some View {
        LinearGradient(colors: [Color(rgb: 0xe9eef6), Color(rgb: 0xe2eaf4), Color(rgb: 0xc9d6ea)],
                       startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}

/// Light at the centre and a recessed rim, like a lens over the blue background.
struct Frost: View {
    var radius: CGFloat = 34
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(Color(rgb: 0xe1ebfa))
            .overlay {
                if !opaque { shape.fill(.ultraThinMaterial).opacity(0.42) }
            }
            .overlay {
                shape.fill(LinearGradient(colors: [.white.opacity(0.45), Color(rgb: 0xc8dbf2).opacity(0.4)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                shape.strokeBorder(Color(rgb: 0x668cba).opacity(0.38), lineWidth: 6)
                    .blur(radius: 9).clipShape(shape)
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white, Color(rgb: 0x89a4c4).opacity(0.45), .white],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
            .shadow(color: Color(rgb: 0x597294).opacity(0.14), radius: 12, y: 7)
    }
}

extension View {
    func timelineCard(current: Bool) -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if current { Frost(radius: 28) }
                else { RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.white) }
            }
    }
}

/// A wide, alternating rim reflects the sky, a dark horizon and narrow light strips.
/// The inset strokes and the offset back face keep the edges legible on pale glass.
private struct Crystal<S: InsettableShape>: View {
    let shape: S
    var thickness: CGFloat = 6
    private let rim = Gradient(colors: [
        Color(rgb: 0x26374c), .white, Color(rgb: 0x718aa6), .white, Color(rgb: 0x1e2e44),
        Color(rgb: 0xeef8ff), Color(rgb: 0x7a92ac), .white, Color(rgb: 0x37495e), .white,
        Color(rgb: 0x5f748c), Color(rgb: 0x182537), .white, Color(rgb: 0x26374c)
    ])
    var body: some View {
        let edge = AngularGradient(gradient: rim, center: .center)
        ZStack {
            shape.strokeBorder(edge, lineWidth: thickness)
                .offset(x: -thickness * 0.48, y: thickness * 0.78)
                .shadow(color: Color(rgb: 0x30435d).opacity(0.48), radius: 4, x: -2, y: 5)
            shape.fill(LinearGradient(stops: [
                .init(color: .white.opacity(0.85), location: 0),
                .init(color: Color(rgb: 0x7296c2).opacity(0.38), location: 0.16),
                .init(color: .white.opacity(0.58), location: 0.32),
                .init(color: .white.opacity(0.1), location: 0.39),
                .init(color: Color(rgb: 0x8ca7c7).opacity(0.28), location: 0.78),
                .init(color: .white.opacity(0.85), location: 1)
            ], startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(edge, lineWidth: thickness)
            shape.inset(by: thickness * 0.25).strokeBorder(.white.opacity(0.9), lineWidth: 1.1)
            shape.inset(by: thickness * 0.67).strokeBorder(Color(rgb: 0x1a324c).opacity(0.5), lineWidth: 0.9)
            shape.inset(by: thickness).strokeBorder(.white.opacity(0.95), lineWidth: 1.6)
            shape.inset(by: thickness * 1.25).strokeBorder(Color(rgb: 0x54759a).opacity(0.55), lineWidth: 2)
                .blur(radius: 2.8)
        }
        .compositingGroup()
    }
}

struct GlassObject: View {
    enum Kind { case kit, capsules }
    var kind: Kind = .kit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floating = false

    var body: some View {
        ZStack {
            Ellipse().fill(Color(rgb: 0x426894).opacity(0.28))
                .frame(width: 127, height: 23).blur(radius: 11).offset(y: 66)
            Group {
                if kind == .kit { kit } else { capsules }
            }
            .offset(y: floating && !reduceMotion ? -4 : 0)
        }
        .frame(width: 156, height: 164)
        .task(id: reduceMotion) {
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) { floating = true }
            } else { floating = false }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var kit: some View {
        ZStack {
            Crystal(shape: RoundedRectangle(cornerRadius: 13), thickness: 5)
                .frame(width: 70, height: 37).offset(y: -55)
            Crystal(shape: RoundedRectangle(cornerRadius: 20), thickness: 5)
                .frame(width: 142, height: 97).offset(x: 6, y: -3)
            Crystal(shape: RoundedRectangle(cornerRadius: 19), thickness: 6)
                .frame(width: 144, height: 100).offset(x: -2, y: 5)
            Image(systemName: "cross.fill")
                .font(.system(size: 49, weight: .ultraLight))
                .foregroundStyle(.linearGradient(colors: [.white, Color(rgb: 0x9aafc8), .white], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .white, radius: 0.4, x: 1.5, y: 2)
                .shadow(color: Color(rgb: 0x26384d), radius: 0.7, x: -1.6, y: -1.6)
                .shadow(color: Color(rgb: 0x30445f).opacity(0.65), radius: 1.5, x: 0, y: 4)
                .offset(x: -6, y: 6)
            Capsule().fill(.white).frame(width: 55, height: 2).blur(radius: 0.45).offset(x: -25, y: -41)
            Capsule().fill(.white.opacity(0.88)).frame(width: 3, height: 42).offset(x: -69, y: -5)
        }
        .rotation3DEffect(.degrees(-18), axis: (0, 1, 0), perspective: 0.46)
        .rotationEffect(.degrees(13))
    }

    private var capsules: some View {
        ZStack {
            capsule.rotationEffect(.degrees(-23)).offset(x: 25, y: -4)
            capsule.rotationEffect(.degrees(37)).offset(x: -23, y: 6)
        }
    }

    private var capsule: some View {
        ZStack {
            Crystal(shape: Capsule(), thickness: 5)
            Capsule().fill(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.12), Color(rgb: 0x90afd4).opacity(0.85)],
                                          startPoint: .leading, endPoint: .trailing))
                .mask(alignment: .bottom) { Rectangle().frame(height: 62) }
            Crystal(shape: Ellipse(), thickness: 1.6).frame(height: 10)
            Capsule().fill(.white.opacity(0.93)).frame(width: 4, height: 67).offset(x: -15, y: -12)
            Ellipse().fill(.white).frame(width: 7, height: 13).rotationEffect(.degrees(22)).offset(x: -10, y: -49)
        }
        .frame(width: 51, height: 127)
    }
}

/// Mangga stickers (design/stickers). For good moments only: never on alerts, missed doses or allergy checks.
struct Sticker: View {
    let name: String
    var size: CGFloat = 64
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    var body: some View {
        Image(name).resizable().scaledToFit().frame(width: size, height: size)
            .scaleEffect(shown || reduceMotion ? 1 : 0.9)
            .onAppear { withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.4)) { shown = true } }
            .accessibilityHidden(true)
    }
}

struct GlassHero<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    var kind: GlassObject.Kind = .kit
    var sticker: String? = nil // replaces the glass object
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
            .padding(.leading, 20).padding(.vertical, 20)
            .padding(.trailing, size >= .xxLarge ? 20 : 146)
            .background(alignment: .trailing) {
                if size < .xxLarge, let sticker { Sticker(name: sticker, size: 112).padding(.trailing, 18) }
                else if size < .xxLarge { GlassObject(kind: kind).scaleEffect(0.78).offset(x: 4) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .background { Frost() }
    }
}

struct CareRing: View {
    let count: Int
    let total: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let fraction = total > 0 ? Double(count) / Double(total) : 0
        ZStack {
            Circle().stroke(Color.white, lineWidth: 4)
            Circle().trim(from: 0, to: fraction)
                .stroke(Color.ink, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: count)
            Image(systemName: "heart.fill").font(.caption).foregroundStyle(Color.brand)
        }
        .frame(width: 31, height: 31)
        .accessibilityHidden(true)
    }
}
