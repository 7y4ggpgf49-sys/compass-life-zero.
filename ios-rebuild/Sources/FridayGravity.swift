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
            rect.insetBy(dx:-radius,dy:-radius).contains(center)
        }
    }
    static let supported:Bool = {
        guard !ProcessInfo.processInfo.arguments.contains("-CompassCanvasOnly"),
              let names = MTLCreateSystemDefaultDevice()?.makeDefaultLibrary()?.functionNames else { return false }
        return names.contains("fridayLens") && names.contains("fridayInfall")
    }()
    let frames = CurrentValueSubject<Frame?,Never>(nil)
    let touches = PassthroughSubject<CGPoint,Never>()
    var surfaces:[UUID:CGRect] = [:]
    var latestMessage:CGRect?
    var lastPosition:CGPoint?
}

private struct GravityKey:EnvironmentKey {
    static let defaultValue:FridayGravity? = nil
}

extension EnvironmentValues {
    var fridayGravity:FridayGravity? {
        get { self[GravityKey.self] }
        set { self[GravityKey.self] = newValue }
    }
}

private struct GravitySurface:ViewModifier {
    @Environment(\.fridayGravity) private var field
    @State private var frame:CGRect = .zero
    @State private var sample:FridayGravity.Frame?
    @State private var identifier = UUID()
    let message:Bool
    func body(content:Content) -> some View {
        let center = sample?.center ?? .zero
        let shader = ShaderLibrary.default.fridayLens(
            .float2(Float(center.x-frame.minX),Float(center.y-frame.minY)),
            .float(Float(sample?.radius ?? 110)),.float(Float(sample?.strength ?? 0)),
            .float(Float(sample?.motion ?? 0)),.float(Float(sample?.phase ?? 0)))
        content
            .distortionEffect(shader,maxSampleOffset:CGSize(width:22,height:22),isEnabled:sample != nil)
            .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { rect in
                frame = rect
                field?.surfaces[identifier] = rect
                if message { field?.latestMessage = rect }
                update(field?.frames.value,rect)
            }
            .onReceive(field?.frames.eraseToAnyPublisher() ?? Empty<FridayGravity.Frame?,Never>().eraseToAnyPublisher()) {
                update($0,frame)
            }
            .onDisappear {
                field?.surfaces.removeValue(forKey:identifier)
                if message && field?.latestMessage == frame { field?.latestMessage = nil }
                sample = nil
            }
    }
    private func update(_ value:FridayGravity.Frame?,_ rect:CGRect) {
        let next = value?.touches(rect) == true ? value : nil
        if sample != next { sample = next }
    }
}

extension View {
    /// Keep UIKit controls and the navigation stack outside the rasterized
    /// surface. Only drawing changes. Layout and hit testing retain their frames.
    func fridayLens(message:Bool = false) -> some View {
        modifier(GravitySurface(message:message))
    }
}
