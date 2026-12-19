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
            LiquidDock(selected: $selectedTab)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(edges: .bottom)
            // 悬浮助手球：现有 AI 找物助手的呼出入口，不单独做一套
            if ballEnabled && !lock.isLocked && !showingAssistant && selectedTab != .assistant {
                AssistantBall(
                    onTap: { openAssistant(autoVoice: false) },
                    onLongPress: { openAssistant(autoVoice: true) }
                )
                .transition(.opacity)
            }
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


/// 液态玻璃 dock（严格按参考视频逐帧）：底部不是一条大胶囊，
/// 而是分离悬浮的玻璃件——选中件拉伸成带字胶囊，未选中缩成圆钮，
/// 件与件之间留真实间隙；切换时旧件缩回圆钮、新件横向拉长，
/// 相邻玻璃在 GlassEffectContainer 里短暂粘连成颈再分裂，
/// 文字缩放淡入、图标弹跳。没有外层条、没有渐变药丸滑来滑去。
struct LiquidDock: View {
    @Binding var selected: ContentView.AppTab
    @ObservedObject private var theme = ThemeSettings.shared
    @Namespace private var glassNS
    @State private var squashedTab: ContentView.AppTab?
    @State private var highlight = false

    private let items: [(tab: ContentView.AppTab, title: String, icon: String)] = [
        (.items, "FindIt", "shippingbox.fill"),
        (.assistant, "助手", "sparkles"),
        (.organize, "收纳", "archivebox.fill"),
        (.mine, "我的", "person.crop.circle.fill"),
    ]

    var body: some View {
        // spacing 是玻璃件开始粘连的距离：间隙 12、粘连距 20，
        // 静止时件件分离，形变途中间距变小就拉出液态颈再分开。
        LiquidGlassContainer(spacing: 20) {
            HStack(spacing: 12) {
                ForEach(items, id: \.tab) { item in
                    dockPiece(item)
                }
            }
        }
        .animation(Design.liquid, value: selected)
    }

    private func dockPiece(_ item: (tab: ContentView.AppTab, title: String,
                                    icon: String)) -> some View {
        let isSelected = selected == item.tab
        let squashed = squashedTab == item.tab
        return Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            highlight.toggle()
            withAnimation(.spring(response: 0.24, dampingFraction: 0.50)) {
                squashedTab = item.tab
            }
            withAnimation(Design.liquid) { selected = item.tab }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.spring(response: 0.50, dampingFraction: 0.55)) {
                    squashedTab = nil
                }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: item.icon)
                    .font(.system(size: 21, weight: .semibold))
                    .symbolEffect(.bounce, value: isSelected)
                if isSelected {
                    Text(item.title)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.scale(scale: 0.35, anchor: .leading)
                            .combined(with: .opacity))
                }
            }
            .foregroundStyle(isSelected ? Design.brand : Color.secondary)
            .frame(width: isSelected ? 126 : 58, height: 58)
            .liquidGlass(corner: 29,
                         tint: isSelected ? Design.brand.opacity(0.16) : nil)
            .liquidGlassID("dock-\(item.title)", in: glassNS)
            .overlay {
                if isSelected {
                    LiquidHighlight(active: highlight, corner: 29)
                }
            }
            // 按压形变：横拉竖压再弹回，视频里手指下玻璃就是这样让的
            .scaleEffect(x: squashed ? 1.13 : 1, y: squashed ? 0.87 : 1,
                         anchor: .bottom)
            .shadow(color: .black.opacity(0.16), radius: 16, y: 8)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
