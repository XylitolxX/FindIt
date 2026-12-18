import SwiftUI
import UIKit

/// 悬浮助手配置：球只是现有 AI 找物助手的呼出入口，不单独做一套。
enum AssistantBallConfig {
    static let enabledKey = "assistant_ball_enabled"      // 默认开
    static let shakeKey = "assistant_shake_enabled"       // 默认关
    static let wakeWordKey = "assistant_wake_word_enabled" // 默认关
    static let xKey = "assistant_ball_x"                  // 位置比例 0...1
    static let yKey = "assistant_ball_y"
}

/// 全局悬浮助手球：液态玻璃，可拖动贴边并记住位置，半透明不挡内容。
/// 点击呼出助手浮层；长按直接说话（打开浮层自动开始听）。
struct AssistantBall: View {
    @ObservedObject private var theme = ThemeSettings.shared
    let onTap: () -> Void
    let onLongPress: () -> Void

    @AppStorage(AssistantBallConfig.xKey) private var savedX = 0.88
    @AppStorage(AssistantBallConfig.yKey) private var savedY = 0.72
    @State private var dragOffset: CGSize = .zero
    @State private var pressStart: Date?
    @State private var longFired = false
    @State private var moved = false
    @State private var expanded = false

    private let size: CGFloat = 50

    var body: some View {
        GeometryReader { geo in
            ball
                .position(x: centerX(in: geo.size) + dragOffset.width,
                          y: centerY(in: geo.size) + dragOffset.height)
                .gesture(dragGesture(in: geo.size))
        }
        .ignoresSafeArea()
    }

    /// 流体 morph：圆球弹性形变成玻璃胶囊菜单，再收拢回圆球
    private var ball: some View {
        ZStack {
            RoundedRectangle(cornerRadius: expanded ? 32 : size / 2,
                             style: .continuous)
                .fill(Design.heroGradient)
            RoundedRectangle(cornerRadius: expanded ? 32 : size / 2,
                             style: .continuous)
                .strokeBorder(.white.opacity(0.4), lineWidth: 0.6)
            if expanded {
                HStack(spacing: 6) {
                    morphOption(icon: "sparkles", title: "问助手") {
                        collapse { onTap() }
                    }
                    morphOption(icon: "mic.fill", title: "说话找") {
                        collapse { onLongPress() }
                    }
                    Button {
                        collapse {}
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(.white.opacity(0.22), in: Circle())
                    }
                    .buttonStyle(.pressable)
                }
                .padding(.horizontal, 10)
                .transition(.opacity.combined(with: .scale(scale: 0.6, anchor: .trailing)))
            } else {
                Image(systemName: "sparkles")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .transition(.opacity.combined(with: .scale(scale: 0.5)))
            }
        }
        .frame(width: expanded ? 232 : size, height: expanded ? 64 : size)
        .scaleEffect(x: expanded ? 1 : 1, y: expanded ? 1 : 1)
        .opacity(0.97)
        .shadow(color: Design.brandDeep.opacity(0.40),
                radius: expanded ? 22 : 12, y: expanded ? 10 : 4)
        .animation(.spring(response: 0.48, dampingFraction: 0.62), value: expanded)
        .accessibilityLabel("AI 助手，点按展开菜单，长按说话，可拖动")
    }

    private func morphOption(icon: String, title: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.white.opacity(0.22), in: Capsule())
        }
        .buttonStyle(.pressable)
    }

    private func collapse(then action: @escaping () -> Void) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.66)) {
            expanded = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { action() }
    }

    private func centerX(in bounds: CGSize) -> CGFloat {
        min(max(bounds.width * savedX, size / 2 + 6), bounds.width - size / 2 - 6)
    }

    private func centerY(in bounds: CGSize) -> CGFloat {
        min(max(bounds.height * savedY, size / 2 + 60), bounds.height - size / 2 - 90)
    }

    private func dragGesture(in bounds: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if pressStart == nil { pressStart = Date() }
                if hypot(value.translation.width, value.translation.height) > 10 {
                    if expanded { expanded = false }
                    moved = true
                    dragOffset = value.translation
                } else if !longFired, let start = pressStart,
                          Date().timeIntervalSince(start) > 0.45 {
                    longFired = true
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onLongPress()
                }
            }
            .onEnded { value in
                defer {
                    pressStart = nil
                    longFired = false
                    moved = false
                    dragOffset = .zero
                }
                if moved {
                    // 贴边并记住位置
                    let rawX = centerX(in: bounds) + value.translation.width
                    let rawY = centerY(in: bounds) + value.translation.height
                    withAnimation(Design.fade) {
                        savedX = rawX < bounds.width / 2
                            ? (size / 2 + 6) / bounds.width
                            : 1 - (size / 2 + 6) / bounds.width
                        savedY = min(max(rawY / bounds.height, 0.12), 0.88)
                    }
                } else if !longFired {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(.spring(response: 0.48, dampingFraction: 0.62)) {
                        expanded.toggle()
                    }
                }
            }
    }
}

/// 摇一摇检测（轻量：借一个能成为第一响应者的空视图收 motion 事件）
struct ShakeDetector: UIViewRepresentable {
    let onShake: () -> Void

    func makeUIView(context: Context) -> ShakeView {
        let view = ShakeView()
        view.onShake = onShake
        return view
    }

    func updateUIView(_ uiView: ShakeView, context: Context) {
        uiView.onShake = onShake
    }

    final class ShakeView: UIView {
        var onShake: (() -> Void)?
        override var canBecomeFirstResponder: Bool { true }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { becomeFirstResponder() }
        }
        override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
            if motion == .motionShake { onShake?() }
            super.motionEnded(motion, with: event)
        }
    }
}
