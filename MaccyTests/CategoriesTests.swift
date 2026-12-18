import Defaults
import SwiftData
import XCTest

@testable import Maccy

@MainActor
class CategoriesTests: XCTestCase {
  private let categories = Categories.shared
  private let history = History.shared
  private let savedSize = Defaults[.size]

  override func setUp() {
    super.setUp()
    categories.deleteAll()
    history.clearAll()
    Defaults[.size] = 10
  }

  override func tearDown() {
    super.tearDown()
    // AppState is a singleton. The selection has to go first: it holds
    // decorators for history items, and the preview renders whatever is
    // selected, so clearing the history under a live selection reads a deleted
    // item and traps inside SwiftData.
    AppState.shared.navigator.selection = Selection()
    AppState.shared.navigator.select(item: nil)
    AppState.shared.queue.clear()
    // Setting this schedules a throttled search 0.2s out. Left behind, it fires
    // during whichever test runs next and rewrites that test's history view and
    // selection, which makes the whole suite depend on execution order.
    AppState.shared.history.searchQuery = ""
    categories.deleteAll()
    history.clearAll()
    Defaults[.size] = savedSize
  }

  // MARK: - Create

  func testCreating() {
    let category = categories.create(name: "Work")

    XCTAssertEqual(category?.name, "Work")
    XCTAssertEqual(categories.all.map(\.name), ["Work"])
  }

  func testCreatingTrimsTheName() {
    let category = categories.create(name: "  Work \n")

    XCTAssertEqual(category?.name, "Work")
  }

  func testCreatingWithABlankNameIsRejected() {
    XCTAssertNil(categories.create(name: "   "))
    XCTAssertEqual(categories.all, [])
  }

  func testCreatingAppendsToTheEnd() {
    categories.create(name: "First")
    categories.create(name: "Second")

    XCTAssertEqual(categories.all.map(\.name), ["First", "Second"])
    XCTAssertEqual(categories.all.map(\.index), [0, 1])
  }

  // MARK: - Rename

  func testRenaming() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))

    categories.rename(category, to: " Personal ")

    XCTAssertEqual(category.name, "Personal")
  }

  func testRenamingToABlankNameIsIgnored() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))

    categories.rename(category, to: "  ")

    XCTAssertEqual(category.name, "Work")
  }

  // MARK: - Delete

  func testDeleting() {
    let first = try! XCTUnwrap(categories.create(name: "First"))
    categories.create(name: "Second")

    categories.delete(first)

    XCTAssertEqual(categories.all.map(\.name), ["Second"])
    XCTAssertEqual(categories.all.map(\.index), [0])
  }

  func testDeletingKeepsItsItemsInHistory() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let item = historyItem("kept")
    history.add(item)
    categories.add(item, to: category)

    categories.delete(category)

    XCTAssertNil(item.category)
    XCTAssertTrue(history.all.contains { $0.item == item })
  }

  // MARK: - Reorder

  func testMovingACategory() {
    categories.create(name: "First")
    categories.create(name: "Second")
    let third = try! XCTUnwrap(categories.create(name: "Third"))

    categories.move(third, to: 0)

    XCTAssertEqual(categories.all.map(\.name), ["Third", "First", "Second"])
    XCTAssertEqual(categories.all.map(\.index), [0, 1, 2])
  }

  // MARK: - Membership

  func testAddingAnItem() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let item = historyItem("one")

    categories.add(item, to: category)

    XCTAssertEqual(item.category, category)
    XCTAssertEqual(categories.items(in: category), [item])
  }

  func testAddingKeepsTheInsertionOrder() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let first = historyItem("one")
    let second = historyItem("two")

    categories.add(first, to: category)
    categories.add(second, to: category)

    XCTAssertEqual(categories.items(in: category), [first, second])
    XCTAssertEqual([first, second].map(\.categoryIndex), [0, 1])
  }

  func testAddingMovesAnItemOutOfItsPreviousCategory() {
    let work = try! XCTUnwrap(categories.create(name: "Work"))
    let personal = try! XCTUnwrap(categories.create(name: "Personal"))
    let item = historyItem("one")
    categories.add(item, to: work)

    categories.add(item, to: personal)

    XCTAssertEqual(categories.items(in: work), [])
    XCTAssertEqual(categories.items(in: personal), [item])
  }

  func testRemovingAnItem() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let first = historyItem("one")
    let second = historyItem("two")
    categories.add(first, to: category)
    categories.add(second, to: category)

    categories.remove(first)

    XCTAssertNil(first.category)
    XCTAssertEqual(categories.items(in: category), [second])
    XCTAssertEqual(second.categoryIndex, 0)
  }

  func testMovingAnItemWithinACategory() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let first = historyItem("one")
    let second = historyItem("two")
    let third = historyItem("three")
    categories.add(first, to: category)
    categories.add(second, to: category)
    categories.add(third, to: category)

    categories.move(third, to: 0)

    XCTAssertEqual(categories.items(in: category), [third, first, second])
  }

  // MARK: - Protection from history trimming

  func testCategorizedItemsAreNotTrimmed() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let saved = historyItem("saved")
    history.add(saved)
    categories.add(saved, to: category)

    for index in 0...Defaults[.size] {
      history.add(historyItem("filler-\(index)"))
    }

    XCTAssertTrue(
      history.all.contains { $0.item == saved },
      "a categorized item was trimmed away"
    )
  }

  func testCategorizedItemsSurviveClearingTheHistory() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let saved = historyItem("saved")
    history.add(saved)
    categories.add(saved, to: category)
    history.add(historyItem("unsaved"))

    history.clear()

    XCTAssertEqual(history.all.map(\.item), [saved])
    XCTAssertEqual(categories.items(in: category), [saved])
  }

  // MARK: - Survival of history de-duplication

  // `History.add` deletes the stored item and copies its attributes onto the new
  // one when the same content is copied again (`History.swift:147-166`). Category
  // membership has to be carried over there like `pin` is, or saving something to
  // a category and then copying it again would silently drop it out.
  func testCategoryMembershipSurvivesCopyingTheSameContentAgain() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let saved = historyItem("duplicated")
    history.add(saved)
    categories.add(saved, to: category)

    let copiedAgain = historyItem("duplicated")
    let merged = history.add(copiedAgain)

    XCTAssertEqual(merged.item.category, category)
    XCTAssertEqual(categories.items(in: category), [merged.item])
  }

  // "Clear all" is explicit and destructive, so it takes categorized items with
  // it the way it already takes pinned ones. What it must not do is leave the
  // category holding rows that are gone from the store: anything that reads
  // them afterwards - the settings pane, the toolbar menu - would trap.
  func testClearingAllHistoryEmptiesCategoriesInsteadOfLeavingDeadItems() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let item = historyItem("address")
    history.add(item)
    categories.add(item, to: category)

    history.clearAll()

    let remaining = categories.items(in: category)
    XCTAssertEqual(remaining.count, 0, "the category still lists \(remaining.count) deleted item(s)")
    XCTAssertEqual(remaining.map(\.text), [], "reading the leftovers must not trap")
    // Not just the relationship: the batch delete is refused outright while an
    // item still points at a category, and `try?` used to swallow that, so the
    // history looked empty and came back at the next launch.
    let stored = try! Storage.shared.context.fetch(FetchDescriptor<HistoryItem>())
    XCTAssertEqual(stored.count, 0, "\(stored.count) item(s) are still on disk")
  }

  // `History.delete` removes a categorized item permanently, and nothing renumbers
  // the category afterwards. The next item saved must not land on an index that is
  // already taken, or the two swap places unpredictably.
  func testSavingAfterAnItemWasDeletedFromTheHistoryKeepsDistinctPositions() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let items = ["a", "b", "c"].map { value -> HistoryItem in
      let item = historyItem(value)
      history.add(item)
      categories.add(item, to: category)
      return item
    }
    let middle = try! XCTUnwrap(history.all.first { $0.item == items[1] })
    history.delete(middle)

    let added = historyItem("d")
    history.add(added)
    categories.add(added, to: category)

    let positions = categories.items(in: category).map(\.categoryIndex)
    XCTAssertEqual(Set(positions).count, positions.count, "duplicate positions: \(positions)")
    XCTAssertEqual(categories.items(in: category).map(\.text), ["a", "c", "d"])
  }

  // Removing the middle item has to close the gap, not renumber the survivors
  // around a stale relationship array.
  func testRemovingAnItemRenumbersTheSurvivorsFromZero() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let items = ["a", "b", "c"].map { value -> HistoryItem in
      let item = historyItem(value)
      history.add(item)
      categories.add(item, to: category)
      return item
    }

    categories.remove(items[1])

    XCTAssertEqual(categories.items(in: category).map(\.categoryIndex), [0, 1])
    XCTAssertEqual(categories.items(in: category).map(\.text), ["a", "c"])
  }

  // MARK: - Queue

  // AC-F3-6. The queue takes detached snapshots, so what it holds has to be the
  // category's items in their stored order and has to stay intact afterwards.
  func testEnqueueingACategoryFillsTheQueueInStoredOrder() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let items = ["name", "address", "phone"].map { value -> HistoryItem in
      let item = historyItem(value)
      history.add(item)
      categories.add(item, to: category)
      return item
    }
    categories.move(items[2], to: 0)

    AppState.shared.enqueue(category)

    XCTAssertTrue(AppState.shared.queue.isActive)
    XCTAssertEqual(AppState.shared.queue.items.map(\.text), ["phone", "name", "address"])
  }

  func testEnqueueingAnEmptyCategoryDoesNothing() {
    let category = try! XCTUnwrap(categories.create(name: "Empty"))

    AppState.shared.history.searchQuery = "add"

    AppState.shared.enqueue(category)

    XCTAssertFalse(AppState.shared.queue.isActive)
    XCTAssertTrue(AppState.shared.queue.isEmpty)
    // Nothing happened, so nothing the user was in the middle of may be thrown
    // away either.
    XCTAssertEqual(AppState.shared.history.searchQuery, "add")
  }

  // Deleting the category hands its items back to the history, where the size
  // limit can eventually remove them. Anything already queued must not go with
  // them, or a queue built from a category would empty itself halfway through.
  func testQueuedItemsSurviveDeletingTheCategoryTheyCameFrom() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let item = historyItem("address")
    history.add(item)
    categories.add(item, to: category)
    AppState.shared.enqueue(category)

    categories.delete(category)

    XCTAssertEqual(AppState.shared.queue.items.map(\.text), ["address"])
  }

  // The category overload has to snapshot like the decorator one does. Deleting
  // the category alone does not prove it: `nullify` leaves the item itself alive,
  // so a queue holding the original would still read fine. Copying the same text
  // again does prove it - `History.add` moves the contents off the stored item
  // onto the new copy and deletes the old one.
  func testQueuedCategoryItemsAreDetachedFromTheStoredItem() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let item = historyItem("address")
    history.add(item)
    categories.add(item, to: category)
    AppState.shared.enqueue(category)

    history.add(historyItem("address"))

    XCTAssertEqual(AppState.shared.queue.items.map(\.text), ["address"])
  }

  // AC-F2-6/AC-F3-6: only part of a category goes to the queue, and it arrives in
  // the order the category stores, not the order the rows were picked.
  func testEnqueueingPartOfACategoryKeepsTheStoredOrder() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let items = ["first", "second", "third"].map { historyItem($0) }
    items.forEach { history.add($0) }
    categories.add(items, to: category)

    // A `Set`, exactly as the settings pane holds its selection. Sorting it here
    // would test the test rather than the code.
    let selection: Set<HistoryItem> = [items[2], items[0]]
    AppState.shared.enqueue(items: categories.ordered(selection, in: category))

    XCTAssertEqual(AppState.shared.queue.items.map(\.text), ["first", "third"])
  }

  // Re-copying a categorized item must not cost an unrelated item its place: the
  // copy inherits the category, so it never takes a slot in the trimmed budget.
  func testRecopyingACategorizedItemDoesNotTrimTheHistory() {
    Defaults[.size] = 3
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let saved = historyItem("address")
    history.add(saved)
    categories.add(saved, to: category)
    let plain = ["one", "two", "three"].map { historyItem($0) }
    plain.forEach { history.add($0) }
    let before = history.all.map(\.text)

    history.add(historyItem("address"))

    XCTAssertEqual(history.all.filter { !$0.isCategorized }.map(\.text),
                   before.filter { $0 != "address" })
  }

  // Same shape as the categorized case: a pinned copy is outside the size budget,
  // so re-copying it must not buy its slot at another item's expense.
  func testRecopyingAPinnedItemDoesNotTrimTheHistory() {
    Defaults[.size] = 3
    let pinned = historyItem("address")
    let decorator = history.add(pinned)
    history.togglePin(decorator)
    let plain = ["one", "two", "three"].map { historyItem($0) }
    plain.forEach { history.add($0) }
    let before = history.all.map(\.text)

    history.add(historyItem("address"))

    XCTAssertEqual(history.all.filter { $0.isUnpinned }.map(\.text),
                   before.filter { $0 != "address" })
  }

  // `Set` iteration order is not the user's order. The pane holds its selection
  // as a set, so this is the only thing standing between an arranged category and
  // an arbitrary paste order.
  //
  // Six items, arranged into an order that is neither the order they were created
  // in nor its reverse: an implementation that hands back `Array(selection)` has to
  // land on one particular permutation out of 720 to slip through, and one that
  // returns them in insertion order fails outright.
  func testOrderingASelectionFollowsTheStoredOrderNotTheSet() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let items = ["a", "b", "c", "d", "e", "f"].map { historyItem($0) }
    items.forEach { history.add($0) }
    categories.add(items, to: category)

    let arranged = [items[2], items[5], items[0], items[4], items[1], items[3]]
    categories.reorderItems(arranged, in: category)

    let selection = Set(items)

    XCTAssertEqual(
      categories.ordered(selection, in: category).map(\.text),
      ["c", "f", "a", "e", "b", "d"]
    )
  }

  // A build before the numbering was fixed could store two items at the same
  // position. Loading has to repair that, or the order drifts between launches.
  func testLoadingRepairsDuplicatePositions() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let items = ["a", "b", "c"].map { historyItem($0) }
    items.forEach { history.add($0) }
    categories.add(items, to: category)
    items.forEach { $0.categoryIndex = 0 }

    try! categories.load()

    XCTAssertEqual(categories.items(in: category).map(\.categoryIndex), [0, 1, 2])
  }

  // A drag in the settings pane can carry every selected row, and applying only
  // the first one would leave the arrangement half done.
  func testReorderingSeveralItemsAtOnce() {
    let category = try! XCTUnwrap(categories.create(name: "Forms"))
    let items = ["a", "b", "c", "d"].map { historyItem($0) }
    items.forEach { history.add($0) }
    categories.add(items, to: category)

    var ordered = categories.items(in: category)
    ordered.move(fromOffsets: IndexSet([2, 3]), toOffset: 0)
    categories.reorderItems(ordered, in: category)

    XCTAssertEqual(categories.items(in: category).map(\.text), ["c", "d", "a", "b"])
  }

  func testReorderingSeveralCategoriesAtOnce() {
    let created = ["one", "two", "three", "four"].map { categories.create(name: $0)! }

    var ordered = categories.all
    ordered.move(fromOffsets: IndexSet([2, 3]), toOffset: 0)
    categories.reorder(ordered)

    XCTAssertEqual(categories.all.map(\.name), ["three", "four", "one", "two"])
    XCTAssertEqual(categories.all.map(\.index), [0, 1, 2, 3])
    XCTAssertEqual(created.count, 4)
  }

  // The whole-order APIs take the arrangement on trust, so they refuse anything
  // that is not a permutation of what is actually stored.
  func testReorderingRefusesAListThatIsNotAPermutation() {
    let created = ["one", "two"].map { categories.create(name: $0)! }

    categories.reorder([created[0]])

    XCTAssertEqual(categories.all.map(\.name), ["one", "two"])
  }

  // AC-F3-1 from the panel's side: what the user has highlighted is what gets
  // saved, in the order the panel shows it.
  func testSavingThePanelSelectionToACategory() {
    let category = try! XCTUnwrap(categories.create(name: "Work"))
    let decorators = ["first", "second"].map { history.add(historyItem($0)) }
    AppState.shared.navigator.selection = Selection(items: decorators)

    AppState.shared.saveSelection(to: category)

    XCTAssertEqual(categories.items(in: category).map(\.text), ["first", "second"])
    // Leaving the multi-selection live would make the next Return enqueue the
    // same items, which is not what the user asked for.
    XCTAssertFalse(AppState.shared.navigator.isMultiSelectInProgress)
  }

  // MARK: - Helpers

  private func historyItem(_ value: String) -> HistoryItem {
    let content = HistoryItemContent(
      type: NSPasteboard.PasteboardType.string.rawValue,
      value: value.data(using: .utf8)!
    )
    let item = HistoryItem()
    Storage.shared.context.insert(item)
    item.contents = [content]
    return item
  }
}
