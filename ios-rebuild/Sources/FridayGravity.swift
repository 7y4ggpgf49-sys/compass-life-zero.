import SwiftUI
import Combine
import Metal

/// A scene-local stream, deliberately separate from LivingFriday.objectWillChange.
/// Only surfaces intersecting this frame or the previous one update their effect.
final class FridayGravity {
    struct Frame:Equatable {
        let center:CGPoint
        let radius, strength, motion, phase:CGFloat
        func touches(_ rect:CGRect) -> Bool {
            let dx = max(rect.minX-center.x,0,center.x-rect.maxX)
            let dy = max(rect.minY-center.y,0,center.y-rect.maxY)
            return dx*dx + dy*dy < radius*radius
        }
    }
    static let supported:Bool = {
        guard !ProcessInfo.processInfo.arguments.contains("-CompassCanvasOnly"),
              MTLCreateSystemDefaultDevice()?.makeDefaultLibrary() != nil else { return false }
        return true
    }()
    let frames = CurrentValueSubject<Frame?,Never>(nil)
    var interactingUntil:Double = 0
    var surfaces:[UUID:CGRect] = [:]
    enum Landmark { case ordinary, message, deadline, focus, control }
    var landmarks:[UUID:Landmark] = [:]
    var controls:[CGRect] { surfaces.compactMap { landmarks[$0.key] == .control ? $0.value : nil } }
    func visible(_ kind:Landmark,inside bounds:CGRect) -> CGRect? {
        let candidates = surfaces.compactMap { id,rect -> CGRect? in
            guard landmarks[id] == kind, rect.intersects(bounds) else { return nil }
            return rect.intersection(bounds)
        }
        // Messages are chronological. The first deadline is the next one due.
        return kind == .message ? candidates.max { $0.maxY < $1.maxY } : candidates.min { $0.minY < $1.minY }
    }
    var lastPosition:CGPoint?
}

private struct GravityKey:EnvironmentKey {
    static var defaultValue:FridayGravity? { nil }
}

extension EnvironmentValues {
    var fridayGravity:FridayGravity? {
        get { self[GravityKey.self] }
        set { self[GravityKey.self] = newValue }
    }
}

/// Keep one subscription per mounted surface. Off-field animation ticks
/// never publish view changes, even when the parent list is scrolling.
private final class GravitySite:ObservableObject {
    let id = UUID()
    weak var field:FridayGravity?
    var rect = CGRect.zero
    @Published var sample:FridayGravity.Frame?
    private var subscription:AnyCancellable?
    func attach(_ field:FridayGravity?,_ role:FridayGravity.Landmark) {
        detach()
        guard let field else { return }
        self.field = field
        field.landmarks[id] = role
        move(rect)
        if role != .control {
            subscription = field.frames.sink { [weak self] value in self?.update(value) }
        }
    }
    func move(_ frame:CGRect) {
        rect = frame
        guard let field else { return }
        if frame.isEmpty { field.surfaces.removeValue(forKey:id) }
        else { field.surfaces[id] = frame }
        if field.landmarks[id] != .control { update(field.frames.value) }
    }
    func detach() {
        subscription = nil
        field?.surfaces.removeValue(forKey:id)
        field?.landmarks.removeValue(forKey:id)
        field = nil
        sample = nil
    }
    private func update(_ value:FridayGravity.Frame?) {
        let next = value.flatMap { frame -> FridayGravity.Frame? in
            guard !rect.isEmpty,frame.touches(rect) else { return nil }
            let local = CGPoint(x:frame.center.x-rect.minX,y:frame.center.y-rect.minY)
            return .init(center:local,radius:frame.radius,strength:frame.strength,motion:frame.motion,phase:frame.phase)
        }
        if sample != next { sample = next }
    }
}

private struct GravitySurface:ViewModifier {
    @Environment(\.fridayGravity) private var field
    @StateObject private var site = GravitySite()
    let role:FridayGravity.Landmark
    func body(content:Content) -> some View {
        let sample = site.sample
        let center = sample?.center ?? .zero
        let shader = ShaderLibrary.default.fridayLens(
            .float2(Float(center.x),Float(center.y)),
            .float(Float(sample?.radius ?? 110)),.float(Float(sample?.strength ?? 0)),
            .float(Float(sample?.motion ?? 0)),.float(Float(sample?.phase ?? 0)))
        Group {
            if role == .control { content }
            else {
                content.distortionEffect(shader,maxSampleOffset:CGSize(width:54,height:54),isEnabled:sample != nil)
            }
        }
        .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { site.move($0) }
        .onAppear { site.attach(field,role) }
        .onDisappear { site.detach() }
    }
}

extension View {
    /// Keep UIKit controls and the navigation stack outside the rasterized
    /// surface. Only drawing changes. Layout and hit testing retain their frames.
    func fridayLens(_ role:FridayGravity.Landmark = .ordinary) -> some View {
        modifier(GravitySurface(role:role))
    }
}
