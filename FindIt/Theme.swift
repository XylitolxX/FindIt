import SwiftUI
import UIKit

enum Design {
    static let corner: CGFloat = 18
    static let smallCorner: CGFloat = 13
    static let pagePadding: CGFloat = 16
    static let fade = Animation.spring(response: 0.55, dampingFraction: 0.88)
    static let press = Animation.spring(response: 0.32, dampingFraction: 0.72)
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

/// 统一图标砖：分类/空状态/设置入口共用，强调色玻璃底
struct IconTile: View {
    let systemImage: String
    var size: CGFloat = 52
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color.accentColor.opacity(0.20), Color.accentColor.opacity(0.08)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: systemImage)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(Color.accentColor)
        }
        .frame(width: size, height: size)
    }
}

extension View {
    /// 页面柔和背景：系统底色 + 顶部一抹强调色光晕，深浅色自动适配
    func pageGlow() -> some View {
        background {
            ZStack {
                Color(.systemGroupedBackground)
                LinearGradient(
                    colors: [Color.accentColor.opacity(0.10), Color.clear],
                    startPoint: .top, endPoint: .center)
            }
            .ignoresSafeArea()
        }
    }
}

extension View {
    /// 渐进渐出入场：淡入 + 微缩放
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
            .blur(radius: shown ? 0 : 3)
            .onAppear {
                withAnimation(Design.fade.delay(delay)) { shown = true }
            }
    }
}

struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(selected ? .white : .primary)
                .background(selected ? Color.accentColor : Color.clear, in: Capsule())
                .modifier(ChipGlass(selected: selected))
        }
        .buttonStyle(.plain)
        .animation(Design.fade, value: selected)
    }
}

// MARK: - 原生液态玻璃（iOS 26+ glassEffect，低版本系统 Material 回退）

extension View {
    /// 真液态玻璃卡片：iOS 26 用系统 glassEffect，iOS 17-25 用 ultraThinMaterial，
    /// 不自绘假玻璃。深浅色由系统材质自动适配。
    @ViewBuilder
    func glassCard(corner: CGFloat = Design.corner, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(),
                                 in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            } else {
                self.glassEffect(.regular,
                                 in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            }
        } else {
            self.background(.ultraThinMaterial,
                            in: RoundedRectangle(cornerRadius: corner, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
                )
        }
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


/// 未选中 Chip 用液态玻璃，选中用强调色填充
struct ChipGlass: ViewModifier {
    let selected: Bool
    func body(content: Content) -> some View {
        if selected {
            content
        } else {
            content.glassCapsule()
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
