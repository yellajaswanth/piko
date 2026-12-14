import SwiftUI

struct SettingsView: View {
    @Environment(NotesStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var key = Keychain.apiKey ?? ""
    @State private var picking = false
    @State private var prefs = ""
    @AppStorage(SpeechSession.accentKey) private var accent = ""
    @State private var accents: [Locale] = []
    @AppStorage(AppleOrganizer.remindersKey) private var addReminders = true
    @AppStorage(AppleOrganizer.eventsKey) private var addEvents = true
    @AppStorage(DayTidier.autoKey) private var autoTidy = true
    @AppStorage(DayTidier.timeKey) private var tidyMinutes = 21 * 60 + 30

    private var tidyTime: Binding<Date> {
        Binding(get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(tidyMinutes) * 60) },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                       tidyMinutes = (c.hour ?? 21) * 60 + (c.minute ?? 30) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("sk-ant-…", text: $key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: {
                    Text("Claude API key")
                } footer: {
                    Text("Create one at platform.claude.com › API keys. It's kept in this iPhone's Keychain. Piko sends only the text of each dump, with your note titles and headings, to Claude Sonnet 5.5. Audio is transcribed on your iPhone.")
                }

                Section {
                    LabeledContent("Folder", value: store.vault.name)
                    LabeledContent("Today's note", value: store.vault.dailyPath(for: .now))
                    Button(store.vault.isPicked ? "Choose a different folder" : "Choose your Obsidian vault") { picking = true }
                } header: {
                    Text("Obsidian vault")
                } footer: {
                    Text("Pick the vault folder itself, usually iCloud Drive › Obsidian › your vault. Piko adds to today's daily note, in the folder where your dated notes live, using your daily template. It only touches another note when you name it, and never adds files or folders of its own.")
                }

                Section {
                    Picker("Accent", selection: $accent) {
                        Text("Phone's language (\(Locale.current.identifier))").tag("")
                        ForEach(accents, id: \.identifier) { locale in
                            Text(Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier)
                                .tag(locale.identifier)
                        }
                    }
                } header: {
                    Text("Dictation")
                } footer: {
                    Text("Pick the English closest to how you speak, e.g. English (India). Dictation also listens for your note and project names. It all runs on this iPhone; a new accent downloads once.")
                }
                .task { accents = await SpeechSession.accents() }

                Section {
                    Toggle("Add reminders to Reminders", isOn: $addReminders)
                    Toggle("Add events to Calendar", isOn: $addEvents)
                } header: {
                    Text("Reminders and Calendar")
                } footer: {
                    Text("When you say \"remind me to…\" or mention something at a date or time, Piko adds it to your default Reminders list or calendar, as well as to the note. Calendar access is add-only: Piko never reads your calendar.")
                }

                Section {
                    Toggle("Tidy today's note each evening", isOn: $autoTidy)
                    if autoTidy {
                        DatePicker("Around", selection: tidyTime, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("End of day")
                } footer: {
                    Text((store.tidier.autoProblem.map { "Last automatic tidy didn't run: \($0)\n\n" } ?? "")
                         + "Piko rewrites the day's note by theme and time, with an \"At a glance\" summary at the top. iOS picks the exact moment (it may be later, e.g. while charging); if it hasn't run, it runs next time you open Piko. You can also tap ✨ any time. A copy of the note is kept in Piko › Backups, and a tidy that would lose a task, time, link or tag is never saved.")
                }
                .onChange(of: autoTidy) { DayTidier.scheduleBackgroundTask() }
                .onChange(of: tidyMinutes) { DayTidier.scheduleBackgroundTask() }

                Section {
                    TextEditor(text: $prefs).frame(minHeight: 220).font(.footnote.monospaced())
                } header: {
                    Text("How you like things organized")
                } footer: {
                    Text("Piko reads this before every filing and adds rules it learns. It's kept in the app, with a word-for-word copy of every dump (Files › On My iPhone › Piko).")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Keychain.apiKey = key
                        if prefs != store.preferences { store.preferences = prefs }
                        dismiss()
                    }
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
                if case .success(let url) = result {
                    store.vault.use(url)
                    prefs = store.preferences
                }
            }
            .onAppear { prefs = store.preferences }
        }
    }
}
