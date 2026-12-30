import SwiftUI
import UserNotifications

let canvas = Color(red: 244 / 255, green: 244 / 255, blue: 246 / 255)
let ink = Color(red: 0.098, green: 0.098, blue: 0.114)
let muted = Color(red: 0.39, green: 0.39, blue: 0.45)
let purple = Color(red: 0.43, green: 0.24, blue: 0.76)
let success = Color(red: 0.09, green: 0.45, blue: 0.27)

func clock(_ seconds: Int) -> String {
  String(format: "%02d:%02d", seconds / 60, seconds % 60)
}

extension View {
  func card(_ inset: CGFloat = 16) -> some View {
    padding(inset).background(.white, in: RoundedRectangle(cornerRadius: 20))
  }
  func page() -> some View {
    frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(canvas.ignoresSafeArea())
  }
  func action(_ primary: Bool = false) -> some View {
    buttonStyle(ActionStyle(primary: primary))
  }
}

struct ActionStyle: ButtonStyle {
  let primary: Bool
  @Environment(\.isEnabled) var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.headline).frame(maxWidth: .infinity, minHeight: primary ? 55 : 44)
      .foregroundStyle(primary ? .white : ink)
      .background(primary ? ink : .white, in: RoundedRectangle(cornerRadius: 13))
      .contentShape(Rectangle()).opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
  }
}

struct Cover: View {
  let photo: String?
  var height: CGFloat
  var body: some View {
    Rectangle().fill(canvas).frame(height: height).overlay {
      if let photo, let url = Bundle.main.url(forResource: photo, withExtension: "png"),
        let image = UIImage(contentsOfFile: url.path)
      {
        Image(uiImage: image).renderingMode(.original).resizable().scaledToFill()
      } else {
        Image(systemName: "dumbbell").font(.title2).foregroundStyle(muted)
      }
    }.clipShape(RoundedRectangle(cornerRadius: 14))
  }
}

struct ContentView: View {
  @Environment(Store.self) var store
  @Environment(TrainingAccount.self) private var account
  @Environment(\.scenePhase) private var phase
  @State private var duo = DuoClient()
  @State private var training = false
  @State private var result: Workout?
  var body: some View {
    ZStack {
      if let result {
        ResultView(workout: result, close: { self.result = nil })
      } else if training, let workout = store.active {
        SessionView(
          w: workout, leave: { training = false },
          finish: {
            if let saved = store.finish() {
              result = saved
              training = false
            }
          })
      } else {
        TabView {
          NavigationStack { Home(training: $training) }
            .tabItem { Label("Træning", systemImage: "dumbbell") }
          NavigationStack { Bank() }
            .tabItem { Label("Øvelser", systemImage: "books.vertical") }
          NavigationStack { History() }
            .tabItem { Label("Historik", systemImage: "clock.arrow.circlepath") }
          NavigationStack { StatisticsView() }
            .tabItem { Label("Statistik", systemImage: "chart.bar") }
          NavigationStack { SettingsView() }
            .tabItem { Label("Indstillinger", systemImage: "gearshape") }
        }
      }
    }
    .foregroundStyle(ink)
    .environment(duo)
    .sheet(isPresented: $duo.showing) {
      DuoHub().environment(duo)
    }
    .task { await account.restore() }
    .task(id: account.userID) { await duo.run(account: account, store: store) }
    .onChange(of: phase) { if phase == .active { Task { await duo.refresh() } } }
    .onChange(of: duo.enter) {
      if duo.enter {
        training = true
        duo.enter = false
      }
    }
    .onChange(of: duo.result?.id) {
      if let saved = duo.result {
        result = saved
        training = false
        duo.result = nil
      }
    }
    .sensoryFeedback(.impact, trigger: duo.turnNotice)
    .alert(
      "Kunne ikke gemme",
      isPresented: Binding(get: { store.error != nil }, set: { _ in store.error = nil })
    ) {
      Button("OK") {}
    } message: {
      Text(store.error ?? "")
    }
  }
}

struct SettingsView: View {
  @Environment(Store.self) var store
  @Environment(\.scenePhase) var phase
  @State private var denied = false
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        Text("Pause mellem sæt").font(.title2.bold())
        VStack(spacing: 24) {
          HStack {
            Button {
              store.edit { $0.rest -= 30 }
            } label: {
              Image(systemName: "minus").frame(width: 44, height: 44)
            }
            .disabled(store.library.rest <= 30).accessibilityLabel("30 sekunder kortere")
            Spacer()
            Text(clock(store.library.rest)).font(.system(size: 46, weight: .bold)).monospacedDigit()
              .foregroundStyle(purple)
            Spacer()
            Button {
              store.edit { $0.rest += 30 }
            } label: {
              Image(systemName: "plus").frame(width: 44, height: 44)
            }
            .disabled(store.library.rest >= 3600).accessibilityLabel("30 sekunder længere")
          }.font(.title2)
          Text("Starter automatisk efter hvert sæt").foregroundStyle(muted)
        }.padding(.vertical).card()
        Toggle(
          "Notifikation ved pauseslut",
          isOn: Binding(
            get: { store.library.notify },
            set: { enabled in
              store.edit { $0.notify = enabled }
              Alerts.shared.schedule(store.active?.deadline, enabled: enabled)
              if enabled {
                Task {
                  denied =
                    (try? await UNUserNotificationCenter.current().requestAuthorization(options: [
                      .alert, .sound,
                    ])) != true
                }
              }
            })
        ).tint(success).card()
        if denied && store.library.notify {
          Link(
            "Tillad notifikationer i iOS-indstillinger",
            destination: URL(string: UIApplication.openSettingsURLString)!)
        }
        TrainingAccountView()
        Text("Træningen gemmes automatisk på denne iPhone.").font(.subheadline).foregroundStyle(
          muted)
      }.padding(18)
    }.page().navigationTitle("Indstillinger")
      .task(id: phase) {
        denied =
          await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
          == .denied
      }
  }
}
