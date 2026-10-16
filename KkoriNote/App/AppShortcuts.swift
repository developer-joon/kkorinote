import AppIntents

/// Siri·단축어 문구 (FR-HOM-05).
struct KkoriShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogEntryIntent(),
            phrases: [
                "\(.applicationName)에 기록해 줘",
                "\(.applicationName)에 \(\.$kind) 기록",
                "Log \(\.$kind) in \(.applicationName)",
            ],
            shortTitle: "빠른 기록",
            systemImageName: "pawprint.fill")
        AppShortcut(
            intent: CompleteNextDoseIntent(),
            phrases: [
                "\(.applicationName) 다음 투약 완료",
                "Mark next dose given in \(.applicationName)",
            ],
            shortTitle: "다음 투약 완료",
            systemImageName: "pills.fill")
        AppShortcut(
            intent: OpenTodayIntent(),
            phrases: [
                "\(.applicationName) 오늘 할 일",
                "Show today in \(.applicationName)",
            ],
            shortTitle: "오늘 할 일",
            systemImageName: "checklist")
    }
}

/// 앱을 열어 홈(오늘 할 일)을 보여준다.
struct OpenTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "오늘 할 일 보기"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult { .result() }
}
