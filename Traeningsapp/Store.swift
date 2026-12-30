import Foundation
import Observation
import SwiftData

@Model final class Entry {
  @Attribute(.unique) var key: String
  var payload: Data
  init(_ key: String, _ payload: Data) {
    self.key = key
    self.payload = payload
  }
}

@Observable @MainActor final class Store {
  private let context: ModelContext
  private(set) var library = Library()
  private(set) var active: Workout?
  private(set) var history: [Workout] = []
  var error: String?
  private(set) var owner: UUID?
  private var privateWorkouts: [UUID: Workout] = [:]

  func useAccount(_ id: UUID?) {
    guard owner != id else { return }
    owner = id
    history.removeAll { $0.duo != nil }
    if active?.duo != nil { active = nil }
    guard let id else { return }
    for w in privateWorkouts.values where w.duo?.owner == id {
      if w.end != nil { history.append(w) } else if active == nil { active = w }
    }
    history.sort { $0.start > $1.start }
  }

  @discardableResult func saveActive(_ w: Workout) -> Bool {
    guard active == nil || active?.id == w.id, w.end == nil,
      w.duo == nil || w.duo?.owner == owner, persist(w.id.uuidString, w)
    else { return false }
    if w.duo != nil { privateWorkouts[w.id] = w }
    active = w
    return true
  }

  init(container: ModelContainer) throws {
    context = ModelContext(container)
    context.autosaveEnabled = false
    let decoder = JSONDecoder()
    for row in try context.fetch(FetchDescriptor<Entry>()) {
      if row.key == "library" {
        library = try decoder.decode(Library.self, from: row.payload)
      } else {
        let workout = try decoder.decode(Workout.self, from: row.payload)
        if workout.duo != nil {
          privateWorkouts[workout.id] = workout
        } else if workout.end == nil {
          active = workout
        } else {
          history.append(workout)
        }
      }
    }
    history.sort { $0.start > $1.start }
    if library.programs.isEmpty {
      library = .initial()
      try save("library", library)
    }
  }

  private func save(_ key: String, _ value: some Encodable) throws {
    let data = try JSONEncoder().encode(value)
    let query = FetchDescriptor<Entry>(predicate: #Predicate { $0.key == key })
    if let row = try context.fetch(query).first {
      row.payload = data
    } else {
      context.insert(Entry(key, data))
    }
    try context.save()
  }

  private func persist(_ key: String, _ value: some Encodable) -> Bool {
    do {
      try save(key, value)
      return true
    } catch {
      context.rollback()
      self.error = error.localizedDescription
      return false
    }
  }

  @discardableResult func edit(_ change: (inout Library) -> Void) -> Bool {
    var copy = library
    change(&copy)
    guard persist("library", copy) else { return false }
    library = copy
    return true
  }

  func begin(_ program: Program) {
    guard active == nil, !program.rows.isEmpty else { return }
    let session = Workout(program, library: library, history: history)
    saveActive(session)
  }

  func update(_ change: (inout Workout) -> Void) {
    guard var session = active else { return }
    change(&session)
    saveActive(session)
  }

  func deleteWorkout(_ id: UUID) {
    guard history.contains(where: { $0.id == id }) else { return }
    let key = id.uuidString
    do {
      let query = FetchDescriptor<Entry>(predicate: #Predicate { $0.key == key })
      if let row = try context.fetch(query).first {
        context.delete(row)
        try context.save()
      }
      privateWorkouts[id] = nil
      history.removeAll { $0.id == id }
    } catch {
      context.rollback()
      self.error = error.localizedDescription
    }
  }

  func finish(now: Date = .now) -> Workout? {
    guard var session = active else { return nil }
    session.end = now
    session.deadline = nil
    guard persist(session.id.uuidString, session) else { return nil }
    if session.duo != nil { privateWorkouts[session.id] = session }
    history.insert(session, at: 0)
    active = nil
    return session
  }
}
