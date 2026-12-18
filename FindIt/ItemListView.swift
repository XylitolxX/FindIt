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
    @State private var sceneGroup: RoomGroup?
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
            .fullScreenCover(item: $sceneGroup) { group in
                RoomSceneView(group: group) {
                    withAnimation(Design.fade) {
                        roomFilter = group.room
                        categoryFilter = nil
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
                                sceneGroup = group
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
            VStack(spacing: 18) {
                heroCard
                // 空状态只留拟物氛围，不摆假房间卡；记了第一件，真实房间才出现
                RoomArtImage(name: "room-living")
                    .frame(height: 340)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 18, y: 10)
                    .accessibilityHidden(true)
                VStack(spacing: 6) {
                    Text("记下第一件，这里就会按房间长出来")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text("拍下放哪，说一句就行")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
            .padding(.bottom, 30)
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
    @State private var showingScenePicker = false
    @State private var artVersion = 0
    @State private var pressed = false
    @State private var tapCount = 0

    private var tint: Color {
        let palette: [Color] = [Design.brand, .teal, .indigo, .orange,
                                .purple, .green, .pink, .blue]
        let hash = group.room.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[hash % palette.count]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 3D 微缩岛台浮在山水背景上，左右交替
            RoomArtImage(name: RoomArt.name(for: group.room))
                .id(artVersion)
                .frame(height: 360)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(
                    LinearGradient(colors: [.black.opacity(0.28), .clear,
                                            .black.opacity(0.30)],
                                   startPoint: .top, endPoint: .bottom)
                        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous)))
                .shadow(color: .black.opacity(0.20), radius: 20, y: 12)
            VStack(alignment: mirrored ? .trailing : .leading, spacing: 0) {
                HStack(alignment: .top) {
                    if mirrored { Spacer() }
                    titleBlock
                    if !mirrored { Spacer() }
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom) {
                    if mirrored { Spacer() }
                    photoStack
                    if !mirrored { Spacer() }
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 10)
        }
        .frame(height: 360)
        .scaleEffect(x: pressed ? 1.025 : 1, y: pressed ? 0.945 : 1, anchor: .bottom)
        .overlay { LiquidHighlight(active: pressed, corner: 30) }
        .animation(.spring(response: 0.42, dampingFraction: 0.55), value: pressed)
        .contentShape(Rectangle())
        .onTapGesture {
            tapCount += 1
            action()
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressed = true }
                .onEnded { _ in pressed = false }
        )
        .sensoryFeedback(.impact(weight: .medium), trigger: tapCount)
        .overlay(alignment: .topTrailing) {
            Button {
                showingScenePicker = true
            } label: {
                Label("换场景", systemImage: "photo.on.rectangle.angled")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.4), lineWidth: 0.5))
            }
            .padding(.top, 2)
        }
        .softAppear()
        .accessibilityLabel("\(group.room)，\(group.items.count) 件")
        .sheet(isPresented: $showingScenePicker) {
            ScenePickerView(room: group.room) {
                artVersion += 1
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: mirrored ? .trailing : .leading, spacing: 6) {
            Text(group.room)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 10, y: 3)
                .lineLimit(2)
                .multilineTextAlignment(mirrored ? .trailing : .leading)
            Text("\(group.items.count) 件物品")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.9))
                .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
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


/// 拟物微缩房间景观素材（黏土岛台风），按房间名自动匹配专属场景，
/// 自定义房间可在房间卡上手动换场景（本地保存）。
enum RoomArt {
    /// 场景按家庭空间分类组织，分类下选具体场景
    static let sceneGroups: [(group: String, scenes: [(name: String, art: String)])] = [
        ("起居", [("客厅", "room-living"), ("玄关", "room-entryway"),
                  ("阳台", "room-balcony"), ("餐厅", "room-dining"),
                  ("影音室", "room-theater"), ("茶室", "room-tea"),
                  ("宠物房", "room-pet")]),
        ("睡眠", [("卧室", "room-bedroom"), ("儿童房", "room-kids"),
                  ("衣帽间", "room-closet"), ("老人房", "room-elderly")]),
        ("厨卫", [("厨房", "room-kitchen"), ("卫生间", "room-bathroom"), ("洗衣房", "room-laundry")]),
        ("收纳", [("储物间", "room-storage"), ("地下室", "room-basement"),
                  ("阁楼", "room-attic")]),
        ("工作学习", [("书房", "room-study"), ("办公室", "room-office")]),
        ("户外车库", [("车库", "room-garage"), ("花园", "room-garden"),
                      ("健身房", "room-gym"), ("客房", "room-guest")]),
        ("非家庭", [("宿舍", "room-dorm"), ("酒店", "room-hotel"),
                    ("车内", "room-car"), ("仓库", "room-warehouse"),
                    ("店铺", "room-shop"), ("教室", "room-classroom"),
                    ("咖啡角", "room-cafe"), ("化妆间", "room-makeup")]),
    ]
    static var scenes: [(name: String, art: String)] {
        sceneGroups.flatMap { $0.scenes }
    }

    private static let overrideKey = "roomArtOverrides"

    static func override(for room: String) -> String? {
        let dict = UserDefaults.standard.dictionary(forKey: overrideKey) as? [String: String]
        return dict?[room]
    }

    static func setOverride(_ art: String?, for room: String) {
        var dict = UserDefaults.standard.dictionary(forKey: overrideKey) as? [String: String] ?? [:]
        if let art { dict[room] = art } else { dict.removeValue(forKey: room) }
        UserDefaults.standard.set(dict, forKey: overrideKey)
    }

    static func name(for room: String) -> String {
        if let custom = override(for: room) { return custom }
        let rules: [([String], String)] = [
            (["书", "学习"], "room-study"),
            (["客房"], "room-guest"),
            (["卧", "睡"], "room-bedroom"),
            (["厨房"], "room-kitchen"),
            (["卫", "浴", "洗手", "厕"], "room-bathroom"),
            (["阳台", "露台"], "room-balcony"),
            (["储物", "杂物", "库房"], "room-storage"),
            (["车库", "停车"], "room-garage"),
            (["办公", "工位", "公司"], "room-office"),
            (["玄关", "门口", "鞋柜"], "room-entryway"),
            (["儿童", "宝宝", "孩子"], "room-kids"),
            (["衣帽", "衣柜"], "room-closet"),
            (["地下"], "room-basement"),
            (["阁楼", "顶楼"], "room-attic"),
            (["健身", "运动"], "room-gym"),
            (["花园", "庭院", "院子"], "room-garden"),
            (["餐厅"], "room-dining"),
            (["老人", "父母"], "room-elderly"),
            (["洗衣"], "room-laundry"),
            (["影音", "电影"], "room-theater"),
            (["茶室", "茶房"], "room-tea"),
            (["宠物", "猫房", "狗窝"], "room-pet"),
            (["储藏"], "room-storage"),
            (["宿舍"], "room-dorm"),
            (["酒店", "宾馆", "民宿"], "room-hotel"),
            (["车内", "后备箱", "车里"], "room-car"),
            (["仓库"], "room-warehouse"),
            (["店铺", "店里", "门店"], "room-shop"),
            (["教室", "课堂"], "room-classroom"),
            (["咖啡"], "room-cafe"),
            (["化妆间"], "room-makeup"),
            (["露台"], "room-balcony"),
        ]
        for (keys, art) in rules where keys.contains(where: { room.contains($0) }) {
            return art
        }
        return "room-living"
    }
}


/// 家具容器拟物素材：位置层级每一级按名称自动匹配，未知给通用储物
enum FurnitureArt {
    static func name(for container: String) -> String {
        let rules: [([String], String)] = [
            (["首饰盒", "珠宝盒"], "furn-jewelry"),
            (["药箱", "医药箱"], "furn-medicine"),
            (["工具箱"], "furn-toolbox"),
            (["行李箱", "拉杆箱"], "furn-suitcase"),
            (["背包", "书包", "双肩包"], "furn-backpack"),
            (["文件柜", "档案柜"], "furn-filecabinet"),
            (["酒柜"], "furn-winecabinet"),
            (["梳妆台", "化妆台"], "furn-vanity"),
            (["电视柜"], "furn-tvstand"),
            (["鞋柜", "鞋架"], "furn-shoecabinet"),
            (["餐桌"], "furn-diningtable"),
            (["茶几"], "furn-coffeetable"),
            (["保险箱", "保险柜"], "furn-safe"),
            (["冰箱", "冰柜"], "furn-fridge"),
            (["床头柜"], "furn-nightstand"),
            (["衣柜", "衣橱"], "furn-wardrobe"),
            (["书架", "书柜"], "furn-bookshelf"),
            (["抽屉"], "furn-drawer"),
            (["储物箱", "收纳箱", "盒子", "箱子", "篮"], "furn-box"),
            (["桌", "台面", "茶几"], "furn-table"),
            (["柜", "货架", "架子", "橱"], "furn-cabinet"),
        ]
        for (keys, art) in rules where keys.contains(where: { container.contains($0) }) {
            return art
        }
        return "furn-generic"
    }

    /// 从完整位置串取最后一级容器名匹配
    static func name(forLocation location: String) -> String {
        let parts = location.split(whereSeparator: { ">／/·".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard parts.count > 1, let last = parts.last else {
            return RoomArt.name(for: location)
        }
        return name(for: last)
    }
}

struct RoomArtImage: View {
    let name: String
    var body: some View {
        if let image = Self.load(name) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Design.heroGradient
        }
    }
    private static var cache: [String: UIImage] = [:]
    private static func load(_ name: String) -> UIImage? {
        if let cached = cache[name] { return cached }
        let path = Bundle.main.path(forResource: name, ofType: "png")
            ?? Bundle.main.path(forResource: name, ofType: "png", inDirectory: "RoomArt")
        if let path, let image = UIImage(contentsOfFile: path) {
            cache[name] = image
            return image
        }
        // 素材以 .png.b64 入包（JPEG 字节），运行时解码
        let b64Path = Bundle.main.path(forResource: name + ".png", ofType: "b64")
            ?? Bundle.main.path(forResource: name + ".png", ofType: "b64", inDirectory: "RoomArt")
        guard let b64Path,
              let text = try? String(contentsOfFile: b64Path, encoding: .utf8),
              let data = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let image = UIImage(data: data) else { return nil }
        cache[name] = image
        return image
    }
}

/// 岛台图四边羽化，融进白底，像参考图那样浮在页面上
struct FeatherMask: ViewModifier {
    func body(content: Content) -> some View {
        // 白色圆角形 + 模糊做四边羽化（旧版用黑色渐变 luminanceToAlpha，
        // 黑色亮度为 0，整张岛台被蒙没了）
        content.mask(
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .fill(.white)
                .padding(16)
                .blur(radius: 16)
        )
    }
}

extension View {
    func feathered() -> some View { modifier(FeatherMask()) }
}

struct ScenePickerView: View {
    @Environment(\.dismiss) private var dismiss
    let room: String
    let onChange: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(RoomArt.sceneGroups, id: \.group) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(group.group)
                                .font(.title3.weight(.bold))
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                                GridItem(.flexible(), spacing: 12)],
                                      spacing: 12) {
                                ForEach(group.scenes, id: \.art) { scene in
                                    sceneTile(scene)
                                }
                            }
                        }
                    }
                }
                .padding(16)
                Button("恢复自动匹配") {
                    RoomArt.setOverride(nil, for: room)
                    onChange()
                    dismiss()
                }
                .font(.subheadline.weight(.semibold))
                .padding(.bottom, 24)
            }
            .navigationTitle("「\(room)」的场景")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func sceneTile(_ scene: (name: String, art: String)) -> some View {
        Button {
            RoomArt.setOverride(scene.art, for: room)
            onChange()
            dismiss()
        } label: {
            ZStack(alignment: .bottomLeading) {
                RoomArtImage(name: scene.art)
                    .frame(height: 150)
                    .clipped()
                Text(scene.name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 1)
                    .padding(10)
                if RoomArt.name(for: room) == scene.art {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white, Design.buttonColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity,
                               alignment: .topTrailing)
                        .padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        RoomArt.name(for: room) == scene.art
                            ? Design.buttonColor : Color.white.opacity(0.3),
                        lineWidth: RoomArt.name(for: room) == scene.art ? 2.5 : 0.5))
        }
        .buttonStyle(.pressable)
    }
}


/// 场景库：预览全部场景拟物，点任意场景开门沉浸、点容器弹出，
/// 不依赖已有物品。主页不摆假房间，体验入口放这里。
struct SceneLibraryView: View {
    @EnvironmentObject var store: Store
    @State private var preview: RoomGroup?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("点任意场景，开门进去看看；里面的抽屉柜子也能点开。记了东西后，你的房间会自动长成这样。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(RoomArt.sceneGroups, id: \.group) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.group)
                            .font(.title3.weight(.bold))
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                            GridItem(.flexible(), spacing: 12)],
                                  spacing: 12) {
                            ForEach(group.scenes, id: \.art) { scene in
                                Button {
                                    preview = RoomGroup(
                                        room: scene.name,
                                        items: store.items.filter { $0.room == scene.name })
                                } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        RoomArtImage(name: scene.art)
                                            .frame(height: 150)
                                            .clipped()
                                        Text(scene.name)
                                            .font(.headline.weight(.bold))
                                            .foregroundStyle(.white)
                                            .shadow(color: .black.opacity(0.45), radius: 6, y: 1)
                                            .padding(10)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .pageGlow()
        .navigationTitle("场景库")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $preview) { group in
            RoomSceneView(group: group) {}
        }
    }
}

/// 房间沉浸式场景：全屏电影级场景 + 镜头推进/视差 + 场景内陈列热点可点，
/// 点任意容器 3D 弹出里面物品。场景库预览与真实房间共用。
struct RoomSceneView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    let group: RoomGroup
    let onFilter: () -> Void
    @State private var appeared = false
    @State private var doorOpen = false
    @State private var popupContainer: ContainerRoute?
    @State private var dragOffset: CGSize = .zero
    @State private var tapCount = 0
    @State private var layout: RoomLayout?
    @State private var showingScan = false
    @State private var showingUnsupported = false
    @State private var assignFurniture: LayoutElement?

    private var containers: [(name: String, items: [Item])] {
        if group.items.isEmpty {
            return [("抽屉", []), ("柜子", []), ("储物箱", []), ("书架", [])]
        }
        var map: [String: [Item]] = [:]
        var order: [String] = []
        for item in group.items {
            let parts = item.location.split(whereSeparator: { ">／/·".contains($0) })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let key = parts.count > 1 ? parts.dropFirst().joined(separator: " › ") : "整个\(group.room)"
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(item)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    // 陈列热点在场景画面中的落点（相对坐标），轮换使用
    private static let hotspots: [(x: CGFloat, y: CGFloat)] = [
        (0.26, 0.42), (0.72, 0.38), (0.50, 0.62),
        (0.22, 0.68), (0.78, 0.66), (0.50, 0.30),
    ]

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 0) {
                        immersiveStage(height: geo.size.height)
                        displaySection
                    }
                }
                .scrollIndicators(.hidden)
            }
            .background(Color.black)
            .ignoresSafeArea(edges: .top)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(9)
                            .liquidGlass(corner: 20)
                    }
                }
            }
            .overlay {
                if let route = popupContainer {
                    ContainerPopupView(name: route.name, items: route.items) {
                        withAnimation(Design.liquid) { popupContainer = nil }
                    }
                    .transition(.scale(scale: 0.35, anchor: .bottom)
                        .combined(with: .opacity))
                }
            }
            .animation(Design.liquid, value: popupContainer?.name)
            .fullScreenCover(isPresented: $showingScan) {
                RoomScanView(room: group.room) { saved in
                    layout = saved
                }
            }
            .sheet(item: $assignFurniture) { furniture in
                AssignItemView(room: group.room, furniture: furniture.name)
            }
            .alert("这台设备没有雷达", isPresented: $showingUnsupported) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("3D 扫描需要带 LiDAR 雷达的 iPhone Pro / iPad Pro。没有雷达也能照常用场景陈列记东西。")
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: tapCount)
            .onAppear {
                layout = RoomLayoutStore.load(room: group.room)
                withAnimation(.spring(response: 1.1, dampingFraction: 0.92)) {
                    appeared = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    withAnimation(.spring(response: 1.0, dampingFraction: 0.8)) {
                        doorOpen = true
                    }
                }
            }
        }
    }

    /// 全屏场景舞台：电影级画面 + 镜头缓慢推进 + 拖动视差 + 氛围暗角
    private func immersiveStage(height: CGFloat) -> some View {
        AnyView(ZStack {
            // 场景画面：开门后镜头推进，持续缓慢呼吸缩放
            RoomArtImage(name: RoomArt.name(for: group.room))
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .clipped()
                .scaleEffect(appeared ? 1.12 : 1.45)
                .offset(x: dragOffset.width * 0.04, y: dragOffset.height * 0.03)
                .blur(radius: doorOpen ? 0 : 3)
                .animation(.easeInOut(duration: 7).repeatForever(autoreverses: true),
                           value: appeared)
            // 电影氛围：上下暗角 + 暖光晕
            LinearGradient(colors: [.black.opacity(0.55), .clear, .clear,
                                    .black.opacity(0.72)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color.orange.opacity(0.16), .clear],
                           center: .init(x: 0.5, y: 0.35),
                           startRadius: 40, endRadius: 420)
                .blendMode(.screen)
                .allowsHitTesting(false)
            // 场景内陈列热点：点哪开哪
            GeometryReader { stage in
                ForEach(Array(containers.prefix(6).enumerated()),
                        id: \.element.name) { index, container in
                    let spot = Self.hotspots[index % Self.hotspots.count]
                    hotspotButton(container: container, index: index)
                        .position(x: stage.size.width * spot.x,
                                  y: stage.size.height * spot.y)
                        .opacity(doorOpen ? 1 : 0)
                        .scaleEffect(doorOpen ? 1 : 0.4)
                        .animation(.spring(response: 0.55, dampingFraction: 0.6)
                            .delay(0.55 + Double(index) * 0.12), value: doorOpen)
                }
            }
            // 标题压在画面底部，像电影字幕
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                Text(group.room)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 14, y: 4)
                Text(group.items.isEmpty
                     ? "点画面里的抽屉、柜子试试 · 向下滑动看陈列"
                     : "\(group.items.count) 件物品 · \(containers.count) 个收纳位置 · 点画面里的陈列打开")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 2)
                Image(systemName: "chevron.compact.down")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.bottom, 34)
            .opacity(doorOpen ? 1 : 0)
            .offset(y: doorOpen ? 0 : 24)
            .animation(.spring(response: 0.7, dampingFraction: 0.85).delay(0.45),
                       value: doorOpen)
            // 开门：双扇门 3D 转开，镜头随之推进
            HStack(spacing: 0) {
                doorPanel(isLeft: true, height: height)
                doorPanel(isLeft: false, height: height)
            }
            .opacity(doorOpen ? 0 : 1)
            .allowsHitTesting(false)
        }
        .frame(height: height)
        .clipped()
        .gesture(
            DragGesture()
                .onChanged { dragOffset = $0.translation }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                        dragOffset = .zero
                    }
                }
        ))
    }

    private func hotspotButton(container: (name: String, items: [Item]),
                               index: Int) -> some View {
        Button {
            tapCount += 1
            withAnimation(Design.liquid) {
                popupContainer = ContainerRoute(name: container.name, items: container.items)
            }
        } label: {
            HStack(spacing: 7) {
                ZStack {
                    Circle().fill(.white.opacity(0.35))
                        .frame(width: 30, height: 30)
                        .scaleEffect(appeared ? 1.35 : 1)
                        .opacity(appeared ? 0 : 0.7)
                        .animation(.easeOut(duration: 1.6)
                            .repeatForever(autoreverses: false)
                            .delay(Double(index) * 0.3), value: appeared)
                    Circle().fill(.white)
                        .frame(width: 11, height: 11)
                        .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
                }
                Text(container.items.isEmpty
                     ? container.name
                     : "\(container.name) · \(container.items.count)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .liquidGlass(corner: 24)
            .shadow(color: .black.opacity(0.35), radius: 12, y: 5)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("打开\(container.name)")
    }

    /// 陈列区：每个容器整卡可点（大图+标题），物品卡各自可点
    private var displaySection: some View {
        VStack(spacing: 20) {
            layoutSection
            ForEach(Array(containers.enumerated()), id: \.element.name) { index, container in
                VStack(spacing: 0) {
                    Button {
                        tapCount += 1
                        withAnimation(Design.liquid) {
                            popupContainer = ContainerRoute(name: container.name,
                                                            items: container.items)
                        }
                    } label: {
                        ZStack(alignment: .bottomLeading) {
                            RoomArtImage(name: FurnitureArt.name(for: container.name))
                                .frame(height: 230)
                                .frame(maxWidth: .infinity)
                                .clipped()
                            LinearGradient(colors: [.clear, .black.opacity(0.62)],
                                           startPoint: .center, endPoint: .bottom)
                            HStack(alignment: .bottom) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(container.name)
                                        .font(.title2.weight(.bold))
                                        .foregroundStyle(.white)
                                    Text(container.items.isEmpty
                                         ? "点开看看"
                                         : "里面有 \(container.items.count) 件 · 点开")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white.opacity(0.85))
                                }
                                Spacer()
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(9)
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                            .padding(16)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    if !container.items.isEmpty {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                            GridItem(.flexible(), spacing: 12)],
                                  spacing: 12) {
                            ForEach(container.items) { item in
                                itemCard(item)
                            }
                        }
                        .padding(14)
                    }
                }
                .background(Color(.secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .shadow(color: .black.opacity(0.16), radius: 16, y: 8)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 26)
                .animation(Design.fade.delay(0.1 + Double(index) * 0.07), value: appeared)
            }
            if !group.items.isEmpty {
                Button {
                    onFilter()
                    dismiss()
                } label: {
                    Label("在列表里只看\(group.room)",
                          systemImage: "line.3.horizontal.decrease.circle.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.brandPrimary)
            }
        }
        .padding(16)
        .padding(.bottom, 40)
        .background(Color(.systemBackground))
    }

    /// 雷达真实布局：俯视图 + 家具可点开/挂物品；没扫过给扫描入口
    private var layoutSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("真实布局")
                        .font(.title3.weight(.bold))
                    Text(layout == nil
                         ? "用苹果雷达扫一圈，AI 生成墙、门窗和家具的真实位置"
                         : "雷达扫描生成 · 点家具看里面，或把物品挂上去")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if layout != nil {
                    Button(role: .destructive) {
                        RoomLayoutStore.delete(room: group.room)
                        layout = nil
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption.weight(.bold))
                            .padding(9)
                            .background(Color(.secondarySystemBackground), in: Circle())
                    }
                }
            }
            if let layout {
                RoomLayoutPlanView(layout: layout) { furniture in
                    tapCount += 1
                    popupContainer = ContainerRoute(
                        name: furniture.name,
                        items: store.items.filter {
                            $0.room == group.room && $0.location.contains(furniture.name)
                        })
                }
                if !layout.furniture.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(layout.furniture) { furniture in
                                Button {
                                    assignFurniture = furniture
                                } label: {
                                    Label("挂到\(furniture.name)",
                                          systemImage: "pin.fill")
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color(.secondarySystemBackground),
                                                    in: Capsule())
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                    }
                }
            }
            Button {
                if RoomScanSupport.isSupported {
                    showingScan = true
                } else {
                    showingUnsupported = true
                }
            } label: {
                Label(layout == nil ? "雷达扫描这个房间" : "重新扫描",
                      systemImage: "lidar.viewfinder")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.brandPrimary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func itemCard(_ item: Item) -> some View {
        NavigationLink {
            ItemDetailView(itemID: item.id)
        } label: {
            VStack(spacing: 0) {
                if let cover = item.cover {
                    MediaThumb(ref: cover, corner: 16)
                        .frame(height: 118)
                        .frame(maxWidth: .infinity)
                        .clipped()
                } else {
                    ZStack {
                        Design.gradient(for: Categories.color(for: item.category))
                        Image(systemName: Categories.icon(for: item.category))
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .frame(height: 118)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(item.category)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .background(Color(.systemBackground),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
        }
        .buttonStyle(.pressable)
    }

    private func doorPanel(isLeft: Bool, height: CGFloat) -> some View {
        ZStack(alignment: isLeft ? .trailing : .leading) {
            LinearGradient(
                colors: [Color(red: 0.30, green: 0.22, blue: 0.16),
                         Color(red: 0.18, green: 0.13, blue: 0.09)],
                startPoint: .leading, endPoint: .trailing)
            VStack(spacing: 22) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(0.14), lineWidth: 2)
                        .frame(height: height * 0.24)
                        .padding(.horizontal, 26)
                }
            }
            Circle()
                .fill(Color(red: 0.85, green: 0.68, blue: 0.35))
                .frame(width: 18, height: 18)
                .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                .padding(isLeft ? .trailing : .leading, 18)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .rotation3DEffect(
            .degrees(doorOpen ? (isLeft ? -86 : 86) : 0),
            axis: (x: 0, y: 1, z: 0),
            anchor: isLeft ? .leading : .trailing,
            perspective: 0.6)
        .shadow(color: .black.opacity(0.4), radius: 16, x: isLeft ? 8 : -8)
    }
}


struct ContainerRoute: Identifiable {
    let name: String
    let items: [Item]
    var id: String { name }
}

/// 容器点击弹出：液态玻璃面板从场景里长出（形变+高光），
/// 家具大图 3D 弹性弹出 + 里面物品逐张弹入；点背景/关闭缩回。
struct ContainerPopupView: View {
    let name: String
    let items: [Item]
    var onClose: () -> Void = {}
    @State private var popped = false
    @Namespace private var glassNS

    var body: some View {
        ZStack {
            Color.black.opacity(popped ? 0.45 : 0)
                .ignoresSafeArea()
                .onTapGesture { onClose() }
            LiquidGlassContainer(spacing: 26) {
                VStack(spacing: 0) {
                    ZStack(alignment: .bottomLeading) {
                        RoomArtImage(name: FurnitureArt.name(for: name))
                            .frame(height: 330)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .scaleEffect(x: popped ? 1.05 : 0.55,
                                         y: popped ? 1.05 : 0.80, anchor: .bottom)
                            .blur(radius: popped ? 0 : 10)
                            .rotation3DEffect(.degrees(popped ? 0 : 18),
                                              axis: (x: 1, y: 0, z: 0),
                                              perspective: 0.55)
                        LinearGradient(colors: [.clear, .black.opacity(0.66)],
                                       startPoint: .center, endPoint: .bottom)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(name)
                                .font(.system(size: 36, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text(items.isEmpty ? "记了东西放这里，就会陈列出来"
                                               : "里面有 \(items.count) 件")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.88))
                        }
                        .padding(20)
                        .opacity(popped ? 1 : 0)
                        .offset(y: popped ? 0 : 22)
                    }
                    .frame(height: 330)
                    .clipped()
                    if items.isEmpty {
                        Text("还是空的，拍一件放进来吧")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 26)
                    } else {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                                GridItem(.flexible(), spacing: 12)],
                                      spacing: 12) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                    NavigationLink {
                                        ItemDetailView(itemID: item.id)
                                    } label: {
                                        VStack(spacing: 0) {
                                            if let cover = item.cover {
                                                MediaThumb(ref: cover, corner: 16)
                                                    .frame(height: 104)
                                                    .frame(maxWidth: .infinity)
                                                    .clipped()
                                            } else {
                                                ZStack {
                                                    Design.gradient(for: Categories.color(for: item.category))
                                                    Image(systemName: Categories.icon(for: item.category))
                                                        .font(.system(size: 32, weight: .semibold))
                                                        .foregroundStyle(.white.opacity(0.92))
                                                }
                                                .frame(height: 104)
                                            }
                                            Text(item.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .padding(10)
                                        }
                                        .background(Color(.secondarySystemBackground),
                                                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                                        .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
                                    }
                                    .buttonStyle(.pressable)
                                    .opacity(popped ? 1 : 0)
                                    .scaleEffect(x: popped ? 1 : 0.6, y: popped ? 1 : 0.78,
                                                 anchor: .bottom)
                                    .animation(Design.liquid
                                        .delay(0.16 + Double(index) * 0.06), value: popped)
                                }
                            }
                            .padding(16)
                        }
                        .frame(maxHeight: 300)
                    }
                }
                .background(Color(.systemBackground).opacity(0.92))
                .clipShape(RoundedRectangle(cornerRadius: popped ? 38 : 60,
                                            style: .continuous))
                .liquidGlass(corner: popped ? 38 : 60, interactive: false)
                .liquidGlassID("containerPanel", in: glassNS)
                .overlay { LiquidHighlight(active: popped, corner: 38) }
                .overlay(alignment: .topTrailing) {
                    Button { onClose() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(9)
                            .liquidGlass(corner: 20)
                    }
                    .buttonStyle(.pressable)
                    .padding(14)
                }
                .scaleEffect(x: popped ? 1 : 0.42, y: popped ? 1 : 0.30,
                             anchor: .bottom)
                .opacity(popped ? 1 : 0)
                .shadow(color: .black.opacity(0.35), radius: 34, y: 18)
                .padding(.horizontal, 14)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .onAppear {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(Design.liquid) { popped = true }
        }
    }
}


struct BoxRoute: Identifiable {
    let location: String
    var id: String { location }
}
