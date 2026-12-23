import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if model.onboarded {
                MainTabs()
            } else {
                OnboardingView()
            }
        }
        .overlay {
            ConfettiView(trigger: model.celebration)
                .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .tint(Theme.teal)
        .alert(model.openFileFeedback?.ok == false ? model.loc("Datei nicht eingelesen", "File not imported") : model.loc("Datei eingelesen", "File imported"),
               isPresented: Binding(get: { model.openFileFeedback != nil }, set: { if !$0 { model.openFileFeedback = nil } })) {
            Button("OK") { model.openFileFeedback = nil }
        } message: {
            Text(model.openFileFeedback?.message ?? "")
        }
        .sheet(isPresented: Binding(
            get: { model.isDeviceProfileActive && model.journalPromptDay != nil },
            set: { if !$0 { model.journalPromptDay = nil } }
        )) {
            if let dayKey = model.journalPromptDay {
                JournalPromptSheet(dayKey: dayKey)
            }
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.selectedTab) {
            Group {
                if model.isDeviceProfileActive { DashboardView() }
                else { ProfileHomeView() }
            }
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Heute", "Today"), systemImage: "gauge.with.needle") }
                .tag(AppTab.today)
            DeviceProfileGate { LiveView() }
                .id(model.activeProfileID)
                .tabItem { Label("Live", systemImage: "heart.circle.fill") }
                .tag(AppTab.live)
            DeviceProfileGate {
                NavigationStack {
                    SleepDetailView()
                        .safeAreaInset(edge: .top) {
                            DayChips()
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Theme.bg)
                        }
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) { ProfileSwitcherButton() }
                        }
                }
            }
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Schlaf", "Sleep"), systemImage: "moon.fill") }
                .tag(AppTab.sleep)
            BodyView()
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Körper", "Body"), systemImage: "figure.stand") }
                .tag(AppTab.body)
            Group {
                if model.isDeviceProfileActive {
                    CoachView()
                } else {
                    NavigationStack {
                        AskAIView()
                            .toolbar { ToolbarItem(placement: .topBarLeading) { ProfileSwitcherButton() } }
                    }
                }
            }
                .id(model.activeProfileID)
                .tabItem { Label("Coach", systemImage: "bubble.left.and.text.bubble.right.fill") }
                .tag(AppTab.coach)
            SettingsView()
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Mehr", "More"), systemImage: "gearshape.fill") }
                .tag(AppTab.more)
        }
        .toolbarBackground(Theme.bg, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}
