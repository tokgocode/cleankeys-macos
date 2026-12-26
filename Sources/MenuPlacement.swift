import CoreGraphics

/// AppKit screen coordinates are in points with the origin at the bottom left.
struct MenuDisplay {
    let frame: CGRect
    let menuBarHeight: CGFloat

    var menuBarBottom: CGFloat { frame.maxY - menuBarHeight }

    func containsMenuBarPoint(_ point: CGPoint) -> Bool {
        // Include the top pixel, even where two vertically stacked displays meet.
        point.x >= frame.minX && point.x < frame.maxX &&
            point.y >= menuBarBottom && point.y <= frame.maxY
    }
}

enum MenuPlacement {
    /// NSMenu.popUp(positioning: nil, at: ..., in: nil) expects the top-left corner.
    static func origin(button: CGRect?, pointer: CGPoint?, displays: [MenuDisplay],
                       menuWidth: CGFloat) -> CGPoint? {
        let display: MenuDisplay
        let left: CGFloat
        if let pointer, let clicked = displays.first(where: { $0.containsMenuBarPoint(pointer) }) {
            display = clicked
            // The pointer can sit exactly on the display's top edge. CGRect.contains
            // excludes maxY, which would otherwise shift the menu for edge clicks.
            if let button, pointer.x >= button.minX, pointer.x < button.maxX,
               pointer.y >= button.minY, pointer.y <= button.maxY {
                left = button.minX
            } else {
                // A relocated status item may still report the previous window frame.
                // Keep the clicked icon over the leading edge of the menu.
                left = pointer.x - (button?.width ?? 0) / 2
            }
        } else if let button, let host = displays.first(where: {
            $0.containsMenuBarPoint(CGPoint(x: button.midX, y: button.midY))
        }) {
            // Keyboard and accessibility activation need no pointer over the icon.
            display = host
            left = button.minX
        } else {
            return nil
        }
        let x = max(display.frame.minX, min(left, display.frame.maxX - menuWidth))
        return CGPoint(x: x, y: display.menuBarBottom)
    }
}
