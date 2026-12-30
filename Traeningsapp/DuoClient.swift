import Foundation
import Supabase
import SwiftUI
import UserNotifications

@Observable @MainActor final class DuoClient {
  private(set) var state: DuoSnapshot?
  private(set) var online = false
  private(set) var busy = false
  var message: String?
  var showing = false
  var program: Program?
  var enter = false
  var result: Workout?
  var turnNotice = false
  private var account: TrainingAccount?
  private var store: Store?
  private var user: UUID?
  private var generation = UUID()
  private var reading = false
  private var requestNumber = 0
  private var room: DuoRoom? { state?.room }
  private var defaults: UserDefaults { .standard }
  private var leaveKey: String { "duo.leave.\(user?.uuidString ?? "")" }
  private var hostKey: String { "duo.host.\(user?.uuidString ?? "")" }
  var badge: Int {
    (state?.invites?.count ?? 0)
      + (state?.friends?.filter { $0.incoming && !$0.accepted }.count ?? 0)
  }

  func show(_ plan: Program? = nil) {
    program = plan
    showing = true
    message = nil
    Task { await refresh() }
  }

  func run(account: TrainingAccount, store: Store) async {
    let identity = UUID()
    generation = identity
    self.account = account
    self.store = store
    user = account.userID
    store.useAccount(user)
    state = nil
    online = false
    busy = false
    reading = false
    result = nil
    enter = false
    guard let user else { return }
    // A cached identity can restore a local session even before HTTPS is available.
    let realtime = Task {
      #if targetEnvironment(simulator)
        if DuoTestEndpoint.enabled { return }
      #endif
      while !Task.isCancelled && generation == identity {
        let channel = account.client.channel("training-duo-\(identity)")
        let events = channel.postgresChange(
          UpdateAction.self, schema: "public", table: "training_duo_signals",
          filter: .eq("player", value: user.uuidString.lowercased()))
        do {
          try await channel.subscribeWithError()
          await refresh()
          for await _ in events {
            guard generation == identity, !Task.isCancelled else { break }
            await refresh()
          }
        } catch { /* Reconcile through HTTPS while the socket reconnects. */  }
        await account.client.removeChannel(channel)
        try? await Task.sleep(for: .seconds(4))
      }
    }
    defer { realtime.cancel() }
    while !Task.isCancelled && generation == identity {
      await refresh()
      for _ in 0..<10 {
        try? await Task.sleep(for: .seconds(3))
        if Task.isCancelled || room != nil || showing || !online || store.active?.isShared == true {
          break
        }
      }
    }
  }

  private func rpc(_ command: DuoCommand, user: UUID) async throws -> DuoSnapshot {
    var payload = command
    payload.user = user
    #if targetEnvironment(simulator)
      if DuoTestEndpoint.enabled { return try await DuoTestEndpoint.send(payload) }
    #endif
    guard let account, account.userID == user else { throw CancellationError() }
    return try await account.client.rpc("training_duo_command", params: ["p": payload]).execute()
      .value
  }

  func refresh() async {
    guard !busy, !reading, let user, let store else { return }
    let token = generation
    reading = true
    defer { if token == generation { reading = false } }
    let serial = requestNumber
    do {
      let snapshot = try await rpc(DuoCommand(op: "read"), user: user)
      guard generation == token, serial == requestNumber, !Task.isCancelled else { return }
      if !online { message = nil }
      online = true
      if let pending = defaults.string(forKey: leaveKey) {
        if let room = snapshot.room, room.id.uuidString == pending {
          await perform(DuoCommand(op: "leave", room: room.id))
          return
        }
        defaults.removeObject(forKey: leaveKey)
      }
      if let pending = store.active?.duo?.pending, store.active?.isShared == true,
        let command = try? JSONDecoder().decode(DuoCommand.self, from: Data(pending.utf8)),
        command.room == snapshot.room?.id, command.rev == snapshot.room?.rev
      {
        await perform(command)
        return
      }
      apply(snapshot)
    } catch {
      if generation == token && serial == requestNumber && !Task.isCancelled { online = false }
    }
  }

  func send(_ command: DuoCommand) {
    guard !busy else { return }
    let identity = generation
    busy = true
    Task {
      guard generation == identity else { return }
      await perform(command)
    }
  }

  private func perform(_ command: DuoCommand) async {
    guard let user else {
      busy = false
      return
    }
    let token = generation
    busy = true
    requestNumber += 1
    message = nil
    defer { if token == generation { busy = false } }
    do {
      let snapshot = try await rpc(command, user: user)
      guard generation == token else { return }
      online = true
      if command.op == "leave" || command.op == "ack" { defaults.removeObject(forKey: leaveKey) }
      apply(snapshot)
    } catch let error as PostgrestError {
      guard generation == token else { return }
      message =
        error.code == "P0001"
        ? error.message : "Kunne ikke gemme. Kontrollér oplysningerne og prøv igen."
      if store?.active?.duo?.pending != nil { store?.update { $0.duo?.pending = nil } }
    } catch {
      if generation == token {
        online = false
        message = "Forbindelsen blev afbrudt. Prøver igen…"
      }
    }
  }

  func create(_ plan: Program, friend: UUID?) {
    guard let store, store.active == nil, !busy else { return }
    defaults.set(plan.id.uuidString, forKey: hostKey)
    let exercises = plan.rows.map { row in
      let e = store.library.exercise(row.exercise)
      return DuoExercise(
        name: e.name, muscle: e.muscle, count: row.count, low: row.low, high: row.high)
    }
    send(DuoCommand(op: "create", target: friend, program: plan.name, plan: exercises))
  }

  func submit(_ op: String, at position: Int? = nil, value: Performance? = nil) {
    guard let store, let w = store.active, let room, w.isShared, room.id == w.duo?.room,
      room.rev == w.duo?.revision, !busy, w.duo?.pending == nil,
      room.phase == "active", room.mine || op == "edit" || op == "finish"
    else { return }
    let v = value ?? w.attempt.value
    let command = DuoCommand(
      op: op, room: room.id, rev: room.rev, pos: position ?? room.pos, kg: v.kg, reps: v.reps)
    guard let data = try? JSONEncoder().encode(command) else { return }
    store.update { $0.duo?.pending = String(decoding: data, as: UTF8.self) }
    if store.active?.duo?.pending != nil { send(command) }
  }

  func continueAlone() {
    guard let store, let info = store.active?.duo, !busy else { return }
    store.update { w in
      w.duo?.solo = true
      w.duo?.pending = nil
      if let i = w.movements.firstIndex(where: { $0.sets.contains { $0.status == .pending } }) {
        w.select(i)
      }
    }
    guard store.active?.duo?.solo == true else { return }
    defaults.set(info.room.uuidString, forKey: leaveKey)
    send(DuoCommand(op: "leave", room: info.room))
  }

  private func apply(_ snapshot: DuoSnapshot) {
    guard let store, let user, user == store.owner else { return }
    let prior = room
    if let incoming = snapshot.room, let prior, incoming.id == prior.id && incoming.rev < prior.rev
    {
      return
    }
    state = snapshot
    guard let room = snapshot.room, room.start != nil else { return }
    if store.history.contains(where: { $0.duo?.room == room.id }) {
      if room.end != nil { acknowledge(room.id) }
      return
    }
    if let current = store.active, current.duo?.room != room.id || !current.isShared { return }
    var workout: Workout
    let starting = store.active == nil
    if let local = store.active {
      workout = local
    } else {
      var library = store.library
      let preferred =
        room.host ? defaults.string(forKey: hostKey).flatMap(UUID.init(uuidString:)) : nil
      workout = room.makeWorkout(
        owner: user, library: &library, history: store.history, preferred: preferred)
      if library.exercises.count != store.library.exercises.count && !store.edit({ $0 = library }) {
        return
      }
    }
    if workout.duo?.revision != room.rev || workout.duo?.pending != nil {
      if let pending = workout.duo?.pending,
        let action = try? JSONDecoder().decode(DuoCommand.self, from: Data(pending.utf8)),
        let slot = action.pos, room.phase == "active"
      {
        if action.op == "edit" {
          if slot >= room.own.count || room.own[slot].kg != action.kg
            || room.own[slot].reps != action.reps
          {
            message = "Sættet blev ændret imens. Kontrollér resultatet og prøv igen."
          }
        } else if room.own.count <= slot {
          message = "Turen er opdateret. Prøv igen."
        }
      }
      workout.duo?.pending = nil
      room.reconcile(&workout, pause: store.library.rest)
      guard store.saveActive(workout) else { return }
    }
    if room.phase == "finished", let end = room.end {
      guard let saved = store.finish(now: Date(timeIntervalSince1970: end)) else { return }
      result = saved
      showing = false
      acknowledge(room.id)
    } else {
      if starting || showing {
        showing = false
        enter = true
      }
      if starting && store.library.notify {
        Task {
          _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert, .sound,
          ])
        }
      }
      if room.mine && (prior?.mine != true || prior?.pos != room.pos) {
        turnNotice.toggle()
        if store.library.notify {
          let notice = UNMutableNotificationContent()
          notice.title = "Din tur"
          notice.body = "\(workout.current.name) · Sæt \(workout.slot+1)"
          UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "duo-turn", content: notice, trigger: nil))
        }
      }
    }
  }

  private func acknowledge(_ id: UUID) {
    defaults.set(id.uuidString, forKey: leaveKey)
    let identity = generation
    Task { [weak self] in
      guard let self, self.generation == identity, self.room?.id == id else { return }
      self.send(DuoCommand(op: "ack", room: id))
    }
  }
}

#if targetEnvironment(simulator)
  enum DuoTestEndpoint {
    static let identity = ProcessInfo.processInfo.environment["DUO_TEST_USER"].flatMap(
      UUID.init(uuidString:))
    static var enabled: Bool {
      identity != nil && ProcessInfo.processInfo.environment["TRAINING_UI_TEST"] != nil
    }
    static func send(_ command: DuoCommand) async throws -> DuoSnapshot {
      var request = URLRequest(url: URL(string: "http://127.0.0.1:18742/duo")!)
      request.httpMethod = "POST"
      request.httpBody = try JSONEncoder().encode(command)
      let (data, _) = try await URLSession.shared.data(for: request)
      return try JSONDecoder().decode(DuoSnapshot.self, from: data)
    }
  }
#endif
