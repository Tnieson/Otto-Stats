import SwiftUI
import SwiftData
import UserNotifications

enum ReminderNotifications {
    static func requestPermission(completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            completion(granted)
        }
    }

    static func schedule(_ reminder: CareReminder) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [reminder.notificationID])
        guard reminder.isEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = "A reminder from OttoTracker."
        content.sound = .default

        var components = DateComponents()
        components.hour = reminder.hour
        components.minute = reminder.minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: reminder.notificationID, content: content, trigger: trigger)
        center.add(request)
    }

    static func cancel(_ reminder: CareReminder) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminder.notificationID])
    }
}

struct ReminderCenter: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CareReminder.hour) private var reminders: [CareReminder]
    @State private var showingEditor = false
    @State private var permissionMessage: String?

    var body: some View {
        List {
            Section {
                if reminders.isEmpty {
                    ContentUnavailableView("No reminders yet", systemImage: "bell.badge", description: Text("Create a reminder for feeds, medication, pumping, or your baby's daily routine."))
                } else {
                    ForEach(reminders) { reminder in
                        HStack(spacing: 12) {
                            Image(systemName: "bell.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 36, height: 36)
                                .background(Color.green.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(reminder.title).font(.subheadline.weight(.semibold))
                                Text(String(format: "%02d:%02d · %@", reminder.hour, reminder.minute, reminder.category))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("Enabled", isOn: Binding(
                                get: { reminder.isEnabled },
                                set: { enabled in
                                    reminder.isEnabled = enabled
                                    if enabled { ReminderNotifications.schedule(reminder) }
                                    else { ReminderNotifications.cancel(reminder) }
                                }
                            ))
                            .labelsHidden()
                        }
                        .padding(.vertical, 3)
                    }
                    .onDelete(perform: deleteReminders)
                }
            } footer: {
                Text("Reminders are scheduled locally on this iPhone. Allow notifications when prompted.")
            }
        }
        .navigationTitle("Reminders")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingEditor = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showingEditor) {
            ReminderEditor { title, category, time in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                let reminder = CareReminder(title: title, category: category, hour: parts.hour ?? 9, minute: parts.minute ?? 0)
                context.insert(reminder)
                ReminderNotifications.requestPermission { granted in
                    DispatchQueue.main.async {
                        if granted {
                            ReminderNotifications.schedule(reminder)
                        } else {
                            permissionMessage = "Notifications are disabled for OttoTracker. You can enable them in iPhone Settings."
                        }
                    }
                }
            }
        }
        .alert("Notifications unavailable", isPresented: Binding(
            get: { permissionMessage != nil },
            set: { if !$0 { permissionMessage = nil } }
        )) {
            Button("OK", role: .cancel) { permissionMessage = nil }
        } message: {
            Text(permissionMessage ?? "")
        }
    }

    private func deleteReminders(at offsets: IndexSet) {
        for index in offsets {
            let reminder = reminders[index]
            ReminderNotifications.cancel(reminder)
            context.delete(reminder)
        }
    }
}

struct ReminderEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = "Feeding time"
    @State private var category = "Feeding"
    @State private var time = Calendar.current.date(from: DateComponents(hour: 9, minute: 0)) ?? .now
    let onSave: (String, String, Date) -> Void

    private let categories = ["Feeding", "Medication", "Pumping", "Diaper", "Sleep", "Vitamin", "Other"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Reminder") {
                    TextField("Reminder name", text: $title)
                    Picker("Category", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0).tag($0) }
                    }
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                }
                Section {
                    Text("This reminder repeats every day at the selected time.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        onSave(trimmed, category, time)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
