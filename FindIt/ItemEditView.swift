import SwiftUI

/// 草稿媒体：已有引用，或刚拍/刚选还没落盘的
struct DraftMedia: Identifiable {
    let id = UUID()
    var kind: MediaKind
    var existing: MediaRef?
    var image: UIImage?
    var videoURL: URL?
}

/// 添加 / 编辑物品。随手记：名字 → 拍照录像 → 位置备注
struct ItemEditView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss

    /// nil = 新建
    var existing: Item?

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
                Section {
                    TextField("物品名字，比如：护照、备用钥匙", text: $name)
                        .font(.title3)
                        .focused($nameFocused)
                        .submitLabel(.next)
                }

                Section {
                    Button {
                        Task { await toggleVoice() }
                    } label: {
                        Label(speech.isRecording ? "停止说话" : "语音记物：说一句放哪了",
                              systemImage: speech.isRecording ? "stop.circle.fill" : "mic.fill")
                            .foregroundStyle(speech.isRecording ? .red : Color.accentColor)
                    }
                    if speech.isRecording || !speech.transcript.isEmpty {
                        Text(speech.transcript.isEmpty ? "正在听…比如「护照放在书房保险箱」" : speech.transcript)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if aiBusy {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("AI 识别中…").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("语音在本机转成文字；填了 AI Key 后会自动拆出物品名和位置，没填就把原话填进备注。")
                }

                Section("拍下放在哪") {
                    if drafts.isEmpty {
                        Text("拍一张照片或录一段视频，以后照着找。")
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
                        mediaButton("拍照", "camera.fill", .cameraPhoto)
                        mediaButton("录像", "video.fill", .cameraVideo)
                        mediaButton("相册", "photo.on.rectangle", .library)
                    }
                    .padding(.vertical, 2)
                    Button {
                        Task { await recognizePhoto() }
                    } label: {
                        Label("AI 识别照片，自动填名字和位置", systemImage: "sparkles")
                    }
                    .disabled(aiBusy || firstPhoto == nil)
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

                Section("分类") {
                    NavigationLink {
                        CategoryPickerView(selection: $category)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: Categories.icon(for: category))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 28)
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
            .sheet(item: $pickerMode) { mode in
                CameraPicker(mode: mode) { image in
                    drafts.append(DraftMedia(kind: .photo, image: image))
                } onVideo: { url in
                    drafts.append(DraftMedia(kind: .video, videoURL: url))
                }
                .ignoresSafeArea()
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
                } else {
                    nameFocused = true
                }
            }
        }
    }

    private func mediaButton(_ title: String, _ icon: String, _ mode: PickerMode) -> some View {
        Button {
            pickerMode = mode
        } label: {
            Label(title, systemImage: icon)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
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
        if !result.location.isEmpty { location = result.location }
        if !result.category.isEmpty { category = result.category }
        if !result.keywords.isEmpty {
            keywordsText = result.keywords.joined(separator: " ")
        }
    }

    private func recognizePhoto() async {
        guard AIConfig.isConfigured else {
            alertMessage = AIError.notConfigured.errorDescription
            return
        }
        guard let image = firstPhoto else {
            alertMessage = "先拍一张照片或从相册选一张，再点 AI 识别。"
            return
        }
        aiBusy = true
        defer { aiBusy = false }
        do {
            apply(try await AIService.recognize(image: image))
        } catch {
            alertMessage = (error as? LocalizedError)?.errorDescription ?? "识别失败：\(error.localizedDescription)"
        }
    }

    private func toggleVoice() async {
        if speech.isRecording {
            speech.stop()
            let text = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            guard AIConfig.isConfigured else {
                // 无 Key：原话进备注，名字空着就先填原话方便改
                if note.isEmpty { note = text }
                if name.trimmingCharacters(in: .whitespaces).isEmpty { name = text }
                return
            }
            aiBusy = true
            defer { aiBusy = false }
            do {
                apply(try await AIService.parseVoiceText(text))
            } catch {
                if note.isEmpty { note = text }
                alertMessage = (error as? LocalizedError)?.errorDescription ?? "拆解失败，原话已填进备注。"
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

extension PickerMode: Identifiable {
    var id: String {
        switch self {
        case .cameraPhoto: return "cameraPhoto"
        case .cameraVideo: return "cameraVideo"
        case .library: return "library"
        }
    }
}
