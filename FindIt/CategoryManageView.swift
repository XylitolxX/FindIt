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


/// 按类别进入子菜单浏览
struct CategoryBrowseView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        List {
            ForEach(store.usedCategoriesByFrequency, id: \.self) { category in
                NavigationLink {
                    CategoryItemsView(category: category)
                } label: {
                    HStack {
                        Label(category, systemImage: Categories.icon(for: category))
                        Spacer()
                        Text("\(store.categoryCount(category)) 件")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if store.categoryCount(Categories.uncategorized) > 0 {
                NavigationLink {
                    CategoryItemsView(category: Categories.uncategorized)
                } label: {
                    HStack {
                        Label(Categories.uncategorized, systemImage: "tray")
                        Spacer()
                        Text("\(store.categoryCount(Categories.uncategorized)) 件")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("按类别看")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if store.items.isEmpty {
                ContentUnavailableView("还没记东西", systemImage: "shippingbox")
            }
        }
    }
}

struct CategoryItemsView: View {
    @EnvironmentObject var store: Store
    let category: String

    var body: some View {
        List(store.items.filter { $0.category == category }) { item in
            NavigationLink {
                ItemDetailView(itemID: item.id)
            } label: {
                ItemRow(item: item)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(category)
        .navigationBarTitleDisplayMode(.inline)
    }
}
