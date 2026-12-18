import AppKit

extension NSApplication {
  var alertWindow: NSWindow? { windows.first { $0.className == "_NSAlertPanel" } }
  var characterPickerWindow: NSWindow? { windows.first { $0.className == "NSPanelViewBridge" } }
  // An open menu, so the panel can tell "the user is choosing something from
  // me" apart from "the user clicked away". AppKit has used more than one
  // class here over the years (NSPopupMenuWindow, NSCarbonMenuWindow), so this
  // matches on the shared suffix rather than one exact name.
  var menuWindow: NSWindow? { windows.first { $0.isVisible && $0.className.hasSuffix("MenuWindow") } }
}
