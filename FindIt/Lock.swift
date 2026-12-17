import SwiftUI
import UIKit
import LocalAuthentication

/// Face ID 隐私锁：可选开关，全 App 锁或只锁证件/贵重分类
enum LockScope: String, CaseIterable, Identifiable {
    case all = "整个 App"
    case sensitive = "只锁证件和贵重"
    var id: String { rawValue }
}

enum LockConfig {
    static let enabledKey = "lock_enabled"
    static let scopeKey = "lock_scope"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static var scope: LockScope {
        LockScope(rawValue: UserDefaults.standard.string(forKey: scopeKey) ?? "") ?? .all
    }
    static func isSensitive(_ item: Item) -> Bool {
        item.category == "证件" || item.category == "贵重"
    }
}

@MainActor
final class AppLock: ObservableObject {
    @Published var isLocked: Bool

    init() {
        isLocked = LockConfig.enabled && LockConfig.scope == .all
    }

    func lockIfNeeded() {
        if LockConfig.enabled && LockConfig.scope == .all {
            isLocked = true
        }
    }

    func unlock() {
        authenticate(reason: "解锁记物") { [weak self] ok in
            if ok { self?.isLocked = false }
        }
    }

    func authenticate(reason: String, completion: @MainActor @escaping (Bool) -> Void) {
        let context = LAContext()
        var error: NSError?
        // 设备没设密码/Face ID 时不把用户锁在外面，直接放行并在设置里提示
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            completion(true)
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
            Task { @MainActor in completion(ok) }
        }
    }
}

struct LockScreenView: View {
    @EnvironmentObject var lock: AppLock

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 56))
                .foregroundStyle(Color.accentColor)
            Text("记物已锁定")
                .font(.title3.weight(.semibold))
            Button {
                lock.unlock()
            } label: {
                Label("用 Face ID 解锁", systemImage: "faceid")
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .clipShape(Capsule())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
        .onAppear { lock.unlock() }
    }
}
