import SwiftUI
import CryptoKit
import Foundation
import DiagnosticCore

// Professional workspace is a navigation and planning surface, not an ECU command executor.
// Brand names come from the nine manufacturer columns observed in the supplied reference APK.
// No proprietary model mappings, ECU commands, or calibration data are embedded here.
private enum ProCatalog {
    static let brands = ReferenceVehicleIndex.brands

    // Generic ECU families for navigation only. Discovery is not inferred from selection.
    static let families: [(String, String, String)] = [
        ("Двигатель", "ENGINE", "engine.combustion"),
        ("Трансмиссия", "TRANSMISSION", "gearshape"),
        ("ABS / ESP", "ABS", "steeringwheel"),
        ("Кузов / BCM", "BODY", "car.side"),
        ("Приборная панель", "CLUSTER", "speedometer"),
        ("Подушки безопасности", "SRS", "shield.lefthalf.filled"),
        ("Климат", "HVAC", "thermometer.medium"),
        ("Электроусилитель", "STEERING", "steeringwheel"),
        ("Прочие блоки", "OTHER", "cpu")
    ]
}

private struct AdapterSupportEntry: Identifiable {
    let id: String
    let name: String
    let transport: String
    let standardOBD: String
    let extendedCAN: String
    let bcm: String
    let readFunctions: String
    let writeFunctions: String
    let note: String
}

private enum AdapterSupportCatalog {
    static let entries: [AdapterSupportEntry] = [
        .init(id: "rokodil-scanx", name: "Rokodil ScanX", transport: "Bluetooth 4.2 · ELM327 v1.5",
              standardOBD: "Да", extendedCAN: "Нет подтверждения MS-CAN/CAN-IHS",
              bcm: "Нет подтверждения для Jeep WK2",
              readFunctions: "Двигатель, PID, стандартные DTC",
              writeFunctions: "Нет: стандартная запись заблокирована",
              note: "Базовый OBD-II адаптер. Название ScanX не доказывает доступ к BCM."),
        .init(id: "vlinker-ms", name: "Vgate vLinker MS / MC+", transport: "Bluetooth LE",
              standardOBD: "Да", extendedCAN: "Кандидат для MS-CAN",
              bcm: "Чтение — после физической проверки маршрута",
              readFunctions: "OBD-II, ECU-ID, DTC; BCM — только при ответе CAN-IHS",
              writeFunctions: "Только подтверждённые профили ECU и процедуры",
              note: "Совместимость WK2 2014+ заявляется сторонними FCA-инструментами; в нашем приложении маршрут проверяется фактически."),
        .init(id: "vlinker-fs", name: "Vgate vLinker FS", transport: "USB / Bluetooth · зависит от версии",
              standardOBD: "Да", extendedCAN: "HS/MS-CAN зависит от версии",
              bcm: "Чтение — требует подтверждения версии и шины",
              readFunctions: "OBD-II, ECU-ID, DTC; расширенные сети — по версии",
              writeFunctions: "Не активируется без подтверждённого ECU-профиля",
              note: "Разные версии FS имеют разный транспорт и набор CAN-возможностей."),
        .init(id: "obdlink-mxp", name: "OBDLink MX+", transport: "Bluetooth",
              standardOBD: "Да", extendedCAN: "MS-CAN/SW-CAN для Ford/GM",
              bcm: "FCA/Jeep BCM не подтверждён",
              readFunctions: "OBD-II и производительские данные при поддержке приложения",
              writeFunctions: "В нашем приложении — только подтверждённые процедуры",
              note: "Поддержка MS-CAN для Ford/GM не означает поддержку CAN-IHS Jeep."),
    ]

    static func match(_ name: String) -> AdapterSupportEntry? {
        let value = name.lowercased()
        if value.contains("rokodil") || value.contains("scanx") { return entries[0] }
        if value.contains("vlinker") && (value.contains("ms") || value.contains("mc")) { return entries[1] }
        if value.contains("vlinker") && value.contains("fs") { return entries[2] }
        if value.contains("obdlink") && value.contains("mx") { return entries[3] }
        return nil
    }
}

private struct AdapterSupportCard: View {
    @EnvironmentObject private var obd: OBDService

    private var current: AdapterSupportEntry? {
        AdapterSupportCatalog.match(obd.connectedAdapterName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ВОЗМОЖНОСТИ АДАПТЕРА")
                .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
            if let current {
                Text(current.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(current.transport).font(.caption).foregroundStyle(Theme.text2)
                HStack { Text("Стандартный OBD-II"); Spacer(); Text(current.standardOBD).foregroundStyle(Theme.ok) }
                HStack { Text("Расширенная CAN-сеть"); Spacer(); Text(current.extendedCAN).foregroundStyle(Theme.warn) }
                HStack { Text("BCM Jeep WK2"); Spacer(); Text(current.bcm).foregroundStyle(Theme.warn) }
                Text("Чтение: \(current.readFunctions)")
                    .font(.caption).foregroundStyle(Theme.text2)
                Text("Изменение: \(current.writeFunctions)")
                    .font(.caption).foregroundStyle(Theme.warn)
                Text(current.note).font(.caption2).foregroundStyle(Theme.text2)
            } else {
                Text(obd.isConnected
                     ? "Модель адаптера не распознана. Название не является доказательством поддержки BCM."
                     : "Подключите адаптер — приложение определит известную модель и покажет её возможности.")
                    .font(.caption).foregroundStyle(Theme.text2)
            }
            Text("BCM считается доступным только после фактического ответа ECU. VIN и название адаптера не открывают BCM автоматически.")
                .font(.caption2).foregroundStyle(Theme.warn)
        }
        .padding(10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct ProfessionalWorkspaceView: View {
    @EnvironmentObject private var obd: OBDService
    @AppStorage("pro.vehicle.brand") private var brand = ""
    @AppStorage("pro.vehicle.model") private var model = ""
    @AppStorage("pro.vehicle.generation") private var generation = ""
    @AppStorage("pro.vehicle.year") private var year = ""
    @AppStorage("pro.vehicle.engine") private var engine = ""
    @AppStorage("pro.vehicle.fuel") private var fuel = ""
    @AppStorage("pro.vehicle.displacement") private var displacement = ""
    @AppStorage("pro.vehicle.power") private var power = ""
    @AppStorage("pro.vehicle.transmission") private var transmission = ""
    @AppStorage("pro.vehicle.trim") private var trim = ""
    @AppStorage("pro.vehicle.powertrainReference") private var powertrainReference = ""
    @State private var brandSearch = ""
    @State private var adapterInspection = ""
    @AppStorage("pro.ecu.history.v1") private var discoveryHistoryData = Data()
    @State private var confirmHistoryDeletion = false
    @State private var discoveryRunning = false
    @State private var discoveryError = ""
    @State private var adapterInspectionRunning = false
    @State private var stabilityRunning = false
    @State private var stabilityResult = ""
    @State private var stabilityProgress = ""
    @State private var stabilityCount = 10
    @State private var stabilityTask: Task<Void, Never>?
    @State private var showBrandSelector = false
    @State private var showModelSelector = false
    @State private var modelSearch = ""
    @State private var onlineYear = "2020"
    @State private var onlineModels: [OnlineModelReference] = []
    @State private var onlineLoading = false
    @State private var onlineStatus = ""
    @State private var vinInput = ""
    @State private var vinSuggestion: VINVehicleSuggestion?
    @State private var vinStatus = ""
    @State private var vinLoading = false
    @State private var confirmVINLookup = false

    private var filteredBrands: [String] {
        let q = brandSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty ? ProCatalog.brands : ProCatalog.brands.filter {
            $0.localizedCaseInsensitiveContains(q)
        }
    }

    private var generationOptions: [ReferenceGeneration] {
        ReferenceGenerationIndex.generations(brand: brand, model: model)
    }

    private var yearOptions: [Int] {
        ReferenceGenerationIndex.referenceYears(brand: brand, model: model, code: generation)
    }

    private var diagnosticScope: VehicleDiagnosticScope? {
        guard let modelYear = Int(year) else { return nil }
        let scope = VehicleDiagnosticScope(brand: brand, model: model,
            generation: generation, modelYear: modelYear, engine: engine)
        return scope.isComplete ? scope : nil
    }

    private func associations(for family: VehicleECUFamily) -> [VehicleECUAssociation] {
        guard let scope = diagnosticScope else { return [] }
        return VehicleECUIndex.production.associations(for: scope, family: family)
    }

    private var profileReady: Bool {
        !brand.isEmpty && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    NavigationLink { ProfessionalServiceCenter() } label: {
                        Label("Сервис Professional", systemImage: "waveform.path.ecg").proCard()
                    }
                    vinCard
                    profileCard
                    powertrainCard
                    ecusCard
                    connectionCard
                        .onChange(of: obd.sessionID) { _ in
                            stabilityTask?.cancel()
                            stabilityResult = ""
                            adapterInspection = ""
                            discoveryError = ""
                        }
                    discoveryCard
                    catalogCoverageCard
                    limitationCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 30)
            }
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog("Передать VIN в сервис NHTSA vPIC?",
                isPresented: $confirmVINLookup, titleVisibility: .visible) {
                Button("Расшифровать VIN") { Task { await lookupVIN() } }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Для определения марки, модели и года VIN будет отправлен по HTTPS во внешний справочник. Это не опрос ECU.")
            }
            .sheet(isPresented: $showBrandSelector) {
                NavigationStack {
                    List {
                        ForEach(filteredBrands, id: \.self) { item in
                            Button {
                                if brand != item {
                                    brand = item
                                    model = ""
                                    generation = ""
                                    year = ""
                                    clearPowertrain()
                                }
                                showBrandSelector = false
                                brandSearch = ""
                            } label: {
                                HStack {
                                    Text(item)
                                    Spacer()
                                    if item == brand { Image(systemName: "checkmark.circle.fill") }
                                }
                            }
                        }
                    }
                    .searchable(text: $brandSearch, prompt: "Поиск марки")
                    .navigationTitle("Выбор марки")
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Закрыть") { showBrandSelector = false }
                        }
                    }
                }
            }
            .sheet(isPresented: $showModelSelector) {
                NavigationStack {
                    List {
                        Section("NHTSA vPIC · справочник США") {
                            TextField("Модельный год (с 1996)", text: $onlineYear)
                                .keyboardType(.numberPad)
                                .disabled(onlineLoading)
                                .onChange(of: onlineYear) { _ in
                                    onlineModels = []
                                    onlineStatus = ""
                                }
                            Button(onlineLoading ? "Загрузка…" : "Загрузить модели по году") {
                                Task { await loadOnlineModels() }
                            }
                            .disabled(onlineLoading || !(Int(onlineYear).map { (1996...2100).contains($0) } ?? false))
                            if !onlineStatus.isEmpty { Text(onlineStatus).font(.caption) }
                            ForEach(onlineModels.filter {
                                modelSearch.isEmpty || $0.model.localizedCaseInsensitiveContains(modelSearch)
                            }) { item in
                                Button {
                                    model = item.model
                                    generation = ""
                                    year = String(item.modelYear)
                                    clearPowertrain()
                                    showModelSelector = false
                                    modelSearch = ""
                                } label: {
                                    Text("\(item.model) · \(item.modelYear)")
                                }
                            }
                        }
                        Section("Встроенный каталог") {
                        ForEach(ReferenceVehicleIndex.models(for: brand, matching: modelSearch)) { entry in
                            Button {
                                if model != entry.model {
                                    model = entry.model
                                    generation = ""
                                    year = ""
                                    clearPowertrain()
                                }
                                showModelSelector = false
                                modelSearch = ""
                            } label: {
                                HStack {
                                    Text(entry.model)
                                    Spacer()
                                    if model == entry.model { Image(systemName: "checkmark.circle.fill") }
                                }
                            }
                        }
                        }
                    }
                    .searchable(text: $modelSearch, prompt: "Поиск модели")
                    .navigationTitle(brand)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Закрыть") { showModelSelector = false }
                        }
                    }
                }
            }
            .navigationDestination(for: String.self) { ecu in
                ProfessionalECUView(ecuName: ecu, brand: brand, model: model,
                                    connected: obd.isConnected,
                                    associations: ProCatalog.families.first(where: { $0.0 == ecu })
                                        .flatMap { VehicleECUFamily(rawValue: $0.1) }
                                        .map { associations(for: $0) } ?? [],
                                    documented: ProCatalog.families.first(where: { $0.0 == ecu })
                                        .flatMap { VehicleECUFamily(rawValue: $0.1) }
                                        .map { DocumentedECUIndex.references(brand: brand, model: model,
                                            year: Int(year), family: $0) } ?? [],
                                    partReferences: ProCatalog.families.first(where: { $0.0 == ecu })
                                        .flatMap { VehicleECUFamily(rawValue: $0.1) }
                                        .map { DocumentedECUPartIndex.references(brand: brand, model: model,
                                            year: Int(year), family: $0) } ?? [])
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Image(systemName: "square.stack.3d.up.fill")
                    .foregroundStyle(Theme.accent)
                Text("OBD SCANNER · PROFESSIONAL")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(0.7)
            }
            Text("Диагностика по блокам")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
            Text("Выберите автомобиль и систему. Недоступные процедуры не выдаются за работающие.")
                .font(.subheadline)
                .foregroundStyle(Theme.text2)
        }
    }

    @MainActor private func loadOnlineModels() async {
        guard !onlineLoading, let requestedYear = Int(onlineYear) else { return }
        let requestedBrand = brand
        onlineLoading = true
        onlineModels = []
        onlineStatus = ""
        defer { onlineLoading = false }
        var result: [OnlineModelReference] = []
        var failures = 0
        for make in OnlineVehicleCatalog.makes(for: requestedBrand) {
            do {
                guard let url = OnlineVehicleCatalog.url(make: make, year: requestedYear) else { continue }
                var request = URLRequest(url: url)
                request.timeoutInterval = 20
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    throw URLError(.badServerResponse)
                }
                result += try OnlineVehicleCatalog.decode(data, make: make, year: requestedYear)
            } catch { failures += 1 }
        }
        guard brand == requestedBrand, Int(onlineYear) == requestedYear, showModelSelector else { return }
        onlineModels = result.sorted { $0.model.localizedStandardCompare($1.model) == .orderedAscending }
        onlineStatus = "Найдено: \(result.count). Ошибок запросов: \(failures). Данные не подтверждают диагностическую совместимость."
    }

    private func setYear(_ value: String) {
        if year != value {
            year = value
            clearPowertrain()
        }
    }

    private var vinCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Определение автомобиля по VIN", systemImage: "barcode")
                .font(.headline)
            TextField("VIN (17 символов)", text: $vinInput)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .proField()
                .disabled(vinLoading)
                .onChange(of: vinInput) { _ in
                    vinSuggestion = nil
                    vinStatus = ""
                }
            if obd.isConnected, (try? VINCatalogLookup.normalizedVIN(obd.vin)) != nil {
                Button("Взять VIN из автомобиля") { vinInput = obd.vin }
                    .buttonStyle(.bordered)
                    .disabled(vinLoading)
            }
            Button { confirmVINLookup = true } label: {
                Label(vinLoading ? "Определение…" : "Определить по VIN", systemImage: "magnifyingglass")
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .disabled(vinLoading || (try? VINCatalogLookup.normalizedVIN(vinInput)) == nil)
            if let suggestion = vinSuggestion {
                Text("\(suggestion.reportedMake) · \(suggestion.model) · \(suggestion.modelYear)")
                    .font(.subheadline.bold())
                Button("Применить к профилю") {
                    brand = suggestion.brand
                    model = suggestion.model
                    generation = ""
                    year = String(suggestion.modelYear)
                    clearPowertrain()
                    vinSuggestion = nil
                    vinStatus = "Профиль обновлён. Поколение и двигатель выберите отдельно."
                }
                .buttonStyle(.bordered)
            }
            if !vinStatus.isEmpty {
                Text(vinStatus).font(.caption).foregroundStyle(Theme.text2)
            }
            Text("Справочник NHTSA vPIC может не распознавать автомобили отдельных рынков. Поколение, двигатель и ECU не определяются по предположению.")
                .font(.caption).foregroundStyle(Theme.text2)
        }.proCard()
    }

    @MainActor private func lookupVIN() async {
        guard !vinLoading, let vin = try? VINCatalogLookup.normalizedVIN(vinInput) else { return }
        vinLoading = true
        vinSuggestion = nil
        vinStatus = ""
        defer { vinLoading = false }
        do {
            var components = URLComponents(string: "https://vpic.nhtsa.dot.gov/api/vehicles/DecodeVinValuesExtended/\(vin)")
            components?.queryItems = [URLQueryItem(name: "format", value: "json")]
            guard let url = components?.url else { throw VINLookupError.invalidVIN }
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            try Task.checkCancellation()
            guard (try? VINCatalogLookup.normalizedVIN(vinInput)) == vin else { return }
            vinSuggestion = try VINCatalogLookup.decode(data, requestedVIN: vin)
            vinStatus = "Проверьте найденную модель перед применением."
        } catch {
            vinStatus = "Не удалось однозначно определить модель из каталога. Проверьте VIN, интернет или заполните профиль вручную."
        }
    }

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            label("01", "Профиль автомобиля")
            Button { showBrandSelector = true } label: {
                HStack {
                    Image(systemName: "car.side")
                    Text(brand.isEmpty ? "Выбрать марку" : brand)
                    Spacer()
                    Image(systemName: "chevron.down")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            Button {
                modelSearch = ""
                onlineModels = []
                onlineStatus = ""
                if let chosenYear = Int(year), (1996...2100).contains(chosenYear) {
                    onlineYear = year
                }
                showModelSelector = true
            } label: {
                HStack {
                    Image(systemName: "car")
                    Text(model.isEmpty ? "Выбрать модель" : model)
                    Spacer()
                    Image(systemName: "chevron.down")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .tint(Theme.accent)
            .disabled(brand.isEmpty)
            TextField("Другая модель (вручную)", text: Binding(
                get: { model }, set: { value in
                    if model != value {
                        model = value
                        generation = ""
                        year = ""
                        clearPowertrain()
                    }
                }))
                .textInputAutocapitalization(.words)
                .proField()
            if !generationOptions.isEmpty {
                Menu {
                    ForEach(generationOptions) { item in
                        Button("\(item.code) · \(item.firstReferenceYear)–\(item.lastReferenceYear)") {
                            if generation != item.code {
                                generation = item.code
                                year = ""
                                clearPowertrain()
                            }
                        }
                    }
                } label: {
                    HStack {
                        Text(generation.isEmpty ? "Выбрать поколение" : generation)
                        Spacer()
                        Image(systemName: "chevron.down")
                    }.proField()
                }
                .tint(Theme.accent)
            }
            if !yearOptions.isEmpty {
                Menu {
                    ForEach(yearOptions.reversed(), id: \.self) { item in
                        Button(String(item)) { setYear(String(item)) }
                    }
                } label: {
                    HStack {
                        Text(year.isEmpty ? "Выбрать справочный год" : year)
                        Spacer()
                        Image(systemName: "chevron.down")
                    }.proField()
                }
                .tint(Theme.accent)
            }
            HStack {
                TextField("Поколение / кузов", text: Binding(
                    get: { generation }, set: { value in
                        if generation != value {
                            generation = value
                            year = ""
                            clearPowertrain()
                        }
                    }))
                    .proField()
                TextField("Год", text: Binding(get: { year }, set: { setYear($0) }))
                    .keyboardType(.numberPad)
                    .proField()
                    .frame(maxWidth: 100)
            }
            Text("Справочные поколения и годы доступны для части моделей. Диапазоны не являются полным перечнем модельных годов для всех рынков. Можно ввести данные вручную; совместимость с ECU не подтверждена.")
                .font(.caption)
                .foregroundStyle(Theme.text2)
        }
        .proCard()
    }

    private var powertrainOptions: [ReferencePowertrain] {
        ReferencePowertrainIndex.examples(brand: brand, model: model,
                                          generation: generation, year: Int(year))
    }

    private func clearPowertrain() {
        engine = ""
        fuel = ""
        displacement = ""
        power = ""
        transmission = ""
        trim = ""
        powertrainReference = ""
    }

    private func applyPowertrain(_ item: ReferencePowertrain) {
        engine = item.engine
        fuel = item.fuel
        displacement = item.liters.map { String($0) } ?? ""
        power = item.power
        transmission = item.transmission
        trim = item.trim
        powertrainReference = item.id
    }

    private var selectedReference: ReferencePowertrain? {
        powertrainOptions.first { item in
            item.id == powertrainReference &&
            item.engine == engine && item.fuel == fuel &&
            (item.liters.map { String($0) } ?? "") == displacement &&
            item.power == power && item.transmission == transmission && item.trim == trim
        }
    }

    private var powertrainCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            label("02", "Двигатель и трансмиссия")
            if !powertrainOptions.isEmpty {
                Menu {
                    ForEach(powertrainOptions) { item in
                        Button {
                            applyPowertrain(item)
                        } label: {
                            Text("\(item.engine) · \(item.power) · \(item.transmission) · \(item.modelYear.map { String($0) } ?? "пример")")
                        }
                    }
                } label: {
                    HStack {
                        Text("Выбрать справочный вариант")
                        Spacer()
                        Image(systemName: "chevron.down")
                    }.proField()
                }
                .tint(Theme.accent)
            }
            TextField("Двигатель / код двигателя", text: $engine).proField()
            TextField("Топливо", text: $fuel).proField()
            HStack {
                TextField("Объём, л", text: $displacement).keyboardType(.decimalPad).proField()
                TextField("Мощность и единицы", text: $power).proField()
            }
            TextField("Коробка передач", text: $transmission).proField()
            TextField("Комплектация", text: $trim).proField()
            if let item = selectedReference {
                Text(item.modelYear.map { "Пример модельного года \($0)" } ??
                     "Справочный пример: \(item.referenceYear). Модельный год не подтверждён.")
                    .font(.caption).foregroundStyle(Theme.warn)
                if let url = URL(string: item.source) {
                    Link("Источник технических данных", destination: url)
                        .font(.caption).tint(Theme.accent)
                }
            } else {
                Text("Ручной профиль. Для отсутствующих вариантов введите данные автомобиля самостоятельно.")
                    .font(.caption).foregroundStyle(Theme.text2)
            }
            Text("Параметры не подтверждают установленный ECU или диагностический протокол. Мощность отображается в единицах источника.")
                .font(.caption).foregroundStyle(Theme.text2)
        }.proCard()
        .disabled(!profileReady)
    }

    private var ecusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            label("03", "Системы автомобиля")
            if !profileReady {
                Label("Сначала укажите марку и модель", systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
            }
            ForEach(ProCatalog.families.indices, id: \.self) { index in
                let title = ProCatalog.families[index].0
                let icon = ProCatalog.families[index].2
                NavigationLink(value: title) {
                    HStack(spacing: 12) {
                        Image(systemName: icon)
                            .frame(width: 26)
                            .foregroundStyle(Theme.accent)
                        Text(title)
                            .foregroundStyle(.white)
                        Spacer()
                        Text("НЕ ПРОВЕРЕНО")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Theme.text2)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Theme.text2)
                    }
                    .padding(.vertical, 7)
                }
                .disabled(!profileReady)
                if title != ProCatalog.families.last?.0 { Divider().overlay(Color.white.opacity(0.06)) }
            }
            Text(diagnosticScope == nil
                 ? "Для поиска документированных ECU заполните поколение, год и двигатель."
                 : "Профиль выбран. Документированных соответствий ECU и протоколов пока нет.")
                .font(.caption).foregroundStyle(Theme.warn)
            VStack(alignment: .leading, spacing: 8) {
                Label("Охват справочника по маркам", systemImage: "square.grid.3x3")
                    .font(.subheadline.bold())
                ForEach(ProCatalog.brands, id: \.self) { item in
                    HStack {
                        Text(item)
                            .font(.caption)
                        Spacer()
                        Text("\(ProCatalog.families.count) категорий")
                            .font(.caption2)
                            .foregroundStyle(Theme.text2)
                        Text("СПРАВОЧНО")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.warn)
                    }
                }
                Text("Категории показываются для всех девяти марочных групп. Доступ к чтению появляется только у отдельно подтверждённого профиля; запись и изменяющие операции не активируются автоматически.")
                    .font(.caption)
                    .foregroundStyle(Theme.text2)
            }
            .proField()


            Text("Перечень является навигационным шаблоном, а не результатом опроса ECU.")
                .font(.caption)
                .foregroundStyle(Theme.text2)
        }
        .proCard()
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            label("04", "OBD-соединение")
            Label(obd.isConnected ? "Адаптер подключён" : "Нет соединения с адаптером",
                  systemImage: obd.isConnected ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right")
                .foregroundStyle(obd.isConnected ? Theme.ok : Theme.text2)
            AdapterSupportCard()
            Picker("Протокол при следующем подключении", selection: $obd.preferredStandardProtocol) {
                ForEach(StandardProtocolSelection.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .disabled(obd.isConnected || obd.isConnecting || obd.isWorking)
            Text("Ручной выбор только для известного стандартного протокола автомобиля. Не переключает физические контакты OBD.")
                .font(.caption).foregroundStyle(Theme.text2)
            if let code = obd.observedStandardProtocolCode {
                Text("Наблюдаемый протокол OBD-II: " + code)
                    .font(.caption)
                Text("Протокол текущего соединения не является протоколом каждого ECU.")
                    .font(.caption).foregroundStyle(Theme.text2)
            }
            Button {
                let started = obd.sessionID
                adapterInspectionRunning = true
                adapterInspection = ""
                Task {
                    do {
                        guard started == obd.sessionID else { throw CancellationError() }
                        let result = try await obd.inspectProfessionalAdapter()
                        if started == obd.sessionID { adapterInspection = result }
                    } catch {
                        adapterInspection = "Проверка не выполнена: \\(error.localizedDescription)"
                    }
                    if started != obd.sessionID { adapterInspection = "" }
                    adapterInspectionRunning = false
                }
            } label: {
                Label(adapterInspectionRunning ? "Проверка адаптера…" : "Проверить адаптер (только чтение)",
                      systemImage: "checkmark.shield")
            }
            .buttonStyle(.bordered)
            .disabled(!obd.isConnected || obd.isWorking || adapterInspectionRunning)
            if !adapterInspection.isEmpty {
                Text(adapterInspection)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.text2)
                    .textSelection(.enabled)
            }
            Picker("Длительность теста", selection: $stabilityCount) {
                Text("10 запросов").tag(10)
                Text("300 запросов").tag(300)
            }
            .pickerStyle(.segmented)
            .disabled(stabilityRunning)
            Button {
                let started = obd.sessionID
                let count = stabilityCount
                stabilityRunning = true
                stabilityResult = ""
                stabilityProgress = "0 / \(count)"
                stabilityTask = Task {
                    do {
                        guard started == obd.sessionID else { throw CancellationError() }
                        stabilityResult = try await obd.checkAdapterStability(count: count) { done, total in
                            stabilityProgress = "\(done) / \(total)"
                        }
                    } catch is CancellationError {
                        stabilityResult = "Тест остановлен пользователем."
                    } catch {
                        stabilityResult = "Тест завершён: \(error.localizedDescription)"
                    }
                    if started != obd.sessionID { stabilityResult = "" }
                    stabilityRunning = false
                    stabilityTask = nil
                }
            } label: {
                Label(stabilityRunning ? "Тест связи · " + stabilityProgress : "Проверить стабильность",
                      systemImage: "waveform.path.ecg")
            }
            .buttonStyle(.bordered)
            .disabled(!obd.isConnected || obd.isWorking || stabilityRunning)
            if stabilityRunning {
                Button("Остановить после текущего запроса") {
                    stabilityTask?.cancel()
                }
                .buttonStyle(.bordered)
            }
            if !stabilityResult.isEmpty {
                Text(stabilityResult).font(.caption).foregroundStyle(Theme.text2).textSelection(.enabled)
                ShareLink(item: stabilityResult) {
                    Label("Поделиться результатом теста", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }
            Text("Тест только чтения на стоящем автомобиле. 300 запросов займут не менее 5 минут; проверка протокола каждые 30 запросов. Это не испытание физической шины CAN.")
                .font(.caption).foregroundStyle(Theme.text2)
            Text("Подключение BLE / Wi-Fi и стандартная OBD-II диагностика доступны на вкладке «Гараж» после возврата.")
                .font(.caption)
                .foregroundStyle(Theme.text2)
        }
        .proCard()
    }

    private var discoveryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("05", "Обнаружение ответивших ECU")
            Toggle("Однократное автовосстановление связи", isOn: $obd.automaticReconnect)
                .font(.caption)
            Text("Только при простое; без повторной отправки диагностических команд.")
                .font(.caption).foregroundStyle(Theme.text2)
            Text("Стандартный OBD-II · чтение поддерживаемых PID. Выполняйте на стоящем автомобиле.")
                .font(.caption).foregroundStyle(Theme.text2)
            Button {
                let started = obd.sessionID
                let capturedScope = diagnosticScope
                discoveryRunning = true
                discoveryError = ""
                Task {
                    do {
                        guard started == obd.sessionID else { throw CancellationError() }
                        try await obd.discoverStandardECUs(scope: capturedScope)
                    }
                    catch { discoveryError = error.localizedDescription }
                    if started != obd.sessionID { discoveryError = "" }
                    discoveryRunning = false
                }
            } label: {
                Label(discoveryRunning ? "Опрос…" : "Обнаружить ECU", systemImage: "waveform.path")
            }
            .buttonStyle(.borderedProminent).tint(Theme.accent)
            .disabled(!obd.isConnected || obd.isWorking || discoveryRunning)
            if discoveryRunning {
                ProgressView(obd.ecuDiscoveryProgress?.title ?? "Подготовка опроса")
                    .tint(Theme.accent)
            }
            if let scan = obd.professionalScan, obd.isConnected {
                let report = scan.report
                Text(scan.summary).font(.caption).foregroundStyle(Theme.text2)
                if scan.scope != diagnosticScope {
                    Text("Профиль изменён. Отчёт и история сохранят исходный профиль. Для нового автомобиля повторите опрос.")
                        .font(.caption).foregroundStyle(Theme.warn)
                }
                Button {
                    do {
                        var history = try ECUDiscoveryHistory(data: discoveryHistoryData)
                        try scan.save(in: &history)
                        discoveryHistoryData = try history.encoded()
                        discoveryError = ""
                    } catch { discoveryError = "Не удалось сохранить результат: \(error.localizedDescription)" }
                } label: {
                    Label("Сохранить результат опроса", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.bordered)
                ShareLink(item: scan.summary + "\n\n" + ECUDiscoveryReporting.text(report: report, scope: scan.scope,
                    catalog: .production)) {
                    Label("Поделиться отчётом ECU", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                Text("Заводские номера и версии ПО: нет проверенных маршрутов идентификации.")
                    .font(.caption).foregroundStyle(Theme.warn)
                Text("Протокол ELM: \(report.protocolCode)")
                    .font(.caption).foregroundStyle(Theme.text2)
                if let count = report.headerlessReplyCount {
                    Text("Получено строк ответа: \(count). Адреса и число отдельных блоков не подтверждены.")
                        .font(.caption).foregroundStyle(Theme.warn)
                } else {
                    Text("Ответившие адреса OBD-II: \(report.responders.count)")
                        .font(.subheadline.bold()).foregroundStyle(Theme.ok)
                    ForEach(report.responders) { row in
                        VStack(alignment: .leading, spacing: 5) {
                            Text("CAN \(row.address) · \(row.identifierBits)-bit")
                                .font(.headline)
                            Text("PID 01–20: " + row.supportedPIDs.map { String(format: "%02X", Int($0)) }.joined(separator: " "))
                                .font(.system(size: 12, design: .monospaced))
                            Text(ECUProtocolEvidence.summary(protocolCode: report.protocolCode, responder: row))
                                .font(.caption).foregroundStyle(Theme.text2)
                            Text("Назначение и заводской протокол блока не определены.")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }.proField()
                    }
                }
            }
            if !discoveryHistoryData.isEmpty {
                if let history = try? ECUDiscoveryHistory(data: discoveryHistoryData) {
                    DisclosureGroup("История опросов: \(history.entries.count)") {
                        ForEach(history.entries.reversed()) { entry in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(entry.capturedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.subheadline.bold())
                                Text(entry.scope.map { "\($0.brand) \($0.model) · \($0.modelYear)" } ?? "Профиль не выбран")
                                Text("Протокол: \(entry.report.protocolCode) · исторический результат")
                                if let evidence = entry.evidence {
                                    Text(evidence.text)
                                }
                                ShareLink(item: "Исторический результат · \(entry.capturedAt.formatted(date: .abbreviated, time: .shortened))\n" +
                                    (entry.evidence.map { $0.text + "\n" } ?? "") +
                                    ECUDiscoveryReporting.text(report: entry.report, scope: entry.scope, catalog: .production))
                            }.font(.caption).proField()
                        }
                    }
                } else {
                    Text("История недоступна: формат данных не поддерживается.")
                        .font(.caption).foregroundStyle(Theme.warn)
                }
                Button("Удалить сохранённую историю", role: .destructive) {
                    confirmHistoryDeletion = true
                }.font(.caption)
                .confirmationDialog("Удалить все сохранённые опросы?", isPresented: $confirmHistoryDeletion, titleVisibility: .visible) {
                    Button("Удалить все опросы", role: .destructive) { discoveryHistoryData = Data() }
                    Button("Отмена", role: .cancel) {}
                }
            }
            if !discoveryError.isEmpty {
                Text(discoveryError).font(.caption).foregroundStyle(Theme.warn)
            }
            Text("Результат не является списком всех установленных блоков. ABS, SRS, BCM и другие заводские системы требуют подтверждённых маршрутов.")
                .font(.caption).foregroundStyle(Theme.text2)
        }.proCard()
    }

    private var catalogCoverageCard: some View {
        let summary = VehicleCatalogCoverageSummary.current
        return VStack(alignment: .leading, spacing: 8) {
            Label("Наполнение каталога", systemImage: "list.bullet.rectangle")
                .font(.subheadline.bold())
            Text("Группы марок: \(summary.brandCount) · модели: \(summary.modelCount)")
            Text("Поколения: \(summary.generationCount) · варианты двигателей: \(summary.powertrainCount)")
            Text("Модели с поколениями: \(summary.modelsWithGenerations) из \(summary.modelCount)")
            Text("Модели с двигателями: \(summary.modelsWithPowertrains) из \(summary.modelCount)")
            Text("Ссылки на ECU в документах: \(DocumentedECUIndex.entries.count)")
            Text("Справочные номера деталей ECU: \(DocumentedECUPartIndex.entries.count)")
            Text("Подтверждённые соответствия ECU + протокол: \(summary.documentedECUCount)")
            Text("Проверено на автомобилях: \(summary.vehicleTestedCount)")
            if !ECUCommunityAddressIndex.references(brand: brand).isEmpty {
                DisclosureGroup("Справочные адреса CAN (не проверены на автомобиле)") {
                    ForEach(ECUCommunityAddressIndex.references(brand: brand)) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.name).font(.subheadline.bold())
                            Text(row.addressSummary).font(.system(size: 12, design: .monospaced))
                            Text("Модель, шина, скорость и протокол ECU требуют подтверждения.")
                            if let url = URL(string: row.source) {
                                Link("Источник: arduino-psa-diag", destination: url)
                            }
                        }.proField()
                    }
                }
            }
            if !ECUVariantCaptureIndex.references(brand: brand, model: model).isEmpty {
                DisclosureGroup("Протоколы из опубликованных измерений") {
                    ForEach(ECUVariantCaptureIndex.references(brand: brand, model: model)) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.variant).font(.subheadline.bold())
                            Text(row.summary)
                            Text("Стороннее измерение; год, рынок и комплектация не подтверждены. Автоопрос отключён.")
                            if let url = URL(string: row.source) { Link("Источник измерения", destination: url) }
                        }.proField()
                    }
                }
            }
            DisclosureGroup("Стандартные идентификаторы UDS") {
                ForEach(UDSIdentificationReference.entries) { row in
                    Text(row.display)
                }
                Text("Поддержка и формат каждого DID требуют подтверждения для конкретного ECU.")
                    .foregroundStyle(Theme.warn)
            }
            DisclosureGroup("Покрытие заводских ECU по маркам") {
                ForEach(ECUFactoryCoverage.current, id: \.brand) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.brand).font(.subheadline.bold())
                        Text("Ссылки на блоки: \(row.componentReferences) · маршруты: \(row.routeReferences) · идентификаторы: \(row.identificationSpecifications)")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("Справочные данные не разрешают заводской опрос. Аппаратное подтверждение отсутствует.")
                    .foregroundStyle(Theme.warn)
            }
            Text("Количество справочных записей не равно подтверждённой диагностической совместимости.")
                .foregroundStyle(Theme.warn)
        }
        .font(.caption)
        .foregroundStyle(Theme.text2)
        .proCard()
    }

    private var limitationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Режим предварительного просмотра", systemImage: "exclamationmark.shield")
                .font(.subheadline.bold())
                .foregroundStyle(Theme.warn)
            Text("Расширенные команды, кодирование, активные тесты и процедуры обслуживания пока не подключены к транспорту. Запись в ECU отключена.")
                .font(.caption)
                .foregroundStyle(Theme.text2)
        }
        .proCard()
    }

    private func label(_ number: String, _ title: String) -> some View {
        HStack(spacing: 8) {
            Text(number).foregroundStyle(Theme.accent)
            Text(title).foregroundStyle(.white)
        }
        .font(.system(size: 14, weight: .bold))
    }
}

private struct ProfessionalECUView: View {
    let ecuName: String
    let brand: String
    let model: String
    let connected: Bool
    let associations: [VehicleECUAssociation]
    let documented: [DocumentedECUReference]
    let partReferences: [DocumentedECUPartReference]
    @State private var partQuery = ""

    init(ecuName: String, brand: String, model: String, connected: Bool,
         associations: [VehicleECUAssociation], documented: [DocumentedECUReference],
         partReferences: [DocumentedECUPartReference]) {
        self.ecuName = ecuName
        self.brand = brand
        self.model = model
        self.connected = connected
        self.associations = associations
        self.documented = documented
        self.partReferences = partReferences
    }

    private var partCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("Справочная сверка номера детали", systemImage: "number.square")
                .font(.headline)
            Text("Сверка локальная. Совпадение не подтверждает установку, исправность или взаимозаменяемость и не разрешает команды.")
                .font(.caption).foregroundStyle(Theme.warn)
            if partReferences.isEmpty {
                Text("Нет документированных номеров для выбранных модели, года и системы.")
                    .font(.caption).foregroundStyle(Theme.text2)
            } else {
                TextField("Номер с этикетки или из документа", text: $partQuery)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .proField()
                    .onChange(of: partQuery) { value in
                        if value.count > 64 { partQuery = String(value.prefix(64)) }
                    }
                if !partQuery.isEmpty {
                    Text(displayedParts.isEmpty ? "Точное совпадение не найдено. Это не означает несовместимость." : "Совпадений в документах: \(displayedParts.count)")
                        .font(.caption).foregroundStyle(Theme.text2)
                    Button("Очистить") { partQuery = "" }
                        .font(.caption)
                }
                ForEach(displayedParts) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.number).font(.system(.headline, design: .monospaced))
                        Text(item.module + " · " + item.kind.displayName).font(.caption.bold())
                        Text(item.yearBasis.displayName + ": \(item.years.lowerBound)–\(item.years.upperBound)")
                            .font(.caption)
                        Text(item.condition).font(.caption).foregroundStyle(Theme.text2)
                        if let url = URL(string: item.source) { Link("Открыть источник", destination: url) }
                    }.proField()
                }
            }
        }.proCard()
    }

    private var displayedParts: [DocumentedECUPartReference] {
        partQuery.isEmpty ? partReferences : DocumentedECUPartIndex.matches(partQuery, within: partReferences)
    }

    private let sections: [(String, String)] = [
        ("Ошибки DTC", "Стандартные ошибки OBD-II доступны в основной вкладке «Диагностика». Расширенные ошибки этого ECU пока не реализованы."),
        ("Параметры блока", "Нет проверенных PID / DID для выбранного блока."),
        ("Идентификация ECU", "Нужны адреса, транспорт и подтверждённые ответы конкретного автомобиля."),
        ("Активные тесты", "Недоступно без проверенных команд и защитных условий."),
        ("Кодирование и конфигурация", "Функции записи отключены до независимой верификации."),
        ("Сервисные процедуры", "Нет подтверждённых процедур для выбранной комбинации.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(ecuName)
                    .font(.system(size: 28, weight: .bold))
                Text("\(brand) · \(model)")
                    .foregroundStyle(Theme.text2)
                Label("Блок не идентифицирован по диагностическому протоколу",
                      systemImage: "questionmark.circle")
                    .foregroundStyle(Theme.warn)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

                ForEach(documented) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.name).font(.headline)
                        Text(item.condition).font(.caption)
                        Text("Упомянут в документе; протокол и установка на данном VIN не подтверждены.")
                            .font(.caption).foregroundStyle(Theme.warn)
                        if let url = URL(string: item.source) { Link("Документ производителя", destination: url) }
                    }.proCard()
                }
                partCard

                if associations.isEmpty {
                    Text("ECU и протокол: не подтверждены для выбранного профиля.")
                        .font(.caption).foregroundStyle(Theme.warn)
                } else {
                    ForEach(associations) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.ecuName).font(.headline)
                            Text("Справочный код протокола ELM: \(item.protocolCode)")
                            Text(item.evidence).font(.caption)
                            Text("Не является результатом опроса ECU").font(.caption)
                        }.proCard()
                    }
                }
                ForEach(sections.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(sections[index].0).font(.headline)
                        Text(sections[index].1).font(.caption).foregroundStyle(Theme.text2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .proCard()
                }
                Text(connected ? "OBD-II адаптер подключён. Расширенный ECU-протокол не подтверждён." :
                                "Подключите адаптер, чтобы использовать доступные стандартные функции OBD-II.")
                    .foregroundStyle(Theme.text2)
                    .font(.caption)
            }
            .padding(18)
        }
        .background(AppBackground())
        .navigationTitle("Блок управления")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ProfessionalFieldModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .foregroundStyle(.white)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
    }
}

private struct ProfessionalCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08)))
    }
}

private extension View {
    func proField() -> some View { modifier(ProfessionalFieldModifier()) }
    func proCard() -> some View { modifier(ProfessionalCardModifier()) }
}

struct ProfessionalServiceCenter: View {
    @EnvironmentObject private var obd: OBDService
    @State private var section = ServiceArea.identity
    @State private var first: ServiceObservation?
    @State private var latest: ServiceObservation?
    @State private var message = ""
    @State private var running = false
    @State private var original = ""
    @State private var revised = ""
    @State private var outcome = ""
    @State private var notes = ""
    @State private var identityText = ""
    @State private var calibration: CalibrationRecord?
    @State private var storedRecord: CalibrationRecord?
    @State private var confirmSave = false
    @State private var confirmDelete = false
    @State private var capturedKey: String?
    private var vehicleKey: String? {
        guard obd.isConnected, let vin = try? VINCatalogLookup.normalizedVIN(obd.vin), Set(vin).count > 1 else { return nil }
        return "professional.cal.v1." + SHA256.hash(data: Data(vin.utf8)).map { String(format: "%02x", Int($0)) }.joined()
    }
    private var difference: String? {
        guard let calibration, let storedRecord, let capturedKey, capturedKey == vehicleKey,
              calibration.time > storedRecord.time else { return nil }
        return (try? calibration.comparison(with: storedRecord)) ?? "Протоколы различаются. Сравнение недоступно."
    }

    private enum ServiceArea: String, CaseIterable {
        case identity = "Идентификация ЭБУ"
        case config = "Кодирование и конфигурация"
        case hidden = "Скрытые функции"
        case tests = "Активные тесты"
        case maintenance = "Сервисные процедуры"
        case transmission = "Адаптация АКПП"
        case proxi = "PROXI Alignment"
        var detail: String {
            switch self {
            case .identity: return "Чтение стандартных идентификаторов калибровок, CVN и имени блока, если они доступны. Заводской паспорт не подтверждён."
            case .config: return "Сравнение двух выгрузок одного блока в одинаковом формате. Запись кодировок недоступна."
            case .hidden: return "Сравните данные до и после изменения внешним инструментом. Назначение различий и активация опций не определяются."
            case .tests: return "Измерения до и после внешнего теста. Управление исполнительными механизмами отключено."
            case .maintenance: return "Проверка мониторов выбросов и сравнение замеров при обслуживании. Сервисные сбросы не выполняются."
            case .transmission: return "Сравнение стандартных параметров двигателя. Данные адаптаций TCM не читаются. Сброс и обучение отключены."
            case .proxi: return "Локальное сравнение двух выгрузок PROXI из одного источника. Проверка структуры и синхронизация блоков недоступны."
            }
        }
        var offline: Bool { self == .config || self == .hidden || self == .proxi }
    }

    private var report: String {
        var lines = [section.rawValue, section.detail]
        if section == .identity && !identityText.isEmpty {
            lines.append(identityText)
            if let difference { lines.append(difference) }
        }
        if section.offline { lines.append(outcome) }
        else if let first, first.session == obd.sessionID, obd.isConnected {
            if let latest, let result = try? latest.text(previous: first) { lines.append(result) }
            else if let result = try? first.text() { lines.append(result) }
        }
        if !notes.isEmpty { lines.append("Заметки пользователя\n" + notes) }
        return lines.joined(separator: "\n\n")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Раздел", selection: $section) {
                    ForEach(ServiceArea.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
                }.pickerStyle(.menu).disabled(running).proField()
                Text(section.detail).font(.subheadline).foregroundStyle(Theme.text2)
                if section == .identity {
                    Button("Прочитать идентификаторы OBD-II") {
                        let id = obd.sessionID
                        running = true; identityText = ""; message = ""
                        calibration = nil; storedRecord = nil; capturedKey = nil
                        let key = vehicleKey
                        Task { @MainActor in
                            defer { running = false }
                            guard id == obd.sessionID, obd.isConnected else { return }
                            obd.stopLive()
                            do {
                                if let proto = obd.observedStandardProtocolCode,
                                   ELMProtocol(rawValue: proto)?.isStandardOBDCAN == true {
                                    let item = try await obd.readCANCalibrationRecord()
                                    guard id == obd.sessionID, obd.isConnected, key == vehicleKey else { return }
                                    calibration = item
                                    capturedKey = key
                                    identityText = ["04","06","0A"].map { code in
                                        let label = code == "04" ? "CAL ID" : (code == "06" ? "CVN" : "Имя блока")
                                        let values = item.groups[code]?.joined(separator: ", ") ?? "нет подтверждённого ответа"
                                        return label + " · " + values
                                    }.joined(separator: "\n")
                                    if let key, let data = UserDefaults.standard.data(forKey: key) {
                                        do { storedRecord = try CalibrationRecord.restore(data) }
                                        catch { message = "Сохранённая запись повреждена. Сравнение пропущено." }
                                    }
                                } else {
                                    let result = try await obd.readCalibrationInfo()
                                    guard id == obd.sessionID, obd.isConnected else { return }
                                    identityText = result.map { $0.title + " · " + $0.value }.joined(separator: "\n")
                                    if result.isEmpty { message = "Нет подтверждённых идентификаторов OBD-II." }
                                }
                            } catch { message = "Не удалось прочитать идентификаторы." }
                        }
                    }.disabled(!obd.isConnected || obd.isWorking || running)
                    if !identityText.isEmpty { Text(identityText).font(.footnote).textSelection(.enabled) }
                    if calibration != nil { calibrationPanel }
                }
                if section == .maintenance {
                    NavigationLink("Проверить мониторы готовности") { ReadinessView() }
                }
                if section.offline { comparison } else { observations }
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(Theme.warn) }
                TextField("Заметки для отчёта", text: $notes, axis: .vertical).proField()
                if section.offline ? !outcome.isEmpty : ((first != nil || !identityText.isEmpty) && obd.isConnected) {
                    ShareLink(item: report) { Label("Поделиться отчётом", systemImage: "square.and.arrow.up") }
                }
            }.padding(18)
        }
        .background(AppBackground())
        .navigationTitle("Сервис Professional")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: section) { _ in
            calibration = nil; storedRecord = nil; capturedKey = nil
            first = nil; latest = nil; identityText = ""; notes = ""; original = ""; revised = ""; outcome = ""; message = ""
        }
        .onChange(of: obd.sessionID) { _ in
            calibration = nil; storedRecord = nil; capturedKey = nil
            first = nil; latest = nil; identityText = ""
            if !section.offline { message = "Сеанс изменился. Сделайте новый замер."; notes = "" }
        }
    }

    private var calibrationPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let key = capturedKey, key == vehicleKey, let current = calibration {
                if let storedRecord {
                    Text("Сохранено · " + storedRecord.time.formatted(date: .abbreviated, time: .standard))
                    if let difference { Text(difference).textSelection(.enabled) }
                }
                Text("Сохраняется на iPhone для повторного сравнения по VIN. В отчёт может входить идентификатор калибровки.")
                    .foregroundStyle(Theme.text2)
                Button(storedRecord == nil ? "Сохранить для сравнения" : "Заменить исходную запись") { confirmSave = true }
                    .confirmationDialog("Сохранить текущие идентификаторы вместо предыдущих?", isPresented: $confirmSave, titleVisibility: .visible) {
                        Button("Сохранить") {
                            guard key == vehicleKey, capturedKey == key, current == calibration,
                                  let bytes = try? JSONEncoder().encode(current) else { return }
                            UserDefaults.standard.set(bytes, forKey: key)
                            storedRecord = current
                            message = "Запись сохранена на iPhone."
                        }
                        Button("Отмена", role: .cancel) {}
                    }
                if storedRecord != nil {
                    Button("Удалить сохранённую запись", role: .destructive) { confirmDelete = true }
                        .confirmationDialog("Удалить запись этого автомобиля?", isPresented: $confirmDelete, titleVisibility: .visible) {
                            Button("Удалить", role: .destructive) {
                                guard key == vehicleKey, capturedKey == key else { return }
                                UserDefaults.standard.removeObject(forKey: key)
                                storedRecord = nil
                                message = ""
                            }
                            Button("Отмена", role: .cancel) {}
                        }
                }
            } else { Text("Для сохранения и сравнения нужен VIN текущего подключения.") }
        }.font(.footnote).proCard()
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("HEX · до 4096 байт. В отчёт попадут только количество и позиции различий и ваши заметки.").font(.caption)
            TextField("Исходные данные", text: $original, axis: .vertical)
                .lineLimit(2...5).proField().onChange(of: original) { _ in outcome = ""; message = "" }
            TextField("Повторная выгрузка", text: $revised, axis: .vertical)
                .lineLimit(2...5).proField().onChange(of: revised) { _ in outcome = ""; message = "" }
            Button("Сравнить локально") {
                do { outcome = try ConfigurationDifference(before: original, after: revised).text; message = "" }
                catch ConfigurationDifference.Failure.length { message = "Длина выгрузок различается. Проверьте формат." }
                catch { message = "Введите пары шестнадцатеричных цифр без префиксов, с пробелами или слитно." }
            }.buttonStyle(.borderedProminent)
            if !outcome.isEmpty { Text(outcome).font(.footnote).textSelection(.enabled) }
        }.autocorrectionDisabled().proCard()
    }

    private var observations: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Два замера в одном подключении").font(.headline)
            Text("Только чтение на стоящем автомобиле. Опрос датчиков в реальном времени будет остановлен.").font(.caption)
            if !obd.isConnected { Text("Подключите адаптер во вкладке «Авто».").foregroundStyle(Theme.warn) }
            Button(first == nil ? "Первый замер" : "Повторить и сравнить") {
                let id = obd.sessionID
                message = ""; running = true; latest = nil
                Task { @MainActor in
                    defer { running = false }
                    guard id == obd.sessionID else { return }
                    do {
                        let sample = try await obd.serviceObservation()
                        guard sample.session == obd.sessionID, obd.isConnected else { return }
                        if let first {
                            _ = try sample.text(previous: first)
                            latest = sample
                        } else { first = sample }
                    } catch {
                        message = "Замер не получен. Проверьте соединение и однозначность ответов OBD-II."
                    }
                }
            }.buttonStyle(.borderedProminent).disabled(!obd.isConnected || obd.isWorking || running)
            if running { ProgressView() }
            if let sample = first, sample.session == obd.sessionID, obd.isConnected {
                Text((try? (latest ?? sample).text(previous: latest == nil ? nil : sample)) ?? "Повторите замер")
                    .font(.footnote).textSelection(.enabled)
                Button("Начать заново") { first = nil; latest = nil; message = "" }.disabled(running)
            }
        }.proCard()
    }
}

struct DiagnosticComparisonCard: View {
    let records: [DiagnosticScanRecord]
    @State private var selected: UUID?
    private var latest: DiagnosticScanRecord? { records.first }
    private var choices: [DiagnosticScanRecord] {
        guard let newest = latest, newest.confirmedModes?.contains(3) == true,
              let id = try? VINCatalogLookup.normalizedVIN(newest.vin), Set(id).count > 1 else { return [] }
        return records.dropFirst().filter {
            $0.date < newest.date && $0.confirmedModes?.contains(3) == true &&
                (try? VINCatalogLookup.normalizedVIN($0.vin)) == id
        }
    }
    private var baseline: DiagnosticScanRecord? {
        choices.first(where: { $0.id == selected }) ?? choices.first
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Динамика ошибок", systemImage: "arrow.left.arrow.right").font(.headline)
            if let newest = latest, let old = baseline,
               let report = try? DiagnosticReview.compare(old.snapshot, newest.snapshot) {
                Text("Последний опрос · " + newest.date.formatted(date: .abbreviated, time: .standard))
                    .font(.subheadline)
                Menu {
                    ForEach(choices) { record in
                        Button(record.date.formatted(date: .abbreviated, time: .standard)) { selected = record.id }
                    }
                } label: {
                    Label("Сравнить с " + old.date.formatted(date: .abbreviated, time: .standard),
                          systemImage: "calendar")
                }
                DisclosureGroup("Изменения по трём режимам") {
                    Text(report).font(.footnote).textSelection(.enabled).padding(.top, 6)
                }
                ShareLink(item: report) { Label("Поделиться без VIN", systemImage: "square.and.arrow.up") }
            } else {
                Text("Нужны два опроса с одинаковым VIN и подтверждённым режимом 03. В старых записях режимы не фиксировались.")
                    .font(.caption).foregroundStyle(Theme.text2)
            }
        }.proCard()
    }
}
