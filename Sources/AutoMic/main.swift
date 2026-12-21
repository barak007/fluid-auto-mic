import AppKit
import AVFoundation
import Detector

func fail(_ message: String) -> Never {
    fputs("Error: \(message)\n", stderr)
    exit(1)
}

let mode = CommandLine.arguments.dropFirst().first ?? "probe"
guard ["probe", "run", "bind", "configure"].contains(mode), CommandLine.arguments.count <= 2 else {
    fail("Usage: fluid-auto-mic [probe|bind|configure|run]")
}

let bundleID = Shortcut.bundleID
let f13 = Shortcut.key
let flags = Shortcut.flags

func fluidRunning() -> Bool {
    Shortcut.running
}

let activation = CFPreferencesCopyAppValue("HotkeyMode" as CFString, bundleID as CFString) as? String
if mode == "run" || mode == "configure" {
    guard activation == "hold" || activation == "toggle" else {
        fail("Select Hold or Toggle in FluidVoice, then restart the helper.")
    }
    print("FluidVoice activation: \(activation == "toggle" ? "Toggle" : "Hold")")
}
if mode == "configure" {
    let domain = bundleID as CFString
    let key = "PrimaryDictationShortcuts" as CFString
    guard let data = CFPreferencesCopyAppValue(key, domain) as? Data,
          var shortcuts = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
          !shortcuts.isEmpty else {
        fail("Expected existing FluidVoice dictation shortcuts. Use bind instead.")
    }
    let matches = shortcuts.filter {
        $0["kind"] as? String == "keyboard" && $0["keyCode"] as? Int == Int(f13)
    }
    if matches.contains(where: { $0["modifierFlagsRawValue"] as? UInt64 == flags.rawValue }) {
        print("F13 with function flag already configured. No changes needed.")
        exit(0)
    }
    guard matches.isEmpty else { fail("Another F13 shortcut exists. Remove it in FluidVoice first.") }
    guard !fluidRunning() else { fail("Quit FluidVoice before updating shortcuts, then retry.") }
    shortcuts.append(["kind": "keyboard", "keyCode": Int(f13), "modifierFlagsRawValue": flags.rawValue])
    let updated = try JSONSerialization.data(withJSONObject: shortcuts)
    CFPreferencesSetAppValue(key, updated as CFData, domain)
    guard CFPreferencesAppSynchronize(domain),
          CFPreferencesCopyAppValue(key, domain) as? Data == updated else {
        fail("Could not verify FluidVoice shortcut preferences.")
    }
    print("Added F13. Reopen FluidVoice and verify the dictation shortcuts.")
    exit(0)
}

let down = Shortcut.event(down: true)
let up = Shortcut.event(down: false)
guard let down, let up else { fail("Cannot create F13 events.") }
if mode != "probe" {
    guard fluidRunning() else { fail("Open FluidVoice first.") }
    guard CGPreflightPostEventAccess() || CGRequestPostEventAccess() else {
        fail("Allow Accessibility for your terminal in System Settings, then retry.")
    }
}
@Sendable func tapF13() {
    Shortcut.tap(down, up)
}

if mode == "bind" {
    print("Switch to FluidVoice within 30 seconds. Click the shortcut field within 5 seconds of switching.")
    let deadline = Date().addingTimeInterval(30)
    while NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.FluidApp.app" {
        guard Date() < deadline else {
            let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "unknown"
            fail("Timed out waiting for FluidVoice. Frontmost app: \(front). F13 not sent.")
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }
    print("FluidVoice active. Sending F13 in 5 seconds.")
    RunLoop.main.run(until: Date().addingTimeInterval(5))
    guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.FluidApp.app" else {
        fail("FluidVoice lost focus. F13 not sent. Retry and keep FluidVoice in front.")
    }
    tapF13()
    print("Sent F13. Check the shortcut field in FluidVoice.")
    exit(0)
}

guard AVCaptureDevice.default(for: .audio)?.localizedName == "BY-GM18CU" else {
    fail("Select BY-GM18CU as macOS default input.")
}
if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
    let permission = DispatchSemaphore(value: 0)
    AVCaptureDevice.requestAccess(for: .audio) { _ in permission.signal() }
    permission.wait()
}
guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
    fail("Allow microphone access for your terminal.")
}

let engine = AVAudioEngine()
let input = engine.inputNode
let format = input.outputFormat(forBus: 0)
guard format.channelCount == 1, format.commonFormat == .pcmFormatFloat32,
      format.sampleRate > 0 else { fail("Expected mono Float32 input.") }
var detector = Detector()
var shortcutActive = false
var lastBuffer = ProcessInfo.processInfo.systemUptime
var frames = 0
var zeros = 0
var peak: Float = 0

@Sendable func stopShortcut() {
    guard shortcutActive else { return }
    shortcutActive = false
    if activation == "toggle" {
        if fluidRunning() { tapF13() }
    } else {
        up.post(tap: .cghidEventTap)
    }
}

func finish(_ error: String? = nil) -> Never {
    stopShortcut()
    engine.stop()
    if let error { fail(error) }
    exit(0)
}

let signals = [SIGINT, SIGTERM, SIGHUP].map { number in
    signal(number, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
    source.setEventHandler { finish() }
    source.resume()
    return source
}
let observer = NotificationCenter.default.addObserver(
    forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
) { _ in finish("Audio configuration changed. Check input and restart.") }

func process(count: Int, zeroCount: Int, maximum: Float, rate: Double) {
    lastBuffer = ProcessInfo.processInfo.systemUptime
    if mode == "probe" {
        frames += count
        zeros += zeroCount
        peak = max(peak, maximum)
        if Double(frames) >= rate / 2 {
            print("Exact zeros: \(zeros)/\(frames), peak: \(peak)")
            frames = 0
            zeros = 0
            peak = 0
        }
    }
    guard let event = detector.consume(silent: zeroCount == count, seconds: Double(count) / rate)
    else { return }
    switch event {
    case .armed:
        print("ARMED: muted")
    case .start:
        if mode == "run" {
            guard fluidRunning() else { finish("FluidVoice closed.") }
            if activation == "toggle" {
                tapF13()
            } else {
                down.post(tap: .cghidEventTap)
            }
            shortcutActive = true
        }
        print("START: unmuted")
    case .stop:
        stopShortcut()
        print("STOP: muted")
    }
}

input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
    guard let samples = buffer.floatChannelData?[0] else {
        DispatchQueue.main.async { finish("Missing input samples.") }
        return
    }
    let count = Int(buffer.frameLength)
    let rate = buffer.format.sampleRate
    var zeroCount = 0
    var maximum: Float = 0
    for index in 0..<count {
        let sample = samples[index]
        if sample == 0 { zeroCount += 1 }
        maximum = max(maximum, abs(sample))
    }
    DispatchQueue.main.async { [zeroCount, maximum] in
        process(count: count, zeroCount: zeroCount, maximum: maximum, rate: rate)
    }
}
do {
    try engine.start()
} catch {
    fail("Cannot start microphone: \(error)")
}
print("\(mode): BY-GM18CU. Mute to arm, then unmute to start. Ctrl-C to quit.")
lastBuffer = ProcessInfo.processInfo.systemUptime
Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
    if ProcessInfo.processInfo.systemUptime - lastBuffer > 2 { finish("Audio stream stalled.") }
    if mode == "run" && !fluidRunning() { finish("FluidVoice closed.") }
}
RunLoop.main.run()
