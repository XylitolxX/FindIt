import SwiftUI

enum Design {
    static let corner: CGFloat = 18
    static let fade = Animation.spring(response: 0.55, dampingFraction: 0.88)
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
