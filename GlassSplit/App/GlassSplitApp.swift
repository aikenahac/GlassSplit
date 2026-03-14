import SwiftUI

@main
struct GlassSplitApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 980, height: 640)
        .windowResizability(.contentSize)
    }
}
