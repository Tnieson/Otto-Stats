import SwiftUI
import SwiftData
import Charts
import Combine

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ActivityRecord.startedAt, order: .reverse) private var records: [ActivityRecord]
    @Query private var babies: [BabyProfile]
    @State private var selectedTab = 0
    @State private var showingLogger = false
    @State private var loggerKind = "Bottle"
    @State private var now = Date.now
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
            NavigationStack { todayView }
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(0)
            NavigationStack { activityView }
                .tabItem { Label("Activity", systemImage: "list.bullet") }
                .tag(1)
            NavigationStack { trendsView }
                .tabItem { Label("Trends", systemImage: "chart.bar.xaxis") }
                .tag(2)
            NavigationStack { moreView }
                .tabItem { Label("More", systemImage: "square.grid.2x2") }
                .tag(3)
        }
        .tint(Color(red: 0.28, green: 0.43, blue: 0.37))
        .sheet(isPresented: $showingLogger) {
            ActivityLogger(initialKind: loggerKind) { kind, details, start, end in
                context.insert(ActivityRecord(kind: kind, details: details, startedAt: start, endedAt: end))
            }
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
            if let feed = activeBreastfeeding {
                timerLine("Breastfeeding · \(feed.details)", started: feed.startedAt) { stopTimer(feed) }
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
        .navigationTitle("Activity")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { openLogger("Bottle") } label: { Image(systemName: "plus") }
            }
        }
    }

    private var trendsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Your baby's patterns").font(.title2.bold())
                Text("A simple view of activity over the last 7 days.")
                    .font(.subheadline).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Daily activity").font(.headline)
                    Chart {
                        ForEach(lastSevenDays.indices, id: \.self) { index in
                            let item = lastSevenDays[index]
                            BarMark(x: .value("Day", item.day, unit: .day), y: .value("Entries", item.count))
                                .foregroundStyle(Color(red: 0.48, green: 0.65, blue: 0.55))
                                .cornerRadius(5)
                        }
                    }
                    .frame(height: 210)
                    .chartYAxis { AxisMarks(position: .leading) }
                }
                .padding()
                .background(.background, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 10) {
                    Text("This week").font(.headline)
                    trendRow("Feeding", count: recordsInLastSevenDays.filter { ["Breastfeeding", "Bottle", "Solids"].contains($0.kind) }.count, icon: "waterbottle")
                    trendRow("Diapers", count: recordsInLastSevenDays.filter { $0.kind == "Diaper" }.count, icon: "drop")
                    trendRow("Sleep sessions", count: recordsInLastSevenDays.filter { $0.kind == "Sleep" && $0.endedAt != nil }.count, icon: "moon.zzz")
                    trendRow("Pumping", count: recordsInLastSevenDays.filter { $0.kind == "Pumping" && $0.endedAt != nil }.count, icon: "heart")
                }
                .padding()
                .background(.background, in: RoundedRectangle(cornerRadius: 18))
                Text("Trends are summaries of the entries you record, not medical assessments.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Trends")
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

    private var moreView: some View {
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
            }
            Section("More tracking") {
                moreRow("Growth", symbol: "ruler", kind: "Growth")
                moreRow("Health & medication", symbol: "cross.case", kind: "Health")
                moreRow("Milestones", symbol: "star", kind: "Milestone")
                moreRow("Routine", symbol: "sparkles", kind: "Routine")
                moreRow("Notes", symbol: "note.text", kind: "Note")
            }
            Section("OttoTracker") {
                LabeledContent("Data", value: "Stored on this iPhone")
                LabeledContent("Version", value: "0.2.0")
                Text("Caregiver sync and data export are planned for a future update.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("More")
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
                } else {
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
    private let formulaSuggestions = [
        "Similac", "Enfamil", "Kendamil", "Bobbie", "ByHeart",
        "Gerber Good Start", "Earth's Best", "Parent's Choice", "Kirkland"
    ]
    let onSave: (String, String, Date, Date?) -> Void

    private let kinds = ["Breastfeeding", "Bottle", "Pumping", "Solids", "Diaper", "Sleep", "Growth", "Health", "Milestone", "Routine", "Note"]

    init(initialKind: String, onSave: @escaping (String, String, Date, Date?) -> Void) {
        _kind = State(initialValue: initialKind)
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
                    } else if kind == "Diaper" {
                        Picker("Diaper", selection: $details) {
                            Text("Wet").tag("Wet")
                            Text("Dirty").tag("Dirty")
                            Text("Both").tag("Wet + dirty")
                            Text("Dry").tag("Dry")
                        }
                    } else if kind == "Breastfeeding" {
                        Picker("Side", selection: $details) {
                            Text("Left side").tag("Left side")
                            Text("Right side").tag("Right side")
                            Text("Both sides").tag("Both sides")
                        }
                    } else {
                        TextField(detailsPrompt, text: $details, axis: .vertical).lineLimit(2...4)
                    }
                }
                Section("Time") {
                    DatePicker("Started", selection: $startedAt)
                    Toggle("Add end time", isOn: $includeEnd)
                    if includeEnd { DatePicker("Ended", selection: $endedAt) }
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
