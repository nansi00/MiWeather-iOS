import SwiftUI

@main
struct MiWeatherApp: App {
    @StateObject private var viewModel = WeatherViewModel()

    var body: some Scene {
        WindowGroup {
            MainWeatherView(viewModel: viewModel)
                .preferredColorScheme(.dark)
        }
    }
}
