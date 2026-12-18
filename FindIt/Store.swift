import Combine
import Foundation
import UIKit

@MainActor
final class Store: ObservableObject {
    @Published var items: [Item] = []
    @Published var manualLocations: [String] = []
    @Published var customCategories: [String] = []

    private var fileURL: URL
    private var locationsURL: URL
    private var categoriesURL: URL
    private(set) var mediaDir: URL

    init() {
        // 当前用户的独立目录（首次启动先迁移旧单用户数据）
        let dir = UserStore.currentDirectory()
        fileURL = dir.appendingPathComponent("findit.json")
        locationsURL = dir.appendingPathComponent("locations.json")
        categoriesURL = dir.appendingPathComponent("categories.json")
        mediaDir = dir.appendingPathComponent("Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
        load()
        loadLocations()
        loadCategories()
    }

    /// 切换用户：换目录重读物品/位置/分类，媒体目录随之隔离
    func reload(directory dir: URL) {
        fileURL = dir.appendingPathComponent("findit.json")
        locationsURL = dir.appendingPathComponent("locations.json")
        categoriesURL = dir.appendingPathComponent("categories.json")
        mediaDir = dir.appendingPathComponent("Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
        items = []
        manualLocations = []
        customCategories = []
        load()
        loadLocations()
        loadCategories()
    }

    func mediaURL(_ ref: MediaRef) -> URL {
        mediaDir.appendingPathComponent(ref.filename)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([Item].self, from: data) {
            items = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(items) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    /// 写入一张照片（自动压缩），返回引用
    func savePhoto(_ image: UIImage) -> MediaRef? {
        let resized = image.resized(maxDimension: 2048)
        guard let data = resized.jpegData(compressionQuality: 0.85) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: mediaDir.appendingPathComponent(name), options: .atomic)
            return MediaRef(kind: .photo, filename: name)
        } catch {
            return nil
        }
    }

    /// 把选中的视频文件拷进沙盒
    func saveVideo(from source: URL) -> MediaRef? {
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        let name = UUID().uuidString + "." + ext
        let dest = mediaDir.appendingPathComponent(name)
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: source, to: dest)
            return MediaRef(kind: .video, filename: name)
        } catch {
            return nil
        }
    }

    func add(_ item: Item) {
        items.insert(item, at: 0)
        save()
        ReminderService.schedule(for: item)
    }

    // MARK: 常用位置（历史沉淀 + 手动管理）

    /// 常用位置：手动添加的在前，其余按历史使用次数排序
    var commonLocations: [String] {
        var counts: [String: Int] = [:]
        for item in items where !item.location.isEmpty {
            counts[item.location, default: 0] += 1
        }
        let history = counts.sorted { $0.value > $1.value }.map { $0.key }
        var result: [String] = []
        for loc in manualLocations + history where !result.contains(loc) {
            result.append(loc)
        }
        return result
    }

    func addManualLocation(_ location: String) {
        let loc = location.trimmingCharacters(in: .whitespaces)
        guard !loc.isEmpty, !manualLocations.contains(loc) else { return }
        manualLocations.append(loc)
        saveLocations()
    }

    func removeManualLocation(_ location: String) {
        manualLocations.removeAll { $0 == location }
        saveLocations()
    }

    private func loadLocations() {
        guard let data = try? Data(contentsOf: locationsURL),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else { return }
        manualLocations = decoded
    }

    private func saveLocations() {
        if let data = try? JSONEncoder().encode(manualLocations) {
            try? data.write(to: locationsURL, options: .atomic)
        }
    }

    /// 同名物品（重复提醒用），排除自身
    func duplicates(of name: String, excluding id: UUID?) -> [Item] {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        return items.filter {
            $0.id != id && $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    /// 某个位置/收纳盒里的物品（扫码查看用）
    func items(atLocation location: String) -> [Item] {
        let loc = location.trimmingCharacters(in: .whitespaces)
        return items.filter { item in
            item.allLocations.contains {
                $0.localizedCaseInsensitiveCompare(loc) == .orderedSame
                    || $0.localizedCaseInsensitiveContains(loc)
            }
        }
    }

    func update(_ item: Item) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.updatedAt = Date()
        // 删除被移除的媒体文件
        let kept = Set(updated.media.map(\.filename))
        for old in items[idx].media where !kept.contains(old.filename) {
            try? FileManager.default.removeItem(at: mediaURL(old))
        }
        items[idx] = updated
        save()
        ReminderService.schedule(for: updated)
    }

    /// 联网恢复合并：同 ID 替换（保留服务器的 updatedAt，不触发媒体删除）、新件插入
    func applySynced(_ item: Item) {
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx] = item
        } else {
            items.insert(item, at: 0)
        }
        save()
        ReminderService.schedule(for: item)
    }

    func delete(_ item: Item) {
        for ref in item.media {
            try? FileManager.default.removeItem(at: mediaURL(ref))
        }
        items.removeAll { $0.id == item.id }
        save()
        ReminderService.cancel(for: item)
    }

    func delete(at offsets: IndexSet, in list: [Item]) {
        for index in offsets {
            delete(list[index])
        }
    }

    var totalMediaCount: Int { items.reduce(0) { $0 + $1.media.count } }

    var mediaBytes: Int64 {
        var total: Int64 = 0
        for item in items {
            for ref in item.media {
                let attrs = try? FileManager.default.attributesOfItem(atPath: mediaURL(ref).path)
                total += (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            }
        }
        return total
    }
}

extension UIImage {
    func resized(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}


extension Store {
    /// 记录查看（常用靠前排序用），不改 updatedAt
    func touchViewed(_ id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].lastViewedAt = Date()
        items[idx].viewCount += 1
        save()
    }

    var rooms: [String] {
        var seen: [String] = []
        for item in items where !item.room.isEmpty && !seen.contains(item.room) {
            seen.append(item.room)
        }
        return seen.sorted()
    }

    var drafts: [Item] { items.filter(\.isDraft) }
}


extension Store {
    /// 全部可用分类：默认精简类 + 用户/AI 新增类（去重）
    var allCategories: [String] {
        var result: [String] = []
        for cat in Categories.presets + customCategories where !result.contains(cat) {
            result.append(cat)
        }
        return result
    }

    func categoryCount(_ category: String) -> Int {
        items.filter { $0.category == category }.count
    }

    /// 常用分类靠前（按件数降序），空分类隐藏——筛选条和编辑页用
    var usedCategoriesByFrequency: [String] {
        allCategories
            .filter { categoryCount($0) > 0 }
            .sorted { categoryCount($0) > categoryCount($1) }
    }

    /// 编辑页分类顺序：用过的靠前，其余默认类在后
    var categoriesForPicker: [String] {
        let used = usedCategoriesByFrequency
        return used + allCategories.filter { !used.contains($0) }
    }

    func addCategory(_ category: String) {
        let cat = category.trimmingCharacters(in: .whitespaces)
        guard !cat.isEmpty, cat.count <= 8, !allCategories.contains(cat) else { return }
        customCategories.append(cat)
        saveCategories()
    }

    /// 改名：物品同步迁移
    func renameCategory(_ old: String, to new: String) {
        let target = new.trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty, old != target else { return }
        if allCategories.contains(target) {
            mergeCategory(old, into: target)
            return
        }
        if let idx = customCategories.firstIndex(of: old) {
            customCategories[idx] = target
        } else {
            // 默认类改名 = 新建自定义类并迁移，默认类本身保留但变空自动隐藏
            customCategories.append(target)
        }
        migrateItems(from: old, to: target)
        saveCategories()
    }

    /// 合并：from 的物品全部移入 into，from 若是自定义类则移除
    func mergeCategory(_ from: String, into: String) {
        guard from != into else { return }
        addCategory(into)
        migrateItems(from: from, to: into)
        customCategories.removeAll { $0 == from }
        saveCategories()
    }

    /// 删除分类：物品移到指定分类（默认未分类），自定义类移除；默认类删除只迁移物品（空类自动隐藏）
    func deleteCategory(_ category: String, moveTo target: String = Categories.uncategorized) {
        if target != Categories.uncategorized { addCategory(target) }
        migrateItems(from: category, to: target)
        customCategories.removeAll { $0 == category }
        saveCategories()
    }

    private func migrateItems(from old: String, to new: String) {
        var changed = false
        for idx in items.indices where items[idx].category == old {
            items[idx].category = new
            items[idx].updatedAt = Date()
            changed = true
        }
        if changed { save() }
    }

    private func loadCategories() {
        guard let data = try? Data(contentsOf: categoriesURL),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else { return }
        customCategories = decoded
    }

    private func saveCategories() {
        if let data = try? JSONEncoder().encode(customCategories) {
            try? data.write(to: categoriesURL, options: .atomic)
        }
    }

    /// 近义/重复分类建议（本地判断）：一个包含另一个，或共享前两字
    var similarCategoryPairs: [(String, String)] {
        let cats = allCategories.filter { categoryCount($0) > 0 || customCategories.contains($0) }
        var pairs: [(String, String)] = []
        for i in cats.indices {
            for j in cats.indices where j > i {
                let a = cats[i], b = cats[j]
                let similar = a.contains(b) || b.contains(a)
                    || (a.count >= 2 && b.count >= 2 && a.prefix(2) == b.prefix(2))
                if similar { pairs.append((a, b)) }
            }
        }
        return pairs
    }
}
