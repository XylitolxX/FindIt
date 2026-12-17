import WidgetKit
import SwiftUI

/// 桌面小组件：快速记物 / 扫码 / 批量，深链进 App。
/// 不用 App Group（侧载签名常拿不到该 entitlement），小组件只做入口不读数据，
/// 保证全能签签名安装不被小组件拖累。
struct QuickEntry: TimelineEntry {
    let date: Date
}

struct QuickProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickEntry { QuickEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (QuickEntry) -> Void) {
        completion(QuickEntry(date: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickEntry>) -> Void) {
        completion(Timeline(entries: [QuickEntry(date: Date())], policy: .never))
    }
}

struct FindItWidgetView: View {
    @Environment(\.widgetFamily) var family

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                Link(destination: URL(string: "findit://add")!) {
                    VStack(spacing: 8) {
                        Image(systemName: "camera.fill")
                            .font(.title)
                        Text("快速记物")
                            .font(.headline)
                        Text("拍下放哪")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            default:
                HStack(spacing: 12) {
                    widgetButton("快速记物", "camera.fill", "findit://add")
                    widgetButton("批量记", "square.stack.3d.up", "findit://batch")
                    widgetButton("扫码看盒", "qrcode.viewfinder", "findit://scan")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func widgetButton(_ title: String, _ icon: String, _ url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title3)
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct FindItWidget: Widget {
    let kind = "FindItWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuickProvider()) { _ in
            FindItWidgetView()
        }
        .configurationDisplayName("记物快速入口")
        .description("一键拍照记物、批量记、扫码看收纳盒。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct FindItWidgetBundle: WidgetBundle {
    var body: some Widget {
        FindItWidget()
    }
}
