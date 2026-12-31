import SwiftUI
@preconcurrency import SceneKit
import Metal

struct PresenceInput:Sendable {
    let direction:CGPoint?
    var yaw:Double = 0
    let detailed:Bool
    let mood:SingularityMood,form:FridayForm,signal:FridaySignal
    let active:Bool,quiet:Bool,dissolving:Bool
    var travel:Double,turn:Double,expression:Double,gestures:Double,brightness:Double
    let density:Double,point:Double,swirl:Double,ambient:Double,speed:Double
    var color:Int,accent:Int,material:Int,detail:Int,rate:Int
    let eyes:Double,hair:Double,face:Double
}

/// Cached, read-only CPU buffers. Scene graph nodes and animation clocks are
/// owned by the individual visible renderer, never shared between windows.
private actor ProjectionLibrary {
    static let shared = ProjectionLibrary()
    private var packages = [String:ProjectionAsset.Package]()
    func package(detailed:Bool) throws -> ProjectionAsset.Package {
        let key = detailed ? "FridayStudio" : "FridayMobile"
        if let loaded = packages[key] { return loaded }
        guard let file = Bundle.main.url(forResource:key,withExtension:"bin") else {
            throw ProjectionAsset.Failure.damaged
        }
        let loaded = try ProjectionAsset.decode(Data(contentsOf:file,options:.mappedIfSafe))
        packages[key] = loaded
        return loaded
    }
    func purge() { packages.removeAll() }
}

final class PresenceRig:NSObject,SCNSceneRendererDelegate,@unchecked Sendable {
    let scene = SCNScene(), camera = SCNNode()
    private let root = SCNNode(),projection = SCNNode()
    private let key = SCNLight(),rim = SCNLight()
    private let morph = SCNMorpher(),spray = SCNParticleSystem()
    private var bones = [String:SCNNode](),surfaces = [String:SCNNode]()
    private var prior = 0.0,time = 0.0,blend = 0.0,crop = 0.0,focus = 0.0,wave = 0.0,look = 0.0
    private var expression = FridayExpression(),posture = ProjectionPose()
    private var rotation = 0.0
    private var aimX = 0.0,aimY = 0.0
    private var smile = 0.0,color = SIMD3<Double>.zero
    private var counter = 0,budget = MotionBudget(),glass = 0.0,synthetic = 0.0,hologram = 0.0
    private let lock = NSLock()
    private var value:PresenceInput?
    func submit(_ input:PresenceInput) { lock.withLock { value = input } }

    init(_ package:ProjectionAsset.Package) throws {
        super.init()
        scene.rootNode.addChildNode(root)
        root.addChildNode(projection)
        let model = package.model
        var joints = [SCNNode](),inverses = [NSValue]()
        for i in model.names.indices {
            let joint = SCNNode()
            let parent = model.parents[i]
            let point = model.pivots[i]
            let base:[Float] = parent<0 ? [0,0,0] : model.pivots[parent]
            joint.name = model.names[i]
            joint.position = SCNVector3(point[0]-base[0],point[1]-base[1],point[2]-base[2])
            (parent<0 ? projection : joints[parent]).addChildNode(joint)
            joints.append(joint)
            inverses.append(NSValue(scnMatrix4:SCNMatrix4MakeTranslation(-point[0],-point[1],-point[2])))
            bones[model.names[i]] = joint
        }
        for part in model.parts {
            func source(_ range:[Int],_ semantic:SCNGeometrySource.Semantic,_ components:Int = 3,_ floating:Bool = true) -> SCNGeometrySource {
                let width = floating ? 4 : 2
                return SCNGeometrySource(data:package.data(range),semantic:semantic,vectorCount:part.count,
                    usesFloatComponents:floating,componentsPerVector:components,bytesPerComponent:width,dataOffset:0,dataStride:width*components)
            }
            let element = SCNGeometryElement(data:package.data(part.indices),primitiveType:.triangles,
                primitiveCount:part.indices[1]/6,bytesPerIndex:2)
            let normal = source(part.normals,.normal)
            let uv = source(part.uv,.texcoord,2)
            let geometry = SCNGeometry(sources:[source(part.positions,.vertex),normal,uv],elements:[element])
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.isDoubleSided = part.name == "hair" || part.name == "filaments"
            material.roughness.contents = part.name == "eyes" ? 0.22 : (part.name == "suit" ? 0.66 : 0.48)
            if part.texture[1]>0 {
                guard let image = UIImage(data:package.data(part.texture)) else { throw ProjectionAsset.Failure.damaged }
                material.diffuse.contents = image
                if part.name == "suit" { material.diffuse.wrapS = .repeat;material.diffuse.wrapT = .repeat }
            }
            geometry.materials = [material]
            let node = SCNNode(geometry:geometry)
            node.name = part.name
            if !part.targets.isEmpty {
                // The baker writes absolute vertex positions (base + delta).
                // Additive mode treats these as offsets, scaling the entire
                // face away from the garment, eye and hair bindings.
                morph.calculationMode = .normalized
                morph.targets = part.targets.map {
                    SCNGeometry(sources:[source($0,.vertex),normal,uv],elements:[element])
                }
                node.morpher = morph
            }
            let skin = SCNSkinner(baseGeometry:geometry,bones:joints,boneInverseBindTransforms:inverses,
                boneWeights:source(part.weights,.boneWeights,4),boneIndices:source(part.bones,.boneIndices,4,false))
            skin.skeleton = joints.first
            node.skinner = skin
            surfaces[part.name] = node
            projection.addChildNode(node)
        }
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.zNear = 1;camera.camera?.zFar = 80
        camera.position = SCNVector3(0,0,30)
        scene.rootNode.addChildNode(camera)
        for (light,point,power) in [(key,SCNVector3(-6,8,9),890),(rim,SCNVector3(4,5,-7),680)] {
            light.type = .directional;light.intensity = CGFloat(power)
            let lamp = SCNNode();lamp.light = light;lamp.position = point
            scene.rootNode.addChildNode(lamp);lamp.look(at:SCNVector3Zero)
        }
        let fill = SCNLight();fill.type = .ambient;fill.intensity = 360
        let bounce = SCNNode();bounce.light = fill;scene.rootNode.addChildNode(bounce)
        // A plain SCNParticleSystem draws square billboards. Use a
        // premultiplied, feathered sprite and emit from the hair instead.
        spray.particleImage = Self.sprite
        spray.birthLocation = .surface
        spray.emitterShape = surfaces["hair"]?.geometry
        spray.particleLifeSpan = 0.48;spray.particleVelocity = 0.58;spray.spreadingAngle = 75
        spray.blendMode = .additive;spray.particleColorVariation = SCNVector4(0,0,0.12,0.34)
        spray.birthRate = 0
        root.addParticleSystem(spray)
    }
    private static let sprite:CGImage? = {
        var pixels = [UInt8]()
        for y in 0..<32 {
            for x in 0..<32 {
                let dx = (Double(x)-15.5)/16,dy = (Double(y)-15.5)/16
                let v = UInt8(220*pow(max(0,1-dx*dx-dy*dy),4))
                pixels.append(contentsOf:[v,v,v,v])
            }
        }
        guard let source = CGDataProvider(data:Data(pixels) as CFData) else { return nil }
        return CGImage(width:32,height:32,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:128,
                       space:CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider:source,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }()
    private func rgb(_ code:Int) -> SIMD3<Double> {
        SIMD3(Double(code>>16 & 255),Double(code>>8 & 255),Double(code & 255))/255
    }
    private func tint(_ v:SIMD3<Double>,_ scale:Double = 1) -> UIColor {
        UIColor(red:CGFloat(min(1,v.x*scale)),green:CGFloat(min(1,v.y*scale)),blue:CGFloat(min(1,v.z*scale)),alpha:1)
    }
    private func angle(_ name:String,_ x:Double = 0,_ y:Double = 0,_ z:Double = 0) {
        bones[name]?.eulerAngles = SCNVector3(Float(x),Float(y),Float(z))
    }
    func renderer(_ renderer:SCNSceneRenderer,updateAtTime now:TimeInterval) {
        guard let p = lock.withLock({value}) else { return }
        let dt = now-prior
        let instant = prior == 0 || !p.active
        if !instant { budget.sample(dt,rate:p.rate) }
        prior = now
        let delta = min(0.08,max(0,dt))
        if p.active { time += delta*p.speed }
        let t = p.active ? time : 0
        let k = instant ? 1 : 1-exp(-delta*7)
        let small = p.quiet || budget.reduced || p.detail==0
        let full = p.form == .body || p.form == .immersive
        let free = p.form == .ambient || p.form == .environment || p.dissolving
        let wide = full || free
        let portrait = p.form == .portrait
        let scale = wide ? 17.6 : p.form == .floating ? 9.7 : portrait ? 3.26 : 4.68
        let target = wide ? -0.14 : p.form == .floating ? 3.61 : portrait ? 6.54 : 5.99
        crop += (scale-crop)*k;focus += (target-focus)*k
        camera.camera?.orthographicScale = crop*0.53;camera.position.y = Float(focus)
        let pose = FridayPose(time:t,travel:p.travel,turn:p.turn,expression:p.expression,gesture:p.gestures,mood:p.mood)
        expression.update(pose:pose,signal:p.signal,elapsed:delta,snap:instant)
        let desired = p.mood == .celebrating || p.mood == .greeting ? 0.58 : p.mood == .speaking ? 0.19 : 0.12
        smile += (desired*p.expression-smile)*k
        wave += ((pose.lift+p.signal.pulse*0.18)*p.gestures-wave)*k
        posture.advance(delta,speed:p.travel,waiting:full && pose.resting,active:p.active)
        rotation += (p.yaw-rotation)*k
        look += (pose.gaze-look)*k
        blend += ((free ? 1 : 0)-blend)*k
        color += (rgb(p.color)-color)*k
        let vector = p.direction ?? .zero
        let reach = max(1,hypot(Double(vector.x),Double(vector.y)))
        aimX += ((p.active ? Double(vector.x)/reach : 0)-aimX)*k
        aimY += ((p.active ? Double(vector.y)/reach : 0)-aimY)*k
        let level = p.signal.pulse
        let breath = sin(t*1.61+0.2*sin(t*0.53))
        root.position.y = Float(0.035*breath-1.45*posture.seat)
        root.eulerAngles.y = Float(rotation+posture.seat*0.26+look*0.24+0.068*sin(t*0.75))
        angle("spine01",0.08*posture.lean+0.009*breath,0.041*sin(t*0.67),0.017*sin(t*0.58))
        angle("head",aimY*0.16+expression.nod+sin(t*1.33)*0.022+level*0.026,aimX*0.31+look*0.22+sin(t*0.81)*0.055,-0.027+0.033*sin(t*0.68))
        bones["head"]?.scale.x = Float(0.965+0.07*p.face)
        let closure = min(1,max(0,1-pose.blink+0.12*(0.5-p.eyes)))
        let face = ProjectionPose.weights(blink:closure,jaw:expression.jaw,smile:smile,brow:expression.brow,shimmer:p.signal.shimmer)
        for i in face.indices { morph.setWeight(CGFloat(face[i]),forTargetAt:i) }
        for (suffix,s) in [(".L",1.0),(".R",-1.0)] {
            let stride = posture.stride*s
            let aim = min(1,max(0,s*aimX)+(s>0 ? abs(aimY)*0.7 : 0))*p.gestures
            let lift = min(1,(s>0 ? wave : wave*0.16)+aim)
            angle("eye"+suffix,aimY*0.15-expression.gaze.y*0.13,aimX*0.16+expression.gaze.x*0.19-s*0.008)
            angle("upperarm01"+suffix,0.12*stride,0,s*(-0.60+lift*0.51+aim*(0.88-aimY*0.74)))
            angle("lowerarm01"+suffix,-0.53*lift-0.76*posture.seat,0.03*stride,s*lift*0.21)
            angle("wrist"+suffix,0.12*lift,s*0.22*lift,0.11*lift*sin(5*t))
            angle("upperleg01"+suffix,-0.28*stride-1.32*posture.seat,0,-s*0.055)
            angle("lowerleg01"+suffix,0.38*max(0,-stride)+1.46*posture.seat)
            angle("foot"+suffix,-0.16*max(0,-stride)+0.18*posture.seat)
            for i in 2...5 {
                angle("finger"+String(i)+"-1"+suffix,-0.125+0.074*lift,0,s*Double(i-3)*0.016*lift)
            }
        }
        for i in 0..<6 {
            let phase = t*(1.25+0.09*Double(i))+Double(i)
            let drift = sin(phase)*0.033*p.swirl+0.048*look
            angle("stream"+String(i),0.03*sin(phase*0.7),drift*0.45,drift)
        }
        let size = Float(1-blend*0.84)
        projection.scale = SCNVector3(size,size,size)
        projection.opacity = CGFloat(1-blend)
        synthetic += ((p.material==1 ? 1.0 : 0)-synthetic)*k
        glass += ((p.material==3 ? 1.0 : 0)-glass)*k
        hologram += ((p.material==2 ? 1.0 : 0)-hologram)*k
        counter += 1
        if instant || counter % (small ? 6 : 2) == 1 {
            lighting(p,small:small)
        }
    }
    #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
    private var captured = false
    private let calibrating = ProcessInfo.processInfo.arguments.contains("-PresenceCalibration")
    func renderer(_ renderer:SCNSceneRenderer,didRenderScene scene:SCNScene,atTime time:TimeInterval) {
        guard calibrating else { return }
        ProjectionCadence.shared.rendered()
        guard !captured else { return }
        captured = true
        DispatchQueue.main.async {
            NotificationCenter.default.post(name:Notification.Name("ProjectionFirstFrame"),object:nil)
        }
    }
    #endif
    private func lighting(_ p:PresenceInput,small:Bool) {
        let level = p.signal.pulse
        key.intensity = CGFloat(490+455*p.brightness+level*68)
        rim.intensity = CGFloat(410+470*p.ambient+level*110)
        rim.color = tint(color)
        let metal = 0.055+synthetic*0.43+glass*0.22
        for (id,node) in surfaces {
            guard let mat = node.geometry?.firstMaterial else { continue }
            let fine = id == "filaments"
            if fine { node.isHidden = small }
            mat.metalness.contents = metal
            if id=="hair" || fine {
                mat.diffuse.contents = tint(color,0.085+p.hair*0.115)
                mat.emission.contents = tint(color,(fine ? 0.64 : 0.032)*(0.55+p.hair+level*0.25))
            } else if id=="suit" {
                mat.multiply.contents = tint(rgb(p.accent)*0.43+SIMD3(repeating:0.65))
                mat.emission.contents = tint(color,0.025+0.055*hologram)
            } else {
                mat.emission.contents = tint(color,id=="eyes" ? 0.11 : 0.016+0.055*hologram)
                mat.roughness.contents = id=="eyes" ? 0.2 : 0.61-glass*0.24
            }
            mat.transparency = CGFloat(1-(id=="skin" ? 0.075 : 0.21)*glass-0.045*hologram)
        }
        spray.particleColor = tint(color)
        spray.particleSize = CGFloat(0.018*p.point)
        spray.birthRate = p.active && !small && Self.sprite != nil ? CGFloat((6+40*level+160*blend)*p.density) : 0
    }
}

/// Energy only, including the no-Metal and failed-resource path.
struct FridayCore:View {
    let rgb:Int
    let pulse:Double
    let animate:Bool
    var body:some View {
        TimelineView(.animation(minimumInterval:1.0/24,paused:!animate)) { clock in
            Canvas { context,size in
                let t = animate ? clock.date.timeIntervalSinceReferenceDate : 0
                let hue = FridayEnergy.signature.color(rgb)
                let d = min(size.width,size.height)
                context.translateBy(x:size.width/2,y:size.height/2)
                let r = d*0.46
                context.fill(Path(ellipseIn:CGRect(x:-r,y:-r,width:r*2,height:r*2)),
                    with:.radialGradient(Gradient(colors:[.white,hue,hue.opacity(0.12),.clear]),center:.zero,startRadius:0,endRadius:r))
                for i in 0..<7 {
                    var path = Path()
                    for j in 0...72 {
                        let angle = Double(j)*Double.pi/36
                        let phase = Double(i)*0.86+t*0.8
                        let amplitude = 0.27+0.08*sin(angle*3+phase)+0.052*pulse
                        let point = CGPoint(x:d*amplitude*cos(angle),y:d*amplitude*sin(angle)*cos(phase))
                        if j==0 { path.move(to:point) } else { path.addLine(to:point) }
                    }
                    context.stroke(path,with:.color(hue.opacity(0.84)),lineWidth:max(0.6,d*0.005))
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct PresenceScene:View {
    let input:PresenceInput
    @State private var rig:PresenceRig?
    @State private var compact = false
    var body:some View {
        ZStack {
            if let rig { ProjectionSurface(rig:rig,input:input) }
            if rig == nil || compact {
                FridayCore(rgb:input.color,pulse:input.signal.pulse,animate:input.active && !input.quiet)
                    .transition(.opacity.combined(with:.scale(scale:0.22)))
            }
        }
        .onChange(of:input.dissolving || input.form == .ambient || input.form == .environment,initial:true) { _,value in
            withAnimation(input.active ? .easeInOut(duration:0.38) : nil) { compact = value }
        }
        .task(id:input.detailed) {
            let detail = input.detailed
            let work = Task.detached(priority:.userInitiated) { () -> PresenceRig? in
                for level in (detail ? [true,false] : [false]) {
                    guard !Task.isCancelled else { return nil }
                    do {
                        let assets = try await ProjectionLibrary.shared.package(detailed:level)
                        try Task.checkCancellation()
                        return try PresenceRig(assets)
                    } catch { continue }
                }
                return nil
            }
            let result = await withTaskCancellationHandler(operation:{ await work.value },onCancel:{work.cancel()})
            if !Task.isCancelled { rig = result }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) { _ in
            Task { await ProjectionLibrary.shared.purge() }
        }
    }
}

private struct ProjectionSurface:UIViewRepresentable {
    let rig:PresenceRig
    let input:PresenceInput
    func makeUIView(context:Context) -> SCNView {
        let view = SCNView(frame:.zero,options:nil)
        view.backgroundColor = .clear;view.isOpaque = false;view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true;view.autoenablesDefaultLighting = false
        return view
    }
    func updateUIView(_ view:SCNView,context:Context) {
        rig.submit(input)
        if view.scene !== rig.scene {
            view.delegate = nil;view.scene = rig.scene;view.pointOfView = rig.camera;view.delegate = rig
        }
        view.preferredFramesPerSecond = input.rate
        view.contentScaleFactor = input.quiet ? 1 : min(input.detailed ? 3 : 2,view.traitCollection.displayScale)
        view.isPlaying = input.active;view.rendersContinuously = input.active
        if !input.active { view.setNeedsDisplay() }
    }
    static func dismantleUIView(_ view:SCNView,coordinator:()) {
        view.isPlaying = false;view.rendersContinuously = false;view.delegate = nil;view.scene = nil
    }
}
