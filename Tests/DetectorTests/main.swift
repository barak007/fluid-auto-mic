import Detector

var detector = Detector()
func feed(_ silent: Bool, _ seconds: Double) -> Detector.Event? {
    detector.consume(silent: silent, seconds: seconds)
}

precondition(feed(false, 1) == nil)
precondition(feed(true, 0.25) == .armed)
precondition(feed(false, 0.03) == nil)
precondition(feed(true, 0.1) == nil)
precondition(feed(false, 0.03) == nil)
precondition(feed(false, 0.03) == .start)
precondition(feed(false, 1) == nil)
precondition(feed(true, 0.2) == nil)
precondition(feed(false, 0.1) == nil)
precondition(feed(true, 0.1) == nil)
precondition(feed(true, 0.15) == .stop)
precondition(feed(true, 1) == nil)
precondition(feed(false, 0.05) == .start)
print("Startup, debounce and repeat cycle passed.")

var muted = Calibration()
var quiet = Calibration()
for _ in 0..<8 {
    muted.add(samples: 12000, zeros: 12000, seconds: 0.25)
    quiet.add(samples: 12000, zeros: 4, seconds: 0.25)
}
precondition(muted.passesMute && !muted.passesQuiet)
precondition(quiet.passesQuiet && !quiet.passesMute)
muted.add(samples: 12000, zeros: 11999, seconds: 0.25)
precondition(!muted.passesMute)
quiet.add(samples: 12000, zeros: 12000, seconds: 0.25)
precondition(!quiet.passesQuiet)
print("Exact mute, quiet signal, nonzero leakage and noise gate checks passed.")
