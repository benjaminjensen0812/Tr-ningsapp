import Foundation

struct DuoExercise: Codable {
  let name: String
  let muscle: String
  let count: Int
  let low: Int
  let high: Int
}

struct DuoCommand: Codable {
  var op: String
  var user: UUID?
  var name: String?
  var code: String?
  var target: UUID?
  var room: UUID?
  var program: String?
  var plan: [DuoExercise]?
  var rev: Int?
  var pos: Int?
  var kg: Double?
  var reps: Int?
}

struct DuoSnapshot: Decodable {
  struct Friend: Decodable, Identifiable {
    let id: UUID
    let name: String
    let accepted: Bool
    let incoming: Bool
  }
  struct Invite: Decodable, Identifiable {
    let id: UUID
    let name: String
    let code: String
    let program: String
  }
  let name: String?
  let code: String?
  let friends: [Friend]?
  let invites: [Invite]?
  let room: DuoRoom?
}

struct DuoRoom: Decodable, Identifiable {
  struct Logged: Decodable {
    let kg: Double
    let reps: Int
    let time: Double
  }
  let id: UUID
  let program: String
  let code: String
  let phase: String
  let host: Bool
  let peer: String?
  let plan: [DuoExercise]
  let start: Double?
  let end: Double?
  let mine: Bool
  let pos: Int
  let rev: Int
  let own: [Logged]
  let partnerCount: Int
  let partnerSkipped: Int
  let partnerVolume: Double

  // Only the program structure crosses devices. Prefer the participant's own prescriptions.
  func makeWorkout(owner: UUID, library: inout Library, history: [Workout], preferred: UUID?)
    -> Workout
  {
    let programs = library.programs.sorted { $0.id == preferred && $1.id != preferred }
    var rows: [Prescription] = []
    var used = Set<UUID>()
    for exercise in plan {
      let local = library.exercises.first {
        !used.contains($0.id)
          && $0.name.localizedCaseInsensitiveCompare(exercise.name) == .orderedSame
      }
      let item = local ?? Exercise(name: exercise.name, muscle: exercise.muscle)
      if local == nil { library.exercises.append(item) }
      used.insert(item.id)
      let prescription = programs.lazy.flatMap(\.rows).first { $0.exercise == item.id }
      rows.append(
        Prescription(
          exercise: item.id, count: exercise.count, low: exercise.low, high: exercise.high,
          kg: prescription?.kg ?? 0))
    }
    let shared = Program(letter: "Duo", name: program, rows: rows)
    var w = Workout(
      shared, library: library, history: history,
      now: Date(timeIntervalSince1970: start ?? Date.now.timeIntervalSince1970))
    w.duo = DuoInfo(owner: owner, room: id, partner: peer ?? "Makker")
    for i in w.movements.indices {
      let movement = w.movements[i]
      for j in movement.sets.indices {
        if let prior = movement.sets[j].previous { w.movements[i].sets[j].value = prior }
      }
      w.duo?.notes[movement.id] =
        history.lazy.compactMap { $0.duo?.notes[movement.id] }.first
        ?? library.exercise(movement.id).note
    }
    return w
  }

  func reconcile(_ w: inout Workout, pause: Int) {
    guard w.duo?.room == id, rev >= (w.duo?.revision ?? -1), !w.movements.isEmpty else { return }
    w.duo?.partnerCount = partnerCount
    w.duo?.partnerVolume = partnerVolume
    w.duo?.revision = rev
    var linear = 0
    for i in w.movements.indices {
      for j in w.movements[i].sets.indices {
        if linear == pos { w.select(i, j) }
        if linear < own.count {
          let row = own[linear]
          if row.reps > 0 {
            if w.movements[i].sets[j].status != .done {
              w.deadline = Date(timeIntervalSince1970: row.time + Double(pause))
            }
            w.movements[i].sets[j].value = Performance(kg: row.kg, reps: row.reps)
            w.movements[i].sets[j].status = .done
          } else {
            w.movements[i].sets[j].status = .skipped
          }
        }
        linear += 1
      }
    }
  }
}
