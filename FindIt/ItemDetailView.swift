import SwiftUI
import AVKit

struct ItemDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let itemID: UUID

    @State private var showingEdit = false
    @State private var confirmingDelete = false
    @State private var selectedMedia = 0

    private var item: Item? {
        store.items.first { $0.id == itemID }
    }

    var body: some View {
        Group {
            if let item {
                content(item)
            } else {
                ContentUnavailableView("这件东西已经删了", systemImage: "trash")
            }
        }
        .navigationTitle(item?.name ?? "记物")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if item != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showingEdit = true
                        } label: {
                            Label("编辑", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            confirmingDelete = true
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showingEdit) {
            if let item {
                ItemEditView(existing: item)
            }
        }
        .confirmationDialog("删掉这条记录？照片视频也会一起删。",
                            isPresented: $confirmingDelete,
                            titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let item {
                    store.delete(item)
                }
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func content(_ item: Item) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if item.media.isEmpty {
                    ZStack {
                        RoundedRectangle(cornerRadius: Design.corner, style: .continuous)
                            .fill(Color.secondary.opacity(0.1))
                        VStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text("还没拍位置照片，点右上角编辑补一张")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: 220)
                } else {
                    TabView(selection: $selectedMedia) {
                        ForEach(Array(item.media.enumerated()), id: \.element.id) { index, ref in
                            mediaPage(ref)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: item.media.count > 1 ? .automatic : .never))
                    .frame(height: 360)
                    .clipShape(RoundedRectangle(cornerRadius: Design.corner, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text(item.name)
                        .font(.title2.weight(.bold))

                    if !item.location.isEmpty {
                        Label(item.location, systemImage: "mappin.and.ellipse")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)
                    }

                    HStack(spacing: 8) {
                        Label(item.category, systemImage: Categories.icon(for: item.category))
                        Text("·")
                        Text("更新于 \(item.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                    if !item.note.isEmpty {
                        Text(item.note)
                            .font(.body)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.secondary.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .softAppear()
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func mediaPage(_ ref: MediaRef) -> some View {
        switch ref.kind {
        case .photo:
            MediaLargeImage(ref: ref)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.04))
        case .video:
            VideoPlayer(player: AVPlayer(url: store.mediaURL(ref)))
        }
    }
}
