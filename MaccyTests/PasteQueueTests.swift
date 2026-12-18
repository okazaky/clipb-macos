import Defaults
import XCTest

@testable import Maccy

class PasteQueueTests: XCTestCase {
  let savedOrder = Defaults[.pasteQueueOrder]
  let savedEndWhenEmpty = Defaults[.pasteQueueEndWhenEmpty]

  override func tearDown() {
    super.tearDown()
    Defaults[.pasteQueueOrder] = savedOrder
    Defaults[.pasteQueueEndWhenEmpty] = savedEndWhenEmpty
  }

  @MainActor
  func testStartsEmptyAndInactive() {
    let queue = PasteQueue()

    XCTAssertFalse(queue.isActive)
    XCTAssertTrue(queue.isEmpty)
    XCTAssertEqual(queue.count, 0)
    XCTAssertNil(queue.next)
  }

  @MainActor
  func testAppendGrowsTheQueue() {
    let queue = PasteQueue()
    queue.start()

    queue.append(decorator("first"))
    queue.append(decorator("second"))

    XCTAssertEqual(queue.count, 2)
    XCTAssertFalse(queue.isEmpty)
  }

  @MainActor
  func testAppendContentsOfKeepsGivenOrder() {
    let queue = PasteQueue()
    queue.start()

    queue.append(contentsOf: [decorator("a"), decorator("b"), decorator("c")])

    XCTAssertEqual(queue.items.map(\.title), ["a", "b", "c"])
  }

  @MainActor
  func testFIFOIsTheDefaultOrder() {
    XCTAssertEqual(Defaults[.pasteQueueOrder], .fifo)
  }

  @MainActor
  func testFIFOConsumesInCopyOrder() {
    Defaults[.pasteQueueOrder] = .fifo
    let queue = PasteQueue()
    queue.start()
    queue.append(contentsOf: [decorator("a"), decorator("b"), decorator("c")])

    XCTAssertEqual(queue.next?.title, "a")
    XCTAssertEqual(queue.advance()?.title, "a")
    XCTAssertEqual(queue.advance()?.title, "b")
    XCTAssertEqual(queue.advance()?.title, "c")
    XCTAssertNil(queue.advance())
  }

  @MainActor
  func testLIFOConsumesInReverseOrder() {
    Defaults[.pasteQueueOrder] = .lifo
    let queue = PasteQueue()
    queue.start()
    queue.append(contentsOf: [decorator("a"), decorator("b"), decorator("c")])

    XCTAssertEqual(queue.next?.title, "c")
    XCTAssertEqual(queue.advance()?.title, "c")
    XCTAssertEqual(queue.advance()?.title, "b")
    XCTAssertEqual(queue.advance()?.title, "a")
  }

  @MainActor
  func testSwitchingOrderChangesTheRemainingConsumption() {
    Defaults[.pasteQueueOrder] = .fifo
    let queue = PasteQueue()
    queue.start()
    queue.append(contentsOf: [decorator("a"), decorator("b"), decorator("c")])

    XCTAssertEqual(queue.advance()?.title, "a")

    Defaults[.pasteQueueOrder] = .lifo

    XCTAssertEqual(queue.advance()?.title, "c")
    XCTAssertEqual(queue.advance()?.title, "b")
  }

  @MainActor
  func testSkipDropsTheNextItemWithoutReturningIt() {
    Defaults[.pasteQueueOrder] = .fifo
    let queue = PasteQueue()
    queue.start()
    queue.append(contentsOf: [decorator("a"), decorator("b")])

    queue.skip()

    XCTAssertEqual(queue.count, 1)
    XCTAssertEqual(queue.advance()?.title, "b")
  }

  @MainActor
  func testSkipFollowsTheConfiguredOrder() {
    Defaults[.pasteQueueOrder] = .lifo
    let queue = PasteQueue()
    queue.start()
    queue.append(contentsOf: [decorator("a"), decorator("b")])

    queue.skip()

    XCTAssertEqual(queue.items.map(\.title), ["a"])
  }

  @MainActor
  func testSkipOnEmptyQueueDoesNothing() {
    let queue = PasteQueue()
    queue.start()

    queue.skip()

    XCTAssertTrue(queue.isEmpty)
  }

  @MainActor
  func testClearEmptiesTheQueueAndEndsTheMode() {
    let queue = PasteQueue()
    queue.start()
    queue.append(contentsOf: [decorator("a"), decorator("b")])

    queue.clear()

    XCTAssertTrue(queue.isEmpty)
    XCTAssertEqual(queue.count, 0)
    XCTAssertFalse(queue.isActive)
  }

  @MainActor
  func testModeEndsWhenTheLastItemIsConsumed() {
    Defaults[.pasteQueueEndWhenEmpty] = true
    let queue = PasteQueue()
    queue.start()
    queue.append(decorator("only"))

    XCTAssertTrue(queue.isActive)

    _ = queue.advance()

    XCTAssertTrue(queue.isEmpty)
    XCTAssertFalse(queue.isActive)
  }

  @MainActor
  func testModeStaysOnWhenTheSettingIsDisabled() {
    Defaults[.pasteQueueEndWhenEmpty] = false
    let queue = PasteQueue()
    queue.start()
    queue.append(decorator("only"))

    _ = queue.advance()

    XCTAssertTrue(queue.isEmpty)
    XCTAssertTrue(queue.isActive)
  }

  @MainActor
  func testModeEndsWhenTheLastItemIsSkipped() {
    Defaults[.pasteQueueEndWhenEmpty] = true
    let queue = PasteQueue()
    queue.start()
    queue.append(decorator("only"))

    queue.skip()

    XCTAssertFalse(queue.isActive)
  }

  @MainActor
  func testStoppingKeepsTheItemsSoTheModeCanBeResumed() {
    let queue = PasteQueue()
    queue.start()
    queue.append(contentsOf: [decorator("a"), decorator("b")])

    queue.stop()

    XCTAssertFalse(queue.isActive)
    XCTAssertEqual(queue.count, 2)
  }

  @MainActor
  func testAppendIsIgnoredWhileTheModeIsOff() {
    let queue = PasteQueue()

    queue.append(decorator("a"))

    XCTAssertTrue(queue.isEmpty)
  }

  @MainActor
  func testAdvanceReturnsNilWhileTheModeIsOff() {
    let queue = PasteQueue()
    queue.start()
    queue.append(decorator("a"))
    queue.stop()

    XCTAssertNil(queue.advance())
    XCTAssertEqual(queue.count, 1)
  }

  @MainActor
  func testExternalCopiesAreAppended() {
    let queue = PasteQueue()
    queue.start()

    queue.appendIfExternal(decorator("typed by hand"), isExternal: true)

    XCTAssertEqual(queue.count, 1)
  }

  /// AC-F2-11: a queued paste writes the item back to the pasteboard, which the
  /// clipboard poller then sees as a new copy. Re-appending it would make the
  /// queue refill itself forever.
  @MainActor
  func testOwnWritesAreNotAppended() {
    let queue = PasteQueue()
    queue.start()

    queue.appendIfExternal(decorator("pasted by the queue"), isExternal: false)

    XCTAssertTrue(queue.isEmpty)
  }

  /// The marker clipb puts on its own writes does not survive History.add():
  /// when the pasted item is already in history, transferContents() replaces the
  /// new item\'s contents with the stored ones, and the marker is in those
  /// discarded contents. Provenance therefore has to come from the pasteboard,
  /// not from the stored item.
  @MainActor
  func testTheOwnWriteMarkerIsLostWhenHistoryDeduplicates() {
    let first = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "duplicate me".data(using: .utf8)
      )
    ])
    Storage.shared.context.insert(first)
    first.title = first.generateTitle()
    History.shared.add(first)

    let writtenBack = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "duplicate me".data(using: .utf8)
      ),
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.fromMaccy.rawValue,
        value: "".data(using: .utf8)
      ),
    ])
    Storage.shared.context.insert(writtenBack)
    writtenBack.title = writtenBack.generateTitle()
    let decorator = History.shared.add(writtenBack)

    XCTAssertFalse(
      decorator.item.fromMaccy,
      "If this ever becomes true, the marker survives and PasteQueue could rely on it"
    )
  }

  /// HIGH (codex review, m2.diff): the queue used to hold a live reference to the
  /// HistoryItemDecorator. If the same content is copied again before the queued
  /// item is consumed, History.add() detects the duplicate and calls
  /// transferContents(), which moves the underlying HistoryItemContent objects to
  /// the new item and empties the old one's `contents` array. A queue that reads
  /// through the live decorator would then paste nothing. The queue must snapshot
  /// the payload at append time instead.
  @MainActor
  func testQueuedContentSurvivesADuplicateCopyBeforeConsumption() {
    let queue = PasteQueue()
    queue.start()

    let original = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "keep me".data(using: .utf8)
      )
    ])
    Storage.shared.context.insert(original)
    original.title = original.generateTitle()
    let firstDecorator = History.shared.add(original)
    queue.appendIfExternal(firstDecorator, isExternal: true)

    let duplicate = HistoryItem(contents: [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: "keep me".data(using: .utf8)
      )
    ])
    Storage.shared.context.insert(duplicate)
    duplicate.title = duplicate.generateTitle()
    History.shared.add(duplicate)

    XCTAssertTrue(
      original.contents.isEmpty,
      "sanity check: History.add's transferContents should have emptied the original"
    )

    let paste = queue.advance()

    XCTAssertEqual(paste?.text, "keep me")
  }

  // MARK: - Helpers

  @MainActor
  private func decorator(_ title: String) -> HistoryItemDecorator {
    let contents = [
      HistoryItemContent(
        type: NSPasteboard.PasteboardType.string.rawValue,
        value: title.data(using: .utf8)
      )
    ]
    let item = HistoryItem()
    Storage.shared.context.insert(item)
    item.contents = contents
    item.title = item.generateTitle()

    return HistoryItemDecorator(item)
  }
}
