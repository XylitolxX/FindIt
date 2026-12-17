import SwiftUI

struct ContentView: View {
    @EnvironmentObject var lock: AppLock
    @Environment(\.scenePhase) var scenePhase

    var body: some View {
        ZStack {
            TabView {
                ItemListView()
                    .tabItem {
                        Label("记物", systemImage: "shippingbox")
                    }
                SettingsView()
                    .tabItem {
                        Label("设置", systemImage: "gearshape")
                    }
            }
            if lock.isLocked {
                LockScreenView()
                    .transition(.opacity)
            }
        }
        .animation(Design.fade, value: lock.isLocked)
        .onOpenURL { url in
            AppRouter.shared.handle(url: url)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                lock.lockIfNeeded()
            }
        }
    }
}
