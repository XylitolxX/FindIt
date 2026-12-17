import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            List {
                Section("我的记物") {
                    LabeledContent("已记物品", value: "\(store.items.count) 件")
                    LabeledContent("照片和视频", value: "\(store.totalMediaCount) 个")
                    LabeledContent("占用空间", value: formattedBytes)
                }

                Section {
                    Text("所有记录和照片视频只存在这台手机里，不上传、不需要账号。删掉 App 数据会一起没，后续版本会加备份导出。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("数据")
                }

                Section("关于") {
                    LabeledContent("记物 FindIt", value: "1.0 框架版")
                }
            }
            .navigationTitle("设置")
        }
    }

    private var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: store.mediaBytes, countStyle: .file)
    }
}
