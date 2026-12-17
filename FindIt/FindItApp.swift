import SwiftUI

@main
struct FindItApp: App {
    @StateObject private var store = Store()
    @StateObject private var lock = AppLock()
    @StateObject private var router = AppRouter.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(lock)
                .environmentObject(router)
        }
    }
}
