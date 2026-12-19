import DiffFeature
import GitKit
import SwiftUI

@main
struct LoupeApp: App {
    /// Shared by every window; git calls are independent, so one service is enough.
    private let git = GitService()

    var body: some Scene {
        WindowGroup {
            ReviewWindow(git: git)
        }
        .defaultSize(width: 1280, height: 800)
    }
}

/// One window's model, built here so services are wired in one place.
private struct ReviewWindow: View {
    @State private var model: DiffScreenModel
    @AppStorage("lastRepositoryPath") private var lastRepositoryPath = ""

    init(git: any GitServicing) {
        _model = State(initialValue: DiffScreenModel(git: git))
    }

    var body: some View {
        DiffScreen(model: model)
            .task {
                guard model.repository == nil, !lastRepositoryPath.isEmpty else { return }
                model.open(URL(fileURLWithPath: lastRepositoryPath, isDirectory: true))
            }
            .onChange(of: model.repository) { _, repository in
                if let repository { lastRepositoryPath = repository.rootURL.path }
            }
    }
}
