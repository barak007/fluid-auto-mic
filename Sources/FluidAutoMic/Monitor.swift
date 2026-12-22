import AVFoundation
import AppKit
import Detector
import ServiceManagement

@MainActor
final class Monitor: ObservableObject {
    enum Phase { case idle, muted, readyForQuiet, quiet, monitoring }
    @Published var phase = Phase.idle
    @Published var input = AVCaptureDevice.default(for: .audio)
    @Published var message = "Mute your microphone, then test it."
    @Published var mutedResult = ""
    @Published var quietResult = ""
    @Published var progress = 0.0
    @Published var mode = ""
    @Published var bound = false
    @Published var binding = false
    @Published var compatible = false
    @Published var loginEnabled = SMAppService.mainApp.status == .enabled
    @Published var loginPending = false
    @Published var loginNotice = ""
    @Published var followFluid = UserDefaults.standard.object(forKey: "followFluid") as? Bool
        ?? (UserDefaults.standard.string(forKey: "testedInput") == nil) {
        didSet {
            UserDefaults.standard.set(followFluid, forKey: "followFluid")
            wasRunning = false
        }
    }
    private var wasRunning = false
    private var engine: AVAudioEngine?
    private var calibration = Calibration()
    private var detector = Detector()
    private var active = false
    private var lastBuffer = Date()
    private var generation = 0
    private var observer: NSObjectProtocol?
    private let down = Shortcut.event(down: true)
    private let up = Shortcut.event(down: false)

    init() {
        restore()
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "followFluid") == nil {
            defaults.set(followFluid, forKey: "followFluid")
        }
        let decided = defaults.object(forKey: "loginDecided") as? Bool
            ?? (defaults.string(forKey: "testedInput") != nil)
        loginPending = !decided && !loginEnabled
        defaults.set(!loginPending, forKey: "loginDecided")
        if loginPending { loginEnabled = true }
    }

    func setLogin(_ enabled: Bool) {
        let pending = loginPending
        loginPending = false
        UserDefaults.standard.set(true, forKey: "loginDecided")
        if pending && !enabled {
            loginEnabled = false
            return
        }
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            loginEnabled = SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            loginEnabled = SMAppService.mainApp.status == .enabled
            loginNotice = "Login item: \(error.localizedDescription). Move this app to Applications and retry."
        }
    }

    func tick() {
        refresh()
        let status = SMAppService.mainApp.status
        if !loginPending { loginEnabled = status == .enabled }
        if status == .requiresApproval {
            loginNotice = "Approve Fluid Auto Mic in System Settings → General → Login Items."
        } else if status == .enabled {
            loginNotice = ""
        } else if status == .notFound && loginEnabled {
            loginNotice = "Move Fluid Auto Mic to Applications before enabling login."
        }
        let running = Shortcut.running
        defer { wasRunning = running }
        if followFluid && !loginPending && running && !wasRunning && compatible && phase == .idle && !binding {
            Task { await start(.monitoring) }
        }
    }

    func bind() async {
        guard Shortcut.running, let down, let up else {
            message = "Open FluidVoice and locate Add shortcut first."
            return
        }
        guard CGPreflightPostEventAccess() || CGRequestPostEventAccess() else {
            message = "Allow Accessibility access for Fluid Auto Mic and retry."
            return
        }
        binding = true
        defer { binding = false }
        let token = generation
        for remaining in (1...10).reversed() {
            message = "Click Add shortcut in FluidVoice. Sending F13 in \(remaining)s."
            do { try await Task.sleep(for: .seconds(1)) }
            catch { message = "Binding cancelled."; return }
            guard generation == token else { return }
        }
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Shortcut.bundleID else {
            message = "FluidVoice was not in front. F13 not sent."
            return
        }
        Shortcut.tap(down, up)
        message = "Sent F13. Check the shortcut in FluidVoice."
    }

    private func restore() {
        compatible = input != nil && UserDefaults.standard.string(forKey: "testedInput") == input?.uniqueID
        if compatible { message = "This microphone passed both tests." }
    }

    func refresh() {
        let current = AVCaptureDevice.default(for: .audio)
        if current?.uniqueID != input?.uniqueID {
            stop("Input changed. Check the selected microphone.")
            input = current
            mutedResult = ""
            quietResult = ""
            restore()
        }
        if phase != .monitoring {
            let domain = Shortcut.bundleID as CFString
            mode = CFPreferencesCopyAppValue("HotkeyMode" as CFString, domain) as? String ?? ""
            if let data = CFPreferencesCopyAppValue("PrimaryDictationShortcuts" as CFString, domain) as? Data {
                do {
                    let shortcuts = try JSONSerialization.jsonObject(with: data) as? [[String: Any]]
                    bound = shortcuts?.contains {
                        $0["kind"] as? String == "keyboard" && $0["keyCode"] as? Int == Int(Shortcut.key)
                            && $0["modifierFlagsRawValue"] as? UInt64 == Shortcut.flags.rawValue
                    } == true
                } catch {
                    bound = false
                    message = "Cannot read FluidVoice shortcuts: \(error.localizedDescription)"
                }
            } else { bound = false }
        }
        if engine != nil && Date().timeIntervalSince(lastBuffer) > 3 {
            stop("No audio received. Reconnect the microphone and retry.")
        }
        if phase == .monitoring && !Shortcut.running { stop("FluidVoice closed.") }
    }

    func start(_ target: Phase) async {
        let token = generation
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            message = "Allow Fluid Auto Mic in System Settings → Privacy & Security → Microphone."
            return
        }
        refresh()
        guard token == generation, input != nil, engine == nil else { return }
        if target == .monitoring {
            guard bound else {
                message = "F13 shortcut not detected. Add it in FluidVoice first."
                return
            }
            guard compatible, Shortcut.running, ["hold", "toggle"].contains(mode) else {
                message = "Open FluidVoice and choose Hold or Toggle after passing both tests."
                return
            }
            guard down != nil, up != nil, CGPreflightPostEventAccess() || CGRequestPostEventAccess() else {
                message = "Allow Fluid Auto Mic in Privacy & Security → Accessibility, then retry."
                return
            }
            detector = Detector()
            message = "Listening. Mute to arm."
        } else {
            if target == .muted {
                compatible = false
                UserDefaults.standard.removeObject(forKey: "testedInput")
                mutedResult = ""
                quietResult = ""
            }
            progress = 0
            calibration = Calibration()
            message = target == .muted ? "Keep the microphone muted…" : "Stay quiet with the microphone on…"
        }
        phase = target
        let audio = AVAudioEngine()
        let node = audio.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0, !format.isInterleaved,
              format.commonFormat == .pcmFormatFloat32 else {
            stop("Unsupported input format. Choose a different input.")
            return
        }
        engine = audio
        lastBuffer = Date()
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: audio, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.stop("Audio configuration changed. Check input and restart.")
            }
        }
        node.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            guard let channels = buffer.floatChannelData else { return }
            let frames = Int(buffer.frameLength)
            let count = Int(buffer.format.channelCount)
            let seconds = Double(frames) / buffer.format.sampleRate
            var zeros = 0
            for channel in 0..<count {
                for index in 0..<frames where channels[channel][index] == 0 { zeros += 1 }
            }
            DispatchQueue.main.async { [weak self, zeros] in
                guard let self, self.generation == token else { return }
                self.consume(frames * count, zeros, seconds)
            }
        }
        do {
            try audio.start()
            if target == .monitoring && loginPending { setLogin(true) }
        }
        catch { stop("Cannot open microphone: \(error.localizedDescription)") }
    }

    private func consume(_ samples: Int, _ zeros: Int, _ seconds: Double) {
        lastBuffer = Date()
        if phase == .monitoring {
            guard let event = detector.consume(silent: samples == zeros, seconds: seconds) else { return }
            refresh()
            guard phase == .monitoring, let down, let up else { return }
            switch event {
            case .armed: message = "Armed. Unmute to dictate."
            case .start:
                if mode == "toggle" { Shortcut.tap(down, up) }
                else { down.post(tap: .cghidEventTap) }
                active = true
                message = "Start sent. Mute when finished."
            case .stop:
                release()
                message = "Stop sent. Unmute to dictate again."
            }
            return
        }
        calibration.add(samples: samples, zeros: zeros, seconds: seconds)
        progress = min(1, calibration.duration / 2)
        guard progress == 1 else { return }
        let summary = "\(calibration.zeros) / \(calibration.samples) zeros"
        if phase == .muted {
            mutedResult = summary
            guard calibration.passesMute else {
                stop("Mute did not produce exact zeros. Check the mute button and retry.")
                return
            }
            stop("Mute passed. Unmute, stay quiet, then test again.")
            phase = .readyForQuiet
        } else {
            quietResult = summary
            guard calibration.passesQuiet else {
                stop("Quiet input looks muted. Disable noise suppression and repeat both tests.")
                return
            }
            UserDefaults.standard.set(input?.uniqueID, forKey: "testedInput")
            compatible = true
            stop("Both tests passed. Mute before starting monitoring.")
        }
    }

    private func release() {
        guard active, let down, let up else { return }
        active = false
        if mode == "toggle" {
            if Shortcut.running { Shortcut.tap(down, up) }
        } else { up.post(tap: .cghidEventTap) }
    }

    func stop(_ reason: String) {
        generation += 1
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        release()
        phase = .idle
        message = reason
    }
}
