import SwiftUI
import UIKit

/// The native pet screen: one pet's fields and its records, read
/// from the real `pets` / `records` tables — and, since the
/// parity round, fully workable here: edit the pet, add / edit /
/// remove records, read a vet receipt, open the printable
/// summary, or remove the pet. The shape mirrors the web app's
/// pet page (`renderPet()`): basics, vet, then records grouped
/// Vaccinations / Medicines / Other, with the same due pill words.
struct PetDetailView: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss

    @State private var petState: Pet
    @State private var records: [Record] = []
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var showEditPet = false
    @State private var showAddRecord = false
    @State private var editingRecord: Record?
    @State private var showReceipt = false
    @State private var confirmDeletePet = false
    @State private var actionError: String?
    @State private var sitterNotesDraft = ""
    @State private var sitterBusy = false
    @State private var sitterMessage: String?

    private static let groupOrder: [(kind: String, heading: String)] = [
        ("vaccination", "💉 Vaccinations"),
        ("medicine", "💊 Medicines"),
        ("other", "📝 Other records"),
    ]

    init(pet: Pet) {
        _petState = State(initialValue: pet)
        _sitterNotesDraft = State(initialValue: pet.sitterNotes ?? "")
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    if let urlString = petState.photoUrl, let url = URL(string: urlString) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else {
                                Text(petState.speciesEmoji).font(.largeTitle)
                            }
                        }
                        .frame(width: 64, height: 64)
                        .clipShape(Circle())
                    } else {
                        Text(petState.speciesEmoji).font(.largeTitle)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(petState.name).font(.title3).fontWeight(.semibold)
                        Text(petState.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Color.white)
            }

            Section {
                Button {
                    showReceipt = true
                } label: {
                    Label("Read a vet receipt", systemImage: "camera.fill")
                        .fontWeight(.semibold)
                }
                NavigationLink {
                    SummaryView(pet: petState, records: records)
                } label: {
                    Label("Pet summary (for the vet or a sitter)", systemImage: "doc.text.fill")
                }
                Button {
                    showAddRecord = true
                } label: {
                    Label("Add a record", systemImage: "plus.circle.fill")
                        .fontWeight(.semibold)
                }
            }
            .listRowBackground(Color.white)

            Section(header: Text("Basics")) {
                fieldRow("Birthday", petState.birthday.map { Record.formatDay($0) })
                fieldRow("Weight", petState.weight)
                fieldRow("Microchip #", petState.chipNumber)
                fieldRow("Food", petState.food)
                fieldRow("Allergies", petState.allergies)
                fieldRow("Notes & quirks", petState.notes)
                if [petState.birthday, petState.weight, petState.chipNumber, petState.food, petState.allergies, petState.notes]
                    .allSatisfy({ ($0 ?? "").isEmpty }) {
                    Text("No basics added yet — tap Edit up top to add them.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .listRowBackground(Color.white)

            Section(header: Text("Vet")) {
                fieldRow("Clinic", petState.vetClinic)
                fieldRow("Vet", petState.vetName)
                fieldRow("Phone", petState.vetPhone)
                if [petState.vetClinic, petState.vetName, petState.vetPhone]
                    .allSatisfy({ ($0 ?? "").isEmpty }) {
                    Text("No vet added yet — tap Edit up top to add one.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .listRowBackground(Color.white)

            Section(header: Text("🧑‍🤝‍🧑 Share with a sitter")) {
                Text("Notes for the sitter")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextEditor(text: $sitterNotesDraft)
                    .frame(minHeight: 84)
                Button {
                    Task { await saveSitterNotes() }
                } label: {
                    Label("Save sitter notes", systemImage: "checkmark.circle.fill")
                        .fontWeight(.semibold)
                }
                .disabled(sitterBusy)

                if let token = petState.shareToken, !token.isEmpty {
                    Text("Your sitter link — anybody with it can see this one page, and nothing else")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(PetsService.sitterLink(token: token))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    ShareLink(item: PetsService.sitterLink(token: token)) {
                        Label("Share the link", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        UIPasteboard.general.string = PetsService.sitterLink(token: token)
                        sitterMessage = "Link copied ✓ — send it to your sitter."
                    } label: {
                        Label("Copy the link", systemImage: "doc.on.doc")
                    }
                    Button("Make a new link") { Task { await setShareToken(PetsService.makeShareToken()) } }
                        .disabled(sitterBusy)
                    Button("Turn off sharing") { Task { await setShareToken(nil) } }
                        .disabled(sitterBusy)
                    Text("Making a new link, or turning sharing off, kills the old link right away.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        Task { await setShareToken(PetsService.makeShareToken()) }
                    } label: {
                        Label("Make my sitter link", systemImage: "link")
                            .fontWeight(.semibold)
                    }
                    .disabled(sitterBusy)
                    Text("The link opens one view-only page: this pet's photo, food, medicines, vet, and your sitter notes. No sign-in for the sitter, and they can't change a thing.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let sitterMessage {
                    Text(sitterMessage)
                        .font(.subheadline)
                        .foregroundStyle(Theme.greenDark)
                }
                if sitterBusy { ProgressView() }
            }
            .listRowBackground(Color.white)

            recordsContent

            if let actionError {
                Section {
                    Text(actionError).font(.subheadline).foregroundStyle(.red)
                }
            }

            Section {
                Button(role: .destructive) {
                    confirmDeletePet = true
                } label: {
                    HStack { Spacer(); Text("Remove \(petState.name)"); Spacer() }
                }
            }
            .listRowBackground(Color.white)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.page)
        .navigationTitle(petState.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Edit") { showEditPet = true }
            }
        }
        .sheet(isPresented: $showEditPet) {
            PetFormView(existing: petState) { _ in
                Task { await reloadPet() }
            }
            .environmentObject(session)
        }
        .sheet(isPresented: $showAddRecord) {
            RecordFormView(pet: petState, existing: nil) {
                Task { await load() }
            }
            .environmentObject(session)
        }
        .sheet(item: $editingRecord) { record in
            RecordFormView(pet: petState, existing: record) {
                Task { await load() }
            }
            .environmentObject(session)
        }
        .sheet(isPresented: $showReceipt) {
            ReceiptView(pet: petState) {
                Task { await load(); await reloadPet() }
            }
            .environmentObject(session)
        }
        .confirmationDialog("Remove \(petState.name) and all of \(petState.name)'s records? This can't be undone.",
                            isPresented: $confirmDeletePet, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { Task { await deletePet() } }
            Button("Keep", role: .cancel) {}
        }
        .task(id: session.state) {
            if session.state == .signedIn { await load() }
        }
        .refreshable { await load() }
    }

    @ViewBuilder
    private var recordsContent: some View {
        if isLoading {
            Section(header: Text("Records")) {
                ProgressView("Loading records…")
            }
        } else if let loadError {
            Section(header: Text("Records")) {
                Text(loadError)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Try again") { Task { await load() } }
            }
        } else if records.isEmpty {
            Section(header: Text("Records")) {
                Text("No records yet. A rabies shot, a monthly medicine, anything with a date — tap Add a record up top.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            ForEach(Self.groupOrder, id: \.kind) { group in
                let groupRecords = records.filter { ($0.kind ?? "other") == group.kind }
                if !groupRecords.isEmpty {
                    Section(header: Text(group.heading)) {
                        ForEach(groupRecords) { record in
                            Button {
                                editingRecord = record
                            } label: {
                                recordRow(record)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowBackground(Color.white)
                }
            }
        }
    }

    @ViewBuilder
    private func fieldRow(_ label: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            HStack(alignment: .top) {
                Text(label).foregroundStyle(.secondary)
                Spacer()
                Text(value).multilineTextAlignment(.trailing)
            }
            .font(.subheadline)
        }
    }

    private func recordRow(_ record: Record) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(record.title).font(.headline).foregroundStyle(.primary)
                Spacer()
                if let label = record.dueLabel,
                   record.dueBucket == .overdue || record.dueBucket == .dueToday || record.dueBucket == .soon {
                    Text(label)
                        .font(.caption).fontWeight(.semibold)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(record.dueBucket == .soon ? Color.orange.opacity(0.2) : Color.red.opacity(0.18),
                                    in: Capsule())
                }
            }
            let dates = [
                record.dateGiven.map { "Given \(Record.formatDay($0))" },
                record.nextDue.map { "Next due \(Record.formatDay($0))" },
            ].compactMap { $0 }
            if !dates.isEmpty {
                Text(dates.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let notes = record.notes, !notes.isEmpty {
                Text(notes)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        guard let token = await session.validAccessToken() else {
            loadError = "Your sign-in expired. Please sign out and sign in again."
            return
        }
        do {
            records = try await RecordsService.fetchRecords(accessToken: token, petId: petState.id)
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// Re-read this pet's own row (after an edit, or after the
    /// receipt reader filled in vet fields).
    private func reloadPet() async {
        guard let token = await session.validAccessToken() else { return }
        if let all = try? await PetsService.fetchPets(accessToken: token),
           let fresh = all.first(where: { $0.id == petState.id }) {
            petState = fresh
        }
    }

    /// Save the sitter notes (blank clears them) — the web's
    /// pdSitterNotesSave, same words on success.
    private func saveSitterNotes() async {
        guard let token = await session.validAccessToken() else { return }
        sitterBusy = true
        defer { sitterBusy = false }
        let trimmed = sitterNotesDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await PetsService.patchPetFields(
                accessToken: token, petId: petState.id,
                fields: ["sitter_notes": trimmed.isEmpty ? NSNull() : trimmed])
            sitterMessage = "Sitter notes saved ✓"
            await reloadPet()
        } catch {
            actionError = error.localizedDescription
        }
    }

    /// Make / remake / kill the sitter link — a token patch,
    /// exactly the web's setShareToken(). The public page
    /// itself lives on the website; this only sets the token.
    private func setShareToken(_ newToken: String?) async {
        guard let token = await session.validAccessToken() else { return }
        sitterBusy = true
        defer { sitterBusy = false }
        do {
            try await PetsService.patchPetFields(
                accessToken: token, petId: petState.id,
                fields: ["share_token": newToken ?? NSNull()])
            sitterMessage = newToken != nil ? "Sitter link is live ✓" : "Sharing is off — that link is dead now."
            await reloadPet()
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func deletePet() async {
        guard let token = await session.validAccessToken() else { return }
        do {
            try await PetsService.deletePet(accessToken: token, petId: petState.id)
            dismiss()
        } catch {
            actionError = error.localizedDescription
        }
    }
}
