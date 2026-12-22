// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

/// Keep the exact IDs the user reviewed, even if the server list changes.
struct Removal {
  let ids: Set<String>
  let clear: Bool
}

struct TaskSelection {
  var selected: Set<String> = []
  var confirmation: Removal?

  mutating func toggleAll(_ ids: Set<String>) {
    selected = ids.isSubset(of: selected) ? [] : ids
  }

  mutating func prepare(_ ids: Set<String>, clear: Bool = false) {
    let targets = clear ? ids : selected.intersection(ids)
    confirmation = targets.isEmpty ? nil : Removal(ids: targets, clear: clear)
  }
}

struct TaskList<Item: Identifiable, Content: View>: View where Item.ID == String {
  let l: InterfaceLanguage
  let scope: String
  let items: [Item]
  let locked: Bool
  let remove: (Set<String>) -> Void
  @ViewBuilder var content: (Item) -> Content

  @State private var selection = TaskSelection()

  var body: some View {
    let ids = Set(items.map(\.id))
    let checked = selection.selected.intersection(ids)
    let all = !ids.isEmpty && checked == ids
    VStack(spacing: 10) {
      HStack(spacing: 12) {
        Button(all ? l(.none) : l(.all)) {
          selection.toggleAll(ids)
        }.disabled(ids.isEmpty)
        if !checked.isEmpty && !all {
          Button(l(.deselect)) { selection.selected.removeAll() }
        }
        Text(
          l(
            Message(
              "\(checked.count) of \(ids.count) selected", "已选 \(checked.count) / \(ids.count)"))
        ).monospacedDigit().foregroundStyle(.secondary)
        Spacer()
        Button(l(.removeSelected), role: .destructive) {
          selection.prepare(ids)
        }.disabled(checked.isEmpty)
        Button(l(.clear), role: .destructive) {
          selection.prepare(ids, clear: true)
        }.disabled(ids.isEmpty)
      }
      ScrollView {
        LazyVStack(spacing: 8) {
          ForEach(items) { item in
            HStack(spacing: 10) {
              Toggle(
                l(.selectRow),
                isOn: Binding(
                  get: { selection.selected.contains(item.id) },
                  set: {
                    if $0 {
                      selection.selected.insert(item.id)
                    } else {
                      selection.selected.remove(item.id)
                    }
                  }
                )
              ).toggleStyle(.checkbox).labelsHidden()
              content(item)
              Button {
                selection.confirmation = Removal(ids: [item.id], clear: false)
              } label: {
                Image(systemName: "trash")
              }.help(l(.removeRow))
            }.padding(10)
              .background(
                selection.selected.contains(item.id) ? Color.teal.opacity(0.09) : Color.clear,
                in: RoundedRectangle(cornerRadius: 10)
              )
              .background(.background, in: RoundedRectangle(cornerRadius: 10))
              .overlay(
                RoundedRectangle(cornerRadius: 10).stroke(
                  selection.selected.contains(item.id) ? Color.teal : Color.clear, lineWidth: 1))
          }
        }.padding(1)
      }
    }.disabled(locked)
      .onChange(of: ids) { selection.selected.formIntersection($0) }
      .alert(
        Text(
          l.removalTitle(
            scope, count: selection.confirmation?.ids.count ?? 0,
            clear: selection.confirmation?.clear == true)
        ),
        isPresented: Binding(
          get: { selection.confirmation != nil }, set: { if !$0 { selection.confirmation = nil } }),
        presenting: selection.confirmation
      ) { snapshot in
        Button(snapshot.clear ? l(.clear) : l(.delete), role: .destructive) {
          if !locked { remove(snapshot.ids) }
        }
        Button(l(.cancel), role: .cancel) { selection.confirmation = nil }
      } message: { _ in
        Text(l(.warning))
      }
  }
}
