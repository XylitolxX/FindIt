import SwiftUI

/// 智能分类管理：新建/改名/合并/删除、件数统计、智能整理（确认后执行）
struct CategoryManageView: View {
    @EnvironmentObject var store: Store

    @State private var newCategory = ""
    @State private var renaming: String?
    @State private var renameText = ""
    @State private var merging: String?
    @State private var deleting: String?
    @State private var deleteTarget = Categories.uncategorized
    @State private var aiBusy = false
    @State private var proposals: [(item: Item, category: String)] = []
    @State private var showingProposals = false
    @State private var alertMessage: String?

    private var uncategorizedItems: [Item] {
        store.items.filter { $0.category == Categories.uncategorized || $0.category == "其他" }
    }

    var body: some View {
        List {
            Section {
                Button {
                    Task { await smartOrganize() }
                } label: {
                    Label(aiBusy ? "AI 整理中…" : "智能整理未分类物品（\(uncategorizedItems.count) 件）",
                          systemImage: "sparkles")
                }
                .disabled(aiBusy || uncategorizedItems.isEmpty)
                Button {
                    localOrganize()
                } label: {
                    Label("本地规则整理（不用联网）", systemImage: "wand.and.stars")
                }
                .disabled(uncategorizedItems.isEmpty)
            } header: {
                Text("智能整理")
            } footer: {
                Text("AI 或本地关键词规则给出归类建议，你确认后才执行，不会自动乱改。")
            }

            if !store.similarCategoryPairs.isEmpty {
                Section("近义分类合并建议") {
                    ForEach(Array(store.similarCategoryPairs.enumerated()), id: \.offset) { _, pair in
                        HStack {
                            Text("「\(pair.0)」和「\(pair.1)」像是一类")
                                .font(.subheadline)
                            Spacer()
                            Button("合并") {
                                // 件数多的保留，少的并入
                                let keep = store.categoryCount(pair.0) >= store.categoryCount(pair.1)
                                    ? pair.0 : pair.1
                                let drop = keep == pair.0 ? pair.1 : pair.0
                                store.mergeCategory(drop, into: keep)
                                alertMessage = "已把「\(drop)」合并到「\(keep)」。"
                            }
                            .buttonStyle(.bordered)
                            .clipShape(Capsule())
                        }
                    }
                }
            }

            Section("全部分类") {
                ForEach(store.categoriesForPicker + [Categories.uncategorized], id: \.self) { category in
                    HStack {
                        Label(category, systemImage: Categories.icon(for: category))
                        Spacer()
                        Text("\(store.categoryCount(category)) 件")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .opacity(store.categoryCount(category) == 0 ? 0.45 : 1)
                    .swipeActions(edge: .trailing) {
                        if category != Categories.uncategorized {
                            Button(role: .destructive) {
                                deleting = category
                                deleteTarget = Categories.uncategorized
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                            Button {
                                merging = category
                            } label: {
                                Label("合并", systemImage: "arrow.triangle.merge")
                            }
                            .tint(.orange)
                            Button {
                                renaming = category
                                renameText = category
                            } label: {
                                Label("改名", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                }
            }

            Section("新建分类") {
                HStack {
                    TextField("分类名，2-4 个字最好", text: $newCategory)
                    Button("添加") {
                        store.addCategory(newCategory)
                        newCategory = ""
                    }
                    .disabled(newCategory.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("分类管理")
        .navigationBarTitleDisplayMode(.inline)
        .alert("改名", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )) {
            TextField("新名字", text: $renameText)
            Button("保存") {
                if let old = renaming {
                    store.renameCategory(old, to: renameText)
                }
                renaming = nil
            }
            Button("取消", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("合并到哪个分类？", isPresented: Binding(
            get: { merging != nil },
            set: { if !$0 { merging = nil } }
        ), titleVisibility: .visible) {
            if let from = merging {
                ForEach(store.allCategories.filter { $0 != from }, id: \.self) { target in
                    Button("并入「\(target)」") {
                        store.mergeCategory(from, into: target)
                        merging = nil
                    }
                }
            }
            Button("取消", role: .cancel) { merging = nil }
        }
        .confirmationDialog("删除分类，物品移到哪？", isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            if let category = deleting {
                Button("移到未分类", role: .destructive) {
                    store.deleteCategory(category)
                    deleting = nil
                }
                ForEach(store.allCategories.filter { $0 != category }, id: \.self) { target in
                    Button("移到「\(target)」") {
                        store.deleteCategory(category, moveTo: target)
                        deleting = nil
                    }
                }
            }
            Button("取消", role: .cancel) { deleting = nil }
        }
        .sheet(isPresented: $showingProposals) {
            proposalSheet
        }
        .alert("提示", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("好", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private var proposalSheet: some View {
        NavigationStack {
            List(proposals, id: \.item.id) { proposal in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(proposal.item.name).font(.headline)
                        Text("现在：\(proposal.item.category)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "arrow.right")
                        .foregroundStyle(.secondary)
                    Text(proposal.category)
                        .font(.headline)
                        .foregroundStyle(Color.accentColor)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("归类建议（\(proposals.count) 件）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("不改了") { showingProposals = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("全部应用") { applyProposals() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func smartOrganize() async {
        guard AIConfig.isConfigured else {
            alertMessage = "还没填 AI Key，先用下面的「本地规则整理」，或去设置填 Key。"
            return
        }
        aiBusy = true
        defer { aiBusy = false }
        do {
            let results = try await AIService.classifyItems(uncategorizedItems)
            let byID = Dictionary(uniqueKeysWithValues: store.items.map { ($0.id, $0) })
            proposals = results.compactMap { id, category in
                guard let item = byID[id], item.category != category else { return nil }
                return (item, category)
            }
            if proposals.isEmpty {
                alertMessage = "AI 没给出新的归类建议。"
            } else {
                showingProposals = true
            }
        } catch {
            alertMessage = (error as? LocalizedError)?.errorDescription ?? "整理失败：\(error.localizedDescription)"
        }
    }

    private func localOrganize() {
        proposals = uncategorizedItems.compactMap { item in
            guard let category = LocalClassifier.classify(
                name: item.name, note: item.note, keywords: item.keywords),
                  category != item.category else { return nil }
            return (item, category)
        }
        if proposals.isEmpty {
            alertMessage = "本地规则没认出这些物品，填了 AI Key 后用智能整理更准。"
        } else {
            showingProposals = true
        }
    }

    private func applyProposals() {
        for proposal in proposals {
            store.addCategory(proposal.category)
            if var item = store.items.first(where: { $0.id == proposal.item.id }) {
                item.category = proposal.category
                store.update(item)
            }
        }
        alertMessage = "已归类 \(proposals.count) 件。"
        proposals = []
        showingProposals = false
    }
}


/// 分类主菜单：一级大类（兜底覆盖全部生活物品）-> 二级子类 -> 三级物品列表 -> 详情。
/// 列表页的搜索和全部视图不受层级影响，这里只做归类浏览。
struct CategoryBrowseView: View {
    @EnvironmentObject var store: Store

    /// 大类 + 该大类下实际出现的子类（默认子类全展示，空的置灰；自定义子类归「自定义」）
    private var groups: [(group: CategoryGroup, categories: [String], count: Int)] {
        var result: [(CategoryGroup, [String], Int)] = Categories.groups.map { group in
            let count = group.categories.reduce(0) { $0 + store.categoryCount($1) }
                + (group.name == "其他" ? store.categoryCount(Categories.uncategorized) : 0)
            return (group, group.categories, count)
        }
        let custom = store.customCategories.filter { !Categories.presets.contains($0) }
        if !custom.isEmpty {
            let count = custom.reduce(0) { $0 + store.categoryCount($1) }
            result.insert((CategoryGroup(name: "自定义", icon: "tag", categories: custom),
                           custom, count), at: result.count - 1)
        }
        return result
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    CategoryItemsView(category: nil)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.grid.2x2")
                            .font(.title3)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 36, height: 36)
                            .glassCapsule()
                        VStack(alignment: .leading, spacing: 2) {
                            Text("全部物品").font(.headline)
                            Text("不分类直接看").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(store.items.count) 件").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
            Section("大类") {
                ForEach(Array(groups.enumerated()), id: \.element.group.id) { index, entry in
                    NavigationLink {
                        CategoryGroupView(group: entry.group, categories: entry.categories)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: entry.group.icon)
                                .font(.title3)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 36, height: 36)
                                .glassCapsule()
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.group.name).font(.headline)
                                Text(entry.categories.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text("\(entry.count) 件")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                        .opacity(entry.count == 0 ? 0.55 : 1)
                    }
                    .softAppear(delay: min(Double(index) * 0.04, 0.3))
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("分类")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if store.items.isEmpty {
                ContentUnavailableView("还没记东西", systemImage: "shippingbox",
                                       description: Text("记了东西后，这里按大类、子类一层层找。"))
            }
        }
    }
}

/// 二级菜单：大类下的子类，点进子类看物品
struct CategoryGroupView: View {
    @EnvironmentObject var store: Store
    let group: CategoryGroup
    let categories: [String]

    var body: some View {
        List {
            Section {
                ForEach(Array(categories.enumerated()), id: \.element) { index, category in
                    NavigationLink {
                        CategoryItemsView(category: category)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: Categories.icon(for: category))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 32, height: 32)
                                .glassCapsule()
                            Text(category).font(.body.weight(.medium))
                            Spacer()
                            Text("\(store.categoryCount(category)) 件")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                        .opacity(store.categoryCount(category) == 0 ? 0.5 : 1)
                    }
                    .softAppear(delay: min(Double(index) * 0.04, 0.3))
                }
                if group.name == "其他", store.categoryCount(Categories.uncategorized) > 0 {
                    NavigationLink {
                        CategoryItemsView(category: Categories.uncategorized)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "tray")
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 32, height: 32)
                                .glassCapsule()
                            Text(Categories.uncategorized).font(.body.weight(.medium))
                            Spacer()
                            Text("\(store.categoryCount(Categories.uncategorized)) 件")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            } footer: {
                Text("还没记过的子类也会显示，记了东西自动有数。实在归不进的放「其他」，智能整理会建议新子类。")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 三级：某子类（或全部）物品列表，带类内搜索和状态筛选，点进详情
struct CategoryItemsView: View {
    @EnvironmentObject var store: Store
    /// nil = 全部物品
    let category: String?
    @State private var query = ""
    @State private var onlyInPlace = false

    private var items: [Item] {
        var list = category.map { cat in store.items.filter { $0.category == cat } }
            ?? store.items
        if onlyInPlace {
            list = list.filter { $0.status == .inPlace }
        }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            list = list.filter {
                $0.name.localizedCaseInsensitiveContains(q)
                    || $0.allLocations.contains { $0.localizedCaseInsensitiveContains(q) }
                    || $0.note.localizedCaseInsensitiveContains(q)
                    || $0.keywords.contains { $0.localizedCaseInsensitiveContains(q) }
            }
        }
        return list.sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        List {
            Section {
                Toggle("只看在原位的", isOn: $onlyInPlace)
                    .font(.subheadline)
            }
            Section {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    NavigationLink {
                        ItemDetailView(itemID: item.id)
                    } label: {
                        ItemRow(item: item)
                    }
                    .softAppear(delay: min(Double(index) * 0.04, 0.3))
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $query, prompt: "在\(category ?? "全部")里搜")
        .navigationTitle(category ?? "全部物品")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if items.isEmpty {
                ContentUnavailableView(
                    query.isEmpty ? "这个分类还没记东西" : "没搜到",
                    systemImage: category.map { Categories.icon(for: $0) } ?? "shippingbox",
                    description: Text(query.isEmpty ? "记东西时选这个分类，就会出现在这里。" : "换个词再试。"))
            }
        }
        .animation(Design.fade, value: items.map(\.id))
    }
}

/// 编辑页分类选择：按大类分组的二级选择菜单，常用子类置顶
struct CategoryPickerView: View {
    @EnvironmentObject var store: Store
    @Binding var selection: String
    @Environment(\.dismiss) var dismiss

    private var customCategories: [String] {
        store.customCategories.filter { !Categories.presets.contains($0) }
    }

    var body: some View {
        List {
            if !store.usedCategoriesByFrequency.isEmpty {
                Section("常用") {
                    ForEach(store.usedCategoriesByFrequency.prefix(6), id: \.self) { category in
                        row(category)
                    }
                }
            }
            ForEach(Categories.groups) { group in
                Section(group.name) {
                    ForEach(group.categories, id: \.self) { category in
                        row(category)
                    }
                }
            }
            if !customCategories.isEmpty {
                Section("自定义") {
                    ForEach(customCategories, id: \.self) { category in
                        row(category)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("选分类")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ category: String) -> some View {
        Button {
            selection = category
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: Categories.icon(for: category))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28)
                Text(category).foregroundStyle(.primary)
                Spacer()
                if store.categoryCount(category) > 0 {
                    Text("\(store.categoryCount(category)) 件")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if selection == category {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }
}
