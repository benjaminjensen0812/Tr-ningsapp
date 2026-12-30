import SwiftUI
import UserNotifications

struct DuoHub: View {
  @Environment(DuoClient.self) var duo
  @Environment(Store.self) var store
  @Environment(TrainingAccount.self) var account
  @State private var name = ""
  @State private var code = ""
  @State private var friendCode = ""
  @State private var rename = false

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if account.userID == nil {
            TrainingAccountView()
          } else {
            if let message = duo.message { Text(message).foregroundStyle(muted) }
            if !duo.online {
              Button {
                Task { await duo.refresh() }
              } label: {
                Label("Opret forbindelse igen", systemImage: "arrow.clockwise")
              }.action()
            }
            if duo.state?.code == nil || rename {
              VStack(alignment: .leading, spacing: 12) {
                Text("Hvad skal din makker kalde dig?").font(.headline)
                TextField("Dit navn", text: $name).textFieldStyle(.roundedBorder)
                Button("Gem navn") {
                  duo.send(DuoCommand(op: "profile", name: name.trimmed))
                  rename = false
                }.action(true).disabled(name.trimmed.isEmpty || name.trimmed.count > 32)
              }.card()
            } else if let room = duo.state?.room {
              VStack(alignment: .leading, spacing: 14) {
                Text(room.program).font(.title2.bold())
                Text(
                  room.phase == "declined" ? "Invitationen blev afvist" : "Afventer træningsmakker"
                ).foregroundStyle(purple)
                Text("\(duo.state?.name ?? "Du") starter · \(room.peer ?? "Åben kode")")
                if room.phase == "waiting" {
                  codeLabel("Sessionskode", room.code)
                  Text(
                    "Koden gælder i 24 timer. \(room.peer == nil ? "Den første med koden kan deltage." : "Kun din inviterede makker kan deltage.")"
                  ).font(.footnote).foregroundStyle(muted)
                }
                Button(room.phase == "waiting" ? "Annuller invitation" : "Luk session") {
                  duo.send(DuoCommand(op: "leave", room: room.id))
                }.action()
              }.card()
            } else if store.active != nil {
              Text("Afslut din igangværende træning, før du starter en ny.").card()
            } else {
              if let plan = duo.program {
                VStack(alignment: .leading, spacing: 12) {
                  Text(plan.name).font(.title2.bold())
                  Text("Du starter. I deler øvelser og sæt. Vægt, reps og noter er individuelle.")
                    .font(.subheadline).foregroundStyle(muted)
                  ForEach(duo.state?.friends?.filter(\.accepted) ?? []) { friend in
                    Button("Invitér \(friend.name)") { duo.create(plan, friend: friend.id) }.action(
                      true)
                  }
                  Button("Opret sessionskode") { duo.create(plan, friend: nil) }.action(true)
                }.card()
              }
              ForEach(duo.state?.invites ?? []) { invite in
                VStack(alignment: .leading, spacing: 10) {
                  Text(invite.program).font(.title3.bold())
                  Text("\(invite.name) inviterer dig og starter først")
                  HStack {
                    Button("Afvis") { duo.send(DuoCommand(op: "decline", room: invite.id)) }
                      .action()
                    Button("Acceptér invitation") {
                      duo.send(DuoCommand(op: "join", code: invite.code))
                    }.action(true)
                  }
                }.card()
              }
              if duo.program == nil {
                input("Sessionskode", text: $code, button: "Brug kode", op: "join")
              }
              Text("Træningsmakkere").font(.title2.bold())
              VStack(alignment: .leading, spacing: 12) {
                HStack {
                  Text(duo.state?.name ?? "").bold()
                  Spacer()
                  Button("Ret navn") {
                    name = duo.state?.name ?? ""
                    rename = true
                  }.foregroundStyle(purple)
                }
                codeLabel("Din vennekode", duo.state?.code ?? "")
              }.card()
              ForEach(duo.state?.friends ?? []) { friend in
                VStack(alignment: .leading, spacing: 8) {
                  HStack {
                    Text(friend.name).bold()
                    Spacer()
                    Text(friend.accepted ? "Makker" : friend.incoming ? "Anmodning" : "Sendt")
                      .foregroundStyle(friend.accepted ? success : muted)
                  }
                  if !friend.accepted && friend.incoming {
                    HStack {
                      Button("Afvis") { duo.send(DuoCommand(op: "reject", target: friend.id)) }
                        .action()
                      Button("Acceptér") { duo.send(DuoCommand(op: "accept", target: friend.id)) }
                        .action(true)
                    }
                  }
                }.card()
              }
              input("Vennekode", text: $friendCode, button: "Send anmodning", op: "request")
              Text("Vælg et program og tryk på Træn sammen for at invitere en makker.").font(
                .footnote
              ).foregroundStyle(muted)
            }
          }
        }.padding(18).disabled(duo.busy)
      }.scrollDismissesKeyboard(.immediately).page().navigationTitle("Duo")
        .toolbar { Button("Luk") { duo.showing = false } }
        .refreshable { await duo.refresh() }
    }.foregroundStyle(ink)
  }

  func input(_ title: String, text: Binding<String>, button: String, op: String) -> some View {
    HStack {
      TextField(title, text: text).textInputAutocapitalization(.characters).autocorrectionDisabled()
      Button(button) {
        duo.send(DuoCommand(op: op, code: text.wrappedValue.trimmed))
        text.wrappedValue = ""
      }.font(.subheadline.bold()).foregroundStyle(purple).disabled(
        text.wrappedValue.trimmed.isEmpty
      ).frame(minHeight: 44)
    }.card()
  }

  func codeLabel(_ title: String, _ value: String) -> some View {
    HStack {
      VStack(alignment: .leading) {
        Text(title).font(.caption).foregroundStyle(muted)
        Text(value).font(.headline.monospaced()).textSelection(.enabled).accessibilityIdentifier(
          title)
      }
      Spacer()
      Button {
        UIPasteboard.general.string = value
      } label: {
        Image(systemName: "doc.on.doc").frame(width: 44, height: 44)
      }.accessibilityLabel("Kopiér kode")
      ShareLink(item: value)
    }
  }
}

struct DuoHeader: View {
  @Environment(DuoClient.self) var duo
  let w: Workout
  var body: some View {
    let room = duo.state?.room
    let partner = w.duo?.partner ?? "Makker"
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        if !duo.online {
          Label("Forbinder igen…", systemImage: "wifi.slash")
        } else if room?.phase == "left" || room == nil {
          Text("Din makker har forladt træningen")
        } else if w.duo?.pending != nil {
          Text("Gemmer sæt…")
        } else {
          Text(room?.mine == true ? "Din tur" : "Din makkers tur")
        }
        Spacer()
        if let date = w.deadline {
          TimelineView(.periodic(from: .now, by: 1)) { t in
            if date > t.date { Text("Du holder pause").font(.caption).foregroundStyle(muted) }
          }
        }
      }.font(.headline).foregroundStyle(purple)
      HStack {
        Text("Dig · \(w.completed)/\(w.all.count)")
        Spacer()
        Text("\(partner) · \(room?.partnerCount ?? 0)/\(w.all.count)")
      }.font(.subheadline.bold())
      if let room, room.phase == "active" {
        Text("\(room.program) · \(room.host ? "Du" : partner) startede · Sæt \(w.slot+1)")
          .font(.caption).foregroundStyle(muted)
      }
      if let room, room.partnerSkipped > 0 {
        Text("Makker sprang \(room.partnerSkipped) sæt over").font(.caption).foregroundStyle(muted)
      }
      if let message = duo.message { Text(message).font(.caption).foregroundStyle(muted) }
    }.card(12)
  }
}

struct DuoControls: View {
  @Environment(DuoClient.self) var duo
  let w: Workout
  let finish: () -> Void
  @State private var confirmLeave = false
  @State private var confirmEnd = false
  var body: some View {
    let room = duo.state?.room
    let canLog = room?.mine == true && room?.phase == "active" && w.duo?.pending == nil
    VStack(spacing: 6) {
      if room?.phase == "left" || (duo.online && room == nil) {
        Button("Fortsæt alene") { duo.continueAlone() }.action(true)
        Button("Gem og afslut") { confirmEnd = true }.action()
      } else {
        Button(
          canLog
            ? "Registrér sæt \(w.slot+1)"
            : w.duo?.pending != nil ? "Afventer synkronisering" : "Afventer træningsmakker"
        ) {
          duo.submit("done")
        }.action(true).disabled(!canLog || duo.busy)
        HStack {
          Button("Spring sæt over") { duo.submit("skip") }.action().disabled(!canLog || duo.busy)
          Menu {
            Button("Spring øvelse over") { duo.submit("skipExercise") }.disabled(!canLog)
            Button("Fortsæt alene") { confirmLeave = true }
            Button("Afslut for begge") { confirmEnd = true }.disabled(!duo.online)
          } label: {
            Label("Duo", systemImage: "person.2").frame(maxWidth: .infinity, minHeight: 44)
              .background(.white, in: RoundedRectangle(cornerRadius: 13))
          }.disabled(duo.busy)
        }
      }
    }
    .alert("Fortsæt alene?", isPresented: $confirmLeave) {
      Button("Fortsæt alene") { duo.continueAlone() }
      Button("Annuller", role: .cancel) {}
    } message: {
      Text("Dine bekræftede sæt bevares. Din makker får besked, når forbindelsen er tilbage.")
    }
    .alert("Afslut træning?", isPresented: $confirmEnd) {
      Button("Gem og afslut") {
        if room?.phase == "active" {
          duo.submit("finish")
        } else {
          duo.continueAlone()
          finish()
        }
      }
      Button("Annuller", role: .cancel) {}
    } message: {
      Text(
        room?.phase == "active"
          ? "I afslutter begge nu. Kun registrerede sæt tæller."
          : "Kun dine registrerede sæt tæller.")
    }
  }
}

struct DuoCorrection: View {
  @Environment(DuoClient.self) var duo
  @Environment(\.dismiss) var dismiss
  let position: Int
  @State var value: Performance
  var body: some View {
    NavigationStack {
      Form {
        LabeledContent("Kg") {
          NumericInput(value: value.kg, decimal: true) {
            if (0...9999).contains($0) { value.kg = $0 }
          }
        }
        Stepper("Gentagelser · \(value.reps)", value: $value.reps, in: 1...999)
        Button("Gem ændringer") {
          duo.submit("edit", at: position, value: value)
          dismiss()
        }.disabled(duo.busy || !duo.online)
      }.navigationTitle("Ret dit sæt")
    }.presentationDetents([.medium])
  }
}
