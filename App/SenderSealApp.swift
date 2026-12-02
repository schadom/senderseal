import SwiftUI

@main
struct SenderSealApp: App {
    var body: some Scene {
        WindowGroup("SenderSeal") {
            ContentView()
                .frame(minWidth: 720, minHeight: 560)
        }
        .windowResizability(.contentMinSize)
    }
}
