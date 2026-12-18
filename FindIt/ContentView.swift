import SwiftUI

struct ContentView: View {
    @EnvironmentObject var lock: AppLock
    @EnvironmentObject var store: Store
    @ObservedObject private var theme = ThemeSettings.shared
    @Environment(\.scenePhase) var scenePhase

    @AppStorage(AssistantBallConfig.enabledKey) private var ballEnabled = true
    @AppStorage(AppearanceMode.defaultsKey) private var appearance = AppearanceMode.system.rawValue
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
                    .tabItem {
                        Label("FindIt", systemImage: "shippingbox.fill")
                    }
                    .tag(AppTab.items)
                NavigationStack {
                    AssistantView(voiceTrigger: assistantVoiceTrigger)
                }
                .tabItem {
                    Label("助手", systemImage: "sparkles")
                }
                .tag(AppTab.assistant)
                OrganizeView()
                    .tabItem {
                        Label("收纳", systemImage: "archivebox.fill")
                    }
                    .tag(AppTab.organize)
                SettingsView()
                    .tabItem {
                        Label("我的", systemImage: "person.crop.circle.fill")
                    }
                    .tag(AppTab.mine)
            }
            .nativeDock()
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
        .preferredColorScheme(AppearanceMode(rawValue: appearance)?.colorScheme)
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
