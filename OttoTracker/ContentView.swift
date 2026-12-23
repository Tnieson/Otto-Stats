import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ActivityRecord.startedAt, order: .reverse) private var records: [ActivityRecord]
    @Query private var babies: [BabyProfile]
    @State private var showingLogger = false
    @State private var selectedKind = "Feeding"
    @State private var selectedTab = 0

    private let kinds = ["Feeding", "Diaper", "Sleep"]

    private var todayRecords: [ActivityRecord] {
        records.filter { Calendar.current.isDateInToday($0.startedAt) }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                dashboard
                    .navigationTitle("OttoTracker")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { showingLogger = true } label: {
                                Image(systemName: "plus.circle.fill")
                            }
                            .accessibilityLabel("Add activity")
                        }
                    }
            }
            .tabItem { Label("Today", systemImage: "house.fill") }
            .tag(0)

            NavigationStack {
                history
                    .navigationTitle("Activity")
            }
            .tabItem { Label("History", systemImage: "clock") }
            .tag(1)

            NavigationStack {
                settings
                    .navigationTitle("Baby")
            }
            .tabItem { Label("Baby", systemImage: "person.crop.circle") }
            .tag(2)
        }
        .tint(Color(red: 0.30, green: 0.48, blue: 0.43))
        .sheet(isPresented: $showingLogger) {
            ActivityLogger { kind, details, start, end in
                context.insert(ActivityRecord(kind: kind, details: details, startedAt: start, endedAt: end))
            }
            .presentationDetents([.medium, .large])
        }
        .task {
            if babies.isEmpty {
                context.insert(BabyProfile())
            }
        }
    }

    private var dashboard: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(Date.now.formatted(date: .complete, time: .omitted))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("How's your little one?")
                        .font(.title2.bold())
                }

                HStack(spacing: 12) {
                    summaryCard("Feeds", count: todayRecords.filter { $0.kind == "Feeding" }.count, icon: "waterbottle.fill")
                    summaryCard("Diapers", count: todayRecords.filter { $0.kind == "Diaper" }.count, icon: "leaf.fill")
                    summaryCard("Sleep", count: todayRecords.filter { $0.kind == "Sleep" }.count, icon: "moon.zzz.fill")
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Quick log").font(.headline)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        quickButton("Feed", kind: "Feeding", icon: "waterbottle.fill")
                        quickButton("Diaper", kind: "Diaper", icon: "leaf.fill")
                        quickButton("Sleep", kind: "Sleep", icon: "moon.zzz.fill")
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Recent activity").font(.headline)
                        Spacer()
                        Button("See all") { selectedTab = 1 }
                            .font(.subheadline)
                    }
                    if todayRecords.isEmpty {
                        ContentUnavailableView("No activities yet", systemImage: "heart.text.clipboard", description: Text("Log a feed, diaper change, or sleep session to get started."))
                            .frame(minHeight: 170)
                    } else {
                        ForEach(Array(todayRecords.prefix(5))) { record in
                            ActivityRow(record: record)
                        }
                    }
                }
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func summaryCard(_ title: String, count: Int, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.title3).foregroundStyle(.teal)
            Text("\(count)").font(.title.bold()).contentTransition(.numericText())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 18))
    }

    private func quickButton(_ title: String, kind: String, icon: String) -> some View {
        Button {
            selectedKind = kind
            showingLogger = true
        } label: {
            VStack(spacing: 9) {
                Image(systemName: icon).font(.title2)
                Text(title).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(.primary)
            .background(.background, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private var history: some View {
        List {
            if records.isEmpty {
                ContentUnavailableView("Nothing logged yet", systemImage: "clock", description: Text("Your baby's activity history will appear here."))
            } else {
                ForEach(records) { record in
                    ActivityRow(record: record)
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(records[index]) }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var settings: some View {
        Form {
            Section("Baby profile") {
                if let baby = babies.first {
                    TextField("Baby's name", text: Binding(
                        get: { baby.name },
                        set: { baby.name = $0 }
                    ))
                    DatePicker("Birthday", selection: Binding(
                        get: { baby.birthDate },
                        set: { baby.birthDate = $0 }
                    ), displayedComponents: .date)
                }
            }
            Section("About OttoTracker") {
                LabeledContent("Storage", value: "On this iPhone")
                LabeledContent("Version", value: "0.1.0")
                Text("Your entries stay on this device. Caregiver sync will be added in a future version.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
                .foregroundStyle(.teal)
                .frame(width: 40, height: 40)
                .background(.teal.opacity(0.12), in: Circle())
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
                    Text(record.startedAt..<end, format: .components(style: . abbreviated))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct ActivityLogger: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kind = "Feeding"
    @State private var details = ""
    @State private var startedAt = Date.now
    @State private var endedAt = Date.now
    @State private var includeEnd = false

    let onSave: (String, String, Date, Date?) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Activity") {
                    Picker("Type", selection: $kind) {
                        ForEach(["Feeding", "Diaper", "Sleep"], id: \.self) { Text($0).tag($0) }
                    }
                    TextField(detailPrompt, text: $details, axis: .vertical)
                        .lineLimit(2...4)
                    DatePicker("Started", selection: $startedAt)
                    if kind == "Sleep" {
                        Toggle("Add end time", isOn: $includeEnd)
                        if includeEnd { DatePicker("Ended", selection: $endedAt) }
                    }
                }
                Section {
                    Text("Entries are saved locally on this iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Log activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(kind, details.trimmingCharacters(in: .whitespacesAndNewlines), startedAt, kind == "Sleep" && includeEnd ? endedAt : nil)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private var detailPrompt: String {
        switch kind {
        case "Feeding": return "Type, amount, or duration (optional)"
        case "Diaper": return "Wet, dirty, or both (optional)"
        default: return "Notes (optional)"
        }
    }
}
