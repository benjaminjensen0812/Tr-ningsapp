import SwiftUI

struct WorkoutSummary: View {
  @Environment(Store.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let workout: Workout
  let animate: Bool
  @State private var appeared = false

  var body: some View {
    let records = TrainingStats(store.history, library: store.library, period: .all).records.filter
    { $0.workout == workout.id }
    VStack(alignment: .leading, spacing: 16) {
      let combined = workout.volume + (workout.isShared ? workout.duo?.partnerVolume ?? 0 : 0)
      if let duo = workout.duo, workout.isShared {
        VStack(alignment: .leading, spacing: 10) {
          Label("Duo · " + workout.program, systemImage: "person.2.fill").font(.headline)
            .foregroundStyle(purple)
          HStack {
            Text("Dig")
            Spacer()
            Text("\(workout.completed) sæt · \(workout.volume.figure) kg").bold()
          }
          HStack {
            Text(duo.partner)
            Spacer()
            Text("\(duo.partnerCount) sæt · \(duo.partnerVolume.figure) kg").bold()
          }
        }.card()
      }
      if combined > 0 {
        HStack(spacing: 8) {
          VStack(alignment: .leading, spacing: 4) {
            Text(workout.isShared ? "I har løftet sammen" : "Du har løftet").font(
              .subheadline.weight(.medium)
            ).foregroundStyle(muted)
            LiftedNumber(value: appeared || reduceMotion || !animate ? combined : 0)
              .accessibilityLabel("\(combined.figure) kg")
            let count = combined / 50
            let amount = count >= 1 ? count.rounded() : count
            Text(
              count < 0.01
                ? "Under 0,01 capybara"
                : "Ca. \(amount.figure) \(amount == 1 ? "capybara" : "capybaraer")"
            )
            .font(.subheadline.bold())
            Text("Anslået 50 kg pr. dyr").font(.caption).foregroundStyle(muted)
          }
          Spacer(minLength: 0)
          Capybara().frame(width: 104, height: 100).accessibilityHidden(true)
        }.card().onAppear {
          withAnimation(reduceMotion ? nil : .easeOut(duration: 0.85)) { appeared = true }
        }
      } else {
        Text(
          workout.completed == 0
            ? "Ingen sæt registreret" : "0 kg registreret · \(workout.reps) gentagelser uden vægt"
        )
        .font(.headline).frame(maxWidth: .infinity, alignment: .leading).card()
      }
      VStack(spacing: 14) {
        HStack {
          StatMetric(label: "Varighed", value: clock(workout.elapsed(.now)))
          StatMetric(label: "Øvelser", value: String(workout.exerciseCount))
        }
        Divider()
        HStack {
          StatMetric(label: "Gennemførte sæt", value: String(workout.completed), color: purple)
          StatMetric(label: "Gentagelser", value: String(workout.reps))
        }
      }.card()
      if !records.isEmpty {
        Label("Nye rekorder · \(records.count)", systemImage: "trophy.fill").font(.title3.bold())
          .foregroundStyle(success)
        RecordList(records: records)
      }
    }
  }
}

private struct LiftedNumber: View, Animatable {
  var value: Double
  var animatableData: Double {
    get { value }
    set { value = newValue }
  }
  var body: some View {
    Text("\(value.figure) kg").font(.largeTitle.bold()).monospacedDigit()
      .lineLimit(1).minimumScaleFactor(0.55).foregroundStyle(purple)
  }
}

// A resting capybara with a tiny mandarin, drawn in a 104 × 100 point canvas.
private struct Capybara: View {
  var body: some View {
    Canvas { context, _ in
      let fur = Color(red: 0.73, green: 0.49, blue: 0.30)
      let shade = Color(red: 0.54, green: 0.32, blue: 0.19)
      let dark = Color(red: 0.23, green: 0.14, blue: 0.11)
      func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color) {
        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), with: .color(color))
      }
      func line(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ color: Color, _ width: Double) {
        var path = Path()
        path.move(to: a)
        path.addQuadCurve(to: c, control: b)
        context.stroke(
          path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
      }
      oval(5, 82, 94, 10, purple.opacity(0.13))
      oval(17, 44, 82, 43, shade)
      oval(24, 41, 75, 42, fur)
      oval(67, 63, 29, 23, shade)
      oval(59, 79, 22, 9, dark)
      oval(25, 77, 18, 11, dark)
      oval(40, 78, 18, 11, dark)
      oval(20, 20, 12, 16, shade)
      var head = Path()
      head.move(to: CGPoint(x: 5, y: 50))
      head.addCurve(
        to: CGPoint(x: 38, y: 22), control1: CGPoint(x: 14, y: 25), control2: CGPoint(x: 18, y: 21))
      head.addCurve(
        to: CGPoint(x: 62, y: 60), control1: CGPoint(x: 60, y: 22), control2: CGPoint(x: 64, y: 43))
      head.addCurve(
        to: CGPoint(x: 6, y: 65), control1: CGPoint(x: 58, y: 79), control2: CGPoint(x: 13, y: 72))
      head.closeSubpath()
      context.fill(head, with: .color(fur))
      oval(47, 20, 14, 18, shade)
      oval(51, 24, 7, 10, dark)
      oval(2, 42, 28, 26, shade)
      oval(4, 44, 12, 7, dark)
      oval(20, 47, 3, 3, dark)
      line(.init(x: 14, y: 56), .init(x: 17, y: 61), .init(x: 23, y: 56), dark, 1.8)
      line(.init(x: 31, y: 42), .init(x: 36, y: 46), .init(x: 41, y: 41), dark, 2.4)
      oval(36, 49, 10, 5, Color.orange.opacity(0.5))
      oval(25, 7, 22, 18, .orange)
      oval(36, 3, 11, 5, success)
      oval(29, 10, 5, 3, .white.opacity(0.6))
    }
  }
}
