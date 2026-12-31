import SwiftUI
import UIKit

/// A stable touch surface the size of Friday, independent of the render clock.
/// Its parent and the areas outside the circle stay available to app controls.
struct FridayTouch:UIViewRepresentable {
    let owner:LivingFriday
    let diameter:CGFloat
    let status:String
    let pan:(CGPoint,Bool) -> Void

    final class Surface:UIView {
        weak var owner:LivingFriday?
        var move:((CGPoint,Bool) -> Void)?
        override init(frame:CGRect) {
            super.init(frame:frame)
            backgroundColor = .clear
            isAccessibilityElement = false
            accessibilityIdentifier = "friday.orb"
            accessibilityTraits = .button
            accessibilityLabel = "Friday"
            accessibilityHint = "Opens the conversation. Use custom actions for voice and commands."
            accessibilityCustomActions = [
                UIAccessibilityCustomAction(name:"Start or stop listening",target:self,selector:#selector(listen)),
                UIAccessibilityCustomAction(name:"Quick commands",target:self,selector:#selector(commands))
            ]
            let single = UITapGestureRecognizer(target:self,action:#selector(tap))
            let double = UITapGestureRecognizer(target:self,action:#selector(doubleTap))
            double.numberOfTapsRequired = 2
            single.require(toFail:double)
            let hold = UILongPressGestureRecognizer(target:self,action:#selector(held(_:)))
            hold.minimumPressDuration = 0.48
            let drag = UIPanGestureRecognizer(target:self,action:#selector(dragged(_:)))
            drag.maximumNumberOfTouches = 1
            // Once the finger moves, the long press cannot also open the sheet.
            hold.allowableMovement = 6
            single.require(toFail:drag)
            double.require(toFail:drag)
            addGestureRecognizer(single)
            addGestureRecognizer(double)
            addGestureRecognizer(hold)
            addGestureRecognizer(drag)
        }
        required init?(coder:NSCoder) { nil }
        override var center:CGPoint {
            didSet { if oldValue != center { updateAvailability() } }
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            updateAvailability()
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            updateAvailability()
        }
        private func updateAvailability() {
            guard let window, !bounds.isEmpty else { isAccessibilityElement = false; return }
            let frame = convert(bounds,to:window)
            isAccessibilityElement = window.bounds.contains(CGPoint(x:frame.midX,y:frame.midY))
        }
        override var accessibilityActivationPoint:CGPoint {
            get {
                let rect = accessibilityFrame
                return CGPoint(x:rect.midX,y:rect.midY)
            }
            set { super.accessibilityActivationPoint = newValue }
        }
        override var accessibilityFrame:CGRect {
            get { UIAccessibility.convertToScreenCoordinates(bounds,in:self) }
            set { super.accessibilityFrame = newValue }
        }
        override func point(inside point:CGPoint,with event:UIEvent?) -> Bool {
            hypot(point.x-bounds.midX,point.y-bounds.midY) <= min(bounds.width,bounds.height)/2
        }
        override func accessibilityActivate() -> Bool { tap(); return true }
        @objc private func tap() {
            owner?.touchPulse = UUID()
            owner?.compose()
        }
        @objc private func doubleTap() { owner?.listen() }
        @objc private func listen() -> Bool { doubleTap(); return true }
        @objc private func commands() -> Bool { owner?.menu = true; return true }
        @objc private func held(_ recognizer:UILongPressGestureRecognizer) {
            if recognizer.state == .began { owner?.menu = true }
        }
        @objc private func dragged(_ recognizer:UIPanGestureRecognizer) {
            let offset = recognizer.translation(in:window)
            switch recognizer.state {
            case .began,.changed: move?(offset,false)
            case .ended,.cancelled,.failed: move?(offset,true)
            default: break
            }
        }
    }
    func sizeThatFits(_ proposal:ProposedViewSize,uiView:Surface,context:Context) -> CGSize? {
        CGSize(width:diameter,height:diameter)
    }
    func makeUIView(context:Context) -> Surface { Surface(frame:.zero) }
    func updateUIView(_ view:Surface,context:Context) {
        view.accessibilityValue = status
        view.owner = owner
        view.move = pan
    }
}
