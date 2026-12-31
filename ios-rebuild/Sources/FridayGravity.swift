import SwiftUI
import Combine

/// Existing layout landmarks are used only for steering and control avoidance.
final class FridayGravity {
    var interactingUntil:Double = 0
    let changes = PassthroughSubject<Void,Never>()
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

private struct GravitySurface:ViewModifier {
    @Environment(\.fridayGravity) private var field
    @State private var id = UUID()
    let role:FridayGravity.Landmark
    func body(content:Content) -> some View {
        content.onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { rect in
            guard field?.surfaces[id] != rect else { return }
            field?.surfaces[id] = rect
            field?.changes.send(())
        }
        .onAppear { field?.landmarks[id] = role }
        .onDisappear {
            field?.surfaces.removeValue(forKey:id)
            field?.landmarks.removeValue(forKey:id)
            field?.changes.send(())
        }
    }
}

extension View {
    func fridayLens(_ role:FridayGravity.Landmark = .ordinary) -> some View {
        modifier(GravitySurface(role:role))
    }
}
