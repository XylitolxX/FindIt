import SwiftUI

struct ItemListView: View {
    @EnvironmentObject var store: Store

    @State private var query = ""
    @State private var sort: ItemSort = .recent
    @State private var categoryFilter: String?
    @State private var showingAdd = false
    @State private var showingBatch = false
    @State private var showingScan = false
    @State private var showingQuickCapture = false
    @State private var showingAssistant = false
    @State private var assistantQuestion = ""
    @State private var voicePressing = false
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
                        NavigationLink {
                            CategoryBrowseView()
                        } label: {
                            Label("分类主菜单", systemImage: "square.grid.2x2")
                        }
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
                    Menu {
                        Button {
                            showingQuickCapture = true
                        } label: {
                            Label("极速拍照记", systemImage: "camera.fill")
                        }
                        Button {
                            showingAdd = true
                        } label: {
                            Label("记一件东西", systemImage: "plus")
                        }
                        Button {
                            showingBatch = true
                        } label: {
                            Label("批量连拍记物", systemImage: "square.stack.3d.up")
                        }
                        Button {
                            showingScan = true
                        } label: {
                            Label("扫码看盒子", systemImage: "qrcode.viewfinder")
                        }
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
                            showingAssistant = true
                        } label: {
                            Label("AI 找物", systemImage: "sparkles")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .glassCapsule()
                        Button {
                            Task { await toggleVoiceSearch() }
                        } label: {
                            Label(speech.isRecording ? "停止" : "语音搜索",
                                  systemImage: speech.isRecording ? "stop.circle.fill" : "mic.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(speech.isRecording ? .red : Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .glassCapsule()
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
                if !usedCategories.isEmpty || !store.rooms.isEmpty {
                    categoryBar
                }
            }
            .sheet(isPresented: $showingAdd) {
                ItemEditView()
            }
            .sheet(isPresented: $showingAssistant) {
                NavigationStack {
                    AssistantView(initialQuestion: assistantQuestion)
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
                case .voice: Task { await startVoicePress() }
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
                    case .voice: Task { await startVoicePress() }
                case .voice: Task { await startVoicePress() }
                    case .box(let location): boxLocation = location
                    }
                }
            }
            .overlay(alignment: .bottom) {
                voiceButton
                    .padding(.bottom, usedCategories.isEmpty && store.rooms.isEmpty ? 24 : 76)
            }
            .overlay {
                if voicePressing || speech.isRecording {
                    voiceOverlay
                }
            }
            .animation(Design.fade, value: filtered.map(\.id))
        }
    }

    private var list: some View {
        List {
            if !store.drafts.isEmpty && query.isEmpty {
                Section {
                    ForEach(store.drafts) { draft in
                        NavigationLink {
                            ItemEditView(existing: draft)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "tray.and.arrow.down.fill")
                                    .foregroundStyle(.orange)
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
                    Text("待确认草稿（\(store.drafts.count)）")
                }
            }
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

    // MARK: - 语音一等入口：主页醒目长按说话，问句找物 / 陈述句记物自动判断

    private var voiceButton: some View {
        HStack(spacing: 10) {
            Image(systemName: speech.isRecording ? "waveform" : "mic.fill")
                .font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: 0) {
                Text(speech.isRecording ? "正在听…松开完成" : "长按说话")
                    .font(.headline)
                Text("问在哪帮你找 · 说放哪帮你记")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(speech.isRecording ? .red : Color.accentColor)
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .glassCapsule()
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        .scaleEffect(voicePressing ? 1.06 : 1)
        .animation(Design.fade, value: voicePressing)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !voicePressing else { return }
                    voicePressing = true
                    Task { await startVoicePress() }
                }
                .onEnded { _ in
                    voicePressing = false
                    Task { await finishVoicePress() }
                }
        )
        .accessibilityLabel("长按说话找物或记物")
    }

    private var voiceOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform")
                .font(.largeTitle)
                .foregroundStyle(.red)
                .symbolEffect(.variableColor.iterative, isActive: speech.isRecording)
            Text(speech.transcript.isEmpty
                 ? "说吧，比如「护照在哪」或「充电器放在床头柜抽屉」"
                 : speech.transcript)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("松开完成 · 问句找物，陈述句记物")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: 320)
        .glassCard(corner: 24)
        .shadow(color: .black.opacity(0.15), radius: 24, y: 8)
        .softAppear()
        .allowsHitTesting(false)
    }

    private func startVoicePress() async {
        guard !speech.isRecording else { return }
        await speech.start()
        if let message = speech.errorMessage {
            alertMessage = message
            voicePressing = false
        }
    }

    private func finishVoicePress() async {
        guard speech.isRecording else {
            // 轻点（没录上）：直接打开 AI 找物助手打字/语音问
            assistantQuestion = ""
            showingAssistant = true
            return
        }
        speech.stop()
        let text = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else {
            assistantQuestion = ""
            showingAssistant = true
            return
        }
        if isQuestion(text) {
            assistantQuestion = text
            showingAssistant = true
        } else {
            await recordFromVoice(text)
        }
    }

    /// 意图判断：问句找物，陈述句记物；拿不准按找物（不会误存记录）
    private func isQuestion(_ text: String) -> Bool {
        let questionMarks = ["在哪", "哪里", "哪儿", "找", "有没有", "借给谁", "谁借",
                             "吗", "呢", "？", "?", "where", "find", "借出去", "快过期",
                             "哪些", "什么东西", "都在哪"]
        if questionMarks.contains(where: { text.contains($0) }) { return true }
        let recordMarks = ["放在", "放到", "放进", "收在", "存在", "记一下", "帮我记", "记物"]
        if recordMarks.contains(where: { text.contains($0) }) { return false }
        // 没有明确记物说法时默认找物，误判成本低
        return true
    }

    /// 陈述句记物：AI 拆名/位置/分类（无 Key 本地拆），存草稿打开确认页
    private func recordFromVoice(_ text: String) async {
        var name = ""
        var location = ""
        var category = "其他"
        var keywords: [String] = []
        if AIConfig.isConfigured,
           let result = try? await AIService.parseVoiceText(text) {
            name = result.name
            location = result.location
            if !result.category.isEmpty { category = result.category }
            keywords = result.keywords
        }
        if name.isEmpty {
            // 本地拆：「把X放在Y」「X放在Y」「X放Y」
            var body = text
            for prefix in ["帮我记一下", "记一下", "把"] where body.hasPrefix(prefix) {
                body = String(body.dropFirst(prefix.count))
            }
            for separator in ["放在", "放到", "放进", "收在", "存在", "放"] {
                if let range = body.range(of: separator) {
                    name = String(body[..<range.lowerBound])
                        .trimmingCharacters(in: .whitespaces)
                    location = String(body[range.upperBound...])
                        .trimmingCharacters(in: CharacterSet(charactersIn: "了。 "))
                    break
                }
            }
            if name.isEmpty { name = body }
            if category == "其他",
               let local = LocalClassifier.classify(name: name, note: location) {
                category = local
            }
        }
        store.addCategory(category)
        let draft = Item(name: name, location: location, note: "语音记物：\(text)",
                         category: category, keywords: keywords, isDraft: true)
        store.add(draft)
        editingDraft = draft
    }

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
                    Chip(title: category, selected: categoryFilter == category) {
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
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.headline)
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

            VStack(alignment: .trailing, spacing: 4) {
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
            }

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
        .opacity(item.status == .inPlace ? 1 : 0.55)
    }
}


struct BoxRoute: Identifiable {
    let location: String
    var id: String { location }
}
