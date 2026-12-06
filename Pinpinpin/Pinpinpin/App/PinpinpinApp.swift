import SwiftData
import SwiftUI

@main
struct PinpinpinApp: App {
    @StateObject private var launch = PinLaunchRequest.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(launch)
        }
        .modelContainer(for: [Pin.self, PinCategory.self])
    }
}
