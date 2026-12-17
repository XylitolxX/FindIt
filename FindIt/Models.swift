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

enum ItemStatus: String, Codable, CaseIterable, Identifiable {
    case inPlace = "在原位"
    case lentOut = "借出"
    case takenAway = "拿走"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .inPlace: return "checkmark.circle"
        case .lentOut: return "person.crop.circle.badge.clock"
        case .takenAway: return "bag"
        }
    }
}

struct LocationRecord: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var location: String
    var date: Date = Date()
    var note: String = ""
}

struct Item: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var location: String = ""
    var note: String = ""
    var category: String = "其他"
    var keywords: [String] = []
    var media: [MediaRef] = []
    var status: ItemStatus = .inPlace
    var lentTo: String = ""
    var expiryDate: Date?
    var purchaseDate: Date?
    var warrantyEndDate: Date?
    /// 照片标注点（相对封面照片的 0-1 坐标），nil = 未标注
    var markerX: Double?
    var markerY: Double?
    var quantity: Int = 1
    var extraLocations: [String] = []
    var locationHistory: [LocationRecord] = []
    var lastViewedAt: Date?
    var viewCount: Int = 0
    var isConsumable: Bool = false
    var remainingPercent: Int = 100
    var unit: String = ""
    var isDraft: Bool = false
    /// 类别专属字段（剂量/证件尾号/配件/估值等），键见 CategorySchema
    var extraFields: [String: String] = [:]
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var cover: MediaRef? { media.first }

    enum CodingKeys: String, CodingKey {
        case id, name, location, note, category, keywords, media, status, lentTo, expiryDate, purchaseDate, warrantyEndDate, markerX, markerY, quantity, extraLocations, locationHistory, lastViewedAt, viewCount, isConsumable, remainingPercent, unit, isDraft, extraFields, createdAt, updatedAt
    }

    init(id: UUID = UUID(), name: String, location: String = "", note: String = "",
         category: String = "其他", keywords: [String] = [], media: [MediaRef] = [],
         status: ItemStatus = .inPlace, lentTo: String = "",
         expiryDate: Date? = nil, purchaseDate: Date? = nil, warrantyEndDate: Date? = nil,
         markerX: Double? = nil, markerY: Double? = nil,
         quantity: Int = 1, extraLocations: [String] = [],
         locationHistory: [LocationRecord] = [], lastViewedAt: Date? = nil,
         viewCount: Int = 0, isConsumable: Bool = false, remainingPercent: Int = 100,
         unit: String = "", isDraft: Bool = false, extraFields: [String: String] = [:],
         createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id; self.name = name; self.location = location; self.note = note
        self.category = category; self.keywords = keywords; self.media = media
        self.status = status; self.lentTo = lentTo
        self.expiryDate = expiryDate; self.purchaseDate = purchaseDate
        self.warrantyEndDate = warrantyEndDate
        self.markerX = markerX; self.markerY = markerY
        self.quantity = quantity; self.extraLocations = extraLocations
        self.locationHistory = locationHistory; self.lastViewedAt = lastViewedAt
        self.viewCount = viewCount; self.isConsumable = isConsumable
        self.remainingPercent = remainingPercent; self.unit = unit; self.isDraft = isDraft
        self.extraFields = extraFields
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
        status = try c.decodeIfPresent(ItemStatus.self, forKey: .status) ?? .inPlace
        lentTo = try c.decodeIfPresent(String.self, forKey: .lentTo) ?? ""
        expiryDate = try c.decodeIfPresent(Date.self, forKey: .expiryDate)
        purchaseDate = try c.decodeIfPresent(Date.self, forKey: .purchaseDate)
        warrantyEndDate = try c.decodeIfPresent(Date.self, forKey: .warrantyEndDate)
        markerX = try c.decodeIfPresent(Double.self, forKey: .markerX)
        markerY = try c.decodeIfPresent(Double.self, forKey: .markerY)
        quantity = try c.decodeIfPresent(Int.self, forKey: .quantity) ?? 1
        extraLocations = try c.decodeIfPresent([String].self, forKey: .extraLocations) ?? []
        locationHistory = try c.decodeIfPresent([LocationRecord].self, forKey: .locationHistory) ?? []
        lastViewedAt = try c.decodeIfPresent(Date.self, forKey: .lastViewedAt)
        viewCount = try c.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
        isConsumable = try c.decodeIfPresent(Bool.self, forKey: .isConsumable) ?? false
        remainingPercent = try c.decodeIfPresent(Int.self, forKey: .remainingPercent) ?? 100
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
        isDraft = try c.decodeIfPresent(Bool.self, forKey: .isDraft) ?? false
        extraFields = try c.decodeIfPresent([String: String].self, forKey: .extraFields) ?? [:]
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

extension Item {
    var isExpired: Bool {
        guard let expiryDate else { return false }
        return expiryDate < Calendar.current.startOfDay(for: Date())
    }
    var expiresSoon: Bool {
        guard let expiryDate, !isExpired else { return false }
        return expiryDate.timeIntervalSinceNow < 30 * 24 * 3600
    }
    var isLowStock: Bool { isConsumable && remainingPercent <= 20 }
    /// 位置层级：房间 > 柜子 > 抽屉/盒子，兼容扁平文字（无分隔符时整串算房间层）
    var locationParts: [String] {
        location.split(whereSeparator: { ">／/·".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
    var room: String { locationParts.first ?? "" }
    var allLocations: [String] { ([location] + extraLocations).filter { !$0.isEmpty } }
    var warrantyExpired: Bool {
        guard let warrantyEndDate else { return false }
        return warrantyEndDate < Calendar.current.startOfDay(for: Date())
    }
}

enum ItemSort: String, CaseIterable, Identifiable {
    case recent = "最近更新"
    case created = "最近添加"
    case name = "名称"
    case frequent = "常用靠前"
    var id: String { rawValue }
}

enum Categories {
    static let uncategorized = "未分类"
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


/// 无 Key 时的本地关键词归类兜底：常见物品词 -> 默认分类
enum LocalClassifier {
    static let rules: [(category: String, words: [String])] = [
        ("证件", ["护照", "身份证", "驾照", "行驶证", "户口本", "签证", "通行证", "社保卡", "银行卡", "信用卡"]),
        ("电子", ["充电器", "充电线", "数据线", "耳机", "手机", "平板", "电脑", "笔记本", "鼠标", "键盘", "相机", "电池", "移动电源", "充电宝", "手表", "音箱", "路由器", "u盘", "硬盘"]),
        ("衣物", ["衣服", "外套", "裤子", "鞋", "帽子", "围巾", "手套", "袜子", "羽绒服", "衬衫", "裙子"]),
        ("工具", ["螺丝刀", "扳手", "钳子", "锤子", "卷尺", "电钻", "胶带", "剪刀", "梯子", "工具箱"]),
        ("药品", ["药", "维生素", "感冒", "退烧", "创可贴", "口罩", "酒精", "碘伏", "体温计"]),
        ("贵重", ["金", "银", "钻", "玉", "手镯", "项链", "戒指", "现金", "首饰", "名表"]),
        ("文件", ["合同", "发票", "保修卡", "说明书", "档案", "证书", "毕业证", "房产证", "文件", "资料"])
    ]

    static func classify(name: String, note: String = "", keywords: [String] = []) -> String? {
        let text = (name + " " + note + " " + keywords.joined(separator: " ")).lowercased()
        for rule in rules {
            if rule.words.contains(where: { text.contains($0.lowercased()) }) {
                return rule.category
            }
        }
        return nil
    }
}


/// 按类别定制的专属字段与菜单：添加/编辑时只显示当前类别相关字段
struct CategoryField: Identifiable {
    let key: String
    let label: String
    let icon: String
    let placeholder: String
    var id: String { key }
}

enum CategorySchema {
    static let fields: [String: [CategoryField]] = [
        "药品": [
            .init(key: "dosage", label: "剂量/用法", icon: "pills", placeholder: "比如：一次1片，一天2次"),
            .init(key: "indication", label: "治什么", icon: "cross.case", placeholder: "比如：退烧、过敏")
        ],
        "证件": [
            .init(key: "idTail", label: "号码尾号", icon: "number", placeholder: "只记尾号4位，安全"),
            .init(key: "issuer", label: "签发地/机构", icon: "building.columns", placeholder: "比如：上海公安局")
        ],
        "电子": [
            .init(key: "accessories", label: "配件", icon: "cable.connector", placeholder: "比如：充电线在抽屉、耳机盒"),
            .init(key: "serialTail", label: "序列号尾号", icon: "barcode", placeholder: "保修查询用")
        ],
        "贵重": [
            .init(key: "valuation", label: "估值", icon: "banknote", placeholder: "比如：约2万"),
            .init(key: "insurance", label: "保险", icon: "shield.lefthalf.filled", placeholder: "比如：已投保，保单在文件柜")
        ],
        "衣物": [
            .init(key: "season", label: "季节", icon: "sun.max", placeholder: "春/夏/秋/冬"),
            .init(key: "size", label: "尺码", icon: "ruler", placeholder: "比如：L、42码")
        ],
        "工具": [
            .init(key: "spec", label: "规格", icon: "wrench.and.screwdriver", placeholder: "比如：十字3mm、12V")
        ],
        "文件": [
            .init(key: "relatedItem", label: "关联物品", icon: "link", placeholder: "比如：冰箱的发票保修卡"),
            .init(key: "docType", label: "文件类型", icon: "doc.text", placeholder: "合同/发票/保修卡/说明书")
        ]
    ]

    /// 类别提示：该类别默认打开哪些通用模块
    static func hint(for category: String) -> String? {
        switch category {
        case "药品": return "药品建议填过期日期和剩余量，快过期会提醒。"
        case "证件": return "证件建议填有效期（过期日期），并在设置开 Face ID 锁只锁证件和贵重。"
        case "电子": return "电子产品建议记保修到期和配件位置，借出记得标记。"
        case "贵重": return "贵重物品建议记估值和保险，Face ID 锁保护。"
        case "工具": return "工具借出去记得标记借出状态。"
        case "文件": return "票据文件建议关联到对应物品，保修到期会提醒。"
        default: return nil
        }
    }

    static func fields(for category: String) -> [CategoryField] {
        fields[category] ?? []
    }
}
