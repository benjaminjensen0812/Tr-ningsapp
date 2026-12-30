import Foundation
import SwiftData

@main struct Flows {
  @MainActor static func main() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    func reopen() throws -> Store {
      try Store(
        container: ModelContainer(
          for: Entry.self,
          configurations: ModelConfiguration(url: url.appendingPathComponent("test.store"))))
    }
    var store = try reopen()
    let plan = store.library.programs[0]
    store.begin(plan)
    let start = store.active!.start
    store.update {
      $0.movements[0].sets[0].value = Performance(kg: 62.5, reps: 11)
      $0.mark(.done, pause: 180, now: start)
      $0.mark(.skipped, pause: 180)
      $0.mark(.done, pause: 180, now: start)
      assert($0.index == 1)
      $0.adjustRest(30, now: start)
      $0.select(0, 1)
    }
    store = try reopen()
    assert(store.active!.rest(start + 60) == 150 && store.active!.slot == 1)
    store.update {
      $0.adjustRest(-30, now: start)
      assert($0.rest(start + 181) == 0)
      $0.select(1)
      $0.skipExercise()
      $0.extra()
    }
    store.edit { $0.programs[0].rows.removeFirst() }
    let partial = store.finish(now: start + 240)!
    assert(partial.completed == 2 && partial.skipped == 4 && partial.remaining == 10)
    assert(partial.elapsed(.now) == 240 && partial.reps == 19)
    store = try reopen()
    assert(store.active == nil && store.history[0].movements[0].recorded[0].kg == 62.5)
    assert(store.library.programs[0].rows.count == 4 && store.library.exercises.count == 12)
    store.begin(plan)
    assert(store.active!.attempt.previous?.reps == 11)
    assert(store.active!.current.sets[1].previous == nil)
    for _ in 0..<15 { store.update { $0.mark(.done, pause: 90) } }
    assert(store.finish()!.completed == 15)
    let restored = try reopen()
    assert(restored.history.count == 2 && restored.history[1].completed == 2)
    let original = restored.history[0]
    restored.edit {
      $0.programs[0].name = "Ændret"
      $0.programs[0].rows.reverse()
      $0.programs[0].rows[0].count = 1
      $0.exercises[0].name = "Nyt navn"
      $0.exercises[0].note = "Kontrol"
      $0.rest = 60
    }
    let edited = try reopen()
    assert(edited.history[0].program == original.program)
    assert(edited.history[0].movements[0].name == "Bænkpres")
    assert(edited.history[0].all.count == 15)
    assert(edited.library.exercise(plan.rows[0].exercise).note == "Kontrol")
    edited.begin(edited.library.programs[0])
    let now = Date()
    edited.update {
      $0.mark(.done, pause: edited.library.rest, now: now)
      assert($0.index == 1 && $0.rest(now + 10) == 50)
      $0.deadline = nil
      $0.skipExercise()
      assert($0.index == 2 && $0.rest(now) == 0)
    }
    assert(edited.finish()!.completed == 1)
    edited.begin(plan)
    let activeID = edited.active!.id
    edited.deleteWorkout(activeID)
    edited.deleteWorkout(original.id)
    let afterDeletion = try reopen()
    assert(afterDeletion.active?.id == activeID)
    assert(
      afterDeletion.history.count == 2 && !afterDeletion.history.contains { $0.id == original.id })
    assert(afterDeletion.history.last?.id == partial.id)
    assert(afterDeletion.library.programs[0].name == "Ændret")
    let accidental = afterDeletion.finish()!
    assert(accidental.completed == 0)
    afterDeletion.deleteWorkout(accidental.id)
    let final = try reopen()
    assert(final.history.count == 2 && final.active == nil)
    let owner = UUID()
    let second = UUID()
    let room = UUID()
    let historyCount = final.history.count
    final.useAccount(owner)
    var duo = Workout(plan, library: final.library, history: final.history)
    duo.duo = DuoInfo(owner: owner, room: room, partner: "Makker")
    duo.duo?.notes[plan.rows[0].exercise] = "Egen note"
    duo.duo?.pending = "pending"
    duo.deadline = Date.now + 180
    assert(final.saveActive(duo))
    let fresh = try reopen()
    fresh.useAccount(second)
    assert(fresh.active == nil && !fresh.saveActive(duo))
    fresh.useAccount(owner)
    assert(fresh.active?.duo?.pending == "pending")
    assert(fresh.active?.duo?.notes[plan.rows[0].exercise] == "Egen note")
    assert(fresh.active!.rest(.now) > 160)
    fresh.update {
      $0.duo?.pending = nil
      $0.mark(.done, pause: 180)
    }
    assert(fresh.finish()?.completed == 1)
    fresh.useAccount(second)
    assert(fresh.history.count == historyCount)
    fresh.useAccount(owner)
    assert(fresh.history.count == historyCount + 1)
    fresh.deleteWorkout(duo.id)
    fresh.useAccount(second)
    fresh.useAccount(owner)
    assert(fresh.history.count == historyCount)
    print("OK – komplet pas, afbrudt pas, pause, navigation, historik og genåbning")
  }
}
