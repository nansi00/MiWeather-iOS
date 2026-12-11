import SwiftUI

struct MainWeatherView: View {
    @ObservedObject var viewModel: WeatherViewModel

    @State private var showCityManager = false
    @State private var showRadarSheet = false
    @State private var alertSheetItems: [XiaomiAlert]?

    private var activeCondition: WeatherConditionInfo {
        viewModel.currentDashboard?.condition ?? WeatherConditionInfo.from(code: 1)
    }

    private var activeIsNight: Bool {
        viewModel.currentDashboard?.isNight ?? false
    }

    var body: some View {
        ZStack {
            WeatherBackgroundView(condition: activeCondition, isNight: activeIsNight)

            VStack(spacing: 0) {
                topBar

                TabView(selection: $viewModel.selectedCityID) {
                    ForEach(viewModel.cities) { city in
                        CityWeatherPage(
                            city: city,
                            board: viewModel.dashboards[city.id],
                            isLoading: viewModel.loadingCityIDs.contains(city.id),
                            errorMessage: viewModel.errorMessages[city.id],
                            onRefresh: { await viewModel.refreshCity(city) },
                            onTapRadar: { showRadarSheet = true },
                            onTapAlerts: { alerts in alertSheetItems = alerts }
                        )
                        .tag(city.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: viewModel.cities.count > 1 ? .automatic : .never))
            }
        }
        .task {
            await viewModel.bootstrapIfNeeded()
        }
        .onChange(of: viewModel.selectedCityID) { _, newID in
            Task { await viewModel.ensureLoaded(cityID: newID) }
        }
        .sheet(isPresented: $showCityManager) {
            CityManagerView(viewModel: viewModel)
        }
        .sheet(isPresented: $showRadarSheet) {
            RadarMapView(city: viewModel.currentCity)
        }
        .sheet(isPresented: Binding(
            get: { alertSheetItems != nil },
            set: { if !$0 { alertSheetItems = nil } }
        )) {
            if let alerts = alertSheetItems {
                AlertDetailSheet(alerts: alerts)
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                showCityManager = true
            } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.medium))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }

            Spacer()

            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    if viewModel.currentCity.isCurrentLocation {
                        Image(systemName: "location.fill")
                            .font(.caption)
                    }
                    Text(viewModel.currentCity.name)
                        .font(.title3.weight(.semibold))
                }
                if viewModel.isLocating {
                    Text("正在定位...")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.72))
                } else if !viewModel.currentCity.affiliation.isEmpty {
                    Text(viewModel.currentCity.affiliation)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.72))
                }
            }

            Spacer()

            Button {
                showRadarSheet = true
            } label: {
                Image(systemName: "map")
                    .font(.title3.weight(.medium))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}

private struct CityWeatherPage: View {
    let city: SavedCity
    let board: WeatherDashboard?
    let isLoading: Bool
    let errorMessage: String?
    let onRefresh: () async -> Void
    let onTapRadar: () -> Void
    let onTapAlerts: ([XiaomiAlert]) -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                if let board {
                    HeroWeatherSection(
                        board: board,
                        onTapAlert: { _ in onTapAlerts(board.alerts) },
                        onTapRadar: onTapRadar
                    )

                    MinutelyRainCard(board: board, onTapRadar: onTapRadar)

                    if !board.hourly.isEmpty {
                        HourlyForecastCard(hourly: board.hourly)
                    }

                    if !board.daily.isEmpty {
                        DailyForecastCard(daily: board.daily)
                    }

                    AQIDetailCard(board: board)

                    MetricsGridCard(board: board)

                    sourceFooter(board)
                } else if isLoading {
                    VStack(spacing: 14) {
                        ProgressView()
                            .scaleEffect(1.2)
                            .tint(.white)
                        Text("正在获取 \(city.name) 天气数据...")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 140)
                } else {
                    GlassCard {
                        VStack(spacing: 12) {
                            Image(systemName: "wifi.exclamationmark")
                                .font(.largeTitle)
                                .foregroundStyle(.white.opacity(0.85))
                            Text(errorMessage ?? "暂时无法获取天气数据")
                                .font(.subheadline)
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                            Button("重试") {
                                Task { await onRefresh() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.white.opacity(0.25))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    }
                    .padding(.top, 80)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .refreshable {
            await onRefresh()
        }
    }

    private func sourceFooter(_ board: WeatherDashboard) -> some View {
        VStack(spacing: 4) {
            Text("聚合数据源：\(board.sourceNames.joined(separator: " · "))")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.68))
            Text("更新于 \(WeatherDateParser.formatHour(board.pubTime ?? board.fetchedAt)) · 雷达图由 RainViewer 提供")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}
