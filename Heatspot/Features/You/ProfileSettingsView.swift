import SwiftUI
import PhotosUI

/// Edit Profile / Profile Settings (Section 6). Clean white layout, light-red accents.
struct ProfileSettingsView: View {
    @EnvironmentObject private var services: ServiceContainer
    @Environment(\.dismiss) private var dismiss
    let profile: Profile?
    var onSaved: () -> Void

    @State private var name = ""
    @State private var username = ""
    @State private var school = ""
    @State private var grade = ""
    @State private var bio = ""
    @State private var interests: Set<Interest> = []
    @State private var sports: Set<String> = []
    @State private var locationVisible = true
    @State private var profilePublic = true
    @State private var showHeatStats = true
    @State private var notificationsEnabled = true
    @State private var photoItem: PhotosPickerItem?
    @State private var avatarData: Data?
    @State private var saving = false

    private let sportOptions = ["Basketball", "Soccer", "Tennis", "Volleyball", "Lacrosse",
                                "Football", "Running", "Lifting", "Pickup", "6v6"]

    var body: some View {
        ScrollView {
            VStack(spacing: HSSpacing.xl) {
                photoPicker
                field("Name") { textField("Your name", $name, caps: .words) }
                field("Username") { textField("username", $username, caps: .never, autocorrect: false) }
                HStack(spacing: HSSpacing.md) {
                    field("School") { textField("e.g. Mercer Island High", $school, caps: .words) }
                    field("Grade / year") { textField("e.g. Junior", $grade, caps: .words) }
                }
                field("Main interests") { chips(Interest.allCases.map { ($0.rawValue, "\($0.emoji) \($0.label)") },
                                                 selected: interests.map(\.rawValue)) { toggleInterest($0) } }
                field("Main sports / activities") { chips(sportOptions.map { ($0, $0) },
                                                          selected: Array(sports)) { toggleSport($0) } }
                field("Bio") {
                    TextField("Short bio", text: $bio, axis: .vertical).lineLimit(1...3)
                        .padding(HSSpacing.md)
                        .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
                }
                privacy
            }
            .padding(HSSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(HSColor.surface)
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Save", action: save).fontWeight(.semibold).disabled(saving)
            }
        }
        .safeAreaInset(edge: .bottom) {
            HSPrimaryButton(title: saving ? "Saving…" : "Save", isEnabled: !saving, tint: HSColor.liveHeat, action: save)
                .padding(.horizontal, HSSpacing.lg).padding(.vertical, HSSpacing.md)
                .background(.ultraThinMaterial)
        }
        .onAppear(perform: loadFromProfile)
        .onChange(of: photoItem) { _, item in
            Task { avatarData = try? await item?.loadTransferable(type: Data.self) }
        }
    }

    // MARK: - Pieces

    private var photoPicker: some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            ZStack {
                if let avatarData, let img = UIImage(data: avatarData) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else if let s = profile?.avatarURL, let url = URL(string: s) {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { placeholderAvatar }
                } else { placeholderAvatar }
            }
            .frame(width: 96, height: 96).clipShape(Circle())
            .overlay(Circle().stroke(HSColor.liveHeat, lineWidth: 3))
        }
    }
    private var placeholderAvatar: some View {
        ZStack { Circle().fill(HSColor.surfaceElevated)
            VStack(spacing: 2) { Image(systemName: "camera.fill"); Text("Photo").font(HSFont.caption()) }
                .foregroundStyle(HSColor.textSecondary) }
    }

    private var privacy: some View {
        field("Privacy") {
            VStack(spacing: 0) {
                toggleRow("Show my location when I open the app", $locationVisible)
                Divider()
                toggleRow("Let nearby people see my profile", $profilePublic)
                Divider()
                toggleRow("Let people see my heat contributions", $showHeatStats)
                Divider()
                toggleRow("Notifications", $notificationsEnabled)
            }
            .padding(.horizontal, HSSpacing.md)
            .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.surfaceElevated))
        }
    }

    private func toggleRow(_ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(title, isOn: binding).tint(HSColor.liveHeat)
            .font(HSFont.body()).padding(.vertical, HSSpacing.sm)
    }

    private func field<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            Text(title).font(HSFont.headline()).frame(maxWidth: .infinity, alignment: .leading)
            content()
        }
    }

    private func textField(_ placeholder: String, _ text: Binding<String>,
                           caps: TextInputAutocapitalization, autocorrect: Bool = true) -> some View {
        TextField(placeholder, text: text)
            .textInputAutocapitalization(caps).autocorrectionDisabled(!autocorrect)
            .padding(HSSpacing.md)
            .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
    }

    private func chips(_ items: [(String, String)], selected: [String],
                       onTap: @escaping (String) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: HSSpacing.sm)],
                  alignment: .leading, spacing: HSSpacing.sm) {
            ForEach(items, id: \.0) { item in
                HSChip(title: item.1, isSelected: selected.contains(item.0)) { onTap(item.0) }
            }
        }
    }

    // MARK: - Logic

    private func loadFromProfile() {
        guard let p = profile else { return }
        name = p.displayName; username = p.handle; school = p.school ?? ""; grade = p.grade ?? ""
        bio = p.bio ?? ""; interests = Set(p.interests); sports = Set(p.sports)
        locationVisible = p.locationVisible; profilePublic = p.profilePublic
        showHeatStats = p.showHeatStats; notificationsEnabled = p.notificationsEnabled
    }

    private func toggleInterest(_ raw: String) {
        guard let i = Interest(rawValue: raw) else { return }
        if interests.contains(i) { interests.remove(i) } else { interests.insert(i) }
    }
    private func toggleSport(_ s: String) {
        if sports.contains(s) { sports.remove(s) } else { sports.insert(s) }
    }

    private func save() {
        saving = true
        var update = ProfileUpdate(from: profile ?? Profile(id: UUID(), handle: username, displayName: name))
        update.displayName = name; update.handle = Activity.normalize(username).replacingOccurrences(of: " ", with: "_")
        update.bio = bio.isEmpty ? nil : bio
        update.school = school.isEmpty ? nil : school
        update.grade = grade.isEmpty ? nil : grade
        update.interests = Array(interests)
        update.sports = Array(sports)
        update.locationVisible = locationVisible
        update.profilePublic = profilePublic
        update.showHeatStats = showHeatStats
        update.notificationsEnabled = notificationsEnabled
        update.avatarData = avatarData
        Task {
            try? await services.auth.updateProfile(update)
            saving = false
            onSaved()
            dismiss()
        }
    }
}
