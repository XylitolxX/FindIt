import AppIntents
import Foundation

/// Siri / 快捷指令：语音记录
struct AddItemIntent: AppIntent {
    static var title: LocalizedStringResource = "记一件东西"
    static var description = IntentDescription("记下物品名字和放置位置，之后搜名字就能找回。")

    @Parameter(title: "物品名字")
    var name: String

    @Parameter(title: "放在哪", default: "")
    var location: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let itemName = name
        let itemLocation = location
        await MainActor.run {
            let store = Store()
            store.add(Item(name: itemName, location: itemLocation))
        }
        if itemLocation.isEmpty {
            return .result(dialog: IntentDialog(stringLiteral: "记好了：\(itemName)。"))
        }
        return .result(dialog: IntentDialog(stringLiteral: "记好了：\(itemName)放在\(itemLocation)。"))
    }
}

/// Siri / 快捷指令：查物
struct FindItemIntent: AppIntent {
    static var title: LocalizedStringResource = "查东西放哪"
    static var description = IntentDescription("说物品名字，告诉你记的位置。")

    @Parameter(title: "物品名字")
    var name: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let query = name
        let answer: String = await MainActor.run {
            let store = Store()
            let matches = store.items.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                    || $0.keywords.contains { $0.localizedCaseInsensitiveContains(query) }
            }
            guard let first = matches.first else {
                return "没记过「\(query)」，打开 FindIt拍一张记下来吧。"
            }
            var text = "\(first.name)在\(first.location.isEmpty ? "未记位置" : first.location)"
            if first.status == .lentOut {
                text += "，不过现在借出去了\(first.lentTo.isEmpty ? "" : "，借给了" + first.lentTo)"
            } else if first.status == .takenAway {
                text += "，不过现在被拿走了，不在原位"
            }
            if matches.count > 1 {
                text += "。另外还有 \(matches.count - 1) 条相关记录，打开 FindIt看照片确认。"
            }
            return text + "。"
        }
        return .result(dialog: IntentDialog(stringLiteral: answer))
    }
}

/// 打开 App 直接进快速记录（小组件/快捷指令用）
struct OpenQuickAddIntent: AppIntent {
    static var title: LocalizedStringResource = "快速记录"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            AppRouter.shared.pending = .add
        }
        return .result()
    }
}

/// 打开 App 直接进语音：长按说话，问句找物、陈述句记录自动判断
struct OpenVoiceIntent: AppIntent {
    static var title: LocalizedStringResource = "语音助手"
    static var description = IntentDescription("打开 FindIt开始听你说话，问东西在哪就帮你找，说放在哪就帮你记。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            AppRouter.shared.pending = .voice
        }
        return .result()
    }
}

struct FindItShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddItemIntent(),
            phrases: [
                "用\(.applicationName)记东西",
                "在\(.applicationName)记一件东西"
            ],
            shortTitle: "记一件东西",
            systemImageName: "shippingbox"
        )
        AppShortcut(
            intent: FindItemIntent(),
            phrases: [
                "用\(.applicationName)查东西放哪",
                "问\(.applicationName)东西在哪"
            ],
            shortTitle: "查东西放哪",
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: OpenVoiceIntent(),
            phrases: [
                "用\(.applicationName)语音找东西",
                "跟\(.applicationName)说话找东西",
                "用\(.applicationName)语音记东西"
            ],
            shortTitle: "语音助手",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: OpenQuickAddIntent(),
            phrases: [
                "用\(.applicationName)快速记录"
            ],
            shortTitle: "快速记录",
            systemImageName: "camera.fill"
        )
    }
}
