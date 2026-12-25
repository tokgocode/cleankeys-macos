import Foundation

let start = Date(timeIntervalSince1970: 1000)
assert(Countdown.secondsRemaining(until: start.addingTimeInterval(180), now: start) == 180)
assert(Countdown.secondsRemaining(until: start.addingTimeInterval(0.1), now: start) == 1)
assert(Countdown.secondsRemaining(until: start, now: start) == 0)
assert(Countdown.secondsRemaining(until: start.addingTimeInterval(-10), now: start) == 0)
assert(Countdown.display(180) == "03:00")
assert(Countdown.display(9) == "00:09")
assert(Countdown.display(-1) == "00:00")
print("Countdown tests passed")
