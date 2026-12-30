import Foundation

struct Exercise: Codable, Identifiable {
  var id = UUID()
  var name = ""
  var muscle = "Bryst"
  var photo: String?
  var note = ""
  var link = ""
  var movie: String?
}

struct Prescription: Codable, Identifiable {
  var id = UUID()
  var exercise: UUID
  var count = 3
  var low = 8
  var high = 12
  var kg = 0.0
}

struct Program: Codable, Identifiable {
  var id = UUID()
  var letter: String
  var name: String
  var photo: String?
  var rows: [Prescription] = []
  var total: Int { rows.reduce(0) { $0 + $1.count } }
}

struct Library: Codable {
  var exercises: [Exercise] = []
  var programs: [Program] = []
  var rest = 180
  var notify = true

  func exercise(_ id: UUID) -> Exercise {
    exercises.first { $0.id == id }!
  }

  static func initial() -> Self {
    var bank = Library()
    func add(_ name: String, _ muscle: String, _ kg: Double, _ photo: String? = nil) -> Prescription
    {
      let item = Exercise(name: name, muscle: muscle, photo: photo)
      bank.exercises.append(item)
      return Prescription(exercise: item.id, kg: kg)
    }
    let a = [
      add("Bænkpres", "Bryst", 60, "C"), add("Skulderpres", "Skuldre", 18),
      add("Lat pulldown", "Ryg", 45), add("Biceps curl", "Arme", 12, "A"),
      add("Triceps pushdown", "Arme", 25),
    ]
    let b = [
      add("Squat", "Ben", 60, "B"), add("Benpres", "Ben", 80), add("Leg curl", "Ben", 35),
      add("Leg extension", "Ben", 30), add("Lægpres", "Ben", 50),
    ]
    let c = [add("Dødløft", "Ben og ryg", 60), a[1], a[2], add("Lunges", "Ben", 12), a[3]]
    bank.programs = [
      Program(letter: "A", name: "Overkrop", photo: "A", rows: a),
      Program(letter: "B", name: "Ben", photo: "B", rows: b),
      Program(letter: "C", name: "Hele kroppen", photo: "C", rows: c),
    ]
    return bank
  }
}

struct Performance: Codable {
  var kg: Double
  var reps: Int
  var label: String { "\(kg.formatted()) × \(reps)" }
}

struct Attempt: Codable, Identifiable {
  enum Status: String, Codable { case pending, skipped, done }
  var id = UUID()
  var previous: Performance?
  var value: Performance
  var status = Status.pending
}

struct Movement: Codable, Identifiable {
  var id: UUID
  var name: String
  var range: String
  var sets: [Attempt]
  var recorded: [Performance] { sets.filter { $0.status == .done }.map(\.value) }
}

struct DuoInfo: Codable {
  let owner: UUID
  let room: UUID
  var partner: String
  var partnerCount = 0
  var partnerVolume = 0.0
  var solo = false
  var revision = -1
  var pending: String?
  var notes: [UUID: String] = [:]
}

struct Workout: Codable, Identifiable {
  var duo: DuoInfo?
  var isShared: Bool { duo?.solo == false }

  var id = UUID()
  var program: String
  var letter: String
  var start: Date
  var end: Date?
  var deadline: Date?
  var movements: [Movement]
  var index = 0
  var slot = 0
  var current: Movement { movements[index] }
  var attempt: Attempt { current.sets[slot] }
  var all: [Attempt] { movements.flatMap(\.sets) }
  var completed: Int { all.filter { $0.status == .done }.count }
  var skipped: Int { all.filter { $0.status == .skipped }.count }
  var remaining: Int { all.count - completed - skipped }
  var reps: Int { movements.flatMap(\.recorded).reduce(0) { $0 + $1.reps } }

  init(_ plan: Program, library: Library, history: [Workout], now: Date = .now) {
    start = now
    program = plan.name
    letter = plan.letter
    movements = plan.rows.map { row in
      let item = library.exercise(row.exercise)
      let last = history.lazy.compactMap { session in
        session.movements.first { $0.id == row.exercise && !$0.recorded.isEmpty }
      }.first
      let sets = (0..<row.count).map { position in
        let prior = last?.sets.dropFirst(position).first
        let previous = prior?.status == .done ? prior?.value : nil
        return Attempt(
          previous: previous, value: Performance(kg: row.kg, reps: previous?.reps ?? row.low))
      }
      return Movement(id: item.id, name: item.name, range: "\(row.low)–\(row.high)", sets: sets)
    }
  }

  func elapsed(_ now: Date) -> Int { max(0, Int((end ?? now).timeIntervalSince(start))) }
  func rest(_ now: Date) -> Int { max(0, Int(ceil(deadline?.timeIntervalSince(now) ?? 0))) }

  mutating func adjustRest(_ seconds: Int, now: Date = .now) {
    guard let deadline, deadline > now else { return }
    let next = deadline.addingTimeInterval(Double(seconds))
    self.deadline = next > now ? next : nil
  }

  mutating func select(_ exercise: Int, _ set: Int? = nil) {
    index = exercise
    slot = set ?? current.sets.firstIndex { $0.status == .pending } ?? 0
  }

  mutating func extra() {
    let value = attempt.value
    movements[index].sets.append(Attempt(value: value))
    slot = current.sets.count - 1
  }

  mutating func mark(_ status: Attempt.Status, pause: Int, now: Date = .now) {
    let fresh = attempt.status != .done
    movements[index].sets[slot].status = status
    if status == .done && fresh { deadline = now.addingTimeInterval(Double(pause)) }
    if status != .pending { advance() }
  }

  mutating func skipExercise() {
    for i in current.sets.indices where current.sets[i].status == .pending {
      movements[index].sets[i].status = .skipped
    }
    advance()
  }

  private mutating func advance() {
    for offset in 0..<movements.count {
      let i = (index + offset) % movements.count
      if movements[i].sets.contains(where: { $0.status == .pending }) {
        select(i)
        return
      }
    }
  }
}
