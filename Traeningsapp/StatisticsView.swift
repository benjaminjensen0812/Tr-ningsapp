import Charts
import SwiftUI

private enum Area: String, CaseIterable {
  case overview = "Overblik"
  case progression = "Øvelser"
  case records = "Rekorder"
}

extension Double {
  var figure: String {
    formatted(.number.locale(Locale(identifier: "da_DK")).precision(.fractionLength(0...2)))
  }
}

struct StatisticsView: View {
  @Environment(Store.self) private var store
  @State private var area = Area.overview
  @State private var period = StatsPeriod.month
  @State private var exerciseID: UUID?
  @Environment(\.scenePhase) private var phase
  @State private var refreshDate = Date.now

  var body: some View {
    let stats = TrainingStats(
      store.history, library: store.library, period: period, now: refreshDate)
    VStack(spacing: 12) {
      HStack {
        Text("Statistik").font(.largeTitle.bold())
        Spacer()
        Menu {
          Picker("Periode", selection: $period) {
            ForEach(StatsPeriod.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }
        } label: {
          HStack(spacing: 6) {
            Text(period.rawValue)
            Image(systemName: "chevron.down").font(.caption.bold())
          }.font(.subheadline.bold()).foregroundStyle(purple)
            .padding(.horizontal, 14).frame(minHeight: 44).background(
              .white, in: RoundedRectangle(cornerRadius: 13))
        }.accessibilityIdentifier("Periode")
      }
      Picker("Visning", selection: $area) {
        ForEach(Area.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }.pickerStyle(.segmented)
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if area == .progression {
            let exercises = store.library.exercises.sorted {
              $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            if let item = exercises.first(where: { $0.id == exerciseID }) ?? exercises.first(
              where: { !stats.results(for: $0.id).isEmpty }) ?? exercises.first
            {
              Text("Øvelsesprogression").font(.title2.bold())
              Menu {
                ForEach(exercises) { exercise in
                  Button(exercise.name) { exerciseID = exercise.id }
                }
              } label: {
                HStack {
                  Text(item.name).font(.headline)
                  Spacer()
                  Image(systemName: "chevron.up.chevron.down").foregroundStyle(purple)
                }.card()
              }
              ExerciseCharts(results: stats.results(for: item.id)).id(item.id)
            }
          } else if stats.sessions.isEmpty {
            ContentUnavailableView(
              "Ingen træning i perioden", systemImage: "chart.bar",
              description: Text(
                "Vælg en længere periode eller afslut et træningspas med mindst ét registreret sæt."
              ))
          } else if area == .overview {
            OverviewNumbers(stats: stats)
          } else {
            Text("Personlige rekorder").font(.title2.bold())
            Text("Kun forbedringer tæller som nye rekorder. Første resultat er dit udgangspunkt.")
              .font(.subheadline).foregroundStyle(muted)
            if stats.records.isEmpty {
              Text("Ingen rekorder slået i perioden.").font(.headline)
            } else {
              Text("Nye rekorder · \(stats.records.count)").font(.headline)
              RecordList(records: stats.records)
            }
            let initial = stats.bests.filter { $0.previous == nil }
            if !initial.isEmpty {
              Text("Første resultater").font(.headline)
              RecordList(records: initial)
            }
          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
      }.id(area.rawValue + period.rawValue)
    }.padding(.horizontal, 18).padding(.top, 12).page()
      .toolbar(.hidden, for: .navigationBar)
      .onAppear { refreshDate = .now }
      .onChange(of: phase) { if phase == .active { refreshDate = .now } }
  }
}

struct StatMetric: View {
  let label: String
  let value: String
  var color = ink
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label).font(.subheadline).foregroundStyle(muted)
      Text(value).font(.title2.bold()).monospacedDigit().foregroundStyle(color).lineLimit(1)
        .minimumScaleFactor(0.65)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct OverviewNumbers: View {
  let stats: TrainingStats
  var body: some View {
    VStack(spacing: 14) {
      HStack {
        StatMetric(label: "Træningspas", value: String(stats.sessions.count))
        StatMetric(label: "Volumen", value: "\(stats.volume.figure) kg", color: purple)
      }
      Divider()
      HStack {
        StatMetric(label: "Gns. varighed", value: clock(stats.average))
        StatMetric(label: "Nye rekorder", value: String(stats.records.count))
      }
      Divider()
      HStack {
        StatMetric(label: "Gennemførte sæt", value: String(stats.sets))
        StatMetric(label: "Gentagelser", value: String(stats.reps))
      }
    }.card()
    let interval = stats.monthly ? "måned" : "uge"
    TrendChart(
      title: "Volumen pr. \(interval)", unit: "kg",
      points: stats.buckets.map { Sample(date: $0.date, value: $0.volume) }, monthly: stats.monthly)
    TrendChart(
      title: "Træningsfrekvens", unit: "pas",
      points: stats.buckets.map { Sample(date: $0.date, value: Double($0.count)) },
      monthly: stats.monthly)
    VStack(alignment: .leading, spacing: 14) {
      Text("Sæt pr. muskelgruppe").font(.headline)
      ForEach(
        stats.muscles.keys.sorted { a, b in
          let x = stats.muscles[a] ?? 0
          let y = stats.muscles[b] ?? 0
          return x == y ? a < b : x > y
        }, id: \.self
      ) { group in
        let n = stats.muscles[group] ?? 0
        VStack(spacing: 6) {
          HStack {
            Text(group)
            Spacer()
            Text("\(n) sæt").bold()
          }.font(.subheadline)
          ProgressView(value: Double(n), total: Double(stats.sets))
        }
      }
    }.card()
  }
}

private struct ExerciseCharts: View {
  let results: [ExerciseResult]
  @State private var selection: Double?
  var body: some View {
    if results.isEmpty {
      ContentUnavailableView(
        "Ingen registrerede sæt", systemImage: "dumbbell",
        description: Text("Vælg en anden øvelse eller en længere periode."))
    } else {
      let weights = Set(results.flatMap(\.sets).map(\.kg)).sorted()
      let weight = selection.flatMap { weights.contains($0) ? $0 : nil } ?? results.last!.maxWeight
      if results.count == 1 {
        Text("Efter næste pas kan du se ændringen i procent.").font(.subheadline).foregroundStyle(
          muted)
      }
      TrendChart(title: "Maksimal vægt", unit: "kg", points: samples { $0.maxWeight })
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("Flest gentagelser").font(.headline)
          Spacer()
          Menu {
            ForEach(weights, id: \.self) { kg in Button("\(kg.figure) kg") { selection = kg } }
          } label: {
            HStack {
              Text("\(weight.figure) kg")
              Image(systemName: "chevron.down").font(.caption)
            }
            .font(.subheadline.bold()).frame(minHeight: 44).foregroundStyle(purple)
          }
        }
        TrendChart(
          title: "", unit: "reps", points: samples { $0.reps(at: weight).map(Double.init) }
        ).id(weight)
      }.card()
      TrendChart(title: "Volumen pr. pas", unit: "kg", points: samples { $0.volume })
      let estimates = samples { $0.oneRM }
      if !estimates.isEmpty {
        TrendChart(title: "Estimeret 1RM", unit: "kg", points: estimates)
        Text("Estimat efter Epleys formel ud fra dit bedste sæt i hvert pas.").font(.footnote)
          .foregroundStyle(muted)
      } else {
        Text("Estimeret 1RM kræver et sæt med vægt over 0 kg.").font(.subheadline).foregroundStyle(
          muted)
      }
      Text("Tidligere resultater").font(.title2.bold())
      LazyVStack(spacing: 12) {
        ForEach(results.reversed()) { result in
          HStack(alignment: .top) {
            Text(result.date, format: .dateTime.day().month().year().hour().minute())
              .foregroundStyle(muted)
            Spacer()
            Text(result.sets.map { "\($0.kg.figure) kg × \($0.reps)" }.joined(separator: "\n"))
              .multilineTextAlignment(.trailing).bold()
          }.font(.subheadline).card()
        }
      }
    }
  }

  private func samples(_ extract: (ExerciseResult) -> Double?) -> [Sample] {
    results.compactMap { result in
      extract(result).map { Sample(date: result.date, value: $0) }
    }
  }
}

private struct Sample {
  let date: Date
  let value: Double
}

private struct TrendChart: View {
  let title: String
  let unit: String
  let points: [Sample]
  var monthly: Bool? = nil
  @State private var selected: Int?

  func dateLabel(_ index: Int) -> String {
    let date = points[index].date
    var style = Date.FormatStyle.dateTime.locale(Locale(identifier: "da_DK"))
    if monthly == true {
      style = style.month(.abbreviated).year()
    } else {
      style = style.day().month(.abbreviated).year()
    }
    if monthly == nil { style = style.hour().minute() }
    return (monthly == false ? "Ugen fra " : "") + date.formatted(style)
  }

  var body: some View {
    if !points.isEmpty {
      let index = min(max(selected ?? points.count - 1, 0), points.count - 1)
      VStack(alignment: .leading, spacing: 8) {
        if !title.isEmpty { Text(title).font(.headline) }
        HStack(alignment: .firstTextBaseline) {
          Text("\(points[index].value.figure) \(unit)").font(.title2.bold()).foregroundStyle(purple)
          Spacer()
          if monthly == nil, let delta = improvement(points.map(\.value)) {
            Text("\(delta > 0 ? "+" : "")\(delta.figure) % i perioden").font(.footnote.bold())
              .foregroundStyle(delta > 0 ? success : muted)
          }
        }
        Text(dateLabel(index)).font(.caption).foregroundStyle(muted)
        Chart(points.indices, id: \.self) { i in
          if monthly != nil {
            RectangleMark(
              xStart: .value("Start", Double(i) - 0.32),
              xEnd: .value("Slut", Double(i) + 0.32),
              yStart: .value(unit, 0.0), yEnd: .value(unit, points[i].value)
            )
            .cornerRadius(5).foregroundStyle(i == index ? purple : purple.opacity(0.22))
            .accessibilityLabel(dateLabel(i))
          } else {
            LineMark(x: .value("Pas", i), y: .value(unit, points[i].value)).foregroundStyle(purple)
            PointMark(x: .value("Pas", i), y: .value(unit, points[i].value))
              .symbolSize(i == index ? 95 : 25).foregroundStyle(purple)
              .accessibilityLabel(dateLabel(i))
          }
        }
        .chartXScale(domain: -0.5...(Double(points.count) - 0.5))
        .chartYScale(domain: 0...max(1, (points.map(\.value).max() ?? 0) * 1.12))
        .chartXAxis(.hidden)
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
        .chartOverlay { proxy in
          GeometryReader { geo in
            Rectangle().fill(.clear).contentShape(Rectangle())
              .onTapGesture { location in
                guard let frame = proxy.plotFrame,
                  let x: Double = proxy.value(atX: location.x - geo[frame].minX)
                else { return }
                selected = min(max(0, Int(x.rounded())), points.count - 1)
              }
          }
        }
        .frame(height: 128)
        .accessibilityIdentifier("Graf " + title)
        HStack {
          Text(points[0].date, format: .dateTime.day().month(.abbreviated))
          Spacer()
          if points.count > 1 {
            Text(points[points.count - 1].date, format: .dateTime.day().month(.abbreviated))
          }
        }.font(.caption).foregroundStyle(muted)
      }.card(title.isEmpty ? 0 : 16)
    }
  }
}

struct RecordList: View {
  let records: [PersonalBest]
  var body: some View {
    VStack(spacing: 12) {
      ForEach(records) { record in
        if record.id != records.first?.id { Divider() }
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 5) {
            Text(record.name).font(.headline)
            Text(label(record.kind)).font(.subheadline).foregroundStyle(muted)
            Text(record.date, format: .dateTime.day().month().year()).font(.caption)
              .foregroundStyle(muted)
          }
          Spacer()
          VStack(alignment: .trailing, spacing: 5) {
            let unit = unit(record.kind)
            Text("\(record.value.figure) \(unit)").font(.headline)
            if let old = record.previous {
              Text(
                "+\((record.value-old).figure) \(unit == "reps" && record.value-old == 1 ? "rep" : unit)"
              ).font(.subheadline.bold())
                .foregroundStyle(success)
            }
          }
        }
      }
    }.card()
  }
  private func label(_ kind: PersonalBest.Kind) -> String {
    switch kind {
    case .weight: return "Tungeste sæt"
    case .reps(let kg): return "Flest reps ved \(kg.figure) kg"
    case .volume: return "Største volumen i ét pas"
    }
  }
  private func unit(_ kind: PersonalBest.Kind) -> String {
    if case .reps = kind { return "reps" }
    return "kg"
  }
}
