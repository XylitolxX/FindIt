import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var theme = ThemeSettings.shared

    @AppStorage(AIConfig.keyKey) private var apiKey = ""
    @AppStorage(AIConfig.baseURLKey) private var baseURL = AIConfig.defaultBaseURL
    @AppStorage(AIConfig.modelKey) private var model = AIConfig.defaultModel
    @AppStorage(AIConfig.providerKey) private var providerID = "openai"
    @AppStorage(AIConfig.visionKey) private var visionSupported = true
    @AppStorage(SpeechLanguage.defaultsKey) private var speechLocale = SpeechLanguage.mandarin.rawValue
    @AppStorage(LockConfig.enabledKey) private var lockEnabled = false
    @AppStorage(LockConfig.scopeKey) private var lockScope = LockScope.all.rawValue
    @AppStorage(AssistantBallConfig.enabledKey) private var ballEnabled = true
    @AppStorage(AppearanceMode.defaultsKey) private var appearance = AppearanceMode.system.rawValue
    @AppStorage(AssistantBallConfig.shakeKey) private var shakeEnabled = false
    @AppStorage(AssistantBallConfig.wakeWordKey) private var wakeWordEnabled = false
    @State private var newLocation = ""
    @State private var shareItems: [Any]?
    @State private var showingImporter = false
    @State private var alertMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    profileHeader
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                }
                Section("外观") {
                    Picker("外观", selection: $appearance) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Label(mode.rawValue, systemImage: mode.icon).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    NavigationLink {
                        PersonalizeView()
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(systemImage: "paintpalette.fill",
                                     size: 30, color: Design.brand)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("个性化调色")
                                    .foregroundStyle(.primary)
                                Text("主题色、组件颜色、预设主题")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(theme.presetName)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section("我的记物") {
                    settingRow("shippingbox.fill", .blue, "已记物品", "\(store.items.count) 件")
                    settingRow("photo.on.rectangle.angled", .purple, "照片和视频",
                               "\(store.totalMediaCount) 个")
                    settingRow("internaldrive.fill", .gray, "占用空间", formattedBytes)
                }

                Section {
                    DisclosureGroup("选择服务商") {
                    ForEach(AIProviders.presets) { preset in
                        Button {
                            select(preset)
                        } label: {
                            HStack {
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
                                        .foregroundStyle(Design.brand)
                                }
                            }
                        }
                    }
                    Button {
                        providerID = AIProviders.customID
                    } label: {
                        HStack {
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
                                    .foregroundStyle(Design.brand)
                            }
                        }
                    }
                    }
                } header: {
                    Text("AI 服务商")
                } footer: {
                    Text("预设只收录默认模型同时支持看图和文本的，选了自动填接口地址和模型名，你只需填自己的 API Key。模型名可改，改成纯文本模型后记得关掉下面「支持看图」，拍照识别会给出提示，语音拆解和语义搜索不受影响。")
                }

                Section {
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
                    Toggle(isOn: $visionSupported) { rowLabel("eye.fill", .teal, "当前模型支持看图（拍照识别）") }
                    LabeledContent("状态", value: apiKey.trimmingCharacters(in: .whitespaces).isEmpty
                                   ? "未填 Key，AI 功能不可用" : "已填写，可用 AI 功能")
                } header: {
                    Text("联网 AI")
                } footer: {
                    Text("拍照识别时照片会发送到所选服务商的接口；语音拆解、语义搜索和 AI 找物助手会发送转写/提问文本和物品清单（名字/位置/分类/状态/历史位置/备注/关键词）。不填 Key 时这些功能不联网，语音只在本机转文字。Key 只存在这台手机里。")
                }
                .onChange(of: baseURL) { _, _ in markCustomIfEdited() }
                .onChange(of: model) { _, _ in markCustomIfEdited() }

                Section {
                    DisclosureGroup("选择语言") {
                    ForEach(SpeechLanguage.allCases) { language in
                        Button {
                            if language.isSupported { speechLocale = language.rawValue }
                        } label: {
                            HStack {
                                Text(language.label)
                                    .foregroundStyle(language.isSupported ? .primary : .secondary)
                                Spacer()
                                if !language.isSupported {
                                    Text("此设备不支持")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else if speechLocale == language.rawValue {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Design.brand)
                                }
                            }
                        }
                        .disabled(!language.isSupported)
                    }
                    }
                } header: {
                    Text("语音识别语言")
                } footer: {
                    Text("语音记物和语音搜索共用所选语言。吴语/上海话等方言系统不直接支持；带方言口语词或用外语说时，AI 语义搜索会跨语言按意思理解，比如用英文说也能找到中文物品名。")
                }

                Section {
                    Toggle(isOn: $ballEnabled) { rowLabel("sparkles", .purple, "悬浮助手球") }
                    Toggle(isOn: $shakeEnabled) { rowLabel("iphone.radiowaves.left.and.right", .blue, "摇一摇呼出助手") }
                    Toggle(isOn: $wakeWordEnabled) { rowLabel("waveform", .pink, "唤醒词「记物记物」") }
                } header: {
                    Text("悬浮助手")
                } footer: {
                    Text("助手球点按打开 AI 找物助手，长按直接说话，可拖动贴边。摇一摇和唤醒词默认关闭；唤醒词仅在 App 前台时本地监听识别，会增加耗电，介意隐私或电量就保持关闭，点球或长按一样能用。")
                }

                Section {
                    Toggle(isOn: $lockEnabled) { rowLabel("faceid", .green, "Face ID 隐私锁") }
                    if lockEnabled {
                        Picker("锁定范围", selection: $lockScope) {
                            ForEach(LockScope.allCases) { scope in
                                Text(scope.rawValue).tag(scope.rawValue)
                            }
                        }
                    }
                } header: {
                    Text("隐私")
                } footer: {
                    Text("打开后进 App 或查看证件/贵重物品要 Face ID（设备没设密码时自动放行）。")
                }

                Section {
                    Button {
                        if let dir = BackupService.makeBackup(store: store) {
                            shareItems = [dir]
                        } else {
                            alertMessage = "备份导出失败，稍后再试。"
                        }
                    } label: {
                        rowLabel("externaldrive.badge.timemachine", .orange, "备份导出（JSON+媒体）")
                    }
                    Button {
                        showingImporter = true
                    } label: {
                        rowLabel("square.and.arrow.down.on.square", .blue, "从备份导入恢复")
                    }
                } header: {
                    Text("导出和备份")
                } footer: {
                    Text("备份是 backup.json 加媒体，重装 App 后选备份文件夹导入即可恢复。建议存到「文件」或发到电脑留底。搬家导出在「收纳」页。")
                }

                Section {
                    Text("记录和照片视频默认只存在这台手机里。删掉 App 数据会一起没，记得定期备份导出。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("数据")
                }

                Section("关于") {
                    LabeledContent("记物 FindIt", value: "1.2 全功能版")
                }
            }
            .scrollContentBackground(.hidden)
            .pageGlow()
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.large)
            .onAppear { markCustomIfEdited() }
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
                        alertMessage = "没找到 backup.json，请选记物导出的备份文件夹。"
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
    }

    private var profileHeader: some View {
        HStack(spacing: 14) {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(.white.opacity(0.20),
                            in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("记物 FindIt")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                Text("已记 \(store.items.count) 件 · \(apiKey.trimmingCharacters(in: .whitespaces).isEmpty ? "AI 未填 Key" : "AI 已就绪")")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.88))
            }
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white.opacity(0.9))
        }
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
    }

    private func rowLabel(_ icon: String, _ color: Color, _ title: String) -> some View {
        HStack(spacing: 12) {
            IconTile(systemImage: icon, size: 30, color: color)
            Text(title).foregroundStyle(.primary)
        }
    }

    private func settingRow(_ icon: String, _ color: Color,
                            _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            IconTile(systemImage: icon, size: 30, color: color)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    private func select(_ preset: AIProviderPreset) {
        providerID = preset.id
        baseURL = preset.baseURL
        model = preset.model
        visionSupported = true
    }

    /// 手改接口地址/模型名后与预设不一致的，自动切到「自定义」
    private func markCustomIfEdited() {
        guard let preset = AIProviders.preset(id: providerID) else { return }
        if baseURL != preset.baseURL || model != preset.model {
            providerID = AIProviders.customID
        }
    }

    private var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: store.mediaBytes, countStyle: .file)
    }
}
