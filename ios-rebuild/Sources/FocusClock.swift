import SwiftUI
#if !PERSONAL_BUILD
import ActivityKit
#endif

@MainActor final class FocusClock: ObservableObject {
    static let shared = FocusClock()
    static let liveKey = "compass.focus.live"
    private let storage = "compass.focus.sessions.v1"
    @Published private(set) var model = FocusClockModel()
    @Published private(set) var message = ""
    private var wake: Task<Void,Never>?
    private var revision = 0

    private let file = DeviceEnvelope.file("timer")
    private var readable = false
    private init() { load() }
    private func load() {
        do {
            if let current = try DeviceEnvelope.load(FocusClockModel.self,from:file) {
                guard current.valid else { throw FocusClockError.corrupt }
                model = current
            } else if let data = UserDefaults.standard.data(forKey:storage) {
                let old = try JSONDecoder().decode(FocusClockModel.self,from:data)
                guard old.valid else { throw FocusClockError.corrupt }
                try DeviceEnvelope.save(old,to:file)
                model = old
            }
            UserDefaults.standard.removeObject(forKey:storage)
            readable = true
        } catch { message = "Unlock iPhone to retry loading the saved timer." }
    }

    func requests(now:Date) -> [AlertPlan] {
        model.boundaries(after:now).map { AlertPlan(id:$0.id,title:$0.title,date:$0.date,kind:.focus) }
    }

    func start(minutes:Int,pomodoro:Bool) async throws {
        var next = model
        guard readable else { throw FocusClockError.corrupt }
        try next.start(minutes:minutes,pomodoro:pomodoro,now:.now)
        message = ""
        await apply(next,interactive:true)
        if model != next { throw CocoaError(.fileWriteUnknown) }
    }

    func togglePause() async {
        var next = model
        next.togglePause(.now)
        await apply(next,interactive:true)
    }

    func stop() async {
        var next = model
        next.stop(.now)
        await apply(next,interactive:true)
    }

    func clearHistory() async {
        var next = model
        next.clearHistory()
        await apply(next,interactive:true)
    }

    func recover() async {
        if !readable { load() }
        guard readable else { return }
        var next = model
        next.advance(.now)
        await apply(next,interactive:false,refresh:false)
    }

    private func apply(_ next:FocusClockModel,interactive:Bool,refresh:Bool = true) async {
        if interactive { AlertHub.shared.feedback() }
        if model != next {
            do {
                try DeviceEnvelope.save(next,to:file)
            } catch { message = "Timer changes could not be saved."; return }
            if model.session != nil && next.session == nil {
                message = interactive ? "Timer stopped. Completed rounds kept." : "Focus complete. Take a moment to reset."
            }
            model = next
        }
        revision &+= 1
        let version = revision
        wake?.cancel()
        wake = nil
        if let session = next.session, session.pausedSeconds == nil {
            let seconds = max(0.05,min(10_800,session.end.timeIntervalSinceNow))
            wake = Task { [weak self] in
                do { try await Task.sleep(for:.seconds(seconds)) } catch { return }
                guard let self, !Task.isCancelled, self.revision == version else { return }
                self.wake = nil
                var advanced = self.model
                advanced.advance(.now)
                await self.apply(advanced,interactive:false)
            }
        }
        #if !PERSONAL_BUILD
        await syncLive(version)
        #endif
        if refresh { await AlertHub.shared.refresh() }
    }

    #if !PERSONAL_BUILD
    // One timer spans the full routine, so phase changes need no background execution.
    private func syncLive(_ version:Int) async {
        let defaults = UserDefaults.standard
        let key = "compass.focus.activityID"
        let tracked = defaults.string(forKey:key)
        let session = model.session
        let show = defaults.bool(forKey:Self.liveKey) && session?.pausedSeconds == nil && session != nil
        if let previous = Activity<FocusAttributes>.activities.first(where:{ $0.id == tracked }) {
            if show, previous.content.state.end == session?.finish { return }
            await previous.end(nil,dismissalPolicy:.immediate)
            guard version == revision else { return }
        }
        defaults.removeObject(forKey:key)
        guard show, let session, ActivityAuthorizationInfo().areActivitiesEnabled,
              session.finish > .now, session.finish.timeIntervalSinceNow <= 8*3600 else { return }
        do {
            let state = FocusAttributes.ContentState(end:session.finish)
            let activity = try Activity.request(attributes:FocusAttributes(started:min(Date.now,session.finish)),
                                                content:ActivityContent(state:state,staleDate:session.finish),pushType:nil)
            defaults.set(activity.id,forKey:key)
        } catch { message = "Timer running. Live Activity unavailable." }
    }
    #endif
}
