import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: Store

    @AppStorage(AIConfig.keyKey) private var apiKey = ""
    @AppStorage(AIConfig.baseURLKey) private var baseURL = AIConfig.defaultBaseURL
    @AppStorage(AIConfig.modelKey) private var model = AIConfig.defaultModel
    @AppStorage(AIConfig.providerKey) private var providerID = "openai"
    @AppStorage(AIConfig.visionKey) private var visionSupported = true
    @AppStorage(SpeechLanguage.defaultsKey) private var speechLocale = SpeechLanguage.mandarin.rawValue
    @AppStorage(LockConfig.enabledKey) private var lockEnabled = false
    @AppStorage(LockConfig.scopeKey) private var lockScope = LockScope.all.rawValue
    @AppStorage(AssistantBallConfig.enabledKey) private var ballEnabled = true
    @AppStorage(AssistantBallConfig.shakeKey) private var shakeEnabled = false
    @AppStorage(AssistantBallConfig.wakeWordKey) private var wakeWordEnabled = false
    @State private var newLocation = ""
    @State private var shareItems: [Any]?
    @State private var showingImporter = false
    @State private var alertMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("我的记物") {
                    LabeledContent("已记物品", value: "\(store.items.count) 件")
                    NavigationLink {
                        CategoryManageView()
                    } label: {
                        Label("智能分类管理", systemImage: "square.grid.2x2")
                    }
                    LabeledContent("照片和视频", value: "\(store.totalMediaCount) 个")
                    LabeledContent("占用空间", value: formattedBytes)
                }

                Section {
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
                                        .foregroundStyle(Color.accentColor)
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
                                    .foregroundStyle(Color.accentColor)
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
                    Toggle("当前模型支持看图（拍照识别）", isOn: $visionSupported)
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
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .disabled(!language.isSupported)
                    }
                } header: {
                    Text("语音识别语言")
                } footer: {
                    Text("语音记物和语音搜索共用所选语言。吴语/上海话等方言系统不直接支持；带方言口语词或用外语说时，AI 语义搜索会跨语言按意思理解，比如用英文说也能找到中文物品名。")
                }

                Section {
                    ForEach(store.commonLocations, id: \.self) { location in
                        HStack {
                            Label(location, systemImage: "mappin.and.ellipse")
                            Spacer()
                            NavigationLink {
                                QRLabelView(location: location)
                            } label: {
                                Image(systemName: "qrcode")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Color.accentColor)
                            if store.manualLocations.contains(location) {
                                Button(role: .destructive) {
                                    store.removeManualLocation(location)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    HStack {
                        TextField("添加常用位置，比如：储物间>货架", text: $newLocation)
                        Button("添加") {
                            store.addManualLocation(newLocation)
                            newLocation = ""
                        }
                        .disabled(newLocation.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("常用位置和二维码标签")
                } footer: {
                    Text("记物时位置会从这里一键选；历史用过的位置会自动沉淀进来。点二维码图标生成标签，贴在盒子抽屉上扫码查看。")
                }

                Section {
                    Toggle("悬浮助手球", isOn: $ballEnabled)
                    Toggle("摇一摇呼出助手", isOn: $shakeEnabled)
                    Toggle("唤醒词「记物记物」", isOn: $wakeWordEnabled)
                } header: {
                    Text("悬浮助手")
                } footer: {
                    Text("助手球点按打开 AI 找物助手，长按直接说话，可拖动贴边。摇一摇和唤醒词默认关闭；唤醒词仅在 App 前台时本地监听识别，会增加耗电，介意隐私或电量就保持关闭，点球或长按一样能用。")
                }

                Section {
                    Toggle("Face ID 隐私锁", isOn: $lockEnabled)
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
                        if let dir = ExportService.makeExport(store: store) {
                            shareItems = [dir]
                        } else {
                            alertMessage = "导出失败，稍后再试。"
                        }
                    } label: {
                        Label("搬家模式：导出全部清单+照片", systemImage: "shippingbox.and.arrow.backward")
                    }
                    Button {
                        if let dir = BackupService.makeBackup(store: store) {
                            shareItems = [dir]
                        } else {
                            alertMessage = "备份导出失败，稍后再试。"
                        }
                    } label: {
                        Label("备份导出（JSON+媒体）", systemImage: "externaldrive.badge.timemachine")
                    }
                    Button {
                        showingImporter = true
                    } label: {
                        Label("从备份导入恢复", systemImage: "square.and.arrow.down.on.square")
                    }
                } header: {
                    Text("导出和备份")
                } footer: {
                    Text("搬家清单含清单.txt、清单.csv 和照片文件夹；备份是 backup.json 加媒体，重装 App 后选备份文件夹导入即可恢复。建议存到「文件」或发到电脑留底。")
                }

                Section {
                    Text("记录和照片视频默认只存在这台手机里。删掉 App 数据会一起没，后续版本会加备份导出。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("数据")
                }

                Section("关于") {
                    LabeledContent("记物 FindIt", value: "1.2 全功能版")
                }
            }
            .navigationTitle("设置")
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
