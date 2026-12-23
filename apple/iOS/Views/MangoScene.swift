import SceneKit
import SwiftUI

struct MangoTree: View {
    let g: Garden
    var height: CGFloat = 263
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var visible = false

    private var sky: [Color] {
        let rgb: [Int] = switch g.season?.id {
        case "pasko": [0x5175a5,0xa9c8ee,0xfce1ba]
        case "tag-init": [0x92dfff,0xfff4d2]
        case "tag-ulan": [0x9bb7cf,0xe0f3f9]
        default: [0xcfe9ff,0xeff9ff,0xddeafc]
        }
        return rgb.map { Color(Sculpture.color($0)) }
    }

    var body: some View {
        let family = model.fam?.family.name ?? "Pamilya"
        let items = (g.decor ?? []).map { $0.id == "karatula" ? $0.name + " " + family : $0.name }
        let labels = (g.flowers ?? []).map { "Bulaklak ni " + $0.label }
        let quiet = reduced || model.prize != nil || model.fam?.members.contains(where: { Derived($0, now: model.now).activeAlert != nil }) == true
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
            if g.season?.id == "amihan" || g.season == nil {
                RadialGradient(colors: [.white, .clear], center: .center, startRadius: 18, endRadius: 185)
            }
            Ellipse().fill(Color(rgb: 0x3468a4).opacity(0.24))
                .frame(width: height * 0.6, height: 10).blur(radius: 6)
                .frame(maxWidth: .infinity).padding(.bottom, height * 0.065)
            IslandView(g: g, family: family, quiet: quiet, running: visible && phase == .active)
            if !quiet {
                Image(systemName: "arrow.left.and.right").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.blueGrey).frame(width: 42, height: 32)
                    .background(.white.opacity(0.78), in: Capsule()).padding(10)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topLeading) {
            if let season = g.season {
                Text(String(season.name.prefix { $0 != "," })).font(.caption.weight(.semibold))
                    .foregroundStyle(Color.blueGrey).padding(.vertical, 5).padding(.horizontal, 10)
                    .background(.white.opacity(0.9), in: Capsule()).padding(10)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onScrollVisibilityChange(threshold: 0.05) { visible = $0 }
        .onDisappear { visible = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((["Punong Mangga: \(g.name), \(g.today) mangga ngayong araw", g.season?.name ?? ""] + items + labels).joined(separator: ". "))
    }
}

private struct IslandView: UIViewRepresentable {
    let g: Garden
    let family: String
    let quiet, running: Bool

    func makeUIView(context: Context) -> IslandRenderer { IslandRenderer(frame: .zero) }
    func updateUIView(_ view: IslandRenderer, context: Context) {
        view.update(g, family: family, quiet: quiet, running: running)
    }
    static func dismantleUIView(_ view: IslandRenderer, coordinator: ()) { view.stop() }
}

// The same little sculpture as the web scene. Only the foliage changes at a level up.
// Part layout and generation instructions live in design/mango.mjs.
private struct Sculpture: Decodable {
    typealias Parts = [[Float]]
    let clouds, glint, island, seed, sprout, sapling, tree, crown, mango: Parts
    struct Piece: Decodable { let parts: Parts; let pos: [Float]; let parent: String }
    let decor: [String: Piece]
    let members: [String: Int]
    let palette: [Int]
    let lights, glow, summer, flower, spots: Parts
    let fruit: [[[Float]]]

    static let shared: Sculpture = {
        let url = Bundle.main.url(forResource: "mango", withExtension: "json")!
        return try! JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }()

    static func color(_ value: Int) -> UIColor {
        UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    // Pinch the leaf tips and bend the mango away from its stalk.
    static func shapedSphere(_ kind: Int) -> SCNGeometry {
        if kind == 4 { return SCNBox(width: 2, height: 2, length: 2, chamferRadius: 0.05) }
        if kind == 7 {
            let path = UIBezierPath()
            path.move(to: CGPoint(x: -1, y: -1))
            path.addLine(to: CGPoint(x: 1, y: -1))
            path.addLine(to: CGPoint(x: 0, y: 1))
            path.close()
            return SCNShape(path: path, extrusionDepth: 2)
        }
        if kind == 0 || kind == 2 || kind == 5 || kind == 6 {
            let sphere = SCNSphere(radius: 1)
            sphere.segmentCount = kind == 2 ? 24 : 12
            return sphere
        }
        var vertices = [SCNVector3](), normals = [SCNVector3](), indices = [Int32]()
        for row in 0...10 {
            let theta = Float(row) * .pi / 10, y = cos(theta)
            for col in 0...14 {
                let a = Float(col) * .pi / 7, x = sin(theta)*cos(a), z = sin(theta)*sin(a)
                let width: Float = kind == 1 ? 1 - 0.67*y*y : 1 + 0.21*y
                vertices.append(kind == 1 ? SCNVector3(x*width, y, z+0.7*y*y) : SCNVector3(x*width+0.32*y*y, y, z*width))
                normals.append(SCNVector3(x,y,z))
                if col < 14 && row < 10 {
                    let i = Int32(row*15 + col)
                    indices += [i,i+1,i+15,i+15,i+1,i+16]
                }
            }
        }
        return SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals)],
                           elements: [.init(indices: indices, primitiveType: .triangles)])
    }

    static let shapes = (0...7).map(shapedSphere)
    func build(_ parts: Parts, petals: Int = 0) -> SCNNode {
        let node = SCNNode()
        var materials: [Int: SCNMaterial] = [:]
        for part in parts {
            let geometry = Self.shapes[Int(part[0])].copy() as! SCNGeometry
            let kind = Int(part[0])
            let rgb = part[1] < 0 ? petals : Int(part[1])
            let key = kind << 24 | rgb
            if materials[key] == nil {
                let material = SCNMaterial()
                material.diffuse.contents = Self.color(rgb)
                material.lightingModel = kind == 5 || kind == 6 ? .constant : .lambert
                if kind == 6 { material.transparency = 0.22; material.writesToDepthBuffer = false }
                materials[key] = material
            }
            geometry.firstMaterial = materials[key]
            let piece = SCNNode(geometry: geometry)
            piece.position = SCNVector3(part[2],part[3],part[4])
            piece.scale = SCNVector3(part[5],part[6],part[7])
            let yaw = simd_quatf(angle: part[9], axis: [0,1,0])
            piece.simdOrientation = yaw * simd_quatf(angle: part[8], axis: [0,0,1])
            node.addChildNode(piece)
        }
        return node.flattenedClone()
    }
}

private final class IslandRenderer: SCNView {
    private let island = SCNNode(), plant = SCNNode(), eye = SCNNode()
    private let extras = SCNNode(), branches = SCNNode()
    private var birds = [SCNNode](), rain = [SCNNode](), growing = [(SCNNode, Float)]()
    private let tooltip = UILabel()
    private var flowerNodes = [SCNNode]()
    private var garden: Garden?, familyName = "", watering = false
    private var sky = SCNNode()
    private var foliage = SCNNode(), fruit = [SCNNode](), particles = [SCNNode]()
    private var stage = -1, today = 0, previous = 0
    private var quiet = true, running = false, level = false
    private var effectsVisible = true
    private var start = -Double.infinity
    private var timer: Timer?
    private let model = Sculpture.shared
    private let rotationDelegate = RotationDelegate()

    override init(frame: CGRect, options: [String: Any]? = nil) {
        super.init(frame: frame, options: options)
        backgroundColor = .clear
        isOpaque = false
        antialiasingMode = .multisampling2X
        rendersContinuously = false
        let scene = SCNScene()
        self.scene = scene
        let root = scene.rootNode
        eye.camera = SCNCamera()
        eye.camera?.usesOrthographicProjection = true
        eye.camera?.projectionDirection = .vertical
        eye.eulerAngles.x = -0.352
        root.addChildNode(eye)
        pointOfView = eye
        func light(_ type: SCNLight.LightType, _ power: CGFloat, _ color: Int, _ position: SCNVector3) -> SCNLight {
            let lamp = SCNLight()
            lamp.type = type
            lamp.intensity = power
            lamp.color = Sculpture.color(color)
            let node = SCNNode()
            node.light = lamp
            node.position = position
            node.look(at: SCNVector3Zero)
            root.addChildNode(node)
            return lamp
        }
        _ = light(.ambient, 460, 0xfff7ff, SCNVector3(0,1,1))
        _ = light(.directional, 480, 0xfff6d5, SCNVector3(3,4,-4))
        let sun = light(.directional, 880, 0xfff4e3, SCNVector3(-4,7,4))
        sun.castsShadow = true
        sun.shadowColor = UIColor.black.withAlphaComponent(0.28)
        sun.shadowRadius = 4
        sun.shadowMode = .deferred
        sun.shadowBias = 0.008
        sun.shadowSampleCount = 8
        sun.shadowMapSize = CGSize(width: 512, height: 512)
        sun.orthographicScale = 4
        sun.zNear = 0.5
        sun.zFar = 18
        sky = model.build(model.clouds)
        sky.castsShadow = false
        sky.geometry?.firstMaterial?.emission.contents = UIColor(red: 0.42, green: 0.5, blue: 0.59, alpha: 1)
        root.addChildNode(sky)
        root.addChildNode(island)
        island.addChildNode(model.build(model.island))
        island.addChildNode(plant)
        island.addChildNode(extras)
        plant.addChildNode(branches)
        let mango = model.build(model.mango)
        for _ in 0..<12 {
            let node = mango.clone()
            plant.addChildNode(node)
            fruit.append(node)
        }
        let glint = model.build(model.glint)
        for i in 0..<30 {
            if i >= 10 && i%2 == 1 {
                let star = glint.clone()
                star.castsShadow = false
                root.addChildNode(star)
                particles.append(star)
                continue
            }
            let shape = Sculpture.shapes[i < 10 ? 3 : 1].copy() as! SCNGeometry
            let material = SCNMaterial()
            material.diffuse.contents = Sculpture.color(i < 10 ? 0x23baff : (i%4 == 0 ? 0x8cd738 : 0x29b575))
            shape.firstMaterial = material
            let node = SCNNode(geometry: shape)
            node.castsShadow = false
            root.addChildNode(node)
            particles.append(node)
        }
        let drag = UIPanGestureRecognizer(target: self, action: #selector(turn))
        drag.delegate = rotationDelegate
        addGestureRecognizer(drag)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(identify)))
        tooltip.backgroundColor = .white
        tooltip.font = .preferredFont(forTextStyle: .footnote)
        tooltip.textColor = Sculpture.color(0x183c35)
        tooltip.textAlignment = .center
        tooltip.clipsToBounds = true
        tooltip.isHidden = true
        addSubview(tooltip)
    }

    required init?(coder: NSCoder) { fatalError() }

    // Allow the surrounding SwiftUI ScrollView to recognize a vertical swipe
    // even when it starts directly on the island.
    private final class RotationDelegate: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let drag = gesture as? UIPanGestureRecognizer else { return false }
            let v = drag.velocity(in: drag.view)
            return abs(v.x) > abs(v.y)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }

    @objc private func turn(_ pan: UIPanGestureRecognizer) {
        island.eulerAngles.y += Float(pan.translation(in: self).x)*0.016
        pan.setTranslation(.zero, in: self)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if stage >= 0 { frameTree() }
    }

    private func frameTree() {
        let center = [0.32,0.64,0.88,1.13,1.3][stage]
        eye.position = SCNVector3(0,Float(center)+3.45,9.39)
        let height = [3.72,4.15,4.68,5.18,5.53][stage]
        let cloudScale = Float(height/5)
        sky.scale = SCNVector3(cloudScale,cloudScale,cloudScale)
        sky.position.y = Float(center)-0.76*cloudScale
        eye.camera?.orthographicScale = max(height/2, 2.26*Double(bounds.height/max(bounds.width,1)))
    }

    @objc private func identify(_ tap: UITapGestureRecognizer) {
        let point = tap.location(in: self)
        var nearest: CGFloat = 17
        tooltip.isHidden = true
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideLabel), object: nil)
        for (i,node) in flowerNodes.enumerated() {
            let p = projectPoint(node.convertPosition(SCNVector3(0,0.35,0), to: nil))
            let distance = hypot(CGFloat(p.x)-point.x,CGFloat(p.y)-point.y)
            guard distance < nearest else { continue }
            nearest = distance
            tooltip.text = garden?.flowers?[i].label
            tooltip.sizeToFit()
            let h = tooltip.bounds.height + 12
            tooltip.layer.cornerRadius = h/2
            tooltip.frame = CGRect(x: 10, y: bounds.height-h-10, width: min(tooltip.bounds.width+20,bounds.width-20), height: h)
            tooltip.isHidden = false
        }
        if !tooltip.isHidden { perform(#selector(hideLabel), with: nil, afterDelay: 2.6) }
    }

    @objc private func hideLabel() { tooltip.isHidden = true }

    private func sign(_ name: String) -> SCNNode {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 768, height: 144)).image { _ in
            let rect = CGRect(x: 0, y: 0, width: 768, height: 144)
            Sculpture.color(0xffe4a3).setFill()
            UIRectFill(rect)
            let label = UILabel(frame: rect.insetBy(dx: 16, dy: 0))
            label.textAlignment = .center
            label.font = .boldSystemFont(ofSize: 94)
            label.textColor = Sculpture.color(0x532d20)
            label.text = name
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.2
            label.drawText(in: rect.insetBy(dx: 16, dy: 0))
        }
        let face = SCNPlane(width: 1.71, height: 0.34)
        face.firstMaterial?.lightingModel = .constant
        face.firstMaterial?.diffuse.contents = image
        let node = SCNNode(geometry: face)
        node.position = SCNVector3(0,0.08,0.067)
        return node
    }

    private func populate(_ g: Garden, family: String, animate: Bool) {
        for node in extras.childNodes + branches.childNodes { node.removeFromParentNode() }
        hideLabel()
        flowerNodes.removeAll()
        birds.removeAll()
        growing.removeAll()
        for item in g.decor ?? [] {
            let reveal = animate && garden?.decor?.contains(where: { $0.id == item.id }) == false
            for key in item.id == "ibon" ? ["perch","maya","ibon"] : [item.id] {
                guard let spec = model.decor[key] else { continue }
                let node = model.build(spec.parts)
                (spec.parent == "plant" ? branches : extras).addChildNode(node)
                node.position = SCNVector3(spec.pos[0],spec.pos[1],spec.pos[2])
                switch key {
                case "bangko": node.eulerAngles.y = -0.36
                case "bahay-kubo": node.eulerAngles.y = 0.32
                case "karatula": node.addChildNode(sign(family))
                case "parol":
                    if g.season?.id == "pasko" { node.addChildNode(model.build(model.glow)) }
                    if stage < 3 {
                        node.position = stage == 1 ? SCNVector3(-0.37,0.78,0.14) : SCNVector3(-0.61,1.04,0.26)
                        node.scale = SCNVector3(0.68,0.68,0.68)
                    }
                case "ibon", "maya": birds.append(node)
                default: break
                }
                if reveal && key != "perch" { growing.append((node,node.scale.x)) }
            }
        }
        if let season = g.season?.id, season == "pasko" || season == "tag-init" {
            let garland = model.build(season == "pasko" ? model.lights : model.summer)
            let s: Float = [0.27,0.46,0.7,1,1.08][stage]
            garland.scale = SCNVector3(s,s,s)
            garland.position.y = [0.24,0.26,0.2,0,0][stage]
            branches.addChildNode(garland)
        }
        let old = garden?.flowers ?? [], flowers = g.flowers ?? []
        let shifted = old.count == 21 && flowers.count == 21 && old != flowers && old.dropFirst().elementsEqual(flowers.dropLast())
        for (i,f) in flowers.prefix(model.spots.count).enumerated() {
            let p = model.spots[i]
            let hash = (f.member ?? "").utf8.reduce(UInt32(0)) { ($0 &* 31) &+ UInt32($1) }
            let index = f.member.map { model.members[$0] ?? Int(hash % 5) } ?? 5
            let node = model.build(model.flower, petals: model.palette[index])
            node.position = SCNVector3(p[0],p[1],p[2])
            node.scale = SCNVector3(p[3],p[3],p[3])
            extras.addChildNode(node)
            flowerNodes.append(node)
            if animate && garden?.flowers != nil && (i >= old.count || (shifted && i == 20)) {
                growing.append((node,p[3]))
            }
        }
        if g.season?.id == "tag-ulan" && rain.isEmpty {
            let drop = model.build([[0,0x689fc7,0,0,0,1,1,1,0,0]])
            for _ in 0..<38 {
                let n = drop.clone()
                n.eulerAngles.z = -0.13
                n.opacity = 0.54
                n.castsShadow = false
                scene?.rootNode.addChildNode(n)
                rain.append(n)
            }
        }
    }

    private func weather(_ time: Double) {
        let breeze = !quiet && garden?.season?.id == "amihan"
        foliage.eulerAngles.z = breeze ? Float(0.042 * sin(time * 2.4)) : 0
        for (i,node) in birds.enumerated() {
            let phase = (time + Double(i)*2.4).truncatingRemainder(dividingBy: 5.1)
            let hop = quiet ? 0 : Float(sin(min(1,phase/0.46) * .pi))
            node.position.y = 1.96 + hop*0.18
            node.eulerAngles.z = hop * (i == 0 ? 0.12 : -0.12)
        }
        let shower = garden?.season?.id == "tag-ulan" && !quiet ? min(1,max(0,0.85+sin(time*0.6))) : 0
        if !rain.isEmpty { backgroundColor = Sculpture.color(0x25416a).withAlphaComponent(0.27*shower) }
        for (i,node) in rain.enumerated() {
            node.isHidden = shower == 0
            if node.isHidden { continue }
            let f = Float((Double(i)*0.618 + time*0.59).truncatingRemainder(dividingBy: 1))
            let s = Float(shower) * sin(f * .pi)
            node.position = SCNVector3(3.65*sin(Float(i)*17)-f*0.6,eye.position.y-0.05-6.5*f,i%5 == 0 ? 1.9 : -1.5)
            node.scale = SCNVector3(0.019*s,0.102*s,0.019*s)
        }
    }

    func update(_ g: Garden, family: String, quiet: Bool, running: Bool) {
        let next = min(4,max(0,g.stage)), count = g.today
        guard garden != g || familyName != family || self.quiet != quiet || self.running != running else { return }
        let animate = stage >= 0 && running && self.running && !quiet && familyName == family
        watering = animate && (next > stage || count > today)
        level = animate && next > stage
        start = watering ? CACurrentMediaTime() : -.infinity
        self.quiet = quiet
        gestureRecognizers?.first(where: { $0 is UIPanGestureRecognizer })?.isEnabled = !quiet
        self.running = running
        previous = today
        today = count
        if stage != next {
            stage = next
            foliage.removeFromParentNode()
            let parts = [model.seed,model.sprout,model.sapling,model.tree,model.tree + model.crown][stage]
            foliage = model.build(parts)
            plant.addChildNode(foliage)
            frameTree()
        }
        if garden?.decor != g.decor || garden?.season != g.season || garden?.flowers != g.flowers || garden?.stage != g.stage || familyName != family {
            populate(g, family: family, animate: animate)
            if !growing.isEmpty { start = CACurrentMediaTime() }
        } else {
            for (node,base) in growing { node.scale = SCNVector3(base,base,base) }
            growing.removeAll()
        }
        garden = g
        familyName = family
        for (i,node) in fruit.enumerated() {
            node.isHidden = i >= count
            let p = model.fruit[stage][i]
            node.position = SCNVector3(p[0],p[1],p[2])
            let scale: Float = stage < 3 ? 0.87 : 1
            node.scale = SCNVector3(scale,scale,scale)
        }
        stop()
        drawTree()
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func drawTree() {
        let now = CACurrentMediaTime()
        let t = Float(now - start)
        func clamp(_ x: Float) -> Float { min(1, max(0,x)) }
        func pulse(_ x: Float) -> Float { sin(clamp(x) * .pi) }
        func pop(_ x: Float) -> Float {
            let v = clamp(x)-1
            return 1 + v*v*(2.7*v+1.7)
        }
        let rise = level ? pop((t-0.22)/0.83) : 1
        let size: Float = stage == 3 ? 0.87 : 1
        let s = size*(0.68+0.32*rise)
        weather(now)
        for (node, base) in growing {
            let scale = base * pop((t-0.12)/0.78)
            node.scale = SCNVector3(scale,scale,scale)
        }
        if t >= 1.35 { growing.removeAll() }
        let bounce: Float = !watering ? 1 : 1 - 0.055*pulse((t-0.2)/0.16) + 0.065*pulse((t-0.36)/0.32)
        plant.scale = SCNVector3(s/bounce,s*bounce,s/bounce)
        plant.eulerAngles.z = quiet ? 0 : Float(0.021*sin(now*1.55))
        for (i,node) in fruit.enumerated() where i < today && i >= previous {
            let size = pop((t-0.36)/0.5)*(stage < 3 ? 0.87 : 1)
            node.scale = SCNVector3(size,size,size)
        }
        if t < 1.35 || effectsVisible {
            updateParticles(t)
            effectsVisible = t < 1.35
        }
        if t >= 1.35 { previous = today }
        setNeedsDisplay()
        guard running && !quiet else { return }
        timer = Timer.scheduledTimer(withTimeInterval: t < 1.35 ? 1/40 : 1/14, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.drawTree() }
        }
    }

    private func updateParticles(_ t: Float) {
        for (i,node) in particles.enumerated() {
            let drop = i<10, a = Float(i)*2.4
            let u = drop ? (t-Float(i)*0.035)/0.48 : (t-0.22-Float(i%5)*0.032)/0.94
            node.isHidden = !(watering && u>0 && u<1 && (drop || level))
            if node.isHidden { continue }
            let f = sin(u * .pi)
            let center = eye.position.y-3.45
            if drop {
                node.position = SCNVector3(1.28*sin(a),center+2.32-3.42*u*u,1.52)
                node.scale = SCNVector3(0.068*f,0.135*f,0.068*f)
                node.eulerAngles.z = .pi+0.13*sin(a)
            } else {
                let y = center+0.78+sin(a)*1.85*u+2*u-2.5*u*u
                node.position = SCNVector3(cos(a)*3.15*u,y,1.56)
                if i%2 == 1 {
                    node.eulerAngles.z = u*0.6
                    node.scale = SCNVector3(f*0.19,f*0.19,f*0.19)
                } else {
                    node.eulerAngles = SCNVector3(0,5*u,a+u*4)
                    node.scale = SCNVector3(f*0.087,f*0.19,f*0.057)
                }
            }
        }
    }
}
