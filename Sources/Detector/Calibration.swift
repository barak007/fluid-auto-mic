public struct Calibration {
    public private(set) var samples = 0
    public private(set) var zeros = 0
    public private(set) var duration = 0.0
    private var silentTime = 0.0
    private var longestSilence = 0.0
    private var signalTime = 0.0
    private var longestSignal = 0.0

    public init() {}

    public mutating func add(samples: Int, zeros: Int, seconds: Double) {
        self.samples += samples
        self.zeros += zeros
        duration += seconds
        silentTime = samples == zeros ? silentTime + seconds : 0
        signalTime = samples != zeros ? signalTime + seconds : 0
        longestSilence = max(longestSilence, silentTime)
        longestSignal = max(longestSignal, signalTime)
    }

    public var passesMute: Bool { duration >= 2 && zeros == samples }
    public var passesQuiet: Bool {
        duration >= 2 && longestSignal >= Detector.startDelay && longestSilence < Detector.stopDelay
    }
}
