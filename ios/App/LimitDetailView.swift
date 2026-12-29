import SwiftUI

struct LimitDetailView: View {
    var model: LimitsModel
    var id: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmingDelete = false
    /// The slider's value while it is being moved, saved when it is let go.
    @State private var dragged: Double?

    var body: some View {
        if let limit = model.limit(id) {
            let pace = model.pace(for: limit)
            List {
                usageSection(limit)
                if let pace {
                    verdictSection(limit, pace)
                    numbersSection(limit, pace)
                } else {
                    missingSection(limit)
                }
                Section {
                    Button("Delete this limit", role: .destructive) { confirmingDelete = true }
                }
            }
            .navigationTitle(limit.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Edit") { editing = true } }
            .sheet(isPresented: $editing) {
                LimitEditor(limit: limit, daysOff: model.snapshot.daysOff, isNew: false) { model.save($0, daysOff: $1) }
            }
            .confirmationDialog("Delete this limit and its history?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    model.delete(id)
                    dismiss()
                }
            }
        }
    }

    private func usageSection(_ limit: Limit) -> some View {
        let used = limit.currentUsed(at: model.now)
        let shown = dragged ?? used.map { Double(limit.showsRemaining ? 100 - $0 : $0) }
        let save = { (value: Double) in
            let whole = Int(min(max(value, 0), 100).rounded())
            model.record(limit.showsRemaining ? 100 - whole : whole, for: id)
        }
        let start = limit.showsRemaining ? 100.0 : 0
        return Section(limit.showsRemaining ? "Remaining" : "Used so far") {
            HStack {
                Button("Decrease by 1%", systemImage: "minus") { save((shown ?? start) - 1) }
                Spacer()
                Text(shown.map { percent($0) } ?? "–")
                    .font(.largeTitle.bold().monospacedDigit())
                    .contentTransition(.numericText())
                Spacer()
                Button("Increase by 1%", systemImage: "plus") { save((shown ?? start) + 1) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .controlSize(.large)

            Slider(value: Binding(get: { shown ?? start }, set: { dragged = $0.rounded() }), in: 0...100) {
                Text("Usage")
            } onEditingChanged: { moving in
                if !moving, let value = dragged {
                    save(value)
                    dragged = nil
                }
            }

            if let used, let updatedAt = limit.updatedAt {
                let stale = limit.isStale(at: model.now)
                HStack {
                    Text("Updated \(age(of: updatedAt, at: model.now))")
                        .foregroundStyle(stale ? Color.orange : Color.secondary)
                    Spacer()
                    if stale {
                        Button("Still \(percent(shown ?? 0))") { model.record(used, for: id) }
                    }
                }
                .font(.footnote)
            }
        }
    }

    private func verdictSection(_ limit: Limit, _ pace: Pace) -> some View {
        let stale = limit.isStale(at: model.now)
        let color = stale ? Color.secondary : pace.status.color
        return Section("Your pace") {
            HStack(spacing: 14) {
                Image(systemName: pace.status.symbol)
                    .font(.title2.bold())
                    .foregroundStyle(color)
                    .frame(width: 48, height: 48)
                    .background(color.opacity(0.15), in: .rect(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(pace.status.title).font(.title3.bold()).foregroundStyle(color)
                    Text(pace.advice(for: limit.window, now: model.now)).font(.subheadline)
                }
            }
            .padding(.vertical, 4)
            if stale {
                Text("Out of date. Update your usage for a current verdict.").font(.footnote).foregroundStyle(.orange)
            }
            VStack(alignment: .leading, spacing: 8) {
                PaceBar(pace: pace, dimmed: stale)
                Text("The mark is even pace: \(percent(pace.evenPace)).").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private func numbersSection(_ limit: Limit, _ pace: Pace) -> some View {
        Section {
            LabeledContent("Resets") {
                Text(pace.reset, format: .dateTime.weekday(.wide).day().month().hour().minute())
            }
            if pace.status != .limit {
                if let projected = pace.projected {
                    LabeledContent("Projected at reset", value: percent(min(projected, 999)))
                }
                if let hit = pace.hitsLimitAt {
                    LabeledContent("Reaches 100%") {
                        Text(hit, format: .dateTime.weekday(.wide).hour().minute())
                    }
                }
            }
        }
    }

    private func missingSection(_ limit: Limit) -> some View {
        Section("Your pace") {
            if limit.cycle(at: model.now) != nil {
                Text("Enter what your provider shows now to see your pace.")
            } else if limit.window == .fiveHours {
                Text("This window has ended. Start the next one when you send your first message.")
                Button("Started just now") { model.startWindow(for: id) }
            } else {
                Text("Set when this limit resets to see your pace.")
                Button("Set the reset") { editing = true }
            }
        }
    }
}
