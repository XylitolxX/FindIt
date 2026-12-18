import SwiftUI
import AVKit

struct ItemDetailView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var lock: AppLock
    @Environment(\.dismiss) var dismiss
    let itemID: UUID

    @State private var showingEdit = false
    @State private var confirmingDelete = false
    @State private var selectedMedia = 0
    @State private var showingUpdateLocation = false
    @State private var unlockedSensitive = false
    @State private var markingPhoto = false

    private var item: Item? {
        store.items.first { $0.id == itemID }
    }

    private var needsSensitiveUnlock: Bool {
        guard let item, LockConfig.enabled, LockConfig.scope == .sensitive else { return false }
        return LockConfig.isSensitive(item) && !unlockedSensitive
    }

    var body: some View {
        Group {
            if let item {
                if needsSensitiveUnlock {
                    sensitiveGate
                } else {
                    content(item)
                }
            } else {
                ContentUnavailableView("这件东西已经删了", systemImage: "trash")
            }
        }
        .navigationTitle(item?.name ?? "记物")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if item != nil && !needsSensitiveUnlock {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showingEdit = true
                        } label: {
                            Label("编辑", systemImage: "pencil")
                        }
                        if let item, !item.location.isEmpty {
                            NavigationLink {
                                QRLabelView(location: item.location)
                            } label: {
                                Label("生成二维码标签", systemImage: "qrcode")
                            }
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
        .sheet(isPresented: $showingUpdateLocation) {
            if let item {
                UpdateLocationView(item: item)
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
        .onAppear {
            store.touchViewed(itemID)
        }
    }

    private var sensitiveGate: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)
            Text("证件和贵重物品已锁定")
                .font(.headline)
            Button {
                lock.authenticate(reason: "查看证件/贵重物品") { ok in
                    if ok { unlockedSensitive = true }
                }
            } label: {
                Label("用 Face ID 查看", systemImage: "faceid")
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.brandPrimary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageGlow()
        .softAppear()
    }

    @ViewBuilder
    private func content(_ item: Item) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                mediaSection(item)
                locationCard(item)
                actionsRow(item)
                infoSection(item)
                if !item.locationHistory.isEmpty {
                    historySection(item)
                }
            }
            .padding(16)
        }
        .pageGlow()
    }

    @ViewBuilder
    private func mediaSection(_ item: Item) -> some View {
        if item.media.isEmpty {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Categories.color(for: item.category).opacity(0.30),
                                 Design.brandBright.opacity(0.22)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                VStack(spacing: 10) {
                    IconTile(systemImage: Categories.icon(for: item.category),
                             size: 72, color: Categories.color(for: item.category))
                    Text("还没拍位置照片，点右上角编辑补一张")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 220)
        } else {
            VStack(spacing: 8) {
                TabView(selection: $selectedMedia) {
                    ForEach(Array(item.media.enumerated()), id: \.element.id) { index, ref in
                        mediaPage(ref, item: item)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: item.media.count > 1 ? .automatic : .never))
                .frame(height: 360)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.16), radius: 18, y: 8)

                if selectedMedia < item.media.count, item.media[selectedMedia].kind == .photo {
                    Button {
                        markingPhoto.toggle()
                    } label: {
                        Label(markingPhoto ? "点照片圈出物品位置" : "在照片上标注物品",
                              systemImage: "scope")
                            .font(.subheadline)
                    }
                    .buttonStyle(.bordered)
                    .clipShape(Capsule())
                }
            }
        }
    }

    /// 位置大字玻璃卡：找东西时扫一眼就知道在哪
    @ViewBuilder
    private func locationCard(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.name)
                    .font(.title2.weight(.bold))
                if item.quantity > 1 {
                    Text("×\(item.quantity)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if item.status != .inPlace {
                    Label(item.status.rawValue, systemImage: item.status.icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            if item.location.isEmpty {
                Text("还没记位置")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
            } else {
                Label(item.location, systemImage: "mappin.and.ellipse")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Categories.color(for: item.category))
            }
            ForEach(item.extraLocations, id: \.self) { extra in
                Label(extra, systemImage: "mappin")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if item.status == .lentOut && !item.lentTo.isEmpty {
                Text("借给了：\(item.lentTo)")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(corner: 22, tint: Categories.color(for: item.category))
        .softAppear()
    }

    @ViewBuilder
    private func actionsRow(_ item: Item) -> some View {
        VStack(spacing: 10) {
            Button {
                showingUpdateLocation = true
            } label: {
                Label("更新位置", systemImage: "location.fill.viewfinder")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.brandPrimary)

            HStack(spacing: 10) {
                if item.status == .inPlace {
                    Button {
                        setStatus(item, .lentOut)
                    } label: {
                        Label("标记借出", systemImage: "person.crop.circle.badge.clock")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .glassCapsule()
                    Button {
                        setStatus(item, .takenAway)
                    } label: {
                        Label("不在这", systemImage: "bag")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .glassCapsule()
                } else {
                    Button {
                        setStatus(item, .inPlace)
                    } label: {
                        Label("已归还/放回原位", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .glassCapsule()
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
        }
    }

    private func setStatus(_ item: Item, _ status: ItemStatus) {
        var updated = item
        updated.status = status
        if status == .inPlace { updated.lentTo = "" }
        store.update(updated)
    }

    @ViewBuilder
    private func infoSection(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label(item.category, systemImage: Categories.icon(for: item.category))
                Text("·")
                Text("更新于 \(item.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                if let viewed = item.lastViewedAt {
                    Text("·")
                    Text("上次查看 \(viewed.formatted(date: .abbreviated, time: .omitted))")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if item.isConsumable {
                HStack {
                    Label("剩余约 \(item.remainingPercent)%\(item.unit.isEmpty ? "" : "（\(item.unit)）")",
                          systemImage: "gauge.with.dots.needle.33percent")
                        .foregroundStyle(item.isLowStock ? .red : .primary)
                    Spacer()
                    Stepper("", value: Binding(
                        get: { item.remainingPercent },
                        set: { newValue in
                            var updated = item
                            updated.remainingPercent = min(100, max(0, newValue))
                            store.update(updated)
                            ReminderService.notifyLowStock(updated)
                        }
                    ), in: 0...100, step: 10)
                    .labelsHidden()
                }
                ProgressView(value: Double(item.remainingPercent), total: 100)
                    .tint(item.isLowStock ? .red : Color.accentColor)
                if item.isLowStock {
                    Text("快用完了，记得补货。")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                }
            }

            if let expiry = item.expiryDate {
                Label("过期日期：\(expiry.formatted(date: .abbreviated, time: .omitted))\(item.isExpired ? "（已过期）" : "")",
                      systemImage: "calendar.badge.exclamationmark")
                    .foregroundStyle(item.isExpired || item.expiresSoon ? .red : .primary)
            }
            if let purchase = item.purchaseDate {
                Label("购买日期：\(purchase.formatted(date: .abbreviated, time: .omitted))",
                      systemImage: "bag")
                    .foregroundStyle(.secondary)
            }
            if let warranty = item.warrantyEndDate {
                Label("保修到期：\(warranty.formatted(date: .abbreviated, time: .omitted))\(item.warrantyExpired ? "（已过保）" : "")",
                      systemImage: "shield.lefthalf.filled")
                    .foregroundStyle(item.warrantyExpired ? .secondary : .primary)
            }

            if !item.note.isEmpty {
                Text(item.note)
                    .font(.body)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            ForEach(CategorySchema.fields(for: item.category)) { field in
                if let value = item.extraFields[field.key], !value.isEmpty {
                    Label("\(field.label)：\(value)", systemImage: field.icon)
                }
            }
            if !item.keywords.isEmpty {
                Text("关键词：\(item.keywords.joined(separator: "、"))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(corner: 20)
        .softAppear()
    }

    @ViewBuilder
    private func historySection(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("位置历史")
                .font(.headline)
            ForEach(item.locationHistory.sorted { $0.date > $1.date }) { record in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.location.isEmpty ? "未记位置" : record.location)
                            .font(.subheadline)
                        Text("\(record.date.formatted(date: .abbreviated, time: .shortened))\(record.note.isEmpty ? "" : " · " + record.note)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard()
    }

    @ViewBuilder
    private func mediaPage(_ ref: MediaRef, item: Item) -> some View {
        switch ref.kind {
        case .photo:
            GeometryReader { geo in
                ZStack {
                    MediaLargeImage(ref: ref)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .background(Color.black.opacity(0.04))
                    if let x = item.markerX, let y = item.markerY {
                        Circle()
                            .strokeBorder(Color.red, lineWidth: 3)
                            .frame(width: 56, height: 56)
                            .position(x: geo.size.width * x, y: geo.size.height * y)
                            .shadow(radius: 3)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { point in
                    guard markingPhoto else { return }
                    var updated = item
                    updated.markerX = min(1, max(0, point.x / geo.size.width))
                    updated.markerY = min(1, max(0, point.y / geo.size.height))
                    store.update(updated)
                    markingPhoto = false
                }
            }
        case .video:
            VideoPlayer(player: AVPlayer(url: store.mediaURL(ref)))
        }
    }
}

/// 更新位置一键操作：拍新照片、选常用位置，旧位置进历史
struct UpdateLocationView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let item: Item

    @State private var newLocation = ""
    @State private var newPhoto: UIImage?
    @State private var pickerMode: PickerMode?
    @State private var notHere = false

    var body: some View {
        NavigationStack {
            Form {
                Section("现在放在哪") {
                    TextField("新位置，比如：书房>书柜>顶层", text: $newLocation)
                    if !store.commonLocations.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.commonLocations.prefix(10), id: \.self) { loc in
                                    Chip(title: loc, selected: newLocation == loc) {
                                        newLocation = loc
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                Section("拍新位置照片（可选）") {
                    if let newPhoto {
                        Image(uiImage: newPhoto)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    HStack(spacing: 10) {
                        Button {
                            pickerMode = .cameraPhoto
                        } label: {
                            Label("拍照", systemImage: "camera.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .glassCapsule()
                        Button {
                            pickerMode = .library
                        } label: {
                            Label("相册", systemImage: "photo.on.rectangle")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .glassCapsule()
                    }
                    .buttonStyle(.plain)
                }
                Section {
                    Toggle("不在这了（先标记拿走）", isOn: $notHere)
                } footer: {
                    Text("旧位置会保留在位置历史里，随时能查之前放过哪。")
                }
            }
            .navigationTitle("更新位置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(newLocation.trimmingCharacters(in: .whitespaces).isEmpty && !notHere)
                        .fontWeight(.semibold)
                }
            }
            .sheet(item: $pickerMode) { mode in
                CameraPicker(mode: mode) { image in
                    newPhoto = image
                } onVideo: { _ in }
                .ignoresSafeArea()
            }
        }
    }

    private func save() {
        var updated = item
        updated.locationHistory.append(LocationRecord(
            location: item.location,
            note: notHere ? "标记不在这" : "更新位置前"))
        if notHere {
            updated.status = .takenAway
        } else {
            updated.location = newLocation.trimmingCharacters(in: .whitespaces)
            updated.status = .inPlace
            updated.lentTo = ""
            updated.markerX = nil
            updated.markerY = nil
        }
        if let newPhoto, let ref = store.savePhoto(newPhoto) {
            updated.media.insert(ref, at: 0)
        }
        store.update(updated)
        dismiss()
    }
}
