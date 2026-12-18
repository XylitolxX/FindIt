import SwiftUI

/// 个性化调色：预设主题一键套用、调色盘选色、组件颜色分别调。
/// 所有改动实时生效全 App 并存本地；顶部是真实主页缩略预览。
/// 自定义色自动配协调渐变 + 对比度修正，选什么色都不会灾难。
struct PersonalizeView: View {
    @ObservedObject private var theme = ThemeSettings.shared
    @Environment(\.colorScheme) private var scheme
    /// 调色盘当前编辑的组件颜色，完全由用户自由选
    @State private var target: ColorRole = .brand
    /// 拖动中指示点放大，跟手更明显
    @State private var paletteDragging = false
    @State private var hueDragging = false

    /// 调色盘预设色板
    private let swatches: [String] = [
        "0D6B8C", "1AADBF", "007AFF", "5E3FA8", "AF52DE", "FF2D55",
        "D14D7E", "FF9500", "F5A623", "1E7A4C", "34C759", "1C1C1E",
    ]

    var body: some View {
        // 用 ScrollView 而非 List：List 同一行多个按钮会被行点击吞掉，
        // 色点/预设点不了就是这个原因。ScrollView 里每个控件独立响应。
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                group("实时预览",
                      footer: "当前主题：\(theme.presetName)。拖调色盘时这里和主界面实时变色，深浅模式都适配，只存在这台手机里。") {
                    homeThumbnail
                }
                group("预设主题") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()),
                                        GridItem(.flexible())], spacing: 12) {
                        ForEach(ThemePreset.all) { preset in
                            presetTile(preset)
                        }
                    }
                }
                group("无级调色盘",
                      footer: "先选要改的组件，再拖长方形色板和下面的色相条，选什么就是什么，不限制预设。智能协调只在你点的时候才帮你配整套，不会覆盖你的选择。") {
                    VStack(spacing: 16) {
                        targetChips
                        colorPalette
                        swatchRow
                        Button {
                            coordinateWholeSet()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "wand.and.stars")
                                Text("按主色智能协调整套")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(Design.brand)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(Design.brand.opacity(0.12), in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.pressable)
                        VStack(spacing: 0) {
                            colorRow("品牌主色", keyPath: \.brandHex, role: .brand)
                            Divider().padding(.leading, 54)
                            colorRow("Hero 渐变终点", keyPath: \.heroEndHex, role: .heroEnd)
                            Divider().padding(.leading, 54)
                            colorRow("按钮颜色", keyPath: \.buttonHex, role: .button)
                            Divider().padding(.leading, 54)
                            colorRow("辅色（光晕点缀）", keyPath: \.accentHex, role: .accent)
                        }
                    }
                    .padding(16)
                    .glassCard()
                }
                group("分类配色方案",
                      footer: "10 大类的颜色风格，列表、磁贴、详情一起变。") {
                    VStack(spacing: 12) {
                        Picker("分类配色", selection: $theme.categorySchemeRaw) {
                            ForEach(CategoryColorScheme.allCases) { scheme in
                                Text(scheme.rawValue).tag(scheme.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                        categoryDots
                    }
                    .padding(16)
                    .glassCard()
                }
                group("界面质感") {
                    VStack(spacing: 14) {
                        sliderRow("背景光晕强度", value: $theme.glowIntensity,
                                  range: 0...1.6, icon: "sun.max.fill")
                        sliderRow("卡片圆角", value: $theme.cardCorner,
                                  range: 8...30, icon: "square.on.square")
                        sliderRow("卡片投影", value: $theme.shadowIntensity,
                                  range: 0...1.6, icon: "shadow")
                    }
                    .padding(16)
                    .glassCard()
                }
                Button(role: .destructive) {
                    withAnimation(Design.fade) { theme.resetToDefault() }
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemImage: "arrow.counterclockwise",
                                 size: 30, color: .gray)
                        Text("恢复默认（深青蓝）")
                        Spacer()
                    }
                    .padding(14)
                    .glassCard()
                    .contentShape(RoundedRectangle(cornerRadius: Design.corner,
                                                   style: .continuous))
                }
                .buttonStyle(.pressable)
            }
            .padding(.horizontal, Design.pagePadding)
            .padding(.vertical, 12)
        }
        .pageGlow()
        .navigationTitle("个性化")
        .navigationBarTitleDisplayMode(.large)
    }

    @ViewBuilder
    private func group<Content: View>(_ title: String, footer: String? = nil,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
            content()
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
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
            dockItem("shippingbox.fill", "FindIt", selected: true)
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
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
        let selected = theme[keyPath: target.keyPath] == hex
        let color = Color(hex: hex)
        return Button {
            pickSwatch(hex)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(LinearGradient(colors: [color.lightened(0.16), color],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                    .frame(width: 44, height: 44)
                RoundedRectangle(cornerRadius: 15, style: .continuous)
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
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(.white.opacity(0.55), lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Design.brand : Color.clear,
                                  lineWidth: 2.5)
                    .padding(-4)
            )
            .shadow(color: color.opacity(0.45), radius: 7, y: 3)
            .scaleEffect(selected ? 1.08 : 1)
            .animation(Design.press, value: selected)
            .frame(width: 54, height: 54)
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    /// 点色块：只改当前选中的组件，选什么就是什么
    private func pickSwatch(_ hex: String) {
        withAnimation(Design.fade) {
            theme[keyPath: target.keyPath] = hex
            theme.markCustom()
        }
    }

    /// 智能协调：仅用户主动点时，按主色配渐变终点/按钮/辅色
    private func coordinateWholeSet() {
        withAnimation(Design.fade) {
            let base = Color(hex: theme.brandHex)
            theme.heroEndHex = base.coordinatedGradientEnd().hexString
            theme.buttonHex = theme.brandHex
            theme.accentHex = base.hueShifted(0.08).lightened(0.10).hexString
            theme.markCustom()
        }
    }

    // MARK: - 组件颜色行

    private enum ColorRole: String, CaseIterable, Identifiable {
        case brand = "主色"
        case heroEnd = "渐变终点"
        case button = "按钮"
        case accent = "辅色"
        var id: String { rawValue }
        var keyPath: ReferenceWritableKeyPath<ThemeSettings, String> {
            switch self {
            case .brand: return \.brandHex
            case .heroEnd: return \.heroEndHex
            case .button: return \.buttonHex
            case .accent: return \.accentHex
            }
        }
    }

    // MARK: - 无级调色盘（长方形色域面 + 色相条，苹果式大圆角，拖动实时生效）

    private var targetChips: some View {
        HStack(spacing: 8) {
            ForEach(ColorRole.allCases) { role in
                Chip(title: role.rawValue, selected: target == role,
                     dotColor: Color(hex: theme[keyPath: role.keyPath])) {
                    withAnimation(Design.press) { target = role }
                }
            }
            Spacer()
        }
    }

    private var currentHSB: (h: Double, s: Double, b: Double) {
        Color(hex: theme[keyPath: target.keyPath]).hsb
    }

    private func setTargetColor(h: Double, s: Double, b: Double) {
        let color = Color(hue: h, saturation: s, brightness: b)
        theme[keyPath: target.keyPath] = color.hexString
        theme.markCustom()
    }

    /// 长方形调色盘：上方色域面横向饱和度、纵向明度，下方色相条。
    /// 四角苹果式大圆角（continuous squircle），玻璃描边 + 顶部高光。
    private var colorPalette: some View {
        let hsb = currentHSB
        return VStack(spacing: 14) {
            svField(hsb: hsb)
                .frame(height: 232)
            hueBar(hsb: hsb)
                .frame(height: 38)
        }
    }

    private func svField(hsb: (h: Double, s: Double, b: Double)) -> some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return GeometryReader { geo in
            ZStack {
                shape.fill(LinearGradient(
                    colors: [.white,
                             Color(hue: hsb.h, saturation: 1, brightness: 1)],
                    startPoint: .leading, endPoint: .trailing))
                shape.fill(LinearGradient(colors: [.clear, .black],
                                          startPoint: .top, endPoint: .bottom))
                // 顶部玻璃高光
                shape.fill(LinearGradient(
                    colors: [.white.opacity(0.22), .clear],
                    startPoint: .top, endPoint: .center))
                    .allowsHitTesting(false)
                // 拖动指示点：双层白环 + 当前色芯
                ZStack {
                    Circle().fill(.white)
                        .frame(width: 32, height: 32)
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                    Circle()
                        .fill(Color(hue: hsb.h, saturation: hsb.s,
                                    brightness: hsb.b))
                        .frame(width: 24, height: 24)
                    Circle().strokeBorder(.white.opacity(0.65), lineWidth: 1)
                        .frame(width: 24, height: 24)
                }
                .scaleEffect(paletteDragging ? 1.18 : 1)
                .animation(Design.press, value: paletteDragging)
                .position(x: min(max(hsb.s * geo.size.width, 18),
                                 geo.size.width - 18),
                          y: min(max((1 - hsb.b) * geo.size.height, 18),
                                 geo.size.height - 18))
                .allowsHitTesting(false)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.55), lineWidth: 1))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08),
                                        lineWidth: 0.5).padding(0.5))
            .shadow(color: Color(hue: hsb.h, saturation: hsb.s,
                                 brightness: hsb.b).opacity(0.35),
                    radius: 16, y: 8)
            .contentShape(shape)
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let s = min(max(value.location.x / geo.size.width, 0), 1)
                        let b = 1 - min(max(value.location.y / geo.size.height, 0), 1)
                        paletteDragging = true
                        setTargetColor(h: hsb.h, s: s, b: b)
                    }
                    .onEnded { _ in paletteDragging = false }
            )
        }
    }

    private func hueBar(hsb: (h: Double, s: Double, b: Double)) -> some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return GeometryReader { geo in
            ZStack {
                shape.fill(LinearGradient(
                    stops: (0...12).map { i in
                        .init(color: Color(hue: Double(i) / 12,
                                           saturation: 1, brightness: 1),
                              location: Double(i) / 12)
                    },
                    startPoint: .leading, endPoint: .trailing))
                shape.fill(LinearGradient(
                    colors: [.white.opacity(0.28), .clear],
                    startPoint: .top, endPoint: .center))
                    .allowsHitTesting(false)
                ZStack {
                    Circle().fill(.white)
                        .frame(width: 34, height: 34)
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                    Circle()
                        .fill(Color(hue: hsb.h, saturation: 1, brightness: 1))
                        .frame(width: 26, height: 26)
                    Circle().strokeBorder(.white.opacity(0.65), lineWidth: 1)
                        .frame(width: 26, height: 26)
                }
                .scaleEffect(hueDragging ? 1.18 : 1)
                .animation(Design.press, value: hueDragging)
                .position(x: min(max(hsb.h * geo.size.width, 19),
                                 geo.size.width - 19),
                          y: geo.size.height / 2)
                .allowsHitTesting(false)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.55), lineWidth: 1))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08),
                                        lineWidth: 0.5).padding(0.5))
            .shadow(color: Color(hue: hsb.h, saturation: 1,
                                 brightness: 1).opacity(0.35),
                    radius: 12, y: 6)
            .contentShape(shape)
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let h = min(max(value.location.x / geo.size.width, 0), 1)
                        hueDragging = true
                        setTargetColor(h: h, s: hsb.s, b: hsb.b)
                    }
                    .onEnded { _ in hueDragging = false }
            )
        }
    }

    private func colorRow(_ title: String,
                          keyPath: ReferenceWritableKeyPath<ThemeSettings, String>,
                          role: ColorRole) -> some View {
        let binding = Binding<Color>(
            get: { Color(hex: theme[keyPath: keyPath]) },
            set: { newColor in
                // 完全自由选：选什么就是什么，不自动改其他组件
                theme[keyPath: keyPath] = newColor.hexString
                theme.markCustom()
            }
        )
        return HStack(spacing: 12) {
            Button {
                withAnimation(Design.press) { target = role }
            } label: {
                Image(systemName: target == role
                      ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(target == role ? Design.brand : Color.secondary)
                    .frame(width: 34, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            Circle()
                .fill(Design.gradient(for: Color(hex: theme[keyPath: keyPath])))
                .frame(width: 30, height: 30)
                .overlay(Circle().strokeBorder(.white.opacity(0.55), lineWidth: 1))
                .shadow(color: Color(hex: theme[keyPath: keyPath]).opacity(0.40),
                        radius: 5, y: 2)
            ColorPicker(title, selection: binding, supportsOpacity: false)
        }
        .padding(.vertical, 6)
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
