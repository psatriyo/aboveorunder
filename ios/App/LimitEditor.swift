import SwiftUI

struct LimitEditor: View {
    @State var limit: Limit
    @State var daysOff: Set<Int>
    var isNew: Bool
    var onSave: (Limit, Set<Int>) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var nextReset = Date()
    @State private var monthDay = 1

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("For example: Claude, all models", text: $limit.name)
                }
                Section {
                    // Changing the window of a limit in use would make its readings meaningless.
                    if isNew {
                        Picker("Resets", selection: $limit.window) {
                            ForEach(LimitWindow.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    switch limit.window {
                    case .week:
                        DatePicker("Next reset", selection: $nextReset, in: range(days: 7))
                    case .fiveHours:
                        DatePicker("Window ends", selection: $nextReset, in: Date()...Date().addingTimeInterval(5 * 3600))
                    case .month:
                        Picker("Day of the month", selection: $monthDay) {
                            ForEach(1...31, id: \.self) { Text($0, format: .number) }
                        }
                        DatePicker("Time", selection: $nextReset, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("When it resets")
                } footer: {
                    if limit.window == .month { Text("In shorter months it resets on the last day.") }
                }
                Section("Your provider shows") {
                    Picker("Your provider shows", selection: $limit.showsRemaining) {
                        Text("Used so far").tag(false)
                        Text("Remaining").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                if limit.window != .fiveHours {
                    Section {
                        ForEach(weekdays, id: \.self) { day in
                            Toggle(Calendar.current.weekdaySymbols[day - 1], isOn: Binding(
                                get: { daysOff.contains(day) },
                                set: { on in
                                    if !on { daysOff.remove(day) } else if daysOff.count < 6 { daysOff.insert(day) }
                                }
                            ))
                        }
                    } header: {
                        Text("Days off")
                    } footer: {
                        Text("Even pace skips these days, for all your weekly and monthly limits.")
                    }
                }
            }
            .navigationTitle(isNew ? "Add a limit" : "Edit limit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear(perform: fill)
            .onChange(of: limit.window) { _, _ in fill() }
        }
    }

    /// Weekday numbers starting on the day the user's calendar starts.
    private var weekdays: [Int] {
        (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 }
    }

    private func range(days: Int) -> ClosedRange<Date> {
        Date()...Date().addingTimeInterval(Double(days) * 86400)
    }

    private func fill() {
        let now = Date()
        let calendar = Calendar.current
        if let cycle = limit.cycle(at: now) {
            nextReset = cycle.end
        } else {
            switch limit.window {
            case .week: nextReset = now.addingTimeInterval(7 * 86400 - 60)
            case .fiveHours: nextReset = now.addingTimeInterval(5 * 3600 - 60)
            case .month: nextReset = calendar.startOfDay(for: now)
            }
        }
        monthDay = limit.monthDay ?? calendar.component(.day, from: now)
    }

    private func save() {
        limit.name = String(limit.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        let calendar = Calendar.current
        switch limit.window {
        case .week: limit.anchor = nextReset
        case .fiveHours: limit.anchor = nextReset.addingTimeInterval(-5 * 3600)
        case .month:
            limit.monthDay = monthDay
            limit.monthMinutes = calendar.component(.hour, from: nextReset) * 60 + calendar.component(.minute, from: nextReset)
        }
        onSave(limit, daysOff)
        dismiss()
    }
}
