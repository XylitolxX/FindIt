import SwiftUI
import UIKit

struct ItemListView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var theme = ThemeSettings.shared

    @State private var query = ""
    @State private var sort: ItemSort = .recent
    @State private var categoryFilter: String?
    @State private var showingAdd = false
    @State private var showingPhotoAdd = false
    @State private var showingBatch = false
    @State private var showingScan = false
    @State private var showingQuickCapture = false
    @State private var showingAssistant = false
    @State private var assistantQuestion = ""
    @State private var editingDraft: Item?
    @State private var roomFilter: String?
    @State private var boxLocation: String?
    @EnvironmentObject var router: AppRouter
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
        if let roomFilter {
            list = list.filter { $0.room == roomFilter }
        }
        if let categoryFilter {
            list = list.filter { $0.category == categoryFilter }
        }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            list = list.filter {
                $0.name.localizedCaseInsensitiveContains(q)
                    || $0.allLocations.contains { $0.localizedCaseInsensitiveContains(q) }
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
        case .frequent:
            list.sort {
                let a = $0.lastViewedAt ?? .distantPast
                let b = $1.lastViewedAt ?? .distantPast
                if a != b { return a > b }
                return $0.viewCount > $1.viewCount
            }
        }
        return list
    }

    /// 常用分类靠前，空分类自动隐藏
    private var usedCategories: [String] {
        store.usedCategoriesByFrequency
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
            .navigationTitle("FindIt")
            .navigationBarTitleDisplayMode(.large)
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
                    .accessibilityLabel("记一件东西")
                }
            }
            .sheet(isPresented: $showingAdd) {
                ItemEditView()
            }
            .sheet(isPresented: $showingPhotoAdd) {
                ItemEditView(autoStartCamera: true)
            }
            .sheet(isPresented: $showingAssistant) {
                NavigationStack {
                    AssistantView(initialQuestion: assistantQuestion, autoVoice: true)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { showingAssistant = false }
                            }
                        }
                }
            }
            .sheet(item: $editingDraft) { draft in
                ItemEditView(existing: draft)
            }
            .sheet(isPresented: $showingBatch) {
                BatchAddView()
            }
            .sheet(isPresented: $showingScan) {
                QRScannerView()
            }
            .sheet(isPresented: $showingQuickCapture) {
                CameraPicker(mode: .cameraPhoto) { image in
                    quickCapture(image)
                } onVideo: { _ in }
                .ignoresSafeArea()
            }
            .sheet(item: Binding(
                get: { boxLocation.map { BoxRoute(location: $0) } },
                set: { boxLocation = $0?.location }
            )) { route in
                NavigationStack {
                    BoxItemsView(location: route.location)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { boxLocation = nil }
                            }
                        }
                }
            }
            .onChange(of: router.pending) { _, action in
                guard let action else { return }
                router.pending = nil
                switch action {
                case .add: showingAdd = true
                case .batch: showingBatch = true
                case .scan: showingScan = true
                case .search: break
                case .voice: assistantQuestion = ""; showingAssistant = true
                case .box(let location): boxLocation = location
                }
            }
            .onAppear {
                if let action = router.pending {
                    router.pending = nil
                    switch action {
                    case .add: showingAdd = true
                    case .batch: showingBatch = true
                    case .scan: showingScan = true
                    case .search: break
                    case .voice: assistantQuestion = ""; showingAssistant = true
                    case .box(let location): boxLocation = location
                    }
                }
            }
            .animation(Design.fade, value: filtered.map(\.id))
        }
    }

    /// 房间分组：件数多的靠前，封面取最近更新的几件
    private var roomGroups: [RoomGroup] {
        var map: [String: [Item]] = [:]
        for item in store.items where !item.room.isEmpty {
            map[item.room, default: []].append(item)
        }
        return map.map { room, items in
            RoomGroup(room: room,
                      items: items.sorted { $0.updatedAt > $1.updatedAt })
        }
        .sorted { $0.items.count > $1.items.count }
    }

    private var recentItems: [Item] {
        Array(store.items.filter { !$0.isDraft }
            .sorted { $0.updatedAt > $1.updatedAt }.prefix(8))
    }

    private var list: some View {
        List {
            if query.isEmpty {
                Section {
                    heroCard
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            if query.isEmpty && !roomGroups.isEmpty {
                Section {
                    VStack(spacing: 14) {
                        ForEach(Array(roomGroups.enumerated()), id: \.element.room) { index, group in
                            RoomLandscapeCard(group: group, mirrored: index % 2 == 1,
                                              selected: roomFilter == group.room) {
                                withAnimation(Design.fade) {
                                    roomFilter = roomFilter == group.room ? nil : group.room
                                    categoryFilter = nil
                                }
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } header: {
                    SectionHeader(title: "按房间找",
                                  subtitle: roomFilter == nil ? "点一个房间，只看那里的东西" : "已选「\(roomFilter ?? "")」，再点一次看全部")
                        .padding(.horizontal, 4)
                        .textCase(nil)
                }
            }
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                Section {
                    HStack(spacing: 10) {
                        Button {
                            Task { await runSemanticSearch() }
                        } label: {
                            Label(semanticBusy ? "AI 搜索中…" : "AI 按意思找",
                                  systemImage: "sparkles")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.brandPrimary)
                        .disabled(semanticBusy)
                        if semanticIDs != nil {
                            Button("清除") {
                                semanticIDs = nil
                                semanticQuery = ""
                            }
                            .font(.subheadline.weight(.semibold))
                        }
                        Spacer()
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            if query.isEmpty && (!usedCategories.isEmpty || !store.rooms.isEmpty) {
                Section {
                    categoryBar
                        .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            if query.isEmpty && recentItems.count > 2 {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(recentItems) { item in
                                NavigationLink {
                                    ItemDetailView(itemID: item.id)
                                } label: {
                                    VStack(alignment: .leading, spacing: 0) {
                                        if let cover = item.cover {
                                            MediaThumb(ref: cover, corner: 0)
                                                .frame(width: 148, height: 96)
                                        } else {
                                            ZStack {
                                                Design.gradient(for: Categories.color(for: item.category))
                                                Image(systemName: Categories.icon(for: item.category))
                                                    .font(.system(size: 34, weight: .semibold))
                                                    .foregroundStyle(.white.opacity(0.92))
                                            }
                                            .frame(width: 148, height: 96)
                                        }
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Label(item.location.isEmpty ? item.category : item.location,
                                                  systemImage: "mappin.and.ellipse")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        .padding(10)
                                    }
                                    .frame(width: 148, alignment: .leading)
                                    .glassCard(corner: 18)
                                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 16)
                    }
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } header: {
                    SectionHeader(title: "最近记录")
                        .padding(.horizontal, 4)
                        .textCase(nil)
                }
            }
            if !store.drafts.isEmpty && query.isEmpty {
                Section {
                    ForEach(store.drafts) { draft in
                        NavigationLink {
                            ItemEditView(existing: draft)
                        } label: {
                            HStack(spacing: 12) {
                                IconTile(systemImage: "tray.and.arrow.down.fill",
                                         size: 44, color: .orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(draft.name)
                                        .font(.subheadline.weight(.semibold))
                                    Text("极速拍草稿，点开确认名字和位置")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    SectionHeader(title: "待确认草稿", subtitle: "\(store.drafts.count) 件拍了还没确认")
                        .padding(.horizontal, 4)
                        .textCase(nil)
                }
            }
            Section {
                ForEach(Array(filtered.enumerated()), id: \.element.id) { index, item in
                    NavigationLink {
                        ItemDetailView(itemID: item.id)
                    } label: {
                        ItemRow(item: item)
                    }
                    .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .softAppear(delay: min(Double(index) * 0.04, 0.3))
                }
                .onDelete { offsets in
                    store.delete(at: offsets, in: filtered)
                }
            } header: {
                if query.isEmpty {
                    SectionHeader(title: categoryFilter ?? roomFilter ?? "全部物品",
                                  subtitle: "\(filtered.count) 件")
                        .padding(.horizontal, 4)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .pageGlow()
    }

    /// Hero 卡：品牌渐变 + 统计 + 两个核心动作一步直达（步数不变）
    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("东西放哪，拍一下就记住")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text("已记 \(store.items.count) 件 · \(store.commonLocations.count) 个位置\(store.drafts.isEmpty ? "" : " · \(store.drafts.count) 件待确认")")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(10)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            HStack(spacing: 10) {
                Button {
                    showingPhotoAdd = true
                } label: {
                    Label("拍照记", systemImage: "camera.fill")
                        .font(.headline)
                        .foregroundStyle(Design.brandDeep)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.pressable)
                Button {
                    assistantQuestion = ""
                    showingAssistant = true
                } label: {
                    Label("说话记 / 找", systemImage: "mic.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.20), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.45), lineWidth: 0.5))
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(18)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Design.heroGradient)
                Circle()
                    .fill(.white.opacity(0.14))
                    .frame(width: 190, height: 190)
                    .blur(radius: 36)
                    .offset(x: 130, y: -80)
                Circle()
                    .fill(Design.warm.opacity(0.28))
                    .frame(width: 130, height: 130)
                    .blur(radius: 40)
                    .offset(x: -140, y: 80)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .shadow(color: Design.brandDeep.opacity(0.35), radius: 16, y: 8)
        .softAppear()
    }

    // 语音入口已合并到全局悬浮助手球（AssistantBall），此处不再重复悬浮按钮





 
 
    /// 意图判断：问句找物，陈述句记录；拿不准按找物（不会误存记录）
 
    /// 陈述句记录：AI 拆名/位置/分类（无 Key 本地拆），存草稿打开确认页
 
    /// 极速拍照记：拍完直接存草稿，AI 后台补名/位置，事后在草稿区确认
    private func quickCapture(_ image: UIImage) {
        var media: [MediaRef] = []
        if let ref = store.savePhoto(image) { media = [ref] }
        let stamp = Date().formatted(date: .abbreviated, time: .shortened)
        let draft = Item(name: "待确认 \(stamp)", media: media, isDraft: true)
        store.add(draft)
        guard AIConfig.isConfigured else { return }
        Task {
            if let result = try? await AIService.recognize(image: image) {
                await MainActor.run {
                    guard var current = store.items.first(where: { $0.id == draft.id }) else { return }
                    if !result.name.isEmpty { current.name = result.name }
                    if !result.location.isEmpty { current.location = result.location }
                    if !result.category.isEmpty {
                        current.category = result.category
                        store.addCategory(result.category)
                    }
                    current.keywords = result.keywords
                    store.update(current)
                }
            }
        }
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
                    Chip(title: category, selected: categoryFilter == category,
                         dotColor: Categories.color(for: category)) {
                        categoryFilter = categoryFilter == category ? nil : category
                    }
                }
                if !store.rooms.isEmpty {
                    Divider().frame(height: 20)
                    ForEach(store.rooms, id: \.self) { room in
                        Chip(title: room, selected: roomFilter == room) {
                            roomFilter = roomFilter == room ? nil : room
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: 20) {
                heroCard
                VStack(spacing: 12) {
                    featureRow("camera.fill", .blue, "拍一下就记好",
                               "拍下放在哪，说一句就行，不用打字")
                    featureRow("mic.fill", .purple, "说话就能找",
                               "问一句「护照在哪」，直接告诉你位置")
                    featureRow("square.grid.2x2.fill", .orange, "自动归类",
                               "证件、数码、家居…日常琐碎都有大类")
                }
                Button {
                    showingPhotoAdd = true
                } label: {
                    Label("拍照记第一件", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.brandPrimary)
            }
            .padding(16)
        }
        .pageGlow()
    }

    private func featureRow(_ icon: String, _ color: Color,
                            _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 14) {
            IconTile(systemImage: icon, size: 48, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .glassCard(corner: 18, tint: color)
        .softAppear()
    }
}

struct ItemRow: View {
    let item: Item

    private var categoryColor: Color { Categories.color(for: item.category) }

    var body: some View {
        HStack(spacing: 13) {
            if let cover = item.cover {
                MediaThumb(ref: cover, corner: 16)
                    .frame(width: 62, height: 62)
            } else {
                IconTile(systemImage: Categories.icon(for: item.category),
                         size: 62, color: categoryColor)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if item.quantity > 1 {
                        Text("×\(item.quantity)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    if item.isDraft {
                        Text("草稿")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.18), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                if !item.location.isEmpty {
                    Label(item.location, systemImage: "mappin.and.ellipse")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(categoryColor)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(categoryColor.opacity(0.12), in: Capsule())
                } else {
                    Text("还没记位置")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 5) {
                    Circle().fill(categoryColor).frame(width: 6, height: 6)
                    Text("\(Categories.groupName(for: item.category)) · \(item.category)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 5) {
                if item.status != .inPlace {
                    Label(item.status.rawValue, systemImage: item.status.icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
                if item.isLowStock {
                    Label("补货", systemImage: "cart.badge.plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                } else if item.isExpired {
                    Label("已过期", systemImage: "calendar.badge.exclamationmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                } else if item.expiresSoon {
                    Label("快过期", systemImage: "calendar.badge.clock")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
                if item.media.count > 1 {
                    Label("\(item.media.count)", systemImage: "photo.on.rectangle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .glassCard(corner: 18, tint: categoryColor)
        .opacity(item.status == .inPlace ? 1 : 0.6)
    }
}



struct RoomGroup: Identifiable {
    let room: String
    let items: [Item]
    var id: String { room }
    var covers: [Item] { Array(items.filter { $0.cover != nil }.prefix(3)) }
}

/// 房间景观卡：大字房间名 + 件数 + 倾斜叠放的物品照片卡 + 山影岛台，
/// 借参考图的氛围与层次，素材全是用户自己的物品照片。左右交替排布。
struct RoomLandscapeCard: View {
    @ObservedObject private var theme = ThemeSettings.shared
    @Environment(\.colorScheme) private var scheme
    let group: RoomGroup
    let mirrored: Bool
    let selected: Bool
    let action: () -> Void

    private var tint: Color {
        let palette: [Color] = [Design.brand, .teal, .indigo, .orange,
                                .purple, .green, .pink, .blue]
        let hash = group.room.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[hash % palette.count]
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                background
                HStack(alignment: .center, spacing: 8) {
                    if mirrored { photoStack; Spacer(minLength: 0); titleBlock }
                    else { titleBlock; Spacer(minLength: 0); photoStack }
                }
                .padding(20)
            }
            .frame(height: 196)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(selected ? Design.buttonColor : Color.white.opacity(0.35),
                                  lineWidth: selected ? 2.5 : 0.5)
            )
            .shadow(color: tint.opacity(scheme == .dark ? 0.35 : 0.22),
                    radius: 16, y: 8)
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.pressable)
        .softAppear()
        .accessibilityLabel("\(group.room)，\(group.items.count) 件")
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: scheme == .dark
                    ? [tint.opacity(0.55), Color(red: 0.06, green: 0.09, blue: 0.15)]
                    : [tint.opacity(0.30), Color.white.opacity(0.65)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            MountainShape(seed: 0.35, height: 0.6)
                .fill(tint.opacity(scheme == .dark ? 0.35 : 0.22))
                .frame(height: 110)
                .frame(maxHeight: .infinity, alignment: .bottom)
            MountainShape(seed: 0.75, height: 0.45)
                .fill(tint.opacity(scheme == .dark ? 0.45 : 0.30))
                .frame(height: 80)
                .frame(maxHeight: .infinity, alignment: .bottom)
            Ellipse()
                .fill(Color.white.opacity(scheme == .dark ? 0.06 : 0.45))
                .frame(width: 240, height: 46)
                .blur(radius: 16)
                .offset(x: mirrored ? -90 : 90, y: -62)
        }
    }

    private var titleBlock: some View {
        VStack(alignment: mirrored ? .trailing : .leading, spacing: 6) {
            Text(group.room)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(mirrored ? .trailing : .leading)
            Text("\(group.items.count) 件物品")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            if selected {
                Label("正在看这里", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Design.buttonGradient, in: Capsule())
            }
        }
        .frame(maxWidth: 150, alignment: mirrored ? .trailing : .leading)
    }

    /// 倾斜叠放的照片卡：白边、微旋转、错落偏移，像散落的相片
    private var photoStack: some View {
        ZStack {
            if group.covers.isEmpty {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Design.gradient(for: tint))
                    Image(systemName: "house.fill")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .frame(width: 118, height: 140)
                .padding(5)
                .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .rotationEffect(.degrees(mirrored ? 4 : -4))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
            } else {
                ForEach(Array(group.covers.enumerated()), id: \.element.id) { index, item in
                    tiltedPhoto(item: item, index: index)
                }
            }
        }
        .frame(width: 168, height: 164)
    }

    private func tiltedPhoto(item: Item, index: Int) -> some View {
        let angles: [Double] = [-7, 5, -2]
        let offsets: [(CGFloat, CGFloat)] = [(-34, 10), (30, -8), (0, 22)]
        let angle = angles[index % angles.count] * (mirrored ? -1 : 1)
        let offset = offsets[index % offsets.count]
        return VStack(spacing: 0) {
            if let cover = item.cover {
                MediaThumb(ref: cover, corner: 16)
                    .frame(width: 104, height: 118)
                    .clipped()
            }
            Text(item.name)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .padding(.vertical, 5)
                .padding(.horizontal, 6)
        }
        .frame(width: 104)
        .padding(5)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.20), radius: 12, y: 6)
        .rotationEffect(.degrees(angle))
        .offset(x: offset.0 * (mirrored ? -1 : 1), y: offset.1)
        .zIndex(Double(index))
    }
}

struct BoxRoute: Identifiable {
    let location: String
    var id: String { location }
}
