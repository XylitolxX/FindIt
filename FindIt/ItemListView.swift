import SwiftUI

struct ItemListView: View {
    @EnvironmentObject var store: Store

    @State private var query = ""
    @State private var sort: ItemSort = .recent
    @State private var categoryFilter: String?
    @State private var showingAdd = false

    private var filtered: [Item] {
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
            .searchable(text: $query, prompt: "搜物品、位置、分类")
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
