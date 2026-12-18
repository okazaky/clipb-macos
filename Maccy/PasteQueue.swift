import Foundation
import Defaults

/// The queue behind F2 "queue paste": while the mode is on, everything the user
/// copies is appended here, and a dedicated hotkey pastes the items one at a time.
///
/// This differs from `PasteStack`, which is a one-shot stack built from a panel
/// selection and consumed by riding along with the user\'s own Cmd+V.
///
/// Items are always appended at the end. `Defaults[.pasteQueueOrder]` decides
/// which end is consumed, so switching the order mid-queue changes what comes
/// next without reordering anything that is already stored.
///
/// The queue stores its own detached `HistoryItem` snapshot of each entry\'s
/// contents, taken at append time, instead of holding onto the live
/// `HistoryItemDecorator`. `History.add()` mutates the objects behind an existing
/// decorator when the same content is copied again — `transferContents` moves the
/// underlying `HistoryItemContent` objects onto the new item and empties the old
/// one\'s `contents` — so reading through a live reference at consumption time can
/// silently paste nothing. See `testQueuedContentSurvivesADuplicateCopyBeforeConsumption`.
@Observable
class PasteQueue {
  private(set) var items: [HistoryItem] = []
  private(set) var isActive: Bool = false

  var count: Int { items.count }
  var isEmpty: Bool { items.isEmpty }

  /// The item the next paste would use, without consuming it.
  var next: HistoryItem? {
    switch Defaults[.pasteQueueOrder] {
    case .fifo:
      return items.first
    case .lifo:
      return items.last
    }
  }

  func start() {
    isActive = true
  }

  /// Turns the mode off but keeps the items, so the user can resume where they left off.
  func stop() {
    isActive = false
  }

  func append(_ item: HistoryItemDecorator) {
    guard isActive else { return }
    items.append(Self.snapshot(of: item.item))
  }

  func append(contentsOf newItems: [HistoryItemDecorator]) {
    append(contentsOf: newItems.map(\.item))
  }

  /// Appends items that are not on screen as decorators, which is how a whole
  /// category goes into the queue (requirement F3).
  func append(contentsOf newItems: [HistoryItem]) {
    guard isActive else { return }
    items.append(contentsOf: newItems.map { Self.snapshot(of: $0) })
  }

  /// Appends a copy only when it came from another application.
  ///
  /// Pasting from the queue writes the item back to the pasteboard, and the
  /// clipboard poller reports that write as a new copy. Appending it again would
  /// make the queue refill itself for as long as the mode is on.
  ///
  /// `isExternal` has to be decided from the pasteboard by the caller. Asking the
  /// stored item does not work: `History.add` replaces the contents of a copy that
  /// already exists in the history, and clipb\'s own marker is in the contents that
  /// get discarded (pinned by `testTheOwnWriteMarkerIsLostWhenHistoryDeduplicates`).
  func appendIfExternal(_ item: HistoryItemDecorator, isExternal: Bool) {
    guard isExternal else { return }
    append(item)
  }

  /// Removes and returns a detached snapshot of the item to paste, safe to hand
  /// straight to `Clipboard.copy` regardless of what happens to the original
  /// history entry afterwards.
  func advance() -> HistoryItem? {
    guard isActive else { return nil }
    let item = removeNext()
    endIfDrained()
    return item
  }

  /// Drops the next item without pasting it.
  func skip() {
    guard isActive else { return }
    _ = removeNext()
    endIfDrained()
  }

  /// Empties the queue and leaves the mode.
  func clear() {
    items.removeAll()
    isActive = false
  }

  private static func snapshot(of item: HistoryItem) -> HistoryItem {
    let contents = item.contents.map { HistoryItemContent(type: $0.type, value: $0.value) }
    let snapshot = HistoryItem(contents: contents)
    snapshot.application = item.application
    snapshot.title = item.title
    return snapshot
  }

  private func removeNext() -> HistoryItem? {
    guard !items.isEmpty else { return nil }

    switch Defaults[.pasteQueueOrder] {
    case .fifo:
      return items.removeFirst()
    case .lifo:
      return items.removeLast()
    }
  }

  private func endIfDrained() {
    guard items.isEmpty, Defaults[.pasteQueueEndWhenEmpty] else { return }
    isActive = false
  }
}
