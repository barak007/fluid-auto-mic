import SwiftUI

@main
struct FluidAutoMic: App {
    @StateObject private var mic = Monitor()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some Scene {
        Window("Fluid Auto Mic", id: "settings") {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Image(systemName: mic.phase == .monitoring ? "waveform.circle.fill" : "mic.circle.fill")
                        .font(.system(size: 38)).foregroundStyle(.teal)
                    VStack(alignment: .leading) {
                        Text(mic.input?.localizedName ?? "No input detected").font(.title2.bold())
                        Text("System input • Select the same mic in FluidVoice").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Link("Change input", destination: URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
                }
                Divider()
                Label(mic.compatible ? "Compatibility test passed" : "Test digital mute",
                      systemImage: mic.compatible ? "checkmark.circle.fill" : "waveform")
                    .font(.headline)
                HStack {
                    Button("1. Test muted") { Task { await mic.start(.muted) } }
                        .disabled(mic.input == nil || mic.phase != .idle || mic.binding)
                    Text(mic.mutedResult.isEmpty ? "Mute using the physical button" : mic.mutedResult)
                }
                HStack {
                    Button("2. Test quiet") { Task { await mic.start(.quiet) } }
                        .disabled(mic.phase != .readyForQuiet)
                    Text(mic.quietResult.isEmpty ? "Unmute without speaking" : mic.quietResult)
                }
                if mic.phase == .muted || mic.phase == .quiet { ProgressView(value: mic.progress) }
                Divider()
                HStack {
                    Text("FluidVoice").font(.headline)
                    if mic.bound { Label("F13", systemImage: "checkmark.circle.fill").foregroundStyle(.teal) }
                    else {
                        Button("Send F13 in 10s") { Task { await mic.bind() } }
                            .disabled(mic.phase != .idle || mic.binding)
                    }
                    Spacer()
                    Text(mic.mode.isEmpty ? "Mode unavailable" : mic.mode.capitalized)
                }
                Text("Set F13 in FluidVoice and choose Hold or Toggle. Stop any dictation before starting. Don’t toggle manually while monitoring.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Toggle("Launch Fluid Auto Mic at login", isOn: Binding(
                    get: { mic.loginEnabled }, set: { mic.setLogin($0) }
                ))
                Toggle("Start monitoring when FluidVoice opens", isOn: $mic.followFluid)
                    .disabled(!mic.compatible && !mic.followFluid)
                HStack {
                    Text(mic.message).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if mic.phase == .idle {
                        Button("Start monitoring") { Task { await mic.start(.monitoring) } }
                            .disabled(!mic.compatible || mic.binding).buttonStyle(.borderedProminent)
                    } else {
                        Button(mic.phase == .monitoring ? "Stop monitoring" : "Cancel test") {
                            mic.stop("Stopped. Microphone released.")
                        }
                    }
                }
                Text("Audio is analyzed locally, never saved by this helper. Closing this window stops monitoring.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(24).frame(width: 510)
            .onReceive(timer) { _ in mic.tick() }
            .onDisappear { mic.stop("Stopped. Microphone released.") }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                mic.stop("Quitting.")
            }
        }
        .windowResizability(.contentSize)
    }
}
