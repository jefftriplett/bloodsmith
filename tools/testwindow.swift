// A plain window for `just selftest` to move around. It never takes the keyboard by itself.
// A width and height as arguments make it refuse to be smaller than that, and
// "fixed" after them to be any other size.
import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let area = NSScreen.screens[0].visibleFrame
let sizes = CommandLine.arguments.dropFirst().compactMap(Double.init)
let size = sizes.count == 2 ? CGSize(width: sizes[0], height: sizes[1]) : CGSize(width: 600, height: 400)
let isFixed = CommandLine.arguments.contains("fixed")
let window = NSWindow(contentRect: CGRect(x: area.minX + 100, y: area.maxY - 100 - size.height, width: size.width, height: size.height),
                      styleMask: isFixed ? [.titled, .closable, .miniaturizable] : [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
window.title = "Bloodsmith test window"
if sizes.count == 2 { window.contentMinSize = size }
window.isReleasedWhenClosed = false
window.orderFrontRegardless()
// In case the test never gets to stop it.
Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { _ in exit(0) }
app.run()
