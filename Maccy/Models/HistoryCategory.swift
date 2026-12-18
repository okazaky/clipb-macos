import Foundation
import SwiftData

// A named, permanent group of history items (requirement F3).
//
// `items` uses the nullify delete rule on purpose: removing a category must hand
// its items back to the history rather than destroy anything the user copied.
@Model
class HistoryCategory {
  var name: String = ""
  var index: Int = 0

  @Relationship(deleteRule: .nullify, inverse: \HistoryItem.category)
  var items: [HistoryItem] = []

  init(name: String, index: Int) {
    self.name = name
    self.index = index
  }
}
