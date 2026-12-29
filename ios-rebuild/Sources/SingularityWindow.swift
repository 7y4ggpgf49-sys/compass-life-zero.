import SwiftUI
import SwiftData
import UIKit

@MainActor final class LivingFriday:ObservableObject {
    let gravity = FridayGravity()
    // Use actual SwiftUI layout, independent of any hidden UIKit marker.
    var orbFrame = CGRect.zero
    var bubbleFrame = CGRect.zero
    var window:UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
        return scenes.count == 1 ? scenes.first?.keyWindow : nil
    }
    @Published var openRequest = UUID()
    @Published var backRequest = UUID()
    @Published var origin:String?
    @Published var phase:ScenePhase = .inactive
    @Published var area = "Home"
    @Published var expanded = false
    @Published var menu = false
    @Published var preview = false
    @Published var hiddenUntil:Date?
    @Published var listeningRequest = UUID()
    @Published var command = UUID()
    @Published var announcement = UUID()
    @Published var busy = false
    @Published var action = false
    @Published var event:SingularityMood = .greeting
    @Published var text = "" {
        didSet {
            if text.isEmpty {
                absorbing = false
                bubblePinned = false
                dismissRequested = false
                streaming = false
                touchingBubble = false
                queuedBubble = nil
            }
        }
    }
    @Published var absorbing = false
    @Published var bubblePinned = false
    @Published var dismissRequested = false
    @Published var streaming = false
    @Published var touchingBubble = false
    @Published private(set) var lastBubble = ""
    private var queuedBubble:(String,Bool)?
    @Published var burst = UUID()
    @Published var reset = UUID()
    @Published var keyboard = CGFloat.greatestFiniteMagnitude
    var suggestion:String?
    var pending:String?
    var needsMic = false
    var lastInteraction = Date()
    var manualUntil = Date.distantPast
    var eventUntil = Date().addingTimeInterval(4)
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
        if !text.isEmpty && (bubblePinned || touchingBubble) {
            queuedBubble = (value,stream)
            return
        }
        if text.isEmpty || absorbing { burst = UUID() }
        absorbing = false
        dismissRequested = false
        streaming = stream
        lastBubble = value
        text = value
    }
    func finishBubble(_ id:UUID) {
        guard burst == id,absorbing else { return }
        let next = queuedBubble
        queuedBubble = nil
        text = ""
        lastInteraction = Date()
        if let next { say(next.0,stream:next.1) }
    }
    func reopenBubble() {
        guard !lastBubble.isEmpty else { return }
        menu = false
        say(lastBubble)
        bubblePinned = !text.isEmpty
    }

    // Only inspect visible geometry. No field values, accessibility labels
    // or rendered pixels are collected or transmitted.
    func obstacles() -> [CGRect] {
        guard let window else { return [] }
        var result = gravity.controls
        var count = 0
        func inspect(_ view:UIView) {
            guard !(view is FridayTouch.Surface), !view.isHidden,view.alpha > 0.05,count < 450 else { return }
            count += 1
            let r = view.convert(view.bounds,to:window)
            guard r.intersects(window.bounds) else { return }
            if (view as? UIControl)?.isTracking == true || view.isFirstResponder ||
               (view as? UIScrollView)?.isDragging == true || (view as? UIScrollView)?.isDecelerating == true {
                gravity.interactingUntil = ProcessInfo.processInfo.systemUptime + 0.85
            }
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
