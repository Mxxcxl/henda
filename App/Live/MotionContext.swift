import Foundation
import CoreMotion
import Observation

/// Bewegungs-Kontext vom iPhone (Gehen, Laufen, Radfahren). Damit zählt ein
/// höherer Puls beim Gehen nicht als Stress. Funktioniert nur, wenn du das
/// iPhone bei dir trägst – liegt es auf dem Tisch, meldet es „stillstehend“.
@MainActor
@Observable
final class MotionContext {
    enum Activity: String {
        case unknown, stationary, walking, running, cycling, automotive

        func label(_ lang: PulseLanguage) -> String {
            let de = lang == .de
            switch self {
            case .unknown: return de ? "unbekannt" : "unknown"
            case .stationary: return de ? "still" : "still"
            case .walking: return de ? "gehen" : "walking"
            case .running: return de ? "laufen" : "running"
            case .cycling: return de ? "Rad fahren" : "cycling"
            case .automotive: return de ? "im Fahrzeug" : "in a vehicle"
            }
        }

        var symbol: String {
            switch self {
            case .unknown: return "questionmark.circle"
            case .stationary: return "figure.stand"
            case .walking: return "figure.walk"
            case .running: return "figure.run"
            case .cycling: return "figure.outdoor.cycle"
            case .automotive: return "car.fill"
            }
        }
    }

    private(set) var activity: Activity = .unknown
    private(set) var running = false
    private let manager = CMMotionActivityManager()

    static var isAvailable: Bool {
        CMMotionActivityManager.isActivityAvailable()
    }

    var isDenied: Bool {
        let status = CMMotionActivityManager.authorizationStatus()
        return status == .denied || status == .restricted
    }

    /// Körperliche Bewegung (Autofahren zählt nicht – Stress am Steuer ist echter Stress).
    var isMoving: Bool {
        activity == .walking || activity == .running || activity == .cycling
    }

    func start() {
        guard Self.isAvailable, !running else { return }
        running = true
        manager.startActivityUpdates(to: .main) { [weak self] motion in
            guard let motion else { return }
            let activity: Activity
            if motion.running { activity = .running }
            else if motion.cycling { activity = .cycling }
            else if motion.walking { activity = .walking }
            else if motion.automotive { activity = .automotive }
            else if motion.stationary { activity = .stationary }
            else { activity = .unknown }
            MainActor.assumeIsolated {
                self?.activity = activity
            }
        }
    }

    func stop() {
        guard running else { return }
        manager.stopActivityUpdates()
        running = false
        activity = .unknown
    }
}
