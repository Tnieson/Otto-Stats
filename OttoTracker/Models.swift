import Foundation
import SwiftData

@Model
final class BabyProfile {
    var name: String
    var birthDate: Date
    var createdAt: Date

    init(name: String = "Baby", birthDate: Date = .now) {
        self.name = name
        self.birthDate = birthDate
        self.createdAt = .now
    }
}

@Model
final class ActivityRecord {
    var kind: String
    var details: String
    var startedAt: Date
    var endedAt: Date?

    init(kind: String, details: String = "", startedAt: Date = .now, endedAt: Date? = nil) {
        self.kind = kind
        self.details = details
        self.startedAt = startedAt
        self.endedAt = endedAt
    }

    var symbol: String {
        switch kind {
        case "Feeding": return "waterbottle.fill"
        case "Diaper": return "leaf.fill"
        case "Sleep": return "moon.zzz.fill"
        case "Growth": return "ruler"
        case "Health": return "cross.case.fill"
        default: return "heart.fill"
        }
    }
}


@Model
final class CareReminder {
    var title: String
    var category: String
    var hour: Int
    var minute: Int
    var isEnabled: Bool
    var notificationID: String

    init(title: String, category: String, hour: Int, minute: Int, isEnabled: Bool = true, notificationID: String = UUID().uuidString) {
        self.title = title
        self.category = category
        self.hour = hour
        self.minute = minute
        self.isEnabled = isEnabled
        self.notificationID = notificationID
    }
}
