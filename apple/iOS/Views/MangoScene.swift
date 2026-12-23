import SceneKit
import SwiftUI

struct MangoTree: View {
    let g: Garden
    var height: CGFloat = 263
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var visible = false

    var body: some View {
        let quiet = reduced || model.prize != nil || model.fam?.members.contains(where: { Derived($0, now: model.now).activeAlert != nil }) == true
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(colors: [Color(rgb: 0xcfe9ff), Color(rgb: 0xeff9ff), Color(rgb: 0xddeafc)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [.white, .clear], center: .center, startRadius: 18, endRadius: 185)
            Ellipse().fill(Color(rgb: 0x3468a4).opacity(0.24))
                .frame(width: height * 0.6, height: 10).blur(radius: 6)
                .frame(maxWidth: .infinity).padding(.bottom, height * 0.065)
            IslandView(stage: g.stage, today: g.today, quiet: quiet, running: visible && phase == .active)
            if !quiet {
                Image(systemName: "arrow.left.and.right").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.blueGrey).frame(width: 42, height: 32)
                    .background(.white.opacity(0.78), in: Capsule()).padding(10)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onScrollVisibilityChange(threshold: 0.05) { visible = $0 }
        .onDisappear { visible = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Punong Mangga: \(g.name), \(g.today) mangga ngayong araw")
    }
}

private struct IslandView: UIViewRepresentable {
    let stage, today: Int
    let quiet, running: Bool

    func makeUIView(context: Context) -> IslandRenderer { IslandRenderer(frame: .zero) }
    func updateUIView(_ view: IslandRenderer, context: Context) {
        view.update(stage: min(4, max(0, stage)), today: today, quiet: quiet, running: running)
    }
    static func dismantleUIView(_ view: IslandRenderer, coordinator: ()) { view.stop() }
}

// The same little sculpture as the web scene. Only the foliage changes at a level up.
// Part layout and generation instructions live in design/mango.mjs.
private struct Sculpture: Decodable {
    typealias Parts = [[Float]]
    let clouds, glint, island, seed, sprout, sapling, tree, crown, mango: Parts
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
        if kind == 0 || kind == 2 {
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

    static let shapes = (0...3).map(shapedSphere)
    func build(_ parts: Parts) -> SCNNode {
        let node = SCNNode()
        var materials: [Int: SCNMaterial] = [:]
        for part in parts {
            let geometry = Self.shapes[Int(part[0])].copy() as! SCNGeometry
            let rgb = Int(part[1])
            if materials[rgb] == nil {
                let material = SCNMaterial()
                material.diffuse.contents = Self.color(rgb)
                material.lightingModel = .lambert
                materials[rgb] = material
            }
            geometry.firstMaterial = materials[rgb]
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

    func update(stage next: Int, today count: Int, quiet: Bool, running: Bool) {
        guard stage != next || today != count || self.quiet != quiet || self.running != running else { return }
        let animate = stage >= 0 && running && self.running && !quiet && (next > stage || count > today)
        level = animate && next > stage
        start = animate ? CACurrentMediaTime() : -.infinity
        self.quiet = quiet
        isUserInteractionEnabled = !quiet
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
        let bounce = 1 - 0.055*pulse((t-0.2)/0.16) + 0.065*pulse((t-0.36)/0.32)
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
            node.isHidden = !(u>0 && u<1 && (drop || level))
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
