import SwiftUI
@preconcurrency import SceneKit
import Metal

struct PresenceInput {
    let mood:SingularityMood,form:FridayForm,signal:FridaySignal
    let active:Bool,quiet:Bool,dissolving:Bool
    var travel:Double,turn:Double,expression:Double,gestures:Double,brightness:Double
    let density:Double,point:Double,swirl:Double,ambient:Double,speed:Double
    var color:Int,accent:Int,material:Int,detail:Int,rate:Int
    let eyes:Double,hair:Double,face:Double
}

private extension PresenceMesh {
    func geometry() -> SCNGeometry {
        let v = vertices.map{SCNVector3($0.x,$0.y,$0.z)}
        let n = normals.map{SCNVector3($0.x,$0.y,$0.z)}
        return SCNGeometry(sources:[SCNGeometrySource(vertices:v),SCNGeometrySource(normals:n)],
                           elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
    }
}

/// Nodes belong to a single scene. The render delegate receives only scalar
/// inputs. It never reads the SwiftUI environment or any model context.
final class PresenceRig:NSObject,SCNSceneRendererDelegate,@unchecked Sendable {
    let scene = SCNScene()
    let camera = SCNNode()
    private let body = SCNNode(),head = SCNNode(),jaw = SCNNode(),locks = SCNNode()
    private let skin = SCNMaterial(),cloth = SCNMaterial(),trim = SCNMaterial(),hair = SCNMaterial(),lips = SCNMaterial()
    private let dark = SCNMaterial(),glint = SCNMaterial(),white = SCNMaterial()
    private let key = SCNLight(),rim = SCNLight(),fill = SCNLight()
    private let morph = SCNMorpher(),spray = SCNParticleSystem()
    private var eyes = [SCNNode](),pupils = [SCNNode](),brows = [SCNNode]()
    private var arms = [SCNNode](),forearms = [SCNNode](),legs = [SCNNode](),knees = [SCNNode]()
    private var prior = 0.0,time = 0.0,blend = 0.0,crop = 0.0,focus = 0.0,wave = 0.0,look = 0.0
    private var expression = FridayExpression()
    private var lastAlpha = -1.0
    private var smile = 0.0,walk = 0.0,color = SIMD3<Double>.zero
    private var counter = 0, budget = MotionBudget(),previousMaterial = -1
    private let lock = NSLock()
    private var value:PresenceInput?
    func submit(_ input:PresenceInput) { lock.withLock { value = input } }
    private func attach(_ parent:SCNNode,_ pos:SCNVector3) -> SCNNode {
        let node = SCNNode();node.position = pos;parent.addChildNode(node);return node
    }
    @discardableResult private func volume(_ parent:SCNNode,_ pos:SCNVector3,_ radii:SCNVector3,_ finish:SCNMaterial) -> SCNNode {
        let node = attach(parent,pos)
        let sphere = SCNSphere(radius:1)
        sphere.segmentCount = 16;sphere.materials = [finish]
        node.geometry = sphere;node.scale = radii
        return node
    }
    private func light(_ lamp:SCNLight,_ pos:SCNVector3,_ power:CGFloat) {
        let node = attach(scene.rootNode,pos)
        node.light = lamp;lamp.type = .omni;lamp.intensity = power
    }
    override init() {
        super.init()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.zNear = 0.01;camera.camera?.zFar = 12
        camera.position = SCNVector3(0,0,4)
        scene.rootNode.addChildNode(camera);scene.rootNode.addChildNode(body)
        light(key,SCNVector3(-1.3,2.3,2.1),900)
        light(rim,SCNVector3(1.1,1.4,-1.2),1450)
        light(fill,SCNVector3(1,-0.2,2.5),380)
        scene.lightingEnvironment.contents = UIColor(white:0.55,alpha:1)
        scene.lightingEnvironment.intensity = 0.42
        for m in [skin,cloth,trim,hair,lips,dark,glint,white] {
            m.lightingModel = .physicallyBased
            m.roughness.contents = 0.45
        }
        cloth.metalness.contents = 0.54;trim.metalness.contents = 0.68
        hair.roughness.contents = 0.27
        dark.diffuse.contents = UIColor(white:0.028,alpha:1)
        white.diffuse.contents = UIColor(white:0.89,alpha:1)
        glint.emission.contents = UIColor.white
        lips.diffuse.contents = UIColor(red:0.53,green:0.19,blue:0.2,alpha:1)
        let suit = SCNNode(geometry:PresenceMesh.suit.geometry())
        suit.geometry?.materials = [cloth];body.addChildNode(suit)
        volume(body,.init(0,0.59,0),.init(0.057,0.122,0.052),skin)
        volume(body,.init(0,0.574,0),.init(0.071,0.019,0.066),trim)
        volume(body,.init(0,0.19,0),.init(0.11,0.018,0.09),trim)
        volume(body,.init(0,0.485,0.097),.init(0.018,0.034,0.014),trim)
        head.position = .init(0,0.765,0.007);body.addChildNode(head)
        let mask = SCNNode(geometry:PresenceMesh.face.geometry())
        mask.geometry?.materials = [skin];head.addChildNode(mask)
        morph.targets = [PresenceMesh.smile.geometry()];morph.calculationMode = .normalized;mask.morpher = morph
        head.addChildNode(locks)
        volume(locks,.init(0,0.037,-0.055),.init(0.113,0.125,0.113),hair)
        volume(locks,.init(-0.026,0.107,0.013),.init(0.092,0.051,0.073),hair).eulerAngles.z = 0.32
        for sign:Float in [-1,1] {
            let eye = attach(head,.init(sign*0.037,0.001,0.08));eyes.append(eye)
            volume(eye,.init(0,0,0),.init(0.023,0.008,0.007),white)
            eye.eulerAngles.y = sign*0.35;eye.eulerAngles.z = sign*0.095
            let pupil = attach(eye,.init(0,0,0.006));pupils.append(pupil)
            volume(pupil,.init(0,0,0),.init(0.0078,0.0078,0.002),trim)
            volume(pupil,.init(0,0,0.0018),.init(0.004,0.004,0.001),dark)
            volume(pupil,.init(-0.002,0.003,0.003),.init(0.0015,0.0015,0.001),glint)
            volume(eye,.init(0,0.007,0.004),.init(0.024,0.0018,0.002),dark)
            let brow = volume(head,.init(sign*0.04,0.028,0.094),.init(0.026,0.0037,0.003),hair)
            brow.eulerAngles.y = sign*0.44;brows.append(brow)
            volume(head,.init(sign*0.097,-0.016,0),.init(0.012,0.028,0.012),skin)
            volume(head,.init(sign*0.098,-0.053,0.008),.init(0.007,0.019,0.007),trim)
            volume(head,.init(sign*0.012,-0.074,0.105),.init(0.018,0.0044,0.004),lips).eulerAngles.z = -sign*0.12
            for n in 0..<7 {
                let strand = Float(n)
                let x = sign*(0.09+strand*0.007)
                let ribbon = volume(locks,.init(x,-0.079-strand*0.008,0.035-strand*0.021),.init(0.017,0.177+strand*0.014,0.021),n == 4 ? trim : hair)
                ribbon.eulerAngles.z = sign*(0.055+strand*0.032)
                ribbon.eulerAngles.x = 0.16
            }
            let shoulder = attach(body,.init(sign*0.185,0.502,0));arms.append(shoulder)
            volume(shoulder,.init(0,-0.115,0),.init(0.054,0.169,0.055),cloth)
            let elbow = attach(shoulder,.init(0,-0.26,0));forearms.append(elbow)
            volume(elbow,.init(0,-0.111,0),.init(0.04,0.15,0.042),cloth)
            volume(elbow,.init(0,-0.217,0),.init(0.032,0.019,0.035),trim)
            volume(elbow,.init(0,-0.269,0),.init(0.033,0.056,0.019),skin)
            for finger in 0..<5 {
                let x = Float(finger-2)
                volume(elbow,.init(x*0.012,-0.329+abs(x)*0.009,0),.init(0.0058,0.045-abs(x)*0.006,0.007),skin)
            }
            let hip = attach(body,.init(sign*0.08,-0.068,0));legs.append(hip)
            volume(hip,.init(0,-0.155,0),.init(0.078,0.247,0.085),cloth)
            let knee = attach(hip,.init(0,-0.367,0));knees.append(knee)
            volume(knee,.init(0,-0.19,0),.init(0.052,0.218,0.057),cloth)
            volume(knee,.init(0,-0.39,0.044),.init(0.043,0.044,0.1),trim)
        }
        jaw.position = .init(0,-0.083,0.105);head.addChildNode(jaw)
        volume(jaw,.init(0,0,0),.init(0.026,0.005,0.004),lips)
        let mouth = volume(head,.init(0,-0.078,0.103),.init(0.024,0.003,0.003),dark)
        mouth.name = "mouth"
        spray.emitterShape = PresenceMesh.suit.geometry()
        spray.birthLocation = .surface;spray.particleLifeSpan = 1.55;spray.particleLifeSpanVariation = 0.3
        spray.emittingDirection = .init(0,1,0);spray.birthDirection = .constant
        spray.spreadingAngle = 21;spray.particleVelocity = 0.39;spray.particleVelocityVariation = 0.2
        spray.blendMode = .additive;spray.particleSize = 0.008;spray.birthRate = 0
        spray.isLocal = true;body.addParticleSystem(spray)
    }
    private func rgb(_ code:Int) -> SIMD3<Double> {
        SIMD3(Double((code>>16)&255),Double((code>>8)&255),Double(code&255))/255
    }
    private func tint(_ v:SIMD3<Double>,_ scale:Double = 1) -> UIColor {
        UIColor(red:min(1,max(0,v.x*scale)),green:min(1,max(0,v.y*scale)),blue:min(1,max(0,v.z*scale)),alpha:1)
    }
    func renderer(_ renderer:SCNSceneRenderer,updateAtTime now:TimeInterval) {
        guard let p = lock.withLock({value}) else { return }
        let dt = now-prior
        let instant = prior == 0 || !p.active
        if !instant { budget.sample(dt,rate:p.rate) }
        prior = now
        let delta = min(0.05,max(0,dt))
        if p.active { time += delta*p.speed }
        let t = p.active ? time : 0
        let k = instant ? 1 : 1-exp(-delta*6.5)
        let small = p.quiet || budget.reduced
        let full = p.form == .body || p.form == .immersive
        let free = p.form == .ambient || p.form == .environment || p.dissolving
        let wide = full || free
        let portrait = p.form == .portrait
        let scale = wide ? 2.04 : p.form == .floating ? 1.17 : portrait ? 0.45 : 0.65
        let target = wide ? 0.0 : p.form == .floating ? 0.404 : portrait ? 0.73 : 0.645
        crop += (scale-crop)*k;focus += (target-focus)*k
        camera.camera?.orthographicScale = crop;camera.position.y = Float(focus)
        let pose = FridayPose(time:t,travel:p.travel,turn:p.turn,expression:p.expression,gesture:p.gestures,mood:p.mood)
        expression.update(pose:pose,signal:p.signal,elapsed:delta,snap:instant)
        let desired = p.mood == .celebrating || p.mood == .greeting ? 0.9 : p.mood == .speaking ? 0.32 : 0.05
        smile += (desired*p.expression-smile)*k
        let attentive = p.mood == .listening || p.mood == .approval
        wave += ((pose.lift+(attentive ? 0.24 : 0))*p.gestures-wave)*k
        walk += (p.travel-walk)*k;look += (pose.gaze-look)*k
        blend += ((free ? 1 : 0)-blend)*k
        color += (rgb(p.color)-color)*k
        let level = p.signal.pulse
        let breath = sin(t*1.61+0.2*sin(t*0.53))
        body.position.y = Float(0.012*breath)
        body.eulerAngles.y = Float(look*0.19+0.085*sin(t*0.75))
        head.eulerAngles = .init(Float(expression.nod+sin(t*1.33)*0.028),Float(look*0.29+sin(t*0.81)*0.08),Float(0.055*sin(t*0.68)))
        locks.eulerAngles.z = Float(0.028*sin(t*1.76)*p.swirl)
        head.scale.x = Float(0.93+0.14*p.face)
        morph.setWeight(CGFloat(smile),forTargetAt:0)
        let mouth = expression.jaw
        jaw.position.y = Float(-0.083-0.016*mouth)
        jaw.scale.x = Float(1+smile*0.14)
        if let gap = head.childNode(withName:"mouth",recursively:false) {
            gap.position.y = Float(-0.078-0.007*mouth);gap.scale.y = Float(0.003+0.008*mouth)
        }
        for i in 0..<2 {
            let s:Double = i == 0 ? -1 : 1
            eyes[i].scale.y = Float(max(0.055,pose.blink)*(0.88+0.24*p.eyes))
            pupils[i].position.x = Float(expression.gaze.x*0.006-s*0.001)
            pupils[i].position.y = Float(expression.gaze.y*0.004)
            pupils[i].position.z = Float(0.006-0.001*abs(expression.gaze.x))
            brows[i].position.y = Float(0.028+0.003*wave+0.002*smile+0.005*expression.brow)
            brows[i].eulerAngles.z = Float(-s*(0.12-smile*0.11+expression.brow*0.13))
            let gait = sin(t*5)*s*walk
            arms[i].eulerAngles.z = Float(s*(0.12+0.034*breath+(i == 1 ? wave*0.67 : 0)))
            arms[i].eulerAngles.x = Float(gait*0.23)
            forearms[i].eulerAngles.x = Float(-0.17-(i == 1 ? wave*1.58 : 0))
            forearms[i].eulerAngles.z = Float(i == 1 ? wave*(0.65+0.12*sin(t*4)) : 0)
            legs[i].eulerAngles.x = Float(-gait*0.35)
            knees[i].eulerAngles.x = Float(max(0,gait)*0.55)
        }
        let density = min(1,max(0,p.density))
        spray.birthRate = p.active ? CGFloat((small ? 22.0 : 146.0)*density*(1+blend*2+level)) : 0
        spray.particleSize = CGFloat(0.004+0.009*p.point)
        spray.particleVelocity = CGFloat(0.25+p.swirl*0.23+p.signal.shimmer*0.3)
        let alpha = (p.material == 2 ? 0.48 : 1.0)*(1-blend*0.91)
        if abs(alpha-lastAlpha) > 0.001 {
            for node in body.childNodes { node.opacity = CGFloat(alpha) }
            lastAlpha = alpha
        }
        counter += 1
        if instant || previousMaterial != p.material || counter % (small ? 6 : 3) == 0 {
            previousMaterial = p.material
            let secondary = rgb(p.accent)
            let synthetic = p.material == 1
            let base = SIMD3<Double>(0.78,0.504,0.39)
            skin.diffuse.contents = tint(synthetic ? secondary*0.55 : base*0.68+color*0.32)
            skin.metalness.contents = synthetic ? 0.68 : 0.08
            skin.emission.contents = tint(color,p.detail == 0 ? 0.34 : 0.075)
            cloth.diffuse.contents = tint(secondary,0.48)
            hair.diffuse.contents = tint(color,0.06+p.hair*0.42)
            trim.diffuse.contents = tint(color);trim.emission.contents = tint(color,0.32+0.55*level)
            rim.color = tint(color);spray.particleColor = tint(color)
            key.intensity = CGFloat(410+670*p.brightness+level*180)
            rim.intensity = CGFloat(560+980*p.ambient+level*530)
        }
    }
}

struct PresenceScene:UIViewRepresentable {
    let input:PresenceInput
    func makeCoordinator() -> PresenceRig { PresenceRig() }
    func makeUIView(context:Context) -> SCNView {
        let view = SCNView(frame:.zero,options:nil)
        view.backgroundColor = .clear;view.isOpaque = false;view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true;view.autoenablesDefaultLighting = false
        let rig = context.coordinator
        rig.submit(input);view.scene = rig.scene;view.pointOfView = rig.camera;view.delegate = rig
        return view
    }
    func updateUIView(_ view:SCNView,context:Context) {
        context.coordinator.submit(input)
        view.preferredFramesPerSecond = input.rate
        view.contentScaleFactor = input.quiet ? 1 : min(3,view.traitCollection.displayScale)
        view.isPlaying = input.active;view.rendersContinuously = input.active
        if !input.active { view.setNeedsDisplay() }
    }
    static func dismantleUIView(_ view:SCNView,coordinator:PresenceRig) {
        view.isPlaying = false;view.rendersContinuously = false;view.delegate = nil;view.scene = nil
    }
}
