import NapCore
import SwiftUI

/// Today's suggestion, where the sleep hours come from, and the break it has to fit.
struct AdviceView: View {
    @Bindable private var store = AdviceStore.shared
    @State private var isTyping = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title2.bold())
                    Text(detail).foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }
            Section {
                if SleepReader.isAvailable {
                    Toggle(
                        "Use Apple Health",
                        isOn: Binding(get: { store.usesHealth }, set: { isOn in Task { await store.useHealth(isOn) } }))
                }
                Button {
                    isTyping = true
                } label: {
                    LabeledContent {
                        if let sleep = store.sleep, sleep.isTyped { Text("About \(NapAdvice.hours(sleep.minutes))") }
                    } label: {
                        Text("Type it in").foregroundStyle(Color.accent)
                    }
                }
            } header: {
                Text("Your sleep")
            } footer: {
                Text(sleepNote)
            }
            Section("Your break") {
                DatePicker("Starts", selection: breakStart, displayedComponents: .hourAndMinute)
                Picker("Length", selection: $store.breakMinutes) {
                    ForEach(SavedBreak.breakOptions, id: \.self) { Text("\($0) min").tag($0) }
                }
            }
            Section {
                Toggle(
                    "Remind me",
                    isOn: Binding(get: { store.reminds }, set: { isOn in Task { await store.remind(isOn) } }))
                if store.reminds, store.remindersBlocked {
                    Button("Allow notifications in Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            } footer: {
                Text(reminderNote)
            }
            Section("How it works") {
                Group {
                    Text(
                        "Adults are advised to sleep 7 hours or more a day. When you slept less, Siesta suggests a nap. Your break decides the length: 10 min when it's short, 20 min for most, and 30 min when you have 75 min or more."
                    )
                    Text("A nap helps for a while, but it doesn't replace sleep. Often tired? Talk to a doctor.")
                    if let url = URL(string: "https://www.cdc.gov/sleep/about/index.html") {
                        Link("Where the 7 hours come from", destination: url)
                    }
                }
                .font(.subheadline)
            }
        }
        .navigationTitle("Nap advice")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isTyping) { SleepEditor() }
        .task { await store.refresh() }
    }

    private var slept: String { "You slept about \(NapAdvice.hours(store.sleep?.minutes ?? 0)) in the past 24 hours." }

    private var title: String {
        switch store.answer {
        case .nap(let advice): "Try a \(advice.napMinutes) min nap"
        case .sleptEnough: "No nap needed"
        case .alreadyNapped: "You already napped"
        case .breakTooShort: "Your break is too short"
        case nil: store.usesHealth ? "No sleep found" : "How did you sleep?"
        }
    }

    private var detail: String {
        switch store.answer {
        case .nap(let advice) where advice.napMinutes >= 30:
            "\(slept) Your \(store.breakMinutes) min break also leaves time to shake off any grogginess."
        case .nap: "\(slept) This fits your \(store.breakMinutes) min break."
        case .sleptEnough: "\(slept) Nap if you feel like it."
        case .alreadyNapped: "Siesta looks again after your next sleep."
        case .breakTooShort: "\(slept) But \(store.breakMinutes) min leaves no time to fall asleep."
        case nil where store.usesHealth:
            "Apple Health shows no sleep in the past 24 hours. Wear your watch to bed, or type it in."
        case nil: "After a short sleep, Siesta suggests a nap that fits your break."
        }
    }

    private var sleepNote: String {
        if store.usesHealth, store.answer == nil {
            return "Is your sleep in the Health app? Then tap your picture there, Apps, Siesta, and allow Sleep."
        }
        return "Siesta only reads how long you slept. It stays on your iPhone and watch."
    }

    private var reminderNote: String {
        if store.reminds, store.remindersBlocked { return "Notifications are off for Siesta, so it can't remind you." }
        if let date = store.reminder {
            let day = Calendar.current.isDateInToday(date) ? "today" : "tomorrow"
            return "Your reminder comes \(day) at \(date.formatted(date: .omitted, time: .shortened))."
        }
        if store.reminds, store.usesHealth, UIApplication.shared.backgroundRefreshStatus != .available {
            return
                "Background App Refresh is off for Siesta. Turn it on in Settings, or open Siesta before your break to get a reminder."
        }
        return "One reminder 5 minutes before your break, only after a short sleep. It never shows your sleep hours."
    }

    private var breakStart: Binding<Date> {
        let calendar = Calendar.current
        return Binding {
            calendar.date(bySettingHour: store.breakStart / 60, minute: store.breakStart % 60, second: 0, of: .now)
                ?? .now
        } set: {
            store.breakStart = calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0)
        }
    }
}

/// Today's suggestion in one row, for the first screen.
struct AdviceRow: View {
    let advice: NapAdvice

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("Try a \(advice.napMinutes) min nap").font(.headline)
                Text("You slept about \(NapAdvice.hours(advice.sleptMinutes))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "bed.double.fill").foregroundStyle(Color.accent)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

private struct SleepEditor: View {
    private let store = AdviceStore.shared
    @State private var minutes = AdviceStore.shared.sleep.map { min($0.minutes, 12 * 60) } ?? 6 * 60
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 4) {
                Text("In the past 24 hours, naps too").foregroundStyle(.secondary)
                Picker("Hours slept", selection: $minutes) {
                    ForEach(Array(stride(from: 0, through: 12 * 60, by: 30)), id: \.self) {
                        Text(NapAdvice.hours($0)).tag($0)
                    }
                }
                .pickerStyle(.wheel)
                .labelsHidden()
                if store.sleep?.isTyped == true {
                    Button("Forget what I typed", role: .destructive) { save(nil) }
                }
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("Hours slept")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(minutes) } }
            }
        }
        .tint(.accent)
        .presentationDetents([.medium])
    }

    private func save(_ minutes: Int?) {
        Task { await store.type(minutes) }
        dismiss()
    }
}
