import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Coach mit Apples On-Device-Sprachmodell (Apple Intelligence, iOS 26+).
/// Läuft komplett auf dem iPhone – keine Daten verlassen das Gerät, kein
/// Schlüssel nötig. Das Modell ist klein (Kontext ca. 4 000 Token), daher
/// kompakter System-Prompt und nur die letzten Nachrichten.
enum AppleCoach {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Grund, warum das Modell nicht verfügbar ist (für die Einstellungen).
    static func unavailableReason(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return de ? "Verfügbar" : "Available"
            case .unavailable(.deviceNotEligible):
                return de ? "Dieses iPhone unterstützt Apple Intelligence nicht." : "This iPhone does not support Apple Intelligence."
            case .unavailable(.appleIntelligenceNotEnabled):
                return de ? "Apple Intelligence ist in den Einstellungen ausgeschaltet." : "Apple Intelligence is turned off in Settings."
            case .unavailable(.modelNotReady):
                return de ? "Das Modell wird noch geladen – später erneut versuchen." : "The model is still downloading – try again later."
            case .unavailable:
                return de ? "Nicht verfügbar." : "Not available."
            }
        }
        #endif
        return de ? "Benötigt iOS 26 und ein iPhone mit Apple Intelligence." : "Requires iOS 26 and an iPhone with Apple Intelligence."
    }

    static func respond(system: String, messages: [CoachMessage]) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session = LanguageModelSession(instructions: system)
            let response = try await session.respond(to: transcript(messages))
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw CoachError.emptyResponse }
            return text
        }
        #endif
        throw CoachError.unavailable("Apple Intelligence ist auf diesem Gerät nicht verfügbar.")
    }

    /// Die letzten Nachrichten als Text (die Sitzung wird nicht gespeichert).
    private static func transcript(_ messages: [CoachMessage]) -> String {
        let recent = messages.suffix(6)
        guard recent.count > 1 else { return recent.last?.text ?? "" }
        var lines: [String] = ["Bisheriger Verlauf:"]
        for message in recent.dropLast() {
            let who = message.role == .user ? "Nutzer" : "Coach"
            lines.append("\(who): \(message.text.prefix(600))")
        }
        lines.append("")
        lines.append("Aktuelle Frage: \(recent.last?.text ?? "")")
        return lines.joined(separator: "\n")
    }
}
