import SwiftUI
import SwiftData
import UIKit

/// One overlay per unlocked scene. The underlying app keeps its key window
/// and receives all touches outside the companion's actual interactive views.
@MainActor final class SingularityWindow:UIWindow {
    weak var base:UIWindow?
    weak var orb:UIView?
    weak var bubble:UIView?
    var interactive = false
    override func hitTest(_ point:CGPoint, with event:UIEvent?) -> UIView? {
        guard !isHidden,windowScene?.activationState == .foregroundActive else { return nil }
        if interactive || rootViewController?.presentedViewController != nil {
            return super.hitTest(point,with:event)
        }
        for marker in [orb,bubble].compactMap({$0}) where marker.window === self {
            let bounds = marker.convert(marker.bounds,to:self)
            let rect = marker.layer.presentation().map { layer -> CGRect in
                guard let parent = self.layer.presentation() else { return bounds }
                return layer.convert(layer.bounds,to:parent)
            } ?? bounds
            if rect.contains(point) { return super.hitTest(point,with:event) }
        }
        return nil
    }

    func takeFocus(_ enabled:Bool) {
        interactive = enabled
        if enabled {
            base?.endEditing(true)
            if !isHidden { makeKey() }
        } else {
            endEditing(true)
            if isKeyWindow { base?.makeKey() }
        }
    }
}

struct FridayHitZone:UIViewRepresentable {
    var bubble = false
    final class Marker:UIView {
        var forBubble = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let host = window as? SingularityWindow else { return }
            if forBubble { host.bubble = self } else { host.orb = self }
        }
    }
    func makeUIView(context:Context) -> Marker {
        let view = Marker()
        view.forBubble = bubble
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }
    func updateUIView(_ uiView:Marker,context:Context) {}
}

@MainActor final class LivingFriday:ObservableObject {
    weak var window:SingularityWindow?
    @Published var phase:ScenePhase = .inactive
    @Published var area = "Home"
    @Published var started = false
    @Published var expanded = false { didSet { window?.takeFocus(expanded || menu) } }
    @Published var menu = false { didSet { window?.takeFocus(expanded || menu) } }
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
    @Published var ready = false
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
        started = true
        expanded = true
        text = ""
        menu = false
    }
    func minimize() {
        expanded = false
        menu = false
        lastInteraction = Date()
    }
    func listen() {
        lastInteraction = Date()
        started = true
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
            started = true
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
        guard let window,let root = window.base else { return [] }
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
        inspect(root)
        return result
    }
}

struct SingularityMount:UIViewRepresentable {
    let owner:LivingFriday
    let container:ModelContainer
    let api:CompassBackend
    let voice:CompassVoice
    let wrist:CompassWatchBridge
    final class Anchor:UIView {
        var install:((UIWindow) -> Void)?
        var layerWindow:SingularityWindow?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { install?(window) }
            else { close() }
        }
        func close() {
            layerWindow?.takeFocus(false)
            layerWindow?.isHidden = true
            layerWindow?.rootViewController = nil
            layerWindow = nil
        }
    }
    func makeUIView(context:Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        anchor.install = { [weak anchor] base in
            guard let anchor, anchor.layerWindow == nil, let scene = base.windowScene else { return }
            let host = SingularityWindow(windowScene:scene)
            host.base = base
            host.backgroundColor = .clear
            host.windowLevel = .normal + 1
            let content = FridayLivingLayer(owner:owner)
                .modelContainer(container)
                .environmentObject(owner).environmentObject(api).environmentObject(voice).environmentObject(wrist)
                .tint(Atlas.gold).preferredColorScheme(.dark)
            let root = UIHostingController(rootView:content)
            root.view.backgroundColor = .clear
            host.rootViewController = root
            anchor.layerWindow = host
            owner.window = host
            host.isHidden = owner.phase != .active
            if owner.expanded { host.takeFocus(true) }
        }
        return anchor
    }
    func updateUIView(_ view:Anchor,context:Context) {}
    static func dismantleUIView(_ view:Anchor,coordinator:()) { view.close(); view.install = nil }
}
