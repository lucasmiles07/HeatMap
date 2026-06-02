import SwiftUI
import PhotosUI

/// Lightweight, modern profile setup (Section 6). Profiles are deliberately NOT the
/// focus — this is one quick screen: photo, name, interests, a short bio, and whether
/// you want to join, host, or both. Everything is skippable.
struct ProfileSetupView: View {
    @EnvironmentObject private var services: ServiceContainer
    var onDone: () -> Void

    @State private var displayName = ""
    @State private var bio = ""
    @State private var interests: Set<Interest> = []
    @State private var intent: HostIntent = .both
    @State private var photoItem: PhotosPickerItem?
    @State private var avatarData: Data?

    var body: some View {
        ScrollView {
            VStack(spacing: HSSpacing.xl) {
                photoPicker

                field("Your name") {
                    TextField("First name or nickname", text: $displayName)
                        .textInputAutocapitalization(.words)
                        .padding(HSSpacing.md)
                        .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
                }

                field("What are you into?") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: HSSpacing.sm)],
                              alignment: .leading, spacing: HSSpacing.sm) {
                        ForEach(Interest.allCases) { interest in
                            HSChip(title: "\(interest.emoji) \(interest.label)",
                                   isSelected: interests.contains(interest)) {
                                toggle(interest)
                            }
                        }
                    }
                }

                field("I'm here to…") {
                    Picker("Intent", selection: $intent) {
                        ForEach(HostIntent.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                field("Short bio (optional)") {
                    TextField("e.g. MIHS '26 · attackman · always down to run", text: $bio, axis: .vertical)
                        .lineLimit(1...3)
                        .padding(HSSpacing.md)
                        .background(RoundedRectangle(cornerRadius: HSRadius.chip).fill(HSColor.chipIdle))
                }
            }
            .padding(HSSpacing.lg)
            .padding(.bottom, 80)
        }
        .navigationTitle("Set up your profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Skip") { finish() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HSPrimaryButton(title: "Start exploring") { finish() }
                .padding(.horizontal, HSSpacing.lg)
                .padding(.vertical, HSSpacing.md)
                .background(.ultraThinMaterial)
        }
        .onChange(of: photoItem) { _, newItem in
            Task { avatarData = try? await newItem?.loadTransferable(type: Data.self) }
        }
    }

    private var photoPicker: some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            ZStack {
                if let avatarData, let img = UIImage(data: avatarData) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Circle().fill(HSColor.surfaceElevated)
                    VStack(spacing: 4) {
                        Image(systemName: "camera.fill").font(.title2)
                        Text("Add photo").font(HSFont.caption())
                    }
                    .foregroundStyle(HSColor.textSecondary)
                }
            }
            .frame(width: 104, height: 104)
            .clipShape(Circle())
            .overlay(Circle().stroke(HSColor.liveHeat, lineWidth: 3))
        }
    }

    private func toggle(_ i: Interest) {
        if interests.contains(i) { interests.remove(i) } else { interests.insert(i) }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: HSSpacing.sm) {
            Text(title).font(HSFont.headline()).frame(maxWidth: .infinity, alignment: .leading)
            content()
        }
    }

    private func finish() {
        let handle = displayName.isEmpty ? "you"
            : displayName.lowercased().replacingOccurrences(of: " ", with: "")
        let update = ProfileUpdate(
            displayName: displayName, handle: handle,
            bio: bio.isEmpty ? nil : bio,
            interests: Array(interests), intent: intent, avatarData: avatarData
        )
        Task {
            try? await services.auth.updateProfile(update)
            onDone()
        }
    }
}
