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
                    TextField("放在哪，比如：卧室衣柜第二层抽屉", text: $location)
                    TextField("备注（可选）", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("关键词，空格分隔（可选）", text: $keywordsText)
                }

                Section("分类") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Categories.presets, id: \.self) { preset in
                                Chip(title: preset, selected: category == preset) {
                                    category = preset
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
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

    private func save() {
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
        if var item = existing {
            item.name = trimmedName
            item.location = location.trimmingCharacters(in: .whitespaces)
            item.note = note.trimmingCharacters(in: .whitespaces)
            item.category = category
            item.keywords = parsedKeywords
            item.media = refs
            store.update(item)
        } else {
            let item = Item(
                name: trimmedName,
                location: location.trimmingCharacters(in: .whitespaces),
                note: note.trimmingCharacters(in: .whitespaces),
                category: category,
                keywords: parsedKeywords,
                media: refs
            )
            store.add(item)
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
