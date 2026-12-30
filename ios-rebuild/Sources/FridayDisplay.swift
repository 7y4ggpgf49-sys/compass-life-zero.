import UIKit
import Combine

/// Drives only the visible particle portrait. SwiftUI can pause a timeline when the
/// surrounding content is static. The display link advances from frame time.
@MainActor final class FridayDisplay:ObservableObject {
    @MainActor private final class Target:NSObject {
        weak var owner:FridayDisplay?
        @objc func frame(_ link:CADisplayLink) {
            guard let owner else { link.invalidate(); return }
            owner.advance(link.timestamp)
        }
    }
    @Published private(set) var angleTime = 0.0
    @Published private(set) var economical = false
    private var missed = 0
    private var steady = 0
    private var conserving = false
    private var display:CADisplayLink?
    private var previous:Double?
    private var rate = 0.0
    func configure(rate:Double,lowPower:Bool) {
        self.rate = rate
        conserving = lowPower
        guard rate > 0 else { stop(); return }
        if display == nil {
            let target = Target()
            target.owner = self
            let link = CADisplayLink(target:target,selector:#selector(Target.frame(_:)))
            display = link
            link.add(to:.main,forMode:.common)
        }
        display?.preferredFrameRateRange = lowPower
            ? CAFrameRateRange(minimum:15,maximum:30,preferred:20)
            : CAFrameRateRange(minimum:30,maximum:120,preferred:60)
    }
    func stop() {
        display?.invalidate()
        display = nil
        previous = nil
        missed = 0
        steady = 0
    }
    private func advance(_ timestamp:Double) {
        defer { previous = timestamp }
        guard let previous else { return }
        let dt = timestamp-previous
        if !conserving {
            if dt > 0.024 {
                missed = min(8,missed+2)
                steady = 0
                if missed >= 6 && !economical { economical = true }
            } else {
                missed = max(0,missed-1)
                steady = min(180,steady+1)
                if steady >= 180 && economical { economical = false }
            }
        }
        angleTime += min(0.15,max(0,dt))*rate
    }
}
