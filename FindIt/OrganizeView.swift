import SwiftUI

/// 收纳 Tab：不常用的整理类功能归到这里，主页只留记和找。
/// 扫码 / 批量 / 智能整理 / 分类主菜单 / 位置标签 / 搬家导出，一屏看全，一步直达。
struct OrganizeView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var theme = ThemeSettings.shared
    @State private var showingScan = false
    @State private var showingBatch = false
    @State private var newLocation = ""
    @State private var shareItems: [Any]?
    @State private var alertMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    summary
                    tools
                    locations
                    exportSection
                }
                .padding(16)
            }
            .pageGlow()
            .navigationTitle("收纳")
            .navigationBarTitleDisplayMode(.large)
            .sheet(isPresented: $showingScan) { QRScannerView() }
            .sheet(isPresented: $showingBatch) { BatchAddView() }
            .sheet(isPresented: Binding(
                get: { shareItems != nil },
                set: { if !$0 { shareItems = nil } }
            )) {
                if let shareItems { ShareSheet(items: shareItems) }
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

    private var summary: some View {
        HStack(spacing: 12) {
            stat(value: "\(store.items.count)", label: "已记录物品",
                 icon: "shippingbox.fill", color: .blue)
            stat(value: "\(store.commonLocations.count)", label: "位置",
                 icon: "mappin.and.ellipse", color: .orange)
            stat(value: "\(store.drafts.count)", label: "待确认",
                 icon: "tray.and.arrow.down.fill", color: .purple)
        }
        .softAppear()
    }

    private func stat(value: String, label: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(.white.opacity(0.92))
            Text(value)
                .font(.system(.title, design: .rounded).weight(.bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Design.gradient(for: color))
                Circle()
                    .fill(.white.opacity(0.18))
                    .frame(width: 90, height: 90)
                    .blur(radius: 24)
                    .offset(x: 42, y: -34)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .shadow(color: color.opacity(0.35), radius: 12, y: 6)
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "整理工具")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)], spacing: 12) {
            toolCard("扫码看盒子", "qrcode.viewfinder", "扫标签看里面有什么", .teal) {
                showingScan = true
            }
            toolCard("批量连拍", "square.stack.3d.up.fill", "整理抽屉一次记多件", .orange) {
                showingBatch = true
            }
            NavigationLink {
                CategoryManageView()
            } label: {
                toolLabel("智能整理", "wand.and.stars", "分类合并和重新归类", .purple)
            }
            .buttonStyle(.pressable)
            NavigationLink {
                CategoryBrowseView()
            } label: {
                toolLabel("分类主菜单", "square.grid.2x2.fill", "按大类一层层找", .blue)
            }
            .buttonStyle(.pressable)
            NavigationLink {
                SceneLibraryView()
            } label: {
                toolLabel("场景库", "house.fill", "预览全部场景，点开开门沉浸", .green)
            }
            .buttonStyle(.pressable)
            }
        }
        .softAppear(delay: 0.05)
    }

    private func toolCard(_ title: String, _ icon: String, _ subtitle: String,
                          _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { toolLabel(title, icon, subtitle, color) }
            .buttonStyle(.pressable)
    }

    private func toolLabel(_ title: String, _ icon: String, _ subtitle: String,
                           _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            IconTile(systemImage: icon, size: 46, color: color)
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(corner: 20, interactive: true, tint: color)
    }

    private var locations: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "位置和二维码标签",
                          subtitle: "点位置看里面的东西，点二维码生成标签贴盒子上")
            if store.commonLocations.isEmpty {
                Text("记几件东西后，常用位置会自动出现在这里。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .glassCard(corner: 16)
            } else {
                // 位置层级可视化：房间大字分组，柜子/抽屉缩进挂在连接线下，
                // 一眼看清「房间 > 柜子 > 抽屉」的收纳地图
                VStack(spacing: 14) {
                    ForEach(locationTree, id: \.room) { node in
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 10) {
                                RoomArtImage(name: RoomArt.name(for: node.room))
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                Text(node.room)
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("\(node.totalCount) 件")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 14)
                            .padding(.bottom, 6)
                            ForEach(Array(node.entries.enumerated()), id: \.element) { index, location in
                                HStack(spacing: 10) {
                                    // 连接线 + 节点圆点
                                    ZStack(alignment: .top) {
                                        Rectangle()
                                            .fill(Color.primary.opacity(0.12))
                                            .frame(width: 1.5)
                                            .frame(maxHeight: .infinity)
                                        Circle()
                                            .fill(Design.brand)
                                            .frame(width: 8, height: 8)
                                            .padding(.top, 16)
                                    }
                                    .frame(width: 14)
                                    NavigationLink {
                                        BoxItemsView(location: location)
                                    } label: {
                                        HStack(spacing: 10) {
                                            RoomArtImage(name: FurnitureArt.name(forLocation: location))
                                                .frame(width: 52, height: 52)
                                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            Text(locationLabel(location, room: node.room))
                                                .foregroundStyle(.primary)
                                                .multilineTextAlignment(.leading)
                                            Spacer()
                                            Text("\(store.items(atLocation: location).count) 件")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    NavigationLink {
                                        QRLabelView(location: location)
                                    } label: {
                                        Image(systemName: "qrcode")
                                            .foregroundStyle(Design.brand)
                                    }
                                    if store.manualLocations.contains(location) {
                                        Button(role: .destructive) {
                                            store.removeManualLocation(location)
                                        } label: {
                                            Image(systemName: "minus.circle.fill")
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                if index < node.entries.count - 1 {
                                    Divider().padding(.leading, 46)
                                }
                            }
                            Color.clear.frame(height: 8)
                        }
                        .glassCard(corner: 22)
                    }
                }
            }
            HStack(spacing: 10) {
                TextField("添加常用位置，比如：储物间>货架", text: $newLocation)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .glassCard(corner: 12)
                Button {
                    store.addManualLocation(newLocation)
                    newLocation = ""
                } label: {
                    Text("添加")
                        .padding(.horizontal, 20)
                        .padding(.vertical, 11)
                }
                .buttonStyle(.brandPrimary)
                .fixedSize()
                .disabled(newLocation.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .softAppear(delay: 0.1)
    }

    private struct LocationNode {
        let room: String
        let entries: [String]
        var totalCount: Int
    }

    /// 常用位置按房间分组（第一段是房间，其余是柜子/抽屉层级）
    private var locationTree: [LocationNode] {
        var order: [String] = []
        var map: [String: [String]] = [:]
        for location in store.commonLocations {
            let room = location.split(whereSeparator: { ">／/·".contains($0) })
                .first.map { $0.trimmingCharacters(in: .whitespaces) } ?? location
            if map[room] == nil { order.append(room) }
            map[room, default: []].append(location)
        }
        return order.map { room in
            let entries = map[room] ?? []
            let total = entries.reduce(0) { $0 + store.items(atLocation: $1).count }
            return LocationNode(room: room, entries: entries, totalCount: total)
        }
    }

    /// 子层级文案：去掉房间前缀，只留「柜子 > 抽屉」；只有房间时显示「整个房间」
    private func locationLabel(_ location: String, room: String) -> String {
        let parts = location.split(whereSeparator: { ">／/·".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if parts.count <= 1 { return "整个\(room)" }
        return parts.dropFirst().joined(separator: " › ")
    }

    private var exportSection: some View {
        Button {
            if let dir = ExportService.makeExport(store: store) {
                shareItems = [dir]
            } else {
                alertMessage = "导出失败，稍后再试。"
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "shippingbox.and.arrow.backward.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(11)
                    .background(.white.opacity(0.20),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("搬家导出")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("全部清单和照片打包带走")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(16)
            .background(Design.heroGradient,
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Design.brandDeep.opacity(0.32), radius: 14, y: 6)
        }
        .buttonStyle(.pressable)
        .softAppear(delay: 0.15)
    }
}
