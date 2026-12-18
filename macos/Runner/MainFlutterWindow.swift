import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var visibilityChannel: FlutterMethodChannel?
  private var visibilityObservers: [NSObjectProtocol] = []
  private var lastReportedVisibility: Bool?

  private var isEffectivelyVisible: Bool {
    return self.isVisible
      && !self.isMiniaturized
      && self.occlusionState.contains(.visible)
      && !NSApp.isHidden
  }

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

    let channel = FlutterMethodChannel(
      name: "thudo/window_visibility",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(false)
        return
      }
      if call.method == "isVisible" {
        result(self.isEffectivelyVisible)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    self.visibilityChannel = channel
    setupVisibilityObservers()

    super.awakeFromNib()
  }

  private func setupVisibilityObservers() {
    let center = NotificationCenter.default
    let windowNotifications: [Notification.Name] = [
      NSWindow.didChangeOcclusionStateNotification,
      NSWindow.didMiniaturizeNotification,
      NSWindow.didDeminiaturizeNotification,
      NSWindow.willCloseNotification,
    ]
    for name in windowNotifications {
      let token = center.addObserver(
        forName: name,
        object: self,
        queue: .main
      ) { [weak self] notification in
        guard let self = self else { return }
        if notification.name == NSWindow.willCloseNotification {
          self.reportVisibility(false)
        } else {
          self.reportVisibility(self.isEffectivelyVisible)
        }
      }
      visibilityObservers.append(token)
    }

    let appNotifications: [Notification.Name] = [
      NSApplication.didHideNotification,
      NSApplication.didUnhideNotification,
    ]
    for name in appNotifications {
      let token = center.addObserver(
        forName: name,
        object: NSApp,
        queue: .main
      ) { [weak self] _ in
        guard let self = self else { return }
        self.reportVisibility(self.isEffectivelyVisible)
      }
      visibilityObservers.append(token)
    }
  }

  private func reportVisibility(_ visible: Bool) {
    if lastReportedVisibility == visible { return }
    lastReportedVisibility = visible
    visibilityChannel?.invokeMethod("visibilityChanged", arguments: visible)
  }

  deinit {
    let center = NotificationCenter.default
    for token in visibilityObservers {
      center.removeObserver(token)
    }
    visibilityObservers.removeAll()
  }
}
