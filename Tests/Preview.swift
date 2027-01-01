import SwiftUI

@main
struct Preview: App {
    var body: some Scene {
        WindowGroup {
            if CommandLine.arguments.contains("library") {
                NavigationView { LibraryView() }.navigationViewStyle(.stack).tint(.red)
            } else if CommandLine.arguments.contains("message") {
                ExtraHome(text: "Ghbdtn! Как дела?", details: "ID 123 · 12:45:08", apply: nil)
            } else {
                ExtraHome(text: nil, details: nil, apply: nil)
            }
        }
    }
}
