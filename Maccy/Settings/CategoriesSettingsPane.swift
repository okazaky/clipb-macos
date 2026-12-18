import SwiftData
import SwiftUI

// The row that renames a category. The name is edited in a local buffer and
// written on submit or when focus leaves, because `Categories.rename` refuses a
// blank name - binding the field straight to the model would make the field
// fight the user while they are clearing it to type something else.
@MainActor
private struct CategoryNameField: View {
  let category: HistoryCategory

  @State private var name: String
  @FocusState private var isEditing: Bool

  init(category: HistoryCategory) {
    self.category = category
    self._name = State(initialValue: category.name)
  }

  var body: some View {
    TextField("", text: $name)
      .focused($isEditing)
      .onSubmit { commit() }
      .onChange(of: isEditing) { _, editing in
        if !editing { commit() }
      }
      .accessibilityLabel(Text("categories_settings_name_accessibility_label"))
  }

  private func commit() {
    guard !category.isDeleted else { return }

    Categories.shared.rename(category, to: name)
    // Put back what was actually stored, so a rejected name does not stay on
    // screen looking as if it had been saved.
    name = category.name
  }
}

// Where categories are created, renamed, reordered and deleted, and where the
// order of the items inside one is arranged (requirement F3, AC-F3-3/F3-4).
// Putting an item *into* a category happens in the history panel instead.
@MainActor
struct CategoriesSettingsPane: View {
  @State private var categories = Categories.shared
  @State private var selectedCategory: HistoryCategory?
  @State private var selectedItems: Set<HistoryItem> = []
  @State private var categoryToDelete: HistoryCategory?
  @State private var nameOfCategoryToDelete = ""
  @State private var itemsInCategoryToDelete = 0

  private var items: [HistoryItem] {
    guard let selectedCategory else { return [] }

    return categories.items(in: selectedCategory)
  }

  // The queue keeps the order the user arranged, not the order rows happened to
  // be clicked in, which is the whole point of arranging them here.
  private var orderedSelection: [HistoryItem] {
    guard let selectedCategory else { return [] }

    return categories.ordered(selectedItems, in: selectedCategory)
  }

  var body: some View {
    VStack(alignment: .leading) {
      HStack(alignment: .top, spacing: 12) {
        categoryList
        itemList
      }

      Text("categories_settings_description")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
    }
    .frame(minWidth: 500, minHeight: 400)
    .padding()
    // The panel's `.task` is the only other place this runs, and the pane can be
    // opened straight from the toolbar menu without the panel ever appearing.
    .task { try? categories.load() }
    .confirmationDialog(
      Text(deletionMessage),
      isPresented: Binding(
        get: { categoryToDelete != nil },
        set: { if !$0 { categoryToDelete = nil } }
      ),
      presenting: categoryToDelete
    ) { category in
      Button(role: .destructive) {
        delete(category)
      } label: {
        Text("category_delete_alert_confirm")
      }
      .accessibilityIdentifier("category-delete-confirm")

      Button(role: .cancel) {
        categoryToDelete = nil
      } label: {
        Text("category_delete_alert_cancel")
      }
    } message: { _ in
      Text(deletionComment)
    }
  }

  private var categoryList: some View {
    VStack(alignment: .leading) {
      List(selection: $selectedCategory) {
        ForEach(categories.all) { category in
          CategoryNameField(category: category)
            .tag(category as HistoryCategory?)
        }
        .onMove { source, destination in
          move(from: source, to: destination)
        }
      }
      .accessibilityIdentifier("categories-list")
      .overlay {
        if categories.all.isEmpty {
          Text("categories_settings_empty")
            .multilineTextAlignment(.center)
            .foregroundStyle(.gray)
            .padding()
        }
      }
      .onDeleteCommand {
        confirmDeletion()
      }

      ControlGroup {
        Button("", systemImage: "plus") {
          selectedCategory = categories.create(name: newCategoryName())
        }
        .accessibilityLabel(Text("categories_settings_add"))

        Button("", systemImage: "minus") {
          confirmDeletion()
        }
        .accessibilityLabel(Text("categories_settings_remove"))
        .disabled(selectedCategory == nil)
      }
      .frame(width: 50)
    }
  }

  private var itemList: some View {
    VStack(alignment: .leading) {
      List(selection: $selectedItems) {
        ForEach(items) { item in
          Text(item.singleLineLabel)
            .lineLimit(1)
            .tag(item)
        }
        .onMove { source, destination in
          moveItem(from: source, to: destination)
        }
      }
      .accessibilityIdentifier("category-items-list")
      .overlay {
        if items.isEmpty {
          Text(selectedCategory == nil ? "categories_settings_no_selection" : "categories_settings_items_empty")
            .multilineTextAlignment(.center)
            .foregroundStyle(.gray)
            .padding()
        }
      }
      .onDeleteCommand {
        removeSelectedItems()
      }

      ControlGroup {
        Button("", systemImage: "minus") {
          removeSelectedItems()
        }
        .accessibilityLabel(Text("categories_settings_remove_item"))

        Button("", systemImage: "text.line.first.and.arrowtriangle.forward") {
          AppState.shared.enqueue(items: orderedSelection)
          selectedItems = []
        }
        .accessibilityLabel(Text("categories_settings_enqueue_selection"))
      }
      .disabled(selectedItems.isEmpty)
      .frame(width: 60)
    }
  }

  private var deletionMessage: String {
    String(
      format: NSLocalizedString("category_delete_alert_message", comment: ""),
      nameOfCategoryToDelete
    )
  }

  // Reads the count captured when the dialog was raised, not the category: by
  // the time the dialog dismisses, `delete` has already removed that model.
  private var deletionComment: String {
    String(
      format: NSLocalizedString("category_delete_alert_comment", comment: ""),
      itemsInCategoryToDelete
    )
  }

  // A new category needs a name that is neither blank (`Categories.create`
  // rejects those) nor a duplicate, or two rows would be indistinguishable
  // before the user renames one.
  private func newCategoryName() -> String {
    let base = NSLocalizedString("categories_settings_new_name", comment: "")
    let taken = Set(categories.all.map(\.name))
    guard taken.contains(base) else { return base }

    var suffix = 2
    while taken.contains("\(base) \(suffix)") { suffix += 1 }
    return "\(base) \(suffix)"
  }

  // `Array.move(fromOffsets:toOffset:)` already speaks SwiftUI's convention, where
  // the destination is a slot in the list *before* the dragged rows are taken out,
  // and it handles a drag that carries more than one selected row.
  private func move(from source: IndexSet, to destination: Int) {
    var ordered = categories.all
    ordered.move(fromOffsets: source, toOffset: destination)
    categories.reorder(ordered)
  }

  private func moveItem(from source: IndexSet, to destination: Int) {
    guard let selectedCategory else { return }

    var ordered = items
    ordered.move(fromOffsets: source, toOffset: destination)
    categories.reorderItems(ordered, in: selectedCategory)
  }

  private func confirmDeletion() {
    guard let selectedCategory else { return }

    // Deleting an empty category cannot cost the user anything, so it does not
    // interrupt. A category with items in it does: they go back to the history
    // and become subject to the size limit again (AC-F3-7).
    let count = categories.items(in: selectedCategory).count
    if count == 0 {
      delete(selectedCategory)
    } else {
      itemsInCategoryToDelete = count
      nameOfCategoryToDelete = selectedCategory.name
      categoryToDelete = selectedCategory
    }
  }

  private func delete(_ category: HistoryCategory) {
    categories.delete(category)
    if selectedCategory == category {
      selectedCategory = nil
    }
    selectedItems = []
    categoryToDelete = nil
  }

  private func removeSelectedItems() {
    for item in orderedSelection {
      categories.remove(item)
    }
    selectedItems = []
  }
}

#Preview {
  CategoriesSettingsPane()
    .environment(\.locale, .init(identifier: "en"))
    .modelContainer(Storage.shared.container)
}
