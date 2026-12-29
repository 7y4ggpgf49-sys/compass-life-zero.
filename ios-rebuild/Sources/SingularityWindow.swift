import SwiftUI
import SwiftData
import UIKit

/// Geometry probes only. All gestures and presentations live in the same
/// SwiftUI hierarchy as the selected tab. Never create or take a key window.
struct FridayHitZone:UIViewRepresentable {
    @EnvironmentObject private var owner:LivingFriday
    var bubble = false
    final class Marker:UIView {
        weak var owner:LivingFriday?
        var bubble = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            if bubble { owner?.bubble = self } else { owner?.orb = self }
        }
    }
    func makeUIView(context:Context) -> UIView {
        let view = Marker()
        view.owner = owner
        view.bubble = bubble
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }
    func updateUIView(_ view:UIView,context:Context) {}
}

@MainActor final class LivingFriday:ObservableObject {
    let gravity = FridayGravity()
    weak var orb:UIView?
    weak var bubble:UIView?
    var window:UIWindow? { orb?.window ?? bubble?.window }
    @Published var openRequest = UUID()
    @Published var backRequest = UUID()
    @Published var origin:String?
    @Published var phase:ScenePhase = .inactive
    @Published var area = "Home"
    @Published var expanded = false
    @Published var menu = false
    @Published var hiddenUntil:Date?
    @Published var listeningRequest = UUID()
    @Published var command = UUID()
    @Published var announcement = UUID()
    @Published var busy = false
    @Published var action = false
    @Published var event:SingularityMood = .greeting
    @Published var text = ""
    @Published var burst = UUID()
    @Published var reset = UUID()
    @Published var keyboard = CGFloat.greatestFiniteMagnitude
    var suggestion:String?
    var pending:String?
    var needsMic = false
    var lastInteraction = Date()
    var manualUntil = Date.distantPast
    var eventUntil = Date().addingTimeInterval(4)
    private var clearBubble:Task<Void,Never>?
    var context:String? {
        UserDefaults.standard.bool(forKey:"singularity.page") ? area : nil
    }
    func open() {
        lastInteraction = Date()
        hiddenUntil = nil
        openRequest = UUID()
        text = ""
        menu = false
    }
    func minimize() {
        if expanded { backRequest = UUID() }
        menu = false
        lastInteraction = Date()
    }
    func listen() {
        lastInteraction = Date()
        if !expanded { open() }
        needsMic = true
        listeningRequest = UUID()
    }
    func run(_ input:String) {
        pending = input
        open()
        command = UUID()
    }
    func react(_ mood:SingularityMood,seconds:Double = 3) {
        event = mood
        eventUntil = Date().addingTimeInterval(seconds)
    }
    func say(_ value:String,stream:Bool = false,proactive:Bool = false) {
        guard !value.isEmpty, phase == .active else { return }
        if proactive {
            suggestion = value
            announcement = UUID()
        }
        guard !expanded, !menu, hiddenUntil == nil,
              !UserDefaults.standard.bool(forKey:"singularity.mute") else { return }
        if text.isEmpty { burst = UUID() }
        text = String(value.prefix(420))
        clearBubble?.cancel()
        clearBubble = Task { [weak self] in
            do { try await Task.sleep(for:.seconds(stream ? 25 : 14)) } catch { return }
            self?.text = ""
        }
    }

    // Only inspect visible geometry. No field values, accessibility labels
    // or rendered pixels are collected or transmitted.
    func obstacles() -> [CGRect] {
        guard let window else { return [] }
        var result:[CGRect] = []
        var count = 0
        func inspect(_ view:UIView) {
            guard !view.isHidden,view.alpha > 0.05,count < 450 else { return }
            count += 1
            let r = view.convert(view.bounds,to:window)
            guard r.intersects(window.bounds) else { return }
            if view is UIControl || view is UITextView || view is UILabel ||
                view is UINavigationBar || view is UITabBar || view is UIToolbar ||
                (view.isAccessibilityElement && r.height < 180) {
                result.append(r)
                return
            }
            for v in view.subviews { inspect(v) }
        }
        inspect(window)
        return result
    }
}
