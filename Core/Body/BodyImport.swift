import Foundation

/// Erkennt, was der Nutzer im Körper-Tab ausgewählt hat: Sicherung der Web-App,
/// DNA-Rohdaten (Text oder ZIP) – oder nichts davon.
public enum BodyImportOutcome: Sendable {
    case backup(WebBackupContent)
    case dna(DNAImport)
    /// Henda-Profil-Datei (eine Person mit Laborverlauf).
    case profile(ProfileBundle)
    /// Laborwerte als CSV (Spalten datum, name/key, wert …).
    case labs(LabCSVResult)
    case failure(String)
}

public enum BodyImport {
    public static func parse(_ data: Data, now: Date = Date()) -> BodyImportOutcome {
        guard !data.isEmpty else { return .failure("Die Datei ist leer.") }
        if ZipReader.isZip(data) {
            guard let entry = ZipReader.largestTextFile(data) else {
                return .failure("In der ZIP-Datei steht keine lesbare Text- oder CSV-Datei (oder sie ist verschlüsselt).")
            }
            guard let dna = DNAPanel.parse(entry.data, now: now) else {
                return .failure("„\(entry.name)“ enthält keine bekannten Gen-Varianten.")
            }
            return .dna(dna)
        }
        let firstByte = data.first { !($0 == 32 || $0 == 9 || $0 == 10 || $0 == 13 || $0 == 0xEF || $0 == 0xBB || $0 == 0xBF) }
        if firstByte == UInt8(ascii: "{"), ProfileBundle.looksLikeBundle(data) {
            do {
                return .profile(try ProfileBundle.decode(data))
            } catch {
                return .failure(error.localizedDescription)
            }
        }
        if firstByte == UInt8(ascii: "{") {
            do {
                return .backup(try WebBackup.parse(data))
            } catch {
                return .failure(error.localizedDescription)
            }
        }
        if looksLikeLabCSV(data) {
            do {
                let result = try LabCSV.parse(data)
                if result.entries.isEmpty {
                    return .failure("In der CSV steht kein lesbarer Laborwert (\(result.skipped.count) Zeilen übersprungen).")
                }
                return .labs(result)
            } catch {
                return .failure(error.localizedDescription)
            }
        }
        if let dna = DNAPanel.parse(data, now: now) {
            return .dna(dna)
        }
        return .failure("Weder eine Henda-Sicherung, Profil-Datei, Labor-CSV noch DNA-Rohdaten (23andMe, AncestryDNA, MyHeritage) erkannt.")
    }

    /// Erste Zeile enthält „datum“ und „wert“ (oder date/value) → Labor-CSV.
    public static func looksLikeLabCSV(_ data: Data) -> Bool {
        let head = String(decoding: data.prefix(1000), as: UTF8.self)
        guard let first = head.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }).first else { return false }
        let line = first.lowercased()
        return (line.contains("datum") || line.contains("date")) && (line.contains("wert") || line.contains("value") || line.contains("ergebnis"))
    }
}
