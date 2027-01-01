import SwiftUI
import SwiftData
import UIKit

@MainActor final class LivingFriday:ObservableObject {
    // Use actual SwiftUI layout, independent of any hidden UIKit marker.
    struct Attention:Equatable { let id:UUID;let frame:CGRect }
    @Published var attention:Attention?
    @Published var touchPulse = UUID()
    var surfaceFrames:[UUID:CGRect] = [:]
    var bubbleFrame = CGRect.zero
    var window:UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
        return scenes.count == 1 ? scenes.first?.keyWindow : nil
    }
    @Published var lifeOffer = [String:String]()
    @Published var inSetup = false
    @Published var interviewActive = false
    @Published var interviewKeyboard = UUID()
    @Published var interviewVoice = UUID()
    private let navigationState = FridayNavigationState()
    var openRequest:UUID {
        get { navigationState.openRequest }
        set { if navigationState.openRequest != newValue { navigationState.openRequest = newValue } }
    }
    var backRequest:UUID {
        get { navigationState.backRequest }
        set { if navigationState.backRequest != newValue { navigationState.backRequest = newValue } }
    }
    var origin:String? {
        get { navigationState.origin }
        set { if navigationState.origin != newValue { navigationState.origin = newValue } }
    }
    @Published var phase:ScenePhase = .inactive { didSet { if phase != .active { flushOrbitDraft() } } }
    var area:String {
        get { navigationState.area }
        set { if navigationState.area != newValue { navigationState.area = newValue } }
    }
    var expanded:Bool {
        get { navigationState.expanded }
        set { if navigationState.expanded != newValue { navigationState.expanded = newValue } }
    }
    var menu:Bool {
        get { navigationState.menu }
        set { if navigationState.menu != newValue { navigationState.menu = newValue } }
    }
    @Published var preview = false
    @Published var cinematic = false
    @Published var stageReply = ""
    var hiddenUntil:Date? {
        get { navigationState.hiddenUntil }
        set { if navigationState.hiddenUntil != newValue { navigationState.hiddenUntil = newValue } }
    }
    @Published var inConversation = false
    var keyboardReply:Bool {
        get { navigationState.keyboardReply }
        set { if navigationState.keyboardReply != newValue { navigationState.keyboardReply = newValue } }
    }
    private static let orbitURL = DeviceEnvelope.file("FridayOrbitDraft")
    private var draftWrite:Task<Void,Never>?
    private var draftReadable = false
    private var persistedDraft:String?
    init() {
        guard UserDefaults.standard.bool(forKey:"friday.archive") else { return }
        do {
            let previous = try DeviceEnvelope.load(String.self,from:Self.orbitURL)
            _orbitDraft = Published(initialValue:previous ?? "")
            persistedDraft = previous ?? ""
            draftReadable = true
        } catch { draftSaveFailed = true }
    }
    @Published var orbitDraft = "" {
        didSet {
            draftWrite?.cancel()
            if orbitDraft.isEmpty { flushOrbitDraft(); return }
            draftWrite = Task { [weak self] in
                do { try await Task.sleep(for:.milliseconds(350)) } catch { return }
                self?.flushOrbitDraft()
            }
        }
    }
    func flushOrbitDraft() {
        do {
            guard UserDefaults.standard.bool(forKey:"friday.archive") else { return }
            if !draftReadable {
                let previous = try DeviceEnvelope.load(String.self,from:Self.orbitURL)
                persistedDraft = previous ?? ""
                guard let result = FridayContinuity.reconcileDraft(saved:previous,current:orbitDraft) else {
                    draftSaveFailed = true
                    return
                }
                draftReadable = true
                if orbitDraft.isEmpty && !result.isEmpty { orbitDraft = result }
            }
            if persistedDraft?.utf8.elementsEqual(orbitDraft.utf8) == true {
                if draftSaveFailed { draftSaveFailed = false }
                return
            }
            if orbitDraft.isEmpty {
                try DeviceEnvelope.remove(Self.orbitURL)
            } else { try DeviceEnvelope.save(orbitDraft,to:Self.orbitURL) }
            persistedDraft = orbitDraft
            if draftSaveFailed { draftSaveFailed = false }
        } catch { persistedDraft = nil; draftSaveFailed = true }
    }
    func archiveChanged(_ enabled:Bool) {
        draftWrite?.cancel()
        if enabled { flushOrbitDraft(); return }
        defer { draftReadable = false; persistedDraft = nil }
        do {
            if draftReadable { try DeviceEnvelope.remove(Self.orbitURL) }
        } catch { draftSaveFailed = true }
    }
    @Published var draftSaveFailed = false
    @Published var orbitMic = UUID()
    @Published var orbitTurn = UUID()
    @Published var reviewMessage:String?
    var emptyFields:[UUID:(String,String)] = [:]
    var jumpTargets:[String:[String]] = [:]
    var visibleScreens:[(UUID,String)] = []
    @Published var modalHosts:[UUID] = []
    var orbitQuestion:String?
    var direct:Bool {
        get { navigationState.direct }
        set { if navigationState.direct != newValue { navigationState.direct = newValue } }
    }
    func compose() {
        if interviewActive { interviewKeyboard = UUID(); return }
        guard !busy || inConversation else { return }
        awake = true
        hiddenUntil = nil
        lastInteraction = Date()
        respondToSuggestion(true)
        menu = false
        direct = true
        if inConversation && reviewMessage == nil { voiceStop = UUID() }
        keyboardReply = true
    }
    func submitOrbit(_ input:String) {
        guard orbitQuestion == nil,!busy,phase == .active else { return }
        direct = true
        orbitQuestion = input
        keyboardReply = false
        reviewMessage = nil
        text = ""
        orbitTurn = UUID()
    }
    @Published var voiceStop = UUID()
    @Published var listeningRequest = UUID()
    @Published var command = UUID()
    @Published var announcement = UUID()
    @Published var activity:SingularityMood?
    func presentation(_ voice:CompassVoice) -> SingularityMood {
        let prefs = UserDefaults.standard
        let mood = SingularityPolicy.mood(listening:voice.listening,speaking:voice.speaking,busy:busy,
            working:action,sleeping:prefs.bool(forKey:"singularity.sleep"),event:event,
            research:consultingResearcher,approval:reviewMessage != nil)
        if voice.listening || voice.speaking || consultingResearcher { return mood }
        if busy {
            if streaming { return .presenting }
            if let activity { return activity }
            return mood
        }
        if mood != .idle { return mood }
        if keyboardReply || inConversation { return .waiting }
        if prefs.bool(forKey:"singularity.focus") || prefs.bool(forKey:"singularity.mute") { return .quiet }
        if !text.isEmpty { return .presenting }
        if prefs.bool(forKey:"compass.assistant.forceLocal") { return .offline }
        return .idle
    }
    @Published var busy = false
    @Published var action = false
    @Published var consultingResearcher = false
    private let activityState = FridayActivityState<SingularityMood>(.greeting)
    var event:SingularityMood {
        get { activityState.current }
        set {
            if activityState.transition(to:newValue) { Stability.shared.mark(.friday,mood:newValue) }
        }
    }
    private let panel = FridayPanelState()
    var text:String {
        get { panel.text }
        set {
            panel.text = newValue
            if newValue.isEmpty {
                sweeping = false
                absorbing = false
                bubblePinned = false
                dismissRequested = false
                streaming = false
                touchingBubble = false
                queuedBubble = nil
                suggestionTopic = ""
            }
        }
    }
    var sweeping:Bool { get { panel.sweeping } set { panel.sweeping = newValue } }
    var absorbing:Bool { get { panel.absorbing } set { panel.absorbing = newValue } }
    var bubblePinned:Bool { get { panel.bubblePinned } set { panel.bubblePinned = newValue } }
    var dismissRequested:Bool { get { panel.dismissRequested } set { panel.dismissRequested = newValue } }
    var streaming:Bool { get { panel.streaming } set { panel.streaming = newValue } }
    var touchingBubble:Bool { get { panel.touchingBubble } set { panel.touchingBubble = newValue } }
    private(set) var lastBubble:String { get { panel.lastBubble } set { panel.lastBubble = newValue } }
    private var queuedBubble:(String,Bool)?
    var burst:UUID { get { panel.burst } set { panel.burst = newValue } }
    @Published var reset = UUID()
    @Published var keyboard = CGFloat.greatestFiniteMagnitude
    var awake:Bool {
        get { navigationState.awake }
        set { if navigationState.awake != newValue { navigationState.awake = newValue } }
    }
    var didWake = false
    var greetingRequested = false
    var suggestionTopic = ""
    var suggestions:[String] = []
    private(set) var restoredConversation:(id:String,text:String)?
    func restoreConversation(db:ModelContext) {
        let prefs = UserDefaults.standard
        guard prefs.bool(forKey:"friday.archive"),let key = prefs.string(forKey:"friday.lastChat"),
              key.hasPrefix("chat:") else { return }
        var query = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key && $0.category == "Chat archive" })
        query.fetchLimit = 1
        if let saved = try? db.fetch(query).first { restoredConversation = (key,saved.note) }
    }
    func takeConversation(id:String,verified:String) -> String {
        defer { restoredConversation = nil }
        if let saved = restoredConversation,saved.id == id,saved.text == verified { return saved.text }
        return verified
    }
    func respondToSuggestion(_ accepted:Bool) {
        FridayPersonality.feedback(suggestionTopic,accepted:accepted)
        suggestionTopic = ""
    }
    var pending:String?
    var needsMic = false
    var lastInteraction = Date()
    var manualUntil = Date.distantPast
    var eventUntil = Date().addingTimeInterval(4)
    var context:String? {
        UserDefaults.standard.bool(forKey:"singularity.page") ? area : nil
    }
    func open() {
        direct = false
        keyboardReply = false
        awake = true
        respondToSuggestion(true)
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
        if interviewActive { interviewVoice = UUID(); return }
        lastInteraction = Date()
        hiddenUntil = nil
        if !expanded { direct = true; awake = true }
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
            suggestions.append(value)
            if suggestions.count > 20 { suggestions.removeFirst() }
            announcement = UUID()
        }
        guard (!expanded || direct || interviewActive), !menu, hiddenUntil == nil,
              (direct || !UserDefaults.standard.bool(forKey:"singularity.mute")) else { return }
        if !text.isEmpty && (bubblePinned || touchingBubble) {
            queuedBubble = (value,stream)
            return
        }
        if text.isEmpty || absorbing || (!streaming && text != value) {
            sweeping = false
            burst = UUID()
        }
        absorbing = false
        dismissRequested = false
        streaming = stream
        lastBubble = value
        text = value
    }
    func finishBubble(_ id:UUID) {
        guard burst == id,absorbing else { return }
        if dismissRequested { respondToSuggestion(false) }
        let next = queuedBubble
        queuedBubble = nil
        text = ""
        if !inConversation && reviewMessage == nil { direct = false }
        lastInteraction = Date()
        if let next { say(next.0,stream:next.1) }
    }
    func reopenBubble() {
        guard !lastBubble.isEmpty else { return }
        menu = false
        say(lastBubble)
        bubblePinned = !text.isEmpty
    }
}
