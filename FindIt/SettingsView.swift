import SwiftUI
import UniformTypeIdentifiers

/// 我的页：一级只留大分类入口，各司其职，不一股脑堆满。
/// 外观与个性化 / AI 与语音 / 数据与备份 / 隐私与安全 / 关于，
/// 每类进二级页，复杂项（服务商、语言、调色）再进三级。
struct SettingsView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var theme = ThemeSettings.shared
    @ObservedObject private var profile = ProfileSettings.shared
    @State private var showingProfileEdit = false
    @AppStorage(AIConfig.keyKey) private var apiKey = ""
    @AppStorage(AppearanceMode.defaultsKey) private var appearance = AppearanceMode.system.rawValue
    @AppStorage(LockConfig.enabledKey) private var lockEnabled = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    profileHeader
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                }
                if apiKey.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section {
                        NavigationLink {
                            AISettingsView()
                        } label: {
                            HStack(spacing: 12) {
                                IconTile(systemImage: "sparkles", size: 42, color: .purple)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("先填 AI Key")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("拍照识别、语音记录找物才能用，填一次就行")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 6)
                        }
                        .listRowBackground(Design.brand.opacity(0.10))
                    }
                }
                Section {
                    categoryLink(icon: "paintpalette.fill", color: Design.brand,
                                 title: "外观与个性化",
                                 subtitle: "深浅模式、调色盘、预设主题",
                                 summary: "\(appearance) · \(theme.presetName)") {
                        AppearanceSettingsView()
                    }
                    categoryLink(icon: "sparkles", color: .purple,
                                 title: "AI 与语音",
                                 subtitle: "服务商、Key、识别语言、悬浮助手",
                                 summary: aiSummary) {
                        AISettingsView()
                    }
                    categoryLink(icon: "externaldrive.fill", color: .orange,
                                 title: "数据与备份",
                                 subtitle: "物品统计、联网存储、备份导出和恢复",
                                 summary: "\(store.items.count) 件") {
                        DataSettingsView()
                    }
                    categoryLink(icon: "lock.shield.fill", color: .green,
                                 title: "隐私与安全",
                                 subtitle: "Face ID 锁、数据去向",
                                 summary: lockEnabled ? "已开启" : "未开启") {
                        PrivacySettingsView()
                    }
                    categoryLink(icon: "info.circle.fill", color: .gray,
                                 title: "关于",
                                 subtitle: "版本和说明",
                                 summary: "1.2") {
                        AboutView()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .pageGlow()
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var aiSummary: String {
        apiKey.trimmingCharacters(in: .whitespaces).isEmpty ? "未填 Key" : "AI 已就绪"
    }

    private func categoryLink<Destination: View>(
        icon: String, color: Color, title: String,
        subtitle: String, summary: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                IconTile(systemImage: icon, size: 42, color: color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
        }
    }

    private var profileHeader: some View {
        Button {
            showingProfileEdit = true
        } label: {
            HStack(spacing: 14) {
                AvatarView(size: 62)
                VStack(alignment: .leading, spacing: 3) {
                    Text(profile.displayName)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(profileSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(18)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Design.heroGradient)
                Circle()
                    .fill(Design.warm.opacity(0.30))
                    .frame(width: 140, height: 140)
                    .blur(radius: 38)
                    .offset(x: 130, y: -60)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .shadow(color: Design.brandDeep.opacity(0.35), radius: 16, y: 8)
        .softAppear()
        .sheet(isPresented: $showingProfileEdit) {
            ProfileEditView()
        }
    }

    private var profileSubtitle: String {
        let sig = profile.signature.trimmingCharacters(in: .whitespaces)
        if !sig.isEmpty { return sig }
        if profile.hasProfile {
            return "已记 \(store.items.count) 件 · \(aiSummary)"
        }
        return "点头像设置名字 · 已记 \(store.items.count) 件"
    }
}

/// 设置行小图标 + 标题（二级页共用）
func settingRowLabel(_ icon: String, _ color: Color, _ title: String) -> some View {
    HStack(spacing: 12) {
        IconTile(systemImage: icon, size: 30, color: color)
        Text(title).foregroundStyle(.primary)
    }
}

// MARK: - 二级：外观与个性化

struct AppearanceSettingsView: View {
    @ObservedObject private var theme = ThemeSettings.shared
    @AppStorage(AppearanceMode.defaultsKey) private var appearance = AppearanceMode.system.rawValue

    var body: some View {
        List {
            Section {
                Picker("外观", selection: $appearance) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Label(mode.rawValue, systemImage: mode.icon).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("深浅模式")
            } footer: {
                Text("跟随系统时随 iPhone 的浅色/深色自动切换。")
            }
            Section {
                NavigationLink {
                    PersonalizeView()
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemImage: "paintpalette.fill",
                                 size: 34, color: Design.brand)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("个性化调色")
                                .foregroundStyle(.primary)
                            Text("预设主题、调色盘、组件颜色")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 5) {
                            Circle().fill(theme.brandColor)
                                .frame(width: 16, height: 16)
                            Circle().fill(theme.heroEndColor)
                                .frame(width: 16, height: 16)
                            Circle().fill(theme.accentColor)
                                .frame(width: 16, height: 16)
                        }
                        Text(theme.presetName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("主题颜色")
            } footer: {
                Text("选什么颜色都行，渐变和对比度会自动配好，不会丑。")
            }
        }
        .scrollContentBackground(.hidden)
        .pageGlow()
        .navigationTitle("外观与个性化")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - 二级：AI 与语音

struct AISettingsView: View {
    @AppStorage(AIConfig.keyKey) private var apiKey = ""
    @AppStorage(AIConfig.baseURLKey) private var baseURL = AIConfig.defaultBaseURL
    @AppStorage(AIConfig.modelKey) private var model = AIConfig.defaultModel
    @AppStorage(AIConfig.providerKey) private var providerID = "openai"
    @AppStorage(AIConfig.visionKey) private var visionSupported = true
    @AppStorage(SpeechLanguage.defaultsKey) private var speechLocale = SpeechLanguage.mandarin.rawValue
    @AppStorage(AssistantBallConfig.enabledKey) private var ballEnabled = true
    @AppStorage(AssistantBallConfig.shakeKey) private var shakeEnabled = false
    @AppStorage(AssistantBallConfig.wakeWordKey) private var wakeWordEnabled = false

    var body: some View {
        List {
            Section {
                NavigationLink {
                    ProviderListView()
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemImage: "cpu.fill", size: 30, color: .purple)
                        Text("AI 服务商").foregroundStyle(.primary)
                        Spacer()
                        Text(providerName)
                            .foregroundStyle(.secondary)
                    }
                }
                SecureField("API Key", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("接口地址", text: $baseURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("模型名", text: $model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Toggle(isOn: $visionSupported) {
                    settingRowLabel("eye.fill", .teal, "当前模型支持看图（拍照识别）")
                }
                LabeledContent("状态", value: apiKey.trimmingCharacters(in: .whitespaces).isEmpty
                               ? "未填 Key，AI 功能不可用" : "已填写，可用 AI 功能")
            } header: {
                Text("联网 AI")
            } footer: {
                Text("拍照识别时照片会发送到所选服务商的接口；语音拆解、语义搜索和 AI 找物助手会发送转写/提问文本和物品清单。不填 Key 时这些功能不联网，语音只在本机转文字。Key 只存在这台手机里。")
            }
            .onChange(of: baseURL) { _, _ in markCustomIfEdited() }
            .onChange(of: model) { _, _ in markCustomIfEdited() }

            Section {
                NavigationLink {
                    LanguageListView()
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemImage: "waveform", size: 30, color: .pink)
                        Text("语音识别语言").foregroundStyle(.primary)
                        Spacer()
                        Text(SpeechLanguage(rawValue: speechLocale)?.label ?? speechLocale)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("语音")
            } footer: {
                Text("语音记录和语音搜索共用所选语言。吴语/上海话等方言系统不直接支持，带方言口语词时 AI 会按意思理解。")
            }

            Section {
                Toggle(isOn: $ballEnabled) { settingRowLabel("sparkles", .purple, "悬浮助手球") }
                Toggle(isOn: $shakeEnabled) {
                    settingRowLabel("iphone.radiowaves.left.and.right", .blue, "摇一摇呼出助手")
                }
                Toggle(isOn: $wakeWordEnabled) {
                    settingRowLabel("waveform", .pink, "唤醒词「FindIt FindIt」")
                }
            } header: {
                Text("悬浮助手")
            } footer: {
                Text("助手球点按打开 AI 找物助手，长按直接说话，可拖动贴边。摇一摇和唤醒词默认关闭；唤醒词仅在 App 前台时本地监听识别，会增加耗电。")
            }
        }
        .scrollContentBackground(.hidden)
        .pageGlow()
        .navigationTitle("AI 与语音")
        .navigationBarTitleDisplayMode(.large)
        .onAppear { markCustomIfEdited() }
    }

    private var providerName: String {
        AIProviders.preset(id: providerID)?.name ?? "自定义"
    }

    private func markCustomIfEdited() {
        guard let preset = AIProviders.preset(id: providerID) else { return }
        if baseURL != preset.baseURL || model != preset.model {
            providerID = AIProviders.customID
        }
    }
}

/// 三级：AI 服务商列表
struct ProviderListView: View {
    @AppStorage(AIConfig.baseURLKey) private var baseURL = AIConfig.defaultBaseURL
    @AppStorage(AIConfig.modelKey) private var model = AIConfig.defaultModel
    @AppStorage(AIConfig.providerKey) private var providerID = "openai"
    @AppStorage(AIConfig.visionKey) private var visionSupported = true

    var body: some View {
        List {
            Section {
                ForEach(AIProviders.presets) { preset in
                    Button {
                        select(preset)
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(systemImage: "cpu.fill", size: 34, color: .purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.name)
                                    .foregroundStyle(.primary)
                                Text("\(preset.model) · \(preset.note)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if providerID == preset.id {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Design.brand)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
                Button {
                    providerID = AIProviders.customID
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemImage: "slider.horizontal.3",
                                 size: 34, color: .gray)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("自定义")
                                .foregroundStyle(.primary)
                            Text("自己填接口地址和模型名，模型需支持看图")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if providerID == AIProviders.customID {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Design.brand)
                        }
                    }
                    .padding(.vertical, 3)
                }
            } footer: {
                Text("预设只收录默认模型同时支持看图和文本的，选了自动填接口地址和模型名，你只需填自己的 API Key。")
            }
        }
        .scrollContentBackground(.hidden)
        .pageGlow()
        .navigationTitle("AI 服务商")
        .navigationBarTitleDisplayMode(.large)
    }

    private func select(_ preset: AIProviderPreset) {
        providerID = preset.id
        baseURL = preset.baseURL
        model = preset.model
        visionSupported = true
    }
}

/// 三级：语音识别语言列表
struct LanguageListView: View {
    @AppStorage(SpeechLanguage.defaultsKey) private var speechLocale = SpeechLanguage.mandarin.rawValue

    var body: some View {
        List {
            Section {
                ForEach(SpeechLanguage.allCases) { language in
                    Button {
                        if language.isSupported { speechLocale = language.rawValue }
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(systemImage: "character.bubble.fill",
                                     size: 30, color: .pink)
                            Text(language.label)
                                .foregroundStyle(language.isSupported ? .primary : .secondary)
                            Spacer()
                            if !language.isSupported {
                                Text("此设备不支持")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else if speechLocale == language.rawValue {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Design.brand)
                            }
                        }
                    }
                    .disabled(!language.isSupported)
                }
            } footer: {
                Text("用外语说也能找到中文物品名，AI 语义搜索会跨语言按意思理解。")
            }
        }
        .scrollContentBackground(.hidden)
        .pageGlow()
        .navigationTitle("语音识别语言")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - 二级：数据与备份

struct DataSettingsView: View {
    @EnvironmentObject var store: Store
    @State private var shareItems: [Any]?
    @State private var showingImporter = false
    @State private var alertMessage: String?

    var body: some View {
        List {
            Section("我的物品") {
                statRow("shippingbox.fill", .blue, "已记录物品", "\(store.items.count) 件")
                statRow("photo.on.rectangle.angled", .purple, "照片和视频",
                        "\(store.totalMediaCount) 个")
                statRow("internaldrive.fill", .gray, "占用空间", formattedBytes)
            }
            SyncSettingsSection()
            Section {
                Button {
                    if let dir = BackupService.makeBackup(store: store) {
                        shareItems = [dir]
                    } else {
                        alertMessage = "备份导出失败，稍后再试。"
                    }
                } label: {
                    settingRowLabel("externaldrive.badge.timemachine", .orange,
                                    "备份导出（JSON+媒体）")
                }
                Button {
                    showingImporter = true
                } label: {
                    settingRowLabel("square.and.arrow.down.on.square", .blue,
                                    "从备份导入恢复")
                }
            } header: {
                Text("备份")
            } footer: {
                Text("备份是 backup.json 加媒体，重装 App 后选备份文件夹导入即可恢复。建议存到「文件」或发到电脑留底。搬家导出在「收纳」页。记录和照片视频默认只存在这台手机里，删掉 App 数据会一起没，记得定期备份。")
            }
        }
        .scrollContentBackground(.hidden)
        .pageGlow()
        .navigationTitle("数据与备份")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: Binding(
            get: { shareItems != nil },
            set: { if !$0 { shareItems = nil } }
        )) {
            if let shareItems {
                ShareSheet(items: shareItems)
            }
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url):
                if let count = BackupService.importBackup(from: url, store: store) {
                    alertMessage = "导入完成，共 \(count) 件。"
                } else {
                    alertMessage = "没找到 backup.json，请选FindIt 导出的备份文件夹。"
                }
            case .failure:
                alertMessage = "导入取消或失败。"
            }
        }
        .alert("提示", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("好", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func statRow(_ icon: String, _ color: Color,
                         _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            IconTile(systemImage: icon, size: 30, color: color)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    private var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: store.mediaBytes, countStyle: .file)
    }
}

// MARK: - 二级：隐私与安全

struct PrivacySettingsView: View {
    @AppStorage(LockConfig.enabledKey) private var lockEnabled = false
    @AppStorage(LockConfig.scopeKey) private var lockScope = LockScope.all.rawValue

    var body: some View {
        List {
            Section {
                Toggle(isOn: $lockEnabled) {
                    settingRowLabel("faceid", .green, "Face ID 隐私锁")
                }
                if lockEnabled {
                    Picker("锁定范围", selection: $lockScope) {
                        ForEach(LockScope.allCases) { scope in
                            Text(scope.rawValue).tag(scope.rawValue)
                        }
                    }
                }
            } header: {
                Text("解锁")
            } footer: {
                Text("打开后进 App 或查看证件/贵重物品要 Face ID（设备没设密码时自动放行，不会把自己锁在外面）。")
            }
            Section {
                Label("记录和照片视频默认只存在这台手机里；填了联网存储并同步时，才会传到你自己的服务器。",
                      systemImage: "iphone")
                Label("填了 AI Key 后，拍照识别的照片、语音转写和物品清单会发到你选的服务商接口；不填 Key 完全不联网。",
                      systemImage: "network.slash")
                Label("API Key 只存在本机，不随备份导出。",
                      systemImage: "key.fill")
            } header: {
                Text("数据去向")
            }
        }
        .scrollContentBackground(.hidden)
        .pageGlow()
        .navigationTitle("隐私与安全")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - 二级：关于

struct AboutView: View {
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    IconTile(systemImage: "shippingbox.fill",
                             size: 52, color: Design.brand)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("FindIt")
                            .font(.headline)
                        Text("东西放哪，一问便知")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("1.2")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            Section("怎么用") {
                Label("拍照记：拍一下，说一句，AI 自动填好", systemImage: "camera.fill")
                Label("说话找：问「护照在哪」，直接给位置", systemImage: "mic.fill")
                Label("分类找：大类到小类一层层点", systemImage: "square.grid.2x2.fill")
                Label("收纳盒贴二维码标签，扫一下看里面有什么", systemImage: "qrcode")
            }
        }
        .scrollContentBackground(.hidden)
        .pageGlow()
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.large)
    }
}
