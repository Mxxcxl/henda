import Foundation
import VitalCore

/// Herkunft als Karte (nur erfundene Daten).
func runOriginTests() {
    section("0.5.3 Herkunft")
    let json = #"""
    {"format":"henda-profil","version":1,"profile":{"id":"origin-test","name":"Testperson O"},"herkunft":{
      "headline":"Beispiel",
      "regions":[{"name":"Klein","percent":5,"lon":-3,"lat":48,"width":3,"height":2},{"name":"Portugal","percent":70,"lon":-8,"lat":39.6,"width":4,"height":6,"turn":10},{"name":"kaputt","percent":120,"lon":0,"lat":0,"width":3,"height":3}],
      "countries":[{"code":"pt","level":4,"note":"Test"},{"code":"ES","level":3},{"code":"ES","level":1},{"code":"ZZ","level":4},{"code":"FR","level":9},{"code":7}],
      "parents":[{"name":"Elternteil 1","regions":[{"name":"Portugal","percent":48},{"name":"unbekannt","percent":2}]},{"name":"Elternteil 2","side":"mother","regions":[{"name":"Klein","percent":0.4},{"name":"Portugal","percent":22},{"name":"Klein"}]},{"name":"Elternteil 3","regions":[{"name":"Klein","percent":1}]}],
      "lines":[{"side":"mother","group":"X1","countries":[{"code":"IT","level":2}]},{"side":"onkel","group":"Y"}],
      "facts":[{"from":"father","title":"Beispiel","sure":"high"},{"from":"quatsch","title":"Zwei","sure":"x"},{"title":""}]}}
    """#
    guard let bundle = try? ProfileBundle.decode(Data(json.utf8)), let origin = bundle.herkunft else {
        check(false, "Profil-Datei mit Herkunft lesbar")
        return
    }
    check(origin.countries.map(\.code) == ["PT", "ES"] && origin.countries.map(\.level) == [4, 3], "Unbekannte Länder und falsche Stufen fallen weg")
    check(origin.regions.map(\.name) == ["Portugal", "Klein"], "Regionen geprüft und nach Anteil sortiert")
    check(origin.lines.map(\.side) == [.mother] && origin.facts.map(\.from) == [.father, .both] && origin.facts.map(\.sure) == [.high, .low], "Linien und Merkmale tolerant gelesen")

    check(origin.parents.map(\.name) == ["Elternteil 1", "Elternteil 2"] && origin.parents.map(\.side) == [nil, .mother], "Höchstens zwei Elternteile, Seite darf offen sein")
    check(origin.shown(for: "Elternteil 2").map(\.index) == [0, 1] && origin.shown(for: "Elternteil 2").map(\.region.percent) == [22, 0.4], "Anteile je Elternteil bei gleicher Farbnummer")
    check(origin.shown(for: "Elternteil 1").map(\.id) == ["Portugal"] && origin.shown(for: nil).count == 2, "Unbekannte Regionen fallen weg, ohne Elternteil bleibt alles")

    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("henda-origin-\(UUID().uuidString)")
    let store = ProfileStore(directory: dir)
    let summary = store.importBundle(bundle)
    check(summary.originImported && summary.text.contains("Herkunft"), "Import meldet die Herkunft")
    let reloaded = ProfileStore(directory: dir)
    if let person = reloaded.profiles.first(where: { $0.id == "origin-test" }) {
        let body = reloaded.bodyStore(for: person)
        check(body.file.herkunft == origin, "Herkunft bleibt nach Neustart gespeichert")
        let exported = ProfileBundle(profile: person, labs: [], herkunft: body.file.herkunft).encoded()
        check((try? ProfileBundle.decode(exported))?.herkunft == origin, "Export und Import verlustfrei")
        _ = reloaded.importBundle(ProfileBundle(profile: person, labs: []))
        check(body.file.herkunft == origin, "Datei ohne Herkunft löscht die vorhandene nicht")
        body.setOrigin(nil)
        check(body.file.herkunft == nil, "Herkunft entfernen")
    } else {
        check(false, "Profil mit Herkunft vorhanden")
    }
    try? FileManager.default.removeItem(at: dir)

    check(WorldMap.shapes.count > 170, "Weltkarte vollständig (\(WorldMap.shapes.count) Länder)")
    for (code, lon, lat) in [("PT", -8.0, 39.5), ("EG", 31.2, 30.0), ("JP", 138.5, 36.2), ("BR", -47.9, -15.8)] {
        check(WorldMap.shapes[code]?.box.contains(WorldMap.project(lon: lon, lat: lat)) == true, "Projektion trifft \(code)")
    }
    let window = WorldMap.window(for: origin.countries)
    check(["PT", "ES"].allSatisfy { WorldMap.shapes[$0].map { window.contains($0.center) } ?? false }, "Ausschnitt enthält die Länder")
    check(WorldMap.window(for: origin.regions).contains(WorldMap.project(lon: -8, lat: 39.6)), "Ausschnitt enthält die Regionen")
}

/// DNA-Übersicht aus der Profil-Datei (nur erfundene Daten).
func runGeneReportTests() {
    section("0.5.4 DNA-Übersicht")
    let json = #"""
    {"format":"henda-profil","version":1,"profile":{"id":"report-test","name":"Testperson R"},"genbericht":{"headline":"Beispiel","sections":[
      {"title":"Eins","items":[{"title":"A","status":"high"},{"title":"B","status":"quatsch"},{"text":"ohne Titel"}],"compare":[{"label":"x","count":3,"of":100},{"label":"kaputt","count":5,"of":0},{"label":"zu viel","count":200,"of":100}],"scale":[{"name":"S","value":1.5},{"name":"kaputt","value":"x"}]},
      {"title":"Leer"},{"items":[]}]}}
    """#
    guard let bundle = try? ProfileBundle.decode(Data(json.utf8)), let report = bundle.genbericht else {
        check(false, "Profil-Datei mit DNA-Übersicht lesbar")
        return
    }
    check(report.sections.map(\.title) == ["Eins"], "Leere und kaputte Abschnitte fallen weg")
    check(report.sections.first?.items.map(\.status) == [.high, nil] && report.sections.first?.compare.count == 1 && report.sections.first?.scale.count == 1, "Einträge tolerant gelesen")
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("henda-report-\(UUID().uuidString)")
    let summary = ProfileStore(directory: dir).importBundle(bundle)
    check(summary.geneReportImported && summary.text.contains("DNA-Übersicht"), "Import meldet die DNA-Übersicht")
    let reloaded = ProfileStore(directory: dir)
    if let person = reloaded.profiles.first(where: { $0.id == "report-test" }) {
        let body = reloaded.bodyStore(for: person)
        check(body.file.genbericht == report, "DNA-Übersicht bleibt nach Neustart gespeichert")
        let exported = ProfileBundle(profile: person, labs: [], genbericht: body.file.genbericht).encoded()
        check((try? ProfileBundle.decode(exported))?.genbericht == report, "Export und Import verlustfrei")
        body.setGeneReport(nil)
        check(body.file.genbericht == nil, "DNA-Übersicht entfernen")
    } else {
        check(false, "Profil mit DNA-Übersicht vorhanden")
    }
    try? FileManager.default.removeItem(at: dir)
}
