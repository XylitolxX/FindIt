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


/// 液态玻璃 dock（严格按参考视频）：每个 tab 是独立玻璃件，
/// 选中件拉伸成带字胶囊、未选中缩成圆钮，切换时玻璃件分裂/合并、
/// 整条弹性形变、高光扫过。不是系统条硬切，也不是含蓄淡入。
struct LiquidDock: View {
    @Binding var selected: ContentView.AppTab
    @ObservedObject private var theme = ThemeSettings.shared
    @Namespace private var glassNS
    @State private var squashed = false
    @State private var highlight = false

    private let items: [(tab: ContentView.AppTab, title: String, icon: String)] = [
        (.items, "FindIt", "shippingbox.fill"),
        (.assistant, "助手", "sparkles"),
        (.organize, "收纳", "archivebox.fill"),
        (.mine, "我的", "person.crop.circle.fill"),
    ]

    var body: some View {
        LiquidGlassContainer(spacing: 30) {
            HStack(spacing: 8) {
                ForEach(items, id: \.tab) { item in
                    dockPiece(item)
                }
            }
            .padding(7)
            .liquidGlass(corner: 40)
            .liquidGlassID("dock", in: glassNS)
            .overlay { LiquidHighlight(active: highlight, corner: 40) }
            .scaleEffect(x: squashed ? 1.06 : 1, y: squashed ? 0.88 : 1,
                         anchor: .bottom)
            .shadow(color: .black.opacity(0.20), radius: 24, y: 12)
        }
        .animation(Design.liquid, value: selected)
        .onChange(of: selected) { _, _ in deform() }
    }

    private func dockPiece(_ item: (tab: ContentView.AppTab, title: String,
                                    icon: String)) -> some View {
        let isSelected = selected == item.tab
        return Button {
            if isSelected { deform() }
            withAnimation(Design.liquid) { selected = item.tab }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: item.icon)
                    .font(.system(size: 20, weight: .semibold))
                    .symbolEffect(.bounce, value: isSelected)
                    .scaleEffect(isSelected ? 1.15 : 1)
                if isSelected {
                    Text(item.title)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .transition(.scale(scale: 0.3, anchor: .leading)
                            .combined(with: .opacity))
                }
            }
            .foregroundStyle(isSelected ? .white : Color.secondary)
            .frame(width: isSelected ? 118 : 56, height: 56)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(Design.buttonGradient)
                        .overlay(Capsule(style: .continuous)
                            .strokeBorder(.white.opacity(0.6), lineWidth: 0.8))
                        .matchedGeometryEffect(id: "dockSelection", in: glassNS)
                }
            }
            .liquidGlass(corner: 28, tint: isSelected ? Design.brand.opacity(0.35) : nil)
            .liquidGlassID("dock-\(item.title)", in: glassNS)
            .scaleEffect(x: isSelected ? 1 : 0.94, y: isSelected ? 1 : 0.94)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func deform() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        highlight.toggle()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.42)) {
            squashed = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.spring(response: 0.58, dampingFraction: 0.50)) {
                squashed = false
            }
        }
    }
}
