import SwiftUI

struct Home: View {
  @Environment(Store.self) var store
  @Environment(DuoClient.self) var duo
  @Binding var training: Bool
  @State private var newName = ""
  @State private var creating = false
  @State private var path: [UUID] = []
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("Træning").font(.largeTitle.bold())
          Spacer()
          Button {
            duo.show()
          } label: {
            Label(duo.badge == 0 ? "Duo" : "Duo · \(duo.badge)", systemImage: "person.2.fill")
              .font(.subheadline.bold()).foregroundStyle(purple).padding(.horizontal, 12)
              .frame(height: 44).background(.white, in: Capsule())
          }
          Button {
            newName = ""
            creating = true
          } label: {
            Image(systemName: "plus").font(.title2).frame(width: 44, height: 44)
          }.accessibilityLabel("Nyt program")
        }
        WeekCard()
        if let room = duo.state?.room, store.active == nil {
          Button("Duo · " + room.program) { duo.show() }.action()
        } else if duo.badge > 0 && store.active == nil {
          Button("Se Duo-invitationer") { duo.show() }.action()
        }
        if let w = store.active {
          Button("Genoptag \(w.program) · \(w.completed)/\(w.all.count) sæt") { training = true }
            .action(true)
        }
        Text("Mine programmer").font(.title2.bold()).padding(.top, 12)
        ForEach(store.library.programs) { program in
          NavigationLink(value: program.id) {
            HStack(spacing: 16) {
              Cover(photo: program.photo, height: 112).frame(width: 108)
              VStack(alignment: .leading, spacing: 7) {
                Text("PROGRAM \(program.letter)").font(.caption.bold()).foregroundStyle(purple)
                Text(program.name).font(.title3.bold())
                Text("\(program.rows.count) øvelser  ·  \(program.total) sæt").font(.subheadline)
                  .foregroundStyle(muted).padding(.top, 4)
              }
              Spacer(minLength: 0)
              Image(systemName: "chevron.right").font(.subheadline).foregroundStyle(muted).padding(
                .trailing, 10)
            }.card(9)
          }.buttonStyle(.plain)
        }
      }.padding(.horizontal, 18).padding(.vertical, 12)
    }.page().toolbar(.hidden, for: .navigationBar)
      .navigationDestination(for: UUID.self) { id in ProgramView(id: id, training: $training) }
      .alert("Nyt program", isPresented: $creating) {
        TextField("Navn", text: $newName)
        Button("Opret") {
          let i = store.library.programs.count
          let letter = i < 26 ? String(UnicodeScalar(65 + i)!) : String(i + 1)
          let program = Program(letter: letter, name: newName.trimmed)
          if store.edit({ $0.programs.append(program) }) { path = [program.id] }
        }.disabled(newName.trimmed.isEmpty)
        Button("Annuller", role: .cancel) {}
      }
      .navigationDestination(
        isPresented: Binding(get: { !path.isEmpty }, set: { if !$0 { path = [] } })
      ) {
        if let id = path.first { ProgramView(id: id, training: $training) }
      }
  }
}

extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct WeekCard: View {
  @Environment(Store.self) var store
  private var calendar: Calendar {
    var c = Calendar.current
    c.firstWeekday = 2
    return c
  }
  var body: some View {
    let week = calendar.dateInterval(of: .weekOfYear, for: .now)!
    let days = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: week.start)! }
    let sessions = store.history.filter {
      $0.completed > 0 && $0.start >= week.start && $0.start < week.end
    }
    VStack(spacing: 12) {
      HStack {
        Text(
          "\(days[0],format:.dateTime.day().month(.abbreviated)) – \(days[6],format:.dateTime.day().month(.abbreviated))"
        ).font(.headline)
        Spacer()
        Text("\(sessions.count) træningspas").font(.footnote.weight(.medium)).foregroundStyle(
          success)
      }
      HStack(spacing: 0) {
        ForEach(0..<7, id: \.self) { i in
          let done = sessions.contains { calendar.isDate($0.start, inSameDayAs: days[i]) }
          let today = calendar.isDateInToday(days[i])
          VStack(spacing: 5) {
            Text(["M", "T", "O", "T", "F", "L", "S"][i]).font(.caption.bold()).foregroundStyle(
              muted)
            Text("\(calendar.component(.day,from:days[i]))").font(.subheadline.weight(.semibold))
              .frame(width: 34, height: 34).foregroundStyle(done || today ? .white : ink)
              .background(done ? ink : today ? purple : canvas, in: Circle())
              .accessibilityLabel(
                "\(days[i].formatted(date:.long,time:.omitted)) \(done ? "trænet" : "")")
          }.frame(maxWidth: .infinity)
        }
      }
    }.card()
  }
}

struct ProgramView: View {
  @Environment(Store.self) var store
  let id: UUID
  @Environment(DuoClient.self) var duo
  @Binding var training: Bool
  @State private var editing = false
  var plan: Program { store.library.programs.first { $0.id == id }! }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if plan.photo != nil { Cover(photo: plan.photo, height: 164) }
        Text(plan.name).font(.title.bold())
        if plan.rows.isEmpty {
          Button("Tilføj øvelser") { editing = true }.action()
        } else {
          VStack(spacing: 0) {
            ForEach(Array(plan.rows.enumerated()), id: \.element.id) { i, row in
              if i > 0 { Divider() }
              NavigationLink {
                ExerciseDetail(id: row.exercise)
              } label: {
                HStack(spacing: 18) {
                  Text(String(format: "%02d", i + 1)).foregroundStyle(muted)
                  RowInfo(row: row)
                  Spacer()
                  Image(systemName: "chevron.right").font(.subheadline).foregroundStyle(muted)
                }.frame(minHeight: 74).contentShape(Rectangle())
              }.buttonStyle(.plain)
            }
          }.padding(.horizontal, 16).card(0)
        }
      }.padding(18)
    }.page().navigationTitle("Program \(plan.letter)").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        Button {
          editing = true
        } label: {
          Label("Rediger program", systemImage: "pencil")
        }
      }
      .toolbar(.hidden, for: .tabBar)
      .sheet(isPresented: $editing) { ProgramEditor(plan: plan) }
      .safeAreaInset(edge: .bottom) {
        if store.active != nil || !plan.rows.isEmpty {
          VStack(spacing: 8) {
            if store.active == nil {
              Button(duo.state?.room == nil ? "Træn sammen" : "Åbn Duo-træning") { duo.show(plan) }
                .action()
            }
            Button(store.active.map { "Genoptag \($0.program)" } ?? "Træn alene") {
              store.begin(plan)
              training = store.active != nil
            }.action(true)
              .disabled(store.active == nil && duo.state?.room?.phase == "waiting" && duo.online)
              .accessibilityIdentifier(store.active == nil ? "Start træning" : "Genoptag")
          }.padding(.horizontal, 18).padding(.vertical, 8).background(canvas)
        }
      }
  }
}

struct RowInfo: View {
  @Environment(Store.self) var store
  let row: Prescription
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(store.library.exercise(row.exercise).name).font(.headline)
      Text("\(row.count) sæt  ·  \(row.low)–\(row.high) reps  ·  \(row.kg.formatted()) kg").font(
        .subheadline
      ).foregroundStyle(muted)
    }
  }
}

struct ProgramEditor: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @State var plan: Program
  @State private var adding = false
  @State private var selected: Prescription?
  var body: some View {
    NavigationStack {
      List {
        Section("Program \(plan.letter)") {
          TextField("Navn", text: $plan.name).font(.headline)
        }
        Section("Øvelser") {
          ForEach(plan.rows) { row in
            HStack {
              Button {
                plan.rows.removeAll { $0.id == row.id }
              } label: {
                Image(systemName: "minus.circle").frame(width: 36, height: 44)
              }.accessibilityLabel("Fjern fra program")
              Button {
                selected = row
              } label: {
                RowInfo(row: row).frame(minHeight: 58)
              }
            }.buttonStyle(.plain)
          }.onMove { plan.rows.move(fromOffsets: $0, toOffset: $1) }
        }
        Button {
          adding = true
        } label: {
          Label("Tilføj øvelse", systemImage: "plus")
        }
      }
      .environment(\.editMode, .constant(.active))
      .navigationTitle("Rediger program").navigationBarTitleDisplayMode(.inline)
      .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuller") { dismiss() } } }
      .safeAreaInset(edge: .bottom) {
        Button("Gem ændringer") {
          plan.name = plan.name.trimmed
          if store.edit({ bank in
            if let i = bank.programs.firstIndex(where: { $0.id == plan.id }) {
              bank.programs[i] = plan
            }
          }) {
            dismiss()
          }
        }.action(true).disabled(plan.name.trimmed.isEmpty).padding()
      }
      .sheet(isPresented: $adding) {
        NavigationStack {
          Bank(excluded: Set(plan.rows.map(\.exercise))) { id in
            plan.rows.append(Prescription(exercise: id))
            adding = false
          }.toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Luk") { adding = false } }
          }
        }
      }
      .sheet(item: $selected) { row in
        AdjustRow(row: row) { updated in
          if let i = plan.rows.firstIndex(where: { $0.id == updated.id }) { plan.rows[i] = updated }
        }
      }
    }
  }
}

struct AdjustRow: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @State var row: Prescription
  let save: (Prescription) -> Void
  var body: some View {
    NavigationStack {
      Form {
        Section(store.library.exercise(row.exercise).name) {
          Stepper("Antal sæt   \(row.count)", value: $row.count, in: 1...50)
          Stepper("Minimum reps   \(row.low)", value: $row.low, in: 1...row.high)
          Stepper("Maksimum reps   \(row.high)", value: $row.high, in: row.low...999)
          HStack {
            Text("Kg")
            NumericInput(value: row.kg, decimal: true) {
              if (0...9999).contains($0) { row.kg = $0 }
            }
            Stepper("Kg", value: $row.kg, in: 0...9999, step: 0.5).labelsHidden()
          }
        }
      }.navigationTitle("Sæt og gentagelser").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
          Button("Gem ændringer") {
            save(row)
            dismiss()
          }.action(true).padding()
        }
    }
  }
}
