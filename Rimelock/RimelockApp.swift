import SwiftUI

@main
struct RimelockApp: App {
    @StateObject private var controller = RimelockController()

    var body: some Scene {
        Window("Rimelock", id: "main") {
            ContentView(controller: controller)
        }
        .defaultSize(width: 920, height: 620)

        MenuBarExtra {
            MenuBarView(controller: controller)
        } label: {
            MenuBarLabelView(controller: controller)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabelView: View {
    @ObservedObject var controller: RimelockController
    @ObservedObject private var ipService = IPInfoService.shared

    var body: some View {
        if controller.enabled,
           controller.status == .up,
           let code = ipService.info?.countryCode,
           !code.isEmpty {
            Label(code, image: iconName)
        } else {
            Image(iconName)
        }
    }

    private var iconName: String {
        guard controller.enabled, controller.status == .up else { return "MenuBarOff" }
        return "MenuBarOn"
    }
}
