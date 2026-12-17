import Foundation

enum MediaKind: String, Codable {
    case photo
    case video
}

struct MediaRef: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var kind: MediaKind
    var filename: String
}

struct Item: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var location: String = ""
    var note: String = ""
    var category: String = "其他"
    var keywords: [String] = []
    var media: [MediaRef] = []
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var cover: MediaRef? { media.first }

    enum CodingKeys: String, CodingKey {
        case id, name, location, note, category, keywords, media, createdAt, updatedAt
    }

    init(id: UUID = UUID(), name: String, location: String = "", note: String = "",
         category: String = "其他", keywords: [String] = [], media: [MediaRef] = [],
         createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id; self.name = name; self.location = location; self.note = note
        self.category = category; self.keywords = keywords; self.media = media
        self.createdAt = createdAt; self.updatedAt = updatedAt
    }

    /// 兼容旧版 JSON（没有 keywords 字段）
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        location = try c.decodeIfPresent(String.self, forKey: .location) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "其他"
        keywords = try c.decodeIfPresent([String].self, forKey: .keywords) ?? []
        media = try c.decodeIfPresent([MediaRef].self, forKey: .media) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

enum ItemSort: String, CaseIterable, Identifiable {
    case recent = "最近更新"
    case created = "最近添加"
    case name = "名称"
    var id: String { rawValue }
}

enum Categories {
    static let presets = ["证件", "电子", "衣物", "工具", "药品", "贵重", "文件", "其他"]
    static let symbol: [String: String] = [
        "证件": "person.text.rectangle",
        "电子": "iphone",
        "衣物": "tshirt",
        "工具": "wrench.and.screwdriver",
        "药品": "cross.case",
        "贵重": "diamond",
        "文件": "folder",
        "其他": "shippingbox"
    ]
    static func icon(for category: String) -> String {
        symbol[category] ?? "tag"
    }
}
