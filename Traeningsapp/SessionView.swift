import SwiftUI

struct SessionView: View {
  @Environment(Store.self) var store
  @Environment(DuoClient.self) var duo
  @State private var correction: Attempt?
  let w: Workout
  let leave: () -> Void
  let finish: () -> Void
  @State private var overview = false
  @State private var history = false
  @State private var confirm = false
  @State private var focused = false
  private var item: Exercise { store.library.exercise(w.current.id) }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Button(action: leave) {
          Image(systemName: "chevron.left").frame(width: 44, height: 44).background(
            .white, in: RoundedRectangle(cornerRadius: 12))
        }
        .accessibilityLabel("Gem og gå til forsiden")
        Text(w.isShared ? "Duo" : "Program \(w.letter)").font(.headline)
        Spacer()
        TimelineView(.periodic(from: .now, by: 1)) { context in
          Text(clock(w.elapsed(context.date))).monospacedDigit().foregroundStyle(muted)
        }
        Button("Oversigt") {
          focused = false
          overview = true
        }
        .font(.headline).buttonStyle(SmallAction())
      }
      if w.isShared { DuoHeader(w: w) }
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            HStack {
              VStack(alignment: .leading, spacing: 4) {
                Text("Øvelse \(w.index + 1) af \(w.movements.count)").font(
                  .subheadline.weight(.medium)
                ).foregroundStyle(purple)
                Text(w.current.name).font(.title.bold())
              }
              Spacer()
              Button("Historik") { history = true }.font(.headline)
                .buttonStyle(SmallAction())
            }.id("top")
            if item.movie != nil || !item.link.isEmpty || (!w.isShared && item.photo != nil) {
              Instruction(item: item, height: w.isShared ? 90 : 124)
            }
            if w.isShared {
              TextField(
                "Min private note",
                text: Binding(
                  get: { w.duo?.notes[item.id] ?? "" },
                  set: { text in
                    let id = item.id
                    store.update { $0.duo?.notes[id] = text }
                  }), axis: .vertical
              ).lineLimit(1...3).textFieldStyle(.roundedBorder).id(item.id)
            } else if !item.note.isEmpty {
              Text(item.note).font(.subheadline).foregroundStyle(muted)
            }
            table
            VStack(spacing: 4) {
              HStack {
                Text("Sæt \(w.slot + 1) af \(w.current.sets.count) · \(w.current.range) reps").font(
                  .subheadline.bold())
                Spacer()
                if !w.isShared {
                  Button {
                    focused = false
                    store.update { $0.extra() }
                  } label: {
                    Label("Sæt", systemImage: "plus").font(.subheadline.bold()).foregroundStyle(
                      purple
                    ).frame(minWidth: 62, minHeight: 40)
                  }
                }
              }.padding(.horizontal, 10)
              HStack {
                adjustment(true)
                adjustment(false)
              }
            }.card(5).id("controls").disabled(
              w.isShared && (w.attempt.status != .pending || w.duo?.pending != nil))
            if !w.isShared {
              Button("Spring resten af øvelsen over") {
                store.update { $0.skipExercise() }
              }.frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(muted)
                .disabled(!w.current.sets.contains { $0.status == .pending })
            }
          }
        }.scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
          .onChange(of: w.index) { proxy.scrollTo("top", anchor: .top) }
          .onChange(of: w.slot) {
            if w.current.sets.count > 3 { proxy.scrollTo("controls", anchor: .bottom) }
          }
      }
      if focused {
        Button("Færdig") { focused = false }.action()
      } else {
        if let deadline = w.deadline { RestBar(deadline: deadline) }
        if w.isShared { DuoControls(w: w, finish: finish) } else { controls }
      }
    }
    .padding(.horizontal, 18).padding(.vertical, 6).page()
    .sensoryFeedback(.success, trigger: w.completed) { old, new in new > old }
    .sheet(item: $correction) { set in
      if let index = w.all.firstIndex(where: { $0.id == set.id }) {
        DuoCorrection(position: index, value: set.value)
      }
    }
    .sheet(isPresented: $overview) {
      Overview(
        w: w, close: { overview = false },
        finish: {
          overview = false
          confirm = true
        })
    }
    .sheet(isPresented: $history) {
      NavigationStack {
        ScrollView { ProgressDetail(item: item).padding(18) }.page().navigationTitle(w.current.name)
          .toolbar { Button("Tilbage") { history = false } }
      }
    }
    .alert("Afslut træning?", isPresented: $confirm) {
      Button("Gem og afslut", action: finish)
      Button("Fortsæt træning", role: .cancel) {}
    } message: {
      Text(
        "Du har registreret \(w.completed) af \(w.all.count) sæt. Kun gennemførte sæt tæller med i resultatet."
      )
    }
  }

  private var table: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        Text("Sæt").frame(width: 38)
        Text("Sidst").frame(maxWidth: .infinity)
        Text("Kg").frame(maxWidth: .infinity)
        Text("Reps").frame(width: 50)
        Text("Status").frame(width: 54)
      }.font(.caption.weight(.medium)).foregroundStyle(muted).frame(height: 26)
      ForEach(w.current.sets.indices, id: \.self) { i in
        let s = w.current.sets[i]
        Button {
          focused = false
          if w.isShared {
            if s.status == .done { correction = s }
          } else {
            store.update { $0.select(w.index, i) }
          }
        } label: {
          HStack(spacing: 0) {
            Text("\(i+1)").frame(width: 38)
            Text(s.previous?.label ?? "–").foregroundStyle(muted).frame(maxWidth: .infinity)
            Text(s.value.kg.formatted()).frame(maxWidth: .infinity)
            Text("\(s.value.reps)").frame(width: 50)
            StatusIcon(status: s.status).frame(width: 54)
          }.font(.subheadline.weight(.medium)).minimumScaleFactor(0.7)
            .frame(minHeight: 38).background(
              i == w.slot
                ? purple.opacity(0.12) : s.status == .done ? success.opacity(0.09) : .clear,
              in: RoundedRectangle(cornerRadius: 7)
            )
            .contentShape(Rectangle())
        }
      }
    }.card(5)
  }

  private func adjustment(_ weight: Bool) -> some View {
    let value = weight ? w.attempt.value.kg : Double(w.attempt.value.reps)
    let step = weight ? 0.5 : 1
    let minValue = weight ? 0.0 : 1.0
    let maxValue = weight ? 9999.0 : 999.0
    func change(_ n: Double) {
      guard n >= minValue, n <= maxValue else { return }
      store.update {
        if weight {
          $0.movements[w.index].sets[w.slot].value.kg = n
        } else {
          $0.movements[w.index].sets[w.slot].value.reps = Int(n)
        }
      }
    }
    let title = weight ? "Kg" : "Reps"
    return VStack(spacing: 2) {
      Text(title).font(.caption).foregroundStyle(muted)
      HStack(spacing: 0) {
        Button {
          focused = false
          change(max(minValue, value - step))
        } label: {
          Image(systemName: "minus").frame(width: 44, height: 44).background(
            .white, in: RoundedRectangle(cornerRadius: 12))
        }.accessibilityLabel("Færre \(title)")
        NumericInput(value: value, decimal: weight, change: change, focusChanged: { focused = $0 })
          .onChange(of: focused) { if !focused { hideKeyboard() } }.accessibilityLabel(title).id(
            w.attempt.id)
        Button {
          focused = false
          change(value + step)
        } label: {
          Image(systemName: "plus").frame(width: 44, height: 44).background(
            .white, in: RoundedRectangle(cornerRadius: 12))
        }.accessibilityLabel("Flere \(title)")
      }
    }.padding(5).background(canvas, in: RoundedRectangle(cornerRadius: 12))
  }

  private func hideKeyboard() {
    UIApplication.shared.sendAction(
      #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
  }
  private var controls: some View {
    VStack(spacing: 10) {
      if w.remaining == 0 {
        Button("Afslut træning") { confirm = true }.action(true)
      } else if w.attempt.status != .done {
        Button("Registrér sæt \(w.slot+1)") {
          store.update { $0.mark(.done, pause: store.library.rest) }
        }.action(true)

      } else {
        Button("Fortsæt til næste sæt") { store.update { $0.mark(.done, pause: 0) } }.action(true)
      }
      HStack {
        if w.attempt.status == .pending {
          Button("Spring sæt over") { store.update { $0.mark(.skipped, pause: 0) } }.action()
        } else {
          Button("Fortryd status") { store.update { $0.mark(.pending, pause: 0) } }.action()
        }
        if w.remaining == 0 && w.attempt.status == .skipped {
          Button("Registrér sæt") { store.update { $0.mark(.done, pause: store.library.rest) } }
            .action()
        } else if w.index + 1 < w.movements.count {
          Button("Næste øvelse") { store.update { $0.select(w.index + 1) } }.action()
        } else if w.remaining > 0 {
          Button("Afslut træning") { confirm = true }.action()
        }
      }.minimumScaleFactor(0.8)
    }
  }
}

private struct SmallAction: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.frame(minHeight: 44).padding(.horizontal, 14).background(
      .white, in: RoundedRectangle(cornerRadius: 12)
    ).contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
  }
}
struct NumericInput: View {
  let value: Double
  let decimal: Bool
  let change: (Double) -> Void
  var focusChanged: (Bool) -> Void = { _ in }
  @State private var draft = ""
  @FocusState private var editing: Bool
  var body: some View {
    TextField("", text: $draft).keyboardType(decimal ? .decimalPad : .numberPad)
      .focused($editing).multilineTextAlignment(.center).font(.title2.bold()).minimumScaleFactor(
        0.55
      )
      .frame(minHeight: 44)
      .onChange(of: value, initial: true) {
        if !editing { draft = value.formatted(.number.grouping(.never)) }
      }
      .onChange(of: editing) {
        focusChanged(editing)
        if !editing { draft = value.formatted(.number.grouping(.never)) }
      }
      .onChange(of: draft) {
        guard editing, let n = Double(draft.replacingOccurrences(of: ",", with: ".")),
          decimal || n.rounded() == n
        else { return }
        change(n)
      }
  }
}

struct StatusIcon: View {
  let status: Attempt.Status
  var body: some View {
    switch status {
    case .done:
      Image(systemName: "checkmark.circle.fill").foregroundStyle(success).accessibilityLabel(
        "Gennemført")
    case .skipped:
      Image(systemName: "forward.end").foregroundStyle(muted).accessibilityLabel("Sprunget over")
    case .pending: Text("–").accessibilityLabel("Mangler")
    }
  }
}

struct RestBar: View {
  @Environment(Store.self) var store
  let deadline: Date
  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let left = Int(ceil(deadline.timeIntervalSince(context.date)))
      if left > 0 {
        HStack {
          Label(clock(left), systemImage: "timer").monospacedDigit().foregroundStyle(purple)
          Spacer()
          Button("−30") { store.update { $0.adjustRest(-30) } }.frame(minWidth: 44, minHeight: 44)
          Button("+30") { store.update { $0.adjustRest(30) } }.frame(minWidth: 44, minHeight: 44)
          Button("Spring over") { store.update { $0.deadline = nil } }.frame(minHeight: 44)
        }.font(.headline).minimumScaleFactor(0.75).padding(.horizontal, 10).background(
          .white, in: RoundedRectangle(cornerRadius: 12))
      }
    }
  }
}

struct Overview: View {
  @Environment(Store.self) var store
  let w: Workout
  let close: () -> Void
  let finish: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(w.program).font(.title.bold())
      Text(
        "\(w.completed) af \(w.all.count) gennemført · \(w.skipped) sprunget over · \(w.remaining) tilbage"
      ).font(.subheadline)
      ProgressView(value: Double(w.completed), total: Double(w.all.count))
      ScrollView {
        VStack(spacing: 8) {
          ForEach(w.movements.indices, id: \.self) { i in
            let m = w.movements[i]
            VStack(alignment: .leading, spacing: 0) {
              Button {
                store.update { $0.select(i) }
                close()
              } label: {
                HStack {
                  Text(m.name).bold()
                  Spacer()
                  Image(systemName: "chevron.right")
                }.frame(minHeight: 44)
              }
              LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))]) {
                ForEach(m.sets.indices, id: \.self) { j in
                  Button {
                    store.update { $0.select(i, j) }
                    close()
                  } label: {
                    HStack {
                      Text("\(j+1).")
                      StatusIcon(status: m.sets[j].status)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44).background(
                      canvas, in: RoundedRectangle(cornerRadius: 10))
                  }
                }
              }
            }.card(10).disabled(w.isShared)
          }
        }
      }
      if let date = w.deadline { RestBar(deadline: date) }
      Button("Fortsæt træning", action: close).action(true)
      if !w.isShared { Button("Afslut træning", action: finish).action() }
    }.padding(18).page().foregroundStyle(ink)
  }
}
