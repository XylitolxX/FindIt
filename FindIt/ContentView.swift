import SwiftUI

struct ContentView: View {
    @EnvironmentObject var lock: AppLock
    @EnvironmentObject var store: Store
    @ObservedObject private var theme = ThemeSettings.shared
    @Environment(\.scenePhase) var scenePhase

    @AppStorage(AssistantBallConfig.enabledKey) private var ballEnabled = true
    @AppStorage(AssistantBallConfig.shakeKey) private var shakeEnabled = false
    @AppStorage(AssistantBallConfig.wakeWordKey) private var wakeWordEnabled = false

    @State private var showingAssistant = false
    @State private var assistantAutoVoice = false
    @State private var selectedTab: AppTab = .items
    @State private var assistantVoiceTrigger = 0
    @EnvironmentObject var router: AppRouter

    enum AppTab: Hashable {
        case items, assistant, organize, mine
    }
    @StateObject private var wakeSpeech = SpeechRecognizer()

    var body: some View {
        ZStack {
            // 四 Tab 原生 dock：iOS 26 系统 TabBar 即液态玻璃，宽度正常；
            // 低版本系统材质回退。不自绘 dock。
            TabView(selection: $selectedTab) {
                ItemListView()
                    .toolbar(.hidden, for: .tabBar)
                    .tag(AppTab.items)
                NavigationStack {
                    AssistantView(voiceTrigger: assistantVoiceTrigger)
                }
                .safeAreaInset(edge: .bottom) {
                    Color.clear.frame(height: 82)
                }
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.assistant)
                OrganizeView()
                    .toolbar(.hidden, for: .tabBar)
                    .tag(AppTab.organize)
                SettingsView()
                    .toolbar(.hidden, for: .tabBar)
                    .tag(AppTab.mine)
            }
            // 液态玻璃 dock：玻璃胶囊悬浮，选中件在里面流体滑动拉伸，
            // 内容从玻璃下透出折射（视频同款），不是系统条硬切。
            LiquidDock(selected: $selectedTab,
                       assistantEnabled: ballEnabled && !lock.isLocked
                           && !showingAssistant && selectedTab != .assistant,
                       onAssistant: { openAssistant(autoVoice: false) },
                       onAssistantVoice: { openAssistant(autoVoice: true) })
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(edges: .bottom)
            if shakeEnabled && !lock.isLocked {
                ShakeDetector {
                    if !showingAssistant { openAssistant(autoVoice: true) }
                }
                .frame(width: 0, height: 0)
            }
            if lock.isLocked {
                LockScreenView()
                    .transition(.opacity)
            }
        }
        .tint(theme.brandColor)
        .preferredColorScheme(AppearanceMode(rawValue: theme.appearanceRaw)?.colorScheme)
        .animation(Design.fade, value: lock.isLocked)
        .sheet(isPresented: $showingAssistant) {
            NavigationStack {
                AssistantView(autoVoice: assistantAutoVoice)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("收起") { showingAssistant = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .onOpenURL { url in
            AppRouter.shared.handle(url: url)
        }
        .onChange(of: router.pending) { _, action in
            guard let action else { return }
            if action == .voice {
                router.pending = nil
                selectedTab = .assistant
                assistantVoiceTrigger += 1
            } else if selectedTab != .items {
                selectedTab = .items
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                SyncManager.shared.autoBackupIfNeeded(store: store)
                lock.lockIfNeeded()
                if wakeSpeech.isRecording { wakeSpeech.stop() }
            } else if phase == .active {
                startWakeListeningIfNeeded()
            }
        }
        .onChange(of: wakeWordEnabled) { _, _ in startWakeListeningIfNeeded() }
        .onChange(of: showingAssistant) { _, showing in
            if showing {
                if wakeSpeech.isRecording { wakeSpeech.stop() }
            } else {
                startWakeListeningIfNeeded()
            }
        }
        .onChange(of: wakeSpeech.transcript) { _, text in
            // 唤醒词「FindIt FindIt」：仅 App 前台、本地识别，默认关
            guard wakeWordEnabled, !showingAssistant, !lock.isLocked else { return }
            let lowered = text.lowercased()
            if lowered.contains("findit") || lowered.contains("find it") {
                wakeSpeech.stop()
                openAssistant(autoVoice: true)
            }
        }
        .onChange(of: wakeSpeech.isRecording) { _, recording in
            // 识别一轮结束自动续听（前台时）
            if !recording { startWakeListeningIfNeeded(delay: 1) }
        }
        .onAppear { startWakeListeningIfNeeded() }
    }

    private func openAssistant(autoVoice: Bool) {
        assistantAutoVoice = autoVoice
        showingAssistant = true
    }

    private func startWakeListeningIfNeeded(delay: Double = 0) {
        guard wakeWordEnabled, scenePhase == .active,
              !showingAssistant, !lock.isLocked, !wakeSpeech.isRecording else { return }
        Task {
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            guard wakeWordEnabled, !showingAssistant, !wakeSpeech.isRecording else { return }
            await wakeSpeech.start()
        }
    }
}


/// 液态玻璃底栏（严格按参考视频逐帧形态）：
/// 不是四块独立件，也不是大胶囊里滑药丸——视频里是一条长玻璃胶囊
/// 装全部 tab（图标在上、文字在下，全部露出，选中变品牌色），
/// 右边隔一小段间隙悬一个分离的圆形玻璃件（视频里的头像件，
/// 这里是助手件）。切换/拖动时整条胶囊横拉竖压弹性形变，
/// 点助手圆件，菜单贴着它向上长出来（视频状态菜单同款），
/// 两件在同一 GlassEffectContainer 里，形变途中拉出液态颈。
struct LiquidDock: View {
    @Binding var selected: ContentView.AppTab
    var assistantEnabled: Bool
    var onAssistant: () -> Void
    var onAssistantVoice: () -> Void
    @ObservedObject private var theme = ThemeSettings.shared
    @Namespace private var glassNS
    @State private var menuOpen = false
    @State private var stretch = false
    @State private var dragX: CGFloat = 0
    @State private var highlight = false

    private let items: [(tab: ContentView.AppTab, title: String, icon: String)] = [
        (.items, "FindIt", "shippingbox.fill"),
        (.assistant, "助手", "sparkles"),
        (.organize, "收纳", "archivebox.fill"),
        (.mine, "我的", "person.crop.circle.fill"),
    ]

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if menuOpen {
                Color.black.opacity(0.14)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture { closeMenu {} }
            }
            // 静止时粘连距（6）小于两件间隙（12），胶囊与圆件完全分离；
            // 只有切换形变瞬间（stretch）粘连距放大，短暂拉出液态颈，
            // 形变结束立即恢复分离——静止绝不粘成一坨。
            LiquidGlassContainer(spacing: stretch ? 22 : 6) {
                HStack(alignment: .bottom, spacing: 12) {
                    mainCapsule
                    if assistantEnabled {
                        assistantPiece
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .animation(Design.liquid, value: menuOpen)
        .animation(Design.liquid, value: selected)
    }

    /// 长玻璃胶囊：四 tab 全露出，清玻璃不染色，选中只变色+微放大
    private var mainCapsule: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(items, id: \.tab) { item in
                    tabCell(item)
                        .frame(width: geo.size.width / CGFloat(items.count))
                }
            }
            .frame(height: 60)
            .liquidGlass(corner: 30)
            .liquidGlassID("dockMain", in: glassNS)
            .overlay { LiquidHighlight(active: highlight, corner: 30) }
            .scaleEffect(x: stretch ? 1.02 : 1, y: stretch ? 0.95 : 1,
                         anchor: .bottom)
            .offset(x: dragX)
            .opacity(menuOpen ? 0.55 : 1)
            .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
            .contentShape(Capsule(style: .continuous))
            .gesture(dragGesture(width: geo.size.width))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 60)
    }

    private func tabCell(_ item: (tab: ContentView.AppTab, title: String,
                                  icon: String)) -> some View {
        let isSelected = selected == item.tab
        return VStack(spacing: 3) {
            Image(systemName: item.icon)
                .font(.system(size: 20, weight: .semibold))
                .symbolEffect(.bounce, value: isSelected)
            Text(item.title)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(isSelected ? Design.brand : Color.secondary)
        .scaleEffect(isSelected ? 1.10 : 0.96)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 分离助手圆件：点开向上长成状态菜单，长按直接说话
    private var assistantPiece: some View {
        ZStack {
            Color.clear
                .liquidGlass(corner: menuOpen ? 30 : 30,
                             tint: Design.brand.opacity(menuOpen ? 0.06 : 0.18))
                .liquidGlassID("dockAssistant", in: glassNS)
            if menuOpen {
                menuContent
                    .transition(.opacity.combined(
                        with: .scale(scale: 0.55, anchor: .bottomTrailing)))
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Design.brand)
                    .transition(.opacity.combined(with: .scale(scale: 0.5)))
            }
        }
        .frame(width: menuOpen ? 252 : 60, height: menuOpen ? 196 : 60)
        .overlay { LiquidHighlight(active: menuOpen, corner: menuOpen ? 30 : 30) }
        .shadow(color: .black.opacity(menuOpen ? 0.22 : 0.14),
                radius: menuOpen ? 26 : 16, y: menuOpen ? 12 : 8)
        .contentShape(RoundedRectangle(cornerRadius: 30,
                                       style: .continuous))
        .onTapGesture {
            if !menuOpen {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(Design.liquid) { menuOpen = true }
            }
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            if !menuOpen {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onAssistantVoice()
            }
        }
        .accessibilityLabel("AI 助手，点按展开菜单，长按说话")
    }

    /// 状态菜单：彩色圆钮 + 文字行，从下往上逐行弹出（视频 Online/Idle 同款排版）
    private var menuContent: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(Design.heroGradient)
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("FindIt 助手")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("说一句，我陪你找")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    closeMenu {}
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .liquidGlass(corner: 14)
                }
                .buttonStyle(.pressable)
            }
            .padding(.bottom, 14)
            menuRow(icon: "mic.fill", color: .green, title: "说话找",
                    subtitle: "问一句东西在哪", delay: 0.04) {
                closeMenu { onAssistantVoice() }
            }
            menuRow(icon: "sparkles", color: .purple, title: "问助手",
                    subtitle: "打字或看记录", delay: 0.11) {
                closeMenu { onAssistant() }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func menuRow(icon: String, color: Color, title: String,
                         subtitle: String, delay: Double,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(color.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.pressable)
        .transition(.scale(scale: 0.4, anchor: .bottom)
            .combined(with: .opacity)
            .combined(with: .offset(y: 22)))
        .animation(Design.liquid.delay(delay), value: menuOpen)
    }

    private func closeMenu(then action: @escaping () -> Void) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(Design.liquid) { menuOpen = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { action() }
    }

    /// 点按/拖动切换：手指划过哪个 tab 就切哪个，整条胶囊跟着
    /// 手指方向横拉竖压，松手弹性回正——视频里手指下玻璃的让法。
    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let idx = min(max(Int(value.location.x / (width / CGFloat(items.count))), 0),
                              items.count - 1)
                if items[idx].tab != selected {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    highlight.toggle()
                    withAnimation(Design.liquid) { selected = items[idx].tab }
                    pulse()
                }
                withAnimation(Design.liquidFast) {
                    dragX = max(min(value.translation.width * 0.04, 4), -4)
                }
            }
            .onEnded { _ in
                withAnimation(Design.liquid) { dragX = 0 }
            }
    }

    private func pulse() {
        withAnimation(.spring(response: 0.20, dampingFraction: 0.50)) {
            stretch = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(Design.liquid) { stretch = false }
        }
    }
}
