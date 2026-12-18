import AppKit
import Defaults
import Foundation
import Settings
import SwiftUI

@Observable
class AppState: Sendable {
  static let shared = AppState(history: History.shared, footer: Footer())

  // Upstream turned this off in f6a7f77 ("Effectively disable paste stack feature"),
  // which also switched off the selection UI it depends on. Requirement F2 needs
  // that UI back, so it is on here and a confirmed multi-selection goes to the
  // queue instead of the upstream paste stack.
  let multiSelectionEnabled = true

  var appDelegate: AppDelegate?
  var popup: Popup
  var history: History
  var footer: Footer
  var navigator: NavigationManager
  var preview: SlideoutController
  var queue = PasteQueue()

  var searchVisible: Bool {
    if !Defaults[.showSearch] { return false }
    switch Defaults[.searchVisibility] {
    case .always: return true
    case .duringSearch: return !history.searchQuery.isEmpty
    }
  }

  var menuIconText: String {
    // While queue mode is on the icon shows how many items are still waiting,
    // which is the only place that count is visible without opening the panel.
    if queue.isActive {
      return String(queue.count)
    }

    guard Defaults[.showRecentCopyInMenuBar] else { return "" }

    var title = history.unpinnedItems.first?.text.shortened(to: 100)
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    title.unicodeScalars.removeAll(where: CharacterSet.newlines.contains)
    return title.shortened(to: 20)
  }

  private let about = About()
  private var settingsWindowController: SettingsWindowController?

  init(history: History, footer: Footer) {
    self.history = history
    self.footer = footer
    popup = Popup()
    navigator = NavigationManager(history: history, footer: footer)
    preview = SlideoutController(
      onContentResize: { contentWidth in
        Defaults[.windowSize].width = contentWidth
      },
      onSlideoutResize: { previewWidth in
        Defaults[.previewWidth] = previewWidth
      })
    preview.contentWidth = Defaults[.windowSize].width
    preview.slideoutWidth = Defaults[.previewWidth]
  }

  @MainActor
  func select(flags modifierFlags: NSEvent.ModifierFlags) {
    if !navigator.selection.isEmpty {
      if navigator.isMultiSelectInProgress {
        navigator.isManualMultiSelect = false
        enqueue(navigator.selection)
      } else {
        history.select(navigator.selection.first, flags: modifierFlags)
      }
    } else if let item = footer.selectedItem {
      // TODO: Use item.suppressConfirmation, but it's not updated!
      if item.confirmation != nil, Defaults[.suppressClearAlert] == false {
        item.showConfirmation = true
      } else {
        item.action()
      }
    } else {
      Clipboard.shared.copyInMaccy(history.searchQuery)
      history.searchQuery = ""
    }
  }

  @MainActor
  func togglePin() {
    withTransaction(Transaction()) {
      navigator.selection.forEach { _, item in
        history.togglePin(item)
      }
    }
  }

  /// Puts everything the user selected in the panel into the queue, starting the
  /// mode if it was off, so a selection made before turning the mode on still works.
  @MainActor
  func enqueue(_ selection: Selection<HistoryItemDecorator>) {
    guard !selection.isEmpty else { return }

    if !queue.isActive {
      Accessibility.check()
      queue.start()
    }
    queue.append(contentsOf: selection.items)

    popup.close()
    history.searchQuery = ""

    // Without this the multi-selection stays live: the panel would reopen with
    // the same items still selected, so confirming again would enqueue them a
    // second time, and hover-based selection would stay suppressed.
    navigator.highlightFirst()
  }

  /// Saves the panel selection into a category (requirement F3, AC-F3-1).
  @MainActor
  func saveSelection(to category: HistoryCategory) {
    guard !navigator.selection.isEmpty else { return }

    Categories.shared.add(navigator.selection.items.map(\.item), to: category)

    // Same reason as `enqueue(_ selection:)`: leaving the multi-selection live
    // means the next Return would enqueue the same items, which is not what the
    // user asked for.
    popup.close()
    navigator.highlightFirst()
  }

  /// Pastes one item straight out of a category, without it having to be in the
  /// visible history (AC-F3-5).
  ///
  /// Mirrors `History.select`: the item always goes to the clipboard, and Cmd+V
  /// is only synthesized when the user asked for paste-by-default.
  @MainActor
  func paste(_ item: HistoryItem) {
    popup.close()
    Clipboard.shared.copy(item, removeFormatting: Defaults[.removeFormattingByDefault])
    if Defaults[.pasteByDefault] {
      Clipboard.shared.paste()
    }
    history.searchQuery = ""
  }

  /// Puts a whole category into the queue in its stored order (AC-F3-6), starting
  /// the mode if it was off, the same way a panel selection does.
  @MainActor
  func enqueue(_ category: HistoryCategory) {
    let items = Categories.shared.items(in: category)
    guard !items.isEmpty else { return }

    enqueue(items: items)

    // Unlike `enqueue(_ selection:)` this leaves the panel selection alone:
    // nothing was multi-selected to confirm, so there is nothing to reset.
    popup.close()
    history.searchQuery = ""
  }

  /// Puts specific items into the queue, which is how part of a category is sent
  /// rather than all of it (AC-F2-6, AC-F3-6).
  ///
  /// Unlike the two callers above this touches neither the panel nor the search
  /// field: it is driven from the settings window, where there is no panel open.
  @MainActor
  func enqueue(items: [HistoryItem]) {
    guard !items.isEmpty else { return }

    if !queue.isActive {
      Accessibility.check()
      queue.start()
    }
    queue.append(contentsOf: items)
  }

  @MainActor
  func toggleQueue() {
    if queue.isActive {
      queue.stop()
    } else {
      Accessibility.check()
      queue.start()
    }
  }

  /// Puts the next queued item on the clipboard and sends Cmd+V to the focused app.
  ///
  /// The item is deliberately left on the clipboard afterwards (decision D7), so a
  /// manual Cmd+V right after repeats the same paste instead of pasting something
  /// the user cannot see.
  @MainActor
  func pasteNextFromQueue() {
    // Without the accessibility permission the synthesized Cmd+V never reaches the
    // focused app. Taking the item off the queue first would drop it with nothing
    // pasted and no way to get it back.
    guard Accessibility.allowed else {
      Accessibility.check()
      return
    }

    // The synthesized Cmd+V goes to whoever has keyboard focus, and the hotkey is
    // global, so it fires while one of our own windows holds it. Two can:
    // the settings window, which makes the app active, and the history panel,
    // which does not (it is a `.nonactivatingPanel`) but still takes key status
    // and receives typing. Pasting into either types the item into one of our own
    // fields and burns it for nothing.
    guard !NSApp.isActive, appDelegate?.panel.isPresented != true else { return }

    guard let item = queue.advance() else { return }

    Clipboard.shared.copy(item, removeFormatting: Defaults[.removeFormattingByDefault])
    Clipboard.shared.paste()
  }

  @MainActor
  func skipNextInQueue() {
    queue.skip()
  }

  @MainActor
  func clearQueue() {
    queue.clear()
  }

  @MainActor
  func removePasteStack() {
    history.interruptPasteStack()
    navigator.highlightFirst()
  }

  @MainActor
  func deleteSelection() {
    guard let leadItem = navigator.leadHistoryItem else { return }
    let nextUnselectedItem = history.visibleItems.nearest(to: leadItem) { !$0.isSelected }

    withTransaction(Transaction()) {
      navigator.selection.forEach { _, item in
        history.delete(item)
      }
      navigator.select(item: nextUnselectedItem)
    }
  }

  func openAbout() {
    about.openAbout(nil)
  }

  @MainActor
  func openPreferences() { // swiftlint:disable:this function_body_length
    if settingsWindowController == nil {
      let generalTitle = NSLocalizedString("Title", tableName: "GeneralSettings", comment: "")
      let storageTitle = NSLocalizedString("Title", tableName: "StorageSettings", comment: "")
      let appearanceTitle = NSLocalizedString("Title", tableName: "AppearanceSettings", comment: "")
      let pinsTitle = NSLocalizedString("Title", tableName: "PinsSettings", comment: "")
      let categoriesTitle = NSLocalizedString("categories_settings_title", comment: "")
      let ignoreTitle = NSLocalizedString("Title", tableName: "IgnoreSettings", comment: "")
      let advancedTitle = NSLocalizedString("Title", tableName: "AdvancedSettings", comment: "")
      let toolbarTitles = [
        generalTitle, storageTitle, appearanceTitle, pinsTitle, categoriesTitle, ignoreTitle, advancedTitle
      ]
      let titleAttributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: NSFont.systemFontSize)]
      let titleWidth = toolbarTitles.reduce(CGFloat.zero) {
        $0 + ($1 as NSString).size(withAttributes: titleAttributes).width
      }
      let toolbarItemSpacing: CGFloat = 24
      let toolbarEdgeSpacing: CGFloat = 40
      let toolbarWidth = titleWidth + CGFloat(toolbarTitles.count) * toolbarItemSpacing + toolbarEdgeSpacing
      let minimumWidth = max(500, ceil(toolbarWidth))
      settingsWindowController = SettingsWindowController(
        panes: [
          Settings.Pane(
            identifier: Settings.PaneIdentifier.general,
            title: generalTitle,
            toolbarIcon: NSImage.gearshape!
          ) {
            GeneralSettingsPane()
              .frame(minWidth: minimumWidth)
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.storage,
            title: storageTitle,
            toolbarIcon: NSImage.externaldrive!
          ) {
            StorageSettingsPane()
              .frame(minWidth: minimumWidth)
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.appearance,
            title: appearanceTitle,
            toolbarIcon: NSImage.paintpalette!
          ) {
            AppearanceSettingsPane()
              .frame(minWidth: minimumWidth)
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.pins,
            title: pinsTitle,
            toolbarIcon: NSImage.pincircle!
          ) {
            PinsSettingsPane()
              .environment(self)
              .modelContainer(Storage.shared.container)
              .frame(minWidth: minimumWidth)
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.categories,
            title: categoriesTitle,
            toolbarIcon: NSImage.folder!
          ) {
            CategoriesSettingsPane()
              .modelContainer(Storage.shared.container)
              .frame(minWidth: minimumWidth)
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.ignore,
            title: ignoreTitle,
            toolbarIcon: NSImage.nosign!
          ) {
            IgnoreSettingsPane()
              .frame(minWidth: minimumWidth)
          },
          Settings.Pane(
            identifier: Settings.PaneIdentifier.advanced,
            title: advancedTitle,
            toolbarIcon: NSImage.gearshape2!
          ) {
            AdvancedSettingsPane()
              .frame(minWidth: minimumWidth)
          }
        ]
      )
    }
    settingsWindowController?.show()
    settingsWindowController?.window?.orderFrontRegardless()
  }

  /// Opens Settings on the categories pane, which is the only place a category
  /// can be created.
  @MainActor
  func openCategoriesPreferences() {
    openPreferences()
    settingsWindowController?.show(pane: .categories)
  }

  func quit() {
    NSApp.terminate(self)
  }
}
