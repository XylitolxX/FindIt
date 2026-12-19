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
                    Color.black.opacity(0.16)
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

    /// 液态玻璃形变本体（按参考视频状态菜单）：菜单不飞去屏幕中心，
    /// 就贴着圆球的位置向上长出来——底边锚在球的底边，面板纵向
    /// 拉伸成玻璃菜单，选项行从下往上逐个弹出；收起时反向缩回圆球，
    /// 像视频里点头像胶囊弹出 Online/Idle 菜单那样。
    private func morphCapsule(in bounds: CGSize) -> some View {
        let panelWidth: CGFloat = 276
        let panelHeight: CGFloat = 218
        let width: CGFloat = expanded ? panelWidth : size
        let height: CGFloat = expanded ? panelHeight : size
        let corner: CGFloat = expanded ? 34 : size / 2
        let ballX = centerX(in: bounds) + dragOffset.width
        let ballY = centerY(in: bounds) + dragOffset.height
        // 展开时横向钳进屏幕，纵向底边对齐球底边、向上生长
        let targetX = expanded
            ? min(max(ballX, panelWidth / 2 + 14), bounds.width - panelWidth / 2 - 14)
            : ballX
        let targetY = expanded
            ? ballY + size / 2 - panelHeight / 2
            : ballY
        return LiquidGlassContainer(spacing: 22) {
            ZStack {
                // 玻璃本体：清玻璃微染，形变全程折射身后内容
                Color.clear
                    .liquidGlass(corner: corner,
                                 tint: Design.brand.opacity(expanded ? 0.08 : 0.22))
                    .liquidGlassID("assistantCapsule", in: glassNS)
                if expanded {
                    expandedContent
                        .transition(.opacity.combined(
                            with: .scale(scale: 0.6, anchor: .bottom)))
                } else {
                    Image(systemName: "sparkles")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Design.brand)
                        .transition(.opacity.combined(with: .scale(scale: 0.5)))
                }
            }
            .frame(width: width, height: height)
            .overlay { LiquidHighlight(active: expanded, corner: corner) }
            .scaleEffect(x: squashed ? 1.12 : 1, y: squashed ? 0.87 : 1,
                         anchor: .bottom)
            .shadow(color: .black.opacity(expanded ? 0.24 : 0.18),
                    radius: expanded ? 28 : 14, y: expanded ? 14 : 7)
            .position(x: targetX, y: targetY)
            .gesture(dragGesture(in: bounds), including: expanded ? .none : .all)
            .accessibilityLabel("AI 助手，点按展开菜单，长按说话，可拖动")
        }
    }

    private var expandedContent: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Design.heroGradient)
                    Image(systemName: "sparkles")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("FindIt 助手")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("说一句，我陪你找")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    collapse {}
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .liquidGlass(corner: 15)
                }
                .buttonStyle(.pressable)
            }
            .padding(.bottom, 8)
            menuRow(icon: "mic.fill", title: "说话找",
                    subtitle: "问一句东西在哪", delay: 0.05) {
                collapse { onLongPress() }
            }
            menuRow(icon: "sparkles", title: "问助手",
                    subtitle: "打字或看记录", delay: 0.12) {
                collapse { onTap() }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// 菜单行：像视频状态菜单那样图标圆钮 + 文字，逐行从面板底部弹入
    private func menuRow(icon: String, title: String, subtitle: String,
                         delay: Double,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Design.buttonGradient, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.pressable)
        .transition(.scale(scale: 0.4, anchor: .bottom)
            .combined(with: .opacity)
            .combined(with: .offset(y: 26)))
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
