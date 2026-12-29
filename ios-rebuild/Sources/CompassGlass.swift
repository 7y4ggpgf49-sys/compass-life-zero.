import SwiftUI

/// The backdrop stays behind scrolling content so the native bars sample
/// the actual workspace. No global appearance proxies or custom hit targets.
struct CompassSky: View {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            if !opaque {
                LinearGradient(colors:[.cyan.opacity(0.15), .clear, .indigo.opacity(0.12)],
                               startPoint:.topLeading, endPoint:.bottomTrailing)
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct CompassPane: View {
    var radius: CGFloat = 0
    var refract = false
    @AppStorage("compass.glass.transparency") private var clarity = 0.65
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius:radius, style:.continuous)
        let surface = Color(uiColor:.secondarySystemGroupedBackground)
        ZStack {
            if opaque || contrast == .increased {
                shape.fill(surface)
            } else {
                if #available(iOS 26.0, *), refract {
                    shape.fill(.clear).glassEffect(.clear, in:shape)
                } else {
                    shape.fill(.ultraThinMaterial)
                }
                shape.fill(surface.opacity(1 - min(1,max(0,clarity))))
            }
            if radius > 0 {
                shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.46),.primary.opacity(0.08),.white.opacity(0.2)],
                                                 startPoint:.topLeading,endPoint:.bottomTrailing))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension View {
    func compassCard(_ radius: CGFloat = 20, refract:Bool = false) -> some View {
        background { CompassPane(radius:radius,refract:refract) }
    }

    @ViewBuilder func compassAction() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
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

private struct TransparencySlider: UIViewRepresentable {
    @Binding var clarity: Double

    func makeUIView(context:Context) -> UISlider {
        let slider = UISlider()
        slider.accessibilityIdentifier = "glass.transparency"
        slider.accessibilityLabel = "Glass transparency"
        slider.addAction(UIAction { [weak slider, binding = $clarity] _ in
            guard let slider else { return }
            let step = (Double(slider.value) * 20).rounded() / 20
            if binding.wrappedValue != step { binding.wrappedValue = step }
        },for:.valueChanged)
        return slider
    }

    func updateUIView(_ slider:UISlider,context:Context) {
        slider.isEnabled = context.environment.isEnabled
        if !slider.isTracking { slider.value = Float(clarity) }
    }
}

struct GlassPreferences: View {
    @AppStorage("compass.glass.transparency") private var clarity = 0.65
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        Section("Appearance") {
            Label("Glass transparency",systemImage:"square.on.square")
                .padding(14).frame(maxWidth:.infinity).compassCard(16,refract:true).fridayLens()
            TransparencySlider(clarity:$clarity)
                .frame(minHeight:44)
                .disabled(opaque || contrast == .increased)
            if opaque || contrast == .increased {
                Text("Accessibility settings keep surfaces opaque.").font(.footnote)
            }
        }
    }
}
