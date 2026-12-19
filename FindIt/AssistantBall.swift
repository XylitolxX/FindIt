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
    @State private var squashed = false
    @Namespace private var glassNS

    private let size: CGFloat = 62

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if expanded {
                    Color.black.opacity(0.34)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .onTapGesture { collapse {} }
                }
                morphCapsule(in: geo.size)
            }
            .animation(Design.liquid, value: expanded)
        }
        .ignoresSafeArea()
    }

    /// 液态玻璃形变本体：同一个玻璃件从圆球拉伸长成菜单面板，
    /// 位置同时流向屏幕中心；选项像视频里状态菜单一样从胶囊里逐个长出，
    /// 收起时反向缩回角落圆球。不是整块淡入缩放。
    private func morphCapsule(in bounds: CGSize) -> some View {
        let width: CGFloat = expanded ? min(bounds.width - 44, 330) : size
        let height: CGFloat = expanded ? 300 : size
        let corner: CGFloat = expanded ? 40 : size / 2
        let targetX = expanded ? bounds.width / 2
            : centerX(in: bounds) + dragOffset.width
        let targetY = expanded ? bounds.height * 0.46
            : centerY(in: bounds) + dragOffset.height
        return LiquidGlassContainer(spacing: 26) {
            ZStack {
                // 玻璃本体：品牌色微染的原生液态玻璃，形变全程折射背景
                Color.clear
                    .liquidGlass(corner: corner,
                                 tint: Design.brand.opacity(expanded ? 0.10 : 0.28))
                    .liquidGlassID("assistantCapsule", in: glassNS)
                if expanded {
                    expandedContent
                        .transition(.opacity.combined(
                            with: .scale(scale: 0.55, anchor: .bottomTrailing)))
                } else {
                    Image(systemName: "sparkles")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .shadow(color: Design.brandDeep.opacity(0.5), radius: 6, y: 2)
                        .transition(.opacity.combined(with: .scale(scale: 0.5)))
                }
            }
            .frame(width: width, height: height)
            .overlay { LiquidHighlight(active: expanded, corner: corner) }
            .scaleEffect(x: squashed ? 1.10 : 1, y: squashed ? 0.86 : 1,
                         anchor: .bottom)
            .shadow(color: Design.brandDeep.opacity(0.38),
                    radius: expanded ? 30 : 14, y: expanded ? 16 : 6)
            .position(x: targetX, y: targetY)
            .gesture(dragGesture(in: bounds), including: expanded ? .none : .all)
            .accessibilityLabel("AI 助手，点按展开菜单，长按说话，可拖动")
        }
    }

    private var expandedContent: some View {
        VStack(spacing: 14) {
            ZStack {
                        Circle().fill(Design.heroGradient)
                        Image(systemName: "sparkles")
                            .font(.system(size: 44, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 104, height: 104)
                    .shadow(color: Design.brandDeep.opacity(0.35), radius: 18, y: 8)
                .padding(.top, 6)
            Text("我陪你找，说一句就行")
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
            HStack(spacing: 12) {
                morphOption(icon: "mic.fill", title: "说话找", delay: 0.10) {
                    collapse { onLongPress() }
                }
                morphOption(icon: "sparkles", title: "问助手", delay: 0.20) {
                    collapse { onTap() }
                }
            }
            Button {
                collapse {}
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .liquidGlass(corner: 17)
            }
            .buttonStyle(.pressable)
        }
        .padding(18)
    }

    private func morphOption(icon: String, title: String, delay: Double,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(Design.buttonGradient, in: Capsule(style: .continuous))
                .liquidGlassID("option-\(title)", in: glassNS)
        }
        .buttonStyle(.pressable)
        .transition(.scale(scale: 0.3, anchor: .bottom)
            .combined(with: .opacity))
        .animation(Design.liquid.delay(delay), value: expanded)
    }

    private func collapse(then action: @escaping () -> Void) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(Design.liquid) { expanded = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.38) { action() }
    }

    private func centerX(in bounds: CGSize) -> CGFloat {
        min(max(bounds.width * savedX, size / 2 + 6), bounds.width - size / 2 - 6)
    }

    private func centerY(in bounds: CGSize) -> CGFloat {
        min(max(bounds.height * savedY, size / 2 + 60), bounds.height - size / 2 - 120)
    }

    private func dragGesture(in bounds: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if pressStart == nil {
                    pressStart = Date()
                    withAnimation(Design.liquidFast) { squashed = true }
                }
                if hypot(value.translation.width, value.translation.height) > 10 {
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
                withAnimation(Design.liquid) { squashed = false }
                defer {
                    pressStart = nil
                    longFired = false
                    moved = false
                    dragOffset = .zero
                }
                if moved {
                    let rawX = centerX(in: bounds) + value.translation.width
                    let rawY = centerY(in: bounds) + value.translation.height
                    withAnimation(Design.liquid) {
                        savedX = rawX < bounds.width / 2
                            ? (size / 2 + 6) / bounds.width
                            : 1 - (size / 2 + 6) / bounds.width
                        savedY = min(max(rawY / bounds.height, 0.12), 0.84)
                    }
                } else if !longFired {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(Design.liquid) { expanded.toggle() }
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
