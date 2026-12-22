import SwiftUI
import Carbon

@main
@MainActor
final class FluidAutoMic: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let mic = Monitor()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var timer: Timer?
    private lazy var window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(mic: mic)))
        window.title = "Fluid Auto Mic"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }()

    static func main() {
        let app = NSApplication.shared
        let delegate = FluidAutoMic()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        update()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue != keyAELaunchedAsLogInItem {
            showSettings()
        }
    }

    private func update() {
        mic.tick()
        let listening = mic.phase == .monitoring
        item.button?.image = NSImage(systemSymbolName: listening ? "mic.fill" : "mic.slash",
                                     accessibilityDescription: listening ? "Monitoring" : "Monitoring off")
        item.button?.toolTip = "Fluid Auto Mic: \(mic.message)"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: mic.message, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        let monitoring = mic.phase == .monitoring
        if monitoring || (mic.phase == .idle && mic.compatible && !mic.binding) {
            menu.addItem(withTitle: monitoring ? "Pause Monitoring" : "Start Monitoring",
                         action: #selector(toggleMonitoring), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Fluid Auto Mic", action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q").target = NSApp
    }

    @objc private func toggleMonitoring() {
        if mic.phase == .monitoring { mic.stop("Monitoring paused.") }
        else { Task { await mic.start(.monitoring) } }
    }

    @objc private func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func windowWillClose(_ notification: Notification) {
        if mic.binding || (mic.phase != .idle && mic.phase != .monitoring) {
            mic.stop("Setup cancelled.")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        mic.stop("Quitting.")
    }
}

struct SettingsView: View {
    @ObservedObject var mic: Monitor

    var body: some View {
        Group {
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
                Divider()
                Text("Startup").font(.headline)
                Toggle(mic.loginPending ? "Launch at Mac login after first start" : "Launch at Mac login", isOn: Binding(
                    get: { mic.loginEnabled }, set: { mic.setLogin($0) }
                ))
                if !mic.loginNotice.isEmpty {
                    Text(mic.loginNotice).font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Toggle("Start monitoring when FluidVoice opens", isOn: $mic.followFluid)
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
                Text("Audio stays local. Closing this window keeps the helper in the menu bar. Use the mic icon to pause or quit.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(24).frame(width: 510)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
