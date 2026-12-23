import SwiftUI
import UserNotifications

@main
struct VitalCockpitApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Live-Hinweise (hoher Puls, Stress) auch zeigen, wenn die App offen ist.
        UNUserNotificationCenter.current().delegate = ForegroundNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onOpenURL { url in
                    if url.isFileURL {
                        // Datei aus Dateien/AirDrop/Mail („Öffnen in Henda“) direkt einlesen.
                        Task { await model.openSharedFile(url) }
                    } else {
                        model.handleDeepLink(url)
                    }
                }
                .task {
                    model.prepareScreenshotDemoIfRequested()
                    await model.importDeliveredFiles()
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background:
                        model.profileStore.flushPendingSaves()
                        model.persistLiveData()
                        model.scheduleBackgroundRefresh()
                    case .active:
                        model.live.activateIfDeviceSaved()
                        model.maybeShowJournalPrompt()
                        model.syncAppleHealthIfStale()
                    default:
                        break
                    }
                }
        }
        .backgroundTask(.appRefresh(AppModel.refreshTaskID)) {
            await model.performBackgroundRefresh()
        }
    }
}

/// Zeigt lokale Benachrichtigungen auch im Vordergrund als Banner.
final class ForegroundNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ForegroundNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
