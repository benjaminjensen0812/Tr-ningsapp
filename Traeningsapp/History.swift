import Charts
import SwiftUI

struct History: View {
  @Environment(Store.self) var store
  @State private var pendingDeletion: Workout?

  var body: some View {
    let history = store.history
    List {
      ForEach(Array(history.enumerated()), id: \.element.id) { i, w in
        if i == 0
          || !Calendar.current.isDate(
            w.start, equalTo: history[i - 1].start, toGranularity: .month)
        {
          Text(w.start, format: .dateTime.month(.wide).year()).font(.title2.bold()).padding(
            .vertical, 8
          )
          .listRowBackground(Color.clear)
          .listRowSeparator(.hidden)
        }
        NavigationLink {
          ResultView(workout: w)
        } label: {
          HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
              Text(w.start, format: .dateTime.day().month().hour().minute()).font(.subheadline)
                .foregroundStyle(muted)
              Text(w.program).font(.title3.bold())
              Text("\(w.completed) sæt").font(.caption).foregroundStyle(muted)
            }
            Spacer()
            Text(clock(w.elapsed(.now))).monospacedDigit()
          }.padding(.vertical, 10)
        }
        .listRowSeparator(.hidden)
        .listRowBackground(RoundedRectangle(cornerRadius: 20).fill(.white).padding(.vertical, 6))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
          Button {
            pendingDeletion = w
          } label: {
            Label("Slet", systemImage: "trash")
          }.tint(.red)
        }
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .page().navigationTitle("Historik")
    .alert(
      "Slet træningspas?",
      isPresented: Binding(
        get: { pendingDeletion != nil },
        set: { if !$0 { pendingDeletion = nil } }
      ), presenting: pendingDeletion
    ) { workout in
      Button("Slet", role: .destructive) { store.deleteWorkout(workout.id) }
      Button("Annuller", role: .cancel) {}
    } message: { workout in
      Text(
        "Du sletter \(workout.program) fra \(workout.start.formatted(date: .abbreviated, time: .shortened)). Det kan ikke fortrydes."
      )
    }
    .overlay {
      if store.history.isEmpty {
        ContentUnavailableView(
          "Ingen træningspas endnu", systemImage: "chart.bar",
          description: Text("Her kan du se dine afsluttede træningspas."))
      }
    }
  }
}

struct ResultView: View {
  let workout: Workout
  var close: (() -> Void)?
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(close == nil ? workout.program : "Træning afsluttet").font(.title.bold())
        Text("\(workout.program) · \(workout.start.formatted(date:.abbreviated,time:.shortened))")
          .foregroundStyle(muted)
        WorkoutSummary(workout: workout, animate: close != nil)
        ForEach(workout.movements) { m in
          VStack(alignment: .leading, spacing: 10) {
            Text(m.name).font(.headline)
            if let note = workout.duo?.notes[m.id], !note.isEmpty {
              Text(note).font(.subheadline).foregroundStyle(muted)
            }
            ForEach(m.sets.indices, id: \.self) { i in
              let s = m.sets[i]
              HStack {
                Text("Sæt \(i+1)").foregroundStyle(muted)
                Spacer()
                Text(
                  s.status == .done
                    ? "\(s.value.kg.formatted()) kg × \(s.value.reps)"
                    : s.status == .skipped ? "Sprunget over" : "Ikke registreret")
                StatusIcon(status: s.status)
              }.font(.subheadline)
            }
          }.card()
        }
      }.padding(18)
    }.page().safeAreaInset(edge: .bottom) {
      if let close {
        Button("Til træning", action: close).action(true).padding().background(canvas)
      }
    }
  }
}

struct ProgressDetail: View {
  @Environment(Store.self) var store
  let item: Exercise
  struct Point: Identifiable {
    let id: UUID
    let date: Date
    let values: [Performance]
    var best: Double { values.map(\.kg).max() ?? 0 }
  }
  var points: [Point] {
    store.history.compactMap { w in
      guard let m = w.movements.first(where: { $0.id == item.id }), !m.recorded.isEmpty else {
        return nil
      }
      return Point(id: w.id, date: w.start, values: m.recorded)
    }
  }

  var body: some View {
    let data = points
    VStack(alignment: .leading, spacing: 16) {
      Text("Tungeste sæt").font(.title2.bold())
      if let latest = data.first {
        let peak = data.map(\.best).max() ?? 0
        let reps = data.flatMap(\.values).map(\.reps).max() ?? 0
        VStack(alignment: .leading, spacing: 16) {
          Text("Rekorder").font(.headline)
          Text("Højeste vægt \(peak.formatted()) kg · Flest reps \(reps)").font(.subheadline)
          Chart(Array(data.prefix(8).reversed())) { p in
            BarMark(x: .value("Pas", p.id.uuidString), y: .value("Kg", p.best))
              .foregroundStyle(p.id == latest.id ? purple : purple.opacity(0.2)).cornerRadius(6)
              .annotation { Text(p.best.formatted()).font(.caption2) }
              .accessibilityLabel(Text(p.date, style: .date))
          }.chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(domain: 0...max(1, peak * 1.25))
            .frame(height: 130)
          ForEach(data) { p in
            Divider()
            HStack(alignment: .top) {
              Text(p.date, format: .dateTime.day().month().year()).foregroundStyle(muted)
              Spacer()
              Text(p.values.map { "\($0.kg.formatted()) kg × \($0.reps)" }.joined(separator: "\n"))
                .multilineTextAlignment(.trailing).bold()
            }.font(.subheadline)
          }
        }.card()
      } else {
        Text("Registrér et sæt og afslut træningen for at se din udvikling.").foregroundStyle(muted)
          .card()
      }
    }
  }
}
