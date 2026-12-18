import SwiftUI
import UIKit

// MARK: - 多用户：每人独立存储（物品/媒体/分类/位置/头像/主题/外观隔离）
//
// 目录结构：Documents/Users/<用户ID>/findit.json、locations.json、
// categories.json、Media/、avatar.jpg、settings.json（主题+外观）。
// 用户清单在 Documents/users.json，当前用户 ID 存 UserDefaults。
// AI Key、联网存储、隐私锁、悬浮助手是设备级设置，全用户共用不隔离。
// 旧版单用户数据首次启动自动迁入第一个用户，不丢数据。

struct UserProfile: Codable, Identifiable, Equatable {
    var id: UUID
    var nickname: String
    var createdAt: Date

    var displayName: String {
        let name = nickname.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "FindIt" : name
    }
}

/// 非隔离文件助手：Store/Profile/Theme 初始化时也要用，不能依赖 MainActor 单例状态
enum UserStore {
    static let currentIDKey = "users.currentID"

    static var docs: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    static var usersDir: URL { docs.appendingPathComponent("Users", isDirectory: true) }
    static var usersFile: URL { docs.appendingPathComponent("users.json") }

    static func directory(for id: UUID) -> URL {
        usersDir.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    static func loadUsers() -> [UserProfile] {
        guard let data = try? Data(contentsOf: usersFile) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([UserProfile].self, from: data)) ?? []
    }

    static func saveUsers(_ users: [UserProfile]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(users) {
            try? data.write(to: usersFile, options: .atomic)
        }
    }

    static var currentID: UUID? {
        guard let raw = UserDefaults.standard.string(forKey: currentIDKey) else { return nil }
        return UUID(uuidString: raw)
    }

    static func setCurrentID(_ id: UUID) {
        UserDefaults.standard.set(id.uuidString, forKey: currentIDKey)
    }

    /// 首次启动迁移：建第一个用户，把旧版单用户文件搬进他的目录。
    /// 已有 users.json 直接返回。幂等，重复调用无副作用。
    @discardableResult
    static func ensureMigrated() -> [UserProfile] {
        let existing = loadUsers()
        if !existing.isEmpty {
            if currentID == nil || !existing.contains(where: { $0.id == currentID }) {
                setCurrentID(existing[0].id)
            }
            return existing
        }
        let fm = FileManager.default
        let nickname = UserDefaults.standard.string(forKey: ProfileSettings.nicknameKey) ?? ""
        let user = UserProfile(id: UUID(), nickname: nickname, createdAt: Date())
        let dir = directory(for: user.id)
        try? fm.createDirectory(at: dir.appendingPathComponent("Media", isDirectory: true),
                                withIntermediateDirectories: true)
        // 旧文件搬家（搬不动就复制，宁可留一份旧的也不能丢数据）
        for name in ["findit.json", "locations.json", "categories.json", "avatar.jpg"] {
            let src = docs.appendingPathComponent(name)
            let dst = dir.appendingPathComponent(name)
            guard fm.fileExists(atPath: src.path), !fm.fileExists(atPath: dst.path) else { continue }
            if (try? fm.moveItem(at: src, to: dst)) == nil {
                try? fm.copyItem(at: src, to: dst)
            }
        }
        let oldMedia = docs.appendingPathComponent("Media", isDirectory: true)
        let newMedia = dir.appendingPathComponent("Media", isDirectory: true)
        if let files = try? fm.contentsOfDirectory(atPath: oldMedia.path) {
            for name in files {
                let src = oldMedia.appendingPathComponent(name)
                let dst = newMedia.appendingPathComponent(name)
                guard !fm.fileExists(atPath: dst.path) else { continue }
                if (try? fm.moveItem(at: src, to: dst)) == nil {
                    try? fm.copyItem(at: src, to: dst)
                }
            }
        }
        saveUsers([user])
        setCurrentID(user.id)
        return [user]
    }

    static func currentUser() -> UserProfile {
        let users = ensureMigrated()
        if let id = currentID, let user = users.first(where: { $0.id == id }) {
            return user
        }
        return users[0]
    }

    static func currentDirectory() -> URL {
        directory(for: currentUser().id)
    }

    /// 某用户已记件数（切换列表展示用，只读他的 findit.json）
    static func itemCount(for id: UUID) -> Int {
        let url = directory(for: id).appendingPathComponent("findit.json")
        guard let data = try? Data(contentsOf: url) else { return 0 }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([Item].self, from: data))?.count ?? 0
    }

    static func avatarImage(for id: UUID) -> UIImage? {
        let url = directory(for: id).appendingPathComponent("avatar.jpg")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}

@MainActor
final class UserManager: ObservableObject {
    static let shared = UserManager()

    @Published var users: [UserProfile] = []
    @Published var currentID: UUID
    /// 头像变更计数，切换列表据此刷新各用户头像
    @Published var avatarVersion = 0

    private init() {
        let loaded = UserStore.ensureMigrated()
        users = loaded
        currentID = UserStore.currentID ?? loaded[0].id
    }

    var current: UserProfile {
        users.first(where: { $0.id == currentID }) ?? users[0]
    }

    func directory(for id: UUID) -> URL { UserStore.directory(for: id) }
    var currentDirectory: URL { directory(for: currentID) }

    /// 切换用户：物品/媒体/分类/位置、头像昵称、主题外观全部换成该用户的
    func switchTo(_ id: UUID, store: Store) {
        guard id != currentID, users.contains(where: { $0.id == id }) else { return }
        currentID = id
        UserStore.setCurrentID(id)
        let dir = directory(for: id)
        try? FileManager.default.createDirectory(
            at: dir.appendingPathComponent("Media", isDirectory: true),
            withIntermediateDirectories: true)
        store.reload(directory: dir)
        ProfileSettings.shared.bind(user: current)
        ThemeSettings.shared.bind(directory: dir)
    }

    /// 新增用户并直接切过去（新用户默认主题、空数据，行为上建完就用）
    @discardableResult
    func addUser(nickname: String, store: Store) -> UserProfile {
        let user = UserProfile(id: UUID(),
                               nickname: nickname.trimmingCharacters(in: .whitespaces),
                               createdAt: Date())
        users.append(user)
        UserStore.saveUsers(users)
        let dir = directory(for: user.id)
        try? FileManager.default.createDirectory(
            at: dir.appendingPathComponent("Media", isDirectory: true),
            withIntermediateDirectories: true)
        ThemeSettings.writeDefaultSnapshot(to: dir)
        switchTo(user.id, store: store)
        return user
    }

    func updateNickname(_ nickname: String, for id: UUID) {
        guard let idx = users.firstIndex(where: { $0.id == id }),
              users[idx].nickname != nickname else { return }
        users[idx].nickname = nickname
        UserStore.saveUsers(users)
    }

    func setAvatar(_ image: UIImage, for id: UUID) {
        let square = image.squareCropped(maxDimension: 512)
        let url = directory(for: id).appendingPathComponent("avatar.jpg")
        if let data = square.jpegData(compressionQuality: 0.88) {
            try? data.write(to: url, options: .atomic)
        }
        avatarVersion += 1
        if id == currentID { ProfileSettings.shared.reloadAvatar() }
    }

    func removeAvatar(for id: UUID) {
        try? FileManager.default.removeItem(
            at: directory(for: id).appendingPathComponent("avatar.jpg"))
        avatarVersion += 1
        if id == currentID { ProfileSettings.shared.reloadAvatar() }
    }

    /// 删除用户（至少保留一个）。删当前用户先切到另一个；
    /// 该用户的过期/保修提醒一并取消，目录整删。
    func deleteUser(_ id: UUID, store: Store) {
        guard users.count > 1, users.contains(where: { $0.id == id }) else { return }
        // 取消他的提醒，避免人没了还弹通知
        let file = directory(for: id).appendingPathComponent("findit.json")
        if let data = try? Data(contentsOf: file) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let items = try? decoder.decode([Item].self, from: data) {
                for item in items { ReminderService.cancel(for: item) }
            }
        }
        if id == currentID, let next = users.first(where: { $0.id != id }) {
            switchTo(next.id, store: store)
        }
        users.removeAll { $0.id == id }
        UserStore.saveUsers(users)
        try? FileManager.default.removeItem(at: directory(for: id))
        avatarVersion += 1
    }

    /// 备份导入后刷新清单（导入可能新增用户）
    func refreshFromDisk(store: Store) {
        users = UserStore.loadUsers()
        if !users.contains(where: { $0.id == currentID }), let first = users.first {
            currentID = first.id
            UserStore.setCurrentID(first.id)
        }
        store.reload(directory: currentDirectory)
        ProfileSettings.shared.bind(user: current)
        ThemeSettings.shared.bind(directory: currentDirectory)
        avatarVersion += 1
    }
}

/// 任意用户的头像（切换列表用）：有图显示图，没图首字渐变
struct UserAvatarView: View {
    let user: UserProfile
    var size: CGFloat = 52
    @ObservedObject private var manager = UserManager.shared

    var body: some View {
        Group {
            if let image = UserStore.avatarImage(for: user.id) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Design.heroGradient
                    Text(String(user.displayName.prefix(1)))
                        .font(.system(size: size * 0.42, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .strokeBorder(.white.opacity(0.35), lineWidth: 1)
        }
        .id(manager.avatarVersion)
    }
}

/// 切换用户页（我的页点头像区进）：点谁切谁，各看各的存储
struct UserSwitchView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var manager = UserManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showingAdd = false
    @State private var newNickname = ""
    @State private var editingUser: UserProfile?
    @State private var deletingUser: UserProfile?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(manager.users) { user in
                        userRow(user)
                    }
                } header: {
                    Text("切换用户")
                } footer: {
                    Text("每个用户的物品、照片、分类和主题分开存，切换后全 App 显示该用户的数据。AI Key 和联网存储是这台手机共用的。")
                }
                Section {
                    Button {
                        newNickname = ""
                        showingAdd = true
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(systemImage: "person.badge.plus", size: 42,
                                     color: Design.brand)
                            Text("新增用户").foregroundStyle(.primary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .pageGlow()
            .navigationTitle("用户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .alert("新增用户", isPresented: $showingAdd) {
                TextField("名字", text: $newNickname)
                Button("取消", role: .cancel) {}
                Button("创建并切换") {
                    manager.addUser(nickname: newNickname, store: store)
                }
            } message: {
                Text("新用户有自己独立的物品和主题，创建后直接切换过去。")
            }
            .sheet(item: $editingUser) { user in
                ProfileEditView(user: user)
            }
            .confirmationDialog(
                "删除用户「\(deletingUser?.displayName ?? "")」？",
                isPresented: Binding(
                    get: { deletingUser != nil },
                    set: { if !$0 { deletingUser = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除该用户和他的全部数据", role: .destructive) {
                    if let user = deletingUser {
                        manager.deleteUser(user.id, store: store)
                    }
                    deletingUser = nil
                }
                Button("取消", role: .cancel) { deletingUser = nil }
            } message: {
                Text("他的物品、照片和主题会一起删掉，删了恢复不了。")
            }
        }
    }

    private func userRow(_ user: UserProfile) -> some View {
        let isCurrent = user.id == manager.currentID
        return HStack(spacing: 14) {
            UserAvatarView(user: user, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(user.displayName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(isCurrent
                     ? "当前用户 · 已记 \(store.items.count) 件"
                     : "已记 \(UserStore.itemCount(for: user.id)) 件")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isCurrent {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Design.brand)
            }
            Button {
                editingUser = user
            } label: {
                Image(systemName: "pencil.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            if !isCurrent {
                withAnimation(Design.fade) {
                    manager.switchTo(user.id, store: store)
                }
            }
        }
        .swipeActions(edge: .trailing) {
            if manager.users.count > 1 {
                Button(role: .destructive) {
                    deletingUser = user
                } label: {
                    Label("删除", systemImage: "trash")
                }
            }
        }
    }
}
