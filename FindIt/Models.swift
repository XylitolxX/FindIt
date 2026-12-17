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
    var media: [MediaRef] = []
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var cover: MediaRef? { media.first }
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
