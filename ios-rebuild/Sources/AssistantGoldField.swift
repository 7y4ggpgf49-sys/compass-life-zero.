import SwiftUI

/// Pass only the last laid-out chat bubble to the decorative layer.
struct AssistantBubbleBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let next = nextValue() { value = next }
    }
}

struct AssistantGoldField: ViewModifier {
    let level: Float
    let listening: Bool
    let speaking: Bool
    let turn: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var visible = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var touch: CGPoint?
    @State private var touched = Date.distantPast
    @State private var sent = Date.distantPast

    private var animate: Bool { visible && phase == .active && !reduceMotion && !lowPower }

    func body(content: Content) -> some View {
        content
            .backgroundPreferenceValue(AssistantBubbleBounds.self) { anchor in
                GeometryReader { proxy in
                    let bubble = anchor.map { proxy[$0] }
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !animate)) { clock in
                        Canvas { context, size in
                            draw(in: &context, size: size, now: clock.date, bubble: bubble)
                        }
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .background(Color.black)
            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { value in
                guard animate else { return }
                touch = value.location
                touched = .now
            }, including: animate ? .all : .subviews)
            .onChange(of: turn) { old, new in
                if new > old && animate { sent = .now }
            }
            .onAppear {
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
                visible = true
            }
            .onDisappear { visible = false }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, now: Date, bubble: CGRect?) {
        let moving = animate
        let t = moving ? now.timeIntervalSinceReferenceDate : 0
        let w = Double(size.width), h = Double(size.height)
        let energy = moving ? (listening ? Double(level) : speaking ? 0.35 + 0.15 * sin(5 * t) : 0) : 0
        let attraction = moving ? max(0, 1 - max(0, now.timeIntervalSince(touched)) / 1.4) : 0
        let formation = moving ? sin(.pi * min(1, max(0, now.timeIntervalSince(sent)) / 1.6)) : 0
        let count = moving ? 86 : 36
        for index in 0..<count {
            let seed = Double(index)
            let phase = seed * 2.39996
            let depth = 0.5 + 0.5 * cos(phase)
            let drift = t * (0.07 + depth * 0.06)
            var x = w * (0.5 + 0.48 * sin(phase + drift))
            var y = h * (0.5 + 0.46 * sin(phase * 1.63 - drift * 0.7))
            let swirl = drift * 4 + phase + sin(y * 0.02 + t * 0.2)
            x += (13 + energy * 22) * cos(swirl)
            y += (19 + energy * 30) * sin(swirl)
            if attraction > 0, let touch {
                let radius = (8 + 62 * depth) * (1.2 - attraction * 0.6)
                let spin = phase + t * 2.3 + depth * 3
                let tx = Double(touch.x), ty = Double(touch.y)
                let weight = attraction * min(1, 180 / max(1, hypot(tx - x, ty - y)))
                x += (tx + radius * cos(spin) - x) * weight
                y += (ty + radius * sin(spin) - y) * weight
            } else if formation > 0.001, index.isMultiple(of: 2), let bubble {
                // Superellipse following the message's rounded edge.
                let u = cos(phase), v = sin(phase)
                let dx = (u < 0 ? -1.0 : 1.0) * pow(abs(u), 0.28)
                let dy = (v < 0 ? -1.0 : 1.0) * pow(abs(v), 0.28)
                x += (Double(bubble.midX) + dx * (Double(bubble.width) / 2 + 4) - x) * formation
                y += (Double(bubble.midY) + dy * (Double(bubble.height) / 2 + 4) - y) * formation
            }
            let radius = 0.55 + depth * 0.95 + energy * 0.8
            let tint = Color(red: 1, green: 0.69 + depth * 0.15, blue: 0.28 + depth * 0.22)
            let alpha = 0.12 + 0.28 * depth + 0.16 * energy
            let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            if depth > 0.8 {
                context.fill(Path(ellipseIn: dot.insetBy(dx: -2, dy: -2)), with: .color(tint.opacity(alpha * 0.12)))
            }
            context.fill(Path(ellipseIn: dot), with: .color(tint.opacity(alpha)))
        }
    }
}
