import Security
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - 头像 / 名字（本地保存）

@MainActor
final class ProfileSettings: ObservableObject {
    static let shared = ProfileSettings()
    static let nicknameKey = "profile.nickname"

    /// 当前用户昵称（存用户清单 users.json，改动同步回去）
    @Published var nickname: String {
        didSet {
            guard !suppressSync else { return }
            UserManager.shared.updateNickname(nickname, for: currentUserID)
        }
    }
    @Published var avatarImage: UIImage?

    private var currentUserID: UUID
    private var suppressSync = false

    private var avatarURL: URL {
        UserStore.directory(for: currentUserID).appendingPathComponent("avatar.jpg")
    }

    private init() {
        let user = UserStore.currentUser()
        currentUserID = user.id
        nickname = user.nickname
        if let data = try? Data(contentsOf: avatarURL) {
            avatarImage = UIImage(data: data)
        }
    }

    /// 切换用户：头像昵称换成该用户的
    func bind(user: UserProfile) {
        currentUserID = user.id
        suppressSync = true
        nickname = user.nickname
        suppressSync = false
        reloadAvatar()
    }

    func reloadAvatar() {
        if let data = try? Data(contentsOf: avatarURL) {
            avatarImage = UIImage(data: data)
        } else {
            avatarImage = nil
        }
    }

    var displayName: String {
        let name = nickname.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "FindIt" : name
    }

    var hasProfile: Bool {
        !nickname.trimmingCharacters(in: .whitespaces).isEmpty || avatarImage != nil
    }

    /// 方形裁剪 + 压缩后存当前用户目录
    func setAvatar(_ image: UIImage) {
        let square = image.squareCropped(maxDimension: 512)
        avatarImage = square
        if let data = square.jpegData(compressionQuality: 0.88) {
            try? data.write(to: avatarURL, options: .atomic)
        }
        UserManager.shared.avatarVersion += 1
    }

    func removeAvatar() {
        avatarImage = nil
        try? FileManager.default.removeItem(at: avatarURL)
        UserManager.shared.avatarVersion += 1
    }

    /// 备份用头像数据（没头像返回 nil）
    func avatarJPEGData() -> Data? {
        try? Data(contentsOf: avatarURL)
    }
}

extension UIImage {
    func squareCropped(maxDimension: CGFloat) -> UIImage {
        let side = min(size.width, size.height)
        let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let target = min(side, maxDimension)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: target, height: target),
                                               format: format)
        return renderer.image { _ in
            draw(in: CGRect(x: -origin.x * target / side,
                            y: -origin.y * target / side,
                            width: size.width * target / side,
                            height: size.height * target / side))
        }
    }
}

/// 头像视图：有图显示图，没图显示名字首字渐变圆
struct AvatarView: View {
    @ObservedObject private var profile = ProfileSettings.shared
    var size: CGFloat = 60

    var body: some View {
        Group {
            if let image = profile.avatarImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Design.heroGradient
                    if profile.hasProfile {
                        Text(String(profile.displayName.prefix(1)))
                            .font(.system(size: size * 0.42, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Image(systemName: "shippingbox.fill")
                            .font(.system(size: size * 0.44, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .strokeBorder(.white.opacity(0.35), lineWidth: 1)
        }
    }
}

/// 头像选择：相册 / 拍照，系统裁剪
struct AvatarPicker: UIViewControllerRepresentable {
    let source: UIImagePickerController.SourceType
    var onPick: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = source
        picker.mediaTypes = [UTType.image.identifier]
        picker.allowsEditing = true
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate,
                             UINavigationControllerDelegate {
        let parent: AvatarPicker
        init(_ parent: AvatarPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            picker.dismiss(animated: true)
            if let image = info[.editedImage] as? UIImage {
                parent.onPick(image)
            } else if let image = info[.originalImage] as? UIImage {
                parent.onPick(image)
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}

/// 编辑资料页（切换用户页点铅笔进，可编辑任意用户）
struct ProfileEditView: View {
    let user: UserProfile
    @ObservedObject private var manager = UserManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var nickname: String
    @State private var pickerSource: UIImagePickerController.SourceType?
    @State private var showingSourceMenu = false

    init(user: UserProfile) {
        self.user = user
        _nickname = State(initialValue: user.nickname)
    }

    private var liveUser: UserProfile {
        manager.users.first(where: { $0.id == user.id }) ?? user
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        Button {
                            showingSourceMenu = true
                        } label: {
                            ZStack(alignment: .bottomTrailing) {
                                UserAvatarView(user: liveUser, size: 96)
                                Image(systemName: "camera.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(7)
                                    .background(Design.brand, in: Circle())
                                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                                    .offset(x: 4, y: 4)
                            }
                        }
                        .buttonStyle(.plain)
                        Text("点头像换一张")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .listRowBackground(Color.clear)
                }
                Section {
                    TextField("名字", text: $nickname)
                        .textInputAutocapitalization(.never)
                        .onChange(of: nickname) { _, value in
                            manager.updateNickname(value, for: user.id)
                            if user.id == manager.currentID {
                                ProfileSettings.shared.bind(user: liveUser)
                            }
                        }
                } header: {
                    Text("名字")
                } footer: {
                    Text("头像和名字只存在这台手机里，不联网、不上传。每个用户分开存，切换用户时各显示各的。")
                }
                if UserStore.avatarImage(for: user.id) != nil {
                    Section {
                        Button(role: .destructive) {
                            manager.removeAvatar(for: user.id)
                        } label: {
                            Label("移除头像", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .pageGlow()
            .navigationTitle("编辑资料")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .confirmationDialog("换头像", isPresented: $showingSourceMenu) {
                Button("从相册选") { pickerSource = .photoLibrary }
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("拍一张") { pickerSource = .camera }
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(item: Binding(
                get: { pickerSource.map { PickerSourceBox(source: $0) } },
                set: { pickerSource = $0?.source }
            )) { box in
                AvatarPicker(source: box.source) { image in
                    manager.setAvatar(image, for: user.id)
                }
                .ignoresSafeArea()
            }
        }
    }

    private struct PickerSourceBox: Identifiable {
        let source: UIImagePickerController.SourceType
        var id: Int { source.rawValue }
    }
}

// MARK: - Keychain（密码 / 令牌不明文存）

enum KeychainStore {
    static func save(_ value: String, account: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.xx.findit.sync",
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        if value.isEmpty { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.xx.findit.sync",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

// MARK: - 联网备份同步（可选：WebDAV / 自定义服务器，不填不联网）

enum SyncMode: String, CaseIterable, Identifiable {
    case webdav = "WebDAV"
    case custom = "自定义服务器"
    var id: String { rawValue }
}

enum SyncConfig {
    static let modeKey = "sync.mode"
    static let urlKey = "sync.url"
    static let usernameKey = "sync.username"
    static let autoKey = "sync.auto"
    static let lastSyncKey = "sync.lastSync"
    static let secretAccount = "sync.secret"

    static var mode: SyncMode {
        SyncMode(rawValue: UserDefaults.standard.string(forKey: modeKey) ?? "") ?? .webdav
    }
    static var url: String {
        UserDefaults.standard.string(forKey: urlKey) ?? ""
    }
    static var username: String {
        UserDefaults.standard.string(forKey: usernameKey) ?? ""
    }
    static var autoEnabled: Bool {
        UserDefaults.standard.bool(forKey: autoKey)
    }
    static var isConfigured: Bool {
        !url.trimmingCharacters(in: .whitespaces).isEmpty
            && !KeychainStore.load(account: secretAccount).isEmpty
    }
}

enum SyncError: LocalizedError {
    case notConfigured
    case badURL
    case http(Int, String)
    case noRemoteBackup

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "还没填联网存储的地址和密码/令牌，先在下面填好再同步。"
        case .badURL:
            return "地址格式不对，检查一下是不是以 https:// 开头。"
        case .http(let code, let hint):
            if code == 401 || code == 403 {
                return "账号或密码/令牌不对（\(code)），检查一下再试。"
            }
            return "服务器返回 \(code)\(hint.isEmpty ? "" : "（\(hint)）")，稍后再试。"
        case .noRemoteBackup:
            return "服务器上还没有备份，先点一次「立即备份到服务器」。"
        }
    }
}

@MainActor
final class SyncManager: ObservableObject {
    static let shared = SyncManager()

    @Published var isSyncing = false
    @Published var statusText: String = ""
    @Published var lastSync: Date?

    private init() {
        let stamp = UserDefaults.standard.double(forKey: SyncConfig.lastSyncKey)
        if stamp > 0 { lastSync = Date(timeIntervalSince1970: stamp) }
    }

    private func markSynced(_ text: String) {
        lastSync = Date()
        UserDefaults.standard.set(lastSync?.timeIntervalSince1970 ?? 0,
                                  forKey: SyncConfig.lastSyncKey)
        statusText = text
    }

    // MARK: 请求构建

    private func baseURL() throws -> URL {
        let raw = SyncConfig.url.trimmingCharacters(in: .whitespaces)
        guard !raw.isEmpty else { throw SyncError.notConfigured }
        let withScheme = raw.contains("://") ? raw : "https://" + raw
        guard let url = URL(string: withScheme), url.host != nil else {
            throw SyncError.badURL
        }
        return url
    }

    /// path 形如 "backup.json" / "Media/xxx.jpg"。
    /// scoped=true 时放在当前用户文件夹 FindIt/Users/<用户ID>/ 下（多用户隔离）；
    /// scoped=false 是旧版根目录路径（恢复旧备份兜底）。
    private func request(path: String, method: String,
                         scoped: Bool = true) throws -> URLRequest {
        var url = try baseURL()
        if SyncConfig.mode == .webdav {
            url = url.appendingPathComponent("FindIt")
        }
        if scoped {
            url = url.appendingPathComponent("Users")
                .appendingPathComponent(UserManager.shared.currentID.uuidString)
        }
        for part in path.split(separator: "/") {
            url = url.appendingPathComponent(String(part))
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 60
        let secret = KeychainStore.load(account: SyncConfig.secretAccount)
        guard !secret.isEmpty else { throw SyncError.notConfigured }
        switch SyncConfig.mode {
        case .webdav:
            let credential = "\(SyncConfig.username):\(secret)"
            let encoded = Data(credential.utf8).base64EncodedString()
            req.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
        case .custom:
            req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        }
        return req
    }

    private func send(_ req: URLRequest, body: Data? = nil) async throws -> (Data, Int) {
        var request = req
        if let body { request.httpBody = body }
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (data, code)
    }

    private func ensureFolders() async {
        guard SyncConfig.mode == .webdav else { return }
        let uid = UserManager.shared.currentID.uuidString
        for path in ["", "Users", "Users/\(uid)", "Users/\(uid)/Media"] {
            if let req = try? request(path: path, method: "MKCOL", scoped: false) {
                _ = try? await send(req)
            }
        }
    }

    // MARK: 备份到服务器

    func backup(store: Store) async throws {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        statusText = "正在备份…"
        await ensureFolders()

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(store.items)
        let (_, code) = try await send(request(path: "backup.json", method: "PUT"), body: json)
        guard (200...299).contains(code) else { throw SyncError.http(code, "上传 backup.json") }

        let manifest = BackupService.currentManifest(itemCount: store.items.count)
        if let manifestData = try? encoder.encode(manifest) {
            _ = try? await send(request(path: "manifest.json", method: "PUT"), body: manifestData)
        }
        if let avatarData = ProfileSettings.shared.avatarJPEGData() {
            _ = try? await send(request(path: "avatar.jpg", method: "PUT"), body: avatarData)
        }

        var uploaded = 0
        var skipped = 0
        var seen = Set<String>()
        for item in store.items {
            for ref in item.media where !seen.contains(ref.filename) {
                seen.insert(ref.filename)
                let local = store.mediaURL(ref)
                guard FileManager.default.fileExists(atPath: local.path) else { continue }
                // 服务器已有同名文件就跳过，省流量
                if let (_, headCode) = try? await send(
                    request(path: "Media/\(ref.filename)", method: "HEAD")),
                   (200...299).contains(headCode) {
                    skipped += 1
                    continue
                }
                let data = try Data(contentsOf: local)
                let (_, putCode) = try await send(
                    request(path: "Media/\(ref.filename)", method: "PUT"), body: data)
                guard (200...299).contains(putCode) else {
                    throw SyncError.http(putCode, "上传媒体 \(ref.filename)")
                }
                uploaded += 1
                statusText = "正在备份媒体 \(uploaded) 个…"
            }
        }
        markSynced("备份完成：\(store.items.count) 件，媒体新传 \(uploaded) 个，已有跳过 \(skipped) 个。")
    }

    // MARK: 从服务器恢复（合并，新版本胜出）

    func restore(store: Store) async throws -> Int {
        guard !isSyncing else { return 0 }
        isSyncing = true
        defer { isSyncing = false }
        statusText = "正在从服务器恢复…"

        var scoped = true
        var (data, code) = try await send(request(path: "backup.json", method: "GET"))
        if code == 404 {
            // 旧版备份在根目录，兜底读一次（恢复到当前用户）
            scoped = false
            (data, code) = try await send(
                request(path: "backup.json", method: "GET", scoped: false))
        }
        if code == 404 { throw SyncError.noRemoteBackup }
        guard (200...299).contains(code) else { throw SyncError.http(code, "下载 backup.json") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let imported = try decoder.decode([Item].self, from: data)

        var merged = 0
        for item in imported {
            let existing = store.items.first(where: { $0.id == item.id })
            let shouldApply = existing == nil || item.updatedAt > (existing?.updatedAt ?? .distantPast)
            guard shouldApply else { continue }
            for ref in item.media {
                let dest = store.mediaURL(ref)
                if !FileManager.default.fileExists(atPath: dest.path) {
                    if let (mediaData, mediaCode) = try? await send(
                        request(path: "Media/\(ref.filename)", method: "GET",
                                scoped: scoped)),
                       (200...299).contains(mediaCode) {
                        try? mediaData.write(to: dest, options: .atomic)
                    }
                }
            }
            store.applySynced(item)
            merged += 1
        }
        // 头像/昵称/主题（服务器旧备份没有 manifest 就跳过）
        if let (manifestData, manifestCode) = try? await send(
            request(path: "manifest.json", method: "GET", scoped: scoped)),
           (200...299).contains(manifestCode),
           let manifest = try? decoder.decode(
            BackupService.Manifest.self, from: manifestData) {
            var avatarData: Data?
            if manifest.hasAvatar == true,
               let (data, avatarCode) = try? await send(
                request(path: "avatar.jpg", method: "GET", scoped: scoped)),
               (200...299).contains(avatarCode) {
                avatarData = data
            }
            BackupService.applyManifest(manifest, avatarData: avatarData)
        }
        markSynced("恢复完成：合并 \(merged) 件（服务器共 \(imported.count) 件，本地更新的保留本地版），头像昵称和主题已一并还原。")
        return merged
    }

    /// 自动备份入口：没开自动、没配置、正在同步就直接跳过（不联网）
    func autoBackupIfNeeded(store: Store) {
        guard SyncConfig.autoEnabled, SyncConfig.isConfigured, !isSyncing else { return }
        Task {
            try? await backup(store: store)
        }
    }
}

// MARK: - 联网存储设置区（数据与备份二级页内）

struct SyncSettingsSection: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var sync = SyncManager.shared
    @AppStorage(SyncConfig.modeKey) private var modeRaw = SyncMode.webdav.rawValue
    @AppStorage(SyncConfig.urlKey) private var url = ""
    @AppStorage(SyncConfig.usernameKey) private var username = ""
    @AppStorage(SyncConfig.autoKey) private var autoEnabled = false
    @State private var secret = ""
    @State private var alertMessage: String?

    private var mode: SyncMode { SyncMode(rawValue: modeRaw) ?? .webdav }

    var body: some View {
        Section {
            Picker("方式", selection: $modeRaw) {
                ForEach(SyncMode.allCases) { item in
                    Text(item.rawValue).tag(item.rawValue)
                }
            }
            .pickerStyle(.segmented)
            TextField(mode == .webdav
                      ? "WebDAV 地址（如 https://dav.jianguoyun.com/dav/）"
                      : "服务器地址（如 https://example.com/findit）",
                      text: $url)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            if mode == .webdav {
                TextField("账号", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            SecureField(mode == .webdav ? "密码（坚果云填应用密码）" : "访问令牌",
                        text: $secret)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: secret) { _, value in
                    KeychainStore.save(value, account: SyncConfig.secretAccount)
                }
            Toggle(isOn: $autoEnabled) {
                settingRowLabel("arrow.triangle.2.circlepath", .teal, "自动备份")
            }
            Button {
                runSync { try await sync.backup(store: store) }
            } label: {
                HStack(spacing: 12) {
                    IconTile(systemImage: "icloud.and.arrow.up.fill", size: 30, color: .teal)
                    Text("立即备份到服务器").foregroundStyle(.primary)
                    Spacer()
                    if sync.isSyncing { ProgressView() }
                }
            }
            .disabled(sync.isSyncing)
            Button {
                runSync { _ = try await sync.restore(store: store) }
            } label: {
                HStack(spacing: 12) {
                    IconTile(systemImage: "icloud.and.arrow.down.fill", size: 30, color: .blue)
                    Text("从服务器恢复合并").foregroundStyle(.primary)
                    Spacer()
                    if sync.isSyncing { ProgressView() }
                }
            }
            .disabled(sync.isSyncing)
            LabeledContent("上次同步", value: lastSyncText)
            if !sync.statusText.isEmpty {
                Text(sync.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("联网存储（可选）")
        } footer: {
            Text("本地存储为主，不填这里完全不联网。侧载签名没有 iCloud 权限，所以不做假 iCloud 同步；联网备份走你自己的 WebDAV（坚果云、自建 Nextcloud 等）或自定义服务器，当前用户的物品数据、照片视频、头像昵称和调色主题传到服务器的 FindIt/Users/该用户 文件夹，各用户分开（AI Key 不随备份走）。恢复时按更新时间合并，本地更新的不会被覆盖。自动备份在 App 切到后台时进行。密码/令牌存系统 Keychain，不明文保存。")
        }
        .onAppear {
            secret = KeychainStore.load(account: SyncConfig.secretAccount)
        }
        .alert("提示", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("好", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private var lastSyncText: String {
        guard let last = sync.lastSync else { return "从未同步" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MM月dd日 HH:mm"
        return formatter.string(from: last)
    }

    private func runSync(_ work: @escaping () async throws -> Void) {
        Task {
            do {
                try await work()
                alertMessage = sync.statusText
            } catch {
                sync.statusText = ""
                alertMessage = (error as? LocalizedError)?.errorDescription
                    ?? "同步失败，检查网络和地址后再试。"
            }
        }
    }
}
