import Foundation
import Defaults

enum PasteQueueOrder: String, CaseIterable, Identifiable, CustomStringConvertible, Defaults.Serializable {
  case fifo
  case lifo

  var id: Self { self }

  var description: String {
    switch self {
    case .fifo:
      return NSLocalizedString("paste_queue_order_fifo", comment: "")
    case .lifo:
      return NSLocalizedString("paste_queue_order_lifo", comment: "")
    }
  }
}
