import SwiftUI

/// The backdrop stays behind scrolling content so the native bars sample
/// the actual workspace. No global appearance proxies or custom hit targets.
struct CompassSky: View {
    @Environment(\.studio) private var style
    var body:some View { StudioBackdrop(theme:style).ignoresSafeArea() }
}

struct CompassPane: View {
    var radius:CGFloat = 0
    var refract = false
    @Environment(\.studio) private var style
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("compass.glass.transparency") private var clarity = 0.65
    @Environment(\.dynamicTypeSize) private var type
    var body:some View {
        let r = radius > 0 ? min(42,max(4,radius+style.radius-20)) : 0
        let shape = RoundedRectangle(cornerRadius:r,style:.continuous)
        let surface = Color(uiColor:.secondarySystemGroupedBackground)
        let solid = opaque || contrast == .increased || style.contrast
        let backing = 1-min(1,max(0,style.clarity ?? clarity))
        let alpha = max(backing,type.isAccessibilitySize ? 0.65 : style.photo == nil ? 0.16 : 0.48)
        ZStack {
            if solid {
                shape.fill(surface)
            } else {
                if #available(iOS 26.0,*),refract,style.refraction {
                    shape.fill(.clear).glassEffect(.regular,in:shape)
                } else {
                    shape.fill(style.material == 0 ? Material.ultraThin : style.material == 1 ? Material.thin : Material.regular)
                }
                shape.fill(surface.opacity(alpha))
                if style.glassTint > 0 { shape.fill(Color(studio:style.secondary).opacity(style.glassTint*0.38)) }
            }
            if radius > 0 && style.border {
                if solid {
                    shape.strokeBorder(Color(uiColor:.opaqueSeparator),lineWidth:1)
                } else {
                    shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.46),.primary.opacity(0.08),.white.opacity(0.2)],startPoint:.topLeading,endPoint:.bottomTrailing))
                }
            }
        }.shadow(color:.black.opacity(radius > 0 && !solid ? style.shadow*0.55 : 0),radius:style.depth,y:style.depth/2)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension View {
    func compassCard(_ radius: CGFloat = 20, refract:Bool = false) -> some View {
        background { CompassPane(radius:radius,refract:refract) }
    }

    func compassAction() -> some View {
        modifier(CompassPrimaryAction())
    }
}

private struct CompassPrimaryAction:ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.studio) private var theme
    @Environment(\.dynamicTypeSize) private var type

    func body(content:Content) -> some View {
        Group {
            if #available(iOS 26.0,*),!opaque,contrast != .increased,!theme.contrast {
                content.buttonStyle(.glassProminent)
            } else {
                content.buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.large)
        .font(.body.weight(.semibold))
        .multilineTextAlignment(.center)
        .frame(minWidth:44,minHeight:type.isAccessibilitySize ? 56 : 44)
    }
}

// Keep native sections, swipe actions, search, selection and form controls.
// Only the material under a row bends. Input and accessibility frames stay put.
@MainActor func CompassList<Rows: View>(_ key:String = "",_ stops:[String] = [],@ViewBuilder _ rows: () -> Rows) -> some View {
    List { rows().listRowBackground(CompassPane().fridayLens()) }
        .scrollContentBackground(.hidden).background { CompassSky() }
        .scrollDismissesKeyboard(.interactively)
        .modifier(WorkspaceJourney(key:key,stops:stops))
}

@MainActor func CompassForm<Rows: View>(_ key:String = "",_ stops:[String] = [],@ViewBuilder _ rows: () -> Rows) -> some View {
    Form { rows().listRowBackground(CompassPane().fridayLens()) }
        .scrollContentBackground(.hidden).background { CompassSky() }
        .scrollDismissesKeyboard(.interactively)
        .modifier(WorkspaceJourney(key:key,stops:stops))
}

private final class GlassTrack:UISlider {
    // A horizontal drag can start anywhere along the track, even if the
    // thumb moved during the last layout pass. Vertical pans stay with List.
    private lazy var scrub:UIPanGestureRecognizer = {
        let gesture = UIPanGestureRecognizer(target:self,action:#selector(scrubbed(_:)))
        gesture.maximumNumberOfTouches = 1
        return gesture
    }()
    var isScrubbing:Bool { scrub.state == .began || scrub.state == .changed }
    func installGestures() {
        addGestureRecognizer(scrub)
        let tap = UITapGestureRecognizer(target:self,action:#selector(jump(_:)))
        tap.require(toFail:scrub)
        addGestureRecognizer(tap)
    }
    override func gestureRecognizerShouldBegin(_ gesture:UIGestureRecognizer) -> Bool {
        if gesture === scrub {
            let speed = scrub.velocity(in:self)
            return isEnabled && abs(speed.x) > abs(speed.y)
        }
        return super.gestureRecognizerShouldBegin(gesture)
    }
    @objc private func scrubbed(_ gesture:UIPanGestureRecognizer) {
        guard isEnabled,isScrubbing || gesture.state == .ended else { return }
        select(at:gesture.location(in:self).x)
    }
    @objc private func jump(_ tap:UITapGestureRecognizer) {
        guard isEnabled,tap.state == .ended else { return }
        select(at:tap.location(in:self).x)
    }
    private func select(at x:CGFloat) {
        let track = trackRect(forBounds:bounds)
        let start = thumbRect(forBounds:bounds,trackRect:track,value:minimumValue).midX
        let end = thumbRect(forBounds:bounds,trackRect:track,value:maximumValue).midX
        guard start != end else { return }
        let fraction = min(1,max(0,(x-start)/(end-start)))
        value = Float((fraction*20).rounded()/20)
        sendActions(for:.valueChanged)
    }
    private func adjust(_ step:Float) {
        guard isEnabled else { return }
        value = min(maximumValue,max(minimumValue,value+step))
        sendActions(for:.valueChanged)
    }
    override func accessibilityIncrement() { adjust(0.05) }
    override func accessibilityDecrement() { adjust(-0.05) }
}

private struct TransparencySlider: UIViewRepresentable {
    @Binding var clarity: Double

    func makeUIView(context:Context) -> UISlider {
        let slider = GlassTrack()
        slider.installGestures()
        slider.accessibilityIdentifier = "glass.transparency"
        slider.accessibilityLabel = "Glass transparency"
        slider.addAction(UIAction { [weak slider, binding = $clarity] _ in
            guard let slider else { return }
            let step = (Double(slider.value) * 20).rounded() / 20
            slider.accessibilityValue = step.formatted(.percent)
            if binding.wrappedValue != step { binding.wrappedValue = step }
        },for:.valueChanged)
        return slider
    }

    func updateUIView(_ slider:UISlider,context:Context) {
        slider.isEnabled = context.environment.isEnabled
        slider.accessibilityValue = clarity.formatted(.percent)
        if !slider.isTracking && (slider as? GlassTrack)?.isScrubbing != true { slider.value = Float(clarity) }
    }
}

struct GlassPreferences: View {
    @AppStorage("compass.glass.transparency") private var clarity = 0.65
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.studio) private var style
    var body: some View {
        Section("Appearance") {
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment:.leading)) : AnyLayout(HStackLayout())
            layout {
                Label("Glass transparency",systemImage:"square.on.square")
                    .frame(maxWidth:.infinity,alignment:.leading)
                Text(clarity.formatted(.percent)).monospacedDigit().accessibilityIdentifier("glass.percent")
            }
                .padding(14).frame(maxWidth:.infinity).compassCard(16,refract:true).fridayLens()
            TransparencySlider(clarity:$clarity)
                .frame(minHeight:44)
            if style.clarity != nil {
                Text("This workspace overrides the shared transparency setting in Appearance Studio.").font(.footnote)
            }
            if opaque || contrast == .increased || style.contrast {
                Text("Your preference is saved. Accessibility settings keep surfaces opaque while enabled.").font(.footnote)
            }
        }
    }
}
