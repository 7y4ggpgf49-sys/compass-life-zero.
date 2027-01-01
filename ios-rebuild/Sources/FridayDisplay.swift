import SwiftUI
@preconcurrency import SceneKit
import Metal

struct PresenceInput:Sendable {
    let direction:CGPoint?
    var yaw:Double = 0
    var transport:Double = 0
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

/// The shipped representation is a continuous bundle of light. The skinned
/// character remains available only for explicit, isolated simulator review.
struct PresenceScene:View {
    let input:PresenceInput
    var body:some View {
        #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
        if Self.inspectRig && input.form != .minimal {
            RigCalibrationScene(input:input)
        } else {
            energy
        }
        #else
        energy
        #endif
    }
    private var energy:some View {
        FridayCore(input:input)
            .animation(input.active ? .easeInOut(duration:0.32) : nil,value:input.color)
    }
    #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
    private static let inspectRig = ProcessInfo.processInfo.arguments.contains("-ProjectionRig")
        && ProcessInfo.processInfo.arguments.contains("-PresenceCalibration")
    #endif
}

/// Points on a twisted bundle in local space. Camera yaw and voice affect
/// the light paths, never the layout or size of the interactive target.
private struct EnergyFlow {
    struct Sample {
        let x,y,wave,fold:Double
        init(_ angle:Double) {
            x = cos(angle);y = sin(angle)
            wave = cos(3*angle);fold = sin(3*angle)
        }
    }
    static let samples = (0..<144).map { Sample(Double($0)*Double.pi/72) }
    let phase,roll,width,voice,shimmer,compression:Double
    func ribbon(_ index:Int,strands:Int,radius:Double,step:Int) -> Path {
        // Each layer shares the same trajectory with a slight phase lag.
        let fraction = Double(index)/Double(strands)
        let group = Double(index%3)
        let lane = 2*Double.pi*group/3
        let shift = lane+phase+fraction*1.2
        let c = cos(shift),s = sin(shift)
        let bank = roll+lane+0.33*sin(phase*0.7+fraction)
        let a = cos(bank),b = sin(bank)
        let thickness = width*(0.12+0.13*voice)*(1-compression*0.8)
        let squeeze = 0.65+compression*0.26+0.11*sin(shift*0.6)
        let plane = 0.71+0.09*cos(fraction*6.2831853)
        var path = Path()
        for j in stride(from:0,to:Self.samples.count,by:step) {
            let p = Self.samples[j]
            let twist = p.wave*c-p.fold*s
            let depth = p.wave*s+p.fold*c
            let ripple = shimmer*0.025*(twist*twist-depth*depth)
            let distance = min(0.985,plane+thickness*twist+ripple)
            let x = distance*p.x
            let y = distance*p.y*squeeze+depth*0.11*(1-compression)
            let point = CGPoint(x:radius*(a*x-b*y),y:radius*(b*x+a*y))
            if j == 0 { path.move(to:point) } else { path.addLine(to:point) }
        }
        path.closeSubpath()
        return path
    }
}

#if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
private final class EnergyProbe:@unchecked Sendable {
    static let shared = EnergyProbe()
    let enabled = ProcessInfo.processInfo.arguments.contains("-PresenceCalibration")
    private let lock = NSLock()
    private var captured = false
    func drewFrame() {
        guard enabled else { return }
        ProjectionCadence.shared.rendered()
        let notify = lock.withLock {
            if captured { return false }
            captured = true
            return true
        }
        if notify {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name:Notification.Name("ProjectionFirstFrame"),object:nil)
            }
        }
    }
}
#endif

/// One clock per mounted projection. Integrating time keeps the phase
/// continuous through speed changes and ignores time spent offscreen.
/// Canvas may render asynchronously, so this state never publishes into
/// SwiftUI and every mutation is protected by the same lock.
private final class EnergyClock:ObservableObject,@unchecked Sendable {
    private let lock = NSLock()
    private var phase = 0.0
    private var last:Double?
    private var budget = MotionBudget()
    private var ribbons = FridayRibbonBudget()
    func sample(now:Double,rate:Int,speed:Double,active:Bool) -> (time:Double,detail:Double) {
        lock.withLock {
            guard active else {
                last = nil
                return (phase,ribbons.detail)
            }
            if let previous = last {
                let gap = now-previous
                guard gap>0 else { return (phase,ribbons.detail) }
                if gap<0.5 {
                    budget.sample(gap,rate:rate)
                    ribbons.update(interval:gap,reduced:budget.reduced)
                    phase += min(0.08,gap)*min(1.5,max(0.5,speed))
                }
            }
            last = now
            return (phase,ribbons.detail)
        }
    }
}

private struct FridayCore:View,Animatable {
    @StateObject private var timer = EnergyClock()
    let input:PresenceInput
    var red,green,blue:Double
    init(input:PresenceInput) {
        self.input = input
        red = Double((input.color >> 16)&255)/255
        green = Double((input.color >> 8)&255)/255
        blue = Double(input.color&255)/255
    }
    var animatableData:AnimatablePair<Double,AnimatablePair<Double,Double>> {
        get { .init(red,.init(green,blue)) }
        set { red = newValue.first;green = newValue.second.first;blue = newValue.second.second }
    }
    var body:some View {
        let clockState = timer
        let idle = input.mood == .idle || input.mood == .quiet || input.mood == .waiting
        let limit = input.quiet ? 15 : (idle && !input.detailed && input.transport == 0 ? 24 : 60)
        let rate = max(1,min(input.rate,limit))
        TimelineView(.animation(minimumInterval:1/Double(rate),paused:!input.active)) { clock in
            Canvas(opaque:false,colorMode:.nonLinear,rendersAsynchronously:true) { context,size in
                let diameter = Double(min(size.width,size.height))
                guard diameter.isFinite,diameter>0 else { return }
                context.translateBy(x:size.width/2,y:size.height/2)
                let frame = clockState.sample(now:clock.date.timeIntervalSinceReferenceDate,
                    rate:rate,speed:input.speed,active:input.active)
                paint(&context,diameter:diameter,time:frame.time,detail:frame.detail)
                #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
                EnergyProbe.shared.drewFrame()
                #endif
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private func paint(_ g:inout GraphicsContext,diameter:Double,time:Double,detail:Double) {
        let richness = input.quiet || input.form == .minimal || input.detail == 0 ? 0.0 : detail
        let rich = input.detailed && diameter>110
        let compression = min(1,max(0,input.transport))
        let light = min(1,max(0.2,input.brightness))
        let beat = input.signal.pulse*min(1,max(0,input.expression))
        let tint = Color(red:red,green:green,blue:blue)
        let amber = Color(red:0.99,green:0.51,blue:0.1)
        let base = FridayEnergy.signature.color(input.accent)
        let glow = Color(red:1,green:0.91,blue:0.66)
        let r = diameter*0.46*(1-0.56*compression)
        let t = time
        let glass = input.material == 3
        let offset = input.dissolving ? 0.035 : 0
        let ambient = min(1,max(0,input.ambient))
        let ink = input.material == 1 ? 0.94 : (glass ? 0.38 : 0.72)
        let shell = Gradient(colors:[tint.opacity(0.82),base.opacity(ink),tint.opacity(0.28+ambient*0.17),.clear])
        halo(&g,radius:r*1.06,gradient:shell)
        let center = Gradient(colors:[.white,glow,tint,tint.opacity(0.34),.clear])
        let aperture = 0.34+0.16*min(1,max(0,input.eyes))
        let width = 0.72+min(1,max(0,input.face))*0.55
        let swirl = min(1,max(0,input.swirl))
        let twist = 0.22*sin(t*0.37)+0.38*swirl*cos(t*0.62)
        let yaw = input.yaw+twist+min(1,max(-1,input.turn))*0.17
        let flow = EnergyFlow(phase:t*0.76,roll:yaw,width:width,voice:beat,
                              shimmer:input.signal.shimmer,compression:compression)
        let strands = rich ? 27 : 12
        let step = FridayRibbonBudget.sampleStep(diameter:diameter)
        let line = FridayRibbonBudget.stroke(radius:r)
        let highlight = min(1,max(0,input.hair))
        let fade = 0.45+light*0.55
        let ribbon = Gradient(colors:[amber.opacity(0.3),tint.opacity(0.9),glow,tint,amber.opacity(0.35)])
        let angle = t*0.53+yaw
        let x = cos(angle)*r,y = sin(angle)*r
        let shading = GraphicsContext.Shading.linearGradient(ribbon,startPoint:CGPoint(x:-x,y:-y),endPoint:CGPoint(x:x,y:y))
        g.blendMode = .screen
        for i in 0..<strands {
            let weight = FridayRibbonBudget.weight(index:i,detail:richness)
            guard weight > 0 else { continue }
            let path = flow.ribbon(i,strands:strands,radius:r,step:step)
            if i<3 && richness>0 {
                g.opacity = 0.14*fade*richness
                g.stroke(path,with:.color(tint),lineWidth:line*5)
            }
            g.opacity = (i<3 ? 0.91 : (0.29+highlight*0.48))*fade*weight
            g.stroke(path,with:shading,lineWidth:i<3 ? line*1.75 : line)
        }
        g.opacity = fade
        halo(&g,radius:r*(aperture+beat*0.14+compression*0.18),gradient:center)
        if richness>0 {
            let count = Int(min(1,max(0,input.density)) * richness * (rich ? 156 : 20))
            let dot = max(0.55,diameter*0.0025)*min(2,max(0.5,input.point))
            var seeds = Path()
            for seed in FridaySpark.pool.prefix(count) {
                let theta = seed.u*Double.pi*2+t*(0.12+seed.w*0.28)
                let orbit = 0.36+seed.v*0.5+offset+sin(theta*3+t*0.37)*0.08
                let d = dot*(0.46+seed.w)
                let px = r*orbit*cos(theta),py = r*orbit*sin(theta)
                seeds.addEllipse(in:CGRect(x:px-d,y:py-d,width:d*2,height:d*2))
            }
            g.fill(seeds,with:.color(glow.opacity(0.88)))
        }
        if let target = input.direction,target.x.isFinite,target.y.isFinite {
            let length = hypot(target.x,target.y)
            if length>1 {
                let strength = min(1,max(0,input.gestures))
                g.translateBy(x:target.x/length*r*0.75,y:target.y/length*r*0.75)
                halo(&g,radius:r*0.22*strength,gradient:center)
            }
        }
    }
    private func halo(_ g:inout GraphicsContext,radius:Double,gradient:Gradient) {
        guard radius>0 else { return }
        let bounds = CGRect(x:-radius,y:-radius,width:radius*2,height:radius*2)
        g.fill(Path(ellipseIn:bounds),with:.radialGradient(gradient,center:.zero,startRadius:0,endRadius:radius))
    }
}

#if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
private struct RigCalibrationScene:View {
    let input:PresenceInput
    @State private var rig:PresenceRig?
    @State private var compact = false
    var body:some View {
        ZStack {
            if let rig { ProjectionSurface(rig:rig,input:input) }
            if rig == nil || compact {
                FridayCore(input:input)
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

#endif
