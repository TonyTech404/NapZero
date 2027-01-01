import NapCore
import Observation
import SwiftUI

/// Breaks the user saved here, sent to the watch each time they change.
@MainActor @Observable
final class BreakStore {
    static let shared = BreakStore()
    private static let key = "breaks"

    private(set) var breaks: [SavedBreak] =
        UserDefaults.standard.data(forKey: key).flatMap(SavedBreak.list) ?? []

    func save(_ saved: SavedBreak) {
        if let index = breaks.firstIndex(where: { $0.id == saved.id }) {
            breaks[index] = saved
        } else {
            breaks.append(saved)
        }
        store()
    }

    func delete(at offsets: IndexSet) {
        breaks.remove(atOffsets: offsets)
        store()
    }

    func move(from offsets: IndexSet, to index: Int) {
        breaks.move(fromOffsets: offsets, toOffset: index)
        store()
    }

    /// The watch only needs the list. Without Pro it gets an empty one, and the breaks stay here.
    func sendToWatch() {
        guard let data = SavedBreak.data(from: ProStore.shared.isUnlocked ? breaks : []) else { return }
        WatchLink.shared.share(data, as: .breaks)
    }

    private func store() {
        UserDefaults.standard.set(SavedBreak.data(from: breaks), forKey: Self.key)
        sendToWatch()
    }
}

struct BreaksView: View {
    private let store = BreakStore.shared
    @State private var editing: SavedBreak?

    var body: some View {
        List {
            Section {
                ForEach(store.breaks) { saved in
                    Button {
                        editing = saved
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(saved.name).foregroundStyle(Color.primary)
                            Text("\(saved.breakMinutes) min break, sleep \(saved.sleepMinutes) min")
                                .font(.subheadline).foregroundStyle(Color.secondary)
                        }
                    }
                }
                .onDelete(perform: store.delete)
                .onMove(perform: store.move)
                Button("Add a break", systemImage: "plus") {
                    editing = SavedBreak(name: "", sleepMinutes: 20, breakMinutes: 45)
                }
            } footer: {
                Text("On your watch, open the menu and tap a break. It sets Sleep and Back by for you.")
            }
        }
        .navigationTitle("My breaks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if !store.breaks.isEmpty { EditButton() } }
        .sheet(item: $editing) { BreakEditor(saved: $0) }
    }
}

private struct BreakEditor: View {
    @State var saved: SavedBreak
    @Environment(\.dismiss) private var dismiss

    private var name: String { saved.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var note: String {
        guard let minutes = saved.minutesToFallAsleep else {
            return "This break is too short to wait until you sleep. The alarm rings 5 minutes before it ends."
        }
        return
            "You get up to \(minutes) minutes to fall asleep. The alarm always rings at least 5 minutes before the end."
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name, such as Lunch", text: $saved.name)
                    .onChange(of: saved.name) { _, name in
                        if name.count > SavedBreak.longestName {
                            saved.name = String(name.prefix(SavedBreak.longestName))
                        }
                    }
                Section {
                    Picker("Break", selection: $saved.breakMinutes) {
                        ForEach(SavedBreak.breakOptions, id: \.self) { Text("\($0) min").tag($0) }
                    }
                    Picker("Sleep", selection: $saved.sleepMinutes) {
                        ForEach(SavedBreak.sleepOptions, id: \.self) { Text("\($0) min").tag($0) }
                    }
                } footer: {
                    Text(note)
                }
            }
            .navigationTitle("Break")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saved.name = name
                        BreakStore.shared.save(saved)
                        dismiss()
                    }
                    .disabled(name.isEmpty)
                }
            }
        }
        .tint(.accent)
        .presentationDetents([.medium, .large])
    }
}
