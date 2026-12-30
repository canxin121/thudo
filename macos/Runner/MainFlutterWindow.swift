import Cocoa
import FlutterMacOS
import IOKit

class MainFlutterWindow: NSWindow {
  private var visibilityChannel: FlutterMethodChannel?
  private var deviceIdentityChannel: FlutterMethodChannel?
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

    // Provide macOS IOPlatformUUID directly via IOKit without touching the
    // legacy Login Keychain (avoiding per-reinstall Keychain password prompts
    // under ad-hoc code signing while keeping the exact same hardware UUID).
    let deviceChannel = FlutterMethodChannel(
      name: "thudo/macos_device_identity",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    deviceChannel.setMethodCallHandler { call, result in
      if call.method == "getHardwareUuid" {
        result(Self.readMacHardwareUuid())
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    self.deviceIdentityChannel = deviceChannel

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

  private static func readMacHardwareUuid() -> String? {
    let matchingDict = IOServiceMatching("IOPlatformExpertDevice")
    let mainPort: mach_port_t
    if #available(macOS 12.0, *) {
      mainPort = kIOMainPortDefault
    } else {
      mainPort = kIOMasterPortDefault
    }
    let platformExpert = IOServiceGetMatchingService(mainPort, matchingDict)
    guard platformExpert != 0 else { return nil }
    defer { IOObjectRelease(platformExpert) }
    guard let raw = IORegistryEntryCreateCFProperty(
      platformExpert,
      kIOPlatformUUIDKey as CFString,
      kCFAllocatorDefault,
      0
    )?.takeRetainedValue() as? String else {
      return nil
    }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  deinit {
    let center = NotificationCenter.default
    for token in visibilityObservers {
      center.removeObserver(token)
    }
    visibilityObservers.removeAll()
  }
}
