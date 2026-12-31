import SwiftUI
import MetricKit
import SwiftData
import os

// Never accept UI titles, model contents, prompts or error descriptions here.
enum StabilityEvent:String,Codable {
    case startup, foreground, background, navigation, save, saveFailed, storeUnavailable
    case friday, request, notification, automation, sync, diagnostic, memoryWarning, exit
}

struct StabilityPoint:Codable {
    var time = Date()
    var version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")
    var build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?")
    var page = "Launch"
    var friday = "idle"
    var event = StabilityEvent.startup
    var active = false
    var freeMB = 0
    var thermal = 0
    var trail:[String] = []
    var remaining = 0
    var completed = 0
    var exercise:StorageExercise?
}

@MainActor final class Stability:NSObject, ObservableObject, MXMetricManagerSubscriber {
    static let shared = Stability()
    enum Service:String,CaseIterable {
        case effects, initiative, automation, synchronization
        var enabled:Bool { !UserDefaults.standard.bool(forKey:"recovery.pause."+rawValue) }
    }
    static var safe:Bool { Service.allCases.contains { !$0.enabled } }
    static func pause(_ service:Service,_ value:Bool) {
        UserDefaults.standard.set(value,forKey:"recovery.pause."+service.rawValue)
        if service == .automation && !value && shared.started { RoutineRefresh.schedule() }
    }
    private let defaults = UserDefaults.standard
    private let key = "stability.point.v1"
    private(set) var point = StabilityPoint()
    @Published var notice = false
    @Published private(set) var reports:[String] = []
    @Published private(set) var measurements:[String] = []
    @Published private(set) var runs:[String] = []
    private var started = false
    private var stableTimer:Task<Void,Never>?
    func begin() {
        guard !started else { return }
        started = true
        measurements = defaults.stringArray(forKey:"stability.metrics") ?? []
        reports = defaults.stringArray(forKey:"stability.history") ?? []
        runs = defaults.stringArray(forKey:"stability.tests") ?? []
        if let data = defaults.data(forKey:key), let last = try? JSONDecoder().decode(StabilityPoint.self,from:data) {
            point.remaining = last.remaining
            point.completed = last.completed
            point.exercise = last.exercise
            if last.active {
                let count = defaults.integer(forKey:"stability.streak") + 1
                defaults.set(count,forKey:"stability.streak")
                if count >= 2 { Service.allCases.forEach { Self.pause($0,true) } }
                add("Suspected unexpected exit • force quit also possible • consecutive \(count)\nLast checkpoint \(last.time) • \(last.version) (\(last.build)) • \(last.page) • \(last.event.rawValue) • Friday \(last.friday) • available \(last.freeMB) MB • thermal \(last.thermal)\n\(last.trail.joined(separator:" → "))\n\(Self.safe ? "Recovery restrictions active" : "Review recommended")")
            }
            notice = last.active || last.remaining > 0
        }
        point.active = UIApplication.shared.applicationState != .background
        mark(.startup)
        MXMetricManager.shared.add(self)
    }
    func mark(_ event:StabilityEvent,page:String? = nil,mood:SingularityMood? = nil) {
        guard started else { return }
        if let page {
            let safe = ["Home","Launch","More","Assistant","Settings","Planner"].contains(page) || WorkspaceKnowledge.guide(page) != nil
            point.page = safe ? page : "Nested screen"
        }
        if let mood { point.friday = String(describing:mood) }
        point.time = Date()
        point.event = event
        point.freeMB = Int(os_proc_available_memory()/1048576)
        point.thermal = ProcessInfo.processInfo.thermalState.rawValue
        point.trail = Array((point.trail + [event.rawValue]).suffix(18))
        switch event {
        case .background,.exit:
            stableTimer?.cancel()
            point.active = false
            defaults.set(0,forKey:"stability.streak")
        case .foreground:
            point.active = true
            stableTimer?.cancel()
            stableTimer = Task { @MainActor in
                do { try await Task.sleep(for:.seconds(90)) } catch { return }
                if self.point.active { self.defaults.set(0,forKey:"stability.streak") }
            }
        default: break
        }
        if let data = try? JSONEncoder().encode(point) { defaults.set(data,forKey:key) }
    }
    func checkpoint(_ exercise:StorageExercise?) {
        point.exercise = exercise
        point.remaining = exercise?.remaining ?? 0
        point.completed = exercise?.cycles ?? 0
        mark(.diagnostic)
    }
    func finish(_ summary:String) {
        runs = Array(([summary] + runs).prefix(24))
        defaults.set(runs,forKey:"stability.tests")
    }
    private func add(_ report:String) {
        guard !reports.contains(report) else { return }
        reports = Array(([report] + reports).prefix(40))
        defaults.set(reports,forKey:"stability.history")
    }
    // Persist allowlisted aggregate values only, never a raw payload. The
    // reporting interval may span app versions and unrelated interactions.
    nonisolated private static func summarize(_ series:MXHistogram<UnitDuration>?,limit:Double) -> String {
        guard let series else { return "unavailable" }
        var review = LatencyDistribution()
        for case let bucket as MXHistogramBucket<UnitDuration> in series.bucketEnumerator {
            review.add(lower:bucket.bucketStart.converted(to:.milliseconds).value,
                       upper:bucket.bucketEnd.converted(to:.milliseconds).value,
                       count:Int(bucket.bucketCount),limit:limit)
        }
        return review.summary
    }

    nonisolated func didReceive(_ payloads:[MXMetricPayload]) {
        for payload in payloads {
            let launch = payload.applicationLaunchMetrics
            let response = payload.applicationResponsivenessMetrics
            let report = [
                "MetricKit • \\(payload.timeStampBegin) – \\(payload.timeStampEnd)",
                "First draw (2 s) • "+Self.summarize(launch?.histogrammedTimeToFirstDraw,limit:2000),
                "Resume (500 ms) • "+Self.summarize(launch?.histogrammedApplicationResumeTime,limit:500),
                "Reported hangs (100 ms) • "+Self.summarize(response?.histogrammedApplicationHangTime,limit:100),
                "Peak memory • "+(payload.memoryMetrics?.peakMemoryUsage.description ?? "unavailable"),
                "Total CPU • "+(payload.cpuMetrics?.cumulativeCPUTime.description ?? "unavailable"),
                "Total GPU • "+(payload.gpuMetrics?.cumulativeGPUTime.description ?? "unavailable")
            ].joined(separator:"\\n")
            Task { @MainActor in
                guard !self.measurements.contains(report) else { return }
                self.measurements = Array(([report]+self.measurements).prefix(31))
                self.defaults.set(self.measurements,forKey:"stability.metrics")
            }
        }
    }
    nonisolated func didReceive(_ payloads:[MXDiagnosticPayload]) {
        for payload in payloads {
            // Delivery may be days later. Never assign the current workspace or build to it.
            let range = "\(payload.timeStampBegin) – \(payload.timeStampEnd)"
            for (index,c) in (payload.crashDiagnostics ?? []).enumerated() {
                let report = "Confirmed crash • MetricKit #\(index+1) • \(range) • version \(c.applicationVersion) • signal \(c.signal?.stringValue ?? "?") • exception \(c.exceptionType?.stringValue ?? "?")\n" + Self.stack(c.callStackTree)
                Task { @MainActor in self.add(report) }
            }
            for (index,h) in (payload.hangDiagnostics ?? []).enumerated() {
                let report = "Confirmed hang • MetricKit #\(index+1) • \(range) • \(h.applicationVersion) • \(h.hangDuration)\n" + Self.stack(h.callStackTree)
                Task { @MainActor in self.add(report) }
            }
        }
    }
    nonisolated private static func stack(_ tree:MXCallStackTree) -> String {
        // Keep binary UUIDs and offsets for symbolication. Discard paths and arbitrary strings.
        guard let json = try? JSONSerialization.jsonObject(with:tree.jsonRepresentation()) else { return "Stack unavailable" }
        var frames:[String] = []
        func visit(_ node:Any,depth:Int) {
            guard frames.count < 40, depth < 60 else { return }
            if let dict = node as? [String:Any] {
                if let uuid = dict["binaryUUID"] as? String, let id = UUID(uuidString:uuid),
                   let offset = dict["offsetIntoBinaryTextSegment"] as? NSNumber {
                    frames.append(id.uuidString+"+"+offset.stringValue)
                }
                for key in ["callStacks","callStackRootFrames","subFrames"] {
                    if let child = dict[key] { visit(child,depth:depth+1) }
                }
            } else if let list = node as? [Any] {
                for child in list.prefix(40) { visit(child,depth:depth+1) }
            }
        }
        visit(json,depth:0)
        return frames.isEmpty ? "No symbolication offsets available" : frames.joined(separator:"\n")
    }
}
