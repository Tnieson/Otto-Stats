import SwiftUI
import SwiftData
import Charts
import Combine
import UserNotifications

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ActivityRecord.startedAt, order: .reverse) private var records: [ActivityRecord]
    @Query private var babies: [BabyProfile]
    @State private var selectedTab = 0
    @State private var showingLogger = false
    @State private var loggerKind = "Bottle"
    @State private var now = Date.now
    @State private var feedExpanded = true
    @State private var showingFeedReminder = false
    @AppStorage("otto_next_feed_reminder_timestamp") private var nextFeedReminderTimestamp: Double = 0
    @AppStorage("otto_next_feed_reminder_interval_minutes") private var nextFeedReminderIntervalMinutes: Int = 0
    @State private var reminderPermissionMessage: String?
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var todayRecords: [ActivityRecord] {
        records.filter { Calendar.current.isDateInToday($0.startedAt) }
    }
    private var activeSleep: ActivityRecord? {
        records.first { $0.kind == "Sleep" && $0.endedAt == nil }
    }
    private var activeBreastfeeding: ActivityRecord? {
        records.first { $0.kind == "Breastfeeding" && $0.endedAt == nil }
    }
    private var activePumping: ActivityRecord? {
        records.first { $0.kind == "Pumping" && $0.endedAt == nil }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { activityHomeView }
                .tabItem { Label("Activity", systemImage: "list.bullet") }
                .tag(0)
            NavigationStack { activityView }
                .tabItem { Label("History", systemImage: "calendar") }
                .tag(1)
            NavigationStack { trendsView }
                .tabItem { Label("Trends", systemImage: "chart.bar.xaxis") }
                .tag(2)
            NavigationStack { guidesView }
                .tabItem { Label("Guides", systemImage: "book.closed") }
                .tag(3)
            NavigationStack { accountView }
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
                .tag(4)
        }
        .tint(Color(red: 0.28, green: 0.43, blue: 0.37))
        .sheet(isPresented: $showingLogger) {
            ActivityLogger(initialKind: loggerKind, lastBottleAmount: lastFormulaBottleAmount) { kind, details, start, end in
                context.insert(ActivityRecord(kind: kind, details: details, startedAt: start, endedAt: end))
                if (kind == "Bottle" || kind == "Solids"), nextFeedReminderIntervalMinutes > 0 {
                    scheduleFeedReminder(from: start, afterMinutes: nextFeedReminderIntervalMinutes)
                }
            }
        }
        .sheet(isPresented: $showingFeedReminder) {
            NextFeedReminderEditor(
                lastFeedDate: lastFeed?.startedAt,
                initialMinutes: nextFeedReminderIntervalMinutes > 0 ? nextFeedReminderIntervalMinutes : 180
            ) { minutes in
                saveNextFeedReminder(afterMinutes: minutes)
            }
        }
        .alert("Notifications unavailable", isPresented: Binding(
            get: { reminderPermissionMessage != nil },
            set: { if !$0 { reminderPermissionMessage = nil } }
        )) {
            Button("OK", role: .cancel) { reminderPermissionMessage = nil }
        } message: {
            Text(reminderPermissionMessage ?? "")
        }
        .onReceive(clock) { now = $0 }
        .task {
            if babies.isEmpty { context.insert(BabyProfile()) }
        }
    }

    private var todayView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(babies.first?.name ?? "Your baby")
                            .font(.largeTitle.bold())
                    }
                    Spacer()
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 42))
                        .foregroundStyle(Color(red: 0.55, green: 0.67, blue: 0.59))
                }

                if activeSleep != nil || activeBreastfeeding != nil || activePumping != nil {
                    activeTimerBanner
                }

                HStack(spacing: 10) {
                    metricPill("Feeds", value: todayRecords.filter { ["Breastfeeding", "Bottle", "Solids"].contains($0.kind) }.count, symbol: "waterbottle")
                    metricPill("Diapers", value: todayRecords.filter { $0.kind == "Diaper" }.count, symbol: "drop")
                    metricPill("Sleep", value: todayRecords.filter { $0.kind == "Sleep" && $0.endedAt != nil }.count, symbol: "moon.zzz")
                }

                VStack(alignment: .leading, spacing: 12) {
                    sectionHeading("Track your day", subtitle: "A quick snapshot of your baby's routine")
                    trackerCard(title: "Sleep", subtitle: sleepSubtitle, symbol: "moon.stars.fill", tint: Color(red: 0.83, green: 0.88, blue: 0.96), actionTitle: activeSleep == nil ? "Start sleep" : "End sleep") {
                        activeSleep == nil ? startTimer("Sleep") : stopTimer(activeSleep!)
                    } addAction: { openLogger("Sleep") }
                    trackerCard(title: "Feeding", subtitle: feedingSubtitle, symbol: "waterbottle.fill", tint: Color(red: 0.98, green: 0.91, blue: 0.72), actionTitle: activeBreastfeeding == nil ? "Breastfeed" : "End feed") {
                        activeBreastfeeding == nil ? startTimer("Breastfeeding", details: "Left side") : stopTimer(activeBreastfeeding!)
                    } addAction: { openLogger("Bottle") }
                    trackerCard(title: "Diaper", subtitle: lastSubtitle(for: "Diaper", empty: "No diaper change logged yet"), symbol: "drop.fill", tint: Color(red: 0.83, green: 0.91, blue: 0.85), actionTitle: "Log diaper") {
                        openLogger("Diaper")
                    } addAction: { openLogger("Diaper") }
                    trackerCard(title: "Pumping", subtitle: lastSubtitle(for: "Pumping", empty: "No pumping session logged yet"), symbol: "heart.circle.fill", tint: Color(red: 0.96, green: 0.85, blue: 0.87), actionTitle: activePumping == nil ? "Start pumping" : "End session") {
                        activePumping == nil ? startTimer("Pumping") : stopTimer(activePumping!)
                    } addAction: { openLogger("Pumping") }
                }

                VStack(alignment: .leading, spacing: 12) {
                    sectionHeading("Today's activity", subtitle: "Your latest moments")
                    if todayRecords.isEmpty {
                        emptyState
                    } else {
                        ForEach(Array(todayRecords.prefix(5))) { record in
                            ActivityRow(record: record)
                        }
                        Button("View full activity") { selectedTab = 1 }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                    }
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { openLogger("Bottle") } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                }
                .accessibilityLabel("Add activity")
            }
        }
    }

    private var activeTimerBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Timer running", systemImage: "timer")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if let sleep = activeSleep {
                timerLine("Sleep", started: sleep.startedAt) { stopTimer(sleep) }
            }
            if let pump = activePumping {
                timerLine("Pumping", started: pump.startedAt) { stopTimer(pump) }
            }
        }
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 18))
    }

    private func timerLine(_ title: String, started: Date, stop: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(elapsed(since: started)).font(.title3.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.primary)
            }
            Spacer()
            Button("Stop", action: stop)
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.28, green: 0.43, blue: 0.37))
        }
    }

    private func metricPill(_ title: String, value: Int, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.primary)
            Text("\(value)").font(.title2.bold())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private func sectionHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.title3.bold())
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func trackerCard(title: String, subtitle: String, symbol: String, tint: Color, actionTitle: String, action: @escaping () -> Void, addAction: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.85))
                    .frame(width: 50, height: 50)
                    .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(Color.black.opacity(0.68)).lineLimit(2)
                }
                Spacer(minLength: 4)
                Button(action: addAction) {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.85))
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.75), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(title) entry")
            }
            Button(action: action) {
                Text(actionTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.black.opacity(0.88))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(.white.opacity(0.68), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .foregroundStyle(Color.black.opacity(0.88))
        .background(tint, in: RoundedRectangle(cornerRadius: 20))
        .environment(\.colorScheme, .light)
    }

    private var sleepSubtitle: String {
        if let activeSleep { return "Sleeping since \(activeSleep.startedAt.formatted(date: .omitted, time: .shortened))" }
        return lastSubtitle(for: "Sleep", empty: "No sleep session logged yet")
    }
    private var feedingSubtitle: String {
        if let activeBreastfeeding { return "Breastfeeding · \(activeBreastfeeding.details) since \(activeBreastfeeding.startedAt.formatted(date: .omitted, time: .shortened))" }
        return lastSubtitle(for: "Breastfeeding", empty: "Log breastfeeding, bottle, or solids")
    }
    private func lastSubtitle(for kind: String, empty: String) -> String {
        guard let record = records.first(where: { $0.kind == kind }) else { return empty }
        return "Last: \(record.startedAt.formatted(date: .omitted, time: .shortened)) · \(record.details.isEmpty ? kind : record.details)"
    }
    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "heart.text.clipboard").font(.largeTitle).foregroundStyle(.secondary)
            Text("A fresh start").font(.headline)
            Text("Log a feed, diaper, or nap to begin today's timeline.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(24)
        .background(.background, in: RoundedRectangle(cornerRadius: 18))
    }

    private var activityHomeView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(babies.first?.name ?? "Your baby")
                            .font(.largeTitle.weight(.semibold))
                    }
                    Spacer()
                    Button { showingFeedReminder = true } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "bell.badge")
                                .font(.system(size: 19, weight: .medium))
                            Text("Reminder")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(Color(red: 0.28, green: 0.43, blue: 0.37))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 13))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Set next feeding reminder")
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(Color(red: 0.55, green: 0.67, blue: 0.59))
                }
                if activeSleep != nil || activePumping != nil {
                    activeTimerBanner
                }
                feedFeatureCard
                naraActivityCard(
                    title: "Sleep",
                    subtitle: sleepSubtitle,
                    detail: activeSleep == nil ? lastSubtitle(for: "Sleep", empty: "No sleep session yet") : "Currently sleeping",
                    symbol: "moon.stars.fill",
                    header: Color(red: 0.84, green: 0.90, blue: 0.96),
                    actionKind: "Sleep"
                )
                naraActivityCard(
                    title: "Pump",
                    subtitle: lastSubtitle(for: "Pumping", empty: "Track a pumping session"),
                    detail: lastSubtitle(for: "Pumping", empty: "No pumping session logged yet"),
                    symbol: "drop.fill",
                    header: Color(red: 0.96, green: 0.86, blue: 0.88),
                    actionKind: "Pumping"
                )
                naraActivityCard(
                    title: "Diaper",
                    subtitle: lastSubtitle(for: "Diaper", empty: "No diaper change yet"),
                    detail: "\(todayRecords.filter { $0.kind == "Diaper" }.count) changes today",
                    symbol: "leaf.fill",
                    header: Color(red: 0.87, green: 0.92, blue: 0.85),
                    actionKind: "Diaper"
                )
                naraActivityCard(
                    title: "Solids",
                    subtitle: lastSubtitle(for: "Solids", empty: "No solid foods logged yet"),
                    detail: "\(todayRecords.filter { $0.kind == "Solids" }.count) meals today",
                    symbol: "carrot.fill",
                    header: Color(red: 0.98, green: 0.91, blue: 0.75),
                    actionKind: "Solids"
                )
                naraActivityCard(
                    title: "Routine",
                    subtitle: lastSubtitle(for: "Routine", empty: "Track tummy time, bath, and play"),
                    detail: "\(todayRecords.filter { $0.kind == "Routine" }.count) activities today",
                    symbol: "sparkles",
                    header: Color(red: 0.86, green: 0.77, blue: 0.96),
                    actionKind: "Routine"
                )
                naraActivityCard(
                    title: "Growth",
                    subtitle: lastSubtitle(for: "Growth", empty: "Track weight, height, and head size"),
                    detail: "Growth measurements and milestones",
                    symbol: "chart.bar.fill",
                    header: Color(red: 0.77, green: 0.88, blue: 0.77),
                    actionKind: "Growth"
                )
                naraActivityCard(
                    title: "Health",
                    subtitle: lastSubtitle(for: "Health", empty: "Track medical notes and vaccines"),
                    detail: "Medication, appointments, and health notes",
                    symbol: "cross.case.fill",
                    header: Color(red: 0.78, green: 0.82, blue: 0.96),
                    actionKind: "Health"
                )
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Today's activity").font(.title3.weight(.semibold))
                        Spacer()
                        Button("See history") { selectedTab = 1 }
                            .font(.subheadline.weight(.semibold))
                    }
                    if todayRecords.isEmpty {
                        emptyState
                    } else {
                        ForEach(Array(todayRecords.prefix(4))) { record in
                            ActivityRow(record: record)
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
        .environment(\.colorScheme, .dark)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { openLogger("Bottle") } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                }
                .accessibilityLabel("Add bottle")
            }
        }
    }

    private var feedFeatureCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "waterbottle.fill")
                    .font(.system(size: 20, weight: .medium))
                Text("Feed")
                    .font(.system(size: 21, weight: .semibold, design: .serif))
                Spacer()
                Button { openLogger("Bottle") } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color(red: 0.28, green: 0.48, blue: 0.37), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add bottle feeding")
            }
            .foregroundStyle(Color(red: 0.34, green: 0.30, blue: 0.22))
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(Color(red: 0.97, green: 0.90, blue: 0.70))

            if let reminderDate = nextFeedReminderDate {
                HStack(spacing: 10) {
                    Image(systemName: "bell.fill")
                        .foregroundStyle(Color(red: 0.28, green: 0.48, blue: 0.37))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nextFeedCountdown(until: reminderDate) == "Reminder time has arrived"
                            ? "Time to feed"
                            : "Next feed in \(nextFeedCountdown(until: reminderDate))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color(red: 0.30, green: 0.29, blue: 0.25))
                        Text("Expected at \(reminderDate.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Edit") { showingFeedReminder = true }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(red: 0.28, green: 0.48, blue: 0.37))
                    Button {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["otto.next-feed"])
                        nextFeedReminderTimestamp = 0
                        nextFeedReminderIntervalMinutes = 0
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear next feeding reminder")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Color(red: 0.99, green: 0.97, blue: 0.91))
            }

            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "waterbottle")
                        .font(.system(size: 27, weight: .regular))
                        .foregroundStyle(Color(red: 0.48, green: 0.42, blue: 0.30))
                        .frame(width: 54, height: 62)
                        .background(Color(red: 0.99, green: 0.97, blue: 0.91), in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Last feeding")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let lastFeed {
                            Text(lastFeed.details.isEmpty ? "Bottle" : lastFeed.details)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(lastFeed.startedAt.formatted(date: .omitted, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("No feeding logged yet")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Add a bottle to start your log")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    if let lastFeed, !lastFeed.details.isEmpty {
                        Text(lastFeed.details.components(separatedBy: " · ").last ?? "")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color(red: 0.36, green: 0.32, blue: 0.24))
                            .multilineTextAlignment(.trailing)
                            .lineLimit(2)
                    }
                }
                HStack {
                    Label("\(todayRecords.filter { $0.kind == "Bottle" }.count) today", systemImage: "clock")
                    Spacer()
                    Text("Bottle feeding")
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if feedExpanded {
                    Divider()
                    VStack(spacing: 10) {
                        ForEach(Array(records.filter { $0.kind == "Bottle" || $0.kind == "Solids" }.prefix(3))) { record in
                            HStack(alignment: .center) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.kind == "Bottle" ? "Bottle" : "Solids")
                                        .font(.subheadline.weight(.medium))
                                    Text(record.details.isEmpty ? "No additional details" : record.details)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(record.startedAt.formatted(date: .omitted, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if records.filter({ $0.kind == "Bottle" || $0.kind == "Solids" }).isEmpty {
                            Text("Your feeding entries will appear here.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                Button { withAnimation(.easeInOut(duration: 0.2)) { feedExpanded.toggle() } } label: {
                    HStack {
                        Text(feedExpanded ? "Show Less" : "Show More")
                        Spacer()
                        Image(systemName: feedExpanded ? "chevron.up" : "chevron.down")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color(red: 0.30, green: 0.46, blue: 0.36))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(Color(red: 0.16, green: 0.18, blue: 0.24))
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.black.opacity(0.045), lineWidth: 1))
        .shadow(color: .black.opacity(0.035), radius: 7, y: 2)
    }

    private var nextFeedReminderDate: Date? {
        nextFeedReminderTimestamp > 0 ? Date(timeIntervalSince1970: nextFeedReminderTimestamp) : nil
    }

    private func nextFeedCountdown(until date: Date) -> String {
        let seconds = Int(date.timeIntervalSince(now))
        guard seconds > 0 else { return "Reminder time has arrived" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 { return "In \(hours) hr \(minutes) min" }
        return "In \(max(1, minutes)) min"
    }

    private func saveNextFeedReminder(afterMinutes minutes: Int) {
        let baseDate = lastFeed?.startedAt ?? .now
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                guard granted else {
                    reminderPermissionMessage = "Allow notifications for OttoTracker in iPhone Settings to receive feeding reminders."
                    return
                }
                nextFeedReminderIntervalMinutes = minutes
                scheduleFeedReminder(from: baseDate, afterMinutes: minutes)
            }
        }
    }

    private func scheduleFeedReminder(from feedDate: Date, afterMinutes minutes: Int) {
        let reminderDate = feedDate.addingTimeInterval(TimeInterval(minutes * 60))
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["otto.next-feed"])
        nextFeedReminderTimestamp = reminderDate.timeIntervalSince1970
        guard reminderDate > .now else { return }

        let content = UNMutableNotificationContent()
        content.title = "Feeding time"
        content.body = "It's time for your baby's next feeding."
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminderDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: "otto.next-feed", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                DispatchQueue.main.async {
                    reminderPermissionMessage = "The feeding reminder couldn't be scheduled: \(error.localizedDescription)"
                }
            }
        }
    }

    private var lastFeed: ActivityRecord? {
        records.first { $0.kind == "Bottle" || $0.kind == "Solids" }
    }

    private var lastFormulaBottleAmount: String? {
        guard let bottle = records.first(where: { $0.kind == "Bottle" && $0.details.hasPrefix("Formula") }) else { return nil }
        return bottle.details.components(separatedBy: " · ")
            .first(where: { $0.hasSuffix(" oz") || $0.hasSuffix(" mL") })
    }

    private func naraActivityCard(title: String, subtitle: String, detail: String, symbol: String, header: Color, actionKind: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                Text(title).font(.system(size: 20, weight: .semibold, design: .serif))
                Spacer()
                Button { openLogger(actionKind) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Color(red: 0.28, green: 0.48, blue: 0.37), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(title)")
            }
            .foregroundStyle(Color(red: 0.34, green: 0.30, blue: 0.22))
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .background(header)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: symbol)
                    .font(.system(size: 25, weight: .regular))
                    .foregroundStyle(Color(red: 0.48, green: 0.48, blue: 0.43).opacity(0.8))
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.16, green: 0.18, blue: 0.24))
        }
        .clipShape(RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(Color.black.opacity(0.045), lineWidth: 1))
    }

    private var activityView: some View {
        List {
            if records.isEmpty {
                ContentUnavailableView("No activities yet", systemImage: "list.bullet.clipboard", description: Text("Your baby's daily log will appear here."))
            } else {
                ForEach(records) { record in ActivityRow(record: record) }
                    .onDelete { offsets in
                        for index in offsets { context.delete(records[index]) }
                    }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
        .environment(\.colorScheme, .dark)
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { openLogger("Bottle") } label: { Image(systemName: "plus") }
            }
        }
    }

    private var trendsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Totals").font(.title2.bold())
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    trendSummaryTile(
                        title: "Bottle feeds",
                        value: todayRecords.filter { $0.kind == "Bottle" }.count,
                        detail: "today",
                        symbol: "waterbottle.fill",
                        tint: Color(red: 0.36, green: 0.31, blue: 0.20)
                    )
                    trendSummaryTile(
                        title: "Diapers",
                        value: todayRecords.filter { $0.kind == "Diaper" }.count,
                        detail: "today",
                        symbol: "drop.fill",
                        tint: Color(red: 0.25, green: 0.39, blue: 0.33)
                    )
                    trendSummaryTile(
                        title: "Sleep sessions",
                        value: todayRecords.filter { $0.kind == "Sleep" && $0.endedAt != nil }.count,
                        detail: "today",
                        symbol: "moon.zzz.fill",
                        tint: Color(red: 0.32, green: 0.37, blue: 0.52)
                    )
                    trendSummaryTile(
                        title: "Pump sessions",
                        value: todayRecords.filter { $0.kind == "Pumping" && $0.endedAt != nil }.count,
                        detail: "today",
                        symbol: "heart.fill",
                        tint: Color(red: 0.47, green: 0.31, blue: 0.39)
                    )
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Trends").font(.headline)
                        Spacer()
                        Text("Last 7 days")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Chart {
                        ForEach(lastSevenDays.indices, id: \.self) { index in
                            let item = lastSevenDays[index]
                            BarMark(x: .value("Day", item.day, unit: .day), y: .value("Entries", item.count))
                                .foregroundStyle(Color(red: 0.48, green: 0.65, blue: 0.75))
                                .cornerRadius(5)
                        }
                    }
                    .frame(height: 190)
                    .chartYAxis { AxisMarks(position: .leading) }
                }
                .padding(14)
                .background(Color(red: 0.16, green: 0.18, blue: 0.24), in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Activity breakdown").font(.headline)
                    trendRow("Bottle feeding", count: recordsInLastSevenDays.filter { $0.kind == "Bottle" }.count, icon: "waterbottle")
                    trendRow("Solids", count: recordsInLastSevenDays.filter { $0.kind == "Solids" }.count, icon: "carrot")
                    trendRow("Diapers", count: recordsInLastSevenDays.filter { $0.kind == "Diaper" }.count, icon: "drop")
                    trendRow("Sleep sessions", count: recordsInLastSevenDays.filter { $0.kind == "Sleep" && $0.endedAt != nil }.count, icon: "moon.zzz")
                    trendRow("Pumping", count: recordsInLastSevenDays.filter { $0.kind == "Pumping" && $0.endedAt != nil }.count, icon: "heart")
                }
                .padding(14)
                .background(Color(red: 0.16, green: 0.18, blue: 0.24), in: RoundedRectangle(cornerRadius: 16))
                Text("Trends summarize the entries you record. They are not medical assessments.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
        .environment(\.colorScheme, .dark)
        .navigationTitle("Trends")
    }

    private func trendSummaryTile(title: String, value: Int, detail: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
            Text("\(value)")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 122, alignment: .leading)
        .padding(13)
        .background(Color(red: 0.16, green: 0.18, blue: 0.24), in: RoundedRectangle(cornerRadius: 15))
    }

    private var lastSevenDays: [(day: Date, count: Int)] {
        let calendar = Calendar.current
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -6 + offset, to: calendar.startOfDay(for: .now)) else { return nil }
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            let count = records.filter { $0.startedAt >= day && $0.startedAt < next }.count
            return (day, count)
        }
    }
    private var recordsInLastSevenDays: [ActivityRecord] {
        let start = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .distantPast
        return records.filter { $0.startedAt >= start }
    }
    private func trendRow(_ title: String, count: Int, icon: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text("\(count)").font(.headline.monospacedDigit())
        }
        .font(.subheadline)
    }

    private var guidesView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Guides")
                        .font(.largeTitle.weight(.bold))
                    Text("Helpful reads for the little moments.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                guideLink(
                    title: "Newborn sleep basics",
                    subtitle: "Understanding naps, wake windows, and bedtime routines.",
                    symbol: "moon.zzz.fill",
                    tint: Color(red: 0.28, green: 0.34, blue: 0.48),
                    sections: [
                        ("Start with cues", "Watch for your baby's individual sleepy cues, such as looking away, yawning, or becoming less engaged."),
                        ("Keep routines simple", "A short, repeatable wind-down routine can help signal that it is time to rest."),
                        ("Safe sleep comes first", "Use a firm, flat sleep surface and follow current safe-sleep guidance from your pediatric care team.")
                    ]
                )
                guideLink(
                    title: "Bottle-feeding basics",
                    subtitle: "A practical guide to preparing and tracking feeds.",
                    symbol: "waterbottle.fill",
                    tint: Color(red: 0.48, green: 0.39, blue: 0.22),
                    sections: [
                        ("Follow preparation directions", "Prepare formula exactly as directed on its packaging and use safe handling practices."),
                        ("Follow baby's cues", "Pause when your baby shows signs of needing a break and avoid pressuring them to finish a bottle."),
                        ("Track what matters", "Recording the time, amount, and type of milk can help you discuss feeding patterns with your care team.")
                    ]
                )
                guideLink(
                    title: "Diaper changes",
                    subtitle: "What to record and how to spot changes in routine.",
                    symbol: "drop.fill",
                    tint: Color(red: 0.28, green: 0.42, blue: 0.34),
                    sections: [
                        ("Keep a simple log", "Recording wet and dirty diapers can help you notice patterns over time."),
                        ("Notice changes", "If you are concerned about output, color, or consistency, contact your pediatric care team.")
                    ]
                )
                guideLink(
                    title: "Everyday development",
                    subtitle: "Small ways to support play, connection, and milestones.",
                    symbol: "sparkles",
                    tint: Color(red: 0.42, green: 0.34, blue: 0.47),
                    sections: [
                        ("Talk and connect", "Talking, singing, reading, and responding to your baby's sounds support connection and learning."),
                        ("Follow their lead", "Offer age-appropriate, supervised play and let your baby set the pace."),
                        ("Milestones vary", "Babies develop at different rates. Bring questions or concerns to your pediatric care team.")
                    ]
                )
                Text("Guides are general educational information, not medical advice. Follow guidance from your baby's healthcare professional.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(16)
        }
        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
        .navigationTitle("Guides")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func guideLink(title: String, subtitle: String, symbol: String, tint: Color, sections: [(String, String)]) -> some View {
        NavigationLink {
            GuideArticleView(title: title, sections: sections)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(tint, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(Color(red: 0.16, green: 0.18, blue: 0.24), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private var accountView: some View {
        List {
            Section("Baby") {
                if let baby = babies.first {
                    NavigationLink {
                        BabyProfileEditor(baby: baby)
                    } label: {
                        Label("Baby profile", systemImage: "person.crop.circle")
                    }
                }
            }
            Section("Care tools") {
                NavigationLink {
                    ReminderCenter()
                } label: {
                    Label("Reminders", systemImage: "bell.badge")
                }
                NavigationLink {
                    OwletMonitorView()
                } label: {
                    Label("Baby monitor", systemImage: "heart.text.square")
                }
            }
            Section("More tracking") {
                moreRow("Growth", symbol: "ruler", kind: "Growth")
                moreRow("Health & medication", symbol: "cross.case", kind: "Health")
                moreRow("Milestones", symbol: "star", kind: "Milestone")
                moreRow("Routine", symbol: "sparkles", kind: "Routine")
                moreRow("Notes", symbol: "note.text", kind: "Note")
            }
            Section("Settings") {
                NavigationLink {
                    Text("Notification preferences are managed in iPhone Settings and in the Reminders screen.")
                        .padding()
                        .navigationTitle("Settings")
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                NavigationLink {
                    Text("OttoTracker is currently designed for one caregiver on this iPhone. Shared caregiver access is planned for a future update.")
                        .padding()
                        .navigationTitle("Family")
                } label: {
                    Label("Family & sharing", systemImage: "person.2")
                }
            }
            Section("Help & social") {
                Link(destination: URL(string: "https://github.com/Tnieson/Otto-Stats")!) {
                    Label("Help & support", systemImage: "questionmark.circle")
                }
                Link(destination: URL(string: "https://github.com/Tnieson/Otto-Stats")!) {
                    Label("OttoTracker on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            }
            Section("OttoTracker") {
                LabeledContent("Data", value: "Stored on this iPhone")
                LabeledContent("Version", value: "0.2.0")
                Text("Caregiver sync and data export are planned for a future update.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
        .environment(\.colorScheme, .dark)
        .navigationTitle("Account")
    }
    private func moreRow(_ title: String, symbol: String, kind: String) -> some View {
        Button { openLogger(kind) } label: {
            Label(title, systemImage: symbol).foregroundStyle(.primary)
        }
    }

    private func openLogger(_ kind: String) {
        loggerKind = kind
        showingLogger = true
    }
    private func startTimer(_ kind: String, details: String = "") {
        guard !records.contains(where: { $0.kind == kind && $0.endedAt == nil }) else { return }
        context.insert(ActivityRecord(kind: kind, details: details, startedAt: .now))
    }
    private func stopTimer(_ record: ActivityRecord) {
        record.endedAt = .now
    }
    private func elapsed(since start: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
    }
}


struct GuideArticleView: View {
    let title: String
    let sections: [(String, String)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 7) {
                        Text(section.0)
                            .font(.title3.weight(.semibold))
                        Text(section.1)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .padding(16)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct NextFeedReminderEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var intervalMinutes: Int
    let lastFeedDate: Date?
    let onSave: (Int) -> Void

    init(lastFeedDate: Date?, initialMinutes: Int, onSave: @escaping (Int) -> Void) {
        self.lastFeedDate = lastFeedDate
        _intervalMinutes = State(initialValue: min(480, max(30, initialMinutes)))
        self.onSave = onSave
    }

    private var estimatedReminderDate: Date {
        (lastFeedDate ?? .now).addingTimeInterval(TimeInterval(intervalMinutes * 60))
    }

    private var intervalLabel: String {
        let hours = intervalMinutes / 60
        let minutes = intervalMinutes % 60
        if minutes == 0 { return "\(hours) hr" }
        if hours == 0 { return "\(minutes) min" }
        return "\(hours) hr \(minutes) min"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Time after last feed") {
                    Picker("Remind me after", selection: $intervalMinutes) {
                        ForEach(Array(stride(from: 30, through: 480, by: 30)), id: \.self) { minutes in
                            let hours = minutes / 60
                            let remainder = minutes % 60
                            Text(remainder == 0 ? "\(hours) hour\(hours == 1 ? "" : "s")" : (hours == 0 ? "30 minutes" : "\(hours) hr 30 min"))
                                .tag(minutes)
                        }
                    }
                    if let lastFeedDate {
                        LabeledContent("Last feed", value: lastFeedDate.formatted(date: .omitted, time: .shortened))
                    } else {
                        Text("No feed has been logged yet. The timer will start from now.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    LabeledContent("Reminder time", value: estimatedReminderDate.formatted(date: .omitted, time: .shortened))
                    Text("The reminder is calculated from the last logged feed. Logging another bottle or solids entry resets the countdown.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Feeding timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set timer") {
                        onSave(intervalMinutes)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

struct ActivityRow: View {
    let record: ActivityRecord
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: record.symbol)
                .font(.headline)
                .foregroundStyle(Color(red: 0.28, green: 0.43, blue: 0.37))
                .frame(width: 40, height: 40)
                .background(Color.green.opacity(0.10), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(record.kind).font(.subheadline.weight(.semibold))
                if !record.details.isEmpty {
                    Text(record.details).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(record.startedAt.formatted(date: .omitted, time: .shortened))
                    .font(.caption.weight(.medium))
                if let end = record.endedAt {
                    Text(durationText(from: record.startedAt, to: end))
                        .font(.caption2).foregroundStyle(.secondary)
                } else if record.kind != "Bottle" && record.kind != "Solids" {
                    Text("In progress").font(.caption2).foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 4)
    }
    private func durationText(from start: Date, to end: Date) -> String {
        let minutes = max(0, Int(end.timeIntervalSince(start) / 60))
        if minutes >= 60 { return "\(minutes / 60) hr \(minutes % 60) min" }
        return "\(minutes) min"
    }
}

struct ActivityLogger: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kind: String
    @State private var details = ""
    @State private var startedAt = Date.now
    @State private var endedAt = Date.now
    @State private var includeEnd = false
    @State private var milkType = "Formula"
    @State private var formulaName = ""
    @State private var amount = ""
    @State private var amountUnit = "oz"
    private let lastBottleAmount: String?
    private let formulaSuggestions = [
        "Similac", "Enfamil", "Kendamil", "Bobbie", "ByHeart",
        "Gerber Good Start", "Earth's Best", "Parent's Choice", "Kirkland"
    ]
    let onSave: (String, String, Date, Date?) -> Void

    private let kinds = ["Bottle", "Pumping", "Solids", "Diaper", "Sleep", "Growth", "Health", "Milestone", "Routine", "Note"]

    init(initialKind: String, lastBottleAmount: String? = nil, onSave: @escaping (String, String, Date, Date?) -> Void) {
        _kind = State(initialValue: initialKind)
        self.lastBottleAmount = lastBottleAmount
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("What happened?") {
                    Picker("Activity", selection: $kind) {
                        ForEach(kinds, id: \.self) { Text($0).tag($0) }
                    }
                    if kind == "Bottle" {
                        Picker("Milk", selection: $milkType) {
                            Text("Formula").tag("Formula")
                            Text("Breast milk").tag("Breast milk")
                            Text("Donor milk").tag("Donor milk")
                        }
                        if milkType == "Formula" {
                            TextField("Select or type formula brand", text: $formulaName)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                            VStack(alignment: .leading, spacing: 7) {
                                Text("Quick fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(formulaSuggestions, id: \.self) { suggestion in
                                            Button(suggestion) { formulaName = suggestion }
                                                .font(.subheadline.weight(.medium))
                                                .buttonStyle(.bordered)
                                                .tint(formulaName == suggestion ? .green : .secondary)
                                        }
                                    }
                                }
                            }
                        }
                        HStack {
                            TextField("Amount", text: $amount)
                                .keyboardType(.decimalPad)
                            Picker("Unit", selection: $amountUnit) {
                                Text("oz").tag("oz")
                                Text("mL").tag("mL")
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 130)
                        }
                        if let lastBottleAmount {
                            Button {
                                let parts = lastBottleAmount.split(separator: " ")
                                if parts.count == 2 {
                                    amount = String(parts[0])
                                    amountUnit = String(parts[1])
                                }
                            } label: {
                                Label("Use last amount · \\(lastBottleAmount)", systemImage: "arrow.uturn.backward")
                                    .font(.subheadline.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                        }
                    } else if kind == "Diaper" {
                        Picker("Diaper", selection: $details) {
                            Text("Wet").tag("Wet")
                            Text("Dirty").tag("Dirty")
                            Text("Both").tag("Wet + dirty")
                            Text("Dry").tag("Dry")
                        }
                    } else {
                        TextField(detailsPrompt, text: $details, axis: .vertical).lineLimit(2...4)
                    }
                }
                Section("Time") {
                    DatePicker("Started", selection: $startedAt)
                    if kind != "Bottle" && kind != "Solids" {
                        Toggle("Add end time", isOn: $includeEnd)
                        if includeEnd { DatePicker("Ended", selection: $endedAt) }
                    }
                }
                Section {
                    Text("You can edit or delete entries from the Activity tab. Timer sessions remain saved if you leave the screen.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Log activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let savedDetails: String
                        if kind == "Bottle" {
                            let name = formulaName.trimmingCharacters(in: .whitespacesAndNewlines)
                            let amountText = amount.trimmingCharacters(in: .whitespacesAndNewlines)
                            let product = milkType == "Formula" && !name.isEmpty ? " · " + name : ""
                            let quantity = amountText.isEmpty ? "" : " · " + amountText + " " + amountUnit
                            savedDetails = milkType + product + quantity
                        } else {
                            savedDetails = details.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                        onSave(kind, savedDetails, startedAt, includeEnd ? endedAt : nil)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
    private var detailsPrompt: String {
        switch kind {
        case "Bottle": return "Milk type and amount (e.g. formula, 4 oz)"
        case "Pumping": return "Amount pumped or notes"
        case "Solids": return "Food offered"
        case "Growth": return "Weight, length, or head size"
        case "Health": return "Medication, dose, or health note"
        case "Milestone": return "Milestone"
        case "Routine": return "Tummy time, bath, story time..."
        default: return "Notes (optional)"
        }
    }
}

struct BabyProfileEditor: View {
    @Bindable var baby: BabyProfile
    var body: some View {
        Form {
            Section("Baby profile") {
                TextField("Baby's name", text: $baby.name)
                DatePicker("Birthday", selection: $baby.birthDate, displayedComponents: .date)
            }
        }
        .navigationTitle("Baby profile")
    }
}
