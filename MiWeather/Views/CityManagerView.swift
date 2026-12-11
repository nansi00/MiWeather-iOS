import SwiftUI
import MapKit

struct StreetSearchResult: Identifiable {
    let id = UUID()
    let name: String
    let affiliation: String
    let coordinate: CLLocationCoordinate2D
}

struct CityManagerView: View {
    @ObservedObject var viewModel: WeatherViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var searchText: String = ""
    @State private var streetResults: [StreetSearchResult] = []
    @State private var cityResults: [XiaomiCityItem] = []
    @State private var isSearching: Bool = false
    @State private var searchError: String?
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            List {
                if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if isSearching && streetResults.isEmpty && cityResults.isEmpty {
                        Section {
                            HStack {
                                ProgressView()
                                Text("正在搜索街道与城市...")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else if let searchError, streetResults.isEmpty, cityResults.isEmpty {
                        Section {
                            Text(searchError)
                                .foregroundStyle(.red)
                                .font(.footnote)
                        }
                    } else if streetResults.isEmpty && cityResults.isEmpty {
                        Section {
                            Text("未找到匹配的街道或城市")
                                .foregroundStyle(.secondary)
                        }
                    }

                    if !streetResults.isEmpty {
                        Section("街道 / 地点（公里级精准预报）") {
                            ForEach(streetResults) { item in
                                Button {
                                    Task {
                                        await viewModel.addMapPlace(
                                            name: item.name,
                                            affiliation: item.affiliation,
                                            coordinate: item.coordinate
                                        )
                                        dismiss()
                                    }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 5) {
                                                Image(systemName: "mappin.and.ellipse")
                                                    .font(.caption)
                                                    .foregroundStyle(.teal)
                                                Text(item.name)
                                                    .font(.body.weight(.medium))
                                                    .foregroundStyle(.primary)
                                            }
                                            if !item.affiliation.isEmpty {
                                                Text(item.affiliation)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundStyle(.teal)
                                    }
                                }
                            }
                        }
                    }

                    if !cityResults.isEmpty {
                        Section("城市 / 区县") {
                            ForEach(cityResults) { item in
                                Button {
                                    Task {
                                        await viewModel.addCity(item)
                                        dismiss()
                                    }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name ?? "未知城市")
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(.primary)
                                            if let aff = item.affiliation, !aff.isEmpty {
                                                Text(aff)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundStyle(.blue)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    Section("已添加地点") {
                        ForEach(viewModel.cities) { city in
                            Button {
                                viewModel.selectedCityID = city.id
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 5) {
                                            if city.isCurrentLocation {
                                                Image(systemName: "location.fill")
                                                    .font(.caption)
                                                    .foregroundStyle(.cyan)
                                            }
                                            Text(city.name)
                                                .font(.headline)
                                                .foregroundStyle(.primary)
                                            if city.isStreetLevel ?? false {
                                                Text("街道级")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundStyle(.teal)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(Capsule().fill(Color.teal.opacity(0.18)))
                                            }
                                        }
                                        if !city.affiliation.isEmpty {
                                            Text(city.affiliation)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if let board = viewModel.dashboards[city.id] {
                                        HStack(spacing: 8) {
                                            Image(systemName: board.condition.symbol(isNight: board.isNight))
                                                .symbolRenderingMode(.multicolor)
                                            Text("\(Int(board.temperature.rounded()))°")
                                                .font(.title2.weight(.light))
                                                .monospacedDigit()
                                                .foregroundStyle(.primary)
                                        }
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .onDelete(perform: viewModel.removeCities)
                        .onMove(perform: viewModel.moveCities)
                    }

                    if let hint = viewModel.locationHint {
                        Section {
                            Text(hint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("地点管理")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜街道、乡镇、小区或城市（如：三里屯、大司马）")
            .onChange(of: searchText) { _, newValue in
                searchTask?.cancel()
                searchTask = Task { await performSearch(query: newValue) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task {
                            await viewModel.locateAndRefresh(switchToLocated: true)
                            dismiss()
                        }
                    } label: {
                        if viewModel.isLocating {
                            ProgressView()
                        } else {
                            Label("街道定位", systemImage: "location")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func performSearch(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            streetResults = []
            cityResults = []
            searchError = nil
            return
        }
        isSearching = true
        searchError = nil
        do {
            try await Task.sleep(nanoseconds: 280_000_000)
            guard trimmed == searchText.trimmingCharacters(in: .whitespacesAndNewlines) else { return }

            async let mapPlaces = searchMapKitStreets(query: trimmed)
            async let miCities: [XiaomiCityItem] = (try? await XiaomiWeatherService.shared.searchCities(query: trimmed)) ?? []

            let (streets, cities) = await (mapPlaces, miCities)
            guard !Task.isCancelled else { return }
            streetResults = streets
            cityResults = cities
        } catch is CancellationError {
            return
        } catch {
            searchError = "搜索失败：\(error.localizedDescription)"
        }
        isSearching = false
    }

    private func searchMapKitStreets(query: String) async -> [StreetSearchResult] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.address, .pointOfInterest]
        let search = MKLocalSearch(request: request)
        do {
            let response = try await search.start()
            return response.mapItems.prefix(6).compactMap { item in
                let p = item.placemark
                let name = item.name ?? p.thoroughfare ?? p.subLocality ?? ""
                guard !name.isEmpty else { return nil }
                let affParts = [p.administrativeArea, p.locality, p.subLocality]
                    .compactMap { $0 }
                    .filter { !$0.isEmpty && $0 != name }
                let aff = Array(NSOrderedSet(array: affParts)).compactMap { $0 as? String }.joined(separator: " · ")
                return StreetSearchResult(
                    name: name,
                    affiliation: aff,
                    coordinate: p.coordinate
                )
            }
        } catch {
            return []
        }
    }
}
