import SwiftUI
import AVFoundation
import Speech

struct FridayConversationSetup:View {
    @EnvironmentObject private var owner:LivingFriday
    @AppStorage("friday.startup") private var startup = true
    @AppStorage("friday.greeting") private var greeting = true
    @AppStorage("friday.initiative.enabled") private var initiative = true
    @AppStorage("singularity.speech") private var speak = true
    @AppStorage("friday.automic") private var automatic = false
    @AppStorage("compass.friday.repeat") private var continuous = false
    @AppStorage("friday.follow.pages") private var follow = false
    @AppStorage("compass.friday.review") private var review = false
    @AppStorage("friday.bar") private var show = true
    @State private var requesting = false
    @State private var notice = ""
    @State private var denied = false
    var body:some View {
        Group {
            Button("Enable Friday-led voice conversations") {
                requesting = true
                Task { @MainActor in
                    defer { requesting = false }
                    let permission = await withCheckedContinuation { result in
                        SFSpeechRecognizer.requestAuthorization { result.resume(returning:$0) }
                    }
                    guard permission == .authorized, await AVAudioApplication.requestRecordPermission() else {
                        denied = true
                        notice = "Allow Speech Recognition and Microphone access for Compass in iPhone Settings."
                        return
                    }
                    denied = false
                    show = true
                    startup = true
                    greeting = true
                    initiative = true
                    speak = true
                    automatic = true
                    continuous = !review
                    follow = !review
                    owner.awake = true
                    owner.greetingRequested = true
                    notice = review ? "Review dictation is on. Review each turn in Assistant before sending." : "Ready. Leave Settings for the next eligible conversation."
                }
            }.disabled(requesting)
            Text("Friday can start speaking, listen for replies, and continue across pages while Compass is open. Replies use your existing AI connection and action permissions. Say “stop listening” or tap Stop to finish. Quiet hours, Focus, Sleep and mute still apply.").font(.footnote)
            if !notice.isEmpty { Text(notice).font(.callout).foregroundStyle(Atlas.accent) }
            if denied,let url = URL(string:UIApplication.openSettingsURLString) {
                Link("Open iPhone Settings",destination:url)
            }
        }
    }
}
