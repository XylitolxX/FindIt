import SwiftUI

struct ItemListView: View {
    @EnvironmentObject var store: Store

    @State private var query = ""
    @State private var sort: ItemSort = .recent
    @State private var categoryFilter: String?
    @State private var showingAdd = false
    @State private var semanticIDs: [UUID]?
    @State private var semanticQuery = ""
    @State private var semanticBusy = false
    @State private var alertMessage: String?
    @StateObject private var speech = SpeechRecognizer()

    private var filtered: [Item] {
        if let semanticIDs, semanticQuery == query.trimmingCharacters(in: .whitespaces),
           !semanticQuery.isEmpty {
            let byID = Dictionary(uniqueKeysWithValues: store.items.map { ($0.id, $0) })
            return semanticIDs.compactMap { byID[$0] }
        }
        var list = store.items
        if let categoryFilter {
            list = list.filter { $0.category == categoryFilter }
        }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            list = list.filter {
                $0.name.localizedCaseInsensitiveContains(q)
                    || $0.location.localizedCaseInsensitiveContains(q)
                    || $0.category.localizedCaseInsensitiveContains(q)
                    || $0.note.localizedCaseInsensitiveContains(q)
                    || $0.keywords.contains { $0.localizedCaseInsensitiveContains(q) }
            }
        }
        switch sort {
        case .recent:
            list.sort { $0.updatedAt > $1.updatedAt }
        case .created:
            list.sort { $0.createdAt > $1.createdAt }
        case .name:
            list.sort { $0.name.localizedCompare($1.name) == .orderedAscending }
        }
        return list
    }

    private var usedCategories: [String] {
        Categories.presets.filter { preset in
            store.items.contains { $0.category == preset }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    emptyState
                } else if filtered.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    list
                }
            }
            .navigationTitle("记物")
            .searchable(text: $query, prompt: "搜物品、位置，或说一句想找什么")
            .onChange(of: speech.transcript) { _, text in
                if speech.isRecording && !text.isEmpty { query = text }
            }
            .onChange(of: query) { _, _ in
                if semanticQuery != query.trimmingCharacters(in: .whitespaces) {
                    semanticIDs = nil
                }
            }
            .alert("提示", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("好", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("排序", selection: $sort) {
                            ForEach(ItemSort.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                if !store.items.isEmpty {
                    HStack(spacing: 10) {
                        Button {
                            Task { await toggleVoiceSearch() }
                        } label: {
                            Label(speech.isRecording ? "停止" : "语音搜索",
                                  systemImage: speech.isRecording ? "stop.circle.fill" : "mic.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(speech.isRecording ? .red : Color.accentColor)
                        }
                        .buttonStyle(.bordered)
                        .clipShape(Capsule())
                        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                            Button {
                                Task { await runSemanticSearch() }
                            } label: {
                                Label(semanticBusy ? "AI 搜索中…" : "AI 语义搜索",
                                      systemImage: "sparkles")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .clipShape(Capsule())
                            .disabled(semanticBusy)
                        }
                        if semanticIDs != nil {
                            Button("清除") {
                                semanticIDs = nil
                                semanticQuery = ""
                            }
                            .font(.subheadline)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !usedCategories.isEmpty {
                    categoryBar
                }
            }
            .sheet(isPresented: $showingAdd) {
                ItemEditView()
            }
            .animation(Design.fade, value: filtered.map(\.id))
        }
    }

    private var list: some View {
        List {
            ForEach(Array(filtered.enumerated()), id: \.element.id) { index, item in
                NavigationLink {
                    ItemDetailView(itemID: item.id)
                } label: {
                    ItemRow(item: item)
                }
                .softAppear(delay: min(Double(index) * 0.04, 0.3))
            }
            .onDelete { offsets in
                store.delete(at: offsets, in: filtered)
            }
        }
        .listStyle(.insetGrouped)
    }

    private func toggleVoiceSearch() async {
        if speech.isRecording {
            speech.stop()
            let text = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            query = text
            // 有 Key 走语义搜索（理解方言口语），无 Key 已由 query 触发关键词搜索
            if AIConfig.isConfigured {
                await runSemanticSearch()
            }
        } else {
            semanticIDs = nil
            await speech.start()
            if let message = speech.errorMessage {
                alertMessage = message
            }
        }
    }

    private func runSemanticSearch() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        guard AIConfig.isConfigured else {
            alertMessage = AIError.notConfigured.errorDescription
            return
        }
        semanticBusy = true
        defer { semanticBusy = false }
        do {
            semanticIDs = try await AIService.semanticSearch(query: q, items: store.items)
            semanticQuery = q
            if semanticIDs?.isEmpty == true {
                alertMessage = "AI 没找到相关的物品，换个说法再试。"
            }
        } catch {
            alertMessage = (error as? LocalizedError)?.errorDescription ?? "语义搜索失败：\(error.localizedDescription)"
        }
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "全部", selected: categoryFilter == nil) {
                    categoryFilter = nil
                }
                ForEach(usedCategories, id: \.self) { category in
                    Chip(title: category, selected: categoryFilter == category) {
                        categoryFilter = categoryFilter == category ? nil : category
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "shippingbox")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("东西放哪，记下来")
                .font(.title3.weight(.semibold))
            Text("点下面按钮，写个名字，拍张照片或录段视频，\n下次想不起来放哪，搜名字就能看到。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                showingAdd = true
            } label: {
                Label("记第一件东西", systemImage: "plus")
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .clipShape(Capsule())
        }
        .padding(32)
        .softAppear()
    }
}

struct ItemRow: View {
    let item: Item

    var body: some View {
        HStack(spacing: 12) {
            if let cover = item.cover {
                MediaThumb(ref: cover)
                    .frame(width: 56, height: 56)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                    Image(systemName: Categories.icon(for: item.category))
                        .foregroundStyle(Color.accentColor)
                }
                .frame(width: 56, height: 56)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.headline)
                    .lineLimit(1)
                if !item.location.isEmpty {
                    Label(item.location, systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text(item.category)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if item.media.count > 1 {
                Text("\(item.media.count)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.15), in: Capsule())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
