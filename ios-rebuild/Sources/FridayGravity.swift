import SwiftUI

/// Observe only a mounted communication surface. The view tree and workspace
/// controls need no polling or geometry observers while Friday is hidden.
struct FridaySurfaceBounds:ViewModifier {
    let owner:LivingFriday
    @State private var id = UUID()
    func body(content:Content) -> some View {
        content
            .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { frame in
                owner.surfaceFrames[id] = frame
            }
            .onDisappear { owner.surfaceFrames.removeValue(forKey:id) }
    }
}
