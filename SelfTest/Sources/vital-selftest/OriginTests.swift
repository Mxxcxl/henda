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
