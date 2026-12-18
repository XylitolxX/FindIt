import SwiftUI
import UIKit

/// 设计系统：苹果原生主流审美 + 品牌设计感。
/// 品牌色取自 App 图标的深青蓝，辅色橙（放大镜）；内容区用柔和渐变光晕和
/// 卡片层次营造设计感，玻璃只留 dock 与悬浮层。深浅两套走语义色 + 光晕浓度。
enum Design {
    static var corner: CGFloat { CGFloat(ThemeSettings.shared.cardCorner) }
    static let smallCorner: CGFloat = 14
    static let pagePadding: CGFloat = 16
    static let fade = Animation.spring(response: 0.58, dampingFraction: 0.86)
    static let morph = Animation.spring(response: 0.5, dampingFraction: 0.62)
    static let press = Animation.spring(response: 0.32, dampingFraction: 0.72)
    /// 液态玻璃形变：低阻尼弹性，像视频里胶囊拉伸/合并/分裂
    static let liquid = Animation.spring(response: 0.52, dampingFraction: 0.58)
    static let liquidFast = Animation.spring(response: 0.38, dampingFraction: 0.52)

    /// 个性化主题色：全部来自 ThemeSettings，用户在「我的 → 个性化」里调，
    /// 改完实时生效全 App（根视图观察 ThemeSettings.shared 触发重绘）。
    static var brand: Color { ThemeSettings.shared.brandColor }
    static var brandDeep: Color { ThemeSettings.shared.brandColor }
    static var brandBright: Color { ThemeSettings.shared.heroEndColor }
    static var warm: Color { ThemeSettings.shared.accentColor }
    static var buttonColor: Color { ThemeSettings.shared.buttonColorValue }

    /// Hero 渐变：品牌主色 → 渐变终点色
    static var heroGradient: LinearGradient {
        LinearGradient(colors: [brandDeep, brandBright],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// 按钮渐变：按钮色 → 同色提亮
    static var buttonGradient: LinearGradient {
        LinearGradient(colors: [buttonColor, buttonColor.lightened(0.18)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func gradient(for color: Color) -> LinearGradient {
        LinearGradient(colors: [color.opacity(0.82), color],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// 分类配色：按大类给稳定颜色，列表/磁贴/chip/详情共用一套
extension Categories {
    static func color(for category: String) -> Color {
        ThemeSettings.shared.categoryColor(classic: classicColor(for: category),
                                           group: groupName(for: category))
    }

    private static func classicColor(for category: String) -> Color {
        switch groupName(for: category) {
        case "证件贵重": return .indigo
        case "数码电子": return .blue
        case "家居生活": return .orange
        case "健康护理": return .pink
        case "工作学习": return .purple
        case "家庭成员": return .green
        case "出行运动": return .teal
        case "兴趣收藏": return .red
        case "工具维修": return .brown
        default: return .gray
        }
    }

    static func groupColor(for groupName: String) -> Color {
        ThemeSettings.shared.categoryColor(classic: classicGroupColor(for: groupName),
                                           group: groupName)
    }

    private static func classicGroupColor(for groupName: String) -> Color {
        switch groupName {
        case "证件贵重": return .indigo
        case "数码电子": return .blue
        case "家居生活": return .orange
        case "健康护理": return .pink
        case "工作学习": return .purple
        case "家庭成员": return .green
        case "出行运动": return .teal
        case "兴趣收藏": return .red
        case "工具维修": return .brown
        default: return .gray
        }
    }
}

/// 按压回弹：所有可点卡片/按钮统一手感
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(x: configuration.isPressed ? 1.03 : 1,
                         y: configuration.isPressed ? 0.92 : 1,
                         anchor: .bottom)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .saturation(configuration.isPressed ? 1.12 : 1)
            .opacity(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.38, dampingFraction: 0.58),
                       value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

/// 主按钮：品牌渐变胶囊 + 柔和投影（替代扁平纯色条）
struct BrandPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BrandPrimaryLabel(configuration: configuration)
    }
}

private struct BrandPrimaryLabel: View {
    @ObservedObject private var theme = ThemeSettings.shared
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    var body: some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .background(Design.buttonGradient, in: Capsule())
            .shadow(color: Design.buttonColor.opacity(isEnabled ? 0.35 : 0),
                    radius: 10, y: 4)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(x: configuration.isPressed ? 1.04 : 1,
                         y: configuration.isPressed ? 0.90 : 1, anchor: .bottom)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(Design.liquidFast, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == BrandPrimaryButtonStyle {
    static var brandPrimary: BrandPrimaryButtonStyle { BrandPrimaryButtonStyle() }
}

/// 统一图标砖：SF Symbol 白图标 + 双色渐变圆角底 + 顶部高光（iOS 设置/健康式）
struct IconTile: View {
    let systemImage: String
    var size: CGFloat = 52
    var color: Color?
    private var tileColor: Color {
        if let color { return color }
        let palette: [Color] = [.blue, .green, .orange, .purple, .pink, .teal, .indigo, .red]
        let hash = systemImage.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[hash % palette.count]
    }
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(Design.gradient(for: tileColor))
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.22), .clear],
                                     startPoint: .top, endPoint: .center))
            Image(systemName: systemImage)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
    }
}

/// 分区标题：大一号 semibold + 可选副标题，像健康/照片的分区头
struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// 页面背景：纯白底 / 深色深底
    func pageGlow() -> some View {
        modifier(PageGlow())
    }
}

/// 页面背景：纯白底（深色模式对应深底），无山影无渐变晕染。
struct PageGlow: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            Color(.systemBackground)
                .ignoresSafeArea()
        }
    }
}

extension View {
    /// 渐进渐出入场：淡入 + 微缩放 + 轻微上浮
    func softAppear(delay: Double = 0) -> some View {
        modifier(SoftAppear(delay: delay))
    }
}

struct SoftAppear: ViewModifier {
    var delay: Double = 0
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.97)
            .offset(y: shown ? 0 : 8)
            .blur(radius: shown ? 0 : 3)
            .onAppear {
                withAnimation(Design.fade.delay(delay)) { shown = true }
            }
    }
}

struct Chip: View {
    @ObservedObject private var theme = ThemeSettings.shared
    let title: String
    let selected: Bool
    var dotColor: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let dotColor {
                    Circle()
                        .fill(selected ? Color.white : dotColor)
                        .frame(width: 7, height: 7)
                }
                Text(title)
                    .font(.subheadline.weight(selected ? .semibold : .medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(selected ? .white : .primary)
            .background {
                if selected {
                    Capsule().fill(Design.buttonGradient)
                } else {
                    Capsule().fill(Color(.secondarySystemBackground))
                }
            }
            .overlay(
                Capsule().strokeBorder(Color.primary.opacity(selected ? 0 : 0.06),
                                       lineWidth: 0.5)
            )
            .shadow(color: selected ? Design.buttonColor.opacity(0.30) : .clear,
                    radius: 6, y: 3)
        }
        .buttonStyle(.pressable)
        .animation(Design.fade, value: selected)
    }
}

// MARK: - 原生液态玻璃（iOS 26+ glassEffect，低版本系统 Material 回退）

extension View {
    /// 内容卡片：二级分组底 + 顶部高光 + 发丝边 + 柔和投影，层次分明不扁平。
    /// tint 不为空时叠一层分类色渐变洗色。
    func glassCard(corner: CGFloat = Design.corner, interactive: Bool = false,
                   tint: Color? = nil) -> some View {
        modifier(GlassCard(corner: corner, tint: tint))
    }

    @ViewBuilder
    func glassCapsule(interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: Capsule())
            } else {
                self.glassEffect(.regular, in: Capsule())
            }
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5))
        }
    }

    /// 原生液态玻璃面（iOS 26 glassEffect 折射+高光，低版本 Material 回退）。
    /// 形变时圆角/尺寸由调用方动画驱动，玻璃本体随形拉伸。
    @ViewBuilder
    func liquidGlass(corner: CGFloat = 28, tint: Color? = nil,
                     interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
            if let tint, interactive {
                self.glassEffect(.regular.tint(tint).interactive(), in: shape)
            } else if let tint {
                self.glassEffect(.regular.tint(tint), in: shape)
            } else if interactive {
                self.glassEffect(.regular.interactive(), in: shape)
            } else {
                self.glassEffect(.regular, in: shape)
            }
        } else {
            self.background(.ultraThinMaterial,
                            in: RoundedRectangle(cornerRadius: corner, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.65),
                                                    .white.opacity(0.12),
                                                    .black.opacity(0.08)],
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing),
                            lineWidth: 0.8))
        }
    }

    /// 玻璃件身份：同一 GlassEffectContainer 内靠近时液态合并、远离时分裂
    @ViewBuilder
    func liquidGlassID(_ id: String, in namespace: Namespace.ID) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffectID(id, in: namespace)
        } else {
            self
        }
    }
}

/// 玻璃容器：内部玻璃件形变/位移时像水滴一样粘连合并（视频同款机制）
struct LiquidGlassContainer<Content: View>: View {
    var spacing: CGFloat = 18
    @ViewBuilder var content: () -> Content
    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

/// 玻璃高光扫过：形变/按压时一道折射光划过表面
struct LiquidHighlight: View {
    var active: Bool
    var corner: CGFloat = 28
    var body: some View {
        GeometryReader { geo in
            LinearGradient(colors: [.clear, .white.opacity(0.55), .clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: geo.size.width * 0.55)
                .offset(x: active ? geo.size.width * 0.85 : -geo.size.width * 0.75)
                .animation(.easeInOut(duration: 0.55), value: active)
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .allowsHitTesting(false)
    }
}

struct GlassCard: ViewModifier {
    @ObservedObject private var theme = ThemeSettings.shared
    @Environment(\.colorScheme) private var scheme
    let corner: CGFloat
    var tint: Color?
    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(Color(.secondarySystemBackground))
                    if let tint {
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .fill(LinearGradient(
                                colors: [tint.opacity(scheme == .dark ? 0.26 : 0.16),
                                         tint.opacity(0.02)],
                                startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(LinearGradient(
                            colors: [.white.opacity(scheme == .dark ? 0.06 : 0.35), .clear],
                            startPoint: .top, endPoint: .center))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.10 : 0.05),
                                  lineWidth: 0.5)
            )
            .shadow(color: .black.opacity((scheme == .dark ? 0.25 : 0.06)
                                            * ThemeSettings.shared.shadowIntensity),
                    radius: 12 * ThemeSettings.shared.shadowIntensity,
                    y: 4 * ThemeSettings.shared.shadowIntensity)
    }
}

/// 外观三档：跟随系统 / 洁白 / 暗黑
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system = "跟随系统"
    case light = "洁白"
    case dark = "暗黑"
    var id: String { rawValue }
    static let defaultsKey = "appearance_mode"
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
}

extension View {
    /// 原生 dock：iOS 26 系统 TabBar 液态玻璃且不自动收缩变短，低版本保持系统样式
    @ViewBuilder
    func nativeDock() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.never)
        } else {
            self
        }
    }
}

// MARK: - 个性化主题（调色盘）

/// 分类配色方案
enum CategoryColorScheme: String, CaseIterable, Identifiable {
    case classic = "经典彩色"
    case mono = "品牌同色系"
    case pastel = "柔和马卡龙"
    case gray = "黑白灰阶"
    var id: String { rawValue }
}

/// 一套预设主题：一键套用品牌/渐变/按钮/辅色/分类方案/光晕/圆角/投影
struct ThemePreset: Identifiable {
    let name: String
    let brand: String
    let heroEnd: String
    let button: String
    let accent: String
    let categoryScheme: CategoryColorScheme
    let glow: Double
    let corner: Double
    let shadow: Double
    var id: String { name }
}

extension ThemePreset {
    static let all: [ThemePreset] = [
        ThemePreset(name: "深青蓝", brand: "0D6B8C", heroEnd: "1AADBF",
                    button: "0D6B8C", accent: "FF9500",
                    categoryScheme: .classic, glow: 1.0, corner: 20, shadow: 1.0),
        ThemePreset(name: "紫靛", brand: "5E3FA8", heroEnd: "8E6BE8",
                    button: "6A4BC4", accent: "FF7AB6",
                    categoryScheme: .classic, glow: 1.1, corner: 22, shadow: 1.0),
        ThemePreset(name: "橙暖", brand: "D96C1E", heroEnd: "F5A623",
                    button: "E07B24", accent: "E5484D",
                    categoryScheme: .pastel, glow: 1.1, corner: 20, shadow: 0.9),
        ThemePreset(name: "绿野", brand: "1E7A4C", heroEnd: "3CB371",
                    button: "21875A", accent: "F2C14E",
                    categoryScheme: .classic, glow: 0.9, corner: 18, shadow: 0.9),
        ThemePreset(name: "粉樱", brand: "D14D7E", heroEnd: "F28BB4",
                    button: "D95D8C", accent: "8E6BE8",
                    categoryScheme: .pastel, glow: 1.2, corner: 24, shadow: 0.8),
        ThemePreset(name: "黑白极简", brand: "1C1C1E", heroEnd: "48484A",
                    button: "1C1C1E", accent: "8E8E93",
                    categoryScheme: .gray, glow: 0.4, corner: 14, shadow: 0.6),
    ]
}

/// 每用户主题快照（存该用户目录 settings.json，多用户隔离）
struct ThemeSnapshot: Codable {
    var presetName: String
    var brandHex: String
    var heroEndHex: String
    var buttonHex: String
    var accentHex: String
    var categorySchemeRaw: String
    var glowIntensity: Double
    var cardCorner: Double
    var shadowIntensity: Double
    var appearanceRaw: String

    static var `default`: ThemeSnapshot {
        let p = ThemePreset.all[0]
        return ThemeSnapshot(presetName: p.name, brandHex: p.brand,
                             heroEndHex: p.heroEnd, buttonHex: p.button,
                             accentHex: p.accent,
                             categorySchemeRaw: p.categoryScheme.rawValue,
                             glowIntensity: p.glow, cardCorner: p.corner,
                             shadowIntensity: p.shadow,
                             appearanceRaw: AppearanceMode.system.rawValue)
    }
}

/// 主题存储：按用户存 settings.json，改动即时发布，根视图观察后全 App 重绘。
/// 切换用户时 bind 到该用户目录；首个用户继承旧版 UserDefaults 主题。
final class ThemeSettings: ObservableObject {
    static let shared = ThemeSettings()

    @Published var presetName: String { didSet { persist() } }
    @Published var brandHex: String { didSet { persist() } }
    @Published var heroEndHex: String { didSet { persist() } }
    @Published var buttonHex: String { didSet { persist() } }
    @Published var accentHex: String { didSet { persist() } }
    @Published var categorySchemeRaw: String { didSet { persist() } }
    @Published var glowIntensity: Double { didSet { persist() } }
    @Published var cardCorner: Double { didSet { persist() } }
    @Published var shadowIntensity: Double { didSet { persist() } }
    @Published var appearanceRaw: String { didSet { persist() } }

    private var settingsURL: URL
    private var suppressPersist = false

    private init() {
        let dir = UserStore.currentDirectory()
        settingsURL = dir.appendingPathComponent("settings.json")
        if let snapshot = Self.loadSnapshot(from: dir) {
            presetName = snapshot.presetName
            brandHex = snapshot.brandHex
            heroEndHex = snapshot.heroEndHex
            buttonHex = snapshot.buttonHex
            accentHex = snapshot.accentHex
            categorySchemeRaw = snapshot.categorySchemeRaw
            glowIntensity = snapshot.glowIntensity
            cardCorner = snapshot.cardCorner
            shadowIntensity = snapshot.shadowIntensity
            appearanceRaw = snapshot.appearanceRaw
        } else {
            // 首个用户：继承旧版单用户主题（UserDefaults），之后写进他的目录
            let d = UserDefaults.standard
            let fallback = ThemePreset.all[0]
            presetName = d.string(forKey: "theme_preset") ?? fallback.name
            brandHex = d.string(forKey: "theme_brand") ?? fallback.brand
            heroEndHex = d.string(forKey: "theme_hero_end") ?? fallback.heroEnd
            buttonHex = d.string(forKey: "theme_button") ?? fallback.button
            accentHex = d.string(forKey: "theme_accent") ?? fallback.accent
            categorySchemeRaw = d.string(forKey: "theme_category_scheme")
                ?? fallback.categoryScheme.rawValue
            glowIntensity = d.object(forKey: "theme_glow") as? Double ?? fallback.glow
            cardCorner = d.object(forKey: "theme_corner") as? Double ?? fallback.corner
            shadowIntensity = d.object(forKey: "theme_shadow") as? Double ?? fallback.shadow
            appearanceRaw = d.string(forKey: AppearanceMode.defaultsKey)
                ?? AppearanceMode.system.rawValue
            persist()
        }
    }

    var snapshot: ThemeSnapshot {
        ThemeSnapshot(presetName: presetName, brandHex: brandHex,
                      heroEndHex: heroEndHex, buttonHex: buttonHex,
                      accentHex: accentHex, categorySchemeRaw: categorySchemeRaw,
                      glowIntensity: glowIntensity, cardCorner: cardCorner,
                      shadowIntensity: shadowIntensity, appearanceRaw: appearanceRaw)
    }

    private func persist() {
        guard !suppressPersist else { return }
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: settingsURL, options: .atomic)
        }
    }

    static func loadSnapshot(from dir: URL) -> ThemeSnapshot? {
        let url = dir.appendingPathComponent("settings.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ThemeSnapshot.self, from: data)
    }

    static func writeSnapshot(_ snapshot: ThemeSnapshot, to dir: URL) {
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: dir.appendingPathComponent("settings.json"),
                            options: .atomic)
        }
    }

    static func writeDefaultSnapshot(to dir: URL) {
        writeSnapshot(.default, to: dir)
    }

    /// 切换用户：读该用户主题；没存过就用默认（不继承上一个用户的）
    func bind(directory dir: URL) {
        settingsURL = dir.appendingPathComponent("settings.json")
        let snapshot = Self.loadSnapshot(from: dir) ?? .default
        suppressPersist = true
        presetName = snapshot.presetName
        brandHex = snapshot.brandHex
        heroEndHex = snapshot.heroEndHex
        buttonHex = snapshot.buttonHex
        accentHex = snapshot.accentHex
        categorySchemeRaw = snapshot.categorySchemeRaw
        glowIntensity = snapshot.glowIntensity
        cardCorner = snapshot.cardCorner
        shadowIntensity = snapshot.shadowIntensity
        appearanceRaw = snapshot.appearanceRaw
        suppressPersist = false
        persist()
    }

    var brandColor: Color { Color(hex: brandHex) }
    var heroEndColor: Color { Color(hex: heroEndHex) }
    var buttonColorValue: Color { Color(hex: buttonHex) }
    var accentColor: Color { Color(hex: accentHex) }
    var categoryScheme: CategoryColorScheme {
        CategoryColorScheme(rawValue: categorySchemeRaw) ?? .classic
    }

    func apply(_ preset: ThemePreset) {
        presetName = preset.name
        brandHex = preset.brand
        heroEndHex = preset.heroEnd
        buttonHex = preset.button
        accentHex = preset.accent
        categorySchemeRaw = preset.categoryScheme.rawValue
        glowIntensity = preset.glow
        cardCorner = preset.corner
        shadowIntensity = preset.shadow
    }

    func resetToDefault() {
        apply(ThemePreset.all[0])
    }

    /// 手动改任一颜色后不再算预设主题
    func markCustom() {
        if presetName != "自定义" { presetName = "自定义" }
    }

    /// 按分类配色方案变换经典色
    func categoryColor(classic: Color, group: String) -> Color {
        switch categoryScheme {
        case .classic:
            return classic
        case .pastel:
            return classic.pastelized()
        case .gray:
            let steps: [String: Double] = [
                "证件贵重": 0.15, "数码电子": 0.30, "家居生活": 0.45,
                "健康护理": 0.60, "工作学习": 0.25, "家庭成员": 0.50,
                "出行运动": 0.38, "兴趣收藏": 0.55, "工具维修": 0.68,
            ]
            let level = steps[group] ?? 0.75
            return Color(white: level)
        case .mono:
            let offsets: [String: Double] = [
                "证件贵重": -0.06, "数码电子": 0.0, "家居生活": 0.06,
                "健康护理": 0.12, "工作学习": -0.12, "家庭成员": 0.18,
                "出行运动": -0.18, "兴趣收藏": 0.24, "工具维修": -0.24,
            ]
            return brandColor.hueShifted(offsets[group] ?? 0.30)
        }
    }
}

// MARK: - Color 工具（hex 存取 / 提亮 / 马卡龙 / 色相偏移）

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }

    var hexString: String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X",
                      Int((r * 255).rounded()),
                      Int((g * 255).rounded()),
                      Int((b * 255).rounded()))
    }

    /// HSB 分量（色轮无级选色用）
    var hsb: (h: Double, s: Double, b: Double) {
        var h: CGFloat = 0
        var s: CGFloat = 0
        var v: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        return (Double(h), Double(s), Double(v))
    }

    func lightened(_ amount: Double) -> Color {
        var h: CGFloat = 0
        var s: CGFloat = 0
        var v: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        return Color(hue: Double(h),
                     saturation: Double(max(s - CGFloat(amount) * 0.5, 0)),
                     brightness: Double(min(v + CGFloat(amount), 1)))
    }

    func pastelized() -> Color {
        var h: CGFloat = 0
        var s: CGFloat = 0
        var v: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        return Color(hue: Double(h),
                     saturation: Double(s * 0.45),
                     brightness: Double(min(v + 0.12, 1)))
    }

    func hueShifted(_ offset: Double) -> Color {
        var h: CGFloat = 0
        var s: CGFloat = 0
        var v: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        var shifted = Double(h) + offset
        shifted = shifted - floor(shifted)
        return Color(hue: shifted,
                     saturation: Double(max(s, 0.45)),
                     brightness: Double(v))
    }
}

extension Color {
    /// 相对亮度（WCAG），判断白字压上去够不够清楚
    var relativeLuminance: Double {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    /// 对比度自动修正：颜色太浅白字看不清时，逐步压暗到够用为止，
    /// 防用户选出灾难配色；色相不变，只降明度、微提饱和。
    func correctedForWhiteText() -> Color {
        var result = self
        var steps = 0
        while result.relativeLuminance > 0.32 && steps < 12 {
            var h: CGFloat = 0
            var s: CGFloat = 0
            var v: CGFloat = 0
            var a: CGFloat = 0
            UIColor(result).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            result = Color(hue: Double(h),
                           saturation: Double(min(s * 1.06, 1)),
                           brightness: Double(v * 0.90))
            steps += 1
        }
        return result
    }

    /// 由主色自动生成协调的渐变终点：提亮 + 色相微偏，像设计师配的双色渐变
    func coordinatedGradientEnd() -> Color {
        lightened(0.20).hueShifted(0.035).correctedForWhiteText()
    }
}
