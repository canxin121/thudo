import Cocoa
import FlutterMacOS
#if canImport(WidgetKit)
import WidgetKit
#endif

@main
class AppDelegate: FlutterAppDelegate {
  // FlutterAppDelegate's outlet is weak. Keep an explicit owner so closing
  // the window cannot strand the still-running campus runtime without a UI.
  private var retainedMainWindow: NSWindow?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    retainedMainWindow = mainFlutterWindow
    showMainWindow()
    #if canImport(WidgetKit)
    if #available(macOS 11.0, *) {
      WidgetCenter.shared.reloadAllTimelines()
    }
    #endif
  }

  private func showMainWindow() {
    guard let window = retainedMainWindow ?? mainFlutterWindow else { return }
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    // Keep the Rust runtime and its authenticated cookie jar alive when the
    // user closes the last window. Reopening the app should restore the window,
    // not force a fresh campus login just because the process was terminated.
    return false
  }

  override func applicationShouldHandleReopen(
    _ sender: NSApplication,
    hasVisibleWindows flag: Bool
  ) -> Bool {
    if !flag { showMainWindow() }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
