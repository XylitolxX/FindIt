import SwiftUI
import UIKit
import UserNotifications
import CoreImage.CIFilterBuiltins

// MARK: - 深链路由（小组件 / 快捷指令 / 二维码）

enum AppAction: Equatable {
case add
case batch
case scan
case search
case voice
case box(String)
}

@MainActor
final class AppRouter: ObservableObject {
static let shared = AppRouter()
@Published var pending: AppAction?

func handle(url: URL) {
guard url.scheme == "findit" else { return}
switch url.host {
case "add": pending = .add
case "batch": pending = .batch
case "scan": pending = .scan
case "search": pending = .search
case "voice": pending = .voice
case "box":
let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
let loc = comps?.queryItems?.first(where: { $0.name == "location"})?.value ?? ""
if !loc.isEmpty { pending = .box(loc)}
default: break
}
}

nonisolated static func boxURL(location: String) -> String {
var comps = URLComponents()
comps.scheme = "findit"
comps.host = "box"
comps.queryItems = [URLQueryItem(name: "location", value: location)]
return comps.string ?? "findit://box"
}

nonisolated static func parseBoxPayload(_ payload: String) -> String? {
let text = payload.trimmingCharacters(in:.whitespacesAndNewlines)
if let url = URL(string: text), url.scheme == "findit", url.host == "box" {
let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
return comps?.queryItems?.first(where: { $0.name == "location"})?.value
}
// 不是FindIt 二维码就把内容本身当位置名
return text.isEmpty ? nil : text
}
}

// MARK: - 本地通知（过期 / 保修到期）

enum ReminderService {
static func requestAuthorizationIfNeeded() {
UNUserNotificationCenter.current().requestAuthorization(options: [.alert,.sound,.badge]) { _, _ in}
}

static func schedule(for item: Item) {
cancel(for: item)
var jobs: [(id: String, date: Date, title: String, body: String)] = []
if let expiry = item.expiryDate {
jobs.append(("expiry-\(item.id.uuidString)", expiry,
"物品快过期", "「\(item.name)」\(dateText(expiry))过期，放在\(item.location.isEmpty ? "未记位置" : item.location)。"))
if let early = Calendar.current.date(byAdding:.day, value: -7, to: expiry) {
jobs.append(("expiry7-\(item.id.uuidString)", early,
"物品一周后过期", "「\(item.name)」还有一周过期，记得用掉或处理。"))
}
}
if let warranty = item.warrantyEndDate {
jobs.append(("warranty-\(item.id.uuidString)", warranty,
"保修到期", "「\(item.name)」保修\(dateText(warranty))到期。"))
if let early = Calendar.current.date(byAdding:.day, value: -30, to: warranty) {
jobs.append(("warranty30-\(item.id.uuidString)", early,
"保修一个月后到期", "「\(item.name)」保修还有一个月到期，有问题趁早送修。"))
}
}
guard !jobs.isEmpty else { return}
requestAuthorizationIfNeeded()
let center = UNUserNotificationCenter.current()
for job in jobs where job.date > Date() {
let content = UNMutableNotificationContent()
content.title = job.title
content.body = job.body
content.sound = .default
var comps = Calendar.current.dateComponents([.year,.month,.day], from: job.date)
comps.hour = 9
comps.minute = 0
let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
center.add(UNNotificationRequest(identifier: job.id, content: content, trigger: trigger))
}
}

static func cancel(for item: Item) {
let ids = ["expiry-", "expiry7-", "warranty-", "warranty30-"].map { $0 + item.id.uuidString}
UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
}

private static func dateText(_ date: Date) -> String {
date.formatted(date:.abbreviated, time:.omitted)
}
}

// MARK: - 搬家模式清单导出

enum ExportService {
/// 生成导出文件夹：清单.txt + 清单.csv + 照片/（媒体副本）。返回文件夹 URL。
@MainActor
static func makeExport(store: Store) -> URL? {
let fm = FileManager.default
let stamp = Date().formatted(.dateTime.year().month().day().hour().minute())
.replacingOccurrences(of: "/", with: "-")
.replacingOccurrences(of: ":", with: "-")
.replacingOccurrences(of: " ", with: "-")
let dir = fm.temporaryDirectory.appendingPathComponent("FindIt 清单-\(stamp)", isDirectory: true)
let photoDir = dir.appendingPathComponent("照片", isDirectory: true)
do {
try fm.createDirectory(at: photoDir, withIntermediateDirectories: true)
} catch {
return nil
}

let sorted = store.items.sorted {
($0.location, $0.name) < ($1.location, $1.name)
}
var text = "FindIt 清单（\(sorted.count) 件）导出于 \(Date().formatted(date:.abbreviated, time:.shortened))\n\n"
var csv = "物品,位置,分类,状态,借给谁,过期日期,购买日期,保修到期,备注,照片文件\n"
for item in sorted {
var photoNames: [String] = []
for (index, ref) in item.media.enumerated() {
let ext = (ref.filename as NSString).pathExtension
let name = "\(safeName(item.name))-\(index + 1).\(ext)"
let dest = photoDir.appendingPathComponent(name)
if (try? fm.copyItem(at: store.mediaURL(ref), to: dest)) != nil {
photoNames.append(name)
}
}
text += "\(item.location.isEmpty ? "未记位置" : item.location)"
if item.status != .inPlace {
text += "（\(item.status.rawValue)\(item.lentTo.isEmpty ? "" : "：" + item.lentTo)）"
}
text += "\n"
if !item.note.isEmpty { text += " 备注：\(item.note)\n"}
if let expiry = item.expiryDate {
text += " 过期：\(expiry.formatted(date:.abbreviated, time:.omitted))\n"
}
if let warranty = item.warrantyEndDate {
text += " 保修到期：\(warranty.formatted(date:.abbreviated, time:.omitted))\n"
}
if !photoNames.isEmpty { text += " 照片：\(photoNames.joined(separator: "、"))\n"}

csv += [
item.name, item.location, item.category, item.status.rawValue, item.lentTo,
item.expiryDate.map { $0.formatted(.iso8601.year().month().day())} ?? "",
item.purchaseDate.map { $0.formatted(.iso8601.year().month().day())} ?? "",
item.warrantyEndDate.map { $0.formatted(.iso8601.year().month().day())} ?? "",
item.note, photoNames.joined(separator: ";")
].map(csvField).joined(separator: ",") + "\n"
}
try? text.write(to: dir.appendingPathComponent("清单.txt"), atomically: true, encoding:.utf8)
// CSV 带 BOM，Excel 打开中文不乱码
try? ("\u{FEFF}" + csv).write(to: dir.appendingPathComponent("清单.csv"),
atomically: true, encoding:.utf8)
return dir
}

private static func safeName(_ name: String) -> String {
let bad = CharacterSet(charactersIn: "/\\:*?\"<>|")
let cleaned = name.components(separatedBy: bad).joined(separator: "-")
return cleaned.isEmpty ? "物品" : cleaned
}

private static func csvField(_ value: String) -> String {
if value.contains(",") || value.contains("\"") || value.contains("\n") {
return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}
return value
}
}

// MARK: - 二维码生成

enum QRCode {
static func image(for payload: String, size: CGFloat = 720) -> UIImage? {
let filter = CIFilter.qrCodeGenerator()
filter.message = Data(payload.utf8)
filter.correctionLevel = "M"
guard let output = filter.outputImage else { return nil}
let scale = size / output.extent.width
let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
let context = CIContext()
guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil}
return UIImage(cgImage: cg)
}

/// 带位置名的标签图，打印/保存贴箱子上
static func labelImage(location: String) -> UIImage? {
guard let qr = image(for: AppRouter.boxURL(location: location)) else { return nil}
let size = CGSize(width: 760, height: 940)
let renderer = UIGraphicsImageRenderer(size: size)
return renderer.image { _ in
UIColor.white.setFill()
UIRectFill(CGRect(origin:.zero, size: size))
qr.draw(in: CGRect(x: 20, y: 20, width: 720, height: 720))
let title = location as NSString
let attrs: [NSAttributedString.Key: Any] = [
.font: UIFont.boldSystemFont(ofSize: 56),
.foregroundColor: UIColor.black
]
let titleSize = title.size(withAttributes: attrs)
title.draw(at: CGPoint(x: (size.width - titleSize.width) / 2, y: 770),
withAttributes: attrs)
let sub = "FindIt · 扫码看里面有什么" as NSString
let subAttrs: [NSAttributedString.Key: Any] = [
.font: UIFont.systemFont(ofSize: 30),
.foregroundColor: UIColor.gray
]
let subSize = sub.size(withAttributes: subAttrs)
sub.draw(at: CGPoint(x: (size.width - subSize.width) / 2, y: 855),
withAttributes: subAttrs)
}
}
}

// MARK: - 分享面板

struct ShareSheet: UIViewControllerRepresentable {
let items: [Any]

func makeUIViewController(context: Context) -> UIActivityViewController {
UIActivityViewController(activityItems: items, applicationActivities: nil)
}

func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

extension ReminderService {
    /// 消耗品低量补货提醒（更新剩余量时触发，立即通知一次）
    static func notifyLowStock(_ item: Item) {
        guard item.isLowStock else { return }
        requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = "该补货了"
        content.body = "「\(item.name)」只剩约 \(item.remainingPercent)%\(item.unit.isEmpty ? "" : "（\(item.unit)）")，放在\(item.location.isEmpty ? "未记位置" : item.location)。"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "lowstock-\(item.id.uuidString)",
                                  content: content, trigger: trigger))
    }
}

// MARK: - 数据备份导出 / 导入（JSON + 媒体文件夹，侧载重装恢复）

enum BackupService {
    struct Manifest: Codable {
        var app: String = "FindIt"
        var version: Int = 2
        var exportedAt: Date = Date()
        var itemCount: Int = 0
        // v2 新增：头像/昵称/调色主题（全部可选，旧备份没有这些字段也能导入；AI Key 不导出）
        var nickname: String?
        var hasAvatar: Bool?
        var appearance: String?
        var themePreset: String?
        var themeBrand: String?
        var themeHeroEnd: String?
        var themeButton: String?
        var themeAccent: String?
        var themeCategoryScheme: String?
        var themeGlow: Double?
        var themeCorner: Double?
        var themeShadow: Double?
        // v3 新增：所属用户（多用户备份对应恢复；旧备份没有就归当前用户）
        var userID: String?
    }

    /// 当前头像/昵称/主题快照（本地导出与 WebDAV 共用）
    @MainActor
    static func currentManifest(itemCount: Int) -> Manifest {
        var manifest = Manifest()
        manifest.itemCount = itemCount
        manifest.nickname = ProfileSettings.shared.nickname
        manifest.hasAvatar = ProfileSettings.shared.avatarImage != nil
        manifest.appearance = ThemeSettings.shared.appearanceRaw
        manifest.userID = UserManager.shared.currentID.uuidString
        let theme = ThemeSettings.shared
        manifest.themePreset = theme.presetName
        manifest.themeBrand = theme.brandHex
        manifest.themeHeroEnd = theme.heroEndHex
        manifest.themeButton = theme.buttonHex
        manifest.themeAccent = theme.accentHex
        manifest.themeCategoryScheme = theme.categorySchemeRaw
        manifest.themeGlow = theme.glowIntensity
        manifest.themeCorner = theme.cardCorner
        manifest.themeShadow = theme.shadowIntensity
        return manifest
    }

    /// 恢复头像/昵称/主题；旧备份 manifest 没这些字段就跳过，不动现有设置
    @MainActor
    static func applyManifest(_ manifest: Manifest, avatarData: Data?) {
        if let nickname = manifest.nickname {
            ProfileSettings.shared.nickname = nickname
        }
        if let hasAvatar = manifest.hasAvatar {
            if hasAvatar, let avatarData, let image = UIImage(data: avatarData) {
                ProfileSettings.shared.setAvatar(image)
            } else if !hasAvatar {
                ProfileSettings.shared.removeAvatar()
            }
        }
        if let appearance = manifest.appearance,
           AppearanceMode(rawValue: appearance) != nil {
            ThemeSettings.shared.appearanceRaw = appearance
        }
        let theme = ThemeSettings.shared
        if let value = manifest.themePreset { theme.presetName = value }
        if let value = manifest.themeBrand { theme.brandHex = value }
        if let value = manifest.themeHeroEnd { theme.heroEndHex = value }
        if let value = manifest.themeButton { theme.buttonHex = value }
        if let value = manifest.themeAccent { theme.accentHex = value }
        if let value = manifest.themeCategoryScheme { theme.categorySchemeRaw = value }
        if let value = manifest.themeGlow { theme.glowIntensity = value }
        if let value = manifest.themeCorner { theme.cardCorner = value }
        if let value = manifest.themeShadow { theme.shadowIntensity = value }
    }

    /// 导出文件夹：backup.json + manifest.json（头像昵称主题）+ avatar.jpg + Media/ 媒体副本
    @MainActor
    static func makeBackup(store: Store) -> URL? {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("FindIt 备份", isDirectory: true)
        let mediaDir = dir.appendingPathComponent("Media", isDirectory: true)
        try? fm.removeItem(at: dir)
        do {
            try fm.createDirectory(at: mediaDir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(store.items).write(to: dir.appendingPathComponent("backup.json"))
            let manifest = currentManifest(itemCount: store.items.count)
            try encoder.encode(manifest).write(to: dir.appendingPathComponent("manifest.json"))
            if let avatarData = ProfileSettings.shared.avatarJPEGData() {
                try? avatarData.write(to: dir.appendingPathComponent("avatar.jpg"))
            }
            for item in store.items {
                for ref in item.media {
                    let dest = mediaDir.appendingPathComponent(ref.filename)
                    if !fm.fileExists(atPath: dest.path) {
                        try? fm.copyItem(at: store.mediaURL(ref), to: dest)
                    }
                }
            }
            return dir
        } catch {
            return nil
        }
    }

    /// 从备份文件夹导入：合并（同 ID 覆盖、媒体拷回沙盒），返回导入件数
    @MainActor
    static func importBackup(from folder: URL, store: Store) -> Int? {
        let fm = FileManager.default
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("backup.json")) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let imported = try? decoder.decode([Item].self, from: data) else { return nil }
        let sourceMedia = folder.appendingPathComponent("Media", isDirectory: true)
        for item in imported {
            for ref in item.media {
                let dest = store.mediaURL(ref)
                if !fm.fileExists(atPath: dest.path) {
                    try? fm.copyItem(at: sourceMedia.appendingPathComponent(ref.filename), to: dest)
                }
            }
            if store.items.contains(where: { $0.id == item.id }) {
                store.update(item)
            } else {
                store.add(item)
            }
        }
        // 头像/昵称/主题（旧备份没有 manifest 或字段为空就跳过）
        if let manifestData = try? Data(
            contentsOf: folder.appendingPathComponent("manifest.json")),
           let manifest = try? decoder.decode(Manifest.self, from: manifestData) {
            let avatarData = try? Data(
                contentsOf: folder.appendingPathComponent("avatar.jpg"))
            applyManifest(manifest, avatarData: avatarData)
        }
        return imported.count
    }
}


extension BackupService {
    /// 全部用户备份：users.json + Users/<用户ID>/（backup.json/manifest/avatar/Media）
    @MainActor
    static func makeAllUsersBackup(store: Store) -> URL? {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FindIt 全部用户备份", isDirectory: true)
        try? fm.removeItem(at: dir)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let users = UserManager.shared.users
            try encoder.encode(users).write(to: dir.appendingPathComponent("users.json"))
            for user in users {
                let userDir = dir.appendingPathComponent("Users", isDirectory: true)
                    .appendingPathComponent(user.id.uuidString, isDirectory: true)
                let mediaDir = userDir.appendingPathComponent("Media", isDirectory: true)
                try fm.createDirectory(at: mediaDir, withIntermediateDirectories: true)
                let srcDir = UserStore.directory(for: user.id)
                let isCurrent = user.id == UserManager.shared.currentID
                // 物品：当前用户用内存里的，其余读他目录的 findit.json
                let items: [Item]
                if isCurrent {
                    items = store.items
                } else if let data = try? Data(
                    contentsOf: srcDir.appendingPathComponent("findit.json")) {
                    let decoder = JSONDecoder()
                    decoder.dateDecodingStrategy = .iso8601
                    items = (try? decoder.decode([Item].self, from: data)) ?? []
                } else {
                    items = []
                }
                try encoder.encode(items).write(
                    to: userDir.appendingPathComponent("backup.json"))
                // manifest：当前用户实时快照，其余从他的 settings.json 还原
                var manifest = Manifest()
                manifest.itemCount = items.count
                manifest.nickname = user.nickname
                manifest.userID = user.id.uuidString
                manifest.hasAvatar = fm.fileExists(
                    atPath: srcDir.appendingPathComponent("avatar.jpg").path)
                if isCurrent {
                    manifest = currentManifest(itemCount: items.count)
                } else if let snapshot = ThemeSettings.loadSnapshot(from: srcDir) {
                    manifest.appearance = snapshot.appearanceRaw
                    manifest.themePreset = snapshot.presetName
                    manifest.themeBrand = snapshot.brandHex
                    manifest.themeHeroEnd = snapshot.heroEndHex
                    manifest.themeButton = snapshot.buttonHex
                    manifest.themeAccent = snapshot.accentHex
                    manifest.themeCategoryScheme = snapshot.categorySchemeRaw
                    manifest.themeGlow = snapshot.glowIntensity
                    manifest.themeCorner = snapshot.cardCorner
                    manifest.themeShadow = snapshot.shadowIntensity
                }
                try encoder.encode(manifest).write(
                    to: userDir.appendingPathComponent("manifest.json"))
                let avatarSrc = srcDir.appendingPathComponent("avatar.jpg")
                if fm.fileExists(atPath: avatarSrc.path) {
                    try? fm.copyItem(at: avatarSrc,
                                     to: userDir.appendingPathComponent("avatar.jpg"))
                }
                // 分类/位置也随用户备份
                for name in ["categories.json", "locations.json"] {
                    let src = srcDir.appendingPathComponent(name)
                    if fm.fileExists(atPath: src.path) {
                        try? fm.copyItem(at: src,
                                         to: userDir.appendingPathComponent(name))
                    }
                }
                let srcMedia = srcDir.appendingPathComponent("Media", isDirectory: true)
                for item in items {
                    for ref in item.media {
                        let dest = mediaDir.appendingPathComponent(ref.filename)
                        if !fm.fileExists(atPath: dest.path) {
                            try? fm.copyItem(
                                at: srcMedia.appendingPathComponent(ref.filename),
                                to: dest)
                        }
                    }
                }
            }
            return dir
        } catch {
            return nil
        }
    }

    /// 全部用户导入：按用户 ID 对应合并，没有的用户新建；
    /// 当前用户数据合并后整 App 刷新。返回导入总件数。
    @MainActor
    static func importAllUsersBackup(from folder: URL, store: Store) -> Int? {
        let fm = FileManager.default
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("users.json"))
        else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let importedUsers = try? decoder.decode([UserProfile].self, from: data)
        else { return nil }

        var users = UserStore.loadUsers()
        var total = 0
        for imported in importedUsers {
            if let idx = users.firstIndex(where: { $0.id == imported.id }) {
                if !imported.nickname.isEmpty { users[idx].nickname = imported.nickname }
            } else {
                users.append(imported)
            }
            let destDir = UserStore.directory(for: imported.id)
            let destMedia = destDir.appendingPathComponent("Media", isDirectory: true)
            try? fm.createDirectory(at: destMedia, withIntermediateDirectories: true)
            let srcDir = folder.appendingPathComponent("Users", isDirectory: true)
                .appendingPathComponent(imported.id.uuidString, isDirectory: true)
            // 媒体拷回该用户目录
            let srcMedia = srcDir.appendingPathComponent("Media", isDirectory: true)
            if let files = try? fm.contentsOfDirectory(atPath: srcMedia.path) {
                for name in files {
                    let dest = destMedia.appendingPathComponent(name)
                    if !fm.fileExists(atPath: dest.path) {
                        try? fm.copyItem(at: srcMedia.appendingPathComponent(name),
                                         to: dest)
                    }
                }
            }
            // 物品合并：同 ID 新版本胜出
            if let itemData = try? Data(
                contentsOf: srcDir.appendingPathComponent("backup.json")),
               let importedItems = try? decoder.decode([Item].self, from: itemData) {
                var existing: [Item] = []
                if let oldData = try? Data(
                    contentsOf: destDir.appendingPathComponent("findit.json")) {
                    existing = (try? decoder.decode([Item].self, from: oldData)) ?? []
                }
                for item in importedItems {
                    if let idx = existing.firstIndex(where: { $0.id == item.id }) {
                        if item.updatedAt > existing[idx].updatedAt {
                            existing[idx] = item
                        }
                    } else {
                        existing.insert(item, at: 0)
                    }
                    total += 1
                }
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                if let encoded = try? encoder.encode(existing) {
                    try? encoded.write(
                        to: destDir.appendingPathComponent("findit.json"),
                        options: .atomic)
                }
            }
            // 分类/位置：备份里有就覆盖该用户的
            for name in ["categories.json", "locations.json"] {
                let src = srcDir.appendingPathComponent(name)
                if fm.fileExists(atPath: src.path) {
                    let dest = destDir.appendingPathComponent(name)
                    try? fm.removeItem(at: dest)
                    try? fm.copyItem(at: src, to: dest)
                }
            }
            // 头像/主题：写回该用户目录（当前用户稍后统一刷新生效）
            if let manifestData = try? Data(
                contentsOf: srcDir.appendingPathComponent("manifest.json")),
               let manifest = try? decoder.decode(Manifest.self, from: manifestData) {
                if manifest.hasAvatar == true {
                    let avatarSrc = srcDir.appendingPathComponent("avatar.jpg")
                    if fm.fileExists(atPath: avatarSrc.path) {
                        let dest = destDir.appendingPathComponent("avatar.jpg")
                        try? fm.removeItem(at: dest)
                        try? fm.copyItem(at: avatarSrc, to: dest)
                    }
                } else if manifest.hasAvatar == false {
                    try? fm.removeItem(
                        at: destDir.appendingPathComponent("avatar.jpg"))
                }
                if let brand = manifest.themeBrand {
                    var snapshot = ThemeSettings.loadSnapshot(from: destDir) ?? .default
                    snapshot.presetName = manifest.themePreset ?? snapshot.presetName
                    snapshot.brandHex = brand
                    snapshot.heroEndHex = manifest.themeHeroEnd ?? snapshot.heroEndHex
                    snapshot.buttonHex = manifest.themeButton ?? snapshot.buttonHex
                    snapshot.accentHex = manifest.themeAccent ?? snapshot.accentHex
                    snapshot.categorySchemeRaw = manifest.themeCategoryScheme
                        ?? snapshot.categorySchemeRaw
                    snapshot.glowIntensity = manifest.themeGlow ?? snapshot.glowIntensity
                    snapshot.cardCorner = manifest.themeCorner ?? snapshot.cardCorner
                    snapshot.shadowIntensity = manifest.themeShadow
                        ?? snapshot.shadowIntensity
                    snapshot.appearanceRaw = manifest.appearance
                        ?? snapshot.appearanceRaw
                    ThemeSettings.writeSnapshot(snapshot, to: destDir)
                }
            }
        }
        UserStore.saveUsers(users)
        UserManager.shared.refreshFromDisk(store: store)
        return total
    }
}
