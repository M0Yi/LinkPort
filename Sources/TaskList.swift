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
        Button(all ? "取消全选" : "全选") {
          selection.toggleAll(ids)
        }.disabled(ids.isEmpty)
        if !checked.isEmpty && !all {
          Button("取消选择") { selection.selected.removeAll() }
        }
        Text("已选 \(checked.count) / \(ids.count)").monospacedDigit().foregroundStyle(.secondary)
        Spacer()
        Button("删除所选", role: .destructive) {
          selection.prepare(ids)
        }.disabled(checked.isEmpty)
        Button("清空全部", role: .destructive) {
          selection.prepare(ids, clear: true)
        }.disabled(ids.isEmpty)
      }
      ScrollView {
        LazyVStack(spacing: 8) {
          ForEach(items) { item in
            HStack(spacing: 10) {
              Toggle(
                "选择任务",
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
              }.help("删除此任务")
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
          "\(selection.confirmation?.clear == true ? "清空" : "删除")\(scope)的 \(selection.confirmation?.ids.count ?? 0) 项任务？"
        ),
        isPresented: Binding(
          get: { selection.confirmation != nil }, set: { if !$0 { selection.confirmation = nil } }),
        presenting: selection.confirmation
      ) { snapshot in
        Button(snapshot.clear ? "清空全部" : "删除", role: .destructive) {
          if !locked { remove(snapshot.ids) }
        }
        Button("取消", role: .cancel) { selection.confirmation = nil }
      } message: { _ in
        Text("任务记录无法恢复，相关中转链接将失效，可能影响正在进行的下载。不会删除下载器中的文件、Telegram 原消息或登录信息。")
      }
  }
}
