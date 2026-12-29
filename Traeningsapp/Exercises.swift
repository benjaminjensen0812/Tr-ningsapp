import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct Bank: View {
  @Environment(Store.self) var store
  var excluded: Set<UUID> = []
  var choose: ((UUID) -> Void)?
  @State private var query = ""
  @State private var create = false

  var items: [Exercise] {
    store.library.exercises.filter {
      !excluded.contains($0.id)
        && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
          || $0.muscle.localizedCaseInsensitiveContains(query))
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(muted)
          TextField("Søg i øvelsesbanken", text: $query)
        }.card()
        Text("Alle øvelser").font(.title2.bold()).padding(.top, 12)
        if items.isEmpty {
          ContentUnavailableView("Ingen øvelser fundet", systemImage: "magnifyingglass")
        } else {
          LazyVStack(spacing: 0) {
            ForEach(items) { item in
              if let choose {
                Button {
                  choose(item.id)
                } label: {
                  row(item)
                }
              } else {
                NavigationLink {
                  ExerciseDetail(id: item.id)
                } label: {
                  row(item)
                }
              }
              if item.id != items.last?.id { Divider() }
            }
          }.buttonStyle(.plain).padding(.horizontal, 13).card(0)
        }
      }.padding(18)
    }.scrollDismissesKeyboard(.immediately).page().navigationTitle("Øvelser")
      .toolbar {
        Button {
          create = true
        } label: {
          Label("Ny øvelse", systemImage: "plus")
        }
      }
      .sheet(isPresented: $create) { ExerciseEditor(item: Exercise()) }
  }
  func row(_ item: Exercise) -> some View {
    HStack(spacing: 16) {
      Cover(photo: item.photo, height: 58).frame(width: 58)
      VStack(alignment: .leading, spacing: 6) {
        Text(item.name).font(.headline)
        Text(item.muscle).font(.subheadline).foregroundStyle(muted)
      }
      Spacer()
      Image(systemName: choose == nil ? "chevron.right" : "plus").foregroundStyle(muted)
    }.frame(minHeight: 80).contentShape(Rectangle())
  }
}

struct ExerciseDetail: View {
  @Environment(Store.self) var store
  let id: UUID
  @State private var editing = false
  @State private var adding = false
  @State private var plan: Program?
  var item: Exercise { store.library.exercise(id) }
  var available: [Program] {
    store.library.programs.filter { !$0.rows.contains { $0.exercise == id } }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Instruction(item: item, height: 193)
        Text(item.muscle).font(.subheadline).foregroundStyle(purple)
        if !item.note.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            Text("Min note").font(.headline)
            Text(item.note).foregroundStyle(muted)
          }.frame(maxWidth: .infinity, alignment: .leading).card()
        }
        ProgressDetail(item: item)
      }.padding(18)
    }.page().navigationTitle(item.name).navigationBarTitleDisplayMode(.inline).toolbar(
      .hidden, for: .tabBar
    )
    .toolbar {
      Button {
        editing = true
      } label: {
        Label("Rediger øvelse", systemImage: "pencil")
      }
    }
    .sheet(isPresented: $editing) { ExerciseEditor(item: item) }
    .safeAreaInset(edge: .bottom) {
      if available.isEmpty {
        Text("Findes i alle programmer").padding()
      } else {
        Button("Tilføj til program") { adding = true }.action(true).padding()
      }
    }
    .confirmationDialog("Vælg program", isPresented: $adding) {
      ForEach(available) { p in Button(p.name) { plan = p } }
    }
    .sheet(item: $plan) { target in
      AdjustRow(row: Prescription(exercise: id)) { row in
        store.edit { bank in
          if let i = bank.programs.firstIndex(where: { $0.id == target.id }) {
            bank.programs[i].rows.append(row)
          }
        }
      }
    }
  }
}

struct LocalMovie: Transferable {
  let name: String
  static func url(_ name: String) -> URL {
    URL.applicationSupportDirectory.appending(path: name)
  }
  static func copy(_ source: URL) throws -> Self {
    let name = UUID().uuidString + "." + source.pathExtension
    try FileManager.default.copyItem(at: source, to: url(name))
    return Self(name: name)
  }
  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .movie) { try copy($0.file) }
  }
}

struct ExerciseEditor: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @State var item: Exercise
  @State private var importing = false
  @State private var selected: PhotosPickerItem?
  @State private var busy = false
  @State private var failure = ""
  @State private var staged: String?
  var valid: Bool {
    guard !item.name.trimmed.isEmpty else { return false }
    if item.link.trimmed.isEmpty { return true }
    guard let url = URL(string: item.link.trimmed) else { return false }
    return ["https", "http"].contains(url.scheme?.lowercased()) && url.host != nil
  }
  var body: some View {
    NavigationStack {
      Form {
        TextField("Øvelsens navn", text: $item.name)
        Picker("Muskelgruppe", selection: $item.muscle) {
          ForEach(
            [
              "Bryst", "Skuldre", "Ryg", "Arme", "Ben", "Ben og ryg", "Mave", "Baller",
              "Hele kroppen", "Andet",
            ], id: \.self
          ) { Text($0) }
        }
        Section("Personlig note") {
          TextField("Skriv en note", text: $item.note, axis: .vertical).lineLimit(3...8)
        }
        Section("Instruktionsvideo") {
          if busy {
            ProgressView("Kopierer video")
          } else if item.movie != nil {
            Button("Fjern lokal video", role: .destructive) {
              item.movie = nil
              selected = nil
            }
          } else {
            PhotosPicker("Vælg fra Fotos", selection: $selected, matching: .videos)
            Button("Vælg fra Filer") { importing = true }
            TextField("https://…", text: $item.link).keyboardType(.URL).textInputAutocapitalization(
              .never
            ).autocorrectionDisabled()
            if !item.link.isEmpty && !valid {
              Text("Indtast et gyldigt videolink og et navn.").foregroundStyle(.red)
            }
          }
          if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
        }
      }
      .navigationTitle(
        store.library.exercises.contains { $0.id == item.id } ? "Rediger øvelse" : "Ny øvelse"
      )
      .toolbar { Button("Annuller") { dismiss() }.disabled(busy) }
      .safeAreaInset(edge: .bottom) {
        Button("Gem øvelse") {
          item.name = item.name.trimmed
          item.link = item.link.trimmed
          let old = store.library.exercises.first { $0.id == item.id }?.movie
          if store.edit({ bank in
            if let i = bank.exercises.firstIndex(where: { $0.id == item.id }) {
              bank.exercises[i] = item
            } else {
              bank.exercises.append(item)
            }
          }) {
            if let old, old != item.movie {
              try? FileManager.default.removeItem(at: LocalMovie.url(old))
            }
            if staged == item.movie { staged = nil }
            dismiss()
          }
        }.action(true).disabled(!valid || busy).padding()
      }
      .fileImporter(isPresented: $importing, allowedContentTypes: [.movie]) { result in
        Task {
          busy = true
          defer { busy = false }
          do {
            let url = try result.get()
            let movie = try await Task.detached {
              let access = url.startAccessingSecurityScopedResource()
              defer { if access { url.stopAccessingSecurityScopedResource() } }
              return try LocalMovie.copy(url)
            }.value
            try await accept(movie)
          } catch { failure = error.localizedDescription }
        }
      }
      .onChange(of: selected) {
        guard let selected else { return }
        busy = true
        Task {
          defer { busy = false }
          do {
            guard let movie = try await selected.loadTransferable(type: LocalMovie.self) else {
              throw CocoaError(.fileReadCorruptFile)
            }
            try await accept(movie)
          } catch { failure = error.localizedDescription }
        }
      }
    }.interactiveDismissDisabled(busy).onDisappear { clearStaged() }
  }

  private func clearStaged() {
    if let staged { try? FileManager.default.removeItem(at: LocalMovie.url(staged)) }
  }

  private func accept(_ movie: LocalMovie) async throws {
    clearStaged()
    staged = movie.name
    guard try await AVURLAsset(url: LocalMovie.url(movie.name)).load(.isPlayable) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    item.movie = movie.name
    item.link = ""
    failure = ""
  }
}

struct Instruction: View {
  let item: Exercise
  let height: CGFloat
  @State private var player: AVPlayer?
  var body: some View {
    Group {
      if let movie = item.movie {
        VideoPlayer(player: player).frame(height: height).clipShape(
          RoundedRectangle(cornerRadius: 14)
        )
        .task(id: movie) { player = AVPlayer(url: LocalMovie.url(movie)) }
        .onDisappear { player?.pause() }
      } else if let url = URL(string: item.link), !item.link.isEmpty {
        Link(destination: url) {
          Cover(photo: item.photo, height: height).overlay {
            Label("Åbn video", systemImage: "play.fill").font(.headline).padding().background(
              .white, in: Capsule())
          }
        }
      } else if item.photo != nil {
        Cover(photo: item.photo, height: height)
      }
    }
  }
}
