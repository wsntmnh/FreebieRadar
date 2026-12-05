import SwiftUI

@main
struct FreebieRadarApp: App {
    var body: some Scene {
        WindowGroup {
            RadarRootView()
                // 站点只支持浅色（自己声明的 color-scheme），这里锁浅色避免系统深色把界面做成灰黑
                .preferredColorScheme(.light)
        }
    }
}