import Foundation
import CoreGraphics

let start = Date(timeIntervalSince1970: 1000)
assert(Countdown.secondsRemaining(until: start.addingTimeInterval(180), now: start) == 180)
assert(Countdown.secondsRemaining(until: start.addingTimeInterval(0.1), now: start) == 1)
assert(Countdown.secondsRemaining(until: start, now: start) == 0)
assert(Countdown.secondsRemaining(until: start.addingTimeInterval(-10), now: start) == 0)
assert(Countdown.display(180) == "03:00")
assert(Countdown.display(9) == "00:09")
assert(Countdown.display(-1) == "00:00")
let deadline = start.addingTimeInterval(180)
assert(Countdown.fractionRemaining(until: deadline, duration: 180, now: start) == 1)
assert(Countdown.fractionRemaining(until: deadline, duration: 180, now: start.addingTimeInterval(90)) == 0.5)
assert(Countdown.fractionRemaining(until: deadline, duration: 180, now: deadline) == 0)
assert(Countdown.fractionRemaining(until: deadline, duration: 180, now: deadline.addingTimeInterval(1)) == 0)
assert(Countdown.fractionRemaining(until: deadline, duration: 180, now: start.addingTimeInterval(-1)) == 1)
assert(Countdown.fractionRemaining(until: deadline, duration: 0, now: start) == 0)
assert(abs(Countdown.fractionRemaining(until: deadline, duration: 180,
    now: deadline.addingTimeInterval(-0.25)) - 0.25 / 180) < 0.000001)
print("Countdown and progress tests passed")

// Status item and pointer coordinates are screen points, including on Retina.
let primary = MenuDisplay(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), menuBarHeight: 30)
let left = MenuDisplay(frame: CGRect(x: -1920, y: -180, width: 1920, height: 1080), menuBarHeight: 24)
let above = MenuDisplay(frame: CGRect(x: 0, y: 900, width: 1440, height: 900), menuBarHeight: 24)
let displays = [above, left, primary]
let button = CGRect(x: 760, y: 870, width: 40, height: 30)
func anchor(_ point: CGPoint?, rect: CGRect? = button) -> CGPoint? {
    MenuPlacement.origin(button: rect, pointer: point, displays: displays, menuWidth: 190)
}

// The ordinary popup stays at the icon's leading edge regardless of click offset.
assert(anchor(CGPoint(x: 792, y: 888)) == CGPoint(x: 760, y: 870))
// Regression: the system still reports an icon about 240 points to the right.
let stale = button.offsetBy(dx: 240, dy: 0)
assert(anchor(CGPoint(x: 780, y: 888), rect: stale) == CGPoint(x: 760, y: 870))
assert(anchor(CGPoint(x: 780, y: 888), rect: nil) == CGPoint(x: 780, y: 870))
// The pointer takes precedence when a different display hosts the clicked copy.
assert(anchor(CGPoint(x: -630, y: 884)) == CGPoint(x: -650, y: 876))
assert(anchor(CGPoint(x: 920, y: 1792)) == CGPoint(x: 900, y: 1776))
assert(anchor(CGPoint(x: 792, y: 900)) == CGPoint(x: 760, y: 870))
// Keep the menu on the clicked screen at both edges.
assert(anchor(CGPoint(x: -1919, y: 886)) == CGPoint(x: -1920, y: 876))
assert(anchor(CGPoint(x: -8, y: 889)) == CGPoint(x: -190, y: 876))
assert(anchor(CGPoint(x: 1438, y: 895)) == CGPoint(x: 1250, y: 870))
// Non-pointer activation and display transitions.
assert(anchor(nil) == CGPoint(x: 760, y: 870))
assert(anchor(CGPoint(x: -900, y: 440)) == CGPoint(x: 760, y: 870))
assert(anchor(nil, rect: nil) == nil)
assert(MenuPlacement.origin(button: button, pointer: CGPoint(x: 780, y: 884),
                            displays: [], menuWidth: 190) == nil)
print("Status menu placement tests passed")
