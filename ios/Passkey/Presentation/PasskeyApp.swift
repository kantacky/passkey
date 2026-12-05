import SwiftUI

struct PasskeyApp: App {
    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                RootScreen()
            } else {
                Text("PasskeyTests")
            }
        }
    }
}
