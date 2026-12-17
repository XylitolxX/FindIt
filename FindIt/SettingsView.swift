import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store

    @AppStorage(AIConfig.keyKey) private var apiKey = ""
    @AppStorage(AIConfig.baseURLKey) private var baseURL = AIConfig.defaultBaseURL
    @AppStorage(AIConfig.modelKey) private var model = AIConfig.defaultModel
    @AppStorage(AIConfig.providerKey) private var providerID = "openai"
    @AppStorage(AIConfig.visionKey) private var visionSupported = true
    @AppStorage(SpeechLanguage.defaultsKey) private var speechLocale = SpeechLanguage.mandarin.rawValue

    var body: some View {
        NavigationStack {
            List {
                Section("我的记物") {
                    LabeledContent("已记物品", value: "\(store.items.count) 件")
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
                    Text("拍照识别时照片会发送到所选服务商的接口；语音拆解和语义搜索会发送转写文本和物品清单（名字/位置/分类/备注/关键词）。不填 Key 时这些功能不联网，语音只在本机转文字。Key 只存在这台手机里。")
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
                    Text("记录和照片视频默认只存在这台手机里。删掉 App 数据会一起没，后续版本会加备份导出。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("数据")
                }

                Section("关于") {
                    LabeledContent("记物 FindIt", value: "1.1 AI 版")
                }
            }
            .navigationTitle("设置")
            .onAppear { markCustomIfEdited() }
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
