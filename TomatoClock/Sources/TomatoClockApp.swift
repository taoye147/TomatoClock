import SwiftUI

@main
struct TomatoClockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // 菜单栏 App 没有主窗口；Cmd+, 打开的设置窗口和面板里的设置页是同一个。
        Settings {
            SettingsPage(showsHeader: false)
                .environmentObject(appDelegate.settings)
                .environmentObject(appDelegate.model)
                .environmentObject(appDelegate.panelState)
                .frame(width: 360)
        }
    }
}
