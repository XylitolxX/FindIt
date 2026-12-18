import SwiftUI

/// 个性化调色：预设主题一键套用、调色盘选色、组件颜色分别调。
/// 所有改动实时生效全 App 并存本地；顶部是真实主页缩略预览。
/// 自定义色自动配协调渐变 + 对比度修正，选什么色都不会灾难。
struct PersonalizeView: View {
    @ObservedObject private var theme = ThemeSettings.shared
    @Environment(\.colorScheme) private var scheme

    /// 调色盘预设色板
    private let swatches: [String] = [
        "0D6B8C", "1AADBF", "007AFF", "5E3FA8", "AF52DE", "FF2D55",
        "D14D7E", "FF9500", "F5A623", "1E7A4C", "34C759", "1C1C1E",
    ]

    var body: some View {
        List {
            Section {
                homeThumbnail
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
            } header: {
                Text("实时预览")
            } footer: {
                Text("当前主题：\(theme.presetName)。改动立刻生效整个 App，深浅模式都适配，只存在这台手机里。颜色太浅时会自动压暗，保证白字看得清。")
            }

            Section("预设主题") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()),
                                    GridItem(.flexible())], spacing: 12) {
                    ForEach(ThemePreset.all) { preset in
                        presetTile(preset)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                swatchRow
                colorRow("品牌主色", keyPath: \.brandHex, role: .brand)
                colorRow("Hero 渐变终点", keyPath: \.heroEndHex, role: .heroEnd)
                colorRow("按钮颜色", keyPath: \.buttonHex, role: .button)
                colorRow("辅色（光晕点缀）", keyPath: \.accentHex, role: .accent)
            } header: {
                Text("调色盘")
            } footer: {
                Text("点色块整套配好：主色换该色，渐变终点和按钮自动协调。点右边色轮可自定义任意颜色。")
            }

            Section {
                Picker("分类配色", selection: $theme.categorySchemeRaw) {
                    ForEach(CategoryColorScheme.allCases) { scheme in
                        Text(scheme.rawValue).tag(scheme.rawValue)
                    }
                }
                categoryDots
            } header: {
                Text("分类配色方案")
            } footer: {
                Text("10 大类的颜色风格，列表、磁贴、详情一起变。")
            }

            Section("界面质感") {
                sliderRow("背景光晕强度", value: $theme.glowIntensity,
                          range: 0...1.6, icon: "sun.max.fill")
                sliderRow("卡片圆角", value: $theme.cardCorner,
                          range: 8...30, icon: "square.on.square")
                sliderRow("卡片投影", value: $theme.shadowIntensity,
                          range: 0...1.6, icon: "shadow")
            }

            Section {
                Button(role: .destructive) {
                    withAnimation(Design.fade) { theme.resetToDefault() }
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemImage: "arrow.counterclockwise",
                                 size: 30, color: .gray)
                        Text("恢复默认（深青蓝）")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .pageGlow()
        .navigationTitle("个性化")
        .navigationBarTitleDisplayMode(.large)
        .animation(Design.fade, value: theme.brandHex)
    }

    // MARK: - 真实主页缩略预览

    private var homeThumbnail: some View {
        VStack(spacing: 12) {
            // Hero 卡缩略
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.20),
                                    in: RoundedRectangle(cornerRadius: 13,
                                                         style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("已记 12 件")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("东西放哪，一问便知")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.88))
                    }
                    Spacer()
                    Circle()
                        .fill(theme.accentColor.opacity(0.9))
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(.white.opacity(0.55),
                                                       lineWidth: 1))
                }
                HStack(spacing: 10) {
                    previewPill("camera.fill", "拍照记")
                    previewPill("mic.fill", "说话记 / 找")
                    Spacer()
                }
            }
            .padding(16)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: Design.corner,
                                     style: .continuous)
                        .fill(Design.heroGradient)
                    Circle()
                        .fill(theme.accentColor.opacity(0.30))
                        .frame(width: 130, height: 130)
                        .blur(radius: 36)
                        .offset(x: 130, y: -55)
                }
                .clipShape(RoundedRectangle(cornerRadius: Design.corner,
                                            style: .continuous))
            }
            .shadow(color: Design.brandDeep.opacity(0.35 * theme.shadowIntensity),
                    radius: 14 * theme.shadowIntensity,
                    y: 7 * theme.shadowIntensity)

            // 物品行缩略
            previewItemRow(icon: "person.text.rectangle.fill",
                           group: "证件贵重", name: "护照", place: "书房保险箱")
            previewItemRow(icon: "headphones",
                           group: "数码电子", name: "耳机", place: "玄关抽屉")

            // 分类色点 + dock 缩略
            categoryDots
            dockThumbnail
        }
        .padding(14)
        .background(Color(.systemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.14 : 0.07),
                              lineWidth: 1)
        )
        .shadow(color: .black.opacity((scheme == .dark ? 0.35 : 0.10)
                                       * theme.shadowIntensity),
                radius: 18 * theme.shadowIntensity,
                y: 8 * theme.shadowIntensity)
    }

    private func previewPill(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
            Text(title)
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Design.buttonGradient, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
        .shadow(color: Design.buttonColor.opacity(0.35), radius: 8, y: 3)
    }

    private func previewItemRow(icon: String, group: String,
                                name: String, place: String) -> some View {
        HStack(spacing: 12) {
            IconTile(systemImage: icon, size: 46,
                     color: Categories.groupColor(for: group))
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(place)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Categories.groupColor(for: group))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Categories.groupColor(for: group).opacity(0.14),
                                in: Capsule())
            }
            Spacer()
            Circle()
                .fill(Categories.groupColor(for: group))
                .frame(width: 9, height: 9)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .glassCard()
    }

    private var dockThumbnail: some View {
        HStack(spacing: 0) {
            dockItem("shippingbox.fill", "记物", selected: true)
            dockItem("sparkles", "助手", selected: false)
            dockItem("archivebox.fill", "收纳", selected: false)
            dockItem("person.crop.circle.fill", "我的", selected: false)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .glassCapsule()
    }

    private func dockItem(_ icon: String, _ title: String,
                          selected: Bool) -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .semibold))
            Text(title)
                .font(.caption2.weight(selected ? .semibold : .medium))
        }
        .foregroundStyle(selected ? Design.brand : Color.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background {
            if selected {
                Capsule().fill(Design.brand.opacity(0.14))
            }
        }
    }

    private var categoryDots: some View {
        HStack(spacing: 8) {
            ForEach(["证件贵重", "数码电子", "家居生活", "健康护理", "工作学习",
                     "家庭成员", "出行运动", "兴趣收藏", "工具维修", "其他"],
                    id: \.self) { group in
                Circle()
                    .fill(Design.gradient(for: Categories.groupColor(for: group)))
                    .frame(width: 18, height: 18)
                    .overlay(Circle().strokeBorder(.white.opacity(0.45),
                                                   lineWidth: 0.5))
                    .shadow(color: Categories.groupColor(for: group).opacity(0.35),
                            radius: 3, y: 1)
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    // MARK: - 预设主题样张卡

    private func presetTile(_ preset: ThemePreset) -> some View {
        let selected = theme.presetName == preset.name
        return Button {
            withAnimation(Design.fade) { theme.apply(preset) }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(.white.opacity(0.30))
                                .frame(width: 22, height: 22)
                            VStack(alignment: .leading, spacing: 3) {
                                Capsule().fill(.white.opacity(0.85))
                                    .frame(width: 34, height: 6)
                                Capsule().fill(.white.opacity(0.55))
                                    .frame(width: 24, height: 5)
                            }
                            Spacer()
                        }
                        Capsule()
                            .fill(LinearGradient(
                                colors: [Color(hex: preset.button),
                                         Color(hex: preset.button).lightened(0.18)],
                                startPoint: .leading, endPoint: .trailing))
                            .frame(width: 52, height: 16)
                            .overlay(Capsule().strokeBorder(.white.opacity(0.45),
                                                            lineWidth: 0.5))
                        HStack(spacing: 4) {
                            ForEach(0..<5, id: \.self) { _ in
                                Circle().fill(.white.opacity(0.75))
                                    .frame(width: 7, height: 7)
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        ZStack {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(LinearGradient(
                                    colors: [Color(hex: preset.brand),
                                             Color(hex: preset.heroEnd)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing))
                            Circle()
                                .fill(Color(hex: preset.accent).opacity(0.45))
                                .frame(width: 56, height: 56)
                                .blur(radius: 16)
                                .offset(x: 34, y: -24)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 18,
                                                    style: .continuous))
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(selected ? Design.brand
                                          : Color.primary.opacity(0.06),
                                          lineWidth: selected ? 2.5 : 0.5)
                    )
                    .shadow(color: Color(hex: preset.brand).opacity(0.35),
                            radius: 10, y: 5)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.30), radius: 3, y: 1)
                            .padding(6)
                    }
                }
                Text(preset.name)
                    .font(.subheadline.weight(selected ? .semibold : .medium))
                    .foregroundStyle(.primary)
            }
        }
        .buttonStyle(.pressable)
    }

    // MARK: - 调色盘大色点

    private var swatchRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(swatches, id: \.self) { hex in
                    swatch(hex)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
        }
    }

    private func swatch(_ hex: String) -> some View {
        let selected = theme.brandHex == hex
        let color = Color(hex: hex)
        return Button {
            pickSwatch(hex)
        } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [color.lightened(0.16), color],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                    .frame(width: 44, height: 44)
                Circle()
                    .fill(LinearGradient(colors: [.white.opacity(0.38), .clear],
                                         startPoint: .top, endPoint: .center))
                    .frame(width: 44, height: 44)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.30), radius: 2, y: 1)
                }
            }
            .overlay(
                Circle().strokeBorder(.white.opacity(0.55), lineWidth: 1)
            )
            .overlay(
                Circle().strokeBorder(selected ? Design.brand : Color.clear,
                                      lineWidth: 2.5)
                    .padding(-4)
            )
            .shadow(color: color.opacity(0.45), radius: 7, y: 3)
            .scaleEffect(selected ? 1.08 : 1)
            .animation(Design.press, value: selected)
        }
        .buttonStyle(.pressable)
    }

    /// 点色块：主色换该色（对比度修正），渐变终点与按钮自动协调
    private func pickSwatch(_ hex: String) {
        withAnimation(Design.fade) {
            let base = Color(hex: hex).correctedForWhiteText()
            theme.brandHex = base.hexString
            theme.heroEndHex = base.coordinatedGradientEnd().hexString
            theme.buttonHex = base.hexString
            theme.markCustom()
        }
    }

    // MARK: - 组件颜色行

    private enum ColorRole {
        case brand, heroEnd, button, accent
    }

    private func colorRow(_ title: String,
                          keyPath: ReferenceWritableKeyPath<ThemeSettings, String>,
                          role: ColorRole) -> some View {
        let binding = Binding<Color>(
            get: { Color(hex: theme[keyPath: keyPath]) },
            set: { newColor in
                switch role {
                case .brand:
                    let base = newColor.correctedForWhiteText()
                    theme.brandHex = base.hexString
                    theme.heroEndHex = base.coordinatedGradientEnd().hexString
                case .heroEnd, .button:
                    theme[keyPath: keyPath] =
                        newColor.correctedForWhiteText().hexString
                case .accent:
                    theme[keyPath: keyPath] = newColor.hexString
                }
                theme.markCustom()
            }
        )
        return HStack(spacing: 12) {
            Circle()
                .fill(Design.gradient(for: Color(hex: theme[keyPath: keyPath])))
                .frame(width: 30, height: 30)
                .overlay(Circle().strokeBorder(.white.opacity(0.55), lineWidth: 1))
                .shadow(color: Color(hex: theme[keyPath: keyPath]).opacity(0.40),
                        radius: 5, y: 2)
            ColorPicker(title, selection: binding, supportsOpacity: false)
        }
    }

    private func sliderRow(_ title: String, value: Binding<Double>,
                           range: ClosedRange<Double>, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                IconTile(systemImage: icon, size: 30, color: Design.brand)
                Text(title)
                Spacer()
                Text(sliderValueText(title: title, value: value.wrappedValue))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .tint(Design.brand)
        }
        .padding(.vertical, 2)
    }

    private func sliderValueText(title: String, value: Double) -> String {
        if title == "卡片圆角" {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.0f%%", value * 100)
    }
}
