import Foundation

extension HistoryItem {
  /// One line that identifies this item in a menu or a settings row.
  ///
  /// `previewableText` is not usable as-is in either place: it is empty for an
  /// image whose text has not been extracted (a blank row the user cannot tell
  /// apart from any other), it keeps its newlines, and it is as long as whatever
  /// was copied - a megabyte of text would be laid out in full on every render.
  var singleLineLabel: String {
    var text = previewableText.trimmingCharacters(in: .whitespacesAndNewlines)
    text.unicodeScalars.removeAll(where: CharacterSet.newlines.contains)
    guard !text.isEmpty else {
      return NSLocalizedString("history_item_image_accessibility_generic", comment: "")
    }

    return text.shortened(to: 60)
  }
}
