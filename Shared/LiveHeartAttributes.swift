import ActivityKit
import Foundation

/// Daten der Live-Aktivität (Sperrbildschirm + Dynamic Island).
/// Wird von App und Widget-Erweiterung gemeinsam kompiliert.
struct LiveHeartAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var bpm: Int
        /// Zone 0–5, −1 = Ruhe.
        var zone: Int
        var zoneLabel: String
        /// Stress 0–3; nil bei Bewegung oder zu wenig Daten.
        var stress: Double?
        var kcal: Int
        var strain: Double
        var updatedAt: Date
        /// false = Verbindung zum Sensor verloren.
        var connected: Bool
    }

    var title: String
    var startedAt: Date
    /// "de" oder "en".
    var language: String
}
