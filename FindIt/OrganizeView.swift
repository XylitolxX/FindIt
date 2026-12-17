import SwiftUI

/// 收纳 Tab：不常用的整理类功能归到这里，主页只留记和找。
/// 扫码 / 批量 / 智能整理 / 分类主菜单 / 位置标签 / 搬家导出，一屏看全，一步直达。
struct OrganizeView: View {
    @EnvironmentObject var store: Store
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
            stat(value: "\(store.items.count)", label: "已记物品")
            stat(value: "\(store.commonLocations.count)", label: "位置")
            stat(value: "\(store.drafts.count)", label: "待确认")
        }
        .softAppear()
    }

    private func stat(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.weight(.bold))
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .glassCard(corner: 16)
    }

    private var tools: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)], spacing: 12) {
            toolCard("扫码看盒子", "qrcode.viewfinder", "扫标签看里面有什么") {
                showingScan = true
            }
            toolCard("批量连拍", "square.stack.3d.up.fill", "整理抽屉一次记多件") {
                showingBatch = true
            }
            NavigationLink {
                CategoryManageView()
            } label: {
                toolLabel("智能整理", "wand.and.stars", "分类合并和重新归类")
            }
            .buttonStyle(.pressable)
            NavigationLink {
                CategoryBrowseView()
            } label: {
                toolLabel("分类主菜单", "square.grid.2x2.fill", "按大类一层层找")
            }
            .buttonStyle(.pressable)
        }
        .softAppear(delay: 0.05)
    }

    private func toolCard(_ title: String, _ icon: String, _ subtitle: String,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) { toolLabel(title, icon, subtitle) }
            .buttonStyle(.pressable)
    }

    private func toolLabel(_ title: String, _ icon: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            IconTile(systemImage: icon, size: 44)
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
        .glassCard(corner: 18, interactive: true)
    }

    private var locations: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("位置和二维码标签")
                .font(.headline)
            Text("点位置看里面的东西，点二维码生成标签贴盒子上。")
                .font(.caption)
                .foregroundStyle(.secondary)
            if store.commonLocations.isEmpty {
                Text("记几件东西后，常用位置会自动出现在这里。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .glassCard(corner: 16)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(store.commonLocations.enumerated()), id: \.element) { index, location in
                        HStack(spacing: 10) {
                            NavigationLink {
                                BoxItemsView(location: location)
                            } label: {
                                HStack {
                                    Label(location, systemImage: "mappin.and.ellipse")
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Text("\(store.items(atLocation: location).count) 件")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            NavigationLink {
                                QRLabelView(location: location)
                            } label: {
                                Image(systemName: "qrcode")
                                    .foregroundStyle(Color.accentColor)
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
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        if index < store.commonLocations.count - 1 {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .glassCard(corner: 16)
            }
            HStack(spacing: 10) {
                TextField("添加常用位置，比如：储物间>货架", text: $newLocation)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .glassCard(corner: 12)
                Button("添加") {
                    store.addManualLocation(newLocation)
                    newLocation = ""
                }
                .buttonStyle(.borderedProminent)
                .clipShape(Capsule())
                .disabled(newLocation.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .softAppear(delay: 0.1)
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
                IconTile(systemImage: "shippingbox.and.arrow.backward.fill", size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("搬家导出")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("全部清单和照片打包带走")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .glassCard(corner: 18, interactive: true)
        }
        .buttonStyle(.pressable)
        .softAppear(delay: 0.15)
    }
}
