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

/// 分类体系：先大类兜底覆盖全部生活物品，任何东西都能归进某个大类；
/// 大类下二级子类细分，物品的 category 存子类名，大类由子类推导（兼容旧数据）。
/// 实在特殊的进「其他」，由智能整理建议新子类。
struct CategoryGroup: Identifiable {
    let name: String
    let icon: String
    let categories: [String]
    var id: String { name }
}

enum Categories {
    static let uncategorized = "未分类"

    /// 一级大类主菜单 -> 二级子类。顺序即菜单顺序。
    static let groups: [CategoryGroup] = [
        .init(name: "证件贵重", icon: "lock.shield",
              categories: ["证件", "贵重", "文件"]),
        .init(name: "数码电子", icon: "iphone",
              categories: ["电子", "数码配件"]),
        .init(name: "家居生活", icon: "house",
              categories: ["厨房用品", "卫浴用品", "清洁用品", "衣物", "季节用品", "家居杂物"]),
        .init(name: "健康护理", icon: "cross.case",
              categories: ["药品", "个护美妆"]),
        .init(name: "工作学习", icon: "briefcase",
              categories: ["文具办公", "书籍"]),
        .init(name: "家庭成员", icon: "figure.2.and.child.holdinghands",
              categories: ["宠物用品", "母婴用品"]),
        .init(name: "出行运动", icon: "figure.run",
              categories: ["运动户外", "旅行用品", "汽车用品"]),
        .init(name: "兴趣收藏", icon: "star",
              categories: ["手工DIY", "园艺", "收藏纪念", "玩具游戏"]),
        .init(name: "工具维修", icon: "wrench.and.screwdriver",
              categories: ["工具"]),
        .init(name: "其他", icon: "shippingbox",
              categories: ["其他"])
    ]

    /// 全部默认子类（由大类展开，保持精简可管理）
    static var presets: [String] { groups.flatMap(\.categories) }

    static let symbol: [String: String] = [
        "证件": "person.text.rectangle",
        "贵重": "diamond",
        "文件": "folder",
        "电子": "iphone",
        "数码配件": "cable.connector",
        "厨房用品": "fork.knife",
        "卫浴用品": "shower",
        "清洁用品": "sparkles",
        "衣物": "tshirt",
        "季节用品": "snowflake",
        "家居杂物": "shippingbox",
        "药品": "cross.case",
        "个护美妆": "face.smiling",
        "文具办公": "pencil.and.ruler",
        "书籍": "books.vertical",
        "宠物用品": "pawprint",
        "母婴用品": "figure.and.child.holdinghands",
        "运动户外": "figure.run",
        "旅行用品": "suitcase",
        "汽车用品": "car",
        "手工DIY": "scissors",
        "园艺": "leaf",
        "收藏纪念": "rosette",
        "玩具游戏": "gamecontroller",
        "工具": "wrench.and.screwdriver",
        "其他": "shippingbox",
        "未分类": "tray"
    ]

    static func icon(for category: String) -> String {
        symbol[category] ?? "tag"
    }

    /// 子类 -> 所属大类；自定义子类归「自定义」，未分类/未知归「其他」兜底
    static func groupName(for category: String) -> String {
        if category == uncategorized { return "其他" }
        for group in groups where group.categories.contains(category) {
            return group.name
        }
        return "自定义"
    }

    static func groupIcon(for groupName: String) -> String {
        if groupName == "自定义" { return "tag" }
        return groups.first { $0.name == groupName }?.icon ?? "shippingbox"
    }

    /// 给 AI 的分级分类清单：大类>子类，AI 先选大类再选子类
    static var hierarchyHint: String {
        groups.map { "\($0.name)[\($0.categories.joined(separator: "/"))]" }
            .joined(separator: "；")
    }
}


/// 无 Key 时的本地关键词归类兜底：常见物品词 -> 默认分类
enum LocalClassifier {
    static let rules: [(category: String, words: [String])] = [
        ("证件", ["护照", "身份证", "驾照", "行驶证", "户口本", "签证", "通行证", "社保卡", "银行卡", "信用卡"]),
        ("数码配件", ["充电线", "数据线", "充电头", "转接头", "手机壳", "钢化膜", "支架", "读卡器", "u盘", "移动硬盘", "内存卡", "耳机套", "表带"]),
        ("电子", ["充电器", "充电宝", "移动电源", "耳机", "手机", "平板", "电脑", "笔记本电脑", "鼠标", "键盘", "相机", "电池", "智能手表", "音箱", "路由器", "游戏机", "无人机"]),
        ("厨房用品", ["锅", "碗", "盘子", "筷子", "刀具", "菜板", "保鲜盒", "调料", "米面", "油盐", "酱油", "杯子", "水壶", "电饭煲", "空气炸锅", "烤箱", "微波炉", "餐具", "围裙", "保鲜膜", "垃圾袋"]),
        ("卫浴用品", ["毛巾", "浴巾", "牙刷", "牙膏", "洗发水", "沐浴露", "香皂", "肥皂", "卫生纸", "纸巾", "湿巾", "棉签", "剃须刀", "吹风机", "马桶", "浴帘", "拖鞋"]),
        ("清洁用品", ["洗衣液", "洗洁精", "消毒液", "清洁剂", "拖把", "扫把", "抹布", "海绵", "除霉", "管道疏通", "杀虫剂", "蚊香", "樟脑丸", "干燥剂"]),
        ("个护美妆", ["口红", "粉底", "面霜", "防晒", "面膜", "香水", "化妆", "卸妆", "洗面奶", "护手霜", "唇膏", "指甲剪", "梳子", "镜子"]),
        ("药品", ["感冒药", "退烧", "创可贴", "口罩", "酒精", "碘伏", "体温计", "维生素", "药膏", "眼药水", "止痛", "消炎", "绷带", "纱布"]),
        ("文具办公", ["笔", "本子", "笔记本", "文件夹", "订书机", "胶带纸", "便利贴", "剪刀", "尺子", "橡皮", "印章", "墨水", "打印纸", "回形针", "计算器"]),
        ("书籍", ["书", "小说", "教材", "词典", "绘本", "漫画", "杂志", "相册"]),
        ("宠物用品", ["猫粮", "狗粮", "猫砂", "牵引绳", "宠物", "猫条", "狗玩具", "鱼缸", "鸟笼"]),
        ("母婴用品", ["奶瓶", "奶粉", "尿不湿", "纸尿裤", "婴儿", "宝宝", "童车", "奶嘴", "辅食", "孕妇"]),
        ("运动户外", ["哑铃", "瑜伽垫", "帐篷", "登山", "球拍", "篮球", "足球", "游泳", "泳镜", "滑雪", "骑行", "头盔", "护膝", "跳绳", "渔具", "鱼竿"]),
        ("旅行用品", ["行李箱", "旅行包", "背包", "颈枕", "眼罩", "耳塞", "转换插头", "分装瓶", "雨伞", "雨衣", "收纳袋"]),
        ("汽车用品", ["车载", "行车记录仪", "车钥匙", "洗车", "机油", "轮胎", "座垫", "挪车", "etc", "车载充电"]),
        ("手工DIY", ["毛线", "针线", "布料", "颜料", "画笔", "手工", "模型", "乐高", "拼图胶", "热熔胶", "串珠", "刺绣"]),
        ("园艺", ["花盆", "种子", "肥料", "园艺", "喷壶", "绿植", "营养土", "修剪"]),
        ("收藏纪念", ["纪念币", "邮票", "收藏", "手办", "徽章", "奖牌", "古董", "字画", "纪念品"]),
        ("玩具游戏", ["玩具", "桌游", "扑克", "麻将", "棋", "积木", "玩偶", "娃娃"]),
        ("季节用品", ["电风扇", "暖手宝", "热水袋", "凉席", "蚊帐", "电热毯", "取暖器", "加湿器", "圣诞", "春联", "灯笼"]),
        ("衣物", ["衣服", "外套", "裤子", "鞋", "帽子", "围巾", "手套", "袜子", "羽绒服", "衬衫", "裙子", "内衣", "睡衣", "腰带", "领带"]),
        ("工具", ["螺丝刀", "扳手", "钳子", "锤子", "卷尺", "电钻", "胶带", "梯子", "工具箱", "钉子", "螺丝", "打气筒", "手电筒"]),
        ("贵重", ["金条", "金饰", "银饰", "钻石", "玉器", "手镯", "项链", "戒指", "现金", "首饰", "名表", "耳环"]),
        ("文件", ["合同", "发票", "保修卡", "说明书", "档案", "证书", "毕业证", "房产证", "资料", "病历", "体检报告"]),
        ("家居杂物", ["电池盒", "收纳盒", "挂钩", "粘钩", "蜡烛", "打火机", "火柴", "针线盒", "备用钥匙", "钥匙", "锁", "灯泡", "插排", "插座"])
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
        ],
        "数码配件": [
            .init(key: "compatible", label: "配哪台设备", icon: "iphone", placeholder: "比如：iPhone、笔记本"),
            .init(key: "spec", label: "接口/规格", icon: "cable.connector", placeholder: "比如：USB-C、快充线")
        ],
        "厨房用品": [
            .init(key: "spec", label: "规格/容量", icon: "fork.knife", placeholder: "比如：28cm、不粘锅")
        ],
        "卫浴用品": [
            .init(key: "spec", label: "规格", icon: "shower", placeholder: "比如：大号、电动")
        ],
        "清洁用品": [
            .init(key: "usage", label: "用在哪", icon: "sparkles", placeholder: "比如：厨房油污、卫生间")
        ],
        "个护美妆": [
            .init(key: "shade", label: "色号/肤质", icon: "face.smiling", placeholder: "比如：正红色、干皮")
        ],
        "文具办公": [
            .init(key: "spec", label: "规格", icon: "pencil.and.ruler", placeholder: "比如：0.5mm、A4")
        ],
        "书籍": [
            .init(key: "author", label: "作者", icon: "person", placeholder: "作者名"),
            .init(key: "lentNote", label: "借阅", icon: "book", placeholder: "借给谁了记一下")
        ],
        "宠物用品": [
            .init(key: "petName", label: "哪只宠物", icon: "pawprint", placeholder: "比如：猫主子"),
            .init(key: "flavor", label: "口味/规格", icon: "tag", placeholder: "比如：鸡肉味、成猫粮")
        ],
        "母婴用品": [
            .init(key: "babyStage", label: "适用月龄", icon: "figure.and.child.holdinghands", placeholder: "比如：6-12个月、L码")
        ],
        "运动户外": [
            .init(key: "spec", label: "规格/尺码", icon: "figure.run", placeholder: "比如：5kg、42码")
        ],
        "旅行用品": [
            .init(key: "spec", label: "规格", icon: "suitcase", placeholder: "比如：24寸、可登机")
        ],
        "汽车用品": [
            .init(key: "carModel", label: "适配车型", icon: "car", placeholder: "比如：自家车、通用")
        ],
        "手工DIY": [
            .init(key: "project", label: "在做什么", icon: "scissors", placeholder: "比如：织围巾、拼模型")
        ],
        "园艺": [
            .init(key: "plantCare", label: "养护", icon: "leaf", placeholder: "比如：喜阴、一周浇一次")
        ],
        "收藏纪念": [
            .init(key: "origin", label: "来历", icon: "rosette", placeholder: "比如：哪年在哪买的/谁送的"),
            .init(key: "valuation", label: "估值", icon: "banknote", placeholder: "比如：约5000")
        ],
        "玩具游戏": [
            .init(key: "players", label: "人数/年龄", icon: "gamecontroller", placeholder: "比如：2-4人、6岁+")
        ],
        "季节用品": [
            .init(key: "season", label: "哪个季节用", icon: "snowflake", placeholder: "夏/冬/节日"),
            .init(key: "lastUsed", label: "上次用", icon: "clock", placeholder: "比如：去年夏天")
        ],
        "家居杂物": [
            .init(key: "usage", label: "干什么用的", icon: "shippingbox", placeholder: "一句话说明用途")
        ]
    ]

    /// 无专属字段的自定义分类走通用字段
    static let genericFields: [CategoryField] = [
        .init(key: "spec", label: "规格/型号", icon: "tag", placeholder: "可选"),
        .init(key: "relatedItem", label: "关联物品", icon: "link", placeholder: "可选")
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
        case "厨房用品", "清洁用品", "卫浴用品", "个护美妆", "宠物用品", "母婴用品":
            return "这类多是消耗品，建议记过期日期和剩余量，快用完会提醒补货。"
        case "数码配件": return "配件最容易找不到，建议记清配哪台设备。"
        case "季节用品": return "换季才用的东西，记清放在哪个箱子，来年好找。"
        case "汽车用品": return "车上用的和家里备用的分开记位置。"
        case "收藏纪念": return "建议记来历和估值，贵重的考虑 Face ID 锁。"
        default: return nil
        }
    }

    static func fields(for category: String) -> [CategoryField] {
        fields[category] ?? genericFields
    }
}
