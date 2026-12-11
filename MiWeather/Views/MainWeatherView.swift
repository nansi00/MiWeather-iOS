import SwiftUI

struct MainWeatherView: View {
    @ObservedObject var viewModel: WeatherViewModel

    @State private var showCityManager = false
    @State private var showRadarSheet = false
    @State private var showSourceSheet = false
    @State private var alertSheetItems: [XiaomiAlert]?

    private var activeCondition: WeatherConditionInfo {
        viewModel.currentDashboard?.condition ?? WeatherConditionInfo.from(code: 1)
    }

    private var activeIsNight: Bool {
        viewModel.currentDashboard?.isNight ?? false
    }

    private var activeDayPhase: DayPhase {
        viewModel.currentDashboard?.dayPhase ?? .day
    }

    var body: some View {
        ZStack {
            WeatherBackgroundView(condition: activeCondition, isNight: activeIsNight, dayPhase: activeDayPhase)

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
                            onTapSource: { showSourceSheet = true },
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
        .sheet(isPresented: $showSourceSheet) {
            if let board = viewModel.currentDashboard {
                SourceAttributionSheet(viewModel: viewModel, board: board)
            }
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
                        .lineLimit(1)
                }
                if viewModel.isLocating {
                    Text("正在进行街道级定位...")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.75))
                } else if viewModel.loadingCityIDs.contains(viewModel.currentCity.id) && viewModel.currentDashboard != nil {
                    Text("正在同步最新街道天气...")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.75))
                } else {
                    let prefix = (viewModel.currentCity.isStreetLevel ?? false) ? "街道级 · " : ""
                    let sub = viewModel.currentCity.affiliation.isEmpty ? viewModel.currentCity.coordinateLabel : viewModel.currentCity.affiliation
                    Text("\(prefix)\(sub)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
            }

            Spacer()

            HStack(spacing: 2) {
                Button {
                    if viewModel.currentDashboard != nil {
                        showSourceSheet = true
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.medium))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }

                Button {
                    showRadarSheet = true
                } label: {
                    Image(systemName: "map")
                        .font(.body.weight(.medium))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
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
    let onTapSource: () -> Void
    let onTapAlerts: ([XiaomiAlert]) -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                if let board {
                    HeroWeatherSection(
                        board: board,
                        onTapAlert: { _ in onTapAlerts(board.alerts) },
                        onTapRadar: onTapRadar,
                        onTapSource: onTapSource
                    )

                    if board.hasRainInNext2Hours {
                        MinutelyRainCard(
                            board: board,
                            onTapRadar: onTapRadar,
                            onTapSource: onTapSource
                        )
                    }

                    if !board.hourly.isEmpty {
                        HourlyForecastCard(
                            hourly: board.hourly,
                            sunrise: board.todaySunrise,
                            sunset: board.todaySunset,
                            sourceBadge: board.attribution.hourly,
                            onTapSource: onTapSource
                        )
                    }

                    if !board.daily.isEmpty {
                        DailyForecastCard(
                            daily: board.daily,
                            sourceBadge: board.attribution.daily,
                            onTapSource: onTapSource
                        )
                    }

                    AQIDetailCard(board: board, onTapSource: onTapSource)

                    MetricsGridCard(board: board, onTapSource: onTapSource)

                    sourceFooter(board)
                } else if isLoading {
                    VStack(spacing: 14) {
                        ProgressView()
                            .scaleEffect(1.2)
                            .tint(.white)
                        Text("正在获取 \(city.name) 街道级天气...")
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
        Button(action: onTapSource) {
            VStack(spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.caption2)
                        .foregroundStyle(board.attribution.hero.provider.color)
                    Text(board.attribution.summaryText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.82))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Text("格点 \(board.city.coordinateLabel) · 更新于 \(WeatherDateParser.formatHour(board.pubTime ?? board.fetchedAt)) · 点击查看各字段明细与切换数据源")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.58))
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.black.opacity(0.14))
            )
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }
}
