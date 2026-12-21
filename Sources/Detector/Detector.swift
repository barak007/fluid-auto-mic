public struct Detector {
    static let startDelay = 0.05
    static let stopDelay = 0.25
    public enum Event { case armed, start, stop }
    private enum State { case waiting, muted, active }
    private var state = State.waiting
    private var elapsed = 0.0

    public init() {}

    public mutating func consume(silent: Bool, seconds: Double) -> Event? {
        let expectingSilence = state != .muted
        guard silent == expectingSilence else {
            elapsed = 0
            return nil
        }
        elapsed += seconds
        guard elapsed >= (silent ? Self.stopDelay : Self.startDelay) else { return nil }
        elapsed = 0
        let previous = state
        state = silent ? .muted : .active
        if previous == .waiting { return .armed }
        return silent ? .stop : .start
    }
}
