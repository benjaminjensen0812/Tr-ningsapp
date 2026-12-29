import SwiftData
import SwiftUI
import UserNotifications

final class Alerts: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Alerts()
  private let center = UNUserNotificationCenter.current()
  private let key = "rest"
  private var task: Task<Void, Never>?

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler handler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    handler([.banner, .sound])
  }

  @MainActor func schedule(_ date: Date?, enabled: Bool) {
    task?.cancel()
    center.removePendingNotificationRequests(withIdentifiers: [key])
    guard enabled, let date, date > .now else { return }
    task = Task {
      guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true,
        !Task.isCancelled, date > .now
      else { return }
      let message = UNMutableNotificationContent()
      message.title = "Pausen er slut"
      message.body = "Klar til næste sæt?"
      message.sound = .default
      let timer = UNTimeIntervalNotificationTrigger(
        timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
      try? await center.add(
        UNNotificationRequest(identifier: key, content: message, trigger: timer))
    }
  }
}

@main
struct TraeningsappApp: App {
  @State private var store: Store?
  @State private var trainingAccount = TrainingAccount()
  @State private var failure = ""

  var body: some Scene {
    WindowGroup {
      Group {
        if let store {
          ContentView().environment(store).environment(trainingAccount)
            .onChange(of: store.active?.deadline, initial: true) {
              Alerts.shared.schedule(store.active?.deadline, enabled: store.library.notify)
            }
        } else if failure.isEmpty {
          ProgressView().task {
            UNUserNotificationCenter.current().delegate = Alerts.shared
            do {
              #if targetEnvironment(simulator)
                if let token = ProcessInfo.processInfo.environment["TRAINING_UI_TEST"],
                  let id = UUID(uuidString: token)
                {
                  let url = URL.temporaryDirectory.appending(path: id.uuidString + ".store")
                  let test = try Store(
                    container: ModelContainer(
                      for: Entry.self, configurations: ModelConfiguration(url: url)))
                  test.edit { $0.notify = false }
                  store = test
                } else {
                  store = try Store(container: ModelContainer(for: Entry.self))
                }
              #else
                store = try Store(container: ModelContainer(for: Entry.self))
              #endif
            } catch { failure = error.localizedDescription }
          }
        } else {
          ContentUnavailableView(
            "Kunne ikke åbne træningsdata", systemImage: "exclamationmark.triangle",
            description: Text(failure))
        }
      }
      .preferredColorScheme(.light)
      .environment(\.locale, Locale(identifier: "da_DK"))
      .tint(purple)
    }
  }
}
