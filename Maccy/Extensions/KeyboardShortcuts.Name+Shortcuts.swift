import KeyboardShortcuts

extension KeyboardShortcuts.Name {
  // The standard shortcut remains available without Input Monitoring.
  static let popup = Self("popup", default: Shortcut(.v, modifiers: [.command, .shift]))
  static let pin = Self("pin", default: Shortcut(.p, modifiers: [.option]))
  static let delete = Self("delete", default: Shortcut(.delete, modifiers: [.option]))
  static let togglePreview = Self("togglePreview", default: Shortcut(.space, modifiers: [.control]))
  static let toggleQueue = Self("toggleQueue", default: Shortcut(.c, modifiers: [.control, .command]))
  static let queuePasteNext = Self(
    "queuePasteNext", default: Shortcut(.v, modifiers: [.control, .command])
  )
  static let queueSkipNext = Self(
    "queueSkipNext", default: Shortcut(.s, modifiers: [.control, .command])
  )
  static let queueClear = Self(
    "queueClear", default: Shortcut(.k, modifiers: [.control, .command])
  )
}
