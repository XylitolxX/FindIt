import SwiftUI
import UIKit

/// 设计系统：苹果原生主流审美 + 品牌设计感。
/// 品牌色取自 App 图标的深青蓝，辅色橙（放大镜）；内容区用柔和渐变光晕和
/// 卡片层次营造设计感，玻璃只留 dock 与悬浮层。深浅两套走语义色 + 光晕浓度。
enum Design {
    static let corner: CGFloat = 20
    static let smallCorner: CGFloat = 14
    static let pagePadding: CGFloat = 16
    static let fade = Animation.spring(response: 0.55, dampingFraction: 0.88)
    static let press = Animation.spring(response: 0.32, dampingFraction: 0.72)

    /// 品牌青（与 AccentColor 一致，深浅由资产目录适配）
    static let brand = Color.accentColor
    static let brandDeep = Color(red: 0.05, green: 0.42, blue: 0.55)
    static let brandBright = Color(red: 0.10, green: 0.68, blue: 0.75)
    static let warm = Color.orange

    /// Hero 渐变：深青蓝 → 青，克制不花哨
    static var heroGradient: LinearGradient {
        LinearGradient(colors: [brandDeep, brandBright],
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
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(Design.press, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

/// 主按钮：品牌渐变胶囊 + 柔和投影（替代扁平纯色条）
struct BrandPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .background(Design.heroGradient, in: Capsule())
            .shadow(color: Design.brandDeep.opacity(isEnabled ? 0.35 : 0),
                    radius: 10, y: 4)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Design.press, value: configuration.isPressed)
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
    /// 页面背景：系统分组底 + 顶部品牌光晕（柔和渐变点缀，深浅浓度不同）
    func pageGlow() -> some View {
        modifier(PageGlow())
    }
}

struct PageGlow: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.background {
            ZStack {
                Color(.systemGroupedBackground)
                Circle()
                    .fill(Design.brandBright.opacity(scheme == .dark ? 0.20 : 0.16))
                    .frame(width: 420, height: 420)
                    .blur(radius: 90)
                    .offset(x: -130, y: -300)
                Circle()
                    .fill(Design.warm.opacity(scheme == .dark ? 0.12 : 0.10))
                    .frame(width: 340, height: 340)
                    .blur(radius: 90)
                    .offset(x: 150, y: -260)
            }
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
                    Capsule().fill(Design.heroGradient)
                } else {
                    Capsule().fill(Color(.secondarySystemGroupedBackground))
                }
            }
            .overlay(
                Capsule().strokeBorder(Color.primary.opacity(selected ? 0 : 0.06),
                                       lineWidth: 0.5)
            )
            .shadow(color: selected ? Design.brandDeep.opacity(0.30) : .clear,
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
}

struct GlassCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let corner: CGFloat
    var tint: Color?
    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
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
            .shadow(color: .black.opacity(scheme == .dark ? 0.25 : 0.06),
                    radius: 12, y: 4)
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
