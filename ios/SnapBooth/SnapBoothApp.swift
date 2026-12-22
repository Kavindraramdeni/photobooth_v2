import SwiftUI

@main
struct SnapBoothApp: App {
    @StateObject private var camera = BuiltInCameraService()
    @StateObject private var printer = PrinterService.shared
    @StateObject private var subscriptions = SubscriptionManager.shared
    @StateObject private var api = SnapBoothAPI.shared
    @StateObject private var config = BoothExperienceConfig.shared
    @StateObject private var gallery = SessionGalleryStore.shared

    @State private var activeEvent: BoothEvent = .demo
    @State private var isBoothLaunched = false

    var body: some Scene {
        WindowGroup {
            if isBoothLaunched {
                BoothKioskView(
                    camera: camera,
                    printer: printer,
                    subscriptions: subscriptions,
                    api: api,
                    config: config,
                    gallery: gallery,
                    activeEvent: $activeEvent,
                    onExitToDashboard: {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            isBoothLaunched = false
                        }
                    }
                )
                .preferredColorScheme(.dark)
            } else {
                EventDashboardView(
                    camera: camera,
                    printer: printer,
                    subscriptions: subscriptions,
                    api: api,
                    config: config,
                    gallery: gallery,
                    activeEvent: $activeEvent,
                    onLaunchBooth: {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            isBoothLaunched = true
                        }
                    }
                )
            }
        }
    }
}
