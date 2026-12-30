import Foundation
import Observation
import Supabase
import SwiftUI

@Observable @MainActor
final class TrainingAccount {
    let client = SupabaseClient(
        supabaseURL: URL(string: "https://xmrtnydjeddqpworurba.supabase.co")!,
        supabaseKey: "sb_publishable_Gjqc7aPVb6t8lkchkdyNVA_GXKMHRy7",
        options: .init(auth: .init(
            storage: KeychainLocalStorage(service: "dk.benjamin.traeningsapp.auth"),
            autoRefreshToken: true
        ))
    )

    private(set) var email: String?
    private(set) var userID: UUID?
    private(set) var connected = false
    private(set) var busy = false
    var notice: String?

    private struct Profile: Codable {
        let user_id: UUID
    }

    private func connect(_ session: Session) async throws {
        userID = session.user.id
        email = session.user.email
        connected = false
        let profile = Profile(user_id: session.user.id)
        try await client.from("training_profiles")
            .upsert(profile, onConflict: "user_id", returning: .minimal, ignoreDuplicates: true)
            .execute()
        let rows: [Profile] = try await client.from("training_profiles")
            .select("user_id").eq("user_id", value: session.user.id.uuidString.lowercased())
            .execute().value
        guard rows.contains(where: { $0.user_id == session.user.id }) else {
            throw URLError(.cannotParseResponse)
        }
        connected = true
    }

    func restore() async {
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["TRAINING_UI_TEST"] != nil {
            userID = DuoTestEndpoint.identity
            connected = userID != nil
            return
        }
        #endif
        guard !busy else { return }
        if let cached = client.auth.currentSession {
            userID = cached.user.id
            email = cached.user.email
        }
        busy = true
        defer { busy = false }
        do {
            try await connect(client.auth.session)
            notice = nil
        } catch AuthError.sessionMissing {
            userID = nil
            email = nil
            connected = false
        } catch {
            if let cached = client.auth.currentSession {
                userID = cached.user.id
                email = cached.user.email
            }
            connected = false
            notice = "Kunne ikke forbinde lige nu. Du kan stadig træne offline."
        }
    }

    func signIn(email: String, password: String) async {
        guard !busy else { return }
        busy = true
        notice = nil
        defer { busy = false }
        do {
            let session = try await client.auth.signIn(email: email, password: password)
            try await connect(session)
        } catch {
            connected = false
            notice = userID == nil
                ? "Kunne ikke logge ind. Kontrollér e-mail, adgangskode og internet."
                : "Login er gemt, men forbindelsen kunne ikke bekræftes. Prøv igen."
        }
    }

    func signOut() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await client.auth.signOut(scope: .local)
            notice = nil
        } catch {
            notice = "Kunne ikke bekræfte logout. Prøv igen."
        }
        if client.auth.currentSession == nil {
            userID = nil
            email = nil
            connected = false
            notice = nil
        }
    }
}

struct TrainingAccountView: View {
    @Environment(TrainingAccount.self) private var account
    @State private var email = ""
    @State private var password = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Konto").font(.title2.bold())
                Spacer()
                if account.busy { ProgressView() }
            }
            if account.userID != nil {
                VStack(alignment: .leading, spacing: 12) {
                    Label(account.connected ? "Forbundet" : "Offline", systemImage: account.connected ? "checkmark.circle.fill" : "wifi.slash")
                        .foregroundStyle(account.connected ? success : muted)
                    if let email = account.email { Text(email).font(.subheadline) }
                    if !account.connected {
                        Button("Prøv igen") { Task { await account.restore() } }
                            .action()
                    }
                    Button("Log ud") { Task { await account.signOut() } }
                        .action()
                }.card()
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Log ind med samme konto som i Spor. Du kan også fortsætte med at træne uden login.")
                        .font(.subheadline).foregroundStyle(muted)
                    TextField("E-mail", text: $email)
                        .textContentType(.emailAddress).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(12).background(canvas, in: RoundedRectangle(cornerRadius: 10))
                    SecureField("Adgangskode", text: $password)
                        .textContentType(.password)
                        .padding(12).background(canvas, in: RoundedRectangle(cornerRadius: 10))
                    Button("Log ind") {
                        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
                        let secret = password
                        password = ""
                        Task { await account.signIn(email: address, password: secret) }
                    }.action(true)
                        .disabled(email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                }.card()
            }
            if let notice = account.notice {
                Text(notice).font(.subheadline).foregroundStyle(muted)
            }
        }
        .disabled(account.busy)
        .task { await account.restore() }
    }
}

