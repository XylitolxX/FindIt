import Foundation
import UIKit

/// AI 服务商预设：只收录默认模型同时支持视觉拍照识别 + 文本语音拆解/语义搜索的，
/// 纯文本模型不进预设，避免用户选错导致拍照识别用不了。
struct AIProviderPreset: Identifiable {
    let id: String
    let name: String
    let baseURL: String
    let model: String
    let note: String
}

enum AIProviders {
    static let customID = "custom"
    static let presets: [AIProviderPreset] = [
        .init(id: "openai", name: "OpenAI", baseURL: "https://api.openai.com/v1",
              model: "gpt-4o-mini", note: "支持看图"),
        .init(id: "anthropic", name: "Anthropic Claude", baseURL: "https://api.anthropic.com/v1",
              model: "claude-sonnet-5", note: "支持看图 · 官方 OpenAI 兼容端点"),
        .init(id: "gemini", name: "Google Gemini", baseURL: "https://generativelanguage.googleapis.com/v1beta/openai",
              model: "gemini-4-hydrogen", note: "支持看图 · OpenAI 兼容端点（beta）"),
        .init(id: "deepseek", name: "DeepSeek", baseURL: "https://api.deepseek.com",
              model: "deepseek-v4-flash-vision-exp", note: "支持看图 · 视觉实验模型，纯文本模型不能识别照片"),
        .init(id: "qwen", name: "通义千问 Qwen", baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1",
              model: "qwen3-vl-plus", note: "支持看图 · 百炼新域名需换业务空间 ID，Key 按地域绑定"),
        .init(id: "kimi", name: "Kimi 月之暗面", baseURL: "https://api.moonshot.cn/v1",
              model: "kimi-k3", note: "支持看图 · 中国站 Key，国际站改 api.moonshot.ai"),
        .init(id: "glm", name: "智谱 GLM", baseURL: "https://open.bigmodel.cn/api/paas/v4",
              model: "glm-4.6v", note: "支持看图"),
        .init(id: "doubao", name: "豆包（火山方舟）", baseURL: "https://ark.cn-beijing.volces.com/api/v3",
              model: "doubao-seed-2-1-pro-260915", note: "支持看图 · 需先在方舟控制台开通该模型"),
        .init(id: "siliconflow", name: "硅基流动 SiliconFlow", baseURL: "https://api.siliconflow.cn/v1",
              model: "Qwen/Qwen3-VL-8B-Instruct", note: "支持看图 · 聚合平台，一个 Key 用多家模型"),
        .init(id: "openrouter", name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1",
              model: "openai/gpt-4o-mini", note: "支持看图 · 聚合平台，模型名形如 厂商/模型"),
    ]
    static func preset(id: String) -> AIProviderPreset? {
        presets.first { $0.id == id }
    }
}

/// 联网 AI 配置：用户在设置页选服务商预设或自填 OpenAI 兼容接口，App 不硬编码任何 Key。
enum AIConfig {
    static let keyKey = "ai_api_key"
    static let baseURLKey = "ai_base_url"
    static let modelKey = "ai_model"
    static let providerKey = "ai_provider"
    static let visionKey = "ai_vision_supported"
    static let defaultBaseURL = "https://api.openai.com/v1"
    static let defaultModel = "gpt-4o-mini"

    static var providerID: String {
        UserDefaults.standard.string(forKey: providerKey) ?? "openai"
    }
    /// 当前模型是否支持看图：预设默认模型都支持；自定义/改模型后由用户在设置里确认
    static var visionSupported: Bool {
        UserDefaults.standard.object(forKey: visionKey) as? Bool ?? true
    }

    static var apiKey: String {
        (UserDefaults.standard.string(forKey: keyKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static var baseURL: String {
        let v = (UserDefaults.standard.string(forKey: baseURLKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? defaultBaseURL : v
    }
    static var model: String {
        let v = (UserDefaults.standard.string(forKey: modelKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? defaultModel : v
    }
    static var isConfigured: Bool { !apiKey.isEmpty }
}

struct AIRecognition {
    var name: String = ""
    var location: String = ""
    var category: String = ""
    var note: String = ""
    var keywords: [String] = []
}

enum AIError: LocalizedError {
    case notConfigured
    case visionUnsupported
    case badURL
    case http(Int, String)
    case emptyResponse
    case parseFailed

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "还没填 AI 接口的 API Key，请先到「设置 → 联网 AI」填写。"
        case .visionUnsupported:
            return "当前模型不支持看图，拍照识别用不了（语音拆解和语义搜索不受影响）。请到「设置 → 联网 AI」选一个支持看图的服务商预设，或把模型换成视觉多模态模型。"
        case .badURL:
            return "接口地址不对，请到设置里检查，形如 https://api.openai.com/v1。"
        case .http(let code, let body):
            return "AI 接口返回错误（\(code)）：\(body.prefix(160))"
        case .emptyResponse:
            return "AI 接口没有返回内容，稍后再试。"
        case .parseFailed:
            return "没看懂 AI 返回的结果，可以再试一次或手动填写。"
        }
    }
}

/// OpenAI 兼容 chat/completions 客户端：拍照识别、语音文本拆解、语义搜索。
enum AIService {
    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { var content: String? }
            var message: Message
        }
        var choices: [Choice]
    }

    private static func chat(messages: [[String: Any]]) async throws -> String {
        guard AIConfig.isConfigured else { throw AIError.notConfigured }
        var base = AIConfig.baseURL
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/chat/completions") else {
            throw AIError.badURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(AIConfig.apiKey)", forHTTPHeaderField: "Authorization")
        var body: [String: Any] = [
            "model": AIConfig.model,
            "messages": messages
        ]
        // Kimi 当前模型 temperature 为固定值，传非固定值会报错，故不传
        if AIConfig.providerID != "kimi" && !base.contains("moonshot") {
            body["temperature"] = 0.2
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw AIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIError.emptyResponse
        }
        return content
    }

    /// 从模型回复里抠出第一段 JSON 对象
    private static func extractJSONObject(_ text: String) -> [String: Any]? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"), start < end else { return nil }
        let slice = String(text[start...end])
        guard let data = slice.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let dict = obj as? [String: Any] else { return nil }
        return dict
    }

    private static func recognition(from text: String) throws -> AIRecognition {
        guard let dict = extractJSONObject(text) else { throw AIError.parseFailed }
        var result = AIRecognition()
        result.name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        result.location = (dict["location"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        result.note = (dict["note"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cat = (dict["category"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // 允许 AI 建议新分类（简短名词），保存时自动加入分类列表；太长/太怪的丢弃防分类爆炸
        result.category = (cat.count >= 1 && cat.count <= 6) ? cat : ""
        if let words = dict["keywords"] as? [Any] {
            result.keywords = words.compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        } else if let words = dict["keywords"] as? String {
            result.keywords = words.split(whereSeparator: { ",，、 ".contains($0) })
                .map(String.init).filter { !$0.isEmpty }
        }
        return result
    }

    /// 已知分类 = 默认类 + 用户自定义类（读沙盒 categories.json）
    static var knownCategories: [String] {
        var cats = Categories.presets
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let data = try? Data(contentsOf: docs.appendingPathComponent("categories.json")),
           let custom = try? JSONDecoder().decode([String].self, from: data) {
            for cat in custom where !cats.contains(cat) { cats.append(cat) }
        }
        return cats
    }

    /// 分级分类清单：大类[子类/子类]，AI 先选大类再选子类，category 只填子类名
    private static var categoryHint: String {
        let custom = knownCategories.filter { !Categories.presets.contains($0) }
        var hint = Categories.hierarchyHint
        if !custom.isEmpty {
            hint += "；自定义[\(custom.joined(separator: "/"))]"
        }
        return hint
    }

    private static var categoryRule: String { "分类先按大类兜底（任何生活物品都能归进某个大类），再在大类下选最贴切的子类，category 只填子类名。分类体系（大类[子类]）：\(categoryHint)。实在特殊的才填「其他」，或建议一个简短新子类（2-4 个字，不要和已有子类近义重复）。" }

    /// 拍照识别：照片发到用户填写的视觉接口。
    /// voiceText 是用户拍完后语音描述的转写，和照片合并理解：用户亲口说的名字/位置优先，
    /// 照片补环境细节，解放双手不用打字。
    static func recognize(image: UIImage, voiceText: String = "") async throws -> AIRecognition {
        guard AIConfig.visionSupported else { throw AIError.visionUnsupported }
        let resized = image.resized(maxDimension: 1024)
        guard let jpeg = resized.jpegData(compressionQuality: 0.7) else {
            throw AIError.parseFailed
        }
        let dataURL = "data:image/jpeg;base64," + jpeg.base64EncodedString()
        let voice = voiceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let voicePart = voice.isEmpty ? "" : """
        用户刚拍完这张照片/视频，并语音描述了这件东西，转写如下：「\(voice)」。        请把语音描述和照片合并理解：用户亲口说的物品名和放置位置优先，照片用来补位置环境和细节；        两者矛盾时以用户说的为准。语音里提到的其他信息（借给谁、数量、注意事项等）放进 note。
        """
        let prompt = """
        这是一张记录物品放置位置的照片（或视频关键帧）。请识别照片里最主要的那件物品，以及它放置的位置环境。\(voicePart)\
        只返回一个 JSON 对象，不要其他文字，格式：\
        {"name":"物品名","location":"放置位置，如卧室衣柜第二层抽屉","category":"分类","note":"备注，没有就留空","keywords":["关键词1","关键词2"]}\
        \(categoryRule)看不清的字段留空字符串，关键词给 3-6 个方便以后搜索的词，并尽量包含中英文说法，方便跨语言搜索。
        """
        let content: [[String: Any]] = [
            ["type": "text", "text": prompt],
            ["type": "image_url", "image_url": ["url": dataURL]]
        ]
        let reply = try await chat(messages: [["role": "user", "content": content]])
        return try recognition(from: reply)
    }

    /// 语音转写文本拆解
    static func parseVoiceText(_ text: String) async throws -> AIRecognition {
        let prompt = """
        用户用口语（可能是方言口语词，如粤语/台湾说法）记录了一件物品的放置位置，请按意思理解：「\(text)」。请拆解，只返回一个 JSON 对象，不要其他文字，格式：\
        {"name":"物品名","location":"放置位置","category":"分类","note":"备注，没有就留空","keywords":["关键词1","关键词2"]}\
        \(categoryRule)没提到的字段留空字符串。用户可能用英语、日语等其他语言说话，请理解后用中文填写物品名和位置，关键词包含原文语言和中文说法。
        """
        let reply = try await chat(messages: [["role": "user", "content": prompt]])
        return try recognition(from: reply)
    }

    /// 语义搜索：把本地物品清单发给 AI，按相关度返回物品 ID
    static func semanticSearch(query: String, items: [Item]) async throws -> [UUID] {
        let list: [[String: String]] = items.prefix(300).map { item in
            [
                "id": item.id.uuidString,
                "name": item.name,
                "location": item.location,
                "category": item.category,
                "note": item.note,
                "keywords": item.keywords.joined(separator: " ")
            ]
        }
        let listData = try JSONSerialization.data(withJSONObject: list)
        let listText = String(data: listData, encoding: .utf8) ?? "[]"
        let prompt = """
        下面是用户记录的物品清单（JSON 数组）。用户想找：「\(query)」（可能是语音转写的口语或方言说法，请按意思理解，不要只做字面匹配）。\
        用户可能用英语、日语等其他语言提问，物品名可能是中文或反之，请跨语言按意思匹配。请按语义相关度从高到低，返回相关物品的 id，只返回一个 JSON 数组，如 ["id1","id2"]，不要其他文字。\
        没有相关的就返回 []。清单：\(listText)
        """
        let reply = try await chat(messages: [["role": "user", "content": prompt]])
        guard let start = reply.firstIndex(of: "["),
              let end = reply.lastIndex(of: "]"), start < end,
              let data = String(reply[start...end]).data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw AIError.parseFailed
        }
        let valid = Set(items.map(\.id))
        var seen = Set<UUID>()
        return array.compactMap { $0 as? String }
            .compactMap { UUID(uuidString: $0) }
            .filter { valid.contains($0) && seen.insert($0).inserted }
    }
}

struct ReceiptInfo {
    var name: String = ""
    var purchaseDate: Date?
    var warrantyEndDate: Date?
}

extension AIService {
    /// 票据保修识别：拍发票/保修卡，提取购买日期与保修到期
    static func recognizeReceipt(image: UIImage) async throws -> ReceiptInfo {
        guard AIConfig.visionSupported else { throw AIError.visionUnsupported }
        let resized = image.resized(maxDimension: 1400)
        guard let jpeg = resized.jpegData(compressionQuality: 0.75) else {
            throw AIError.parseFailed
        }
        let dataURL = "data:image/jpeg;base64," + jpeg.base64EncodedString()
        let prompt = """
        这是一张发票、收据或保修卡照片。请提取信息，只返回一个 JSON 对象，不要其他文字，格式：\
        {"name":"商品名","purchaseDate":"yyyy-MM-dd","warrantyMonths":保修月数数字,"warrantyEndDate":"yyyy-MM-dd"}\
        看不到的字段留空字符串，warrantyMonths 看不到填 0。如果票据写了保修到期日填 warrantyEndDate；只写了保修时长（如一年/24个月）填 warrantyMonths。
        """
        let content: [[String: Any]] = [
            ["type": "text", "text": prompt],
            ["type": "image_url", "image_url": ["url": dataURL]]
        ]
        let reply = try await chat(messages: [["role": "user", "content": content]])
        guard let dict = extractJSONObject(reply) else { throw AIError.parseFailed }
        var info = ReceiptInfo()
        info.name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if let text = dict["purchaseDate"] as? String {
            info.purchaseDate = formatter.date(from: text.trimmingCharacters(in: .whitespaces))
        }
        if let text = dict["warrantyEndDate"] as? String {
            info.warrantyEndDate = formatter.date(from: text.trimmingCharacters(in: .whitespaces))
        }
        if info.warrantyEndDate == nil, let purchase = info.purchaseDate {
            let months: Int
            if let number = dict["warrantyMonths"] as? NSNumber {
                months = number.intValue
            } else if let text = dict["warrantyMonths"] as? String {
                months = Int(text) ?? 0
            } else {
                months = 0
            }
            if months > 0 {
                info.warrantyEndDate = Calendar.current.date(byAdding: .month, value: months, to: purchase)
            }
        }
        return info
    }
}


extension AIService {
    /// 智能整理：批量把未分类/杂项物品重新归类，返回 (物品ID, 建议分类)，用户确认后才执行
    static func classifyItems(_ items: [Item]) async throws -> [(UUID, String)] {
        guard !items.isEmpty else { return [] }
        let list: [[String: String]] = items.prefix(100).map { item in
            ["id": item.id.uuidString, "name": item.name, "location": item.location,
             "note": item.note, "keywords": item.keywords.joined(separator: " ")]
        }
        let listData = try JSONSerialization.data(withJSONObject: list)
        let listText = String(data: listData, encoding: .utf8) ?? "[]"
        let prompt = """
        下面是用户未分类的物品清单（JSON）。请给每件物品归类。\(categoryRule)分类总数尽量精简。\
        只返回 JSON 数组，格式 [{"id":"...","category":"分类"}]，不要其他文字。清单：\(listText)
        """
        let reply = try await chat(messages: [["role": "user", "content": prompt]])
        guard let start = reply.firstIndex(of: "["),
              let end = reply.lastIndex(of: "]"), start < end,
              let data = String(reply[start...end]).data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw AIError.parseFailed
        }
        let valid = Set(items.map(\.id))
        return array.compactMap { entry in
            guard let idText = entry["id"] as? String,
                  let id = UUID(uuidString: idText), valid.contains(id),
                  let cat = (entry["category"] as? String)?.trimmingCharacters(in: .whitespaces),
                  !cat.isEmpty, cat.count <= 6 else { return nil }
            return (id, cat)
        }
    }
}


extension AIService {
    struct AssistantReply {
        var answer: String = ""
        var itemIDs: [UUID] = []
    }

    /// AI 找物助手：基于本地物品清单对话式找物，多轮上下文由调用方传入最近几轮。
    /// 返回回答文本 + 相关物品 ID（界面渲染成可点卡片，位置大字展示）。
    static func assistantAnswer(question: String,
                                history: [(role: String, text: String)],
                                items: [Item]) async throws -> AssistantReply {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let list: [[String: String]] = items.prefix(300).map { item in
            [
                "id": item.id.uuidString,
                "name": item.name,
                "group": Categories.groupName(for: item.category),
                "category": item.category,
                "location": item.location,
                "extraLocations": item.extraLocations.joined(separator: "、"),
                "status": item.status.rawValue,
                "lentTo": item.lentTo,
                "quantity": "\(item.quantity)",
                "note": item.note,
                "keywords": item.keywords.joined(separator: " "),
                "history": item.locationHistory.suffix(3)
                    .map { "\(formatter.string(from: $0.date)) 在 \($0.location)" }
                    .joined(separator: "；"),
                "lastViewed": item.lastViewedAt.map { formatter.string(from: $0) } ?? "",
                "updated": formatter.string(from: item.updatedAt),
                "expiry": item.expiryDate.map { formatter.string(from: $0) } ?? ""
            ]
        }
        let listData = try JSONSerialization.data(withJSONObject: list)
        let listText = String(data: listData, encoding: .utf8) ?? "[]"
        let system = """
        你是 FindIt App 的找物助手。用户懒得自己翻，问你东西在哪，你基于下面的本地物品清单回答。\
        清单 JSON：\(listText)\
        规则：1) 找到就直接说位置（位置层级原样说清，如「卧室>衣柜>第二层抽屉」），借出/拿走的要说明借给谁、状态；\
        2) 问一类东西（如出国要带的）就把相关物品逐件列位置；3) 清单里没有的不要编造，明确说没记过，\
        给相近物品和它可能在的位置、最近更新过的相关记录作线索；4) 结合历史位置和上次查看时间判断，\
        位置可能变了就提醒；5) 回答简短口语化，先结论后细节，不要长篇。\
        只返回一个 JSON 对象：{"answer":"回答文字","itemIDs":["相关物品id，按相关度排序，最多8个"]}，不要其他文字。
        """
        var messages: [[String: Any]] = [["role": "system", "content": system]]
        for turn in history.suffix(6) {
            messages.append(["role": turn.role, "content": turn.text])
        }
        messages.append(["role": "user", "content": question])
        let reply = try await chat(messages: messages)
        guard let dict = extractJSONObject(reply) else { throw AIError.parseFailed }
        var result = AssistantReply()
        result.answer = (dict["answer"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let valid = Set(items.map(\.id))
        var seen = Set<UUID>()
        result.itemIDs = ((dict["itemIDs"] as? [Any]) ?? [])
            .compactMap { $0 as? String }
            .compactMap { UUID(uuidString: $0) }
            .filter { valid.contains($0) && seen.insert($0).inserted }
        if result.answer.isEmpty { throw AIError.parseFailed }
        return result
    }
}
