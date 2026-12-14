import SwiftUI

@main
struct DriftScheduleApp: App {
    @StateObject private var viewModel = ScheduleViewModel()

    var body: some Scene {
        WindowGroup {
            RootTabView(viewModel: viewModel)
                .preferredColorScheme(viewModel.appearanceMode.colorScheme)
        }
    }
}
