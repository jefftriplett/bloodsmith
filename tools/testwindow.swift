// A plain window for `just selftest` to move around. It never takes the keyboard.
import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let area = NSScreen.screens[0].visibleFrame
let window = NSWindow(contentRect: CGRect(x: area.minX + 100, y: area.maxY - 500, width: 600, height: 400),
                      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
window.title = "Bloodsmith test window"
window.isReleasedWhenClosed = false
window.orderFrontRegardless()
// In case the test never gets to stop it.
Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { _ in exit(0) }
app.run()
