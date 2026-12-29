import SwiftUI

struct LimitsView: View {
    var model: LimitsModel
    @State private var adding = false
    @State private var path: [UUID] = []
    private let tick = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack(path: $path) {
            List(model.snapshot.sorted(at: model.now)) { limit in
                NavigationLink(value: limit.id) {
                    LimitRow(limit: limit, pace: model.pace(for: limit), now: model.now)
                }
            }
            .overlay {
                if model.snapshot.limits.isEmpty {
                    ContentUnavailableView {
                        Label("Is your AI usage above or under pace?", systemImage: "gauge.with.needle")
                    } description: {
                        Text("Add a limit with its reset time, then enter the percentage your provider shows.")
                    } actions: {
                        Button("Add a limit") { adding = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Above or Under")
            .navigationDestination(for: UUID.self) { LimitDetailView(model: model, id: $0) }
            .toolbar {
                Button("Add a limit", systemImage: "plus") { adding = true }
                    .disabled(model.snapshot.limits.count >= LimitsModel.maxLimits)
            }
            .sheet(isPresented: $adding) {
                LimitEditor(limit: Limit(), daysOff: model.snapshot.daysOff, isNew: true) { model.save($0, daysOff: $1) }
            }
        }
        .onReceive(tick) { _ in model.reload() }
        #if DEBUG
        .onAppear {
            // For the screenshots taken in CI.
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-openFirst"), let first = model.snapshot.sorted(at: model.now).first { path = [first.id] }
            if arguments.contains("-openEditor") { adding = true }
        }
        #endif
    }
}

private struct LimitRow: View {
    var limit: Limit
    var pace: Pace?
    var now: Date

    var body: some View {
        let stale = limit.isStale(at: now)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.title).font(.headline)
                Spacer()
                if let pace {
                    Text(pace.status.title)
                        .font(.subheadline.bold())
                        .foregroundStyle(stale ? Color.secondary : pace.status.color)
                }
            }
            if let pace {
                PaceBar(pace: pace, dimmed: stale)
                Text("\(percent(pace.used)) used · resets in \(duration(pace.reset.timeIntervalSince(now)))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("Needs a new number").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
