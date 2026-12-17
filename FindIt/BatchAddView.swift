import SwiftUI
import UIKit
import PhotosUI

/// 批量连拍记物：连拍/多选多张，每张生成一条草稿，AI 识别可选，确认后一次保存
struct BatchAddView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss

    struct Draft: Identifiable {
        let id = UUID()
        var image: UIImage
        var name = ""
        var location = ""
        var category = "其他"
        var keywords: [String] = []
    }

    @State private var drafts: [Draft] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showingCamera = false
    @State private var aiBusy = false
    @State private var alertMessage: String?

    private var canSave: Bool {
        !drafts.isEmpty && drafts.allSatisfy { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var body: some View {
        NavigationStack {
            Group {
                if drafts.isEmpty {
                    emptyState
                } else {
                    draftList
                }
            }
            .navigationTitle("批量记物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存 \(drafts.count) 件") { saveAll() }
                        .disabled(!canSave)
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showingCamera) {
                CameraPicker(mode: .cameraPhoto) { image in
                    drafts.append(Draft(image: image))
                } onVideo: { _ in }
                .ignoresSafeArea()
            }
            .onChange(of: pickerItems) { _, items in
                Task { await loadPicked(items) }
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
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("整理一个抽屉时，一件件拍")
                .font(.title3.weight(.semibold))
            Text("连拍多张或从相册多选，每张生成一条记录，\nAI 可以帮你把名字和位置一起填好。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            addButtons
        }
        .padding(32)
        .softAppear()
    }

    private var addButtons: some View {
        HStack(spacing: 12) {
            Button {
                showingCamera = true
            } label: {
                Label("拍一张", systemImage: "camera.fill")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .clipShape(Capsule())

            PhotosPicker(selection: $pickerItems, maxSelectionCount: 30, matching: .images) {
                Label("相册多选", systemImage: "photo.on.rectangle")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.bordered)
            .clipShape(Capsule())
        }
    }

    private var draftList: some View {
        List {
            Section {
                addButtons
                    .frame(maxWidth: .infinity)
                Button {
                    Task { await recognizeAll() }
                } label: {
                    Label(aiBusy ? "AI 识别中…" : "AI 全部识别，自动填名字和位置",
                          systemImage: "sparkles")
                }
                .disabled(aiBusy)
            } footer: {
                Text("名字为空的不能保存；位置可以先空着，之后在详情里补。")
            }

            ForEach($drafts) { $draft in
                HStack(alignment: .top, spacing: 12) {
                    Image(uiImage: draft.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(spacing: 8) {
                        TextField("物品名字", text: $draft.name)
                            .font(.headline)
                        TextField("放在哪（可选）", text: $draft.location)
                            .font(.subheadline)
                        if !store.commonLocations.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(store.commonLocations.prefix(8), id: \.self) { loc in
                                        Chip(title: loc, selected: draft.location == loc) {
                                            draft.location = loc
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                .swipeActions {
                    Button(role: .destructive) {
                        drafts.removeAll { $0.id == draft.id }
                    } label: {
                        Label("删掉", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func loadPicked(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                drafts.append(Draft(image: image))
            }
        }
        pickerItems = []
    }

    private func recognizeAll() async {
        guard AIConfig.isConfigured else {
            alertMessage = AIError.notConfigured.errorDescription
            return
        }
        aiBusy = true
        defer { aiBusy = false }
        var failed = 0
        for index in drafts.indices {
            do {
                let result = try await AIService.recognize(image: drafts[index].image)
                if !result.name.isEmpty { drafts[index].name = result.name }
                if !result.location.isEmpty { drafts[index].location = result.location }
                if !result.category.isEmpty { drafts[index].category = result.category }
                drafts[index].keywords = result.keywords
            } catch {
                failed += 1
            }
        }
        if failed > 0 {
            alertMessage = "\(failed) 张没识别出来，手动填一下名字就行。"
        }
    }

    private func saveAll() {
        for var draft in drafts {
            if draft.category == "其他",
               let local = LocalClassifier.classify(name: draft.name, keywords: draft.keywords) {
                draft.category = local
            }
            var media: [MediaRef] = []
            if let ref = store.savePhoto(draft.image) {
                media = [ref]
            }
            store.addCategory(draft.category)
            store.add(Item(
                name: draft.name.trimmingCharacters(in: .whitespaces),
                location: draft.location.trimmingCharacters(in: .whitespaces),
                category: draft.category,
                keywords: draft.keywords,
                media: media
            ))
        }
        dismiss()
    }
}
