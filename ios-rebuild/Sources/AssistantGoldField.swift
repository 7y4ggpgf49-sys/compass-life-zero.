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

    @AppStorage("compass.motion") private var motion = true
    private var animate: Bool { motion && visible && phase == .active && !reduceMotion && !lowPower }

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
        let count = moving ? 300 : 155
        let amplitude = min(w, h) * (0.42 + 0.08 * energy)
        let centerX = w * (0.50 + 0.19 * sin(t * 0.21))
        let centerY = h * (0.43 + 0.12 * cos(t * 0.17))
        let strength = turn == 0 || listening || speaking ? 1.0 : 0.50
        context.blendMode = .plusLighter
        // Ribbons of individual droplets share a moving curve. Different
        // angular velocities make each ribbon stretch and narrow over time.
        func current(_ angle: Double, _ lane: Double) -> CGPoint {
            let bend = sin(t * 0.7 + angle * 1.8)
            let r = amplitude * (0.10 + angle * 0.096 + 0.05 * bend + lane * 0.025)
            let theta = angle + t * 0.33 + lane * 0.02 + energy * 0.14
            let x = centerX + r * cos(theta)
            let y = centerY + r * sin(theta) * (0.56 + 0.18 * sin(t * 0.27)) + 0.32 * (x - centerX)
            return CGPoint(x: x, y: y)
        }
        for lane in -3...3 {
            var thread = Path()
            for n in 0...100 {
                let angle = Double(n) * 0.12 + 0.18 * sin(t * 0.55 + Double(lane))
                let point = current(angle, Double(lane) * sin(angle + t * 0.34))
                if n == 0 { thread.move(to: point) } else { thread.addLine(to: point) }
            }
            let gold = Color(red: 1, green: 0.64, blue: 0.14)
            context.stroke(thread, with: .color(gold.opacity(0.032 * strength)), lineWidth: 7)
            context.stroke(thread, with: .color(gold.opacity(0.20 * strength)), lineWidth: 0.55)
        }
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
            if !index.isMultiple(of: 4) {
                let angle = 6 + 5.9 * sin(phase + t * (0.05 + depth * 0.05))
                let lane = (1 + 2 * depth) * sin(phase * 7 + t)
                let point = current(angle, lane)
                x = point.x + 4 * cos(swirl)
                y = point.y + 4 * sin(swirl)
            }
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
            let alpha = (0.18 + 0.58 * depth + 0.20 * energy) * strength
            let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            if depth > 0.8 {
                context.fill(Path(ellipseIn: dot.insetBy(dx: -3, dy: -3)), with: .color(tint.opacity(alpha * 0.12)))
            }
            context.fill(Path(ellipseIn: dot), with: .color(tint.opacity(alpha)))
        }
    }
}
