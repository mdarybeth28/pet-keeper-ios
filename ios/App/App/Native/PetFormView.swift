import SwiftUI
import PhotosUI
import UIKit

/// The add-a-pet / edit-a-pet form — the web app's pet form
/// (view-pet-form) in native dress: the same fields in the same
/// order, the same save row, the same first rule ("Give your pet
/// a name first."). Empty fields save as null, exactly like the
/// web's `value.trim() || null`.
struct PetFormView: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss

    /// The pet being edited, or nil when this is a new pet.
    let existing: Pet?
    /// Called after a successful save (with the saved pet when the
    /// server returned one) so the caller can refresh itself.
    var onSaved: (Pet?) -> Void = { _ in }

    @State private var name = ""
    @State private var species = "dog"
    @State private var breed = ""
    @State private var hasBirthday = false
    @State private var birthday = Date()
    @State private var weight = ""
    @State private var chipNumber = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoData: Data?
    @State private var photoRemoved = false
    /// Set once the pet row itself is safely saved, so a picture
    /// retry can never save the pet twice.
    @State private var savedPetId: String?
    @State private var food = ""
    @State private var allergies = ""
    @State private var notes = ""
    @State private var vetClinic = ""
    @State private var vetName = ""
    @State private var vetPhone = ""
    @State private var message: String?
    @State private var isSaving = false

    init(existing: Pet?, onSaved: @escaping (Pet?) -> Void = { _ in }) {
        self.existing = existing
        self.onSaved = onSaved
        if let pet = existing {
            _name = State(initialValue: pet.name)
            _species = State(initialValue: pet.species)
            _breed = State(initialValue: pet.breed ?? "")
            if let day = Record.parseDay(pet.birthday) {
                _hasBirthday = State(initialValue: true)
                _birthday = State(initialValue: day)
            }
            _weight = State(initialValue: pet.weight ?? "")
            _chipNumber = State(initialValue: pet.chipNumber ?? "")
            _food = State(initialValue: pet.food ?? "")
            _allergies = State(initialValue: pet.allergies ?? "")
            _notes = State(initialValue: pet.notes ?? "")
            _vetClinic = State(initialValue: pet.vetClinic ?? "")
            _vetName = State(initialValue: pet.vetName ?? "")
            _vetPhone = State(initialValue: pet.vetPhone ?? "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Picture")) {
                    HStack(spacing: 14) {
                        photoPreview
                        VStack(alignment: .leading, spacing: 8) {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images, photoLibrary: .shared()) {
                                Text(hasPhoto ? "📸 Change the picture" : "📸 Add a picture")
                                    .fontWeight(.semibold)
                            }
                            if hasPhoto {
                                Button("Remove the picture", role: .destructive) {
                                    selectedPhotoItem = nil
                                    selectedPhotoData = nil
                                    photoRemoved = true
                                }
                                .font(.subheadline)
                            }
                        }
                    }
                    .onChange(of: selectedPhotoItem) { newItem in
                        Task {
                            if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                selectedPhotoData = data
                                photoRemoved = false
                            }
                        }
                    }
                }
                Section(header: Text("The basics")) {
                    TextField("Name", text: $name)
                    Picker("Kind", selection: $species) {
                        Text("🐶 Dog").tag("dog")
                        Text("🐱 Cat").tag("cat")
                    }
                    .pickerStyle(.segmented)
                    TextField("Breed", text: $breed)
                    Toggle("Birthday", isOn: $hasBirthday)
                    if hasBirthday {
                        DatePicker("Birthday", selection: $birthday, displayedComponents: .date)
                    }
                    TextField("Weight (like 12 lbs)", text: $weight)
                    TextField("Microchip number (if they have one)", text: $chipNumber)
                    TextField("Food", text: $food)
                    TextField("Allergies", text: $allergies)
                }
                Section(header: Text("Notes & quirks")) {
                    TextField("Anything worth remembering", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
                Section(header: Text("Vet")) {
                    TextField("Clinic", text: $vetClinic)
                    TextField("Vet's name", text: $vetName)
                    TextField("Phone", text: $vetPhone)
                        .keyboardType(.phonePad)
                }
                if let message {
                    Section {
                        Text(message).foregroundStyle(.red).font(.subheadline)
                    }
                }
                Section {
                    Button {
                        Task { await save() }
                    } label: {
                        HStack {
                            Spacer()
                            if isSaving { ProgressView() }
                            Text("Save pet").fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .disabled(isSaving)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.page)
            .navigationTitle(existing == nil ? "Add a pet" : "Edit \(existing!.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    /// Is there a picture to show right now — a fresh pick, or
    /// the saved one that hasn't been removed?
    private var hasPhoto: Bool {
        selectedPhotoData != nil || (!photoRemoved && (existing?.photoUrl ?? "") != "")
    }

    @ViewBuilder
    private var photoPreview: some View {
        if let selectedPhotoData, let image = UIImage(data: selectedPhotoData) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 64, height: 64)
                .clipShape(Circle())
        } else if !photoRemoved, let urlString = existing?.photoUrl, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Text(species == "cat" ? "🐱" : "🐶").font(.largeTitle)
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(Circle())
        } else {
            Text(species == "cat" ? "🐱" : "🐶").font(.largeTitle)
        }
    }

    /// Shrink a picked photo for the upload, the way the web
    /// shrinks it on the device: longest side 1024, JPEG.
    private func jpegForUpload(_ data: Data) -> Data {
        guard let image = UIImage(data: data) else { return data }
        let maxSide: CGFloat = 1024
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else {
            return image.jpegData(compressionQuality: 0.85) ?? data
        }
        let scale = maxSide / longest
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: newSize).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: 0.85) ?? data
    }

    private func save() async {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            message = "Give your pet a name first."
            return
        }
        guard let ownerId = session.currentUserID,
              let token = await session.validAccessToken() else {
            message = "Your sign-in expired. Please sign out and sign in again."
            return
        }
        isSaving = true
        defer { isSaving = false }
        // Step 1: the pet itself. The web's first rule — the pet
        // always saves first, so a picture problem can never
        // block it. savedPetId makes a retry skip this step.
        if savedPetId == nil {
            let row = PetsService.petRow(
                ownerId: ownerId, name: cleanName, species: species,
                breed: breed, birthday: hasBirthday ? Record.isoString(birthday) : nil,
                weight: weight, chipNumber: chipNumber, vetClinic: vetClinic, vetName: vetName,
                vetPhone: vetPhone, food: food, allergies: allergies, notes: notes)
            do {
                if let existing {
                    try await PetsService.updatePet(accessToken: token, petId: existing.id, row: row)
                    savedPetId = existing.id
                    onSaved(nil)
                } else {
                    let created = try await PetsService.createPet(accessToken: token, row: row)
                    savedPetId = created.id
                    onSaved(created)
                }
            } catch {
                message = error.localizedDescription
                return
            }
        }
        // Step 2: the picture, only when it changed.
        guard let petId = savedPetId else { dismiss(); return }
        do {
            if let selectedPhotoData {
                try await PetsService.uploadPetPhoto(
                    accessToken: token, ownerId: ownerId, petId: petId,
                    imageData: jpegForUpload(selectedPhotoData))
                onSaved(nil)
            } else if photoRemoved, (existing?.photoUrl ?? "") != "" {
                try await PetsService.removePetPhoto(accessToken: token, ownerId: ownerId, petId: petId)
                onSaved(nil)
            }
            dismiss()
        } catch {
            message = "Your pet saved, but the picture didn't — tap Save pet to try the picture again."
        }
    }
}
