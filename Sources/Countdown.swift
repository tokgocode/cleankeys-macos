import Foundation

enum Countdown {
    static func secondsRemaining(until deadline: Date, now: Date = Date()) -> Int {
        max(0, Int(ceil(deadline.timeIntervalSince(now))))
    }

    static func fractionRemaining(until deadline: Date, duration: Int, now: Date = Date()) -> Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, deadline.timeIntervalSince(now) / Double(duration)))
    }

    static func display(_ seconds: Int) -> String {
        String(format: "%02d:%02d", max(0, seconds) / 60, max(0, seconds) % 60)
    }
}
