import AgentKit
import AppKit
import DiffFeature
import GitKit
import ReviewFeature
import SwiftUI

@main
struct PilcrowApp: App {
    /// Shared by every window; git calls are independent, so one service is enough.
    private let git = GitService()
    /// Shared too: it finds the agent's executable once, and each run is its own process.
    private let agent = ClaudeCodeProvider()

    var body: some Scene {
        WindowGroup {
            ReviewWindow(git: git, agent: agent)
        }
        .defaultSize(width: 1440, height: 900)
    }
}

/// One window's model, built here so services are wired in one place.
private struct ReviewWindow: View {
    @State private var model: DiffScreenModel
    @State private var review: ReviewModel
    @AppStorage("lastRepositoryPath") private var lastRepositoryPath = ""

    init(git: any GitServicing & ChangeTracking & LineEditing, agent: any AgentProviding) {
        _model = State(initialValue: DiffScreenModel(git: git))
        _review = State(initialValue: ReviewModel(agent: agent, changes: git))
    }

    var body: some View {
        DiffScreen(model: model, review: review)
            .task {
                #if DEBUG
                // For checking both appearances without changing the system's: -PilcrowAppearance dark|light
                switch UserDefaults.standard.string(forKey: "PilcrowAppearance") {
                case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
                case "light": NSApp.appearance = NSAppearance(named: .aqua)
                default: break
                }
                #endif
                guard model.repository == nil, !lastRepositoryPath.isEmpty else { return }
                model.open(URL(fileURLWithPath: lastRepositoryPath, isDirectory: true))
            }
            .onChange(of: model.repository) { _, repository in
                if let repository { lastRepositoryPath = repository.rootURL.path }
            }
    }
}
