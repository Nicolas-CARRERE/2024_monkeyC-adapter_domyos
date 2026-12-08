import SwiftUI

#if canImport(Darwin)
    import Darwin
#endif

#if canImport(UIKit)
    import UIKit
#endif

@main
struct DomyosBridgeApp: App {
    @StateObject private var model = BridgeViewModel()

    init() {
        setbuf(stdout, nil)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .onAppear {
                    #if canImport(UIKit)
                        UIApplication.shared.isIdleTimerDisabled = true
                    #endif
                }
                .onDisappear {
                    #if canImport(UIKit)
                        UIApplication.shared.isIdleTimerDisabled = false
                    #endif
                }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("Dashboard", systemImage: "speedometer") }
            ControlsView()
                .tabItem { Label("Controls", systemImage: "slider.horizontal.3") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
            LogView()
                .tabItem { Label("Log", systemImage: "text.alignleft") }
        }
    }
}
