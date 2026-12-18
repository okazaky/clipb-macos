import AppKit
import Carbon.HIToolbox

struct CopyGesture {
  private var first: TimeInterval?
  private static let relevant: NSEvent.ModifierFlags = [.command, .control, .option, .shift, .function]

  mutating func receive(_ type: NSEvent.EventType, key: UInt16, flags: NSEvent.ModifierFlags,
                        repeated: Bool, at time: TimeInterval) -> Bool {
    guard flags.intersection(Self.relevant) == .command else {
      first = nil
      return false
    }
    guard type == .keyDown else { return false }
    guard key == kVK_ANSI_C, !repeated else {
      first = nil
      return false
    }
    if let start = first, (0.025...0.45).contains(time - start) {
      first = nil
      return true
    }
    first = time
    return false
  }
}

@MainActor
final class CopyShortcut {
  private var gesture = CopyGesture()
  private var monitor: Any?
  private var retry: Timer?
  private var action: () -> Void = {}

  func start(_ onOpen: @escaping () -> Void) {
    action = onOpen
    guard !installMonitor() else { return }
    UserDefaults.standard.set("permission", forKey: "clipbShortcutMode")
    // Recheck after the user grants access. Never guess from pasteboard activity.
    retry = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
      MainActor.assumeIsolated {
        if self?.installMonitor() != false { timer.invalidate() }
      }
    }
    retry?.tolerance = 0.5
  }

  private func installMonitor() -> Bool {
    guard CGPreflightListenEventAccess() || AXIsProcessTrusted() else { return false }
    monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
      self?.handle(event)
    }
    guard monitor != nil else { return false }
    gesture = CopyGesture()
    UserDefaults.standard.set("key", forKey: "clipbShortcutMode")
    return true
  }

  private func handle(_ event: NSEvent) {
    if gesture.receive(event.type, key: event.keyCode, flags: event.modifierFlags,
                       repeated: event.type == .keyDown && event.isARepeat, at: event.timestamp) {
      action()
    }
  }
}
