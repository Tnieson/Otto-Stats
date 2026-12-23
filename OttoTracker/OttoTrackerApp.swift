import SwiftUI
import SwiftData

@main
struct OttoTrackerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [BabyProfile.self, ActivityRecord.self, CareReminder.self])
    }
}
