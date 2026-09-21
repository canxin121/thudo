import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    // The app keeps its authenticated Rust runtime alive when the last window
    // is closed. Retain the main window as well so a Dock/open-file relaunch
    // can show the same Flutter view without rebuilding the runtime.
    self.isReleasedWhenClosed = false

    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
