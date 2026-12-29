import Foundation

@main struct StatisticsTests {
  static func main() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
    let now = cal.date(from: DateComponents(year: 2026, month: 4, day: 1, hour: 15))!
    let bank = Library.initial()
    let plan = bank.programs[0]
    func session(_ days: Int, _ kg: Double, _ reps: Int) -> Workout {
      let date = cal.date(byAdding: .day, value: -days, to: now)!
      var w = Workout(plan, library: bank, history: [], now: date)
      w.movements[0].sets[0].value = Performance(kg: kg, reps: reps)
      w.mark(.done, pause: 180, now: date)
      w.mark(.skipped, pause: 180)
      w.end = date + 600
      return w
    }
    let old = session(7, 50, 8)
    var first = session(6, 50, 9)
    first.movements[1].sets[0] = Attempt(value: Performance(kg: 0, reps: 12), status: .done)
    let latest = session(0, 60, 10)
    var open = latest
    open.id = UUID()
    open.end = nil
    var empty = session(1, 10, 1)
    empty.movements[0].sets[0].status = .pending
    let history = [latest, first, old, open, empty, latest]
    let stats = TrainingStats(history, library: bank, period: .week, now: now, calendar: cal)
    assert(stats.sessions.count == 2 && stats.volume == 1050 && stats.reps == 31)
    assert(stats.sets == 3 && stats.average == 600 && first.exerciseCount == 2)
    assert(stats.muscles == ["Bryst": 2, "Skuldre": 1])
    assert(stats.buckets.reduce(0) { $0 + $1.volume } == stats.volume)
    assert(stats.buckets.reduce(0) { $0 + $1.count } == 2)
    assert(stats.records.count == 4)
    assert(stats.records.contains { $0.kind == .reps(50) && $0.previous == 8 && $0.value == 9 })
    assert(stats.records.filter { $0.workout == latest.id }.count == 2)
    let series = stats.results(for: plan.rows[0].exercise)
    assert(series.map(\.maxWeight) == [50, 60])
    assert(series.last!.oneRM == 80)
    assert(series.first!.reps(at: 50) == 9 && series.last!.reps(at: 50) == nil)
    assert(stats.results(for: plan.rows[1].exercise).first!.oneRM == nil)
    assert(improvement([50, 60]) == 20 && improvement([0, 5]) == nil && improvement([10]) == nil)
    assert(session(0, 100, 45).capybaras == 90)
    for (period, days) in [(StatsPeriod.week, 7), (.month, 30), (.quarter, 90), (.year, 365)] {
      let boundary = period.start(now, calendar: cal)!
      assert(
        cal.dateComponents([.day], from: boundary, to: cal.startOfDay(for: now)).day == days - 1)
      let sample = TrainingStats(
        [session(days, 20, 5), session(days - 1, 20, 5)], library: bank, period: period, now: now,
        calendar: cal)
      assert(sample.sessions.count == 1 && sample.records.isEmpty)
    }
    let all = TrainingStats(history, library: bank, period: .all, now: now, calendar: cal)
    assert(all.sessions.count == 3)
    var multi = session(1, 50, 10)
    multi.movements[0].sets[1] = Attempt(value: Performance(kg: 50, reps: 12), status: .done)
    multi.movements[0].sets[2] = Attempt(value: Performance(kg: 50, reps: 11), status: .done)
    let repeated = TrainingStats(
      [multi, old], library: bank, period: .year, now: now, calendar: cal)
    assert(repeated.monthly && repeated.volume == 2050)
    assert(
      repeated.records.count == 2
        && repeated.records.contains { $0.kind == .reps(50) && $0.value == 12 })
    assert(
      repeated.records.contains { $0.kind == .volume && $0.value == 1650 && $0.previous == 400 })
    let deleted = TrainingStats([multi], library: bank, period: .year, now: now, calendar: cal)
    assert(deleted.records.isEmpty && deleted.bests.count == 3)
    let zero = TrainingStats([empty, open], library: bank, period: .all, now: now, calendar: cal)
    assert(zero.average == 0 && zero.sessions.isEmpty && zero.records.isEmpty)
    print("OK – perioder, tidszoner, volumen, frekvens, rekorder, progression og opsummering")
  }
}
