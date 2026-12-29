import Foundation

enum StatsPeriod: String, CaseIterable {
  case week = "7 dage"
  case month = "30 dage"
  case quarter = "3 måneder"
  case year = "1 år"
  case all = "Hele perioden"

  func start(_ now: Date, calendar: Calendar) -> Date? {
    let today = calendar.startOfDay(for: now)
    switch self {
    case .week: return calendar.date(byAdding: .day, value: -6, to: today)
    case .month: return calendar.date(byAdding: .day, value: -29, to: today)
    case .quarter, .year:
      let prior = calendar.date(byAdding: .month, value: self == .quarter ? -3 : -12, to: today)!
      return calendar.date(byAdding: .day, value: 1, to: prior)
    case .all: return nil
    }
  }
}

extension Workout {
  var volume: Double { movements.flatMap(\.recorded).reduce(0) { $0 + $1.kg * Double($1.reps) } }
  var exerciseCount: Int { Set(movements.filter { !$0.recorded.isEmpty }.map(\.id)).count }
  var capybaras: Double { volume / 50 }
}

struct ExerciseResult: Identifiable {
  let id: UUID
  let date: Date
  let sets: [Performance]
  var maxWeight: Double { sets.map(\.kg).max() ?? 0 }
  var volume: Double { sets.reduce(0) { $0 + $1.kg * Double($1.reps) } }
  func reps(at weight: Double) -> Int? { sets.filter { $0.kg == weight }.map(\.reps).max() }
  var oneRM: Double? {
    sets.filter { $0.kg > 0 }.map { $0.reps == 1 ? $0.kg : $0.kg * (1 + Double($0.reps) / 30) }
      .max()
  }
}

func improvement(_ values: [Double]) -> Double? {
  guard values.count > 1, let first = values.first, let last = values.last, first > 0 else {
    return nil
  }
  return (last - first) * 100 / first
}

struct PersonalBest: Identifiable {
  enum Kind: Hashable {
    case weight
    case reps(Double)
    case volume
  }
  struct Key: Hashable {
    let exercise: UUID
    let kind: Kind
  }
  let key: Key
  let name: String
  let workout: UUID
  let date: Date
  let value: Double
  let previous: Double?
  var kind: Kind { key.kind }
  var id: String { "\(workout)-\(key.exercise)-\(kind)" }
}

struct TrainingStats {
  struct Bucket {
    let date: Date
    var count = 0
    var volume = 0.0
  }
  let sessions: [Workout]
  let monthly: Bool
  private(set) var sets = 0
  private(set) var reps = 0
  private(set) var volume = 0.0
  private(set) var average = 0
  private(set) var muscles: [String: Int] = [:]
  private(set) var buckets: [Bucket] = []
  private(set) var records: [PersonalBest] = []
  private(set) var bests: [PersonalBest] = []
  private var byExercise: [UUID: [ExerciseResult]] = [:]

  func results(for id: UUID) -> [ExerciseResult] { byExercise[id] ?? [] }

  init(
    _ history: [Workout], library: Library, period: StatsPeriod, now: Date = .now,
    calendar: Calendar = .current
  ) {
    var cal = calendar
    cal.firstWeekday = 2
    let start = period.start(now, calendar: cal) ?? .distantPast
    var seen = Set<UUID>()
    let all = history.filter {
      $0.end != nil && $0.start <= now && $0.completed > 0 && seen.insert($0.id).inserted
    }
    .sorted { $0.start < $1.start }
    sessions = all.filter { $0.start >= start }
    monthly =
      period == .year
      || (period == .all
        && cal.dateComponents([.month], from: all.first?.start ?? now, to: now).month! >= 4)
    guard let first = sessions.first else { return }
    let unit: Calendar.Component = monthly ? .month : .weekOfYear
    func bucketDate(_ date: Date) -> Date { cal.dateInterval(of: unit, for: date)!.start }
    var cursor = bucketDate(period == .all ? first.start : start)
    var indices: [Date: Int] = [:]
    while cursor <= now {
      indices[cursor] = buckets.count
      buckets.append(Bucket(date: cursor))
      cursor = cal.date(byAdding: unit, value: 1, to: cursor)!
    }
    let musclesByID = Dictionary(uniqueKeysWithValues: library.exercises.map { ($0.id, $0.muscle) })
    var previous: [PersonalBest.Key: PersonalBest] = [:]
    var duration = 0
    for w in all {
      let included = w.start >= start
      if included {
        duration += w.elapsed(now)
        sets += w.completed
        reps += w.reps
        let lifted = w.volume
        volume += lifted
        if let index = indices[bucketDate(w.start)] {
          buckets[index].count += 1
          buckets[index].volume += lifted
        }
      }
      // Compare only the best result per category in a session, including history before the filter.
      for (id, moves) in Dictionary(grouping: w.movements, by: \.id) {
        let values = moves.flatMap(\.recorded)
        guard !values.isEmpty else { continue }
        let result = ExerciseResult(id: w.id, date: w.start, sets: values)
        if included {
          byExercise[id, default: []].append(result)
          muscles[musclesByID[id] ?? "Andet", default: 0] += values.count
        }
        func consider(_ kind: PersonalBest.Kind, _ value: Double) {
          let key = PersonalBest.Key(exercise: id, kind: kind)
          let old = previous[key]?.value
          guard value > 0, value > (old ?? 0) + 0.000001 else { return }
          let best = PersonalBest(
            key: key, name: moves[0].name, workout: w.id, date: w.start, value: value, previous: old
          )
          previous[key] = best
          if included && old != nil { records.append(best) }
        }
        consider(.weight, result.maxWeight)
        consider(.volume, result.volume)
        for (kg, sets) in Dictionary(grouping: values, by: \.kg) {
          consider(.reps(kg), Double(sets.map(\.reps).max()!))
        }
      }
    }
    average = Int((Double(duration) / Double(sessions.count)).rounded())
    bests = previous.values.filter { $0.date >= start }.sorted(by: Self.order)
    records.sort(by: Self.order)
  }

  private static func order(_ a: PersonalBest, _ b: PersonalBest) -> Bool {
    if a.date != b.date { return a.date > b.date }
    if a.name != b.name { return a.name < b.name }
    return a.id < b.id
  }
}
