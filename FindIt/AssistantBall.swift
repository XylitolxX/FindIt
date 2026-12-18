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
    let onTap: () -> Void
    let onLongPress: () -> Void

    @AppStorage(AssistantBallConfig.xKey) private var savedX = 0.88
    @AppStorage(AssistantBallConfig.yKey) private var savedY = 0.72
    @State private var dragOffset: CGSize = .zero
    @State private var pressStart: Date?
    @State private var longFired = false
    @State private var moved = false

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

    private var ball: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [.purple, .indigo],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5)
            Image(systemName: "sparkles")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .opacity(0.96)
        .shadow(color: Color.purple.opacity(0.40), radius: 12, y: 4)
        .accessibilityLabel("AI 助手，点按打开，长按说话，可拖动")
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
                    onTap()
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
