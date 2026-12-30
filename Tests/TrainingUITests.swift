import XCTest

final class TrainingUITests: XCTestCase {
  let app = XCUIApplication()

  override func setUpWithError() throws {
    #if !targetEnvironment(simulator)
      throw XCTSkip("Brug en iPhone-simulator til isolerede testdata")
    #endif
    continueAfterFailure = false
    if name.contains("testDuoPair") {
      guard let role = ProcessInfo.processInfo.environment["DUO_ROLE"] else {
        throw XCTSkip("Kør parret med Tests/DuoServer.mjs og to simulatorer")
      }
      app.launchEnvironment["DUO_TEST_USER"] =
        role == "host"
        ? "10000000-0000-4000-8000-000000000001" : "20000000-0000-4000-8000-000000000002"
    }
    app.launchEnvironment["TRAINING_UI_TEST"] = UUID().uuidString
    app.launch()
  }

  private func tap(_ text: String) {
    let button = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    XCTAssertTrue(button.exists || button.waitForExistence(timeout: 8), text)
    button.tap()
  }

  private func capture(_ name: String) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
    let image = XCTAttachment(screenshot: app.screenshot())
    image.name = name
    image.lifetime = .keepAlways
    add(image)
  }

  func testDuoPair() {
    let host = ProcessInfo.processInfo.environment["DUO_ROLE"] == "host"
    func waitButton(_ label: String) {
      XCTAssertTrue(app.buttons[label].waitForExistence(timeout: 70), label)
    }
    if host {
      tap("Overkrop")
      tap("Træn sammen")
      waitButton("Invitér Bo")
      tap("Invitér Bo")
    } else {
      tap("Duo")
      waitButton("Acceptér invitation")
      tap("Acceptér invitation")
    }
    waitButton("Registrér sæt 1")
    if !host { tap("Flere Kg") }
    tap("Registrér sæt 1")
    if host {
      waitButton("Registrér sæt 2")
      capture("Duo – tur")
      app.buttons["Duo"].tap()
      tap("Spring øvelse over")
      waitButton("Registrér sæt 1")
      XCTAssertTrue(app.staticTexts["Skulderpres"].exists)
      app.buttons["Duo"].tap()
      tap("Afslut for begge")
      tap("Gem og afslut")
    } else {
      XCTAssertTrue(app.staticTexts["Du holder pause"].waitForExistence(timeout: 12))
      app.terminate()
      app.launch()
      tap("Genoptag")
      waitButton("Registrér sæt 2")
      XCTAssertTrue(app.staticTexts["Du holder pause"].exists)
      app.buttons["Duo"].tap()
      tap("Spring øvelse over")
    }
    XCTAssertTrue(app.staticTexts["Træning afsluttet"].waitForExistence(timeout: 70))
    XCTAssertTrue(app.staticTexts["964 kg"].waitForExistence(timeout: 4))
    capture("Duo – resultat")
    tap("Til træning")
    tap("Historik")
    tap("Overkrop")
    XCTAssertTrue(app.staticTexts[host ? "60 kg × 8" : "60,5 kg × 8"].waitForExistence(timeout: 6))
  }

  func testDuoPairLeave() {
    let host = ProcessInfo.processInfo.environment["DUO_ROLE"] == "host"
    if host {
      tap("Overkrop")
      tap("Træn sammen")
      tap("Invitér Bo")
      XCTAssertTrue(app.buttons["Registrér sæt 1"].waitForExistence(timeout: 35))
      tap("Registrér sæt 1")
      XCTAssertTrue(app.buttons["Fortsæt alene"].waitForExistence(timeout: 35))
      tap("Fortsæt alene")
      XCTAssertTrue(app.buttons["Registrér sæt 2"].waitForExistence(timeout: 6))
      tap("Registrér sæt 2")
    } else {
      tap("Duo")
      XCTAssertTrue(app.buttons["Acceptér invitation"].waitForExistence(timeout: 35))
      tap("Acceptér invitation")
      XCTAssertTrue(app.buttons["Registrér sæt 1"].waitForExistence(timeout: 35))
      app.buttons["Duo"].tap()
      tap("Fortsæt alene")
      XCTAssertTrue(app.alerts.buttons["Fortsæt alene"].waitForExistence(timeout: 5))
      app.alerts.buttons["Fortsæt alene"].tap()
      tap("Registrér sæt 1")
    }
    tap("Oversigt")
    tap("Afslut træning")
    tap("Gem og afslut")
    XCTAssertTrue(app.staticTexts[host ? "960 kg" : "480 kg"].waitForExistence(timeout: 6))
  }

  func testInterrupted() {
    capture("Forside")
    tap("Overkrop")
    capture("Program")
    tap("Træn alene")
    tap("Flere Kg")
    tap("Flere Reps")
    tap("Registrér sæt 1")
    capture("Aktivt pas")
    tap("+30")
    tap("Spring sæt over")
    tap("Registrér sæt 3")
    XCTAssertTrue(app.staticTexts["Skulderpres"].waitForExistence(timeout: 4))
    tap("Oversigt")
    capture("Oversigt")
    tap("Bænkpres")
    app.terminate()
    app.launch()
    tap("Genoptag")
    tap("Spring over")
    tap("Oversigt")
    tap("Afslut træning")
    tap("Gem og afslut")
    XCTAssertTrue(app.staticTexts["Træning afsluttet"].waitForExistence(timeout: 4))
    capture("Resultat")
    tap("Til træning")
    tap("Historik")
    tap("Overkrop")
    XCTAssertTrue(app.staticTexts["Sprunget over"].waitForExistence(timeout: 4))
  }

  func testProgramEditing() {
    tap("Overkrop")
    tap("Rediger program")
    let remove = app.buttons.matching(NSPredicate(format: "label == %@", "Fjern fra program"))
      .firstMatch
    XCTAssertTrue(remove.waitForExistence(timeout: 5))
    remove.tap()
    tap("Gem ændringer")
    XCTAssertTrue(app.staticTexts["Overkrop"].waitForExistence(timeout: 4))
    app.terminate()
    app.launch()
    tap("4 øvelser")
    XCTAssertTrue(app.buttons["Start træning"].waitForExistence(timeout: 5))
    XCTAssertFalse(
      app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Bænkpres")).firstMatch.exists)
    app.terminate()
    app.launch()
    XCTAssertTrue(app.buttons["Øvelser"].waitForExistence(timeout: 5))
    app.buttons["Øvelser"].tap()
    tap("Bænkpres")
    capture("Øvelse")
  }

  func testDeleteWorkout() {
    tap("Overkrop")
    tap("Træn alene")
    tap("Registrér sæt 1")
    tap("Oversigt")
    tap("Afslut træning")
    tap("Gem og afslut")
    tap("Til træning")
    XCTAssertTrue(app.staticTexts["1 træningspas"].waitForExistence(timeout: 5))
    tap("Historik")
    let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Overkrop")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    for action in ["Annuller", "Slet"] {
      row.swipeLeft()
      tap("Slet")
      let button = app.alerts.buttons[action]
      XCTAssertTrue(button.waitForExistence(timeout: 5))
      button.tap()
    }
    XCTAssertTrue(app.staticTexts["Ingen træningspas endnu"].waitForExistence(timeout: 5))
    app.buttons["Træning"].tap()
    XCTAssertTrue(app.staticTexts["0 træningspas"].waitForExistence(timeout: 5))
    app.terminate()
    app.launch()
    tap("Historik")
    XCTAssertTrue(app.staticTexts["Ingen træningspas endnu"].waitForExistence(timeout: 5))
    app.buttons["Øvelser"].tap()
    tap("Bænkpres")
    XCTAssertTrue(
      app.staticTexts["Registrér et sæt og afslut træningen for at se din udvikling."]
        .waitForExistence(timeout: 5))
  }

  func testStatistics() {
    tap("Statistik")
    XCTAssertTrue(app.staticTexts["Ingen træning i perioden"].waitForExistence(timeout: 5))
    app.buttons["Træning"].tap()
    for n in 0...1 {
      tap("Overkrop")
      tap("Træn alene")
      if n == 1 { tap("Flere Reps") }
      tap("Registrér sæt 1")
      tap("Oversigt")
      tap("Afslut træning")
      tap("Gem og afslut")
      XCTAssertTrue(app.staticTexts["Træning afsluttet"].waitForExistence(timeout: 5))
      if n == 1 {
        XCTAssertTrue(app.staticTexts["Nye rekorder · 2"].waitForExistence(timeout: 5))
        capture("Opsummering")
      }
      tap("Til træning")
    }
    tap("Statistik")
    capture("Statistik")
    XCTAssertTrue(app.staticTexts["1.020 kg"].waitForExistence(timeout: 5))
    let chart = app.descendants(matching: .any)["Graf Volumen pr. uge"].firstMatch
    XCTAssertTrue(chart.waitForExistence(timeout: 4))
    chart.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
    XCTAssertTrue(app.staticTexts["0 kg"].waitForExistence(timeout: 4))
    chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
    XCTAssertFalse(app.staticTexts["0 kg"].exists)
    app.buttons["Periode"].tap()
    tap("7 dage")
    app.segmentedControls.buttons["Øvelser"].tap()
    capture("Progression")
    XCTAssertTrue(app.staticTexts["Maksimal vægt"].waitForExistence(timeout: 5))
    app.segmentedControls.buttons["Rekorder"].tap()
    capture("Rekorder")
    XCTAssertTrue(app.staticTexts["Nye rekorder · 2"].waitForExistence(timeout: 5))
  }

  func testFullWorkout() {
    tap("Overkrop")
    tap("Træn alene")
    for _ in 0..<5 {
      for n in 1...3 { tap("Registrér sæt \(n)") }
    }
    tap("Afslut træning")
    tap("Gem og afslut")
    XCTAssertTrue(app.staticTexts["15"].waitForExistence(timeout: 5))
  }
}
