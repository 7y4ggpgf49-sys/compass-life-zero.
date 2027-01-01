import SwiftUI
import PhotosUI
import ImageIO

@MainActor final class StudioStore:ObservableObject {
    static let shared = StudioStore()
    static var routes:Set<Int> { Set(WorkspaceEntry.all.map(\.id)) }
    private let url:URL
    @Published private(set) var history = StudioHistory()
    @Published private(set) var blocked = false
    private let cache = NSCache<NSUUID,UIImage>()
    private var diskID:UUID?
    var current:StudioLayout { history.current?.layout ?? StudioLayout() }
    private init(url:URL = DeviceEnvelope.file("StudioHistory.v1")) {
        self.url = url
        cache.countLimit = 3
        reload()
    }
    static func checkRecovery() throws {
        let test = DeviceEnvelope.file("Layout-Test-"+UUID().uuidString)
        defer { try? DeviceEnvelope.remove(test) }
        let first = StudioStore(url:test)
        let stale = StudioStore(url:test)
        var layout = first.current
        let original = layout
        try layout.propose("use Aurora")
        layout.tabs.reverse()
        try first.apply(layout,expected:first.history.current?.id)
        do {
            try stale.apply(layout,expected:stale.history.current?.id)
            throw StudioIssue.invalid
        } catch StudioIssue.changed {}
        let reopen = StudioStore(url:test)
        guard !reopen.blocked,reopen.current == layout else { throw StudioIssue.invalid }
        try reopen.restore(0)
        guard StudioStore(url:test).current == original else { throw StudioIssue.invalid }
        try reopen.restore(1)
        guard StudioStore(url:test).current == layout else { throw StudioIssue.invalid }
    }
    func reload() {
        do {
            let disk = try DeviceEnvelope.load(StudioHistory.self,from:url)
            try disk?.validate(Self.routes)
            diskID = disk?.current?.id
            if let disk { history = disk }
            blocked = false
        } catch { blocked = true }
    }
    private func persist(_ next:StudioHistory) throws {
        guard !blocked else { throw StudioIssue.unavailable }
        try next.validate(Self.routes)
        let existing = try DeviceEnvelope.load(StudioHistory.self,from:url)
        guard existing?.current?.id == diskID else { throw StudioIssue.changed }
        try DeviceEnvelope.save(next,to:url)
        guard let verified = try DeviceEnvelope.load(StudioHistory.self,from:url),verified.current?.id == next.current?.id else { throw StudioIssue.unavailable }
        diskID = verified.current?.id
        history = verified
        let retained = Set(verified.revisions.flatMap { item -> [UUID] in
            let all = [item.layout.global] + Array(item.layout.local.values) + Array(item.layout.library.values)
            return all.compactMap(\.photo)
        })
        let old = existing?.revisions.flatMap { item -> [UUID] in
            ([item.layout.global] + Array(item.layout.local.values) + Array(item.layout.library.values)).compactMap(\.photo)
        } ?? []
        for id in Set(old).subtracting(retained) { try? DeviceEnvelope.remove(photoURL(id)) }
    }
    func apply(_ layout:StudioLayout,expected:UUID?) throws {
        var next = history
        try next.append(layout,expected:expected,routes:Self.routes)
        try persist(next)
    }
    func restore(_ index:Int) throws {
        guard history.revisions.indices.contains(index) else { throw StudioIssue.invalid }
        var next = history
        next.cursor = index
        try persist(next)
    }
    private func photoURL(_ id:UUID) -> URL { DeviceEnvelope.file("StudioPhoto-"+id.uuidString) }
    func photo(_ id:UUID) -> UIImage? {
        if let cached = cache.object(forKey:id as NSUUID) { return cached }
        guard let raw = try? DeviceEnvelope.load(Data.self,from:photoURL(id)),let image = UIImage(data:raw) else { return nil }
        cache.setObject(image,forKey:id as NSUUID)
        return image
    }
    func backdrop(_ id:UUID) async -> UIImage? {
        if let cached = cache.object(forKey:id as NSUUID) { return cached }
        let url = photoURL(id)
        let load = Task<UIImage?,Never>.detached(priority:.utility) {
            guard !Task.isCancelled, let raw = try? DeviceEnvelope.load(Data.self,from:url),
                  !Task.isCancelled, let image = UIImage(data:raw) else { return nil }
            return image.preparingForDisplay() ?? image
        }
        let image = await withTaskCancellationHandler(operation:{ await load.value },onCancel:{ load.cancel() })
        guard !Task.isCancelled, let image else { return nil }
        cache.setObject(image,forKey:id as NSUUID)
        return image
    }
    func savePhoto(_ bytes:Data,id:UUID) throws {
        guard bytes.count <= 4_000_000,UIImage(data:bytes) != nil else { throw StudioIssue.invalid }
        try DeviceEnvelope.save(bytes,to:photoURL(id))
    }
    nonisolated static func thumbnail(_ data:Data) throws -> Data {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                       kCGImageSourceCreateThumbnailWithTransform:true,
                       kCGImageSourceThumbnailMaxPixelSize:1440] as CFDictionary
        guard data.count <= 35_000_000,let source = CGImageSourceCreateWithData(data as CFData,nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source,0,options),
              let jpeg = UIImage(cgImage:image).jpegData(compressionQuality:0.8) else { throw StudioIssue.invalid }
        return jpeg
    }
}

extension Color {
    init(studio value:Int) {
        self.init(.sRGB,red:Double((value>>16)&255)/255,green:Double((value>>8)&255)/255,blue:Double(value&255)/255)
    }
}
private struct StudioKey:EnvironmentKey { static let defaultValue = StudioTheme() }
extension EnvironmentValues {
    var studio:StudioTheme {
        get { self[StudioKey.self] }
        set { self[StudioKey.self] = newValue }
    }
}

extension StudioTheme {
    func scheme(_ hour:Int) -> ColorScheme? {
        switch look {
        case .system:return nil
        case .light:return .light
        case .dark,.black:return .dark
        case .automatic:return (7..<19).contains(hour) ? .light : .dark
        }
    }
}
// The root owns one battery observer and one minute boundary for all child scopes.
private struct StudioConditions:Equatable {
    var hour = Calendar.current.component(.hour,from:Date())
    var quiet = false
    var activeFocus = false
    var battery:Int?
}
private struct StudioConditionsKey:EnvironmentKey {
    static let defaultValue = StudioConditions()
}
private extension EnvironmentValues {
    var studioConditions:StudioConditions {
        get { self[StudioConditionsKey.self] }
        set { self[StudioConditionsKey.self] = newValue }
    }
}
private struct StudioRootSignals:ViewModifier {
    @ObservedObject private var store = StudioStore.shared
    @ObservedObject private var focus = FocusClock.shared
    @ObservedObject private var alerts = AlertHub.shared
    @Environment(\.scenePhase) private var phase
    @AppStorage("recovery.pause.effects") private var paused = false
    @State private var signals = StudioConditions()
    @State private var ownsMonitor = false
    private var monitor:Bool { phase == .active && !paused && store.current.batteryLimit != nil }
    private func update() {
        guard phase == .active,!paused else { return }
        let now = Date()
        let session = focus.model.session
        let active = session.map{ !$0.isBreak && $0.pausedSeconds == nil && $0.remaining(now) > 0 } ?? false
        let charge = monitor ? UIDevice.current.batteryLevel : -1
        let quiet = AlertPolicy.adjusted(now,alerts.archive.prefs) != now
        let next = StudioConditions(hour:Calendar.current.component(.hour,from:now),quiet:quiet,activeFocus:active,
                                    battery:charge >= 0 && charge <= 1 ? Int((charge*100).rounded()) : nil)
        if signals != next { signals = next }
    }
    private func monitoring(_ enabled:Bool) {
        if enabled && !UIDevice.current.isBatteryMonitoringEnabled {
            UIDevice.current.isBatteryMonitoringEnabled = true
            ownsMonitor = true
        } else if !enabled && ownsMonitor {
            UIDevice.current.isBatteryMonitoringEnabled = false
            ownsMonitor = false
        }
        update()
    }
    func body(content:Content) -> some View {
        content.environment(\.studioConditions,signals)
            .onChange(of:monitor,initial:true) { _,enabled in monitoring(enabled) }
            .onChange(of:focus.model.session) { _,_ in update() }
            .onReceive(alerts.$archive) { _ in Task { @MainActor in update() } }
            .onReceive(NotificationCenter.default.publisher(for:UIDevice.batteryLevelDidChangeNotification)) { _ in update() }
            .onDisappear { monitoring(false) }
            .task(id:phase == .active && !paused) {
                guard phase == .active,!paused else { return }
                while !Task.isCancelled {
                    update()
                    let delay = 60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy:60)
                    do { try await Task.sleep(for:.seconds(delay)) } catch { return }
                }
            }
    }
}

/// Used both by the actual workspace and by a draft preview. No cap is
/// applied to the accessibility sizes selected in iOS Settings.
private struct StudioTreatment:ViewModifier {
    let theme:StudioTheme
    let scheme:ColorScheme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var weight

    func body(content:Content) -> some View {
        let metrics = StudioPresentation(theme,dark:scheme == .dark,largeType:type.isAccessibilitySize,
            highContrast:contrast == .increased,reduceTransparency:reduceTransparency,reduceMotion:reduceMotion)
        let minimum:DynamicTypeSize = theme.textScale == 2 ? .xxLarge : theme.textScale == 1 ? .xLarge : .xSmall
        let icon:Image.Scale = theme.symbol == 0 && !type.isAccessibilitySize ? .small : theme.symbol == 2 ? .large : .medium
        content.environment(\.studio,resolved(metrics))
            .environment(\.colorScheme,scheme)
            .tint(Color(studio:metrics.accent))
            .imageScale(icon)
            .symbolVariant(theme.filled ? .fill : .none)
            .fontWeight(weight == .bold ? .bold : theme.strong ? .semibold : nil)
            .dynamicTypeSize(minimum...)
            .environment(\.defaultMinListRowHeight,CGFloat(metrics.minimumRow))
            .listRowSpacing(CGFloat(metrics.rowGap))
    }

    private func resolved(_ metrics:StudioPresentation) -> StudioTheme {
        var result = theme
        result.accent = metrics.accent
        result.spacing = metrics.spacing
        result.compact = metrics.dense
        return result
    }
}

private struct StudioScope:ViewModifier {
    let key:String
    @ObservedObject private var store = StudioStore.shared
    @AppStorage("recovery.pause.effects") private var paused = false
    @AppStorage("singularity.focus") private var focus = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studioConditions) private var signals
    @State private var saving = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var theme:StudioTheme {
        guard !paused,!store.blocked else { return StudioTheme() }
        let l = store.current
        return l.resolved(key,focus:focus || signals.activeFocus,quiet:signals.quiet,saving:saving,battery:signals.battery)
    }
    func body(content:Content) -> some View {
        let t = theme
        let choice = t.scheme(signals.hour)
        content.studioTreatment(t,scheme:choice ?? scheme)
            .preferredColorScheme(key == "Global" ? choice : nil)
            .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
                saving = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
    }
}
extension View {
    func studioTreatment(_ theme:StudioTheme,scheme:ColorScheme) -> some View {
        modifier(StudioTreatment(theme:theme,scheme:scheme))
    }
    func studioRoot() -> some View { studioScope("Global").modifier(StudioRootSignals()) }
    func studioScope(_ key:String) -> some View { modifier(StudioScope(key:key)) }
}

struct StudioBackdrop:View {
    let theme:StudioTheme
    var preview:UIImage?
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("compass.motion") private var motion = true
    @State private var economical = FridayLivingLayer.conserve
    @State private var image:UIImage?
    @State private var loadedID:UUID?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    var body:some View {
        let t = theme
        let metrics = StudioPresentation(t,dark:scheme == .dark,largeType:type.isAccessibilitySize,
            highContrast:contrast == .increased,reduceTransparency:opaque,reduceMotion:reduce)
        let allow = !metrics.opaque
        let photoID = allow && preview == nil && t.look != .black ? t.photo : nil
        let active = metrics.decorativeMotion && !economical && scene == .active && motion && (t.animated || t.particles)
        ZStack {
            Color(uiColor:.systemGroupedBackground)
            if allow {
                Color(studio:t.backdrop).opacity(t.colorWash)
                if t.look != .black,let photo = preview ?? (loadedID == photoID ? image : nil) {
                    GeometryReader { proxy in
                        Image(uiImage:photo).resizable().scaledToFill()
                            .frame(width:proxy.size.width,height:proxy.size.height)
                            .blur(radius:t.blur).clipped().opacity(1-t.dim)
                    }
                }
                if t.look == .black { Color.black }
                if t.look != .black || t.glassTint > 0 {
                    TimelineView(.animation(minimumInterval:1/18,paused:!active)) { tick in
                        let angle = active ? tick.date.timeIntervalSinceReferenceDate * 0.28 * t.speed : 0
                        let drift = t.animated ? 0.3 * sin(angle) : 0
                        LinearGradient(colors:[Color(studio:t.accent).opacity(t.gradient),.clear,Color(studio:t.secondary).opacity(t.gradient)],
                                       startPoint:UnitPoint(x:0.15+drift,y:0),endPoint:UnitPoint(x:0.85-drift,y:1))
                            .overlay {
                                if t.particles && active {
                                    Canvas { context,size in
                                        for i in 0..<20 {
                                            let p = Double(i)
                                            let x = size.width * (0.5+0.49*sin(p*14.7+angle*0.4))
                                            let y = size.height * (0.5+0.49*cos(p*2.7+angle*0.2))
                                            context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:4,height:4)),with:.color(Color(studio:t.secondary).opacity(0.28)))
                                        }
                                    }
                                }
                            }
                    }
                }
            }
        }
        .task(id:photoID) {
            guard !Task.isCancelled else { return }
            guard let photoID else {
                if loadedID != nil { image = nil; loadedID = nil }
                return
            }
            guard loadedID != photoID || image == nil else { return }
            let decoded = await StudioStore.shared.backdrop(photoID)
            guard !Task.isCancelled else { return }
            image = decoded
            loadedID = photoID
        }
        .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in economical = FridayLivingLayer.conserve }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in economical = FridayLivingLayer.conserve }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
