import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store

    @AppStorage(AIConfig.keyKey) private var apiKey = ""
    @AppStorage(AIConfig.baseURLKey) private var baseURL = AIConfig.defaultBaseURL
    @AppStorage(AIConfig.modelKey) private var model = AIConfig.defaultModel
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
                    LabeledContent("状态", value: apiKey.trimmingCharacters(in: .whitespaces).isEmpty
                                   ? "未填 Key，AI 功能不可用" : "已填写，可用 AI 功能")
                } header: {
                    Text("联网 AI")
                } footer: {
                    Text("填你自己的 OpenAI 兼容接口（地址形如 https://api.openai.com/v1，模型需支持看图）。拍照识别时照片会发送到你填写的接口；语音拆解和语义搜索会发送转写文本和物品清单（名字/位置/分类/备注/关键词）。不填 Key 时这些功能不联网，语音只在本机转文字。Key 只存在这台手机里。")
                }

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
                    Text("语音记物和语音搜索共用。系统语音识别只支持普通话、粤语、台湾国语等语言，吴语/上海话等方言系统不直接支持，说普通话识别最准；带方言口语词时，AI 语义搜索会按意思理解。")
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
        }
    }

    private var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: store.mediaBytes, countStyle: .file)
    }
}
