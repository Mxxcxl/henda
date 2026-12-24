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
    /// Live und Coach liegen als Blatt über dem Reiter, auf dem man gerade ist.
    @State private var sheet: AppTab?
    @State private var tab: AppTab = .today

    var body: some View {
        TabView(selection: $tab) {
            Group {
                if model.isDeviceProfileActive { DashboardView() } else { ProfileHomeView() }
            }
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Heute", "Today"), systemImage: "house.fill") }
                .tag(AppTab.today)
            NavigationStack {
                Group {
                    if model.hasNights {
                        SleepDetailView()
                            .safeAreaInset(edge: .top) {
                                DayChips()
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Theme.bg)
                            }
                    } else {
                        GuestSleepStart()
                            .navigationTitle(model.loc("Schlaf", "Sleep"))
                            .navigationBarTitleDisplayMode(.inline)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { ProfileSwitcherButton() }
                }
            }
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Schlaf", "Sleep"), systemImage: "moon.fill") }
                .tag(AppTab.sleep)
            NavigationStack {
                NutritionView()
                    .toolbar { ToolbarItem(placement: .topBarLeading) { ProfileSwitcherButton() } }
            }
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Essen", "Food"), systemImage: "fork.knife") }
                .tag(AppTab.food)
            BodyView()
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Körper", "Body"), systemImage: "figure.stand") }
                .tag(AppTab.body)
            SettingsView()
                .id(model.activeProfileID)
                .tabItem { Label(model.loc("Mehr", "More"), systemImage: "ellipsis") }
                .tag(AppTab.more)
        }
        .toolbarBackground(Theme.bg, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .onAppear { follow(model.selectedTab) }
        .onChange(of: model.selectedTab) { _, wanted in follow(wanted) }
        .onChange(of: tab) { _, new in if model.selectedTab != new { model.selectedTab = new } }
        .sheet(item: $sheet, onDismiss: { model.selectedTab = tab }) { which in
            Group {
                if which == .live {
                    DeviceProfileGate { LiveView() }
                } else if model.isDeviceProfileActive {
                    CoachView()
                } else {
                    NavigationStack { AskAIView() }
                }
            }
            .environment(model)
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.bg)
        }
    }

    private func follow(_ wanted: AppTab) {
        if wanted.isSheet { sheet = wanted } else {
            sheet = nil
            tab = wanted
        }
    }
}
