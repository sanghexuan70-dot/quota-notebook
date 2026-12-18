import SwiftUI

enum GroupAction: String {
    case add = "新增模型组"
    case rename = "重命名模型组"
    case remove = "删除模型组"
}

struct GroupBar: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(store.data.groups.indices, id: \.self) { i in
                            let name = store.data.groups[i].name
                            let active = i == store.data.selected
                            Button { store.select(i) } label: {
                                Text(name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(1)
                                    .frame(minWidth: 75)
                                    .padding(.horizontal, 9)
                                    .frame(height: 29)
                                    .foregroundStyle(active ? iris : Color.secondary)
                                    .background(active ? iris.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                                    .contentShape(Rectangle())
                            }
                            .id(i)
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(active ? .isSelected : [])
                            .help("查看 "+name+" 的四个账号")
                        }
                    }
                }
                .onAppear { proxy.scrollTo(store.data.selected, anchor: .center) }
                .onChange(of: store.data.selected) { _, index in proxy.scrollTo(index, anchor: .center) }
            }
            Button { store.error=""; store.managing = .add } label: {
                Image(systemName: "plus").frame(width: 24, height: 26).contentShape(Rectangle())
            }.buttonStyle(.plain).help("新增模型组").accessibilityLabel("新增模型组")
            Menu {
                Section(store.data.current) {
                    Button("重命名当前组") { store.error=""; store.managing = .rename }
                    Button("删除当前组…", role: .destructive) { store.error=""; store.managing = .remove }
                        .disabled(store.data.groups.count == 1)
                }
                Section("切换模型组") {
                    ForEach(store.data.groups.indices, id: \.self) { i in
                        Button(store.data.groups[i].name) { store.select(i) }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 15)).frame(width: 24)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("管理模型组").accessibilityLabel("管理模型组")
        }
        .frame(height: 35)
        .padding(.leading, 3).padding(.trailing, 9)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.65), in: RoundedRectangle(cornerRadius: 11))
        .disabled(!store.canSwitch)
    }
}

struct GroupEditor: View {
    @ObservedObject var store: Store
    let mode: GroupAction
    @State private var title = ""
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(mode.rawValue, systemImage: mode == .remove ? "trash" : "square.stack.3d.up")
                .font(.title2.bold())
            if mode == .remove {
                Text("确认删除「"+store.data.current+"」及该组四个账号的额度记录？")
                    .font(.headline)
                Text("账号名和其他组的记录将保留。删除后可在下次保存前撤销。")
                    .foregroundStyle(.secondary)
            } else {
                TextField("模型组名称，例如 Claude / GPT", text: $title)
                    .textFieldStyle(.roundedBorder).controlSize(.large).focused($focused)
                Text(mode == .add ? "新组沿用四个账号名，额度从空白开始。若几个模型共用额度，可以只建一个组。" : "更名会保留本组全部额度和倒计时，不会合并其他组的记录。")
                    .font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Text(store.error).foregroundStyle(.red).font(.callout)
                Spacer()
                Button("取消") {store.error=""; store.managing=nil}.keyboardShortcut(.cancelAction)
                if mode == .remove {
                    Button("确认删除", role:.destructive) {store.changeGroup(.remove)}
                } else {
                    Button(mode == .add ? "新增" : "保存") {store.changeGroup(mode,title:title)}
                        .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                }
            }.controlSize(.large)
        }
        .padding(24).frame(width:520)
        .background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:16))
        .onAppear {
            if mode == .rename {title=store.data.current}
            focused = mode != .remove
        }
    }
}
