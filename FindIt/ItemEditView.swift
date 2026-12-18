import SwiftUI
import AVFoundation

/// 草稿媒体：已有引用，或刚拍/刚选还没落盘的
struct DraftMedia: Identifiable {
    let id = UUID()
    var kind: MediaKind
    var existing: MediaRef?
    var image: UIImage?
    var videoURL: URL?
    /// 视频关键帧封面：缩略图展示 + AI 识别用，不单独落盘成照片
    var coverImage: UIImage?
}

/// 添加 / 编辑物品。随手记：名字 → 拍照录像 → 位置备注
struct ItemEditView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss

    /// nil = 新建
    var existing: Item?
    /// 主页「拍照记」一步直达：打开就进相机
    var autoStartCamera = false
    @State private var showMore = false

    @State private var name = ""
    @State private var location = ""
    @State private var note = ""
    @State private var category = "其他"
    @State private var keywordsText = ""
    @State private var aiBusy = false
    @State private var alertMessage: String?
    @StateObject private var speech = SpeechRecognizer()
    @State private var drafts: [DraftMedia] = []
    @State private var pickerMode: PickerMode?
    @State private var status: ItemStatus = .inPlace
    @State private var lentTo = ""
    @State private var quantity = 1
    @State private var extraLocationsText = ""
    @State private var room = ""
    @State private var cabinet = ""
    @State private var spot = ""
    @State private var hasExpiry = false
    @State private var expiryDate = Date()
    @State private var hasPurchase = false
    @State private var purchaseDate = Date()
    @State private var hasWarranty = false
    @State private var warrantyEndDate = Date()
    @State private var isConsumable = false
    @State private var remainingPercent = 100.0
    @State private var unit = ""
    @State private var showingVoiceDescribe = false
    @State private var pendingVoiceDescribe = false
    @State private var duplicateWarning: [Item] = []
    @State private var showingDuplicate = false
    @State private var extraFields: [String: String] = [:]
    @FocusState private var nameFocused: Bool

    private var isNew: Bool { existing == nil }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("拍下放在哪") {
                    if drafts.isEmpty {
                        Text("先拍一张照片或录一段视频，拍完说话描述就行，不用打字。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(drafts) { draft in
                                    draftThumb(draft)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    HStack(spacing: 10) {
                        mediaButton("拍照", "camera.fill", .cameraPhoto, .blue)
                        mediaButton("录像", "video.fill", .cameraVideo, .red)
                        mediaButton("相册", "photo.on.rectangle", .library, .purple)
                    }
                    .padding(.vertical, 2)
                    Button {
                        Task { await recognizePhoto() }
                    } label: {
                        Label("AI 识别照片+语音描述，自动填好", systemImage: "sparkles")
                    }
                    .disabled(aiBusy || drafts.isEmpty)
                    if !drafts.isEmpty {
                        Button {
                            showingVoiceDescribe = true
                        } label: {
                            Label("语音描述这件东西", systemImage: "mic.fill")
                        }
                    }
                }

                Section {
                    TextField("物品名字，比如：护照、备用钥匙", text: $name)
                        .font(.title3)
                        .focused($nameFocused)
                        .submitLabel(.next)
                }

                Section("位置") {
                    TextField("放在哪，比如：卧室>衣柜>第二层抽屉", text: $location)
                    if !store.commonLocations.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.commonLocations.prefix(10), id: \.self) { loc in
                                    Chip(title: loc, selected: location == loc) {
                                        location = loc
                                        syncHierarchy(from: loc)
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    TextField("备注（可选）", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("关键词，空格分隔（可选）", text: $keywordsText)
                }

                Section {
                    DisclosureGroup("更多（可选，不填也能存）", isExpanded: $showMore) {
                Section {
                    TextField("房间，比如：卧室", text: $room)
                    TextField("柜子/家具，比如：衣柜", text: $cabinet)
                    TextField("抽屉/盒子，比如：第二层抽屉", text: $spot)
                    if !store.rooms.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.rooms, id: \.self) { name in
                                    Chip(title: name, selected: room == name) { room = name }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("位置层级（可选）")
                } footer: {
                    Text("填了层级会自动拼成「房间>柜子>抽屉」作为位置，列表可按房间筛选。不填就用上面手写的位置。")
                }
                .onChange(of: room) { _, _ in composeLocation() }
                .onChange(of: cabinet) { _, _ in composeLocation() }
                .onChange(of: spot) { _, _ in composeLocation() }

                if !CategorySchema.fields(for: category).isEmpty || CategorySchema.hint(for: category) != nil {
                    Section("\(category)信息") {
                        ForEach(CategorySchema.fields(for: category)) { field in
                            HStack {
                                Label(field.label, systemImage: field.icon)
                                    .frame(width: 130, alignment: .leading)
                                TextField(field.placeholder, text: Binding(
                                    get: { extraFields[field.key] ?? "" },
                                    set: { extraFields[field.key] = $0 }
                                ))
                            }
                        }
                        if let hint = CategorySchema.hint(for: category) {
                            Text(hint)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("数量和多个位置") {
                    Stepper("数量：\(quantity) 件", value: $quantity, in: 1...999)
                    TextField("其他存放位置，逗号分隔（可选）", text: $extraLocationsText)
                }

                Section("状态") {
                    Picker("现在在哪", selection: $status) {
                        ForEach(ItemStatus.allCases) { option in
                            Label(option.rawValue, systemImage: option.icon).tag(option)
                        }
                    }
                    if status == .lentOut {
                        TextField("借给谁", text: $lentTo)
                    }
                }

                Section("过期和保修") {
                    Toggle("有过期日期", isOn: $hasExpiry)
                    if hasExpiry {
                        DatePicker("过期日期", selection: $expiryDate, displayedComponents: .date)
                    }
                    Toggle("记购买日期", isOn: $hasPurchase)
                    if hasPurchase {
                        DatePicker("购买日期", selection: $purchaseDate, displayedComponents: .date)
                    }
                    Toggle("有保修到期", isOn: $hasWarranty)
                    if hasWarranty {
                        DatePicker("保修到期", selection: $warrantyEndDate, displayedComponents: .date)
                    }
                    Button {
                        Task { await recognizeReceipt() }
                    } label: {
                        Label("AI 识别发票/保修卡（用第一张照片）", systemImage: "doc.text.viewfinder")
                    }
                    .disabled(aiBusy || firstPhoto == nil)
                }

                Section {
                    Toggle("消耗品（记剩余量）", isOn: $isConsumable)
                    if isConsumable {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("剩余约 \(Int(remainingPercent))%")
                                .font(.subheadline)
                            Slider(value: $remainingPercent, in: 0...100, step: 5)
                        }
                        TextField("单位（可选），比如：瓶、包、卷", text: $unit)
                    }
                } footer: {
                    if isConsumable {
                        Text("剩余量降到 20% 以下会提醒补货。")
                    }
                }

                    }
                }
                Section("分类") {
                    NavigationLink {
                        CategoryPickerView(selection: $category)
                    } label: {
                        HStack(spacing: 10) {
                            IconTile(systemImage: Categories.icon(for: category),
                                     size: 36, color: Categories.color(for: category))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(category)
                                Text(Categories.groupName(for: category))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("选分类")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !store.usedCategoriesByFrequency.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.usedCategoriesByFrequency.prefix(6), id: \.self) { preset in
                                    Chip(title: preset, selected: category == preset) {
                                        category = preset
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .onChange(of: category) { _, newCategory in
                guard isNew else { return }
                // 按类别预开相关模块，无关的不出现/不打扰
                // 按类别预开相关模块：消耗类开过期+剩余量，证件开有效期，电子开保修
                let consumableCategories: Set<String> = ["药品", "厨房用品", "清洁用品",
                    "卫浴用品", "个护美妆", "宠物用品", "母婴用品"]
                if consumableCategories.contains(newCategory) {
                    hasExpiry = true; isConsumable = true
                }
                if newCategory == "证件" { hasExpiry = true }
                if newCategory == "电子" || newCategory == "汽车用品" { hasWarranty = true }
            }
            .navigationTitle(isNew ? "记一件东西" : "编辑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                        .fontWeight(.semibold)
                }
            }
            .sheet(item: $pickerMode, onDismiss: {
                // 拍完自动进入语音描述（可跳过），解放双手不用打字
                if pendingVoiceDescribe {
                    pendingVoiceDescribe = false
                    showingVoiceDescribe = true
                }
            }) { mode in
                CameraPicker(mode: mode) { image in
                    if isNew && drafts.isEmpty { pendingVoiceDescribe = true }
                    drafts.append(DraftMedia(kind: .photo, image: image))
                } onVideo: { url in
                    if isNew && drafts.isEmpty { pendingVoiceDescribe = true }
                    let draft = DraftMedia(kind: .video, videoURL: url)
                    drafts.append(draft)
                    Task { await loadVideoCover(for: draft.id, url: url) }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showingVoiceDescribe) {
                VoiceDescribeView(
                    speech: speech,
                    coverImage: firstVisualSync,
                    busy: aiBusy,
                    onStart: { await startDescribe() },
                    onFinish: { await finishVoiceDescribe() }
                )
                .presentationDetents([.medium, .large])
            }
            .alert("提示", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("好", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
            .confirmationDialog("已经有一件同名的了", isPresented: $showingDuplicate,
                                titleVisibility: .visible) {
                Button("还是保存") { performSave() }
                Button("先不存", role: .cancel) {}
            } message: {
                Text(duplicateWarning.map {
                    "「\($0.name)」已记在\($0.location.isEmpty ? "未记位置" : $0.location)"
                }.joined(separator: "；") + "。是同一件东西位置变了，还是又多了一件？")
            }
            .onAppear {
                if let existing {
                    name = existing.name
                    location = existing.location
                    note = existing.note
                    category = existing.category
                    keywordsText = existing.keywords.joined(separator: " ")
                    drafts = existing.media.map {
                        DraftMedia(kind: $0.kind, existing: $0)
                    }
                    status = existing.status
                    lentTo = existing.lentTo
                    quantity = existing.quantity
                    extraLocationsText = existing.extraLocations.joined(separator: "，")
                    syncHierarchy(from: existing.location)
                    if let expiry = existing.expiryDate { hasExpiry = true; expiryDate = expiry }
                    if let purchase = existing.purchaseDate { hasPurchase = true; purchaseDate = purchase }
                    if let warranty = existing.warrantyEndDate { hasWarranty = true; warrantyEndDate = warranty }
                    isConsumable = existing.isConsumable
                    remainingPercent = Double(existing.remainingPercent)
                    unit = existing.unit
                    extraFields = existing.extraFields
                }
                if isNew {
                    // 智能预填：位置默认上次记的位置，分类默认最常用，少选少确认
                    if location.isEmpty {
                        location = store.items.filter { !$0.isDraft }
                            .sorted { $0.updatedAt > $1.updatedAt }
                            .first(where: { !$0.location.isEmpty })?.location ?? ""
                        if !location.isEmpty { syncHierarchy(from: location) }
                    }
                    if let frequent = store.usedCategoriesByFrequency.first {
                        category = frequent
                    }
                    if autoStartCamera {
                        pickerMode = .cameraPhoto
                    }
                }
                // 新建不自动弹键盘：先拍照/录像，再语音描述，全程少打字
            }
        }
    }

    private func mediaButton(_ title: String, _ icon: String,
                             _ mode: PickerMode, _ color: Color) -> some View {
        Button {
            pickerMode = mode
        } label: {
            VStack(spacing: 6) {
                IconTile(systemImage: icon, size: 44, color: color)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(color.opacity(0.10),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    @ViewBuilder
    private func draftThumb(_ draft: DraftMedia) -> some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let existing = draft.existing {
                    MediaThumb(ref: existing)
                } else if let image = draft.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else if let cover = draft.coverImage {
                    ZStack {
                        Image(uiImage: cover)
                            .resizable()
                            .scaledToFill()
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Image(systemName: "play.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .shadow(radius: 4)
                    }
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.secondary.opacity(0.15))
                        Image(systemName: "video.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 96, height: 96)

            Button {
                withAnimation(Design.fade) {
                    drafts.removeAll { $0.id == draft.id }
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.white, .black.opacity(0.55))
            }
            .offset(x: 6, y: -6)
        }
    }

    private var parsedKeywords: [String] {
        keywordsText.split(whereSeparator: { " ,，、".contains($0) })
            .map(String.init).filter { !$0.isEmpty }
    }

    private var firstPhoto: UIImage? {
        for draft in drafts where draft.kind == .photo {
            if let image = draft.image { return image }
            if let existing = draft.existing,
               let image = UIImage(contentsOfFile: store.mediaURL(existing).path) {
                return image
            }
        }
        return nil
    }

    private func apply(_ result: AIRecognition) {
        if !result.name.isEmpty { name = result.name }
        if !result.location.isEmpty {
            location = result.location
            syncHierarchy(from: result.location)
        }
        if !result.category.isEmpty { category = result.category }
        if !result.note.isEmpty {
            note = note.isEmpty ? result.note : note + "；" + result.note
        }
        if !result.keywords.isEmpty {
            keywordsText = result.keywords.joined(separator: " ")
        }
    }

    /// 已有草稿里能直接拿到的视觉图（照片或视频关键帧），给语音描述页做封面
    private var firstVisualSync: UIImage? {
        for draft in drafts {
            if let image = draft.image { return image }
            if let cover = draft.coverImage { return cover }
            if let existing = draft.existing, existing.kind == .photo,
               let image = UIImage(contentsOfFile: store.mediaURL(existing).path) {
                return image
            }
        }
        return nil
    }

    /// 第一张可识别图：照片，或视频关键帧（新录的现场抽，已存的抽首帧）
    private func firstVisualImage() async -> UIImage? {
        if let sync = firstVisualSync { return sync }
        for draft in drafts {
            if let url = draft.videoURL {
                if let cover = await Self.videoKeyframe(url: url) {
                    if let index = drafts.firstIndex(where: { $0.id == draft.id }) {
                        drafts[index].coverImage = cover
                    }
                    return cover
                }
            }
            if let existing = draft.existing, existing.kind == .video {
                return await MediaThumb.loadThumb(url: store.mediaURL(existing), kind: .video)
            }
        }
        return nil
    }

    /// 录像取关键帧做封面和 AI 识别（取中段一帧，避开开头晃动）
    private static func videoKeyframe(url: URL) async -> UIImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1024, height: 1024)
        var seconds = 0.5
        if let duration = try? await asset.load(.duration) {
            let total = CMTimeGetSeconds(duration)
            if total.isFinite && total > 1 { seconds = min(total / 2, 3) }
        }
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        guard let cg = try? await generator.image(at: time).image else { return nil }
        return UIImage(cgImage: cg)
    }

    private func loadVideoCover(for id: UUID, url: URL) async {
        guard let cover = await Self.videoKeyframe(url: url),
              let index = drafts.firstIndex(where: { $0.id == id }) else { return }
        drafts[index].coverImage = cover
    }

    private func startDescribe() async {
        if !speech.isRecording {
            await speech.start()
        }
    }

    /// 语音描述说完：转写 + 照片/视频关键帧合并 AI 填表；无 Key 本地拆句。
    /// 返回 nil 表示填好可关浮层；返回文字表示有提示要留在浮层里看。
    private func finishVoiceDescribe() async -> String? {
        let text = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        speech.stop()
        let image = await firstVisualImage()
        guard AIConfig.isConfigured else {
            localFill(fromVoice: text)
            return nil
        }
        aiBusy = true
        defer { aiBusy = false }
        do {
            let result: AIRecognition
            if let image, AIConfig.visionSupported {
                result = try await AIService.recognize(image: image, voiceText: text)
            } else if !text.isEmpty {
                result = try await AIService.parseVoiceText(text)
            } else if let image {
                result = try await AIService.recognize(image: image)
            } else {
                return nil
            }
            apply(result)
            return nil
        } catch {
            localFill(fromVoice: text)
            let message = (error as? LocalizedError)?.errorDescription ?? "AI 识别失败。"
            return message + "已先按你说的话填好，点「先这样」回去检查保存。"
        }
    }

    /// 无 Key 本地拆句：原话进备注，再按「X放在Y」粗拆名字/位置，本地规则归类
    private func localFill(fromVoice text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if !note.contains(clean) {
            note = note.isEmpty ? clean : note + "；" + clean
        }
        let separators = ["放在", "放进", "放到", "收在", "存在", "搁在", "在"]
        for sep in separators {
            guard let range = clean.range(of: sep) else { continue }
            var namePart = String(clean[..<range.lowerBound])
            var locPart = String(clean[range.upperBound...])
            for prefix in ["这是", "这个是", "把", "我把"] where namePart.hasPrefix(prefix) {
                namePart = String(namePart.dropFirst(prefix.count))
            }
            namePart = namePart.trimmingCharacters(in: CharacterSet(charactersIn: " ，,。"))
            locPart = locPart.trimmingCharacters(in: CharacterSet(charactersIn: " ，,。了"))
            if name.trimmingCharacters(in: .whitespaces).isEmpty,
               !namePart.isEmpty, namePart.count <= 12 {
                name = namePart
            }
            if location.isEmpty, !locPart.isEmpty, locPart.count <= 30 {
                location = locPart
                syncHierarchy(from: locPart)
            }
            break
        }
        if name.trimmingCharacters(in: .whitespaces).isEmpty, clean.count <= 12 {
            name = clean
        }
        if category == "其他" || category == Categories.uncategorized,
           let local = LocalClassifier.classify(name: name, note: note, keywords: parsedKeywords) {
            category = local
        }
    }

    private func recognizePhoto() async {
        guard AIConfig.isConfigured else {
            alertMessage = AIError.notConfigured.errorDescription
            return
        }
        guard let image = await firstVisualImage() else {
            alertMessage = "先拍一张照片、录一段视频或从相册选一个，再点 AI 识别。"
            return
        }
        aiBusy = true
        defer { aiBusy = false }
        do {
            apply(try await AIService.recognize(
                image: image,
                voiceText: speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)))
        } catch {
            alertMessage = (error as? LocalizedError)?.errorDescription ?? "识别失败：\(error.localizedDescription)"
        }
    }

    private func toggleVoice() async {
        if speech.isRecording {
            if let message = await finishVoiceDescribe() {
                alertMessage = message
            }
        } else {
            await speech.start()
            if let message = speech.errorMessage {
                alertMessage = message
            }
        }
    }

    private func composeLocation() {
        let parts = [room, cabinet, spot]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if !parts.isEmpty {
            location = parts.joined(separator: ">")
        }
    }

    private func syncHierarchy(from text: String) {
        let parts = text.split(whereSeparator: { ">／/·".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        room = parts.count > 0 ? parts[0] : ""
        cabinet = parts.count > 1 ? parts[1] : ""
        spot = parts.count > 2 ? parts[2...].joined(separator: ">") : ""
    }

    private func recognizeReceipt() async {
        guard AIConfig.isConfigured else {
            alertMessage = AIError.notConfigured.errorDescription
            return
        }
        guard let image = firstPhoto else {
            alertMessage = "先拍一张发票或保修卡照片，再点识别。"
            return
        }
        aiBusy = true
        defer { aiBusy = false }
        do {
            let info = try await AIService.recognizeReceipt(image: image)
            if name.trimmingCharacters(in: .whitespaces).isEmpty, !info.name.isEmpty {
                name = info.name
            }
            if let purchase = info.purchaseDate {
                hasPurchase = true
                purchaseDate = purchase
            }
            if let warranty = info.warrantyEndDate {
                hasWarranty = true
                warrantyEndDate = warranty
            }
            if info.purchaseDate == nil && info.warrantyEndDate == nil {
                alertMessage = "票据上没认出日期，手动填一下吧。"
            }
        } catch {
            alertMessage = (error as? LocalizedError)?.errorDescription ?? "识别失败：\(error.localizedDescription)"
        }
    }

    private func save() {
        let dupes = store.duplicates(of: name, excluding: existing?.id)
        if isNew && !dupes.isEmpty {
            duplicateWarning = dupes
            showingDuplicate = true
            return
        }
        performSave()
    }

    private func performSave() {
        var refs: [MediaRef] = []
        for draft in drafts {
            if let existing = draft.existing {
                refs.append(existing)
            } else if let image = draft.image, let ref = store.savePhoto(image) {
                refs.append(ref)
            } else if let url = draft.videoURL, let ref = store.saveVideo(from: url) {
                refs.append(ref)
            }
        }

        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        // 无 Key/没选分类时本地规则兜底归类；AI 建议的新分类自动入库
        if category == "其他" || category == Categories.uncategorized,
           let local = LocalClassifier.classify(name: trimmedName, note: note, keywords: parsedKeywords) {
            category = local
        }
        store.addCategory(category)
        let extras = extraLocationsText
            .split(whereSeparator: { ",，、;；".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if var item = existing {
            item.name = trimmedName
            item.location = location.trimmingCharacters(in: .whitespaces)
            item.note = note.trimmingCharacters(in: .whitespaces)
            item.category = category
            item.keywords = parsedKeywords
            item.media = refs
            item.status = status
            item.lentTo = lentTo.trimmingCharacters(in: .whitespaces)
            item.quantity = quantity
            item.extraLocations = extras
            item.expiryDate = hasExpiry ? expiryDate : nil
            item.purchaseDate = hasPurchase ? purchaseDate : nil
            item.warrantyEndDate = hasWarranty ? warrantyEndDate : nil
            item.isConsumable = isConsumable
            item.remainingPercent = Int(remainingPercent)
            item.unit = unit.trimmingCharacters(in: .whitespaces)
            item.isDraft = false
            item.extraFields = extraFields.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
            store.update(item)
            ReminderService.notifyLowStock(item)
        } else {
            let item = Item(
                name: trimmedName,
                location: location.trimmingCharacters(in: .whitespaces),
                note: note.trimmingCharacters(in: .whitespaces),
                category: category,
                keywords: parsedKeywords,
                media: refs,
                status: status,
                lentTo: lentTo.trimmingCharacters(in: .whitespaces),
                expiryDate: hasExpiry ? expiryDate : nil,
                purchaseDate: hasPurchase ? purchaseDate : nil,
                warrantyEndDate: hasWarranty ? warrantyEndDate : nil,
                quantity: quantity,
                extraLocations: extras,
                isConsumable: isConsumable,
                remainingPercent: Int(remainingPercent),
                unit: unit.trimmingCharacters(in: .whitespaces),
                extraFields: extraFields.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
            )
            store.add(item)
            ReminderService.notifyLowStock(item)
        }
        dismiss()
    }

}

/// 拍完自动进入的语音描述浮层：大按钮、少步骤，说完一键填好，可跳过。
/// 只是添加流程的一步，复用现有 SpeechRecognizer 与 AI 合并填表，不单独做一套。
struct VoiceDescribeView: View {
    @ObservedObject var speech: SpeechRecognizer
    var coverImage: UIImage?
    var busy: Bool
    var onStart: () async -> Void
    /// 返回 nil 关浮层；返回文字留在浮层里提示
    var onFinish: () async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var finishing = false
    @State private var hint: String?

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("说说这件东西")
                    .font(.title2.bold())
                Text("比如「护照，放在书房保险箱里」\n说完自动填名字、位置和分类，不用打字")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 22)

            if let coverImage {
                Image(uiImage: coverImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 120, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(radius: 6, y: 3)
            }

            Text(speech.transcript.isEmpty
                 ? (speech.isRecording ? "正在听…" : "点下面大按钮开始说")
                 : speech.transcript)
                .font(.title3)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 64)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassCard(corner: 18, tint: .purple)

            if let hint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
            if let error = speech.errorMessage, !speech.isRecording {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            Button {
                Task {
                    if speech.isRecording {
                        await finish()
                    } else {
                        hint = nil
                        await onStart()
                    }
                }
            } label: {
                Label(speech.isRecording ? "说完了，自动填好" : "开始说话",
                      systemImage: speech.isRecording ? "checkmark.circle.fill" : "mic.fill")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.brandPrimary)
            .disabled(finishing || busy)

            HStack(spacing: 12) {
                Button("重新说") {
                    speech.stop()
                    speech.transcript = ""
                    hint = nil
                    Task { await onStart() }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .disabled(finishing || busy)

                Button(hint == nil ? "跳过" : "先这样，回去检查") {
                    speech.stop()
                    dismiss()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .disabled(finishing || busy)
            }
            .buttonStyle(.bordered)

            if finishing || busy {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("AI 正在合并照片和你说的话填表…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .pageGlow()
        .task {
            // 拍完自动开始听，真正的解放双手；没权限会在浮层里提示，可跳过
            await onStart()
        }
        .onDisappear {
            if speech.isRecording { speech.stop() }
        }
    }

    private func finish() async {
        finishing = true
        defer { finishing = false }
        if let message = await onFinish() {
            hint = message
        } else {
            dismiss()
        }
    }
}

extension PickerMode: Identifiable {
    var id: String {
        switch self {
        case .cameraPhoto: return "cameraPhoto"
        case .cameraVideo: return "cameraVideo"
        case .library: return "library"
        }
    }
}
