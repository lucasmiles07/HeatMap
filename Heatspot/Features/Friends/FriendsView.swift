import SwiftUI

/// Friends (Section 8). Add by handle, accept incoming requests, and see which close
/// friends are out right now (place-level — the one place a name appears, Section 4).
struct FriendsView: View {
    @EnvironmentObject private var services: ServiceContainer
    @StateObject private var vm = FriendsViewModel()
    @State private var handleInput = ""

    var body: some View {
        List {
            addSection

            if case .failed(let msg) = vm.phase {
                Section { RetryRow(message: msg) { Task { await vm.load() } } }
            }

            if !vm.present.isEmpty {
                Section("Out right now") {
                    ForEach(vm.present) { p in
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.displayName).font(HSFont.body())
                                Text("at \(p.placeName)").font(HSFont.caption())
                                    .foregroundStyle(HSColor.textSecondary)
                            }
                        } icon: {
                            Circle().fill(HSColor.liveHeat).frame(width: 10, height: 10)
                        }
                    }
                }
            }

            if !vm.requests.isEmpty {
                Section("Requests") {
                    ForEach(vm.requests) { f in
                        HStack {
                            friendLabel(f)
                            Spacer()
                            Button("Accept") { Task { await vm.accept(f) } }
                                .buttonStyle(.borderedProminent)
                                .tint(HSColor.liveHeat)
                                .font(HSFont.caption())
                        }
                    }
                }
            }

            Section("Friends") {
                if vm.friends.isEmpty && vm.phase == .loaded {
                    Text("No friends yet. Share your handle (@\(vm.myHandle)) so people can add you.")
                        .font(HSFont.callout()).foregroundStyle(HSColor.textSecondary)
                } else {
                    ForEach(vm.friends) { f in
                        friendLabel(f)
                            .swipeActions {
                                Button("Remove", role: .destructive) { Task { await vm.remove(f) } }
                            }
                    }
                }
            }
        }
        .navigationTitle("Friends")
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if vm.phase == .loading { ProgressView() } }
        .refreshable { await vm.load() }
        .onAppear {
            vm.configure(friends: services.friends, auth: services.auth)
            Task { await vm.load() }
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { vm.actionError != nil }, set: { if !$0 { vm.actionError = nil } })) {
            Button("OK") { vm.actionError = nil }
        } message: { Text(vm.actionError ?? "") }
    }

    private var addSection: some View {
        Section {
            HStack {
                Image(systemName: "at").foregroundStyle(HSColor.textSecondary)
                TextField("Add a friend by handle", text: $handleInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(send)
                Button("Add", action: send)
                    .disabled(handleInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("Your handle: @\(vm.myHandle)")
        } footer: {
            if let fb = vm.addFeedback { Text(fb).foregroundStyle(HSColor.textSecondary) }
        }
    }

    private func friendLabel(_ f: Friend) -> some View {
        HStack(spacing: HSSpacing.sm) {
            Image(systemName: "person.crop.circle.fill")
                .font(.title3).foregroundStyle(HSColor.textTertiary)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.displayName).font(HSFont.body())
                Text("@\(f.handle)").font(HSFont.caption()).foregroundStyle(HSColor.textSecondary)
            }
        }
    }

    private func send() {
        let h = handleInput
        handleInput = ""
        Task { await vm.sendRequest(to: h) }
    }
}

/// Reusable retry row for failed loads.
struct RetryRow: View {
    let message: String
    let onRetry: () -> Void
    var body: some View {
        HStack {
            Text(message).font(HSFont.callout()).foregroundStyle(HSColor.textSecondary)
            Spacer()
            Button("Retry", action: onRetry).font(HSFont.caption())
        }
    }
}
