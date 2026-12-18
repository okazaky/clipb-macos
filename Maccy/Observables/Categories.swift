import Foundation
import Logging
import SwiftData

// Owns the category list and everything that changes it (requirement F3).
//
// Membership is stored on `HistoryItem.category` rather than only in the
// relationship array, because `History` has to be able to ask a single item
// whether it is exempt from trimming, exactly like it asks about `pin`.
//
// Order is an explicit `index` / `categoryIndex` instead of array position:
// SwiftData makes no promise about the order of a to-many relationship, so the
// user's arrangement would otherwise survive only until the next fetch.
@Observable
class Categories {
  static let shared = Categories()

  let logger = Logger(label: "io.github.okazaky.clipb")

  private(set) var all: [HistoryCategory] = []

  @MainActor
  func load() throws {
    let descriptor = FetchDescriptor<HistoryCategory>(sortBy: [SortDescriptor(\.index)])
    all = try Storage.shared.context.fetch(descriptor)

    var changed = reindex()
    for category in all where repairItemOrder(in: category) {
      changed = true
    }
    if changed {
      save()
    }
  }

  /// The stored order of a set of items.
  ///
  /// A multi-row selection in the settings pane is a `Set`, which has no order of
  /// its own. Handing its iteration order to the queue would paste the items in
  /// whatever sequence the hashing happened to produce, not the one the user
  /// arranged.
  @MainActor
  func ordered(_ selection: Set<HistoryItem>, in category: HistoryCategory) -> [HistoryItem] {
    items(in: category).filter { selection.contains($0) }
  }

  @MainActor
  @discardableResult
  func create(name: String) -> HistoryCategory? {
    guard let name = sanitized(name) else { return nil }

    let category = HistoryCategory(name: name, index: all.count)
    Storage.shared.context.insert(category)
    all.append(category)
    save()

    return category
  }

  @MainActor
  func rename(_ category: HistoryCategory, to name: String) {
    // The settings pane commits the name when the field loses focus, which also
    // happens when the row is being deleted. Writing to a deleted model traps.
    guard !category.isDeleted, let name = sanitized(name) else { return }

    category.name = name
    save()
  }

  @MainActor
  func delete(_ category: HistoryCategory) {
    release(category)
    Storage.shared.context.delete(category)
    all.removeAll { $0 == category }
    reindex()
    save()
  }

  /// Hands every stored item back to the history, keeping the categories.
  ///
  /// `History.clearAll` deletes the whole history in one batch request, and Core
  /// Data refuses such a request outright while any row still points at a
  /// category ("Batch delete failed due to mandatory OTO nullify inverse on
  /// HistoryItem/category"). Without this the clear silently deletes nothing
  /// from disk and the whole history comes back at the next launch.
  @MainActor
  func releaseAllItems() {
    let stored = (try? Storage.shared.context.fetch(FetchDescriptor<HistoryCategory>())) ?? []
    for category in stored {
      for item in items(in: category) {
        item.category = nil
        item.categoryIndex = 0
      }
    }
    save()
  }

  @MainActor
  func deleteAll() {
    let stored = (try? Storage.shared.context.fetch(FetchDescriptor<HistoryCategory>())) ?? []
    for category in stored {
      release(category)
      Storage.shared.context.delete(category)
    }
    all.removeAll()
    save()
  }

  @MainActor
  func move(_ category: HistoryCategory, to index: Int) {
    guard let current = all.firstIndex(of: category), !all.isEmpty else { return }

    let target = min(max(index, 0), all.count - 1)
    all.remove(at: current)
    all.insert(category, at: target)
    reindex()
    save()
  }

  /// Applies a whole new order at once.
  ///
  /// A drag in the settings pane can carry several selected rows, and moving them
  /// one at a time would apply only the first. The caller hands over the finished
  /// arrangement instead.
  @MainActor
  func reorder(_ ordered: [HistoryCategory]) {
    guard Set(ordered) == Set(all) else { return }

    all = ordered
    reindex()
    save()
  }

  @MainActor
  func add(_ item: HistoryItem, to category: HistoryCategory) {
    guard item.category != category else { return }

    if item.category != nil {
      remove(item)
    }

    // Not `count`: `History.delete` can take a categorized item out without
    // renumbering the rest, so counting would hand out a position that is
    // already taken and the two items would swap places unpredictably.
    item.categoryIndex = (items(in: category).map(\.categoryIndex).max() ?? -1) + 1
    item.category = category
    save()
  }

  @MainActor
  func add(_ newItems: [HistoryItem], to category: HistoryCategory) {
    var next = (items(in: category).map(\.categoryIndex).max() ?? -1) + 1
    for item in newItems where item.category != category {
      if item.category != nil {
        remove(item)
      }

      item.categoryIndex = next
      item.category = category
      next += 1
    }
    save()
  }

  @MainActor
  func remove(_ item: HistoryItem) {
    guard let category = item.category else { return }

    item.category = nil
    item.categoryIndex = 0
    reindexItems(in: category)
    save()
  }

  @MainActor
  func move(_ item: HistoryItem, to index: Int) {
    guard let category = item.category else { return }

    var ordered = items(in: category)
    guard let current = ordered.firstIndex(of: item) else { return }

    let target = min(max(index, 0), ordered.count - 1)
    ordered.remove(at: current)
    ordered.insert(item, at: target)
    for (position, each) in ordered.enumerated() {
      each.categoryIndex = position
    }
    save()
  }

  /// The item counterpart of `reorder(_:)`, for the same reason.
  @MainActor
  func reorderItems(_ ordered: [HistoryItem], in category: HistoryCategory) {
    guard Set(ordered) == Set(items(in: category)) else { return }

    for (position, item) in ordered.enumerated() {
      item.categoryIndex = position
    }
    save()
  }

  @MainActor
  func items(in category: HistoryCategory) -> [HistoryItem] {
    // `History.add` deletes the previous copy of a duplicated item without saving
    // (`History.swift:163`), so until the next save the relationship still hands
    // back objects that are already gone from the store.
    category.items
      .filter { !$0.isDeleted }
      .sorted { $0.categoryIndex < $1.categoryIndex }
  }

  @MainActor
  private func release(_ category: HistoryCategory) {
    for item in items(in: category) {
      item.categoryIndex = 0
    }
  }

  @MainActor
  @discardableResult
  private func reindex() -> Bool {
    var changed = false
    for (position, category) in all.enumerated() where category.index != position {
      category.index = position
      changed = true
    }
    return changed
  }

  /// Renumbers a category whose stored positions are not exactly 0..<count.
  ///
  /// A build before the numbering was fixed could hand two items the same
  /// position, and SwiftData makes no promise about which of them a fetch returns
  /// first, so the arrangement would drift on its own between launches.
  @MainActor
  private func repairItemOrder(in category: HistoryCategory) -> Bool {
    let ordered = items(in: category)
    guard ordered.map(\.categoryIndex) != Array(0..<ordered.count) else { return false }

    for (position, item) in ordered.enumerated() {
      item.categoryIndex = position
    }
    return true
  }

  @MainActor
  private func reindexItems(in category: HistoryCategory) {
    for (position, item) in items(in: category).enumerated() {
      item.categoryIndex = position
    }
  }

  private func sanitized(_ name: String) -> String? {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  @MainActor
  // Everything here writes through to disk immediately: membership decides
  // whether `History` may trim an item, so a change that stayed in memory would
  // quietly cost the user the item at the next launch. There is nothing sensible
  // to do about a failure at this level, but it must not pass unrecorded.
  private func save() {
    Storage.shared.context.processPendingChanges()
    do {
      try Storage.shared.context.save()
    } catch {
      logger.error("Failed to save categories")
    }
  }
}
