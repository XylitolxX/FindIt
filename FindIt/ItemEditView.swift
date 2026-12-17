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
                }

                Section("位置") {
                    TextField("放在哪，比如：卧室衣柜第二层抽屉", text: $location)
                    TextField("备注（可选）", text: $note, axis: .vertical)
                        .lineLimit(2...4)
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
            .onAppear {
                if let existing {
                    name = existing.name
                    location = existing.location
                    note = existing.note
                    category = existing.category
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
            item.media = refs
            store.update(item)
        } else {
            let item = Item(
                name: trimmedName,
                location: location.trimmingCharacters(in: .whitespaces),
                note: note.trimmingCharacters(in: .whitespaces),
                category: category,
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
