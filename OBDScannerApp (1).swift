//
//  OBDScannerApp.swift
//  Диагностика автомобиля через OBD-II (ELM327) для iPhone
//
//  Поддерживает: Bluetooth LE адаптеры и Wi-Fi адаптеры ELM327.
//  iOS 16+, SwiftUI. Внешних библиотек не нужно.
//

import SwiftUI
import Charts
import CoreBluetooth
import Network
import UIKit
import UserNotifications

// MARK: - Точка входа

@main
struct OBDScannerApp: App {
    @StateObject private var obd = OBDService()
    @StateObject private var kit = ServiceKit()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(obd)
                .environmentObject(kit)
                .preferredColorScheme(.dark)
        }
    }
}

// MARK: - Ошибки

enum OBDError: LocalizedError {
    case message(String)
    case timeout
    case notConnected

    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        case .timeout: return "Адаптер не ответил вовремя."
        case .notConnected: return "Нет соединения с адаптером."
        }
    }
}

// MARK: - Модели

enum Severity: Int, Comparable {
    case info = 0, warning, critical

    static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .info: return "Не срочно"
        case .warning: return "Требует внимания"
        case .critical: return "Опасно: не продолжайте поездку"
        }
    }
    var icon: String {
        switch self {
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        }
    }
    var color: Color {
        switch self {
        case .info: return Theme.ok
        case .warning: return Theme.warn
        case .critical: return Theme.bad
        }
    }
}

enum DTCKind: String, CaseIterable, Identifiable, Codable {
    case stored, pending, permanent
    var id: String { rawValue }
    var title: String {
        switch self {
        case .stored: return "Сохранённые ошибки"
        case .pending: return "Ожидающие ошибки"
        case .permanent: return "Постоянные ошибки"
        }
    }
    var hint: String {
        switch self {
        case .stored: return "Подтверждённые неисправности, из-за них обычно горит Check Engine."
        case .pending: return "Замечены один раз, ещё не подтверждены. Могут пропасть сами."
        case .permanent: return "Нельзя стереть сканером — исчезнут сами после устранения причины и проверки ЭБУ."
        }
    }
}

struct DTCInfo {
    let title: String
    let severity: Severity
    let causes: [String]
    let fixes: [String]
}

struct DTC: Identifiable {
    let code: String
    let kind: DTCKind
    var id: String { kind.rawValue + code }
    var info: DTCInfo { DTCDatabase.info(for: code) }
}

struct DiagnosticScanRecord: Identifiable, Codable {
    let id: UUID
    let date: Date
    let vin: String
    let milOn: Bool
    let codes: [DiagnosticCodeRecord]

    var issueCount: Int { codes.count }
    var summary: String {
        codes.isEmpty ? "Ошибок не обнаружено" : codes.map(\.code).joined(separator: ", ")
    }
}

struct DiagnosticCodeRecord: Codable, Identifiable {
    var id: String { kind.rawValue + code }
    let code: String
    let kind: DTCKind
}

struct BLEDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    var rssi: Int

    /// Название BLE-устройства — только подсказка, а не подтверждение модели адаптера.
    var adapterHint: String {
        let value = name.lowercased()
        if value.contains("rokodil") || value.contains("scanx") {
            return "Возможно, Rokodil SCANX · ELM327 BLE"
        }
        if value.contains("elm") || value.contains("obd") || value.contains("obdii") {
            return "Похоже на OBD-II адаптер · модель не подтверждена"
        }
        return "Bluetooth LE устройство · тип не определён"
    }
}

enum LinkKind: String, CaseIterable, Identifiable {
    case ble = "Bluetooth LE"
    case wifi = "Wi-Fi"
    var id: String { rawValue }
}

struct FreezeFrameItem: Identifiable {
    let pid: UInt8
    let title: String
    let value: Double
    let unit: String
    var id: UInt8 { pid }
}


struct OBDPIDCapability: Identifiable {
    let pid: UInt8
    let name: String
    let unit: String
    var id: UInt8 { pid }
}

struct LiveSample: Identifiable {
    let id = UUID()
    let pid: UInt8
    let date: Date
    let value: Double
}

struct LivePID: Identifiable {
    let pid: UInt8
    let name: String
    let unit: String
    let icon: String
    let decimals: Int
    let decode: ([UInt8]) -> Double?
    var id: UInt8 { pid }

    static let all: [LivePID] = [
        LivePID(pid: 0x0C, name: "Обороты", unit: "об/мин", icon: "gauge", decimals: 0,
                decode: { $0.count > 1 ? (Double($0[0]) * 256 + Double($0[1])) / 4 : nil }),
        LivePID(pid: 0x0D, name: "Скорость", unit: "км/ч", icon: "speedometer", decimals: 0,
                decode: { $0.count > 0 ? Double($0[0]) : nil }),
        LivePID(pid: 0x05, name: "Температура ОЖ", unit: "°C", icon: "thermometer.medium", decimals: 0,
                decode: { $0.count > 0 ? Double($0[0]) - 40 : nil }),
        LivePID(pid: 0x5C, name: "Температура масла", unit: "°C", icon: "drop.fill", decimals: 0,
                decode: { $0.count > 0 ? Double($0[0]) - 40 : nil }),
        LivePID(pid: 0x0F, name: "Темп. впуска", unit: "°C", icon: "wind", decimals: 0,
                decode: { $0.count > 0 ? Double($0[0]) - 40 : nil }),
        LivePID(pid: 0x04, name: "Нагрузка двигателя", unit: "%", icon: "engine.combustion", decimals: 0,
                decode: { $0.count > 0 ? Double($0[0]) * 100 / 255 : nil }),
        LivePID(pid: 0x11, name: "Дроссель", unit: "%", icon: "slider.horizontal.3", decimals: 0,
                decode: { $0.count > 0 ? Double($0[0]) * 100 / 255 : nil }),
        LivePID(pid: 0x0B, name: "Давление во впуске", unit: "кПа", icon: "arrow.down.to.line", decimals: 0,
                decode: { $0.count > 0 ? Double($0[0]) : nil }),
        LivePID(pid: 0x10, name: "Расход воздуха (MAF)", unit: "г/с", icon: "fan", decimals: 1,
                decode: { $0.count > 1 ? (Double($0[0]) * 256 + Double($0[1])) / 100 : nil }),
        LivePID(pid: 0x06, name: "Кор. смеси краткоср.", unit: "%", icon: "plusminus", decimals: 1,
                decode: { $0.count > 0 ? (Double($0[0]) - 128) * 100 / 128 : nil }),
        LivePID(pid: 0x07, name: "Кор. смеси долгоср.", unit: "%", icon: "plusminus.circle", decimals: 1,
                decode: { $0.count > 0 ? (Double($0[0]) - 128) * 100 / 128 : nil }),
        LivePID(pid: 0x2F, name: "Уровень топлива", unit: "%", icon: "fuelpump.fill", decimals: 0,
                decode: { $0.count > 0 ? Double($0[0]) * 100 / 255 : nil }),
        LivePID(pid: 0x42, name: "Напряжение бортсети", unit: "В", icon: "bolt.fill", decimals: 1,
                decode: { $0.count > 1 ? (Double($0[0]) * 256 + Double($0[1])) / 1000 : nil }),
    ]
}

// MARK: - Транспорт (Bluetooth LE / Wi-Fi)

protocol OBDTransport: AnyObject {
    var onReceive: ((String) -> Void)? { get set }
    var onClosed: (() -> Void)? { get set }
    func send(_ text: String)
    func close()
}

/// Bluetooth Low Energy. Классические (не-LE) ELM327 адаптеры iPhone НЕ поддерживает.
final class BLETransport: NSObject, ObservableObject, OBDTransport, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var devices: [BLEDevice] = []
    @Published var isScanning = false
    @Published var btMessage = "Проверка Bluetooth…"

    var onReceive: ((String) -> Void)?
    var onClosed: (() -> Void)?

    private var central: CBCentralManager!
    private var found: [UUID: CBPeripheral] = [:]
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?
    private var candidatePairs: [(CBCharacteristic, CBCharacteristic, Int)] = []
    private var scanID = UUID()
    private var connectID = UUID()
    private var pendingWrites: [Data] = []
    private var waitingForWrite = false
    private var servicesLeft = 0
    private var ready = false
    private var completion: ((Result<Void, Error>) -> Void)?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // Поиск
    func startScan() {
        guard central.state == .poweredOn else {
            btMessage = central.state == .poweredOff
                ? "Включите Bluetooth на iPhone"
                : "Bluetooth ещё не готов. Подождите и повторите поиск."
            return
        }
        stopScan()
        let id = scanID
        devices = []
        found = [:]
        btMessage = "Ищем BLE-адаптеры. Для vLinker MS нужен режим BLE+BT."
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        isScanning = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, self.isScanning, self.scanID == id else { return }
            self.stopScan()
            self.btMessage = self.devices.isEmpty
                ? "BLE-устройства не найдены. Проверьте режим BLE+BT и повторите поиск."
                : "Найдено устройств: \(self.devices.count). Выберите свой OBD-II адаптер."
        }
    }

    func stopScan() {
        scanID = UUID()
        central.stopScan()
        isScanning = false
    }

    // Подключение
    func connect(_ id: UUID, completion: @escaping (Result<Void, Error>) -> Void) {
        guard central.state == .poweredOn else {
            completion(.failure(OBDError.message("Bluetooth недоступен. Проверьте настройки iPhone.")))
            return
        }
        guard let p = found[id] else {
            completion(.failure(OBDError.message("Устройство не найдено. Повторите поиск.")))
            return
        }
        guard p.state == .disconnected else {
            completion(.failure(OBDError.message("Дождитесь отключения адаптера и повторите попытку.")))
            return
        }
        stopScan()
        let attempt = UUID()
        connectID = attempt
        self.completion = completion
        peripheral = p
        p.delegate = self
        writeChar = nil; notifyChar = nil
        candidatePairs = []
        servicesLeft = 0
        ready = false
        central.connect(p, options: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.connectID == attempt else { return }
            self.finish(.failure(OBDError.message("Не удалось открыть BLE-канал. Проверьте режим адаптера и повторите поиск.")))
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        guard let callback = completion else { return }
        completion = nil
        switch result {
        case .success:
            ready = true
            btMessage = "BLE-канал открыт"
        case .failure:
            close()
            btMessage = "Не удалось открыть BLE-канал"
        }
        callback(result)
    }

    private func lostConnection() {
        if completion != nil {
            finish(.failure(OBDError.message("Связь с Bluetooth-адаптером потеряна.")))
        } else if peripheral != nil {
            let callback = onClosed
            close()
            callback?()
        }
    }

    // OBDTransport
    func send(_ text: String) {
        guard ready, let p = peripheral, let c = writeChar,
              let data = text.data(using: .utf8) else { return }
        let type: CBCharacteristicWriteType = c.properties.contains(.write) ? .withResponse : .withoutResponse
        let chunk = max(1, p.maximumWriteValueLength(for: type))
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunk, data.count)
            pendingWrites.append(data.subdata(in: offset..<end))
            offset = end
        }
        flushWrites()
    }

    private func flushWrites() {
        guard ready, let p = peripheral, let c = writeChar else { return }
        if c.properties.contains(.write) {
            guard !waitingForWrite, !pendingWrites.isEmpty else { return }
            waitingForWrite = true
            p.writeValue(pendingWrites.removeFirst(), for: c, type: .withResponse)
        } else {
            while !pendingWrites.isEmpty, p.canSendWriteWithoutResponse {
                p.writeValue(pendingWrites.removeFirst(), for: c, type: .withoutResponse)
            }
        }
    }

    func close() {
        connectID = UUID()
        let p = peripheral
        peripheral = nil
        completion = nil
        ready = false
        writeChar = nil; notifyChar = nil
        candidatePairs = []
        pendingWrites = []
        waitingForWrite = false
        if let p { central.cancelPeripheralConnection(p) }
    }

    // CBCentralManagerDelegate
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: btMessage = "Bluetooth включён"
        case .poweredOff: btMessage = "Включите Bluetooth в настройках iPhone"
        case .unauthorized: btMessage = "Нет доступа к Bluetooth. Разрешите в Настройки → Приложения → это приложение"
        case .unsupported: btMessage = "Bluetooth LE не поддерживается"
        default: btMessage = "Bluetooth недоступен"
        }
        if central.state != .poweredOn {
            stopScan()
            lostConnection()
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard isScanning else { return }
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let resolvedName = advertisedName ?? peripheral.name
        // Некоторые BLE-адаптеры не передают имя в advertisement.
        // Показываем и такие устройства, чтобы пользователь мог проверить подключение.
        let name = (resolvedName?.isEmpty == false)
            ? resolvedName!
            : "BLE устройство · \(peripheral.identifier.uuidString.prefix(4))"
        found[peripheral.identifier] = peripheral
        let dev = BLEDevice(id: peripheral.identifier, name: name, rssi: RSSI.intValue)
        if let i = devices.firstIndex(where: { $0.id == dev.id }) { devices[i] = dev } else { devices.append(dev) }
        devices.sort { $0.rssi > $1.rssi }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard self.peripheral === peripheral, completion != nil else { return }
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard self.peripheral === peripheral else { return }
        finish(.failure(error ?? OBDError.message("Ошибка подключения")))
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard self.peripheral === peripheral, peripheral.state == .disconnected else { return }
        lostConnection()
    }

    // CBPeripheralDelegate
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard self.peripheral === peripheral, completion != nil else { return }
        if let error { finish(.failure(error)); return }
        guard let services = peripheral.services, !services.isEmpty else {
            finish(.failure(OBDError.message("У устройства нет сервисов. Это точно OBD-адаптер с Bluetooth LE?")))
            return
        }
        servicesLeft = services.count
        for s in services { peripheral.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard self.peripheral === peripheral, completion != nil, servicesLeft > 0 else { return }
        servicesLeft -= 1
        let standard = ["1800", "1801", "180A", "180F"]
        if error == nil, !standard.contains(service.uuid.uuidString) {
            let characteristics = service.characteristics ?? []
            let writes = characteristics.filter { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }
            let notifications = characteristics.filter { $0.properties.contains(.notify) || $0.properties.contains(.indicate) }
            for w in writes {
                for n in notifications {
                    let uuid = service.uuid.uuidString.uppercased()
                    var score = ["FFF0", "FFE0", "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"].contains(uuid) ? 10 : 0
                    if w.uuid.uuidString.hasPrefix("6E400002") && n.uuid.uuidString.hasPrefix("6E400003") { score += 20 }
                    if w !== n { score += 1 }
                    candidatePairs.append((w, n, score))
                }
            }
        }
        guard servicesLeft == 0 else { return }
        guard let pair = candidatePairs.max(by: { $0.2 < $1.2 }) else {
            finish(.failure(OBDError.message("Не найден BLE-сервис с каналами записи и уведомлений. Проверьте совместимость адаптера.")))
            return
        }
        writeChar = pair.0; notifyChar = pair.1
        peripheral.setNotifyValue(true, for: pair.1)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard self.peripheral === peripheral, characteristic === notifyChar else { return }
        if let error { finish(.failure(error)); return }
        if characteristic.isNotifying {
            finish(.success(()))
        } else {
            lostConnection()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard self.peripheral === peripheral, ready, characteristic === notifyChar, error == nil,
              let data = characteristic.value, !data.isEmpty else { return }
        onReceive?(String(decoding: data, as: UTF8.self))
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard self.peripheral === peripheral, characteristic === writeChar else { return }
        waitingForWrite = false
        if error != nil { lostConnection(); return }
        flushWrites()
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        guard self.peripheral === peripheral else { return }
        flushWrites()
    }
}

/// Wi-Fi адаптер (обычно 192.168.0.10, порт 35000). Сначала подключите iPhone к Wi-Fi сети адаптера.
final class WiFiTransport: OBDTransport {
    var onReceive: ((String) -> Void)?
    var onClosed: (() -> Void)?
    private var connection: NWConnection?
    private var completion: ((Result<Void, Error>) -> Void)?

    func connect(host: String, port: UInt16, completion: @escaping (Result<Void, Error>) -> Void) {
        guard port > 0, let p = NWEndpoint.Port(rawValue: port) else {
            completion(.failure(OBDError.message("Неверный TCP-порт")))
            return
        }
        let c = NWConnection(host: NWEndpoint.Host(host), port: p, using: .tcp)
        connection = c
        self.completion = completion
        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self, let c, self.connection === c else { return }
            switch state {
            case .ready:
                guard let callback = self.completion else { return }
                self.completion = nil
                callback(.success(()))
                self.receiveLoop(c)
            case .failed(let error):
                self.connectionLost(error)
            case .cancelled:
                self.connectionLost(OBDError.notConnected)
            default: break
            }
        }
        c.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self, weak c] in
            guard let self, let c, self.connection === c, self.completion != nil else { return }
            self.connectionLost(OBDError.message("Таймаут Wi-Fi. Проверьте сеть адаптера, IP, порт и разрешение локальной сети."))
        }
    }

    private func receiveLoop(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self, weak c] data, _, isComplete, error in
            guard let self, let c, self.connection === c else { return }
            if let data, !data.isEmpty { self.onReceive?(String(decoding: data, as: UTF8.self)) }
            if error != nil || isComplete {
                self.connectionLost(error.map { $0 as Error } ?? OBDError.notConnected)
                return
            }
            self.receiveLoop(c)
        }
    }

    private func connectionLost(_ error: Error) {
        let callback = completion
        let closed = onClosed
        close()
        if let callback { callback(.failure(error)) } else { closed?() }
    }

    func send(_ text: String) {
        guard let c = connection else { return }
        c.send(content: text.data(using: .utf8), completion: .contentProcessed { [weak self, weak c] error in
            guard let self, let c, self.connection === c, let error else { return }
            self.connectionLost(error)
        })
    }

    func close() {
        let c = connection
        connection = nil
        completion = nil
        c?.stateUpdateHandler = nil
        c?.cancel()
    }
}

// MARK: - Сервис работы с ELM327 / OBD-II

@MainActor
final class OBDService: ObservableObject {
    let ble = BLETransport()

    @Published var status = "Не подключено"
    @Published var isConnected = false
    @Published var isConnecting = false
    @Published var isWorking = false
    @Published var protocolName = ""
    @Published var connectedAdapterName = ""
    @Published var vin = ""
    @Published var log: [String] = []

    @Published var milOn = false
    @Published var reportedCount = 0
    @Published var codes: [DTC] = []
    @Published var hasScanned = false
    @Published var scanHistory: [DiagnosticScanRecord] = []
    @Published var lastError: String?
    @Published var infoMessage: String?

    @Published var liveRunning = false
    @Published var liveValues: [UInt8: Double] = [:]
    @Published var liveSamples: [LiveSample] = []
    @Published var freezeFrame: [FreezeFrameItem] = []
    @Published var supportedOBDPIDs: [OBDPIDCapability] = []

    @Published private(set) var linkKind: LinkKind?
    private var transport: OBDTransport?
    private var sessionID = UUID()
    private var sessionTask: Task<Void, Never>?
    @TaskLocal private static var commandSession: UUID?
    private var isCAN = false
    private var buffer = ""
    private var waiter: CheckedContinuation<String, Error>?
    private var timeoutTask: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?
    private var unsupported = Set<UInt8>()
    private var busy = false
    private let scanHistoryKey = "obdscanner.diagnostic.history"

    init() {
        if let data = UserDefaults.standard.data(forKey: scanHistoryKey),
           let saved = try? JSONDecoder().decode([DiagnosticScanRecord].self, from: data) {
            scanHistory = saved
        }
    }

    private func saveScanHistory() {
        if let data = try? JSONEncoder().encode(scanHistory) {
            UserDefaults.standard.set(data, forKey: scanHistoryKey)
        }
    }

    // MARK: Подключение

    func connectBLE(_ device: BLEDevice) {
        guard !isConnecting, !isConnected, !busy, !isWorking else { return }
        let id = beginConnection(ble, kind: .ble, status: "Подключение к \(device.name)…")
        ble.connect(device.id) { [weak self] result in
            Task { @MainActor in
                guard let self, self.sessionID == id else { return }
                switch result {
                case .success: self.startSession(name: device.name, id: id)
                case .failure(let e): self.failConnect(e.localizedDescription, id: id)
                }
            }
        }
    }

    func connectWiFi(host: String, port: UInt16) {
        guard !isConnecting, !isConnected, !busy, !isWorking else { return }
        let address = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty, !address.contains(where: { $0.isWhitespace }), port > 0 else {
            status = "Укажите корректный IP или имя хоста и TCP-порт (1–65535)."
            return
        }
        let w = WiFiTransport()
        let id = beginConnection(w, kind: .wifi, status: "Подключение к \(address):\(port)…")
        w.connect(host: address, port: port) { [weak self] result in
            Task { @MainActor in
                guard let self, self.sessionID == id else { return }
                switch result {
                case .success: self.startSession(name: "Wi-Fi · \(address):\(port)", id: id)
                case .failure(let e): self.failConnect(e.localizedDescription, id: id)
                }
            }
        }
    }

    private func beginConnection(_ t: OBDTransport, kind: LinkKind, status message: String) -> UUID {
        disconnect()
        let id = sessionID
        transport = t
        linkKind = kind
        isConnecting = true
        status = message
        t.onReceive = { [weak self] text in
            Task { @MainActor in
                guard let self, self.sessionID == id else { return }
                self.handleIncoming(text)
            }
        }
        t.onClosed = { [weak self] in
            Task { @MainActor in
                self?.failConnect("Соединение с адаптером потеряно. Подключитесь снова.", id: id)
            }
        }
        return id
    }

    private func startSession(name: String, id: UUID) {
        guard sessionID == id, transport != nil else { return }
        connectedAdapterName = name
        status = "Адаптер найден. Проверяем ответ автомобиля…"
        sessionTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await Self.$commandSession.withValue(id) { try await self.initialize() }
                guard self.sessionID == id, !Task.isCancelled else { return }
                self.isConnected = true
                self.isConnecting = false
                self.status = "Подключено: \(name)"
            } catch {
                self.failConnect(error.localizedDescription, id: id)
            }
        }
    }

    private func failConnect(_ message: String, id: UUID) {
        guard sessionID == id else { return }
        disconnect()
        status = message
        addLog("✗ \(message)")
    }

    func disconnect() {
        sessionID = UUID()
        sessionTask?.cancel()
        sessionTask = nil
        stopLive()
        ble.stopScan()
        let t = transport
        transport = nil
        t?.onReceive = nil
        t?.onClosed = nil
        t?.close()
        finish(.failure(OBDError.notConnected))
        buffer = ""
        isConnected = false
        isConnecting = false
        linkKind = nil
        isCAN = false
        protocolName = ""
        connectedAdapterName = ""
        vin = ""
        liveValues = [:]
        liveSamples = []
        supportedOBDPIDs = []
        unsupported = []
        freezeFrame = []
        codes = []
        milOn = false
        reportedCount = 0
        hasScanned = false
        lastError = nil
        infoMessage = nil
        status = "Не подключено"
    }

    // MARK: Обмен командами

    private func addLog(_ s: String) {
        log.append(s)
        if log.count > 150 { log.removeFirst(log.count - 150) }
    }

    private func command(_ cmd: String, timeout: Double = 5) async throws -> String {
        try Task.checkCancellation()
        guard let transport, Self.commandSession == sessionID else { throw OBDError.notConnected }
        guard waiter == nil else { throw OBDError.message("Предыдущая команда ещё выполняется.") }
        let id = sessionID
        buffer = ""
        let response: String = try await withCheckedThrowingContinuation { cont in
            waiter = cont
            addLog("→ \(cmd)")
            timeoutTask?.cancel()
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard !Task.isCancelled, let self, self.sessionID == id else { return }
                // Без завершающего prompt поздний ответ нельзя сопоставить с новой командой.
                self.finish(.failure(OBDError.timeout))
                self.failConnect("Адаптер не завершил обмен. Подключитесь снова.", id: id)
            }
            transport.send(cmd + "\r")
        }
        try Task.checkCancellation()
        guard sessionID == id else { throw OBDError.notConnected }
        return response
    }

    private func handleIncoming(_ text: String) {
        guard waiter != nil else { return }
        buffer += text
        if buffer.count > 65536 {
            failConnect("Получен слишком длинный ответ адаптера. Подключитесь снова.", id: sessionID)
            return
        }
        if let prompt = buffer.firstIndex(of: ">") {
            let resp = String(buffer[..<prompt])
            buffer = ""
            let oneLine = resp.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
            addLog("← \(oneLine.trimmingCharacters(in: .whitespaces))")
            finish(.success(resp))
        }
    }

    private func finish(_ r: Result<String, Error>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        guard let w = waiter else { return }
        waiter = nil
        switch r {
        case .success(let s): w.resume(returning: s)
        case .failure(let e): w.resume(throwing: e)
        }
    }

    private func exclusive<T>(_ body: () async throws -> T) async throws -> T {
        let id = sessionID
        while busy { try await Task.sleep(nanoseconds: 50_000_000) }
        try Task.checkCancellation()
        guard isConnected, sessionID == id else { throw OBDError.notConnected }
        busy = true
        defer { busy = false }
        let result = try await Self.$commandSession.withValue(id) { try await body() }
        guard sessionID == id else { throw OBDError.notConnected }
        return result
    }

    // MARK: Разбор ответов

    private func cleanLines(_ raw: String) -> [String] {
        raw.components(separatedBy: CharacterSet(charactersIn: "\r\n"))
            .map { $0.replacingOccurrences(of: " ", with: "").uppercased() }
            .filter { !$0.isEmpty && $0.allSatisfy { $0.isHexDigit || $0 == ":" } }
    }

    private func bytes(fromHex s: String) -> [UInt8] {
        guard s.count.isMultiple(of: 2), !s.isEmpty else { return [] }
        var out: [UInt8] = []
        var idx = s.startIndex
        while idx < s.endIndex {
            let next = s.index(idx, offsetBy: 2, limitedBy: s.endIndex) ?? s.endIndex
            guard let b = UInt8(s[idx..<next], radix: 16) else { return [] }
            out.append(b)
            idx = next
        }
        return out
    }

    /// Превращает ответ адаптера в список «полезных нагрузок» (по одной на ЭБУ).
    private func payloads(from raw: String) -> [[UInt8]] {
        let lines = cleanLines(raw)
        var result: [[UInt8]] = []
        var multi: String?
        var i = 0
        while i < lines.count {
            let l = lines[i]
            if let colon = l.firstIndex(of: ":") {
                if l.hasPrefix("0:"), let m = multi { result.append(bytes(fromHex: m)); multi = nil }
                multi = (multi ?? "") + String(l[l.index(after: colon)...])
            } else {
                if let m = multi { result.append(bytes(fromHex: m)); multi = nil }
                let nextHasColon = i + 1 < lines.count && lines[i + 1].contains(":")
                if !(nextHasColon && l.count <= 3) { result.append(bytes(fromHex: l)) }
            }
            i += 1
        }
        if let m = multi { result.append(bytes(fromHex: m)) }
        return result
    }

    private func decodeDTC(_ a: UInt8, _ b: UInt8) -> String {
        let letters = ["P", "C", "B", "U"]
        let letter = letters[Int(a >> 6)]
        let digit = (a >> 4) & 0x03
        let n1 = a & 0x0F
        return letter + String(digit) + String(n1, radix: 16, uppercase: true) + String(format: "%02X", b)
    }

    // MARK: Инициализация

    private func initialize() async throws {
        _ = try await command("ATZ", timeout: 8)
        for c in ["ATE0", "ATL0", "ATS0", "ATH0", "ATSP0"] {
            let response = try await command(c)
            guard response.uppercased().components(separatedBy: .whitespacesAndNewlines).contains("OK") else {
                throw OBDError.message("Адаптер не подтвердил команду \(c). Проверьте совместимость ELM327.")
            }
        }
        _ = try await command("ATAT1")

        let r = try await command("0100", timeout: 20)
        if !payloads(from: r).contains(where: { $0.count >= 6 && $0[0] == 0x41 && $0[1] == 0x00 }) {
            throw OBDError.message("Адаптер подключён, но автомобиль не отвечает. Включите зажигание (двигатель можно не заводить) и попробуйте снова.")
        }

        let dpn = try await command("ATDPN")
        var num = dpn.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: " ", with: "").uppercased()
        if num.count == 2, num.hasPrefix("A") { num.removeFirst() }
        isCAN = ["6", "7", "8", "9"].contains(num)

        if let dp = try? await command("ATDP") {
            protocolName = dp.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
                .replacingOccurrences(of: "AUTO, ", with: "").trimmingCharacters(in: .whitespaces)
        }
        if let v = try? await readVIN() {
            try Task.checkCancellation()
            guard Self.commandSession == sessionID else { throw OBDError.notConnected }
            vin = v
        }
    }

    private func readVIN() async throws -> String {
        let raw = try await command("0902", timeout: 8)
        var collected: [UInt8] = []
        for p in payloads(from: raw) where p.count > 3 && p[0] == 0x49 && p[1] == 0x02 {
            collected += p.dropFirst(3)
        }
        let chars = collected.filter { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) }
        let s = String(decoding: chars, as: UTF8.self)
        return s.count >= 17 ? String(s.suffix(17)) : ""
    }

    // MARK: Чтение ошибок

    private func readCodes(mode: UInt8, timeout: Double = 8) async throws -> [String] {
        let raw = try await command(String(format: "%02X", mode), timeout: timeout)
        let responses = payloads(from: raw).filter { $0.first == mode + 0x40 }
        guard !responses.isEmpty else {
            throw OBDError.message("Нет подтверждённого ответа на запрос \(String(format: "%02X", mode)).")
        }
        var result: [String] = []
        for p in responses {
            var data = Array(p.dropFirst())
            if isCAN, !data.isEmpty { data.removeFirst() } // байт «количество ошибок»
            var i = 0
            while i + 1 < data.count {
                let a = data[i], b = data[i + 1]
                i += 2
                if a == 0 && b == 0 { continue }
                let code = decodeDTC(a, b)
                if !result.contains(code) { result.append(code) }
            }
        }
        return result
    }

    func scanCodes() async {
        guard isConnected else { return }
        stopLive()
        isWorking = true
        lastError = nil
        infoMessage = nil
        defer { isWorking = false }
        do {
            try await exclusive {
                let mil = try await command("0101", timeout: 6)
                guard payloads(from: mil).contains(where: { $0.count >= 6 && $0[0] == 0x41 && $0[1] == 0x01 }) else {
                    throw OBDError.message("ЭБУ не подтвердил статус Check Engine.")
                }
                var on = false
                var cnt = 0
                for p in payloads(from: mil) where p.count >= 3 && p[0] == 0x41 && p[1] == 0x01 {
                    if p[2] & 0x80 != 0 { on = true }
                    cnt = max(cnt, Int(p[2] & 0x7F))
                }
                milOn = on
                reportedCount = cnt

                var found: [DTC] = []
                for c in try await readCodes(mode: 0x03) { found.append(DTC(code: c, kind: .stored)) }
                let pending = try? await readCodes(mode: 0x07)
                let permanent = try? await readCodes(mode: 0x0A)
                guard Self.commandSession == sessionID else { throw OBDError.notConnected }
                for c in pending ?? [] { found.append(DTC(code: c, kind: .pending)) }
                for c in permanent ?? [] { found.append(DTC(code: c, kind: .permanent)) }
                if pending == nil || permanent == nil {
                    infoMessage = "Часть режимов DTC не подтверждена ЭБУ. Результат ограничен полученными ответами."
                }
                codes = found
                hasScanned = true
                let record = DiagnosticScanRecord(
                    id: UUID(),
                    date: Date(),
                    vin: vin,
                    milOn: milOn,
                    codes: found.map { DiagnosticCodeRecord(code: $0.code, kind: $0.kind) }
                )
                scanHistory.insert(record, at: 0)
                if scanHistory.count > 50 { scanHistory = Array(scanHistory.prefix(50)) }
                saveScanHistory()
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func clearCodes() async {
        guard isConnected else { return }
        stopLive()
        isWorking = true
        lastError = nil
        infoMessage = nil
        defer { isWorking = false }
        do {
            try await exclusive {
                let r = try await command("04", timeout: 10)
                if payloads(from: r).contains(where: { $0.first == 0x44 }) {
                    codes = []
                    milOn = false
                    reportedCount = 0
                    infoMessage = "Ошибки стёрты. Если причина не устранена, они вернутся после поездки."
                } else {
                    lastError = "Блок управления не подтвердил стирание. Включите зажигание и заглушите двигатель."
                }
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: Живые данные

    func startLive() {
        guard isConnected, !liveRunning, !isWorking else { return }
        liveRunning = true
        unsupported = []
        liveTask = Task { [weak self] in
            while let self, !Task.isCancelled, self.liveRunning {
                for pid in LivePID.all where !self.unsupported.contains(pid.pid) {
                    if Task.isCancelled || !self.liveRunning { break }
                    do {
                        try await self.exclusive { try await self.queryPID(pid) }
                    } catch OBDError.notConnected {
                        self.liveRunning = false
                    } catch {
                        // таймаут — пробуем дальше
                    }
                }
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        }
    }

    func stopLive() {
        liveRunning = false
        liveTask?.cancel()
        liveTask = nil
    }

    private func queryPID(_ pid: LivePID) async throws {
        let raw = try await command(String(format: "01%02X", pid.pid), timeout: 3)
        if let p = payloads(from: raw).first(where: { $0.count >= 3 && $0[0] == 0x41 && $0[1] == pid.pid }) {
            if let v = pid.decode(Array(p.dropFirst(2))) {
                liveValues[pid.pid] = v
                liveSamples.append(LiveSample(pid: pid.pid, date: Date(), value: v))
                if liveSamples.count > 600 { liveSamples.removeFirst(liveSamples.count - 600) }
            }
        } else {
            unsupported.insert(pid.pid)
        }
    }

    // MARK: Freeze Frame (Mode 02, frame 00)
    // MARK: Поддерживаемые стандартные OBD-II PID

    func readSupportedOBDPIDs() async throws {
        guard isConnected else { throw OBDError.notConnected }
        stopLive()
        isWorking = true
        defer { isWorking = false }

        try await exclusive {
            let groups: [(UInt8, String)] = [
                (0x00, "0100"), (0x20, "0120"), (0x40, "0140"),
                (0x60, "0160"), (0x80, "0180")
            ]
            var supported = Set<UInt8>()

            for (base, request) in groups {
                let raw = try await command(request, timeout: 4)
                guard let payload = payloads(from: raw).first(where: {
                    $0.count >= 6 && $0[0] == 0x41 && $0[1] == base
                }) else {
                    if base == 0x00 {
                        throw OBDError.message("ЭБУ не ответил на запрос поддерживаемых PID 0100.")
                    }
                    break
                }

                let bitmap = Array(payload[2...5])
                for index in 0..<32 {
                    let mask = UInt8(1 << (7 - (index % 8)))
                    if bitmap[index / 8] & mask != 0 {
                        let pid = base &+ UInt8(index + 1)
                        supported.insert(pid)
                    }
                }
                if bitmap[3] & 0x01 == 0 { break }
            }

            self.supportedOBDPIDs = LivePID.all
                .filter { supported.contains($0.pid) }
                .map { OBDPIDCapability(pid: $0.pid, name: $0.name, unit: $0.unit) }
        }
        infoMessage = supportedOBDPIDs.isEmpty
            ? "Ответ получен, но среди встроенных датчиков приложения поддерживаемые PID не найдены."
            : "Подтверждена поддержка стандартных PID: \(supportedOBDPIDs.count)."
    }


    func readFreezeFrame() async throws {
        guard isConnected else { throw OBDError.notConnected }
        stopLive()
        isWorking = true
        defer { isWorking = false }
        try await exclusive {
            var items: [FreezeFrameItem] = []
            // Стандартные OBD-II параметры, которые могут присутствовать в стоп-кадре.
            for pid in LivePID.all {
                let request = String(format: "02%02X00", pid.pid)
                guard let raw = try? await command(request, timeout: 4) else { continue }
                for payload in payloads(from: raw) {
                    guard payload.count >= 4, payload[0] == 0x42,
                          payload[1] == pid.pid, payload[2] == 0x00 else { continue }
                    if let value = pid.decode(Array(payload.dropFirst(3))) {
                        items.append(FreezeFrameItem(pid: pid.pid, title: pid.name, value: value, unit: pid.unit))
                    }
                }
            }
            freezeFrame = items
            if items.isEmpty {
                infoMessage = "ЭБУ не предоставил данные Freeze Frame для стандартных PID. Это не означает отсутствие стоп-кадра в производительских блоках."
            } else {
                infoMessage = "Получено параметров Freeze Frame: \(items.count)."
            }
        }
    }

    // MARK: PDF-отчёт диагностики

    func makeDiagnosticPDF() throws -> URL {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("OBD-Scanner-Report-\(Int(Date().timeIntervalSince1970)).pdf")
        let paragraphs = reportText.components(separatedBy: "\n")
        try renderer.writePDF(to: url) { context in
            var y: CGFloat = 48
            context.beginPage()
            let titleAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 20), .foregroundColor: UIColor(red: 0, green: 0.55, blue: 0.68, alpha: 1)]
            let bodyAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.darkText]
            ("OBD SCANNER • DIAGNOSTIC REPORT" as NSString).draw(at: CGPoint(x: 42, y: y), withAttributes: titleAttrs)
            y += 42
            for paragraph in paragraphs {
                let text = paragraph.isEmpty ? " " : paragraph
                let rect = (text as NSString).boundingRect(with: CGSize(width: 510, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: bodyAttrs, context: nil)
                let height = max(14, ceil(rect.height) + 4)
                if y + height > page.height - 48 {
                    context.beginPage()
                    y = 48
                }
                (text as NSString).draw(in: CGRect(x: 42, y: y, width: 510, height: height), withAttributes: bodyAttrs)
                y += height
            }
        }
        return url
    }

    // MARK: Экспорт показаний Live Data

    var liveCSV: String {
        let formatter = ISO8601DateFormatter()
        var rows = ["timestamp,pid,name,value,unit"]
        for sample in liveSamples {
            guard let pid = LivePID.all.first(where: { $0.pid == sample.pid }) else { continue }
            let name = pid.name.replacingOccurrences(of: "\"", with: "\"\"")
            rows.append("\(formatter.string(from: sample.date)),\(String(format: "%02X", sample.pid)),\"\(name)\",\(sample.value),\"\(pid.unit)\"")
        }
        return rows.joined(separator: "\n")
    }

    // MARK: Отчёт

    var reportText: String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        var s = "Отчёт OBD-II диагностики\n\(f.string(from: Date()))\n"
        if !vin.isEmpty { s += "VIN: \(vin)\n" }
        s += "Check Engine: \(milOn ? "включена" : "выключена")\n\n"
        if !hasScanned { s += "Сканирование не выполнено.\n" }
        else if codes.isEmpty { s += "В полученных ответах коды не найдены.\n" }
        if let infoMessage { s += infoMessage + "\n" }
        for c in codes {
            let i = c.info
            s += "• \(c.code) (\(c.kind.title)) — \(i.title)\n"
            s += "  Причины: \(i.causes.joined(separator: "; "))\n"
            s += "  Что делать: \(i.fixes.joined(separator: "; "))\n\n"
        }
        return s
    }
}

// MARK: - Оформление (тема, компоненты)

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

enum Theme {
    // Graphite / red motorsport palette.
    static let bg1 = Color(hex: 0x080808)
    static let bg2 = Color(hex: 0x090909)
    static let accent = Color(hex: 0xF20D0D)
    static let accent2 = Color(hex: 0xB90000)
    static let ok = Color(hex: 0x55D68B)
    static let warn = Color(hex: 0xFFB547)
    static let bad = Color(hex: 0xFF3B30)
    static let card = Color(hex: 0x111111).opacity(0.96)
    static let stroke = Color.white.opacity(0.14)
    static let text2 = Color(hex: 0xA7A7A7)

    static var gradient: LinearGradient {
        LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bg1, Theme.bg2, Theme.bg1], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Theme.accent2.opacity(0.22), .clear], center: .topTrailing, startRadius: 8, endRadius: 430)
            RadialGradient(colors: [Theme.accent.opacity(0.13), .clear], center: .bottomLeading, startRadius: 4, endRadius: 360)
            Canvas { context, size in
                var grid = Path()
                stride(from: 0.0, through: size.width, by: 34).forEach { x in
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                stride(from: 0.0, through: size.height, by: 34).forEach { y in
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(.white.opacity(0.025)), lineWidth: 0.5)
            }
        }
        .ignoresSafeArea()
    }
}

struct CardStyle: ViewModifier {
    var padding: CGFloat
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Color(hex: 0x17243A).opacity(0.94), Color(hex: 0x0B1220).opacity(0.96)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(LinearGradient(colors: [Theme.accent.opacity(0.24), Color.white.opacity(0.055), Theme.accent2.opacity(0.2)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
            .shadow(color: .black.opacity(0.24), radius: 16, y: 9)
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardStyle(padding: padding)) }
}

struct GlowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 17).stroke(Color.white.opacity(0.35), lineWidth: 1))
            .shadow(color: Theme.accent.opacity(configuration.isPressed ? 0.18 : 0.42), radius: configuration.isPressed ? 7 : 20, y: 7)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

struct GhostButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(color.opacity(configuration.isPressed ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(color.opacity(0.35), lineWidth: 1))
    }
}

struct ScreenTitle: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("OBD SCANNER  /  PERFORMANCE").font(.system(size: 9, weight: .heavy)).tracking(2.0).foregroundStyle(Theme.accent)
            Text(text)
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Capsule().fill(Theme.gradient).frame(width: 54, height: 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(Theme.gradient).frame(width: 3, height: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title.uppercased()).font(.system(size: 11, weight: .heavy)).tracking(1.35).foregroundStyle(.white.opacity(0.94))
                if let subtitle {
                    Text(subtitle).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text2)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.top, 5)
    }
}

struct Pill: View {
    let text: String
    let color: Color
    var icon: String? = nil
    var body: some View {
        HStack(spacing: 7) {
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .black)) }
            Text(text)
        }
        .font(.system(size: 10, weight: .heavy)).tracking(0.55)
        .foregroundStyle(color)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(color.opacity(0.13), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.38), lineWidth: 1))
        .shadow(color: color.opacity(0.12), radius: 8)
    }
}

struct InfoRow: View {
    let title: String
    let value: String
    var body: some View {
        HStack {
            Text(title).foregroundStyle(Theme.text2)
            Spacer()
            Text(value).foregroundStyle(.white).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}

/// Круговой индикатор с «разрывом» снизу
struct RingGauge: View {
    let value: Double       // 0...1
    let title: String
    let valueText: String
    let unit: String
    var color: Color = Theme.accent
    var size: CGFloat = 140
    var lineWidth: CGFloat = 12

    var body: some View {
        let v = min(max(value, 0), 1)
        ZStack {
            Circle()
                .trim(from: 0.1, to: 0.9)
                .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(90))
            Circle()
                .trim(from: 0.1, to: 0.1 + 0.8 * v)
                .stroke(LinearGradient(colors: [color.opacity(0.55), color], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(90))
                .shadow(color: color.opacity(0.5), radius: 6)
                .animation(.easeOut(duration: 0.4), value: v)
            VStack(spacing: 0) {
                Text(valueText)
                    .font(.system(size: size * 0.24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(unit).font(.caption2).foregroundStyle(Theme.text2)
            }
            VStack {
                Spacer()
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
            }
            .padding(.bottom, 2)
        }
        .frame(width: size, height: size)
    }
}

struct PulseDot: View {
    let color: Color
    @State private var on = false
    var body: some View {
        Circle().fill(color).frame(width: 8, height: 8)
            .opacity(on ? 0.35 : 1)
            .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { on = true } }
    }
}

// MARK: - Интерфейс

// MARK: - Навигация (плавающая панель вкладок)

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

enum AppTab: String, CaseIterable, Identifiable {
    case connect, live, errors, garage, service
    var id: String { rawValue }
    var title: String {
        switch self {
        case .connect: return "Гараж"
        case .errors: return "Диагностика"
        case .live: return "Датчики"
        case .service: return "Сервис"
        case .garage: return "Авто"
        }
    }
    var icon: String {
        switch self {
        case .connect: return "car.side.fill"
        case .errors: return "stethoscope"
        case .live: return "speedometer"
        case .service: return "wrench.and.screwdriver"
        case .garage: return "car.2.fill"
        }
    }
}

struct RootView: View {
    @State private var tab: AppTab = .connect

    init() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--screenshot-tab"), args.indices.contains(index + 1),
           let selected = AppTab(rawValue: args[index + 1]) {
            _tab = State(initialValue: selected)
        }
        #endif
    }

    var body: some View {
        // Keep the content viewport and the tab bar as separate layout siblings.
        // NavigationStack and ScrollView must never paint underneath the tab bar.
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .connect: ConnectView(selectedTab: $tab)
                case .errors: DiagnosticsView()
                case .live: LiveDataView()
                case .service: ServiceHomeView()
                case .garage: GarageView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            FloatingTabBar(selection: $tab)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { AppBackground() }
    }
}

struct FloatingTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { t in
                Button {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selection = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .symbolRenderingMode(.hierarchical)
                        Text(t.title)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .allowsTightening(true)
                    }
                    .foregroundStyle(selection == t ? Color.white : Theme.text2)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .frame(minHeight: 44)
                    .background {
                        if selection == t {
                            Capsule().fill(Theme.gradient).matchedGeometryEffect(id: "pill", in: ns)
                        }
                    }
                }
            }
        }
        .padding(7)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(LinearGradient(colors: [Theme.accent.opacity(0.34), Color.white.opacity(0.08), Theme.accent2.opacity(0.28)], startPoint: .leading, endPoint: .trailing), lineWidth: 1))
        .shadow(color: Theme.accent.opacity(0.08), radius: 18, y: 0)
        .shadow(color: .black.opacity(0.5), radius: 18, y: 9)
        .padding(.horizontal, 12)
        .padding(.bottom, 5)
    }
}

// MARK: Вкладка «Подключение»

struct PulseHero: View {
    let color: Color
    let icon: String
    @State private var pulse = false
    @State private var rotate = false

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [3, 7]))
                .frame(width: 148, height: 148).rotationEffect(.degrees(rotate ? 360 : 0))
            Circle().stroke(color.opacity(0.4), lineWidth: 1.5)
                .frame(width: 126, height: 126).scaleEffect(pulse ? 1.16 : 0.94).opacity(pulse ? 0.25 : 0.85)
            Circle().fill(RadialGradient(colors: [color.opacity(0.28), Theme.accent2.opacity(0.08), .clear],
                                         center: .center, startRadius: 4, endRadius: 64))
                .frame(width: 112, height: 112)
            Circle().stroke(Theme.gradient, lineWidth: 2).frame(width: 92, height: 92)
                .shadow(color: color.opacity(0.55), radius: 15)
            Image(systemName: icon)
                .font(.system(size: 42, weight: .medium))
                .foregroundStyle(color)
                .shadow(color: color.opacity(0.8), radius: 12)
        }
        .frame(height: 160)
        .onAppear {
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { pulse = true }
            withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) { rotate = true }
        }
    }
}

struct VehicleShowcase: View {
    let vin: String
    @State private var make = ""
    @State private var model = ""
    @State private var year = ""
    @State private var imageURL: URL?
    @State private var lookupMessage = "Определяем автомобиль по VIN"

    private var title: String { [year, make, model].filter { !$0.isEmpty }.joined(separator: " ") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ВАШ АВТОМОБИЛЬ").font(.caption.weight(.bold)).tracking(1.5).foregroundStyle(Theme.accent)
                    Text(title.isEmpty ? "Идентификация по VIN" : title).font(.title3.weight(.bold)).foregroundStyle(.white).lineLimit(2)
                    Text(lookupMessage).font(.caption).foregroundStyle(Theme.text2)
                }
                Spacer()
                Image(systemName: "checkmark.shield.fill").font(.title2).foregroundStyle(Theme.ok)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: [Color(hex: 0x14233D), Color(hex: 0x090F1D)], startPoint: .topLeading, endPoint: .bottomTrailing))
                if let imageURL {
                    AsyncImage(url: imageURL) { phase in
                        if let image = phase.image { image.resizable().scaledToFit().padding(8) }
                        else if phase.error != nil { fallbackCar }
                        else { ProgressView().tint(Theme.accent) }
                    }
                } else { fallbackCar }
            }
            .frame(height: 168).clipShape(RoundedRectangle(cornerRadius: 18))
            HStack {
                Label("VIN", systemImage: "barcode").foregroundStyle(Theme.text2)
                Spacer()
                Text(vin).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(.white).textSelection(.enabled).lineLimit(1)
            }
            Text("Фото подбирается по марке и модели. Оно может отличаться от фактического цвета и комплектации автомобиля.")
                .font(.caption2).foregroundStyle(Theme.text2)
        }
        .padding(16)
        .background(LinearGradient(colors: [Color.white.opacity(0.09), Color.white.opacity(0.035)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.accent.opacity(0.22), lineWidth: 1))
        .task(id: vin) { await identifyVehicle() }
    }

    private var fallbackCar: some View {
        VStack(spacing: 8) {
            Image(systemName: "car.side.fill").font(.system(size: 76, weight: .light)).foregroundStyle(Theme.accent.opacity(0.8))
            Text("Изображение модели загружается").font(.caption).foregroundStyle(Theme.text2)
        }
    }

    @MainActor private func identifyVehicle() async {
        make = ""
        model = ""
        year = ""
        imageURL = nil
        lookupMessage = "Определяем автомобиль по VIN"
        guard vin.count == 17 else { lookupMessage = "Ожидается VIN из 17 символов"; return }
        do {
            var c = URLComponents(string: "https://vpic.nhtsa.dot.gov/api/vehicles/DecodeVinValuesExtended/\(vin)")
            c?.queryItems = [URLQueryItem(name: "format", value: "json")]
            guard let url = c?.url else { throw URLError(.badURL) }
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rows = root["Results"] as? [[String: Any]], let row = rows.first else { throw URLError(.cannotParseResponse) }
            make = (row["Make"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            model = (row["Model"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            year = (row["ModelYear"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard !make.isEmpty || !model.isEmpty else { lookupMessage = "Не удалось определить модель по VIN"; return }
            lookupMessage = "Автомобиль определён по VIN"
            await loadRepresentativeImage()
        } catch { lookupMessage = "Не удалось расшифровать VIN — проверьте интернет" }
    }

    @MainActor private func loadRepresentativeImage() async {
        // Фото ищется сразу после определения марки и модели сканером.
        // Год и VIN в поисковый запрос не включаем: достаточно названия модели.
        let modelSearch = [make, model].filter { !$0.isEmpty }.joined(separator: " ")
        guard !modelSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            lookupMessage = "Модель не определена — фото пока недоступно"
            return
        }

        imageURL = nil
        lookupMessage = "Модель определена — загружаем фотографию"

        guard var components = URLComponents(string: "https://commons.wikimedia.org/w/api.php") else {
            lookupMessage = "Поиск фотографий временно недоступен"
            return
        }
        components.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "generator", value: "search"),
            URLQueryItem(name: "gsrsearch", value: modelSearch),
            URLQueryItem(name: "gsrnamespace", value: "6"),
            URLQueryItem(name: "gsrlimit", value: "30"),
            URLQueryItem(name: "prop", value: "imageinfo"),
            URLQueryItem(name: "iiprop", value: "url"),
            URLQueryItem(name: "iiurlwidth", value: "1200"),
            URLQueryItem(name: "format", value: "json")
        ]

        guard let url = components.url else {
            lookupMessage = "Не удалось сформировать поиск фотографий"
            return
        }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.setValue("OBDScanner-iOS/1.0", forHTTPHeaderField: "Api-User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let query = root["query"] as? [String: Any],
                  let pages = query["pages"] as? [String: [String: Any]] else {
                lookupMessage = "Фотографии этой модели пока не найдены"
                return
            }

            let modelKey = model.lowercased()
            let makeKey = make.lowercased()
            let candidates = pages.values.compactMap { page -> (Int, String, URL)? in
                guard let title = page["title"] as? String,
                      let info = (page["imageinfo"] as? [[String: Any]])?.first,
                      let raw = (info["thumburl"] as? String) ?? (info["url"] as? String),
                      let image = URL(string: raw), image.scheme == "https" else { return nil }

                let name = title.replacingOccurrences(of: "_", with: " ").lowercased()
                var score = 0
                if !modelKey.isEmpty && name.contains(modelKey) { score += 10 }
                if !makeKey.isEmpty && name.contains(makeKey) { score += 4 }
                if name.contains("logo") || name.contains("emblem") || name.contains("badge") {
                    score -= 5
                }
                return (score, name, image)
            }.sorted { $0.0 > $1.0 }

            // Берём первое доступное фото из результатов поиска по марке/модели,
            // даже если название файла не повторяет модель дословно.
            guard let best = candidates.first else {
                lookupMessage = "Фотографии этой модели пока не найдены"
                return
            }

            imageURL = best.2
            lookupMessage = "Фотография модели загружена"
        } catch {
            lookupMessage = "Не удалось загрузить фото — проверьте интернет"
        }
    }
}

struct ConnectView: View {
    @Binding var selectedTab: AppTab
    @EnvironmentObject var obd: OBDService
    @AppStorage("obdscanner.wifi.host") private var host = "192.168.0.10"
    @AppStorage("obdscanner.wifi.port") private var port = "35000"
    @State private var showWiFi = false
    @State private var showBluetooth = false

    init(selectedTab: Binding<AppTab>) {
        _selectedTab = selectedTab
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        _showWiFi = State(initialValue: args.contains("--screenshot-wifi"))
        _showBluetooth = State(initialValue: args.contains("--screenshot-ble"))
        #endif
    }

    private var validWiFi: Bool {
        let address = host.trimmingCharacters(in: .whitespacesAndNewlines)
        return !address.isEmpty && !address.contains(where: { $0.isWhitespace }) && (UInt16(port) ?? 0) > 0
    }

    private var statusColor: Color {
        obd.isConnected ? Theme.ok : (obd.isConnecting ? Theme.accent : Theme.text2)
    }

    private var hasProblem: Bool {
        !obd.isConnected && !obd.isConnecting && obd.status != "Не подключено"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 16) {
                            hero
                            connectionPanel
                            if obd.isConnected && obd.vin.count == 17 { VehicleShowcase(vin: obd.vin) }
                            dashboardPanel
                            diagnosticLaunch
                            quickActions
                            logCard
                            Color.clear.frame(height: 1).id("connect-bottom")
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 24)
                    }
                    #if DEBUG
                    .task {
                        if ProcessInfo.processInfo.arguments.contains("--screenshot-bottom") {
                            try? await Task.sleep(nanoseconds: 600_000_000)
                            guard !Task.isCancelled else { return }
                            proxy.scrollTo("connect-bottom", anchor: .bottom)
                        }
                    }
                    #endif
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("МОЙ ГАРАЖ")
                        .font(.system(size: 31, weight: .black).italic())
                        .tracking(-0.7)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(.white)
                    Text(obd.isConnected ? "Автомобиль подключён" : "Автомобиль не подключён")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.text2)
                    HStack(spacing: 7) {
                        Circle().fill(statusColor).frame(width: 7, height: 7)
                        Text(obd.isConnected ? obd.connectedAdapterName : (obd.isConnecting ? "Подключение…" : "Ожидание OBD-II"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(statusColor)
                    }.padding(.top, 3)
                }
                Spacer(minLength: 0)
                Image(systemName: "car.side.fill")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.white.opacity(0.88))
                    .shadow(color: Theme.accent.opacity(0.65), radius: 18)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(
                    LinearGradient(colors: [Color(hex: 0x242424), Color(hex: 0x090909)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().fill(Theme.accent.opacity(0.18))
                    .frame(width: 190, height: 190).blur(radius: 55).offset(x: 105, y: 10)
                Image(systemName: "car.side.fill")
                    .font(.system(size: 112, weight: .ultraLight))
                    .foregroundStyle(LinearGradient(colors: [.white.opacity(0.95), .gray.opacity(0.55)],
                                                     startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.8), radius: 16, y: 12)
                if obd.isConnected, obd.vin.count == 17 {
                    Text("VIN  " + obd.vin)
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.black.opacity(0.45), in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(12)
                }
            }
            .frame(height: 110)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
        .padding(.top, 8)
    }

    private var dashboardPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ПОКАЗАТЕЛИ АВТОМОБИЛЯ")
                    .font(.system(size: 11, weight: .heavy)).tracking(1.0)
                    .foregroundStyle(Theme.text2)
                Spacer()
                Text(obd.isConnected ? "LIVE" : "OFFLINE")
                    .font(.system(size: 10, weight: .black)).tracking(1)
                    .foregroundStyle(obd.isConnected ? Theme.ok : Theme.text2)
            }
            HStack(spacing: 10) {
                dashboardMetric(title: "ТОПЛИВО", value: obd.liveValues[0x2F].map { String(format: "%.0f", $0) } ?? "—", unit: "%", icon: "fuelpump.fill")
                dashboardMetric(title: "АККУМУЛЯТОР", value: obd.liveValues[0x42].map { String(format: "%.1f", $0) } ?? "—", unit: "В", icon: "bolt.fill")
            }
            HStack(spacing: 10) {
                dashboardMetric(title: "ТЕМП. МАСЛА", value: obd.liveValues[0x5C].map { String(format: "%.0f", $0) } ?? "—", unit: "°C", icon: "drop.fill")
                dashboardMetric(title: "ТЕМП. ОЖ", value: obd.liveValues[0x05].map { String(format: "%.0f", $0) } ?? "—", unit: "°C", icon: "thermometer.medium")
            }
            if !obd.isConnected {
                Text("Значения появятся после подключения адаптера и запуска мониторинга. Неподдерживаемые датчики отображаются прочерком.")
                    .font(.caption2).foregroundStyle(Theme.text2)
            }
        }
        .padding(15)
        .background(Color(hex: 0x101010), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.13), lineWidth: 1))
    }

    private func dashboardMetric(title: String, value: String, unit: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.system(size: 9, weight: .bold)).tracking(0.35)
                .foregroundStyle(Theme.text2).lineLimit(1).minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 27, weight: .black).italic())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Text(unit).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .padding(13)
        .background(Color(hex: 0x141414), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private var diagnosticLaunch: some View {
        Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { selectedTab = .errors }
        } label: {
            Text("ЗАПУСТИТЬ ДИАГНОСТИКУ")
                .font(.system(size: 18, weight: .black).italic())
                .tracking(0.3)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 21)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 19))
                .shadow(color: Theme.accent.opacity(0.32), radius: 20, y: 8)
        }
        .buttonStyle(.plain)
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Быстрый доступ", subtitle: "Основные инструменты диагностики")
            HStack(spacing: 10) {
                quickAction(title: "Ошибки", subtitle: obd.codes.isEmpty ? "Сканирование DTC" : "\(obd.codes.count) кодов",
                            icon: "exclamationmark.triangle.fill", tab: .errors)
                quickAction(title: "Датчики", subtitle: "Live Data", icon: "waveform.path.ecg", tab: .live)
                quickAction(title: "Мой гараж", subtitle: "Автомобили", icon: "car.2.fill", tab: .garage)
            }
        }
    }

    private func quickAction(title: String, subtitle: String, icon: String, tab: AppTab) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) { selectedTab = tab }
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                Text(subtitle).font(.system(size: 9)).foregroundStyle(Theme.text2).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .padding(11)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var connectionPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Подключение OBD-II", subtitle: "Вставьте адаптер и включите зажигание.")
            if obd.isConnecting {
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.accent)
                    Text(obd.status).font(.subheadline).foregroundStyle(.white)
                }
                Button("Отменить подключение", role: .cancel) { obd.disconnect() }
                    .buttonStyle(GhostButtonStyle())
            } else if obd.isConnected {
                Label(obd.status, systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ok)
                if let kind = obd.linkKind { InfoRow(title: "Тип связи", value: kind.rawValue) }
                infoCard
            } else {
                HStack(spacing: 10) {
                    methodButton("Bluetooth LE", detail: "vLinker / ELM327", icon: "dot.radiowaves.left.and.right", active: showBluetooth) {
                        showBluetooth.toggle()
                        showWiFi = false
                    }
                    methodButton("Wi-Fi", detail: "IP и TCP-порт", icon: "wifi", active: showWiFi) {
                        showWiFi.toggle()
                        showBluetooth = false
                        obd.ble.stopScan()
                    }
                }
                if showBluetooth { BLEListView(ble: obd.ble) }
                if showWiFi { wifiCard }
                if hasProblem { problemCard }
            }
        }
        .card()
    }

    private func methodButton(_ title: String, detail: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(.white)
                Text(detail).font(.caption2).foregroundStyle(Theme.text2)
            }
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            .padding(12)
            .background(Color.white.opacity(active ? 0.11 : 0.05), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(active ? Theme.accent : Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var wifiCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Wi-Fi OBD-II", subtitle: "В настройках iPhone выберите Wi-Fi сеть адаптера. Введите адрес и порт из инструкции к адаптеру.")
            Text("IP-адрес / хост").font(.caption).foregroundStyle(Theme.text2)
            TextField("192.168.0.10", text: $host)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(.URL)
                .padding(12).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.white)
            Text("TCP-порт").font(.caption).foregroundStyle(Theme.text2)
            TextField("35000", text: $port)
                .keyboardType(.numberPad)
                .padding(12).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.white)
            if !validWiFi {
                Text("Введите адрес и порт от 1 до 65535.").font(.caption).foregroundStyle(Theme.warn)
            }
            Button {
                guard validWiFi, let number = UInt16(port) else { return }
                obd.connectWiFi(host: host, port: number)
            } label: {
                Label("Подключить Wi-Fi адаптер", systemImage: "wifi")
            }
            .buttonStyle(GlowButtonStyle())
            .opacity(validWiFi && !obd.isWorking ? 1 : 0.5)
            .disabled(!validWiFi || obd.isConnecting || obd.isWorking)
        }
    }

    private var problemCard: some View {
        Label(obd.status, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(Theme.bad)
            .card()
    }

    private var infoCard: some View {
        VStack(spacing: 12) {
            if !obd.protocolName.isEmpty { InfoRow(title: "Протокол", value: obd.protocolName) }
            if !obd.vin.isEmpty { InfoRow(title: "VIN", value: obd.vin) }
            Button(role: .destructive) { obd.disconnect() } label: {
                Label("Отключиться", systemImage: "xmark.circle")
            }
            .buttonStyle(GhostButtonStyle(color: Theme.bad))
        }
        .card()
    }

    @ViewBuilder private var logCard: some View {
        if !obd.log.isEmpty {
            DisclosureGroup {
                ScrollView {
                    Text(obd.log.suffix(40).joined(separator: "\n"))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.text2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 140)
                .padding(.top, 8)
            } label: {
                Label("Журнал обмена", systemImage: "terminal").foregroundStyle(.white)
            }
            .tint(Theme.accent)
            .card()
        }
    }
}

struct BLEListView: View {
    @ObservedObject var ble: BLETransport
    @EnvironmentObject var obd: OBDService

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Bluetooth LE / vLinker MS", subtitle: ble.btMessage)
            Text("Включите Bluetooth. Для vLinker MS используйте режим BT+BLE; подключение выполняется здесь, а не в списке Bluetooth iPhone.")
                .font(.caption).foregroundStyle(Theme.text2)
            Button {
                if ble.isScanning { ble.stopScan() } else { ble.startScan() }
            } label: {
                HStack(spacing: 10) {
                    if ble.isScanning { ProgressView().tint(.white) } else { Image(systemName: "magnifyingglass") }
                    Text(ble.isScanning ? "Остановить поиск" : "Искать адаптеры")
                }
            }
            .buttonStyle(GlowButtonStyle())
            .disabled(obd.isConnecting || obd.isConnected || obd.isWorking)

            ForEach(ble.devices) { d in
                Button {
                    obd.connectBLE(d)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .foregroundStyle(Theme.accent)
                            .frame(width: 40, height: 40)
                            .background(Theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.name).foregroundStyle(.white).font(.subheadline.weight(.semibold))
                            Text(d.adapterHint).font(.caption).foregroundStyle(Theme.accent)
                            Text("\(d.rssi) dBm").font(.caption2).foregroundStyle(Theme.text2)
                            if d.name.localizedCaseInsensitiveContains("rokodil") || d.name.localizedCaseInsensitiveContains("scanx") {
                                Text("Похоже на ROKODIL SCANX · BLE").font(.caption2.weight(.semibold)).foregroundStyle(Theme.ok)
                            }
                        }
                        Spacer()
                        Image(systemName: "cellularbars", variableValue: min(max(Double(d.rssi + 100) / 60, 0), 1))
                            .foregroundStyle(Theme.ok)
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(obd.isConnecting || obd.isConnected || obd.isWorking)
            }
        }
        .onDisappear { ble.stopScan() }
    }
}

// MARK: AI Mechanic — локальный предварительный анализ

struct AIMechanicView: View {
    @EnvironmentObject var obd: OBDService
    @State private var symptoms = Set<String>()
    @State private var extraNotes = ""

    private let symptomOptions = [
        "Двигатель троит / вибрирует",
        "Плохо заводится",
        "Потеря мощности",
        "Повышенный расход топлива",
        "Дым из выхлопа",
        "Перегрев двигателя",
        "Плавают обороты",
        "АКПП переключается с рывками",
        "Посторонний шум"
    ]

    private var symptomChecks: [String] {
        let rules: [String: [String]] = [
            "Двигатель троит / вибрирует": ["Считать счётчики пропусков воспламенения по цилиндрам, если ЭБУ поддерживает Mode 06 или фирменные данные.", "Проверить свечи, катушки, форсунки и подсос воздуха; не менять детали без подтверждения."],
            "Плохо заводится": ["Сравнить давление топлива с нормативом производителя при запуске.", "Проверить напряжение аккумулятора во время прокрутки и показания датчиков температуры до запуска."],
            "Потеря мощности": ["Сопоставить заданное и фактическое давление наддува, если доступно.", "Проверить ограничения момента, впуск, выпуск и топливные коррекции."],
            "Повышенный расход топлива": ["Проверить краткосрочные и долгосрочные топливные коррекции обоих банков, если доступны.", "Сравнить температуру ОЖ после прогрева и проверить показания MAF/MAP."],
            "Дым из выхлопа": ["Зафиксировать цвет дыма и условия появления; проверить уровни масла и охлаждающей жидкости.", "Сопоставить топливные коррекции, пропуски и температуру двигателя; при густом дыме прекратить нагрузку."],
            "Перегрев двигателя": ["Немедленно остановиться безопасно и дать двигателю остыть; не открывать горячую систему охлаждения.", "После остывания проверить уровень ОЖ, утечки, вентиляторы и показание датчика температуры."],
            "Плавают обороты": ["Проверить заданные и фактические обороты, положение дросселя и топливные коррекции.", "Осмотреть впуск на подсос воздуха и проверить загрязнение дроссельного узла по регламенту."],
            "АКПП переключается с рывками": ["Стандартный OBD-II обычно не показывает параметры TCM: считать ошибки трансмиссионного блока фирменным сканером.", "Проверить уровень и состояние жидкости только по процедуре производителя; не выполнять адаптацию наугад."],
            "Посторонний шум": ["Сопоставить шум с оборотами, скоростью и нагрузкой; провести механический осмотр.", "OBD-данные не определяют источник механического шума — не продолжать движение при стуке или потере давления масла."]
        ]
        return symptoms.sorted().flatMap { rules[$0] ?? [] }
    }

    private var sortedCodes: [DTC] {
        obd.codes.sorted { $0.code < $1.code }
    }

    private var urgentSymptoms: [String] {
        symptoms.filter {
            $0 == "Перегрев двигателя" || $0 == "Дым из выхлопа" ||
            $0 == "Посторонний шум" || $0 == "Потеря мощности"
        }.sorted()
    }

    private var liveWarnings: [String] {
        var warnings: [String] = []
        if let coolant = obd.liveValues[0x05], coolant >= 115 {
            warnings.append("Температура охлаждающей жидкости \(Int(coolant)) °C — остановитесь безопасно и дайте двигателю остыть.")
        }
        if let voltage = obd.liveValues[0x42], voltage < 11.8 {
            warnings.append(String(format: "Напряжение бортсети низкое: %.1f В. Проверьте аккумулятор и систему зарядки.", voltage))
        } else if let voltage = obd.liveValues[0x42], voltage > 15.2 {
            warnings.append(String(format: "Напряжение бортсети повышено: %.1f В. Проверьте систему зарядки.", voltage))
        }
        return warnings
    }

    private var riskLevel: Severity {
        if sortedCodes.contains(where: { $0.info.severity == .critical }) ||
            symptoms.contains("Перегрев двигателя") ||
            symptoms.contains("Посторонний шум") ||
            (obd.liveValues[0x05] ?? 0) >= 120 {
            return .critical
        }
        if !sortedCodes.isEmpty || !symptoms.isEmpty || !liveWarnings.isEmpty {
            return .warning
        }
        return .info
    }

    private var evidenceCount: Int {
        (obd.hasScanned ? 1 : 0) +
        (obd.isConnected ? 1 : 0) +
        (obd.freezeFrame.isEmpty ? 0 : 1) +
        (!obd.liveValues.isEmpty ? 1 : 0) +
        (!symptoms.isEmpty ? 1 : 0)
    }

    private var prioritizedChecks: [String] {
        var items: [String] = []
        if riskLevel == .critical {
            items.append("Не продолжайте движение при перегреве, сильном механическом стуке или иных опасных симптомах. Остановитесь в безопасном месте.")
        }
        if !liveWarnings.isEmpty {
            items.append(contentsOf: liveWarnings)
        }
        if !sortedCodes.isEmpty {
            items.append("Сначала разберите сохранённые и ожидающие DTC, затем сопоставьте их с Freeze Frame. Не стирайте ошибки до сохранения отчёта.")
        }
        if symptoms.contains("АКПП переключается с рывками") {
            items.append("Проверьте TCM отдельным сканером, поддерживающим Jeep/FCA: стандартный OBD-II не подтверждает состояние коробки.")
        }
        if symptoms.contains("Двигатель троит / вибрирует") {
            items.append("Проверьте счётчики пропусков по цилиндрам, свечи, катушки и форсунки; не заменяйте детали только по симптомам.")
        }
        if items.isEmpty && obd.hasScanned {
            items.append("По полученным стандартным данным явных приоритетных отклонений не выявлено. При жалобах выполните расширенную проверку фирменных блоков.")
        }
        return items
    }

    private var freezeSummary: [(String, String)] {
        obd.freezeFrame.map { item in
            (item.title, String(format: "%.1f %@", item.value, item.unit))
        }
    }

    private var uniqueCauses: [String] {
        Array(Set(sortedCodes.flatMap { $0.info.causes })).sorted()
    }

    private var uniqueChecks: [String] {
        Array(Set(sortedCodes.flatMap { $0.info.fixes })).sorted()
    }

    private var liveSummary: [(String, String)] {
        let pids: [(UInt8, String, String)] = [
            (0x0C, "Обороты", "об/мин"),
            (0x0D, "Скорость", "км/ч"),
            (0x05, "Температура ОЖ", "°C"),
            (0x42, "Напряжение", "В")
        ]
        return pids.compactMap { item in
            let (pid, title, unit) = item
            guard let value = obd.liveValues[pid] else { return nil }
            let formatted = pid == 0x0C ? String(format: "%.0f", value) : String(format: "%.1f", value)
            return (title, "\(formatted) \(unit)")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            SectionHeader(title: "AI Mechanic", subtitle: "Предварительный анализ кодов, симптомов и доступных датчиков")
            VStack(alignment: .leading, spacing: 10) {
                Label("Что беспокоит?", systemImage: "waveform.path.ecg")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                ForEach(symptomOptions, id: \.self) { item in
                    Button {
                        if symptoms.contains(item) { symptoms.remove(item) }
                        else { symptoms.insert(item) }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: symptoms.contains(item) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(symptoms.contains(item) ? Theme.accent : Theme.text2)
                            Text(item).font(.subheadline).foregroundStyle(.white)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                TextField("Дополнительные наблюдения (необязательно)", text: $extraNotes, axis: .vertical)
                    .lineLimit(2...4)
                    .fieldStyle()
            }
            .card()

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    Image(systemName: riskLevel.icon)
                        .font(.title2).foregroundStyle(riskLevel.color)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Приоритет внимания").font(.caption).foregroundStyle(Theme.text2)
                        Text(riskLevel.title).font(.headline).foregroundStyle(riskLevel.color)
                    }
                    Spacer()
                    Text("ДАННЫХ: \(evidenceCount)/5")
                        .font(.caption2.monospaced().bold()).foregroundStyle(Theme.accent)
                }
                Text("Оценка строится только по считанным кодам, выбранным симптомам и доступным датчикам. Это не процент исправности автомобиля.")
                    .font(.caption).foregroundStyle(Theme.text2)
                if !prioritizedChecks.isEmpty {
                    SectionHeader(title: "Приоритетный план проверки")
                    ForEach(Array(prioritizedChecks.enumerated()), id: \.offset) { index, item in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(index + 1)").font(.caption.bold()).foregroundStyle(.white)
                                .frame(width: 22, height: 22).background(Theme.gradient, in: Circle())
                            Text(item).font(.subheadline).foregroundStyle(.white.opacity(0.94))
                        }
                    }
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 10) {
                Label("Результат анализа", systemImage: "sparkles")
                    .font(.headline).foregroundStyle(Theme.accent)
                if !obd.hasScanned {
                    Text("Сначала выполните сканирование ошибок. Анализ станет точнее, если также подключить мониторинг датчиков.")
                        .font(.subheadline).foregroundStyle(Theme.text2)
                } else if sortedCodes.isEmpty {
                    Text("Коды неисправностей не обнаружены. Это не гарантирует отсутствие проблем: стандартный OBD-II может не видеть ошибки отдельных блоков и механические неисправности.")
                        .font(.subheadline).foregroundStyle(.white)
                } else {
                    Text("Обнаружено кодов: \(sortedCodes.count)")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    ForEach(sortedCodes) { code in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(code.code).font(.system(.subheadline, design: .monospaced).bold())
                                    .foregroundStyle(code.info.severity.color)
                                Text(code.info.title).font(.subheadline).foregroundStyle(.white)
                            }
                            Text("Статус: \(code.kind.title)")
                                .font(.caption).foregroundStyle(Theme.text2)
                            Text("Возможные причины: \(code.info.causes.prefix(3).joined(separator: "; "))")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                    }
                }

                if !symptoms.isEmpty {
                    SectionHeader(title: "Указанные симптомы")
                    Text(symptoms.sorted().joined(separator: " • "))
                        .font(.subheadline).foregroundStyle(.white)
                    SectionHeader(title: "Проверки по выбранным симптомам", subtitle: "Общие диагностические шаги — сверяйте с документацией автомобиля")
                    ForEach(Array(symptomChecks.enumerated()), id: \.offset) { index, check in
                        HStack(alignment: .top, spacing: 9) {
                            Text("\(index + 1)").font(.caption.bold()).foregroundStyle(.white)
                                .frame(width: 23, height: 23)
                                .background(Theme.gradient, in: Circle())
                            Text(check).font(.subheadline).foregroundStyle(.white.opacity(0.92))
                        }
                    }
                }
                if !extraNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Комментарий: \(extraNotes)")
                        .font(.subheadline).foregroundStyle(Theme.text2)
                }
                if !uniqueCauses.isEmpty {
                    SectionHeader(title: "На что обратить внимание")
                    ForEach(uniqueCauses.prefix(8), id: \.self) { cause in
                        Label(cause, systemImage: "magnifyingglass")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                    }
                }
                if !uniqueChecks.isEmpty {
                    SectionHeader(title: "Рекомендуемая последовательность проверок")
                    ForEach(Array(uniqueChecks.prefix(8).enumerated()), id: \.offset) { index, check in
                        HStack(alignment: .top, spacing: 9) {
                            Text("\(index + 1)").font(.caption.bold()).foregroundStyle(.white)
                                .frame(width: 23, height: 23)
                                .background(Theme.gradient, in: Circle())
                            Text(check).font(.subheadline).foregroundStyle(.white.opacity(0.92))
                        }
                    }
                }
                if !freezeSummary.isEmpty {
                    SectionHeader(title: "Данные Freeze Frame", subtitle: "Снимок параметров, сохранённый ЭБУ в момент регистрации неисправности")
                    ForEach(Array(freezeSummary.enumerated()), id: \.offset) { _, item in
                        HStack {
                            Text(item.0).foregroundStyle(Theme.text2)
                            Spacer()
                            Text(item.1).foregroundStyle(.white).font(.subheadline.monospacedDigit())
                        }
                    }
                }
                if !liveWarnings.isEmpty {
                    SectionHeader(title: "Предупреждения по датчикам")
                    ForEach(liveWarnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline).foregroundStyle(Theme.warn)
                    }
                }
                if !liveSummary.isEmpty {
                    SectionHeader(title: "Последние доступные параметры")
                    ForEach(Array(liveSummary.enumerated()), id: \.offset) { _, item in
                        HStack {
                            Text(item.0).foregroundStyle(Theme.text2)
                            Spacer()
                            Text(item.1).foregroundStyle(.white).font(.subheadline.monospacedDigit())
                        }
                    }
                }
                Text("Важно: это локальная экспертная подсказка по имеющимся данным, а не облачная ИИ-диагностика и не окончательный диагноз. Причины являются гипотезами. Перед заменой деталей выполните проверки по документации производителя. При перегреве, падении давления масла, сильной вибрации или мигающем Check Engine остановитесь в безопасном месте.")
                    .font(.caption).foregroundStyle(Theme.text2)
                    .padding(.top, 4)
            }
            .card()
        }
    }
}

// MARK: Вкладка «Ошибки»

struct DiagnosticsView: View {
    @EnvironmentObject var obd: OBDService
    @State private var confirmClear = false
    @State private var pdfURL: URL?
    @State private var freezeLoading = false

    private var worst: Severity? { obd.codes.map { $0.info.severity }.max() }

    private var ringColor: Color {
        obd.hasScanned ? (worst?.color ?? Theme.ok) : Theme.text2
    }

    private var ringValue: Double {
        guard obd.hasScanned else { return 0 }
        if obd.codes.isEmpty { return 1 }
        var penalty = 0.0
        for c in obd.codes {
            switch c.info.severity {
            case .critical: penalty += 0.35
            case .warning: penalty += 0.2
            case .info: penalty += 0.08
            }
        }
        return max(0.08, 1 - penalty)
    }

    private var canScan: Bool { obd.isConnected && !obd.isWorking }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        ScreenTitle(text: "Диагностика")
                        healthCard
                        scanButton
                        messages
                        if obd.hasScanned { results }
                        freezeFrameSection
                        AIMechanicView()
                        historySection
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog("Стереть коды неисправностей?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Стереть", role: .destructive) { Task { await obd.clearCodes() } }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Вместе с кодами сотрутся данные «стоп-кадра». Сначала сохраните отчёт. Зажигание включено, двигатель заглушен.")
            }
        }
    }

    private var freezeFrameSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Freeze Frame", subtitle: "Параметры в момент фиксации ошибки — Mode 02")
            Button {
                Task {
                    freezeLoading = true
                    defer { freezeLoading = false }
                    do {
                        try await obd.readFreezeFrame()
                    } catch {
                        obd.lastError = error.localizedDescription
                    }
                }
            } label: {
                HStack {
                    if freezeLoading { ProgressView().tint(.white) }
                    else { Image(systemName: "camera.metering.center.weighted") }
                    Text(freezeLoading ? "Чтение стоп-кадра…" : "Считать Freeze Frame")
                }
            }
            .buttonStyle(GlowButtonStyle())
            .disabled(!obd.isConnected || freezeLoading || obd.isWorking)
            if !obd.freezeFrame.isEmpty {
                ForEach(obd.freezeFrame) { item in
                    InfoRow(title: item.title, value: String(format: "%.1f %@", item.value, item.unit))
                }
                .card()
            }
            if let message = obd.infoMessage, !message.isEmpty {
                Text(message).font(.caption).foregroundStyle(Theme.text2)
            }
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "История сканирований", subtitle: "Последние 50 проверок сохраняются на этом iPhone")
            if obd.scanHistory.isEmpty {
                Label("История появится после первого успешного сканирования", systemImage: "clock")
                    .font(.footnote).foregroundStyle(Theme.text2).card()
            } else {
                ForEach(obd.scanHistory) { record in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text(record.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            Spacer()
                            Pill(text: record.issueCount == 0 ? "Чисто" : "\(record.issueCount) код(а)",
                                 color: record.issueCount == 0 ? Theme.ok : Theme.warn,
                                 icon: record.issueCount == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        }
                        if !record.vin.isEmpty {
                            Text("VIN: \(record.vin)").font(.caption.monospaced()).foregroundStyle(Theme.text2)
                        }
                        Text(record.summary).font(.caption).foregroundStyle(Theme.text2).lineLimit(2)
                        Text(record.milOn ? "Check Engine: включён" : "Check Engine: выключен")
                            .font(.caption2).foregroundStyle(record.milOn ? Theme.warn : Theme.ok)
                    }
                    .card(padding: 13)
                }
                Button(role: .destructive) {
                    obd.scanHistory = []
                    UserDefaults.standard.removeObject(forKey: "obdscanner.diagnostic.history")
                } label: {
                    Label("Очистить историю", systemImage: "trash")
                }
                .buttonStyle(GhostButtonStyle(color: Theme.bad))
            }
        }
    }

    private var healthCard: some View {
        HStack(spacing: 18) {
            ZStack {
                RingGauge(value: ringValue, title: "", valueText: "", unit: "", color: ringColor, size: 110, lineWidth: 11)
                if !obd.hasScanned {
                    Image(systemName: "questionmark").font(.title.bold()).foregroundStyle(Theme.text2)
                } else if obd.codes.isEmpty {
                    Image(systemName: "checkmark").font(.title.bold()).foregroundStyle(Theme.ok)
                } else {
                    Text("\(obd.codes.count)")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(!obd.hasScanned ? "Готов к диагностике"
                     : (obd.codes.isEmpty ? "Коды не найдены в ответах" : "Найдено ошибок: \(obd.codes.count)"))
                    .font(.headline).foregroundStyle(.white)
                Text(!obd.hasScanned ? "Подключитесь к адаптеру и нажмите «Считать ошибки»"
                     : (worst?.title ?? "Результат только по проверенным режимам OBD-II"))
                    .font(.footnote).foregroundStyle(Theme.text2)
                if obd.hasScanned {
                    Pill(text: obd.milOn ? "Check Engine горит" : "Check Engine не горит",
                         color: obd.milOn ? Theme.warn : Theme.ok,
                         icon: obd.milOn ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                }
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    private var scanButton: some View {
        VStack(spacing: 8) {
            Button {
                Task { await obd.scanCodes() }
            } label: {
                HStack(spacing: 10) {
                    if obd.isWorking { ProgressView().tint(.white) } else { Image(systemName: "stethoscope") }
                    Text(obd.isWorking ? "Идёт диагностика…" : "Считать ошибки")
                }
            }
            .buttonStyle(GlowButtonStyle())
            .opacity(canScan ? 1 : 0.5)
            .disabled(!canScan)
            if !obd.isConnected {
                Text("Сначала подключитесь к адаптеру на вкладке «Гараж»")
                    .font(.footnote).foregroundStyle(Theme.text2)
            }
        }
    }

    @ViewBuilder private var messages: some View {
        if let e = obd.lastError {
            Label(e, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline).foregroundStyle(Theme.bad).card()
        }
        if let m = obd.infoMessage {
            Label(m, systemImage: "checkmark.circle.fill")
                .font(.subheadline).foregroundStyle(Theme.ok).card()
        }
    }

    private var results: some View {
        VStack(spacing: 12) {
            ForEach(DTCKind.allCases) { kind in
                let items = obd.codes.filter { $0.kind == kind }
                SectionHeader(title: kind.title, subtitle: kind.hint)
                if items.isEmpty {
                    Label("Нет", systemImage: "checkmark.circle")
                        .font(.subheadline).foregroundStyle(Theme.text2).card(padding: 14)
                } else {
                    ForEach(items) { dtc in
                        NavigationLink { DTCDetailView(dtc: dtc) } label: { DTCCard(dtc: dtc) }
                            .buttonStyle(.plain)
                    }
                }
            }
            SectionHeader(title: "Действия")
            ShareLink(item: obd.reportText) {
                Label("Поделиться текстовым отчётом", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(GhostButtonStyle())
            Button {
                do { pdfURL = try obd.makeDiagnosticPDF() }
                catch { obd.lastError = "Не удалось создать PDF: \(error.localizedDescription)" }
            } label: {
                Label("Создать PDF-отчёт", systemImage: "doc.richtext")
            }
            .buttonStyle(GhostButtonStyle())
            if let pdfURL {
                ShareLink(item: pdfURL) {
                    Label("Поделиться PDF", systemImage: "square.and.arrow.up.fill")
                }
                .buttonStyle(GlowButtonStyle())
            }
            Button { confirmClear = true } label: {
                Label("Стереть ошибки и сбросить Check Engine", systemImage: "trash")
            }
            .buttonStyle(GhostButtonStyle(color: Theme.bad))
            .opacity(obd.isWorking ? 0.5 : 1)
            .disabled(obd.isWorking || !obd.isConnected)
        }
    }
}

struct DTCCard: View {
    let dtc: DTC
    var body: some View {
        let info = dtc.info
        HStack(spacing: 14) {
            Image(systemName: info.severity.icon)
                .font(.title3)
                .foregroundStyle(info.severity.color)
                .frame(width: 46, height: 46)
                .background(info.severity.color.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(dtc.code)
                    .font(.system(.title3, design: .monospaced).weight(.bold))
                    .foregroundStyle(.white)
                Text(info.title)
                    .font(.footnote).foregroundStyle(Theme.text2)
                    .lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.text2)
        }
        .card(padding: 12)
    }
}

struct DTCDetailView: View {
    let dtc: DTC

    private var searchURL: URL? {
        var c = URLComponents(string: "https://www.google.com/search")
        c?.queryItems = [URLQueryItem(name: "q", value: "\(dtc.code) код ошибки причины ремонт")]
        return c?.url
    }

    var body: some View {
        let info = dtc.info
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(dtc.code)
                            .font(.system(size: 48, weight: .bold, design: .monospaced))
                            .foregroundStyle(info.severity.color)
                        Text(info.title).font(.title3.weight(.semibold)).foregroundStyle(.white)
                        Pill(text: info.severity.title, color: info.severity.color, icon: info.severity.icon)
                    }
                    .card(padding: 20)

                    SectionHeader(title: "Возможные причины")
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(info.causes.enumerated()), id: \.offset) { _, c in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: "circle.fill").font(.system(size: 7))
                                    .foregroundStyle(info.severity.color).padding(.top, 7)
                                Text(c).foregroundStyle(.white.opacity(0.92)).font(.subheadline)
                            }
                        }
                    }
                    .card()

                    SectionHeader(title: "Как исправить", subtitle: "Действуйте по порядку")
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(info.fixes.enumerated()), id: \.offset) { i, f in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(i + 1)")
                                    .font(.footnote.bold()).foregroundStyle(.white)
                                    .frame(width: 26, height: 26)
                                    .background(Theme.gradient, in: Circle())
                                Text(f).foregroundStyle(.white.opacity(0.92)).font(.subheadline)
                            }
                        }
                    }
                    .card()

                    if let url = searchURL {
                        Link(destination: url) {
                            Label("Найти подробности для своей марки", systemImage: "safari")
                        }
                        .buttonStyle(GlowButtonStyle())
                    }
                    Text("Рекомендации общие. Точные значения и порядок проверки смотрите в руководстве по ремонту вашей модели. Если сомневаетесь — обратитесь в сервис.")
                        .font(.footnote).foregroundStyle(Theme.text2).padding(.horizontal, 4)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                    .padding(.bottom, 24)
            }
        }
        .navigationTitle(dtc.code)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

// MARK: Вкладка «Датчики»

extension LivePID {
    var range: ClosedRange<Double> {
        switch pid {
        case 0x0C: return 0...7000
        case 0x0D: return 0...220
        case 0x05: return -40...130
        case 0x5C: return -40...150
        case 0x0F: return -40...80
        case 0x04, 0x11, 0x2F: return 0...100
        case 0x0B: return 0...255
        case 0x10: return 0...150
        case 0x06, 0x07: return -25...25
        case 0x42: return 9...16
        default: return 0...100
        }
    }

    func text(_ v: Double?) -> String {
        guard let v else { return "—" }
        return String(format: "%.\(decimals)f", v)
    }

    func norm(_ v: Double?) -> Double {
        guard let v else { return 0 }
        let r = range
        return min(max((v - r.lowerBound) / (r.upperBound - r.lowerBound), 0), 1)
    }

    func tint(_ v: Double?) -> Color {
        guard let v else { return Theme.text2 }
        switch pid {
        case 0x05, 0x5C: return v > 110 ? Theme.bad : (v > 100 ? Theme.warn : Theme.accent)
        case 0x42: return v < 12 || v > 15 ? Theme.warn : Theme.ok
        case 0x06, 0x07: return abs(v) > 15 ? Theme.warn : Theme.ok
        case 0x2F: return v < 10 ? Theme.warn : Theme.accent
        default: return Theme.accent
        }
    }
}

struct LiveTile: View {
    let pid: LivePID
    let value: Double?

    var body: some View {
        let c = pid.tint(value)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: pid.icon).font(.footnote).foregroundStyle(c)
                    .frame(width: 28, height: 28)
                    .background(c.opacity(0.16), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(pid.name).font(.caption).foregroundStyle(Theme.text2).lineLimit(2)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(pid.text(value))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(.white).minimumScaleFactor(0.6).lineLimit(1)
                Text(pid.unit).font(.caption).foregroundStyle(Theme.text2)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(c).frame(width: g.size.width * pid.norm(value))
                        .animation(.easeOut(duration: 0.4), value: pid.norm(value))
                }
            }
            .frame(height: 5)
        }
        .card(padding: 12)
    }
}

struct LiveDataView: View {
    @EnvironmentObject var obd: OBDService
    @State private var selectedChartPID: UInt8 = 0x0C

    private let big: [UInt8] = [0x0C, 0x0D]

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        HStack {
                            ScreenTitle(text: "Датчики")
                            if obd.liveRunning {
                                HStack(spacing: 6) {
                                    PulseDot(color: Theme.bad)
                                    Text("LIVE").font(.caption.weight(.bold)).foregroundStyle(Theme.bad)
                                }
                            }
                        }

                        ViewThatFits(in: .horizontal) {
                            gauges(size: 160)
                            gauges(size: 140)
                            gauges(size: 116)
                        }
                        .card()

                        Button {
                            obd.liveRunning ? obd.stopLive() : obd.startLive()
                        } label: {
                            Label(obd.liveRunning ? "Остановить" : "Запустить мониторинг",
                                  systemImage: obd.liveRunning ? "stop.fill" : "play.fill")
                        }
                        .buttonStyle(GlowButtonStyle())
                        .opacity(obd.isConnected ? 1 : 0.5)
                        .disabled(!obd.isConnected)

                        if !obd.isConnected {
                            Text("Сначала подключитесь к адаптеру")
                                .font(.footnote).foregroundStyle(Theme.text2)
                        }

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                            ForEach(LivePID.all.filter { !big.contains($0.pid) }) { p in
                                LiveTile(pid: p, value: obd.liveValues[p.pid])
                            }
                        }

                        liveChart
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .onDisappear { obd.stopLive() }
        }
    }

    private func gauges(size: CGFloat) -> some View {
        HStack(spacing: 12) {
            ForEach(LivePID.all.filter { big.contains($0.pid) }) { p in
                let v = obd.liveValues[p.pid]
                RingGauge(value: p.norm(v), title: p.name, valueText: p.text(v), unit: p.unit,
                          color: p.pid == 0x0C ? Theme.accent : Theme.accent2, size: size)
                    .frame(maxWidth: .infinity)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var liveChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "График параметров", subtitle: "История показаний текущего сеанса")
            Picker("Параметр", selection: $selectedChartPID) {
                ForEach(LivePID.all) { pid in
                    Text(pid.name).tag(pid.pid)
                }
            }
            .pickerStyle(.menu)
            .tint(Theme.accent)
            let selected = LivePID.all.first(where: { $0.pid == selectedChartPID })
            let points = obd.liveSamples.filter { $0.pid == selectedChartPID }
            if let selected {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(obd.liveValues[selectedChartPID].map { String(format: "%.*f", selected.decimals, $0) } ?? "—")
                        .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Text(selected.unit).font(.caption).foregroundStyle(Theme.text2)
                    Spacer()
                    Text("\(points.count) точек").font(.caption2).foregroundStyle(Theme.text2)
                }
                if !obd.liveSamples.isEmpty {
                    ShareLink(item: obd.liveCSV) {
                        Label("Экспортировать показания CSV", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(GhostButtonStyle())
                }
                Chart(points) { point in
                    LineMark(x: .value("Время", point.date), y: .value(selected.name, point.value))
                        .foregroundStyle(Theme.accent)
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                    AreaMark(x: .value("Время", point.date), y: .value(selected.name, point.value))
                        .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.25), Theme.accent.opacity(0.01)], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.catmullRom)
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 190)
                .chartYScale(domain: .automatic(includesZero: false))
                if points.isEmpty {
                    Text("График начнёт строиться после запуска мониторинга и получения данных от адаптера.")
                        .font(.caption).foregroundStyle(Theme.text2)
                }
            }
        }
        .card()
    }
}

// MARK: - Сервис: модели

/// Профиль «скрытой функции»: один бит/биты в блоке данных (DID) конкретного блока управления.
/// Значения нужно брать из проверенной документации для вашей модели и года выпуска.
struct FunctionProfile: Codable, Identifiable {
    var name: String
    var note: String
    var requestID: String      // например "7E0"
    var responseID: String     // например "7E8"
    var did: String            // HEX, 4 символа, например "0600"
    var byteIndex: Int         // номер байта, начиная с 0
    var mask: String           // HEX маска бита, например "01"
    var bitSetMeansOn: Bool    // true: бит = 1 значит «включено»
    // Критерии каталога совместимости. Необязательны для старых профилей.
    var vehicleMake: String? = nil
    var vehicleModel: String? = nil
    var yearFrom: Int? = nil
    var yearTo: Int? = nil
    var engineCode: String? = nil
    var ecuPartNumber: String? = nil
    var evidenceSource: String? = nil
    var isVerified: Bool? = false
    var id: String { "\(requestID)-\(did)-\(byteIndex)-\(mask)-\(name)" }
}

/// Профиль процедуры (калибровка/адаптация) через UDS RoutineControl (0x31)
struct RoutineProfile: Codable, Identifiable {
    var name: String
    var note: String
    var requestID: String
    var responseID: String
    var routineID: String      // HEX, 4 символа
    var option: String         // HEX-параметры, можно пусто
    var extendedSession: Bool
    var steps: [String]        // подсказки, что сделать перед запуском
    // Выполнение разрешается только для профиля с подтверждённой документацией.
    var isVerified: Bool? = false
    var evidenceSource: String? = nil
    var vehicleMake: String? = nil
    var vehicleModel: String? = nil
    var yearFrom: Int? = nil
    var yearTo: Int? = nil
    var engineCode: String? = nil
    var ecuPartNumber: String? = nil
    var id: String { "\(requestID)-\(routineID)-\(name)" }
}

struct CodingBackup: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var profileName: String
    var requestID: String
    var responseID: String
    var did: String
    var originalHex: String
    var newHex: String
}

struct ProfilePack: Codable {
    var functions: [FunctionProfile]?
    var routines: [RoutineProfile]?
}

struct InfoItem: Identifiable {
    let id = UUID()
    let title: String
    let value: String
}

struct ECUAddress: Identifiable, Hashable {
    let request: String
    let response: String
    var id: String { request }
}

struct ReadyItem: Identifiable {
    let id = UUID()
    let name: String
    let ready: Bool
}

struct Readiness {
    var milOn: Bool
    var diesel: Bool
    var items: [ReadyItem]
}

// MARK: - Сервис: UDS поверх ELM327

extension OBDService {
    func nrcText(_ code: UInt8) -> String {
        switch code {
        case 0x10: return "общий отказ"
        case 0x11: return "служба не поддерживается"
        case 0x12: return "подфункция не поддерживается"
        case 0x13: return "неверная длина запроса"
        case 0x14: return "слишком длинный ответ"
        case 0x21: return "блок занят, повторите"
        case 0x22: return "условия не выполнены (зажигание, двигатель, скорость, напряжение)"
        case 0x24: return "неверная последовательность запросов"
        case 0x31: return "адрес или значение вне допустимого диапазона"
        case 0x33: return "доступ закрыт: нужна разблокировка (Security Access). Приложение не содержит обхода защиты производителя"
        case 0x35: return "неверный ключ доступа"
        case 0x36: return "превышено число попыток доступа"
        case 0x37: return "подождите перед новой попыткой"
        case 0x70: return "загрузка/выгрузка не принята"
        case 0x72: return "ошибка программирования"
        case 0x78: return "блок обрабатывает запрос"
        case 0x7E: return "не поддерживается в текущей сессии"
        case 0x7F: return "служба не поддерживается в текущей сессии"
        default: return "причина не указана"
        }
    }

    /// Выполняет набор запросов к конкретному блоку, затем возвращает адаптер в обычный режим.
    func withECU<T>(request: String, response: String, _ body: () async throws -> T) async throws -> T {
        guard isConnected else { throw OBDError.notConnected }
        guard isCAN else {
            throw OBDError.message("Эти функции работают только по шине CAN (UDS). У вашего автомобиля другой протокол.")
        }
        stopLive()
        return try await exclusive { () async throws -> T in
            do {
                for setup in ["ATSH\(request)", "ATCRA\(response)"] {
                    let raw = try await command(setup)
                    guard raw.uppercased().components(separatedBy: .whitespacesAndNewlines).contains("OK") else {
                        throw OBDError.message("Адаптер не подтвердил адресацию ECU.")
                    }
                }
                let result = try await body()
                await restoreOBDHeaders()
                return result
            } catch {
                await restoreOBDHeaders()
                throw error
            }
        }
    }

    private func restoreOBDHeaders() async {
        _ = try? await command("ATSH7DF")
        _ = try? await command("ATCRA")
    }

    func udsRequest(_ req: [UInt8], timeout: Double = 4) async throws -> [UInt8] {
        let hex = req.map { String(format: "%02X", $0) }.joined()
        var attempts = 0
        while true {
            let raw = try await command(hex, timeout: timeout)
            guard let p = payloads(from: raw).first(where: { !$0.isEmpty }) else {
                if req.count > 7 {
                    throw OBDError.message("Адаптер не смог отправить длинный запрос. Обычный ELM327 отправляет только короткие кадры; для длинных нужен адаптер на чипе STN (например, OBDLink).")
                }
                throw OBDError.message("Блок не ответил. Проверьте адрес блока, зажигание и поддержку UDS.")
            }
            if p[0] == 0x7F, p.count >= 3 {
                if [UInt8(0x22), 0x23, 0x3E].contains(req[0]), p[2] == 0x21 && attempts < 4 {
                    attempts += 1
                    try await Task.sleep(nanoseconds: 400_000_000)
                    continue
                }
                throw OBDError.message("Блок отклонил запрос: \(nrcText(p[2])) (код 0x\(String(format: "%02X", p[2])))")
            }
            guard p[0] == req[0] &+ 0x40 else {
                throw OBDError.message("Неожиданный ответ блока: \(p.prefix(6).map { String(format: "%02X", $0) }.joined(separator: " "))")
            }
            return p
        }
    }

    func readDID(_ did: UInt16) async throws -> [UInt8] {
        let p = try await udsRequest([0x22, UInt8(did >> 8), UInt8(did & 0xFF)])
        return Array(p.dropFirst(3))
    }

    func writeDID(_ did: UInt16, _ data: [UInt8]) async throws {
        _ = try await udsRequest([0x2E, UInt8(did >> 8), UInt8(did & 0xFF)] + data, timeout: 8)
    }

    func readMemory(address: UInt32, size: Int, addrBytes: Int) async throws -> [UInt8] {
        let n = min(max(addrBytes, 2), 4)
        let alfid = UInt8((1 << 4) | n)   // 1 байт размера, n байт адреса
        var req: [UInt8] = [0x23, alfid]
        for i in stride(from: n - 1, through: 0, by: -1) { req.append(UInt8((address >> UInt32(8 * i)) & 0xFF)) }
        req.append(UInt8(min(max(size, 1), 255)))
        let p = try await udsRequest(req, timeout: 6)
        return Array(p.dropFirst(1))
    }

    func probeECU(_ req: Int) async -> Bool {
        do {
            return try await withECU(request: String(format: "%X", req), response: String(format: "%X", req + 8)) { () async throws -> Bool in
                let raw = try await command("3E00", timeout: 1.5)
                return !payloads(from: raw).isEmpty
            }
        } catch {
            return false
        }
    }

    /// Read-only probe for an explicitly supplied 11-bit CAN request/response pair.
    /// No FCA address assumptions are made by the application.
    func probeECU(request: String, response: String) async -> Bool {
        do {
            return try await withECU(request: request, response: response) { () async throws -> Bool in
                let raw = try await command("3E00", timeout: 2.0)
                return !payloads(from: raw).isEmpty
            }
        } catch {
            return false
        }
    }

    func readVoltage() async -> Double? {
        guard isConnected else { return nil }
        let raw = try? await exclusive { () async throws -> String in try await command("0142", timeout: 3) }
        guard let raw,
              let p = payloads(from: raw).first(where: { $0.count >= 4 && $0[0] == 0x41 && $0[1] == 0x42 }) else { return nil }
        return (Double(p[2]) * 256 + Double(p[3])) / 1000
    }

    func readReadiness() async throws -> Readiness {
        guard isConnected else { throw OBDError.notConnected }
        return try await exclusive { () async throws -> Readiness in
            let raw = try await command("0101", timeout: 6)
            guard let p = payloads(from: raw).first(where: { $0.count >= 6 && $0[0] == 0x41 && $0[1] == 0x01 }) else {
                throw OBDError.message("Блок не вернул статус мониторов.")
            }
            let a = p[2], b = p[3], c = p[4], d = p[5]
            let diesel = b & 0x08 != 0
            var items: [ReadyItem] = []
            func add(_ name: String, _ supported: Bool, _ incomplete: Bool) {
                if supported { items.append(ReadyItem(name: name, ready: !incomplete)) }
            }
            add("Пропуски зажигания", b & 0x01 != 0, b & 0x10 != 0)
            add("Топливная система", b & 0x02 != 0, b & 0x20 != 0)
            add("Компоненты двигателя", b & 0x04 != 0, b & 0x40 != 0)
            let petrol: [String?] = ["Катализатор", "Подогрев катализатора", "Система паров топлива (EVAP)", "Вторичный воздух",
                                     "Кондиционер (хладагент)", "Кислородный датчик", "Подогрев кислородного датчика", "EGR / VVT"]
            let diesels: [String?] = ["Катализатор NMHC", "Катализатор NOx / SCR", nil, "Давление наддува", nil,
                                      "Датчик выхлопных газов", "Сажевый фильтр (PM)", "EGR / VVT"]
            let names = diesel ? diesels : petrol
            for bit in 0..<8 {
                if let n = names[bit] { add(n, c & UInt8(1 << bit) != 0, d & UInt8(1 << bit) != 0) }
            }
            return Readiness(milOn: a & 0x80 != 0, diesel: diesel, items: items)
        }
    }

    func readCalibrationInfo() async throws -> [InfoItem] {
        guard isConnected else { throw OBDError.notConnected }
        return try await exclusive { () async throws -> [InfoItem] in
            var out: [InfoItem] = []
            let list: [(UInt8, String, Bool)] = [(0x04, "ID калибровки (прошивки)", true),
                                                 (0x06, "Контрольная сумма калибровки (CVN)", false),
                                                 (0x0A, "Имя блока управления", true)]
            for (pid, title, ascii) in list {
                guard let raw = try? await command(String(format: "09%02X", pid), timeout: 6) else { continue }
                for p in payloads(from: raw) where p.count > 3 && p[0] == 0x49 && p[1] == pid {
                    let data = Array(p.dropFirst(3))
                    if ascii {
                        let step = pid == 0x04 ? 16 : data.count
                        var i = 0
                        while i < data.count {
                            let part = data[i..<min(i + step, data.count)].filter { $0 >= 0x20 && $0 < 0x7F }
                            let s = String(decoding: part, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                            if !s.isEmpty { out.append(InfoItem(title: title, value: s)) }
                            i += step
                        }
                    } else {
                        out.append(InfoItem(title: title, value: data.map { String(format: "%02X", $0) }.joined(separator: " ")))
                    }
                }
            }
            return out
        }
    }
}

// MARK: - Сервис: хранилище профилей и операции

let profileTemplateJSON = """
{
  "functions": [
    {
      "name": "Название функции",
      "note": "Что делает и для какой модели (из вашей документации)",
      "requestID": "7E0",
      "responseID": "7E8",
      "did": "0000",
      "byteIndex": 0,
      "mask": "01",
      "bitSetMeansOn": true
    }
  ],
  "routines": [
    {
      "name": "Название процедуры",
      "note": "Условия запуска",
      "requestID": "7E0",
      "responseID": "7E8",
      "routineID": "0000",
      "option": "",
      "extendedSession": true,
      "steps": ["Шаг 1", "Шаг 2"]
    }
  ]
}
"""

struct WK2ModuleRecord: Identifiable, Codable {
    var id: String { request }
    let request: String
    let response: String
    let partNumber: String
    let softwareNumber: String
    let vin: String
    let scannedAt: Date
}

struct WK2ModuleMapView: View {
    @EnvironmentObject var kit: ServiceKit

    private var expectedModules: [String] {
        Array(Set(WK2CatalogData.entries.flatMap { entry in
            entry.module.components(separatedBy: "/").map { $0.trimmingCharacters(in: .whitespaces) }
        }.filter { !$0.isEmpty })).sorted()
    }

    private func isIdentified(_ record: WK2ModuleRecord) -> Bool {
        !record.partNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !record.softwareNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Карта модулей WK2", subtitle: "Фактические ответы отдельно от справочного списка")
            Text("Карта не назначает ECU роль по адресу. Идентификация отмечается только при наличии реально считанного номера детали или ПО. Совпадение с BCM, ABS и другими системами пока не подтверждено.")
                .font(.caption).foregroundStyle(Theme.text2)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Последний поиск")
                    Spacer()
                    Text(kit.lastECUScanAt?.formatted(date: .abbreviated, time: .shortened) ?? "Не выполнялся")
                        .foregroundStyle(Theme.text2)
                }
                .font(.caption)
                Text("Область проверки: только стандартные адреса OBD/UDS 7E0–7E7. Отрицательный ответ означает «не обнаружен в этой проверке», а не «блок отсутствует». CAN-MS, кузовные сети, радио Uconnect и блоки за SGW здесь не подтверждаются.")
                    .font(.caption2).foregroundStyle(Theme.warn)
            }
            .padding(9)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 8) {
                Text("ОБНАРУЖЕННЫЕ ECU").font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                if kit.wk2ModuleInventory.isEmpty {
                    Text("Нет сохранённых ответивших блоков. Выполните поиск ECU и сохраните результаты.")
                        .font(.caption).foregroundStyle(Theme.text2)
                } else {
                    ForEach(kit.wk2ModuleInventory.sorted { $0.scannedAt > $1.scannedAt }) { record in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(record.request) → \(record.response)")
                                    .font(.subheadline.weight(.semibold).monospaced()).foregroundStyle(.white)
                                Spacer()
                                Pill(text: isIdentified(record) ? "Идентификаторы считаны" : "Адрес обнаружен", color: isIdentified(record) ? Theme.ok : Theme.warn)
                            }
                            Text("Роль блока: не определена")
                                .font(.caption).foregroundStyle(Theme.warn)
                            Text(record.partNumber.isEmpty ? "Номер детали: нет данных" : "Номер детали: \(record.partNumber)")
                                .font(.caption).foregroundStyle(Theme.text2)
                            Text(record.softwareNumber.isEmpty ? "ПО: нет данных" : "ПО: \(record.softwareNumber)")
                                .font(.caption).foregroundStyle(Theme.text2)
                            Text("Проверено: \(record.scannedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption2).foregroundStyle(Theme.text2)
                        }
                        .padding(.vertical, 5)
                        Divider().overlay(Theme.stroke)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                Text("СИСТЕМЫ ИЗ СПРАВОЧНИКА").font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                Text("Это ожидаемые направления проверки, а не список фактически установленных блоков.")
                    .font(.caption2).foregroundStyle(Theme.text2)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                    ForEach(expectedModules, id: \.self) { module in
                        HStack(spacing: 6) {
                            Image(systemName: "questionmark.circle")
                                .foregroundStyle(Theme.warn)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(module).font(.caption.weight(.semibold)).foregroundStyle(.white)
                                Text("Не проверен / нет данных")
                                    .font(.system(size: 10)).foregroundStyle(Theme.text2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
                    }
                }
            }
        }
        .card()
    }
}

final class ServiceKit: ObservableObject {
    @Published var functions: [FunctionProfile] = [] { didSet { save(functions, "sk.functions") } }
    @Published var routines: [RoutineProfile] = [] { didSet { save(routines, "sk.routines") } }
    @Published var backups: [CodingBackup] = [] { didSet { save(backups, "sk.backups") } }
    @Published var functionStates: [String: Bool] = [:]
    @Published var functionMatchNotes: [String: String] = [:]

    @Published var busyText: String?
    @Published var message: String?
    @Published var error: String?

    @Published var calibItems: [InfoItem] = []
    @Published var foundECUs: [ECUAddress] = []
    @Published var lastECUScanAt: Date? {
        didSet {
            if let date = lastECUScanAt {
                UserDefaults.standard.set(date, forKey: "sk.ecu.lastScanAt")
            } else {
                UserDefaults.standard.removeObject(forKey: "sk.ecu.lastScanAt")
            }
        }
    }
    @Published var supportedCapabilities: [OBDPIDCapability] = []
    @Published var ecuInfo: [InfoItem] = []
    @Published var ecuInfoByAddress: [String: [InfoItem]] = [:]
    @Published var wk2ModuleInventory: [WK2ModuleRecord] = []

    @Published var dumpProgress = 0.0
    @Published var dumpBytes = 0
    @Published var dumpURL: URL?
    private var cancelFlag = false

    init() {
        functions = load("sk.functions") ?? []
        routines = load("sk.routines") ?? []
        backups = load("sk.backups") ?? []
        wk2ModuleInventory = load("sk.wk2.module.inventory") ?? []
        lastECUScanAt = UserDefaults.standard.object(forKey: "sk.ecu.lastScanAt") as? Date
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let d = try? JSONEncoder().encode(value) { UserDefaults.standard.set(d, forKey: key) }
    }

    private func load<T: Decodable>(_ key: String) -> T? {
        guard let d = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    func clearStatus() { error = nil; message = nil }

    private func run(_ title: String, _ work: @MainActor () async throws -> String?) async {
        busyText = title
        error = nil
        message = nil
        defer { busyText = nil }
        do {
            message = try await work()
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
            Haptics.warning()
        }
    }

    // Разбор полей
    private func addr(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespaces).uppercased()
        guard (1...3).contains(t.count), let v = Int(t, radix: 16), v <= 0x7FF else { return nil }
        return t
    }

    private func parse(_ req: String, _ resp: String, _ id: String, _ mask: String = "01") throws -> (String, String, UInt16, UInt8) {
        guard let r = addr(req), let s = addr(resp),
              let d = UInt16(id.trimmingCharacters(in: .whitespaces), radix: 16),
              let m = UInt8(mask.trimmingCharacters(in: .whitespaces), radix: 16), m != 0 else {
            throw OBDError.message("Проверьте поля профиля: адреса блока (например, 7E0 и 7E8), идентификатор (HEX, до 4 символов) и маска (HEX, не 00).")
        }
        return (r, s, d, m)
    }

    private func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }

    static func text(_ d: [UInt8]) -> String {
        let printable = d.allSatisfy { $0 >= 0x20 && $0 < 0x7F }
        if printable && !d.isEmpty { return String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespaces) }
        return d.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    private func checkVoltage(_ obd: OBDService) async throws {
        // Изменяющие операции запрещены, если адаптер не смог подтвердить напряжение.
        guard let voltage = await obd.readVoltage() else {
            throw OBDError.message("Не удалось измерить напряжение через OBD. Запись/процедура остановлена. Проверьте адаптер и питание автомобиля.")
        }
        guard voltage >= 12.0 else {
            throw OBDError.message(String(format: "Напряжение бортсети %.1f В — ниже минимального порога приложения 12,0 В. Подключите стабилизированный источник питания и повторите.", voltage))
        }
    }

    // Импорт
    func importPack(_ text: String) throws -> String {
        guard let data = text.data(using: .utf8),
              let pack = try? JSONDecoder().decode(ProfilePack.self, from: data) else {
            throw OBDError.message("Не удалось разобрать JSON. Скопируйте шаблон и проверьте формат.")
        }
        var nf = 0, nr = 0
        for f in pack.functions ?? [] where !functions.contains(where: { $0.id == f.id }) { functions.append(f); nf += 1 }
        for r in pack.routines ?? [] where !routines.contains(where: { $0.id == r.id }) { routines.append(r); nr += 1 }
        return "Добавлено: функций — \(nf), процедур — \(nr)"
    }

    // Готовность, версии, блоки
    func loadCalibration(obd: OBDService) async {
        await run("Чтение идентификаторов…") {
            self.calibItems = try await obd.readCalibrationInfo()
            return self.calibItems.isEmpty ? "Блок не сообщил идентификаторы калибровки." : nil
        }
    }

    @MainActor
    func loadOBDCapabilities(obd: OBDService) async {
        await run("Проверка поддерживаемых OBD-II PID…") {
            try await obd.readSupportedOBDPIDs()
            self.supportedCapabilities = obd.supportedOBDPIDs
            return self.supportedCapabilities.isEmpty
                ? "Поддерживаемые параметры не определены."
                : "Подтверждена поддержка параметров: \(self.supportedCapabilities.count)."
        }
    }

    func scanECUs(obd: OBDService) async {
        foundECUs = []
        await run("Поиск блоков…") {
            var found: [ECUAddress] = []
            for i in 0...7 {
                self.busyText = "Поиск блоков… \(i + 1)/8"
                if await obd.probeECU(0x7E0 + i) {
                    found.append(ECUAddress(request: String(format: "%X", 0x7E0 + i), response: String(format: "%X", 0x7E8 + i)))
                }
            }
            self.foundECUs = found
            self.lastECUScanAt = Date()
            return found.isEmpty
                ? "В этой проверке нет ответов на стандартных адресах 7E0–7E7. Это не означает, что автомобиль не имеет других ECU: блоки на других шинах/адресах, за шлюзом или с неподдерживаемой адресацией этим поиском не проверяются."
                : "Ответили ECU: \(found.count). Проверены только стандартные диагностические пары 7E0–7E7 / 7E8–7EF; остальные сети и OEM-модули не сканировались."
        }
    }

    /// Checks one manually supplied address pair using TesterPresent only.
    /// Addresses must come from verified documentation for the exact vehicle/interface.
    func scanManualECU(request: String, response: String, obd: OBDService) async {
        // addr() уже проверяет HEX-формат и диапазон 000–7FF; значения остаются строками для CAN-команд.
        guard let req = addr(request), let resp = addr(response), req != resp else {
            message = "Укажите два разных 11-битных CAN ID в HEX (000–7FF), взятых из документации на конкретный блок."
            return
        }
        let requestHex = String(format: "%03X", req)
        let responseHex = String(format: "%03X", resp)
        await run("Проверка указанного ECU…") {
            guard await obd.probeECU(request: requestHex, response: responseHex) else {
                return "Ответа по паре \(requestHex) → \(responseHex) нет. Это не доказывает отсутствие блока: адресация, шлюз или адаптер могут не поддерживаться."
            }
            if !self.foundECUs.contains(where: { $0.request == requestHex && $0.response == responseHex }) {
                self.foundECUs.append(ECUAddress(request: requestHex, response: responseHex))
            }
            return "Блок ответил на диагностический TesterPresent по паре \(requestHex) → \(responseHex). Считайте идентификаторы для уточнения типа ECU."
        }
    }

    func readECUInfo(request: String, response: String, obd: OBDService) async {
        ecuInfo = []
        await run("Чтение идентификаторов блока…") {
            guard let r = self.addr(request), let s = self.addr(response) else {
                throw OBDError.message("Неверный адрес блока.")
            }
            let dids: [(UInt16, String)] = [
                (0xF190, "VIN"), (0xF187, "Номер детали (производитель)"), (0xF188, "Номер ПО блока"),
                (0xF189, "Версия ПО блока"), (0xF18A, "Поставщик"), (0xF18C, "Серийный номер"),
                (0xF191, "Номер железа (HW)"), (0xF194, "Номер ПО поставщика"), (0xF195, "Версия ПО поставщика"),
                (0xF18B, "Дата производства")]
            var items: [InfoItem] = []
            try await obd.withECU(request: r, response: s) { () async throws -> Void in
                _ = try? await obd.udsRequest([0x10, 0x03])
                for (did, title) in dids {
                    if let d = try? await obd.readDID(did), !d.isEmpty {
                        items.append(InfoItem(title: title, value: ServiceKit.text(d)))
                    }
                }
            }
            self.ecuInfo = items
            self.ecuInfoByAddress[r] = items
            return items.isEmpty ? "Блок не отдал стандартные идентификаторы (многие блоки закрывают их)." : nil
        }
    }

    // Jeep WK2: последовательно читает только стандартные диагностические DID с уже найденных адресов.
    // Это read-only операция; неподдерживаемые идентификаторы пропускаются.
    func readAllFoundECUIdentifiers(obd: OBDService) async {
        guard !foundECUs.isEmpty else {
            message = "Сначала выполните поиск ECU."
            return
        }
        await run("Чтение идентификаторов ECU…") {
            let dids: [(UInt16, String)] = [
                (0xF190, "VIN"),
                (0xF187, "Номер детали (производитель)"),
                (0xF188, "Номер ПО блока"),
                (0xF189, "Версия ПО блока"),
                (0xF18A, "Поставщик"),
                (0xF18C, "Серийный номер"),
                (0xF191, "Номер железа (HW)")
            ]
            var readable = 0
            var failures = 0
            for (index, ecu) in self.foundECUs.enumerated() {
                self.busyText = "Чтение ECU… \(index + 1)/\(self.foundECUs.count)"
                do {
                    var items: [InfoItem] = []
                    try await obd.withECU(request: ecu.request, response: ecu.response) { () async throws -> Void in
                        _ = try? await obd.udsRequest([0x10, 0x03])
                        for (did, title) in dids {
                            if let bytes = try? await obd.readDID(did), !bytes.isEmpty {
                                items.append(InfoItem(title: title, value: ServiceKit.text(bytes)))
                            }
                        }
                    }
                    self.ecuInfoByAddress[ecu.request] = items
                    if !items.isEmpty { readable += 1 }
                } catch {
                    failures += 1
                }
            }
            self.ecuInfo = self.foundECUs.first.flatMap { self.ecuInfoByAddress[$0.request] } ?? []
            return "Идентификаторы прочитаны: \(readable) из \(self.foundECUs.count) блоков. Ошибок связи: \(failures). Неподдерживаемые DID пропущены."
        }
    }

    // Jeep WK2: сохраняем только обнаруженные адреса и реально считанные идентификаторы.
    @MainActor
    func saveWK2ModuleInventory(obd: OBDService) -> String {
        guard !foundECUs.isEmpty else { return "Сначала выполните поиск ECU 7E0–7E7." }
        let now = Date()
        for ecu in foundECUs {
            let items = ecuInfoByAddress[ecu.request] ?? []
            let part = items.first(where: { $0.title == "Номер детали (производитель)" })?.value ?? ""
            let software = items.first(where: { $0.title == "Номер ПО блока" })?.value
                ?? items.first(where: { $0.title == "Версия ПО блока" })?.value ?? ""
            let record = WK2ModuleRecord(request: ecu.request, response: ecu.response,
                partNumber: part, softwareNumber: software, vin: obd.vin, scannedAt: now)
            if let index = wk2ModuleInventory.firstIndex(where: { $0.request == ecu.request }) {
                wk2ModuleInventory[index] = record
            } else {
                wk2ModuleInventory.append(record)
            }
        }
        save(wk2ModuleInventory, "sk.wk2.module.inventory")
        return "Сохранено блоков: \(foundECUs.count). Названия неизвестных модулей не предполагаются."
    }

    func removeWK2ModuleRecord(request: String) {
        wk2ModuleInventory.removeAll { $0.request == request }
        save(wk2ModuleInventory, "sk.wk2.module.inventory")
    }

    // Read-only matching requires verified vehicle criteria and an exact ECU part number.
    func scanCompatibleFunctions(obd: OBDService, make: String, model: String, year: String, engine: String) async {
        await run("Сопоставление функций с автомобилем…") {
            guard obd.vin.count == 17 else { throw OBDError.message("Сначала считайте корректный VIN автомобиля.") }
            guard !self.foundECUs.isEmpty else { throw OBDError.message("Сначала выполните поиск ECU и прочитайте идентификаторы блоков.") }
            let vehicleMake = make.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let vehicleModel = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !vehicleMake.isEmpty, !vehicleModel.isEmpty, let modelYear = Int(year) else {
                throw OBDError.message("Не удалось определить марку, модель или год по VIN. Уточните данные автомобиля.")
            }
            var notes: [String: String] = [:]
            var readCount = 0
            for profile in self.functions {
                guard profile.isVerified == true,
                      !(profile.evidenceSource ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      let from = profile.yearFrom, let to = profile.yearTo, from <= modelYear, to >= modelYear,
                      let requiredMake = profile.vehicleMake?.lowercased(), !requiredMake.isEmpty,
                      vehicleMake.contains(requiredMake) || requiredMake.contains(vehicleMake),
                      let requiredModel = profile.vehicleModel?.lowercased(), !requiredModel.isEmpty,
                      vehicleModel.contains(requiredModel) || requiredModel.contains(vehicleModel),
                      let requiredPart = profile.ecuPartNumber?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !requiredPart.isEmpty else {
                    notes[profile.id] = "Нет подтверждённого профиля для этого автомобиля — заблокировано"
                    continue
                }
                if let requiredEngine = profile.engineCode?.lowercased(), !requiredEngine.isEmpty,
                   !engine.lowercased().contains(requiredEngine) {
                    notes[profile.id] = "Код двигателя не совпадает — заблокировано"
                    continue
                }
                guard let ecu = self.foundECUs.first(where: { $0.request.caseInsensitiveCompare(profile.requestID) == .orderedSame }),
                      let identifiers = self.ecuInfoByAddress[ecu.request],
                      let part = identifiers.first(where: { $0.title == "Номер детали (производитель)" })?.value,
                      part.localizedCaseInsensitiveContains(requiredPart) else {
                    notes[profile.id] = "Не подтверждён точный номер детали нужного ECU"
                    continue
                }
                do {
                    let (rid, response, did, mask) = try self.parse(profile.requestID, profile.responseID, profile.did, profile.mask)
                    let bytes = try await obd.withECU(request: rid, response: response) { () async throws -> [UInt8] in
                        _ = try? await obd.udsRequest([0x10, 0x03])
                        return try await obd.readDID(did)
                    }
                    guard profile.byteIndex >= 0, profile.byteIndex < bytes.count else {
                        notes[profile.id] = "Ответ ECU не соответствует длине профиля"
                        continue
                    }
                    let bitSet = (bytes[profile.byteIndex] & mask) == mask
                    let enabled = bitSet == profile.bitSetMeansOn
                    self.functionStates[profile.id] = enabled
                    notes[profile.id] = enabled ? "Подтверждено чтением: включено" : "Подтверждено чтением: выключено"
                    readCount += 1
                } catch {
                    notes[profile.id] = "Не удалось прочитать состояние: \(error.localizedDescription)"
                }
            }
            self.functionMatchNotes = notes
            return "Фактически прочитано совместимых функций: \(readCount). Неподтверждённые профили оставлены заблокированными."
        }
    }

    // Скрытые функции
    func readFunction(_ p: FunctionProfile, obd: OBDService) async {
        await run("Чтение состояния…") {
            let (rid, resp, did, mask) = try self.parse(p.requestID, p.responseID, p.did, p.mask)
            let value: [UInt8] = try await obd.withECU(request: rid, response: resp) { () async throws -> [UInt8] in
                _ = try? await obd.udsRequest([0x10, 0x03])
                return try await obd.readDID(did)
            }
            guard p.byteIndex >= 0, p.byteIndex < value.count else {
                throw OBDError.message("В блоке данных \(value.count) байт, а в профиле указан байт №\(p.byteIndex). Профиль не подходит этому автомобилю.")
            }
            let bitsSet = (value[p.byteIndex] & mask) == mask
            let on = bitsSet == p.bitSetMeansOn
            self.functionStates[p.id] = on
            return on ? "Сейчас: включено" : "Сейчас: выключено"
        }
    }

    func setFunction(_ p: FunctionProfile, enable: Bool, obd: OBDService, vehicleMake: String, vehicleModel: String, vehicleYear: String, engine: String) async {
        await run("Запись настройки…") {
            let (rid, resp, did, mask) = try self.parse(p.requestID, p.responseID, p.did, p.mask)
            let actualMake = vehicleMake.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let actualModel = vehicleModel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard p.isVerified == true,
                  !(p.evidenceSource ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let requiredMake = p.vehicleMake?.lowercased(), !requiredMake.isEmpty,
                  actualMake.contains(requiredMake) || requiredMake.contains(actualMake),
                  let requiredModel = p.vehicleModel?.lowercased(), !requiredModel.isEmpty,
                  actualModel.contains(requiredModel) || requiredModel.contains(actualModel),
                  let actualYear = Int(vehicleYear),
                  let from = p.yearFrom, let to = p.yearTo, from <= actualYear, to >= actualYear,
                  let requiredPart = p.ecuPartNumber?.trimmingCharacters(in: .whitespacesAndNewlines), !requiredPart.isEmpty,
                  p.engineCode == nil || p.engineCode!.isEmpty || engine.localizedCaseInsensitiveContains(p.engineCode!) else {
                throw OBDError.message("Запись заблокирована: профиль не подтверждён для фактической марки, модели, года, двигателя и ECU. Нужен проверенный профиль с источником документации и номером блока.")
            }
            try await self.checkVoltage(obd)
            return try await obd.withECU(request: rid, response: resp) { () async throws -> String in
                _ = try await obd.udsRequest([0x10, 0x03])
                let ecuPartBytes = try await obd.readDID(0xF187)
                let actualPart = ServiceKit.text(ecuPartBytes)
                guard !ecuPartBytes.isEmpty, actualPart.localizedCaseInsensitiveContains(requiredPart) else {
                    throw OBDError.message("Запись заблокирована: номер детали ECU не совпадает с профилем. Получено: \(actualPart)")
                }
                let original = try await obd.readDID(did)
                guard p.byteIndex >= 0, p.byteIndex < original.count else {
                    throw OBDError.message("В блоке данных \(original.count) байт, а в профиле указан байт №\(p.byteIndex). Профиль не подходит этому автомобилю.")
                }
                var new = original
                if enable == p.bitSetMeansOn { new[p.byteIndex] |= mask } else { new[p.byteIndex] &= ~mask }
                if new == original { return "Функция уже в нужном состоянии, запись не потребовалась." }

                // Сначала резервная копия исходного значения
                self.backups.insert(CodingBackup(date: Date(), profileName: p.name, requestID: rid, responseID: resp,
                                                 did: p.did, originalHex: self.hex(original), newHex: self.hex(new)), at: 0)

                try await obd.writeDID(did, new)
                let check = try await obd.readDID(did)
                guard check == new else {
                    throw OBDError.message("Запись выполнена, но проверка не совпала. Восстановите значение из резервной копии (раздел «Резервные копии»).")
                }
                self.functionStates[p.id] = enable
                return "Готово. Выключите зажигание на 1–2 минуты, затем включите — блок применит настройку."
            }
        }
    }

    func rollback(_ b: CodingBackup, obd: OBDService) async {
        await run("Восстановление значения…") {
            let (rid, resp, did, _) = try self.parse(b.requestID, b.responseID, b.did)
            let data = b.originalHex.split(separator: " ").compactMap { UInt8($0, radix: 16) }
            guard !data.isEmpty else { throw OBDError.message("Резервная копия повреждена.") }
            try await self.checkVoltage(obd)
            return try await obd.withECU(request: rid, response: resp) { () async throws -> String in
                _ = try await obd.udsRequest([0x10, 0x03])
                try await obd.writeDID(did, data)
                let check = try await obd.readDID(did)
                guard check == data else { throw OBDError.message("Значение записано, но проверка не совпала.") }
                return "Исходное значение восстановлено. Выключите зажигание на 1–2 минуты."
            }
        }
    }

    // Калибровки и адаптации
    func runRoutine(_ r: RoutineProfile, obd: OBDService) async {
        await run("Выполнение процедуры…") {
            let (rid, resp, id, _) = try self.parse(r.requestID, r.responseID, r.routineID)
            guard r.isVerified == true,
                  !(r.evidenceSource ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !(r.ecuPartNumber ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  (r.vehicleMake ?? "").lowercased() == "jeep",
                  (r.vehicleModel ?? "").lowercased().contains("grand cherokee"),
                  (r.yearFrom ?? 0) <= 2014, (r.yearTo ?? 9999) >= 2014,
                  (r.engineCode ?? "").lowercased().contains("pentastar") else {
                throw OBDError.message("Процедура заблокирована: нет подтверждённой документации и соответствия конкретному ECU Jeep WK2 2014 3.6 Pentastar.")
            }
            let opt = r.option.split(separator: " ").compactMap { UInt8($0, radix: 16) }
            try await self.checkVoltage(obd)
            return try await obd.withECU(request: rid, response: resp) { () async throws -> String in
                if r.extendedSession { _ = try await obd.udsRequest([0x10, 0x03]) }
                let p = try await obd.udsRequest([0x31, 0x01, UInt8(id >> 8), UInt8(id & 0xFF)] + opt, timeout: 20)
                return "Блок подтвердил запуск. Ответ: \(self.hex(Array(p.prefix(12))))"
            }
        }
    }

    // Чтение памяти блока
    func cancelDump() { cancelFlag = true }

    func dump(request: String, response: String, start: UInt32, length: Int, chunk: Int, addrBytes: Int, obd: OBDService) async {
        cancelFlag = false
        dumpProgress = 0
        dumpBytes = 0
        dumpURL = nil
        await run("Чтение памяти блока…") {
            guard let rid = self.addr(request), let resp = self.addr(response) else {
                throw OBDError.message("Неверный адрес блока.")
            }
            try await self.checkVoltage(obd)
            let total = min(max(length, 1), 1_048_576)
            var data = Data()
            try await obd.withECU(request: rid, response: resp) { () async throws -> Void in
                _ = try? await obd.udsRequest([0x10, 0x03])
                var offset = 0
                var n = 0
                while offset < total {
                    if self.cancelFlag { break }
                    let size = min(chunk, total - offset)
                    let addr = UInt32(truncatingIfNeeded: UInt64(start) + UInt64(offset))
                    let bytes = try await obd.readMemory(address: addr, size: size, addrBytes: addrBytes)
                    if bytes.isEmpty { throw OBDError.message("Блок вернул пустые данные по адресу 0x\(String(format: "%X", addr)).") }
                    data.append(contentsOf: bytes)
                    offset += bytes.count
                    n += 1
                    self.dumpBytes = data.count
                    self.dumpProgress = min(Double(offset) / Double(total), 1)
                    if n % 20 == 0 { _ = try? await obd.udsRequest([0x3E, 0x00], timeout: 2) }
                }
            }
            guard !data.isEmpty else { throw OBDError.message("Данные не прочитаны.") }
            let name = "ecu_\(rid)_\(String(format: "%08X", start)).bin"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try data.write(to: url)
            self.dumpURL = url
            return (self.cancelFlag ? "Остановлено. " : "") + "Сохранено \(data.count) байт. Нажмите «Поделиться», чтобы сохранить файл в «Файлы»."
        }
    }
}

// MARK: - Сервис: общие элементы интерфейса

extension View {
    func fieldStyle() -> some View {
        self.padding(12)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .foregroundStyle(.white)
    }
    func dim(_ c: Bool) -> some View { self.opacity(c ? 0.45 : 1).disabled(c) }
}

struct Screen<Content: View>: View {
    let title: String
    let content: Content
    @EnvironmentObject var kit: ServiceKit

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) { content }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .padding(.bottom, 24)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear { kit.clearStatus() }
    }
}

struct KitStatus: View {
    @EnvironmentObject var kit: ServiceKit
    var body: some View {
        VStack(spacing: 10) {
            if let b = kit.busyText {
                HStack(spacing: 10) { ProgressView().tint(.white); Text(b).foregroundStyle(.white) }
                    .font(.subheadline).card()
            }
            if let e = kit.error {
                Label(e, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline).foregroundStyle(Theme.bad).card()
            }
            if let m = kit.message {
                Label(m, systemImage: "checkmark.circle.fill")
                    .font(.subheadline).foregroundStyle(Theme.ok).card()
            }
        }
    }
}

struct NeedConnection: View {
    var body: some View {
        Label("Сначала подключитесь к адаптеру на вкладке «Связь».", systemImage: "antenna.radiowaves.left.and.right.slash")
            .font(.subheadline).foregroundStyle(Theme.warn).card()
    }
}

struct SafetyNote: View {
    var body: some View {
        Label {
            Text("Перед началом: подключите зарядное устройство или держите двигатель заведённым, зажигание включено, потребители выключены. Не отключайте адаптер и не закрывайте приложение во время записи.")
                .font(.footnote).foregroundStyle(Theme.text2)
        } icon: {
            Image(systemName: "bolt.batteryblock.fill").foregroundStyle(Theme.warn)
        }
        .card()
    }
}

struct HexField: View {
    let title: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Theme.text2)
            TextField(title, text: $text)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .fieldStyle()
        }
    }
}

struct RiskGate<Content: View>: View {
    let title: String
    let content: Content
    @AppStorage("advancedAccepted") private var accepted = false

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        Screen(title: title) {
            if accepted { content } else { gate }
        }
    }

    private var gate: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "exclamationmark.shield.fill").font(.system(size: 42)).foregroundStyle(Theme.warn)
            Text("Расширенные функции").font(.title2.weight(.bold)).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 10) {
                ForEach([
                    "Запись неверных значений может вывести блок из строя или отключить системы безопасности (подушки, ABS, рулевое).",
                    "Меняйте только то, что описано в проверенной документации для вашей модели и года выпуска.",
                    "Не отключайте системы безопасности и контроля выбросов — это опасно и во многих странах незаконно.",
                    "Изменения могут повлиять на гарантию. Ответственность за результат несёте вы.",
                ], id: \.self) { t in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(Theme.warn).padding(.top, 7)
                        Text(t).font(.subheadline).foregroundStyle(.white.opacity(0.9))
                    }
                }
            }
            Button { accepted = true } label: { Text("Понимаю риски, продолжить") }
                .buttonStyle(GlowButtonStyle())
        }
        .card(padding: 20)
    }
}

struct ConfirmSheet: View {
    let title: String
    let details: String
    let actionTitle: String
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var word = ""

    private var ok: Bool { word.trimmingCharacters(in: .whitespaces).uppercased() == "ДА" }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "exclamationmark.shield.fill").font(.system(size: 38)).foregroundStyle(Theme.warn)
                Text(title).font(.title3.weight(.bold)).foregroundStyle(.white)
                Text(details).font(.subheadline).foregroundStyle(Theme.text2)
                Text("Для подтверждения введите слово ДА").font(.footnote).foregroundStyle(Theme.text2)
                TextField("ДА", text: $word).textInputAutocapitalization(.characters).autocorrectionDisabled().fieldStyle()
                Button { onConfirm(); dismiss() } label: { Text(actionTitle) }
                    .buttonStyle(GlowButtonStyle()).dim(!ok)
                Button { dismiss() } label: { Text("Отмена") }
                    .buttonStyle(GhostButtonStyle(color: Theme.text2))
                Spacer()
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
    }
}

struct ImportSheet: View {
    @EnvironmentObject var kit: ServiceKit
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var result: String?
    @State private var failed = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(alignment: .leading, spacing: 12) {
                Text("Импорт профилей").font(.title3.weight(.bold)).foregroundStyle(.white)
                Text("Вставьте JSON с профилями из вашей документации. Образец формата можно скопировать кнопкой ниже.")
                    .font(.footnote).foregroundStyle(Theme.text2)
                TextEditor(text: $text)
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(minHeight: 180)
                    .padding(8)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)
                if let r = result {
                    Text(r).font(.footnote).foregroundStyle(failed ? Theme.bad : Theme.ok)
                }
                HStack(spacing: 10) {
                    Button { text = UIPasteboard.general.string ?? text } label: { Text("Вставить") }
                        .buttonStyle(GhostButtonStyle())
                    Button { UIPasteboard.general.string = profileTemplateJSON; result = "Шаблон скопирован в буфер."; failed = false } label: { Text("Копировать шаблон") }
                        .buttonStyle(GhostButtonStyle())
                }
                Button {
                    do { result = try kit.importPack(text); failed = false; Haptics.success() }
                    catch { result = error.localizedDescription; failed = true; Haptics.warning() }
                } label: { Text("Импортировать") }
                    .buttonStyle(GlowButtonStyle())
                Button { dismiss() } label: { Text("Закрыть") }
                    .buttonStyle(GhostButtonStyle(color: Theme.text2))
                Spacer()
            }
            .padding(20)
        }
    }
}

// MARK: - Сервис: главный экран (плитки)

struct ServiceTile<Dest: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    var expert: Bool = false
    let destination: () -> Dest

    init(title: String, subtitle: String, icon: String, expert: Bool = false, @ViewBuilder destination: @escaping () -> Dest) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.expert = expert
        self.destination = destination
    }

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Spacer()
                    if expert { Pill(text: "Эксперт", color: Theme.warn) }
                }
                Spacer(minLength: 0)
                Text(title).font(.headline).foregroundStyle(.white).multilineTextAlignment(.leading)
                Text(subtitle).font(.caption).foregroundStyle(Theme.text2).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }
}

struct MaintenanceRecord: Identifiable, Codable {
    var id = UUID()
    var date: Date
    var category: String
    var mileage: Int?
    var cost: Double?
    var notes: String
}

struct MaintenanceLogView: View {
    @AppStorage("obdscanner.maintenance.records") private var storedRecords = "[]"
    @State private var records: [MaintenanceRecord] = []
    @State private var date = Date()
    @State private var category = "Замена масла"
    @State private var mileage = ""
    @State private var cost = ""
    @State private var notes = ""

    private let categories = [
        "Замена масла", "Масляный фильтр", "Воздушный фильтр",
        "Салонный фильтр", "Топливный фильтр", "Свечи зажигания",
        "Тормозная система", "Охлаждающая жидкость", "Трансмиссия",
        "Аккумулятор", "Шины", "Другое"
    ]

    private var latestMileage: Int? {
        records.compactMap(\.mileage).max()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(records),
              let json = String(data: data, encoding: .utf8) else { return }
        storedRecords = json
    }

    var body: some View {
        Screen(title: "История обслуживания") {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Журнал автомобиля", subtitle: "Записи хранятся локально на этом iPhone")
                HStack(spacing: 10) {
                    summaryCard(title: "Записей", value: "\(records.count)", icon: "doc.text")
                    summaryCard(title: "Последний пробег", value: latestMileage.map { "\($0) км" } ?? "—", icon: "speedometer")
                }
            }

            SectionHeader(title: "Добавить обслуживание")
            DatePicker("Дата", selection: $date, displayedComponents: .date)
                .datePickerStyle(.compact)
                .tint(Theme.accent)
                .foregroundStyle(.white)
                .card(padding: 12)

            VStack(alignment: .leading, spacing: 8) {
                Text("Вид работ").font(.caption).foregroundStyle(Theme.text2)
                Picker("Вид работ", selection: $category) {
                    ForEach(categories, id: \.self) { Text($0).tag($0) }
                }
                .tint(Theme.accent)
            }
            .card(padding: 12)

            TextField("Пробег, км (необязательно)", text: $mileage)
                .keyboardType(.numberPad).fieldStyle()
            TextField("Стоимость, ₽ (необязательно)", text: $cost)
                .keyboardType(.decimalPad).fieldStyle()
            TextField("Работы, детали, комментарий", text: $notes, axis: .vertical)
                .lineLimit(2...4).fieldStyle()

            Button {
                let km = Int(mileage)
                let price = Double(cost.replacingOccurrences(of: ",", with: "."))
                let record = MaintenanceRecord(date: date, category: category, mileage: km,
                                               cost: price, notes: notes.trimmingCharacters(in: .whitespacesAndNewlines))
                records.insert(record, at: 0)
                records.sort { $0.date > $1.date }
                persist()
                mileage = ""; cost = ""; notes = ""; date = Date()
                Haptics.success()
            } label: {
                Label("Сохранить запись", systemImage: "plus.circle.fill")
            }
            .buttonStyle(GlowButtonStyle())

            SectionHeader(title: "История работ", subtitle: "Новые записи отображаются сверху")
            if records.isEmpty {
                Label("Пока нет записей. Добавьте первое обслуживание.", systemImage: "wrench.and.screwdriver")
                    .font(.subheadline).foregroundStyle(Theme.text2).card()
            } else {
                ForEach(records) { record in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text(record.category).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            Spacer()
                            Text(record.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                        if let km = record.mileage {
                            Label("\(km.formatted()) км", systemImage: "speedometer")
                                .font(.caption).foregroundStyle(Theme.accent)
                        }
                        if let price = record.cost {
                            Text("Стоимость: \(price.formatted(.number.precision(.fractionLength(0...2)))) ₽")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                        if !record.notes.isEmpty {
                            Text(record.notes).font(.subheadline).foregroundStyle(Theme.text2)
                        }
                    }
                    .card(padding: 13)
                    .contextMenu {
                        Button(role: .destructive) {
                            records.removeAll { $0.id == record.id }
                            persist()
                        } label: {
                            Label("Удалить запись", systemImage: "trash")
                        }
                    }
                }
                Button(role: .destructive) {
                    records = []
                    persist()
                } label: {
                    Label("Очистить журнал", systemImage: "trash")
                }
                .buttonStyle(GhostButtonStyle(color: Theme.bad))
            }
            Text("Пробег и стоимость вводятся вручную. Приложение не определяет автоматически регламент ТО и не заменяет рекомендации производителя.")
                .font(.caption).foregroundStyle(Theme.text2)
        }
        .onAppear {
            if let data = storedRecords.data(using: .utf8),
               let saved = try? JSONDecoder().decode([MaintenanceRecord].self, from: data) {
                records = saved
            }
        }
    }

    private func summaryCard(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).foregroundStyle(Theme.accent)
            Text(value).font(.headline).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 12)
    }
}

// MARK: - Напоминания о техническом обслуживании

struct MaintenanceReminder: Identifiable, Codable {
    var id = UUID()
    var title: String
    var dueDate: Date?
    var dueMileage: Int?
}

struct MaintenanceRemindersView: View {
    @AppStorage("obdscanner.maintenance.reminders") private var storedReminders = "[]"
    @AppStorage("obdscanner.maintenance.records") private var storedRecords = "[]"
    @State private var reminders: [MaintenanceReminder] = []
    @State private var title = "Замена масла"
    @State private var useDate = true
    @State private var dueDate = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()
    @State private var mileageText = ""
    @State private var notificationStatus = "Уведомления не запрашивались"

    private let categories = [
        "Замена масла", "Масляный фильтр", "Воздушный фильтр",
        "Салонный фильтр", "Свечи зажигания", "Тормозная система",
        "Охлаждающая жидкость", "Трансмиссия", "Аккумулятор", "Шины", "Другое"
    ]

    private var currentMileage: Int? {
        guard let data = storedRecords.data(using: .utf8),
              let records = try? JSONDecoder().decode([MaintenanceRecord].self, from: data) else { return nil }
        return records.compactMap(\.mileage).max()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(reminders),
              let json = String(data: data, encoding: .utf8) else { return }
        storedReminders = json
    }

    private func status(for reminder: MaintenanceReminder) -> (String, Color) {
        if let date = reminder.dueDate {
            let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()),
                                                        to: Calendar.current.startOfDay(for: date)).day ?? 0
            if days < 0 { return ("Просрочено по дате", Theme.bad) }
            if days <= 30 { return (days == 0 ? "Срок сегодня" : "Скоро · через \(days) дн.", Theme.warn) }
        }
        if let due = reminder.dueMileage, let current = currentMileage {
            if current >= due { return ("Пора обслужить · пробег", Theme.bad) }
            if due - current <= 1000 { return ("Скоро · осталось \((due - current).formatted()) км", Theme.warn) }
        }
        if reminder.dueMileage != nil && currentMileage == nil {
            return ("Укажите пробег в журнале", Theme.warn)
        }
        return ("В норме", Theme.ok)
    }

    private func scheduleDateNotifications(for reminder: MaintenanceReminder) {
        guard let date = reminder.dueDate else { return }
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "Напоминание о ТО"
        content.body = "Плановое обслуживание: \(reminder.title)"
        content.sound = .default

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        if let dayBefore = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: date)),
           dayBefore >= today {
            let components = calendar.dateComponents([.year, .month, .day], from: dayBefore)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            center.add(UNNotificationRequest(identifier: "\(reminder.id.uuidString)-before", content: content, trigger: trigger))
        }
        if calendar.startOfDay(for: date) >= today {
            let components = calendar.dateComponents([.year, .month, .day], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            center.add(UNNotificationRequest(identifier: "\(reminder.id.uuidString)-due", content: content, trigger: trigger))
        }
    }

    private func addReminder() {
        let km = Int(mileageText)
        guard useDate || km != nil else { return }
        let reminder = MaintenanceReminder(title: title, dueDate: useDate ? dueDate : nil, dueMileage: km)
        reminders.insert(reminder, at: 0)
        persist()
        if useDate {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
                DispatchQueue.main.async {
                    notificationStatus = granted ? "Уведомления включены" : "Разрешите уведомления в настройках iPhone"
                }
                if granted { scheduleDateNotifications(for: reminder) }
            }
        }
        mileageText = ""
        Haptics.success()
    }

    var body: some View {
        Screen(title: "Напоминания ТО") {
            SectionHeader(title: "Следующее обслуживание", subtitle: "Укажите дату и/или целевой пробег")
            VStack(alignment: .leading, spacing: 10) {
                Picker("Вид обслуживания", selection: $title) {
                    ForEach(categories, id: \.self) { Text($0).tag($0) }
                }
                .tint(Theme.accent)
                Toggle("Напомнить по дате", isOn: $useDate).tint(Theme.accent)
                if useDate {
                    DatePicker("Дата обслуживания", selection: $dueDate, in: Date()..., displayedComponents: .date)
                        .tint(Theme.accent)
                }
                TextField("Пробег для ТО, км (необязательно)", text: $mileageText)
                    .keyboardType(.numberPad).fieldStyle()
                Button(action: addReminder) {
                    Label("Добавить напоминание", systemImage: "bell.badge")
                }
                .buttonStyle(GlowButtonStyle())
                Text(notificationStatus).font(.caption).foregroundStyle(Theme.text2)
            }
            .card(padding: 13)

            SectionHeader(title: "План обслуживания", subtitle: "Пробег сравнивается с последней записью в журнале")
            if reminders.isEmpty {
                Label("Напоминаний пока нет. Добавьте дату или целевой пробег.", systemImage: "calendar.badge.clock")
                    .font(.subheadline).foregroundStyle(Theme.text2).card()
            } else {
                ForEach(reminders) { reminder in
                    let state = status(for: reminder)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(reminder.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            Spacer()
                            Circle().fill(state.1).frame(width: 8, height: 8)
                        }
                        if let date = reminder.dueDate {
                            Label(date.formatted(date: .long, time: .omitted), systemImage: "calendar")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                        if let km = reminder.dueMileage {
                            Label("Целевой пробег: \(km.formatted()) км", systemImage: "speedometer")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                        Text(state.0).font(.caption.weight(.semibold)).foregroundStyle(state.1)
                        HStack {
                            Spacer()
                            Button(role: .destructive) {
                                UNUserNotificationCenter.current().removePendingNotificationRequests(
                                    withIdentifiers: ["\(reminder.id.uuidString)-before", "\(reminder.id.uuidString)-due"])
                                reminders.removeAll { $0.id == reminder.id }
                                persist()
                            } label: { Label("Выполнено / удалить", systemImage: "checkmark.circle") }
                            .font(.caption)
                        }
                    }
                    .card(padding: 13)
                }
            }
            Text("Уведомления по дате работают через локальные уведомления iPhone. Контроль пробега выполняется только по пробегу, который вы вручную внесли в журнал: приложение не отслеживает одометр в фоне.")
                .font(.caption).foregroundStyle(Theme.text2)
        }
        .onAppear {
            if let data = storedReminders.data(using: .utf8),
               let saved = try? JSONDecoder().decode([MaintenanceReminder].self, from: data) {
                reminders = saved
            }
        }
    }
}

struct ServiceHomeView: View {
    @EnvironmentObject var obd: OBDService

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        ScreenTitle(text: "Сервис")
                        if !obd.isConnected { NeedConnection() }
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                            ServiceTile(title: "Готовность к техосмотру", subtitle: "Мониторы систем выбросов", icon: "checkmark.shield") { ReadinessView() }
                            ServiceTile(title: "История обслуживания", subtitle: "Масло, фильтры, пробег и расходы", icon: "book.closed") { MaintenanceLogView() }
                            ServiceTile(title: "Напоминания ТО", subtitle: "Сроки и плановый пробег", icon: "bell.badge") { MaintenanceRemindersView() }
                            ServiceTile(title: "Блоки и версии ПО", subtitle: "Калибровка, номера прошивок", icon: "cpu") { ECUInfoView() }
                            ServiceTile(title: "Jeep Professional", subtitle: "WK2 · диагностика и справочник систем", icon: "car.side.fill", expert: true) { JeepProfessionalView() }
                            ServiceTile(title: "Калибровки и адаптации", subtitle: "Процедуры по вашим профилям", icon: "slider.horizontal.3", expert: true) { CalibrationView() }
                            ServiceTile(title: "Скрытые функции", subtitle: "Кодирование по профилям", icon: "wand.and.stars", expert: true) { CodingView() }
                            ServiceTile(title: "Копия данных блока", subtitle: "Чтение памяти в файл", icon: "externaldrive.badge.plus", expert: true) { DumpView() }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}


// MARK: - Jeep Professional

struct JeepProfessionalView: View {
    @EnvironmentObject var obd: OBDService
    @EnvironmentObject var kit: ServiceKit

    var body: some View {
        Screen(title: "Jeep Professional") {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "Jeep Grand Cherokee WK2", subtitle: "Профессиональный раздел диагностики")
                    HStack(spacing: 8) {
                        Pill(text: "2014", color: Theme.accent)
                        Pill(text: "3.6 Pentastar", color: Theme.accent)
                        Pill(text: "Overland", color: Theme.ok)
                    }
                    Text("Раздел объединяет профиль WK2, справочник конфигураций и сервисных процедур, а также сохранённые идентификаторы обнаруженных блоков. Данные автомобиля и доступность функций необходимо подтверждать фактическим сканированием.")
                        .font(.caption).foregroundStyle(Theme.text2)
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Подключение и безопасность", subtitle: obd.isConnected ? "OBD-адаптер подключён" : "Нет активного подключения")
                    HStack {
                        Text("Адаптер")
                        Spacer()
                        Text(obd.isConnected ? obd.connectedAdapterName : "Не подключён")
                            .foregroundStyle(obd.isConnected ? Theme.ok : Theme.text2)
                    }
                    .font(.subheadline)
                    HStack {
                        Text("Протокол")
                        Spacer()
                        Text(obd.protocolName.isEmpty ? "Не определён" : obd.protocolName)
                            .foregroundStyle(Theme.accent)
                    }
                    .font(.subheadline)
                    Text(obd.isConnected
                         ? "Связь с адаптером установлена. Это ещё не подтверждает доступ ко всем модулям Jeep/FCA или к кузовной CAN-шине."
                         : "Подключите совместимый адаптер на вкладке «Связь». Возможности зависят от интерфейса, протокола и установленного оборудования.")
                        .font(.caption).foregroundStyle(Theme.text2)
                    Text("Не отправляются неподтверждённые команды записи и кодирования. Каталог ниже носит справочный характер.")
                        .font(.caption.weight(.medium)).foregroundStyle(Theme.warn)
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Паспорт обнаруженных блоков", subtitle: "Локально сохранённые результаты сканирования")
                    HStack(spacing: 12) {
                        Image(systemName: "cpu").font(.title2).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(kit.wk2ModuleInventory.count) записей ECU")
                                .font(.headline).foregroundStyle(.white)
                            Text("Только фактически обнаруженные адреса")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                        Spacer()
                    }
                    if kit.wk2ModuleInventory.isEmpty {
                        Text("Паспорт пока пуст. Откройте сканирование блоков, выполните поиск и сохраните результаты.")
                            .font(.caption).foregroundStyle(Theme.text2)
                    } else {
                        ForEach(kit.wk2ModuleInventory.sorted { $0.scannedAt > $1.scannedAt }.prefix(5)) { module in
                            VStack(alignment: .leading, spacing: 3) {
                                Text("ECU \(module.request) → \(module.response)")
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                Text(module.partNumber.isEmpty ? "Номер детали не считан" : "Деталь: \(module.partNumber)")
                                    .font(.caption).foregroundStyle(Theme.text2)
                                if !module.softwareNumber.isEmpty {
                                    Text("ПО: \(module.softwareNumber)")
                                        .font(.caption).foregroundStyle(Theme.text2)
                                }
                                Text("Сканирование: \(module.scannedAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption2).foregroundStyle(Theme.text2)
                            }
                            .padding(.vertical, 5)
                            if module.id != kit.wk2ModuleInventory.sorted(by: { $0.scannedAt > $1.scannedAt }).prefix(5).last?.id {
                                Divider().overlay(Theme.stroke)
                            }
                        }
                    }
                }
                .card()

                NavigationLink {
                    ECUInfoView()
                } label: {
                    HStack {
                        Image(systemName: "cpu")
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Открыть сканирование ECU").font(.subheadline.weight(.semibold))
                            Text("Поиск, чтение VIN и идентификаторов ПО").font(.caption).foregroundStyle(Theme.text2)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.accent)
                    }
                    .card()
                }
                .buttonStyle(.plain)

                WK2ModuleMapView()
                WK2VehicleCatalogView()
            }
        }
    }
}

// MARK: - Готовность к техосмотру

struct ReadinessView: View {
    @EnvironmentObject var obd: OBDService
    @State private var result: Readiness?
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        Screen(title: "Готовность к техосмотру") {
            if !obd.isConnected { NeedConnection() }
            Button {
                Task {
                    loading = true; error = nil
                    do { result = try await obd.readReadiness(); Haptics.success() }
                    catch { self.error = error.localizedDescription; Haptics.warning() }
                    loading = false
                }
            } label: {
                HStack(spacing: 10) {
                    if loading { ProgressView().tint(.white) } else { Image(systemName: "checkmark.shield") }
                    Text("Проверить мониторы")
                }
            }
            .buttonStyle(GlowButtonStyle()).dim(!obd.isConnected || loading)

            if let e = error {
                Label(e, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Theme.bad).card()
            }
            if let r = result {
                let notReady = r.items.filter { !$0.ready }.count
                HStack {
                    Pill(text: r.milOn ? "Check Engine горит" : "Check Engine не горит",
                         color: r.milOn ? Theme.warn : Theme.ok,
                         icon: r.milOn ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    Pill(text: notReady == 0 ? "Все готовы" : "Не готово: \(notReady)",
                         color: notReady == 0 ? Theme.ok : Theme.warn)
                    Spacer()
                }
                VStack(spacing: 12) {
                    ForEach(r.items) { i in
                        HStack {
                            Image(systemName: i.ready ? "checkmark.circle.fill" : "clock.fill")
                                .foregroundStyle(i.ready ? Theme.ok : Theme.warn)
                            Text(i.name).foregroundStyle(.white).font(.subheadline)
                            Spacer()
                            Text(i.ready ? "Готов" : "Не завершён").font(.caption).foregroundStyle(Theme.text2)
                        }
                    }
                }
                .card()
                Text("После стирания ошибок или отключения аккумулятора мониторы сбрасываются. Они завершаются сами за несколько поездок в разных режимах (прогрев, трасса, город). Требования к техосмотру зависят от страны.")
                    .font(.footnote).foregroundStyle(Theme.text2).padding(.horizontal, 4)
            }
        }
    }
}

// MARK: - Блоки и версии ПО

struct ECUInfoView: View {
    @EnvironmentObject var obd: OBDService
    @EnvironmentObject var kit: ServiceKit
    @State private var req = "7E0"
    @State private var resp = "7E8"
    @State private var manualRequest = ""
    @State private var manualResponse = ""

    var body: some View {
        Screen(title: "Блоки и версии ПО") {
            KitStatus()
            if !obd.isConnected { NeedConnection() }

            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Профиль подключения Jeep WK2", subtitle: "Grand Cherokee 2014 · 3.6 Pentastar · Overland")
                HStack {
                    Text("Адаптер")
                    Spacer()
                    Text(obd.isConnected ? obd.connectedAdapterName : "Не подключён")
                        .foregroundStyle(obd.isConnected ? Theme.ok : Theme.text2)
                }
                .font(.subheadline)
                HStack {
                    Text("Протокол автомобиля")
                    Spacer()
                    Text(obd.protocolName.isEmpty ? "Не определён" : obd.protocolName)
                        .foregroundStyle(Theme.accent)
                }
                .font(.subheadline)
                Text("BCM: отдельная проверка пока не выполнена. Текущий поиск 7E0–7E7 проверяет ограниченный набор диагностических адресов и не является поиском BCM Jeep/FCA. По одному названию Rokodil SCANX нельзя подтвердить поддержку доступа к кузовной CAN-шине или шлюзу.")
                    .font(.footnote)
                    .foregroundStyle(Theme.warn)
                Text("Сначала используйте стандартную диагностику и сохраните VIN/протокол. Для подтверждённого доступа к BCM потребуется совместимый FCA-интерфейс и проверенная адресация именно для WK2 2014. Команды записи конфигурации не отправляются.")
                    .font(.caption)
                    .foregroundStyle(Theme.text2)
            }
            .card()

            Group {
            SectionHeader(title: "Калибровка двигателя (OBD-II)", subtitle: "Идентификатор прошивки и контрольная сумма")
            Button { Task { await kit.loadCalibration(obd: obd) } } label: { Label("Прочитать", systemImage: "cpu") }
                .buttonStyle(GlowButtonStyle()).dim(!obd.isConnected || kit.busyText != nil)
            if !kit.calibItems.isEmpty {
                VStack(spacing: 10) { ForEach(kit.calibItems) { InfoRow(title: $0.title, value: $0.value) } }.card()
            }

            }
            Group {
            SectionHeader(title: "Возможности стандартного OBD-II", subtitle: "Проверка поддерживаемых PID основного диагностического ответа")
            Button { Task { await kit.loadOBDCapabilities(obd: obd) } } label: {
                Label("Определить доступные параметры", systemImage: "checkmark.seal")
            }
            .buttonStyle(GlowButtonStyle()).dim(!obd.isConnected || kit.busyText != nil)
            if !kit.supportedCapabilities.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(kit.supportedCapabilities) { item in
                        HStack {
                            Text(item.name).foregroundStyle(.white)
                            Spacer()
                            Text(String(format: "PID %02X", item.pid))
                                .font(.caption.monospaced()).foregroundStyle(Theme.accent)
                        }
                    }
                }
                .card()
            }

            SectionHeader(title: "Другие блоки (UDS)", subtitle: "Ограниченный поиск по стандартным адресам 7E0–7E7 — не поиск всех модулей Jeep")
            Button { Task { await kit.scanECUs(obd: obd) } } label: { Label("Найти блоки", systemImage: "magnifyingglass") }
                .buttonStyle(GhostButtonStyle()).dim(!obd.isConnected || kit.busyText != nil)

            VStack(alignment: .leading, spacing: 8) {
                Text("Проверка дополнительного адреса ECU")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text("Введите пару CAN ID из проверенной документации FCA/Jeep или отчёта совместимого сканера. Приложение не перебирает неизвестные адреса и не угадывает адрес BCM.")
                    .font(.caption).foregroundStyle(Theme.text2)
                HStack(spacing: 10) {
                    TextField("Request ID, HEX", text: $manualRequest)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                        .fieldStyle()
                    TextField("Response ID, HEX", text: $manualResponse)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                        .fieldStyle()
                }
                Button {
                    Task { await kit.scanManualECU(request: manualRequest, response: manualResponse, obd: obd) }
                } label: {
                    Label("Проверить указанную пару", systemImage: "waveform.path.ecg")
                }
                .buttonStyle(GhostButtonStyle())
                .dim(!obd.isConnected || kit.busyText != nil)
            }
            .card()
            ForEach(kit.foundECUs) { e in
                Button {
                    req = e.request; resp = e.response
                    Task { await kit.readECUInfo(request: e.request, response: e.response, obd: obd) }
                } label: {
                    HStack {
                        Image(systemName: "memorychip").foregroundStyle(Theme.accent)
                        Text("Блок \(e.request) → \(e.response)").foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.text2)
                    }
                    .card(padding: 12)
                }
                .buttonStyle(.plain)
            }

            if !kit.foundECUs.isEmpty {
                Button {
                    Task { await kit.readAllFoundECUIdentifiers(obd: obd) }
                } label: {
                    Label("Считать идентификаторы всех найденных блоков", systemImage: "text.magnifyingglass")
                }
                .buttonStyle(GlowButtonStyle())
                .dim(!obd.isConnected || kit.busyText != nil)

                Button {
                    kit.message = kit.saveWK2ModuleInventory(obd: obd)
                } label: {
                    Label("Сохранить найденные блоки", systemImage: "tray.and.arrow.down")
                }
                .buttonStyle(GhostButtonStyle())
            }

            SectionHeader(title: "Паспорт обнаруженных модулей", subtitle: "Локальная история результатов чтения")
            if kit.wk2ModuleInventory.isEmpty {
                Text("Сохранённых модулей пока нет. Выполните поиск ECU и сохраните найденные адреса.")
                    .font(.caption).foregroundStyle(Theme.text2).card()
            } else {
                ForEach(kit.wk2ModuleInventory) { module in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("ECU \(module.request) → \(module.response)")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            Spacer()
                            Text("Адрес найден").font(.caption2).foregroundStyle(Theme.warn)
                        }
                        Text(module.partNumber.isEmpty ? "Номер детали: не считан" : "Номер детали: \(module.partNumber)")
                            .font(.caption).foregroundStyle(Theme.text2)
                        if !module.softwareNumber.isEmpty {
                            Text("ПО: \(module.softwareNumber)").font(.caption).foregroundStyle(Theme.text2)
                        }
                        if !module.vin.isEmpty {
                            Text("VIN: \(module.vin)").font(.caption2.monospaced()).foregroundStyle(Theme.text2)
                        }
                        Text("Дата: \(module.scannedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption2).foregroundStyle(Theme.text2)
                    }
                    .card()
                    .contextMenu {
                        Button(role: .destructive) {
                            kit.removeWK2ModuleRecord(request: module.request)
                        } label: { Label("Удалить запись", systemImage: "trash") }
                    }
                }
            }


            }
            Group {
            SectionHeader(title: "Jeep WK2 2014 · BCM", subtitle: "Проверка доступности кузовного блока")
            VStack(alignment: .leading, spacing: 8) {
                Label("BCM пока не подтверждён", systemImage: "questionmark.circle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.warn)
                Text("ROKODIL SCANX подключается по Bluetooth LE и может выполнять стандартные OBD-II запросы. Это само по себе не подтверждает доступ к BCM Jeep. Текущий поиск 7E0–7E7 не является поиском BCM. Для безопасного обнаружения нужны проверенные адреса и маршрутизация FCA/Chrysler для конкретной конфигурации, а также поддержка адаптером нужной CAN-шины.")
                    .font(.caption).foregroundStyle(Theme.text2)
                Text("Поддержка планируется для скрытых функций комфорта, конфигурации BCM, двигателя, коробки передач и остальных обнаруженных блоков. Запись разрешается только после подтверждения точного ECU, его номера детали и документации на конкретный параметр. Универсальные или предположительные команды не отправляются.")
                    .font(.caption).foregroundStyle(Theme.text2)
            }
            .card()
            SectionHeader(title: "Блок по адресу", subtitle: "Используйте только адреса, подтверждённые документацией для конкретного блока")
            HStack(spacing: 10) { HexField(title: "Запрос", text: $req); HexField(title: "Ответ", text: $resp) }
            Button { Task { await kit.readECUInfo(request: req, response: resp, obd: obd) } } label: { Label("Прочитать идентификаторы", systemImage: "doc.text.magnifyingglass") }
                .buttonStyle(GhostButtonStyle()).dim(!obd.isConnected || kit.busyText != nil)
            if !kit.ecuInfo.isEmpty {
                VStack(spacing: 10) { ForEach(kit.ecuInfo) { InfoRow(title: $0.title, value: $0.value) } }.card()
            }
            }
        }
    }
}

extension String {
    var nilIfBlank: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

struct CompatibilityCatalogView: View {
    @EnvironmentObject var kit: ServiceKit
    @AppStorage("vehicle.make") private var make = ""
    @AppStorage("vehicle.model") private var model = ""
    @AppStorage("vehicle.year") private var year = ""
    @AppStorage("vehicle.engine") private var engine = ""

    private func status(_ p: FunctionProfile) -> (String, Color) {
        let y = Int(year)
        let hasVehicle = !make.isEmpty && !model.isEmpty && y != nil
        guard hasVehicle else { return ("Заполните данные автомобиля", Theme.warn) }
        guard p.vehicleMake != nil || p.vehicleModel != nil || p.yearFrom != nil || p.yearTo != nil || p.engineCode != nil else {
            return ("Нет критериев совместимости", Theme.text2)
        }
        if let requiredEngine = p.engineCode, !requiredEngine.isEmpty && engine.isEmpty {
            return ("Укажите код двигателя для проверки", Theme.warn)
        }
        if let requiredECU = p.ecuPartNumber, !requiredECU.isEmpty {
            return ("Требуется сверка номера ECU: \(requiredECU)", Theme.warn)
        }
        let matches = (p.vehicleMake == nil || p.vehicleMake!.localizedCaseInsensitiveContains(make) || make.localizedCaseInsensitiveContains(p.vehicleMake!))
            && (p.vehicleModel == nil || p.vehicleModel!.localizedCaseInsensitiveContains(model) || model.localizedCaseInsensitiveContains(p.vehicleModel!))
            && (p.yearFrom == nil || y! >= p.yearFrom!)
            && (p.yearTo == nil || y! <= p.yearTo!)
            && (p.engineCode == nil || engine.localizedCaseInsensitiveContains(p.engineCode!))
        if !matches { return ("Не совпадает с указанным автомобилем", Theme.bad) }
        return p.isVerified == true && p.evidenceSource?.isEmpty == false
            ? ("Совместимость подтверждена источником", Theme.ok)
            : ("Есть совпадение, нужна проверка", Theme.warn)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if kit.functions.isEmpty {
                Text("Каталог пока пуст. Добавьте или импортируйте профили с точными критериями автомобиля и источником документации. Приложение не будет придумывать скрытые функции.")
                    .font(.footnote).foregroundStyle(Theme.text2)
            } else {
                ForEach(kit.functions) { p in
                    let result = status(p)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .top) {
                            Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            Spacer()
                            Pill(text: result.0, color: result.1)
                        }
                        Text([p.vehicleMake, p.vehicleModel, p.yearFrom.map { String($0) }, p.yearTo.map { String($0) }]
                            .compactMap { $0 }.joined(separator: " · ").isEmpty ? "Автомобильные критерии не заданы" :
                            [p.vehicleMake, p.vehicleModel, p.yearFrom.map(String.init), p.yearTo.map(String.init)].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Theme.text2)
                        if let source = p.evidenceSource, !source.isEmpty {
                            Text("Источник: \(source)").font(.caption2).foregroundStyle(Theme.text2)
                        }
                        if p.isVerified != true {
                            Text("Не активируйте профиль до независимой проверки его применимости.")
                                .font(.caption2).foregroundStyle(Theme.warn)
                        }
                    }.card()
                }
            }
        }
    }
}


struct ECUProfileMatchView: View {
    @EnvironmentObject var kit: ServiceKit
    let ecu: ECUAddress

    private var items: [InfoItem] { kit.ecuInfoByAddress[ecu.request] ?? [] }
    private var partNumber: String? {
        items.first(where: { $0.title == "Номер детали (производитель)" })?.value
    }
    private var candidates: [(FunctionProfile, String)] {
        kit.functions.filter {
            $0.requestID.uppercased() == ecu.request.uppercased()
                && $0.responseID.uppercased() == ecu.response.uppercased()
        }.map { profile in
            guard let required = profile.ecuPartNumber?.nilIfBlank else {
                return (profile, "Адрес ECU совпадает; номер блока не задан в профиле")
            }
            guard let actual = partNumber?.nilIfBlank else {
                return (profile, "Адрес совпадает; номер ECU ещё не прочитан")
            }
            let expected = required.uppercased().filter { $0.isLetter || $0.isNumber }
            let received = actual.uppercased().filter { $0.isLetter || $0.isNumber }
            return (profile, !expected.isEmpty && expected == received
                ? "Номер ECU совпадает" : "Номер ECU не совпадает")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Профили для этого блока")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            if candidates.isEmpty {
                Text("В каталоге нет профилей с адресом \(ecu.request) → \(ecu.response).")
                    .font(.caption).foregroundStyle(Theme.text2)
            } else {
                ForEach(Array(candidates.enumerated()), id: \.offset) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.element.0.name).font(.caption.weight(.semibold)).foregroundStyle(.white)
                        Text(entry.element.1).font(.caption2)
                            .foregroundStyle(entry.element.1 == "Номер ECU совпадает" ? Theme.ok : Theme.warn)
                    }
                }
            }
            Text(items.isEmpty
                 ? "Идентификаторы этого блока ещё не прочитаны."
                 : "Прочитано идентификаторов: \(items.count)")
                .font(.caption2).foregroundStyle(Theme.text2)
        }
        .padding(.top, 4)
    }
}

struct ECUScanReportView: View {
    @EnvironmentObject var kit: ServiceKit

    private var exactPartMatches: Int {
        kit.foundECUs.reduce(0) { count, ecu in
            let part = kit.ecuInfoByAddress[ecu.request]?
                .first(where: { $0.title == "Номер детали (производитель)" })?.value
            guard let actual = part?.uppercased().filter({ $0.isLetter || $0.isNumber }),
                  !actual.isEmpty else { return count }
            let matches = kit.functions.filter { profile in
                guard profile.requestID.uppercased() == ecu.request.uppercased(),
                      profile.responseID.uppercased() == ecu.response.uppercased(),
                      let required = profile.ecuPartNumber?.uppercased().filter({ $0.isLetter || $0.isNumber }) else {
                    return false
                }
                return !required.isEmpty && required == actual
            }
            return count + matches.count
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Отчёт сканирования", subtitle: "Только обнаружение и чтение — без записи в блоки")
            HStack {
                Label("Найдено ECU", systemImage: "cpu")
                Spacer()
                Text("\(kit.foundECUs.count)").foregroundStyle(.white).bold()
            }
            HStack {
                Label("Профилей в каталоге", systemImage: "doc.text")
                Spacer()
                Text("\(kit.functions.count)").foregroundStyle(.white).bold()
            }
            HStack {
                Label("Точные совпадения номера ECU", systemImage: "checkmark.seal")
                Spacer()
                Text("\(exactPartMatches)").foregroundStyle(exactPartMatches > 0 ? Theme.ok : Theme.text2).bold()
            }
            Text("Совпадение адреса или номера детали само по себе не подтверждает безопасность функции. Перед использованием профиля нужна проверенная документация для конкретной комплектации и версии ПО.")
                .font(.caption2).foregroundStyle(Theme.text2)
        }
        .card()
    }
}


struct WK2CatalogEntry: Identifiable {
    let id: String
    let title: String
    let module: String
    let category: String
    let details: String
    let availability: String
    let caution: String
}

enum WK2CatalogData {
    static let entries: [WK2CatalogEntry] = [
        .init(id: "uconnect-srt-performance-pages", title: "SRT меню / Performance Pages (Uconnect)", module: "RADIO / Uconnect (проверить точный модуль)", category: "Мультимедиа и производительность", details: "Активация страниц SRT Performance Pages на совместимых головных устройствах Uconnect Grand Cherokee WK2. После включения меню может отображать Performance Pages и доступные автомобилю показатели двигателя/динамики. Наличие пункта зависит от поколения радио, прошивки, рынка и конфигурации автомобиля.", availability: "Для WK2 опубликованы успешные активации, включая базовые комплектации Laredo и дизельные версии. В документации JScan это отдельная адаптация Performance Pages; её нельзя путать с SRT Mode Adaptation, предназначенной для автомобилей с аппаратурой SRT. Требуется идентифицировать радио и проверить поддержку адаптации для его версии ПО. Радио может обновить меню не сразу; иногда требуется ожидание до 24 часов или штатная перезагрузка головного устройства.", caution: "В текущей версии OBD Scanner это справочный профиль: прямую запись пока не выполнять. Нужны подтверждённая адресация Uconnect, точная процедура для конкретного номера радио/прошивки и поддерживаемый FCA-адаптер/доступ к шлюзу. Появление SRT-меню не превращает двигатель, тормоза, подвеску или трансмиссию Laredo в аппаратную комплектацию SRT; отображаемые параметры и таймеры могут быть ограничены."),
        .init(id: "cfg-headlamp-threshold", title: "Порог автоматического включения фар", module: "BCM", category: "Конфигурация освещения", details: "Настройка порога автоматического включения света; фактические пункты зависят от версии BCM и рынка.", availability: "Заявлено для WK2 2014–2022 в перечне функций диагностического ПО; проверить конкретный BCM.", caution: "Не менять параметры светотехники без проверки местных требований."),
        .init(id: "cfg-rear-lights-region", title: "Конфигурация задних фонарей EU / US", module: "BCM", category: "Конфигурация освещения", details: "Региональная логика комбинированных задних фонарей.", availability: "Пункт конфигурации опубликован для WK2; применимость зависит от фонарей, проводки и рынка.", caution: "После проверки требуется контроль всех стоп-сигналов и указателей поворота."),
        .init(id: "cfg-front-fog-dropout", title: "Отключение передних ПТФ при дальнем свете", module: "BCM", category: "Конфигурация освещения", details: "Параметр логики передних противотуманных фар при включении дальнего света.", availability: "Пункт конфигурации опубликован для WK2; проверить наличие ПТФ и версию BCM.", caution: "Соблюдать местные правила использования световых приборов."),
        .init(id: "cfg-rear-fog", title: "Конфигурация заднего противотуманного фонаря", module: "BCM", category: "Конфигурация освещения", details: "Региональная конфигурация заднего противотуманного фонаря.", availability: "Пункт конфигурации опубликован для WK2; оборудование и проводка обязательны.", caution: "Не включать параметр, если фонарь и цепь физически отсутствуют."),
        .init(id: "cfg-mirrors", title: "Конфигурация зеркал", module: "BCM / DDM / PDM", category: "Комфорт и кузов", details: "Параметры функций зеркал; доступные пункты зависят от установленных зеркал и дверных модулей.", availability: "Категория заявлена для WK2; конкретные опции зависят от комплектации.", caution: "Сверять с фактически установленными зеркалами и их номерами деталей."),
        .init(id: "cfg-tire-circumference", title: "Размер шин / окружность колеса", module: "ABS / BCM (зависит от процедуры)", category: "Шасси", details: "Коррекция размера колеса для корректной работы расчёта скорости и связанных систем.", availability: "Процедура заявлена для WK2; точный пункт зависит от диагностического ПО и конфигурации.", caution: "Неверное значение влияет на спидометр, ABS/ESP и ParkSense. Нужен точный размер шин."),
        .init(id: "cfg-seatbelt-reminder", title: "Напоминание о ремне безопасности", module: "IPC / ORC / BCM (зависит от реализации)", category: "Комфорт", details: "В некоторых инструментах доступен параметр напоминания о ремне.", availability: "Параметр перечислен для WK2, но наличие и расположение зависят от рынка и модулей.", caution: "Не отключать напоминания и системы пассивной безопасности; в приложении только справочная запись."),
        .init(id: "cfg-headlamps", title: "Конфигурация типа головного света", module: "BCM", category: "Конфигурация освещения", details: "Выбор конфигурации штатных фар и соответствующих выходов BCM.", availability: "Пункт конфигурации заявлен для WK2; требуется совпадение с установленными фарами и проводкой.", caution: "Ошибочная конфигурация может вызвать отказ или некорректную работу освещения."),
        .init(id: "cfg-drl", title: "Дневные ходовые огни (DRL)", module: "BCM", category: "Конфигурация освещения", details: "Параметры DRL: наличие, расположение и режимы — если доступны в конкретной версии BCM.", availability: "Возможности настройки описаны для WK2; точный список параметров зависит от комплектации.", caution: "Проверить соответствие светотехники и требованиям страны регистрации."),
        .init(id: "cfg-drl-dropout", title: "Логика отключения DRL", module: "BCM", category: "Конфигурация освещения", details: "Параметры отключения дневных ходовых огней в отдельных режимах.", availability: "Указано среди функций программирования WK2; конкретный пункт необходимо подтвердить сканированием.", caution: "Не использовать неподтверждённые значения."),
        .init(id: "cfg-rear-camera", title: "Конфигурация камеры заднего вида", module: "BCM / RADIO / PTS", category: "Мультимедиа и парковка", details: "Параметр присутствия камеры заднего вида при наличии установленного оборудования.", availability: "Возможность программирования упоминается для WK2; проверить комплектацию и совместимость головного устройства.", caution: "Не активировать без камеры, проводки и совместимого блока."),
        .init(id: "cfg-front-camera", title: "Конфигурация передней камеры", module: "BCM / RADIO / PTS", category: "Мультимедиа и парковка", details: "Параметр передней камеры, если такая камера и поддерживающие её модули установлены.", availability: "Указано в перечне возможностей JScan для WK2; не означает, что оборудование есть на автомобиле.", caution: "Требуется физически установленная камера и совместимые модули."),
        .init(id: "proc-abs-init", title: "Инициализация ABS", module: "ABS", category: "Сервисные процедуры", details: "Сервисная процедура инициализации ABS.", availability: "Процедура перечислена для WK2; выполнять только при наличии соответствующего запроса ремонта.", caution: "Работы с тормозной системой — только по сервисной процедуре и после проверки ошибок."),
        .init(id: "proc-abs-bleed", title: "Прокачка ABS", module: "ABS", category: "Сервисные процедуры", details: "Управляемая диагностическим прибором процедура прокачки гидравлического блока ABS.", availability: "Процедура перечислена для WK2; зависит от версии ABS и инструмента.", caution: "Не заменяет правильную механическую прокачку. Критически важна безопасность тормозов."),
        .init(id: "proc-hvac-cal", title: "Калибровка заслонок климатической установки", module: "HVAC", category: "Сервисные процедуры", details: "Калибровка исполнительных механизмов климатической установки.", availability: "Процедура перечислена для WK2; зависит от установленного HVAC-модуля.", caution: "Запускать после ремонта/замены компонентов или при соответствующей неисправности."),
        .init(id: "proc-ipc-selftest", title: "Самотестирование приборной панели", module: "IPC", category: "Сервисные процедуры", details: "Диагностический тест комбинации приборов.", availability: "Процедура перечислена для WK2; поддержка зависит от версии IPC.", caution: "Тест не является активацией скрытой функции."),
        .init(id: "proc-pcm-throttle", title: "Обучение электронной дроссельной заслонки", module: "PCM", category: "Сервисные процедуры", details: "Процедура обучения ETC / педали акселератора.", availability: "Процедура перечислена для WK2; выполнять только при предусмотренных условиях.", caution: "Не запускать как эксперимент; следовать сервисному руководству."),
        .init(id: "proc-pcm-camcrank", title: "Синхронизация датчиков коленвала и распредвала", module: "PCM", category: "Сервисные процедуры", details: "Процедура Cam/Crank Relearn после соответствующих ремонтных работ.", availability: "Процедура перечислена для WK2; применимость зависит от PCM и двигателя.", caution: "Не является тюнингом мощности и не должна запускаться без причины."),
        .init(id: "proc-8hp-quicklearn", title: "Быстрое обучение АКПП ZF 8HP", module: "TCM", category: "Сервисные процедуры", details: "Процедура Quick Learn адаптаций трансмиссии.", availability: "Перечислена для WK2; конкретная коробка и поддержка сканера должны быть подтверждены.", caution: "Не сбрасывать адаптации без диагностического основания и правильных условий."),
        .init(id: "proc-dtcm-adaptives", title: "Сброс адаптаций раздаточной коробки", module: "DTCM", category: "Сервисные процедуры", details: "Сервисный сброс адаптаций модуля управления полным приводом.", availability: "Перечислен для WK2; зависит от установленной системы 4WD и DTCM.", caution: "Сначала определить точную раздаточную коробку и устранить активные неисправности."),
        .init(id: "proc-elsd-quicklearn", title: "Обучение электронного дифференциала ELSD", module: "ELSD", category: "Сервисные процедуры", details: "Quick Learn / системный тест ELSD.", availability: "Только если автомобиль оборудован соответствующим ELSD-модулем; для всех WK2 3.6 не предполагается.", caution: "Не применять к автомобилю без подтверждённого ELSD."),
        .init(id: "proc-eps-compensation", title: "Сброс компенсации увода рулевого управления", module: "EPS", category: "Сервисные процедуры", details: "Сервисная процедура EPS Clear Steering Pull Compensation.", availability: "Перечислена для WK2; зависит от версии EPS и условий после ремонта.", caution: "Не заменяет проверку углов установки колёс и подвески."),
        .init(id: "sys-bcm-comfort", title: "Конфигурация кузовных функций и комфорта", module: "BCM / RFH", category: "Комфорт и кузов", details: "Инвентаризация доступных конфигурационных пунктов: центральный замок, автоматическое запирание, приветственная подсветка, логика стеклоподъёмников и охранные функции.", availability: "Справочный перечень. BCM/RFH и поддерживаемые параметры должны быть фактически обнаружены и идентифицированы.", caution: "Запись не выполняется без точного номера блока, исходного отчёта конфигурации и проверенного профиля для его ПО."),
        .init(id: "sys-door-modules", title: "Дверные модули и зеркала", module: "DDM / PDM", category: "Комфорт и кузов", details: "Проверка конфигурации стеклоподъёмников, зеркал, памяти и дверных функций.", availability: "Зависит от установленных дверных модулей и комплектации Overland.", caution: "Не активировать оборудование, которого физически нет на автомобиле."),
        .init(id: "sys-pcm-engine", title: "Двигатель 3.6 Pentastar", module: "PCM / ECM", category: "Двигатель", details: "Идентификация PCM, чтение доступных параметров, ошибок, freeze frame и поддерживаемых диагностических процедур.", availability: "Стандартные OBD-II данные доступны при поддержке автомобиля и адаптера; расширенный доступ зависит от протокола FCA и конкретного PCM.", caution: "Изменение калибровок, топливных, зажигания и ограничителей не включается без официальной процедуры и точной идентификации ПО."),
        .init(id: "sys-tcm-8hp", title: "Автоматическая коробка передач", module: "TCM", category: "Коробка передач", details: "Идентификация блока трансмиссии, чтение доступных параметров, DTC и статуса адаптаций.", availability: "Тип и версия коробки должны быть подтверждены по VIN и идентификаторам установленного блока; нельзя предполагать 8HP только по профилю.", caution: "Сброс адаптаций и запись параметров могут изменить поведение переключений; только по проверенной сервисной процедуре."),
        .init(id: "sys-4wd", title: "Раздаточная коробка и полный привод", module: "DTCM / ELSD", category: "Полный привод", details: "Определение фактически установленных модулей полного привода и доступных сервисных данных.", availability: "Наличие DTCM/ELSD и конкретной раздаточной коробки требует подтверждения комплектацией и сканированием.", caution: "Не запускать Quick Learn и калибровки до подтверждения аппаратной конфигурации."),
        .init(id: "sys-abs-esp", title: "Тормозная система и стабилизация", module: "ABS / ESP", category: "Тормоза и рулевое", details: "Идентификация ABS, чтение неисправностей и доступных датчиков/параметров.", availability: "Расширенные функции зависят от блока ABS и совместимого диагностического интерфейса.", caution: "Прокачка и калибровки тормозной системы — только по сервисному руководству после ремонта."),
        .init(id: "sys-eps", title: "Электроусилитель рулевого управления", module: "EPS", category: "Тормоза и рулевое", details: "Идентификация EPS, чтение ошибок и проверка доступности калибровок.", availability: "Наличие и адресация блока подтверждаются только фактическим сканированием.", caution: "Не выполнять калибровку без проверки механики, геометрии и положения рулевого колеса."),
        .init(id: "sys-hvac", title: "Климатическая установка", module: "HVAC", category: "Климат", details: "Идентификация HVAC, диагностика заслонок, датчиков и доступных адаптаций.", availability: "Состав функций зависит от версии климатической установки и оборудования автомобиля.", caution: "Калибровки заслонок запускать после соответствующего ремонта и при подтверждённой процедуре."),
        .init(id: "sys-radio-pts", title: "Мультимедиа и парковочные системы", module: "RADIO / PTS", category: "Мультимедиа и парковка", details: "Проверка конфигурации головного устройства, камеры и ParkSense при наличии соответствующих блоков.", availability: "Поддержка зависит от установленного оборудования, версии ПО и CAN-шлюза.", caution: "Не включать программные опции без установленной камеры, датчиков и совместимой проводки.")
    ]
}

struct WK2VehicleCatalogView: View {
    @State private var selectedCategory = "Все"
    @AppStorage("vehicle.make") private var make = ""
    @AppStorage("vehicle.model") private var model = ""
    @AppStorage("vehicle.year") private var year = ""
    @AppStorage("vehicle.engine") private var engine = ""
    @AppStorage("vehicle.trim") private var trim = ""
    private let categories = ["Все", "Комфорт и кузов", "Конфигурация освещения", "Двигатель", "Коробка передач", "Полный привод", "Тормоза и рулевое", "Климат", "Мультимедиа и парковка", "Сервисные процедуры"]

    private var isWK2Profile: Bool {
        make.localizedCaseInsensitiveContains("jeep")
            && model.localizedCaseInsensitiveContains("grand cherokee")
            && (model.localizedCaseInsensitiveContains("wk2") || model.localizedCaseInsensitiveContains("grand cherokee"))
            && (engine.localizedCaseInsensitiveContains("3.6") || engine.localizedCaseInsensitiveContains("pentastar"))
    }
    private var filtered: [WK2CatalogEntry] {
        let base = selectedCategory == "Все" ? WK2CatalogData.entries : WK2CatalogData.entries.filter { $0.category == selectedCategory }
        return isWK2Profile ? base : []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Каталог Jeep Grand Cherokee WK2 3.6", subtitle: isWK2Profile ? "Подобран под выбранный профиль автомобиля" : "Выберите профиль Jeep Grand Cherokee WK2 3.6 в карточке автомобиля")
            if isWK2Profile {
                HStack(spacing: 8) {
                    Pill(text: "Профиль совпадает", color: Theme.ok)
                    Pill(text: trim.isEmpty ? "Комплектация не указана" : trim, color: Theme.accent)
                    if !year.isEmpty { Pill(text: year, color: Theme.text2) }
                }
                Text("Профиль совпадает по введённым данным: Jeep Grand Cherokee WK2 · двигатель: \(engine.isEmpty ? "не указан" : engine) · год: \(year.isEmpty ? "не указан" : year) · комплектация: \(trim.isEmpty ? "не указана" : trim). Это предварительное сопоставление, а не автоматическое подтверждение поколения, оборудования или совместимости блоков.")
                    .font(.caption).foregroundStyle(Theme.text2)
            } else {
                Text("Каталог включится после выбора профиля Jeep Grand Cherokee WK2 с двигателем 3.6 Pentastar в карточке «Автомобиль».")
                    .font(.caption).foregroundStyle(Theme.text2)
            }
            Text("Охват справочника: WK2, включая Overland; фактическая доступность зависит от года, рынка, установленных блоков, опций и версии ПО. Комплектация не выводится достоверно только по названию модели.")
                .font(.caption).foregroundStyle(Theme.text2)
            Text("Каталог разделён по системам BCM/RFH, дверным модулям, PCM, TCM, 4WD, ABS/ESP, EPS, HVAC и мультимедиа. Это карта направлений диагностики, а не утверждение, что каждый модуль установлен или доступен. До подтверждения адреса, номера детали и версии ПО все пункты остаются справочными; команды записи из каталога не отправляются.")
                .font(.caption).foregroundStyle(Theme.text2)
            if isWK2Profile {
                WK2SRTPreparationView()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(categories, id: \.self) { category in
                        Button(category) { selectedCategory = category }
                            .buttonStyle(GhostButtonStyle(color: selectedCategory == category ? Theme.accent : Theme.text2))
                    }
                }
            }
            Text(isWK2Profile ? "Записей в справочном каталоге: \(filtered.count)" : "Каталог ожидает выбора автомобиля")
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            ForEach(filtered) { item in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top) {
                        Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        Spacer()
                        Pill(text: item.module, color: Theme.accent)
                    }
                    Text(item.details).font(.caption).foregroundStyle(Theme.text2)
                    Text("Применимость: \(item.availability)").font(.caption2).foregroundStyle(Theme.warn)
                    Text("Важно: \(item.caution)").font(.caption2).foregroundStyle(Theme.text2)
                }.card()
            }
        }
    }
}


 // MARK: - Подготовка к проверке SRT Performance Pages на Uconnect

struct WK2SRTPreparationView: View {
    @EnvironmentObject private var obd: OBDService
    @EnvironmentObject private var kit: ServiceKit
    @State private var automaticCheckRunning = false
    @State private var automaticCheckStatus = "Автоматическая проверка ещё не запускалась."

    @AppStorage("wk2.uconnect.radio.partNumber") private var radioPartNumber = ""
    @AppStorage("wk2.uconnect.radio.software") private var radioSoftware = ""
    @AppStorage("wk2.uconnect.radio.model") private var radioModel = ""
    @AppStorage("wk2.uconnect.adapter") private var adapter = ""
    @AppStorage("wk2.uconnect.sgwAccess") private var gatewayAccess = false
    @AppStorage("wk2.uconnect.source") private var identitySource = "Dealer Mode"
    @AppStorage("wk2.uconnect.msCanConfirmed") private var msCanConfirmed = false
    @AppStorage("wk2.uconnect.backupSaved") private var backupSaved = false
    @AppStorage("wk2.uconnect.vehicleYear") private var vehicleYear = ""
    @AppStorage("wk2.uconnect.market") private var vehicleMarket = ""

    private var hasRadioIdentity: Bool {
        !radioPartNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !radioSoftware.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var identificationReport: String {
        """
        OBD Scanner — Uconnect identification report
        Created: \(Date().formatted(date: .long, time: .shortened))
        Vehicle: Jeep Grand Cherokee WK2
        Model year: \(vehicleYear.isEmpty ? "Not provided" : vehicleYear)
        Market: \(vehicleMarket.isEmpty ? "Not provided" : vehicleMarket)
        Radio model: \(radioModel.isEmpty ? "Not provided" : radioModel)
        Radio Part Number: \(radioPartNumber.isEmpty ? "Not provided" : radioPartNumber)
        Software/Application Version: \(radioSoftware.isEmpty ? "Not provided" : radioSoftware)
        Identification source: \(identitySource)
        Adapter/interface: \(adapter.isEmpty ? "Not provided" : adapter)
        MS-CAN support confirmed by user: \(msCanConfirmed ? "Yes" : "No")
        SGW access marked by user: \(gatewayAccess ? "Yes (not independently verified)" : "No / unknown")
        Original configuration backup saved: \(backupSaved ? "User marked yes" : "No")
        
        IMPORTANT: Values are user-entered and not verified by an ECU read.
        This report does not prove compatibility or SGW access. No coding or write operation was performed.
        """
    }

    private var automaticAssessmentReport: String {
        let identifiedModules = kit.wk2ModuleInventory.filter {
            !$0.partNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !$0.softwareNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let vinStatus = obd.vin.count == 17 ? obd.vin : "VIN не считан"
        return """
        OBD Scanner — автоматический отчёт готовности SRT Performance Pages
        Дата: \(Date().formatted(date: .long, time: .shortened))
        Автомобиль: Jeep Grand Cherokee WK2
        VIN: \(vinStatus)
        OBD-соединение сейчас: \(obd.isConnected ? "подключено" : "не подключено")
        Последний поиск ECU: \(kit.lastECUScanAt?.formatted(date: .long, time: .shortened) ?? "не выполнялся")
        Обнаружено стандартных ECU: \(kit.wk2ModuleInventory.count)
        ECU с идентификаторами: \(identifiedModules.count)
        RADIO/Uconnect: \(hasRadioIdentity ? "данные введены вручную/из выбранного источника; чтение не подтверждено" : "Part Number и версия ПО не указаны")
        MS-CAN подтверждён пользователем: \(msCanConfirmed ? "да" : "нет")
        SGW доступ отмечен пользователем: \(gatewayAccess ? "да, независимо не проверен" : "нет/неизвестно")
        Резервная копия отмечена пользователем: \(backupSaved ? "да, содержимое не проверено приложением" : "нет")
        
        ВАЖНО: стандартный поиск 7E0–7E7 не сканирует все сети WK2 и не подтверждает обнаружение BCM или RADIO. Совместимость SRT не подтверждена. Команды записи не выполнялись.
        """
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "SRT Performance Pages · Uconnect", subtitle: "Паспорт головного устройства и проверка готовности")
            Text("Сначала идентифицируем именно RADIO/Uconnect. Текущий поиск ECU приложения проверяет адреса 7E0–7E7 и не является поиском мультимедийного блока. Поэтому приложение не будет выдавать двигатель или другой ECU за радио.")
                .font(.caption).foregroundStyle(Theme.text2)

            TextField("Год выпуска WK2", text: $vehicleYear).keyboardType(.numberPad).fieldStyle()
            TextField("Рынок / регион автомобиля", text: $vehicleMarket).fieldStyle()
            TextField("Модель радио (например, Uconnect 8.4)", text: $radioModel)
                .textInputAutocapitalization(.characters).fieldStyle()
            TextField("Part Number радио", text: $radioPartNumber)
                .textInputAutocapitalization(.characters).autocorrectionDisabled().fieldStyle()
            TextField("Версия ПО / Software Version", text: $radioSoftware)
                .textInputAutocapitalization(.characters).autocorrectionDisabled().fieldStyle()
            TextField("Адаптер / интерфейс (точная модель)", text: $adapter)
                .textInputAutocapitalization(.words).fieldStyle()

            Picker("Источник идентификации", selection: $identitySource) {
                Text("Dealer Mode").tag("Dealer Mode")
                Text("JScan").tag("JScan")
                Text("Отчёт сканера").tag("Отчёт сканера")
                Text("Введено вручную").tag("Введено вручную")
            }
            .pickerStyle(.menu)
            .tint(Theme.accent)

            Toggle("MS-CAN поддержка адаптера подтверждена", isOn: $msCanConfirmed).tint(Theme.accent)
            Toggle("Доступ к защищённой сети / SGW подтверждён", isOn: $gatewayAccess).tint(Theme.accent)
            Toggle("Резервная копия исходной конфигурации сохранена", isOn: $backupSaved).tint(Theme.accent)

            HStack(spacing: 8) {
                Image(systemName: hasRadioIdentity ? "checkmark.seal.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(hasRadioIdentity ? Theme.ok : Theme.warn)
                Text(hasRadioIdentity ? "Данные радио заполнены; источник: \(identitySource). Они ещё не подтверждены чтением ECU." : "Для проверки совместимости нужны Part Number и версия ПО радио.")
                    .font(.caption.weight(.medium)).foregroundStyle(Theme.text2)
            }

            ShareLink(item: identificationReport) {
                Label("Экспортировать отчёт идентификации", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
            }
            .tint(Theme.accent)

            VStack(alignment: .leading, spacing: 8) {
                Text("АВТОМАТИЧЕСКАЯ ОЦЕНКА ГОТОВНОСТИ")
                    .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                Label(obd.isConnected ? "OBD-адаптер подключён" : "OBD-адаптер не подключён",
                      systemImage: obd.isConnected ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.caption).foregroundStyle(obd.isConnected ? Theme.ok : Theme.warn)
                Label(obd.vin.count == 17 ? "VIN считан" : "VIN не подтверждён",
                      systemImage: obd.vin.count == 17 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.caption).foregroundStyle(obd.vin.count == 17 ? Theme.ok : Theme.warn)
                Label(kit.wk2ModuleInventory.isEmpty ? "Инвентаризация ECU отсутствует" : "ECU в инвентаризации: \(kit.wk2ModuleInventory.count)",
                      systemImage: kit.wk2ModuleInventory.isEmpty ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(kit.wk2ModuleInventory.isEmpty ? Theme.warn : Theme.ok)
                Label(hasRadioIdentity ? "Данные RADIO внесены, но не подтверждены чтением" : "Не хватает Part Number и версии ПО RADIO",
                      systemImage: hasRadioIdentity ? "info.circle.fill" : "exclamationmark.circle.fill")
                    .font(.caption).foregroundStyle(Theme.warn)
                Label(backupSaved ? "Резервная копия отмечена пользователем" : "Нет подтверждённой резервной копии",
                      systemImage: backupSaved ? "info.circle.fill" : "exclamationmark.circle.fill")
                    .font(.caption).foregroundStyle(Theme.warn)
                Text("Оценка не выдаёт разрешение на запись: BCM/RADIO не идентифицированы автоматически, а совместимость адаптации пока не подтверждена.")
                    .font(.caption2).foregroundStyle(Theme.warn)
                ShareLink(item: automaticAssessmentReport) {
                    Label("Экспортировать автоматический отчёт", systemImage: "doc.text")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(10)
                        .background(Theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                }
                .tint(Theme.accent)
            }
            .padding(10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 8) {
                Text("АВТОМАТИЧЕСКАЯ ДИАГНОСТИКА")
                    .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                Text("Приложение самостоятельно проверит доступные стандартные ECU, запросит поддерживаемые идентификаторы и сохранит фактические ответы в инвентаризации. Это первый автоматический этап; он не сканирует RADIO/Uconnect по закрытым сетям или за SGW.")
                    .font(.caption2).foregroundStyle(Theme.text2)
                Button {
                    guard obd.isConnected, !automaticCheckRunning else { return }
                    automaticCheckRunning = true
                    automaticCheckStatus = "Выполняется поиск стандартных ECU…"
                    Task {
                        await kit.scanECUs(obd: obd)
                        if !kit.foundECUs.isEmpty {
                            automaticCheckStatus = "Найдены блоки. Читаю идентификаторы…"
                            await kit.readAllFoundECUIdentifiers(obd: obd)
                            let saved = kit.saveWK2ModuleInventory(obd: obd)
                            automaticCheckStatus = "\(saved) \(kit.message ?? "")"
                        } else {
                            automaticCheckStatus = kit.message ?? "Ответившие блоки не обнаружены на проверенных адресах."
                        }
                        automaticCheckRunning = false
                    }
                } label: {
                    HStack {
                        if automaticCheckRunning { ProgressView().tint(.white) }
                        else { Image(systemName: "gearshape.2.fill") }
                        Text(automaticCheckRunning ? "Идёт автоматическая проверка…" : "Запустить автоматическую проверку")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(Theme.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(!obd.isConnected || automaticCheckRunning)
                .opacity(obd.isConnected ? 1 : 0.5)
                Text(automaticCheckStatus)
                    .font(.caption2.weight(.medium)).foregroundStyle(Theme.text2)
                if !obd.isConnected {
                    Text("Подключите OBD-адаптер, чтобы запустить автоматическую проверку.")
                        .font(.caption2).foregroundStyle(Theme.warn)
                }
                if let error = kit.error {
                    Text(error).font(.caption2).foregroundStyle(Theme.bad)
                }
                if !kit.wk2ModuleInventory.isEmpty {
                    Text("Сохранено блоков: \(kit.wk2ModuleInventory.count). Роли блоков не назначаются без подтверждённых идентификаторов.")
                        .font(.caption2).foregroundStyle(Theme.ok)
                }
            }
            .padding(10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 8) {
                Text("План активации SRT · три этапа")
                    .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 4) {
                    Text("1. BCM — конфигурация автомобиля")
                        .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                    Text("В Body Control Module → изменение конфигурации автомобиля найти «VehConfig 3: Vehicle is an SRT». В опубликованном примере для WK2 MY2015 параметр установлен в Yes. Это пример для конкретной конфигурации, а не универсальная настройка для всех годов и рынков. Перед изменением обязательно сохранить исходную конфигурацию и проверить последствия для селектора режимов/приборной панели.")
                        .font(.caption2).foregroundStyle(Theme.text2)
                }
                Divider().overlay(Theme.stroke)
                VStack(alignment: .leading, spacing: 4) {
                    Text("2. Радио — Performance Pages")
                        .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                    Text("В поддерживаемом инструменте кодирования искать отдельную адаптацию «Performance Pages» для RADIO/Uconnect. Не выбирать «SRT Mode Adaptation»: по документации JScan она предназначена для автомобиля с реальным SRT-оборудованием. Название и доступность параметра зависят от Part Number, версии ПО и года радио.")
                        .font(.caption2).foregroundStyle(Theme.text2)
                }
                Divider().overlay(Theme.stroke)
                VStack(alignment: .leading, spacing: 4) {
                    Text("3. Перезапуск и проверка Uconnect")
                        .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                    Text("После сохранения конфигурации выполнить штатный перезапуск RADIO только способом, который поддерживает выбранный диагностический инструмент и конкретное устройство. Если меню не появилось сразу, дать системе время на обновление конфигурации: JScan предупреждает, что иногда требуется до 24 часов или штатный hard reset по процедуре для конкретного радио. Не вынимать предохранители наугад.")
                        .font(.caption2).foregroundStyle(Theme.text2)
                }
                Text("Ожидаемый результат: пункт Performance Pages/SRT в меню Uconnect и соответствующие экраны, если их поддерживают радио, приборная панель и конфигурация автомобиля. Это не превращает Jeep в SRT и не добавляет аппаратные функции SRT.")
                    .font(.caption2.weight(.medium)).foregroundStyle(Theme.warn)
            }
            .padding(10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))

            Text("Статус: в приложение добавлена проверенная последовательность из трёх этапов как инструкция. Автоматическая запись пока отключена: для вашего конкретного BCM и RADIO не подтверждены адресация, точные параметры, формат записи и безопасная процедура отката. Отметки совместимости и резервной копии не заменяют фактическую проверку.")
                .font(.caption2).foregroundStyle(Theme.warn)
            Text("Важно: для WK/WK2 документация JScan указывает использовать адаптацию Performance Pages, а не SRT Mode Adaptation. После подтверждённой адаптации радио иногда обновляет меню с задержкой или требует штатного перезапуска.")
                .font(.caption2).foregroundStyle(Theme.text2)

            VStack(alignment: .leading, spacing: 5) {
                Text("Где посмотреть данные радио")
                    .font(.caption.weight(.bold)).foregroundStyle(.white)
                Text("На некоторых Uconnect 8.4: откройте Dealer Mode штатной комбинацией кнопок, затем Radio Part Information. Запишите Hardware Part Number и Application Version. Комбинация входа зависит от поколения радио.")
                    .font(.caption2).foregroundStyle(Theme.text2)
                Text("Для WK2 2014+ требуется учитывать поддержку MS-CAN. На автомобилях с SGW нужен совместимый доступ/обход шлюза. Экспортируемый отчёт фиксирует введённые данные, но не подтверждает их достоверность.")
                    .font(.caption2).foregroundStyle(Theme.warn)
            }
            .padding(10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.stroke))
    }
}

// MARK: - Скрытые функции (кодирование по профилям)

enum CodingAction: Identifiable {
    case write(FunctionProfile, Bool)
    case rollback(CodingBackup)
    var id: String {
        switch self {
        case .write(let p, let e): return "w\(p.id)\(e)"
        case .rollback(let b): return "r\(b.id)"
        }
    }
}

// MARK: - Идентификация автомобиля для подбора совместимых профилей

struct VehicleIdentityCard: View {
    @EnvironmentObject var obd: OBDService
    @AppStorage("vehicle.make") private var make = ""
    @AppStorage("vehicle.model") private var model = ""
    @AppStorage("vehicle.year") private var year = ""
    @AppStorage("vehicle.engine") private var engine = ""
    @AppStorage("vehicle.trim") private var trim = ""
    @State private var vinDecodeStatus = "Ожидание VIN от автомобиля"
    @State private var decodedVIN = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Автомобиль", subtitle: "Автоматическая идентификация и подбор совместимых профилей")
            HStack {
                Image(systemName: "barcode.viewfinder").foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("VIN с автомобиля").font(.caption).foregroundStyle(Theme.text2)
                    Text(obd.vin.isEmpty ? "Не считан — подключите адаптер и выполните чтение VIN" : obd.vin)
                        .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                        .foregroundStyle(obd.vin.isEmpty ? Theme.warn : .white)
                        .textSelection(.enabled)
                }
                Spacer()
                if !obd.vin.isEmpty {
                    Image(systemName: decodedVIN == obd.vin ? "checkmark.seal.fill" : "arrow.triangle.2.circlepath")
                        .foregroundStyle(decodedVIN == obd.vin ? Theme.ok : Theme.accent)
                }
            }
            Text(vinDecodeStatus).font(.caption).foregroundStyle(Theme.text2)
            HStack(spacing: 10) {
                TextField("Марка", text: $make).fieldStyle()
                TextField("Модель / поколение", text: $model).fieldStyle()
            }
            HStack(spacing: 10) {
                TextField("Год выпуска", text: $year).keyboardType(.numberPad).fieldStyle()
                TextField("Двигатель / объём", text: $engine).fieldStyle()
            }
            TextField("Комплектация (если известна)", text: $trim).fieldStyle()
            Text("После считывания VIN приложение определяет базовые сведения о машине и выбирает только подходящие справочные профили. VIN не раскрывает полный список установленного оборудования и не доказывает, что конкретная функция доступна для записи.")
                .font(.caption).foregroundStyle(Theme.text2)
        }
        .card()
        .task(id: obd.vin) { await decodeConnectedVehicleVIN() }
    }

    @MainActor private func decodeConnectedVehicleVIN() async {
        let cleanVIN = obd.vin.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard cleanVIN.count == 17 else {
            decodedVIN = ""
            vinDecodeStatus = cleanVIN.isEmpty ? "Ожидание VIN от автомобиля" : "VIN должен содержать 17 символов"
            return
        }
        guard decodedVIN != cleanVIN else { return }
        vinDecodeStatus = "Определяем марку, модель, год и двигатель по VIN…"
        do {
            var components = URLComponents(string: "https://vpic.nhtsa.dot.gov/api/vehicles/DecodeVinValuesExtended/\(cleanVIN)")
            components?.queryItems = [URLQueryItem(name: "format", value: "json")]
            guard let url = components?.url else { throw URLError(.badURL) }
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rows = root["Results"] as? [[String: Any]],
                  let row = rows.first else { throw URLError(.cannotParseResponse) }
            let decodedMake = (row["Make"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let decodedModel = (row["Model"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let decodedYear = (row["ModelYear"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let displacement = (row["DisplacementL"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let engineModel = (row["EngineModel"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard !decodedMake.isEmpty || !decodedModel.isEmpty else {
                vinDecodeStatus = "VIN получен, но декодер не вернул марку и модель"
                return
            }
            guard obd.vin.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == cleanVIN else { return }
            make = decodedMake
            model = decodedModel
            year = decodedYear
            let engineParts = [engineModel, displacement.isEmpty ? "" : "\(displacement) L"].filter { !$0.isEmpty }
            if !engineParts.isEmpty { engine = engineParts.joined(separator: " · ") }
            trim = (row["Trim"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            decodedVIN = cleanVIN
            vinDecodeStatus = "Автомобиль определён по VIN. Проверяемые профили будут отфильтрованы по марке и модели."
        } catch {
            vinDecodeStatus = "Не удалось расшифровать VIN. Проверьте интернет; данные можно указать вручную."
        }
    }
}

struct CodingView: View {
    @EnvironmentObject var obd: OBDService
    @EnvironmentObject var kit: ServiceKit
    @State private var pending: CodingAction?
    @State private var showAdd = false
    @State private var showImport = false

    private var blocked: Bool { !obd.isConnected || kit.busyText != nil }

    var body: some View {
        RiskGate(title: "Скрытые функции") {
            KitStatus()
            if !obd.isConnected { NeedConnection() }
            VehicleIdentityCard()
            SafetyNote()

            Label {
                Text("Справочный каталог WK2 3.6 встроен ниже и подбирается по профилю автомобиля. Для реального чтения и записи BCM нужны подтверждённые адреса, DID и варианты кодирования именно для установленного блока; неподтверждённые команды не отправляются.")
                    .font(.footnote).foregroundStyle(Theme.text2)
            } icon: { Image(systemName: "info.circle").foregroundStyle(Theme.accent) }
            .card()

            SectionHeader(title: "Автоматическое обнаружение блоков")
            Text("Текущий автопоиск проверяет только диапазон 7E0–7E7 (обычно силовые блоки). Он не является поиском BCM на Jeep WK2. Для BCM нужен отдельный подтверждённый профиль адресации FCA/Chrysler и совместимый адаптер; приложение не будет угадывать адреса и выдавать отсутствие ответа за отсутствие блока.")
                .font(.footnote).foregroundStyle(Theme.text2).card()
            Button {
                Task { await kit.scanECUs(obd: obd) }
            } label: {
                Label(kit.busyText == nil ? "Найти доступные блоки" : "Выполняется поиск…", systemImage: "antenna.radiowaves.left.and.right")
            }
            .buttonStyle(GlowButtonStyle()).dim(blocked)
            if !kit.foundECUs.isEmpty {
                ForEach(kit.foundECUs) { ecu in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("ECU \(ecu.request) → \(ecu.response)")
                                .font(.headline).foregroundStyle(.white)
                            Spacer()
                            Pill(text: "Ответил", color: Theme.ok)
                        }
                        Button {
                            Task { await kit.readECUInfo(request: ecu.request, response: ecu.response, obd: obd) }
                        } label: {
                            Label("Прочитать идентификаторы", systemImage: "doc.text.magnifyingglass")
                        }
                        .buttonStyle(GhostButtonStyle()).dim(blocked)
                        ECUProfileMatchView(ecu: ecu)
                    }.card()
                }
            }
            if !kit.foundECUs.isEmpty {
                ECUScanReportView()
            }
            if !kit.ecuInfo.isEmpty {
                SectionHeader(title: "Идентификаторы последнего блока")
                ForEach(kit.ecuInfo) { item in
                    HStack(alignment: .top) {
                        Text(item.title).foregroundStyle(Theme.text2)
                        Spacer(minLength: 12)
                        Text(item.value).foregroundStyle(.white).multilineTextAlignment(.trailing)
                    }.font(.caption).card()
                }
            }
            Text("Важно: это предварительное обнаружение, а не полный опрос всех модулей автомобиля. Отсутствие ответа не доказывает, что блока нет: адреса и протоколы зависят от марки и модели.")
                .font(.caption).foregroundStyle(Theme.text2).card()

            WK2VehicleCatalogView()
            SectionHeader(title: "Каталог пользовательских профилей", subtitle: "Сопоставление импортированных профилей с данными автомобиля")
            CompatibilityCatalogView()
            Button {
                Task {
                    await kit.scanCompatibleFunctions(obd: obd,
                        make: UserDefaults.standard.string(forKey: "vehicle.make") ?? "",
                        model: UserDefaults.standard.string(forKey: "vehicle.model") ?? "",
                        year: UserDefaults.standard.string(forKey: "vehicle.year") ?? "",
                        engine: UserDefaults.standard.string(forKey: "vehicle.engine") ?? "")
                }
            } label: {
                Label("Сопоставить функции с автомобилем", systemImage: "checkmark.seal")
            }
            .buttonStyle(GlowButtonStyle()).dim(blocked || obd.vin.count != 17 || kit.foundECUs.isEmpty)

            SectionHeader(title: "Ваши функции")
            if kit.functions.isEmpty {
                Text("Пока нет профилей. Добавьте вручную или импортируйте.")
                    .font(.subheadline).foregroundStyle(Theme.text2).card()
            }
            ForEach(kit.functions) { f in functionCard(f) }

            HStack(spacing: 10) {
                Button { showAdd = true } label: { Label("Добавить", systemImage: "plus") }.buttonStyle(GhostButtonStyle())
                Button { showImport = true } label: { Label("Импорт", systemImage: "square.and.arrow.down") }.buttonStyle(GhostButtonStyle())
            }

            if !kit.backups.isEmpty {
                SectionHeader(title: "Резервные копии", subtitle: "Исходное значение сохраняется перед каждой записью")
                ForEach(kit.backups.prefix(10)) { b in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(b.profileName).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        Text("\(b.date.formatted(date: .abbreviated, time: .shortened)) · блок \(b.requestID) · DID \(b.did)")
                            .font(.caption).foregroundStyle(Theme.text2)
                        Text(b.originalHex).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text2).lineLimit(2)
                        Button { pending = .rollback(b) } label: { Label("Вернуть исходное значение", systemImage: "arrow.uturn.backward") }
                            .buttonStyle(GhostButtonStyle(color: Theme.warn)).dim(blocked)
                    }
                    .card()
                }
            }
        }
        .sheet(isPresented: $showAdd) { FunctionEditor() }
        .sheet(isPresented: $showImport) { ImportSheet() }
        .sheet(item: $pending) { a in
            switch a {
            case .write(let p, let enable):
                ConfirmSheet(title: "\(enable ? "Включить" : "Выключить"): \(p.name)",
                             details: "Будет изменено значение в блоке \(p.requestID) (DID \(p.did), байт \(p.byteIndex), маска \(p.mask)). Исходное значение сохранится в резервной копии.",
                             actionTitle: enable ? "Включить" : "Выключить") {
                    Task {
                        await kit.setFunction(p, enable: enable, obd: obd,
                            vehicleMake: UserDefaults.standard.string(forKey: "vehicle.make") ?? "",
                            vehicleModel: UserDefaults.standard.string(forKey: "vehicle.model") ?? "",
                            vehicleYear: UserDefaults.standard.string(forKey: "vehicle.year") ?? "",
                            engine: UserDefaults.standard.string(forKey: "vehicle.engine") ?? "")
                    }
                }
            case .rollback(let b):
                ConfirmSheet(title: "Вернуть исходное значение",
                             details: "В блок \(b.requestID) (DID \(b.did)) будет записано значение: \(b.originalHex)",
                             actionTitle: "Восстановить") {
                    Task { await kit.rollback(b, obd: obd) }
                }
            }
        }
    }

    private func functionCard(_ f: FunctionProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(f.name).font(.headline).foregroundStyle(.white)
                    if !f.note.isEmpty { Text(f.note).font(.caption).foregroundStyle(Theme.text2) }
                }
                Spacer()
                if let s = kit.functionStates[f.id] {
                    Pill(text: s ? "Включено" : "Выключено", color: s ? Theme.ok : Theme.text2)
                }
            }
            Text("Блок \(f.requestID) · DID \(f.did) · байт \(f.byteIndex) · маска \(f.mask)")
                .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text2)
            if let status = kit.functionMatchNotes[f.id] {
                Text(status).font(.caption)
                    .foregroundStyle(status.hasPrefix("Подтверждено") ? Theme.ok : Theme.warn)
            } else {
                Text("Состояние не проверено для текущего автомобиля").font(.caption).foregroundStyle(Theme.text2)
            }
            HStack(spacing: 8) {
                Button { Task { await kit.readFunction(f, obd: obd) } } label: { Text("Прочитать") }
                    .buttonStyle(GhostButtonStyle()).dim(blocked)
                Button { pending = .write(f, true) } label: { Text("Вкл") }
                    .buttonStyle(GhostButtonStyle(color: Theme.ok)).dim(blocked || kit.functionMatchNotes[f.id]?.hasPrefix("Подтверждено") != true)
                Button { pending = .write(f, false) } label: { Text("Выкл") }
                    .buttonStyle(GhostButtonStyle(color: Theme.warn)).dim(blocked || kit.functionMatchNotes[f.id]?.hasPrefix("Подтверждено") != true)
            }
        }
        .card()
        .contextMenu {
            Button(role: .destructive) { kit.functions.removeAll { $0.id == f.id } } label: { Label("Удалить профиль", systemImage: "trash") }
        }
    }
}

struct FunctionEditor: View {
    @EnvironmentObject var kit: ServiceKit
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var note = ""
    @State private var req = "7E0"
    @State private var resp = "7E8"
    @State private var did = ""
    @State private var byteIndex = "0"
    @State private var mask = "01"
    @State private var onWhenSet = true
    @State private var vehicleMake = ""
    @State private var vehicleModel = ""
    @State private var yearFrom = ""
    @State private var yearTo = ""
    @State private var engineCode = ""
    @State private var ecuPartNumber = ""
    @State private var evidenceSource = ""

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Новый профиль функции").font(.title3.weight(.bold)).foregroundStyle(.white)
                    TextField("Название", text: $name).fieldStyle()
                    TextField("Описание (модель, источник)", text: $note).fieldStyle()
                    HStack(spacing: 10) { HexField(title: "Запрос", text: $req); HexField(title: "Ответ", text: $resp) }
                    HexField(title: "DID (HEX)", text: $did)
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Байт №").font(.caption).foregroundStyle(Theme.text2)
                            TextField("0", text: $byteIndex).keyboardType(.numberPad).fieldStyle()
                        }
                        HexField(title: "Маска (HEX)", text: $mask)
                    }
                    Toggle("Бит = 1 означает «включено»", isOn: $onWhenSet).foregroundStyle(.white).tint(Theme.accent)
                    SectionHeader(title: "Совместимость", subtitle: "Заполняйте только по документации для конкретного автомобиля")
                    TextField("Марка", text: $vehicleMake).fieldStyle()
                    TextField("Модель / поколение", text: $vehicleModel).fieldStyle()
                    HStack(spacing: 10) {
                        TextField("Год от", text: $yearFrom).keyboardType(.numberPad).fieldStyle()
                        TextField("Год до", text: $yearTo).keyboardType(.numberPad).fieldStyle()
                    }
                    TextField("Код двигателя (если известен)", text: $engineCode).fieldStyle()
                    TextField("Номер блока / ECU (если известен)", text: $ecuPartNumber).fieldStyle()
                    TextField("Источник документации", text: $evidenceSource).fieldStyle()
                    Text("Профиль не считается проверенным автоматически. Статус «Проверен» появится только после подтверждения документации и испытания на соответствующей конфигурации.")
                        .font(.caption).foregroundStyle(Theme.text2)
                    Button {
                        kit.functions.append(FunctionProfile(name: name, note: note, requestID: req.uppercased(), responseID: resp.uppercased(),
                                                             did: did.uppercased(), byteIndex: Int(byteIndex) ?? 0, mask: mask.uppercased(), bitSetMeansOn: onWhenSet,
                                                             vehicleMake: vehicleMake.nilIfBlank, vehicleModel: vehicleModel.nilIfBlank,
                                                             yearFrom: Int(yearFrom), yearTo: Int(yearTo), engineCode: engineCode.nilIfBlank,
                                                             ecuPartNumber: ecuPartNumber.nilIfBlank, evidenceSource: evidenceSource.nilIfBlank,
                                                             isVerified: false))
                        dismiss()
                    } label: { Text("Сохранить") }
                        .buttonStyle(GlowButtonStyle()).dim(name.isEmpty || did.isEmpty)
                    Button { dismiss() } label: { Text("Отмена") }.buttonStyle(GhostButtonStyle(color: Theme.text2))
                }
                .padding(20)
            }
        }
    }
}

// MARK: - Калибровки и адаптации

struct CalibrationView: View {
    @EnvironmentObject var obd: OBDService
    @EnvironmentObject var kit: ServiceKit
    @State private var pending: RoutineProfile?
    @State private var showImport = false
    @State private var showAdd = false

    private var blocked: Bool { !obd.isConnected || kit.busyText != nil }

    var body: some View {
        RiskGate(title: "Калибровки и адаптации") {
            KitStatus()
            if !obd.isConnected { NeedConnection() }
            SafetyNote()

            Label {
                Text("Процедуры вроде калибровки угла руля, адаптации дросселя или регистрации АКБ у каждой марки имеют свои идентификаторы. Добавьте профиль из документации на вашу модель — приложение выполнит его и покажет ответ блока.")
                    .font(.footnote).foregroundStyle(Theme.text2)
            } icon: { Image(systemName: "info.circle").foregroundStyle(Theme.accent) }
            .card()

            SectionHeader(title: "Ваши процедуры")
            if kit.routines.isEmpty {
                Text("Пока нет профилей. Добавьте вручную или импортируйте.")
                    .font(.subheadline).foregroundStyle(Theme.text2).card()
            }
            ForEach(kit.routines) { r in
                VStack(alignment: .leading, spacing: 10) {
                    Text(r.name).font(.headline).foregroundStyle(.white)
                    if !r.note.isEmpty { Text(r.note).font(.caption).foregroundStyle(Theme.text2) }
                    if !r.steps.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(r.steps.enumerated()), id: \.offset) { i, s in
                                HStack(alignment: .top, spacing: 8) {
                                    Text("\(i + 1)").font(.caption.bold()).foregroundStyle(.white)
                                        .frame(width: 20, height: 20).background(Theme.gradient, in: Circle())
                                    Text(s).font(.footnote).foregroundStyle(.white.opacity(0.9))
                                }
                            }
                        }
                    }
                    Text("Блок \(r.requestID) · процедура \(r.routineID)")
                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text2)
                    Button { pending = r } label: { Label("Запустить", systemImage: "play.fill") }
                        .buttonStyle(GlowButtonStyle()).dim(blocked)
                }
                .card()
                .contextMenu {
                    Button(role: .destructive) { kit.routines.removeAll { $0.id == r.id } } label: { Label("Удалить профиль", systemImage: "trash") }
                }
            }
            HStack(spacing: 10) {
                Button { showAdd = true } label: { Label("Добавить", systemImage: "plus") }.buttonStyle(GhostButtonStyle())
                Button { showImport = true } label: { Label("Импорт", systemImage: "square.and.arrow.down") }.buttonStyle(GhostButtonStyle())
            }
        }
        .sheet(isPresented: $showAdd) { RoutineEditor() }
        .sheet(isPresented: $showImport) { ImportSheet() }
        .sheet(item: $pending) { r in
            ConfirmSheet(title: "Запустить: \(r.name)",
                         details: "Выполните шаги из списка. Процедура будет отправлена блоку \(r.requestID) (ID \(r.routineID)).",
                         actionTitle: "Запустить") {
                Task { await kit.runRoutine(r, obd: obd) }
            }
        }
    }
}

struct RoutineEditor: View {
    @EnvironmentObject var kit: ServiceKit
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var note = ""
    @State private var req = "7E0"
    @State private var resp = "7E8"
    @State private var rid = ""
    @State private var option = ""
    @State private var ext = true
    @State private var steps = ""

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Новая процедура").font(.title3.weight(.bold)).foregroundStyle(.white)
                    TextField("Название", text: $name).fieldStyle()
                    TextField("Описание (модель, источник)", text: $note).fieldStyle()
                    HStack(spacing: 10) { HexField(title: "Запрос", text: $req); HexField(title: "Ответ", text: $resp) }
                    HexField(title: "ID процедуры (HEX)", text: $rid)
                    HexField(title: "Параметры (HEX через пробел, можно пусто)", text: $option)
                    Toggle("Расширенная сессия (10 03)", isOn: $ext).foregroundStyle(.white).tint(Theme.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Шаги перед запуском (по одному в строке)").font(.caption).foregroundStyle(Theme.text2)
                        TextEditor(text: $steps).scrollContentBackground(.hidden).frame(height: 90)
                            .padding(8).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12)).foregroundStyle(.white)
                    }
                    Button {
                        let list = steps.split(separator: "\n").map { String($0) }
                        kit.routines.append(RoutineProfile(name: name, note: note, requestID: req.uppercased(), responseID: resp.uppercased(),
                                                           routineID: rid.uppercased(), option: option.uppercased(), extendedSession: ext, steps: list))
                        dismiss()
                    } label: { Text("Сохранить") }
                        .buttonStyle(GlowButtonStyle()).dim(name.isEmpty || rid.isEmpty)
                    Button { dismiss() } label: { Text("Отмена") }.buttonStyle(GhostButtonStyle(color: Theme.text2))
                }
                .padding(20)
            }
        }
    }
}

// MARK: - Копия данных блока (чтение памяти)

struct DumpView: View {
    @EnvironmentObject var obd: OBDService
    @EnvironmentObject var kit: ServiceKit
    @State private var req = "7E0"
    @State private var resp = "7E8"
    @State private var start = "00000000"
    @State private var length = "1024"
    @State private var chunk = 128
    @State private var addrBytes = 4
    @State private var confirm = false

    private var blocked: Bool { !obd.isConnected || kit.busyText != nil }

    var body: some View {
        RiskGate(title: "Копия данных блока") {
            KitStatus()
            if !obd.isConnected { NeedConnection() }
            SafetyNote()

            Label {
                Text("Чтение памяти (UDS 0x23) не меняет данные блока, но работает только там, где производитель его разрешил. Большинство блоков требуют разблокировки (Security Access) и откажут — приложение не содержит обхода защиты. Полную копию прошивки обычно делают специальным оборудованием. Запись прошивки не поддерживается.")
                    .font(.footnote).foregroundStyle(Theme.text2)
            } icon: { Image(systemName: "info.circle").foregroundStyle(Theme.accent) }
            .card()

            Group {
            SectionHeader(title: "Параметры чтения")
            HStack(spacing: 10) { HexField(title: "Запрос", text: $req); HexField(title: "Ответ", text: $resp) }
            HexField(title: "Начальный адрес (HEX)", text: $start)
            VStack(alignment: .leading, spacing: 4) {
                Text("Длина, байт (до 1 048 576)").font(.caption).foregroundStyle(Theme.text2)
                TextField("1024", text: $length).keyboardType(.numberPad).fieldStyle()
            }
            HStack {
                Text("Размер блока").foregroundStyle(.white)
                Spacer()
                Picker("Размер блока", selection: $chunk) {
                    Text("64").tag(64)
                    Text("128").tag(128)
                    Text("240").tag(240)
                }.pickerStyle(.segmented).frame(width: 190)
            }
            .card(padding: 12)
            HStack {
                Text("Байт в адресе").foregroundStyle(.white)
                Spacer()
                Picker("Байт в адресе", selection: $addrBytes) {
                    Text("2").tag(2)
                    Text("3").tag(3)
                    Text("4").tag(4)
                }.pickerStyle(.segmented).frame(width: 150)
            }
            .card(padding: 12)

            }
            Group {
            Button { confirm = true } label: { Label("Начать чтение", systemImage: "arrow.down.doc") }
                .buttonStyle(GlowButtonStyle()).dim(blocked)

            if kit.busyText != nil {
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: kit.dumpProgress).tint(Theme.accent)
                    Text("Прочитано \(kit.dumpBytes) байт").font(.caption).foregroundStyle(Theme.text2)
                    Button { kit.cancelDump() } label: { Text("Остановить") }
                        .buttonStyle(GhostButtonStyle(color: Theme.bad))
                }
                .card()
            }
            if let url = kit.dumpURL {
                ShareLink(item: url) { Label("Поделиться файлом", systemImage: "square.and.arrow.up") }
                    .buttonStyle(GhostButtonStyle())
            }
            }
        }
        .sheet(isPresented: $confirm) {
            ConfirmSheet(title: "Прочитать память блока \(req)?",
                         details: "Скорость через ELM327 невысокая: около 1 КБ за несколько секунд. Двигатель должен быть заглушен, зажигание включено.",
                         actionTitle: "Начать") {
                let a = UInt32(start.trimmingCharacters(in: .whitespaces), radix: 16) ?? 0
                Task {
                    await kit.dump(request: req, response: resp, start: a, length: Int(length) ?? 1024,
                                   chunk: chunk, addrBytes: addrBytes, obd: obd)
                }
            }
        }
    }
}

// MARK: - База кодов неисправностей (причины и способы устранения)

enum DTCDatabase {
    static func info(for code: String) -> DTCInfo {
        table[code.uppercased()] ?? fallback(for: code.uppercased())
    }

    private static func fallback(for code: String) -> DTCInfo {
        let ch = Array(code)
        var area = "неизвестная система"
        var maker = false
        if ch.count == 5 {
            switch ch[0] {
            case "P":
                maker = (ch[1] == "1" || ch[1] == "3")
                switch ch[2] {
                case "0", "1": area = "топливо и воздух (датчики, смесь)"
                case "2": area = "форсунки и топливоподача"
                case "3": area = "система зажигания, пропуски зажигания"
                case "4": area = "системы контроля выбросов"
                case "5": area = "скорость, холостой ход, вспомогательные цепи"
                case "6": area = "бортовой компьютер (ЭБУ) и его выходы"
                case "7", "8", "9": area = "трансмиссия (коробка передач)"
                default: area = "силовой агрегат"
                }
            case "B": area = "кузовная электроника (подушки безопасности, комфорт)"; maker = true
            case "C": area = "шасси (ABS, ESP, подвеска, рулевое)"; maker = true
            case "U": area = "связь между блоками управления (шина CAN)"
            default: break
            }
        }
        var causes = ["Неисправность датчика, исполнительного механизма или их проводки в области: \(area)"]
        if maker { causes.append("Это код, специфичный для производителя: точное значение зависит от марки и модели") }
        var fixes = [
            "Найдите точное описание кода \(code) для вашей марки и модели (кнопка поиска ниже)",
            "Осмотрите проводку и разъёмы соответствующих узлов: окисление, обрывы, следы влаги",
            "Проверьте предохранители и состояние аккумулятора (напряжение не ниже 12,4 В)",
            "Сотрите ошибку и проверьте, возвращается ли она. Если да — нужна углублённая диагностика в сервисе",
        ]
        var sev = Severity.warning
        if code.hasPrefix("B") {
            fixes.insert("Не проверяйте цепи подушек безопасности самостоятельно — только в сервисе", at: 0)
        }
        if code.hasPrefix("U") { sev = .warning }
        return DTCInfo(title: "\(code): \(area)", severity: sev, causes: causes, fixes: fixes)
    }

    private static let table: [String: DTCInfo] = {
        var t: [String: DTCInfo] = [:]
        func add(_ code: String, _ title: String, _ sev: Severity, _ causes: [String], _ fixes: [String]) {
            t[code] = DTCInfo(title: title, severity: sev, causes: causes, fixes: fixes)
        }

        let circuitCauses = ["Обрыв, замыкание или окисление проводки и разъёма", "Неисправный датчик", "Редко — неисправность блока управления"]
        let circuitFixes = ["Осмотрите разъём и проводку датчика, очистите контакты",
                            "Проверьте питание и сопротивление датчика по руководству вашей модели",
                            "Если проводка в порядке — замените датчик",
                            "Сотрите ошибку и проверьте, вернётся ли она"]

        // Воздух / топливо
        add("P0016", "Рассогласование положения коленвала и распредвала (ряд 1)", .critical,
            ["Растянута цепь ГРМ или перескочил ремень ГРМ", "Неисправен датчик коленвала или распредвала", "Неисправен фазорегулятор / проблемы с маслом"],
            ["Проверьте уровень и состояние масла", "Не ездите, если двигатель работает неровно или слышен шум цепи — возможен перескок ГРМ и поломка двигателя", "Проверьте метки ГРМ и натяжение цепи/ремня в сервисе", "Проверьте датчики коленвала и распредвала, при необходимости замените"])
        add("P0087", "Давление в топливной рейке слишком низкое", .warning,
            ["Забит топливный фильтр", "Слабый топливный насос (в т.ч. ТНВД)", "Утечка топлива, неисправный регулятор давления", "Неисправен датчик давления в рейке"],
            ["Замените топливный фильтр", "Проверьте давление топлива манометром", "Проверьте насос, регулятор давления и трубки на утечки", "Проверьте качество топлива, при плохом — замените"])

        let maf = ["Загрязнён или вышел из строя датчик массового расхода воздуха (ДМРВ)", "Подсос воздуха после датчика (трещины гофры, плохо затянутые хомуты)", "Забит воздушный фильтр", "Проблемы с проводкой или разъёмом"]
        let mafFix = ["Замените воздушный фильтр", "Осмотрите гофру и патрубки впуска на трещины, подтяните хомуты", "Очистите ДМРВ специальным очистителем (чувствительный элемент руками не трогайте)", "Если не помогло — замените датчик"]
        add("P0100", "Цепь датчика массового расхода воздуха (ДМРВ)", .warning, maf, mafFix)
        add("P0101", "ДМРВ: показания вне допустимого диапазона", .warning, maf, mafFix)
        add("P0102", "ДМРВ: слишком низкий сигнал", .warning, maf, mafFix)
        add("P0103", "ДМРВ: слишком высокий сигнал", .warning, maf, mafFix)

        let map = ["Засорён или отсоединён вакуумный шланг датчика", "Неисправен датчик давления во впуске (MAP)", "Подсос воздуха во впускном коллекторе", "Проводка или разъём"]
        let mapFix = ["Проверьте вакуумный шланг датчика", "Проверьте впуск на подсосы воздуха", "Проверьте питание и сигнал датчика", "Замените датчик MAP"]
        add("P0105", "Цепь датчика давления во впускном коллекторе (MAP)", .warning, map, mapFix)
        add("P0106", "Датчик MAP: показания вне диапазона", .warning, map, mapFix)
        add("P0107", "Датчик MAP: слишком низкий сигнал", .warning, map, mapFix)
        add("P0108", "Датчик MAP: слишком высокий сигнал", .warning, map, mapFix)

        add("P0110", "Цепь датчика температуры впускного воздуха", .info, circuitCauses, circuitFixes)
        add("P0112", "Датчик температуры впускного воздуха: низкий сигнал", .info, circuitCauses, circuitFixes)
        add("P0113", "Датчик температуры впускного воздуха: высокий сигнал", .info, circuitCauses, circuitFixes)

        let ect = ["Неисправен датчик температуры охлаждающей жидкости", "Окисление или обрыв проводки", "Термостат или система охлаждения (если показания реально неверны)"]
        let ectFix = ["Сравните показания на вкладке «Датчики» с реальной температурой (на прогретом двигателе ~90 °C)", "Проверьте разъём и проводку датчика", "Замените датчик температуры ОЖ", "Следите за температурой: при неисправном датчике блок может не включать вентилятор — риск перегрева"]
        add("P0115", "Цепь датчика температуры охлаждающей жидкости", .warning, ect, ectFix)
        add("P0117", "Датчик температуры ОЖ: низкий сигнал", .warning, ect, ectFix)
        add("P0118", "Датчик температуры ОЖ: высокий сигнал", .warning, ect, ectFix)

        let tps = ["Износ или загрязнение датчика положения дроссельной заслонки", "Нагар на дроссельной заслонке", "Проводка и разъём", "Неисправность электронного дросселя"]
        let tpsFix = ["Очистите дроссельный узел специальным очистителем", "Проверьте разъём и проводку", "Выполните адаптацию дросселя (после очистки/сброса клеммы)", "При неисправности — замена дроссельного узла"]
        add("P0120", "Цепь датчика положения дросселя / педали (A)", .warning, tps, tpsFix)
        add("P0121", "Датчик положения дросселя: показания вне диапазона", .warning, tps, tpsFix)
        add("P0122", "Датчик положения дросселя: низкий сигнал", .warning, tps, tpsFix)
        add("P0123", "Датчик положения дросселя: высокий сигнал", .warning, tps, tpsFix)

        add("P0125", "Недостаточная температура ОЖ для режима обратной связи", .info,
            ["Термостат застрял в открытом положении", "Неисправен датчик температуры ОЖ", "Низкий уровень охлаждающей жидкости"],
            ["Проверьте уровень ОЖ", "Проверьте, прогревается ли двигатель до рабочей температуры", "Замените термостат", "Проверьте датчик температуры ОЖ"])
        add("P0128", "Температура ОЖ ниже порога термостата", .info,
            ["Термостат залип в открытом положении", "Неисправен датчик температуры ОЖ", "Низкий уровень ОЖ"],
            ["Проверьте уровень ОЖ", "Замените термостат (самая частая причина)", "Проверьте датчик температуры ОЖ"])

        // Кислородные датчики
        let o2Kinds = ["цепь датчика", "низкое напряжение", "высокое напряжение", "медленный отклик", "нет активности", "цепь нагревателя"]
        let o2Causes = ["Датчик выработал ресурс или загрязнён", "Обрыв проводки / окисленный разъём", "Утечка выхлопа перед датчиком", "Неправильная смесь (подсос воздуха, форсунки)", "Сгорел предохранитель или нагреватель датчика"]
        let o2Fix = ["Проверьте разъём, проводку и предохранитель нагревателя", "Устраните подсосы воздуха и утечки выхлопа", "Проверьте топливные коррекции на вкладке «Датчики»", "Замените датчик (его ресурс обычно 80–150 тыс. км)"]
        let o2Sets: [(Int, String)] = [(130, "ряд 1, датчик 1 (до катализатора)"), (136, "ряд 1, датчик 2 (после катализатора)"),
                                       (150, "ряд 2, датчик 1 (до катализатора)"), (156, "ряд 2, датчик 2 (после катализатора)")]
        for (start, name) in o2Sets {
            for (i, kind) in o2Kinds.enumerated() {
                add(String(format: "P%04d", start + i), "Кислородный датчик, \(name): \(kind)", .warning, o2Causes, o2Fix)
            }
        }

        // Смесь
        add("P0171", "Бедная смесь (ряд 1)", .warning,
            ["Подсос воздуха (впускной коллектор, патрубки, вакуумные шланги)", "Загрязнён ДМРВ", "Низкое давление топлива, забитый фильтр или форсунки", "Утечка выхлопа перед лямбда-зондом", "Неисправная вентиляция картера (PCV)"],
            ["Осмотрите впускной тракт и вакуумные шланги на трещины", "Очистите ДМРВ", "Проверьте давление топлива и замените топливный фильтр", "Проверьте систему вентиляции картера", "Проверьте лямбда-зонд"])
        add("P0172", "Богатая смесь (ряд 1)", .warning,
            ["Забит воздушный фильтр", "Неисправный ДМРВ или лямбда-зонд", "Подтекающие форсунки или высокое давление топлива", "Неисправный датчик температуры ОЖ"],
            ["Замените воздушный фильтр", "Проверьте ДМРВ и лямбда-зонд", "Проверьте давление топлива и форсунки", "Проверьте датчик температуры ОЖ"])
        add("P0174", "Бедная смесь (ряд 2)", .warning, t["P0171"]!.causes, t["P0171"]!.fixes)
        add("P0175", "Богатая смесь (ряд 2)", .warning, t["P0172"]!.causes, t["P0172"]!.fixes)

        // Форсунки
        for n in 1...8 {
            add("P020\(n)", "Цепь форсунки цилиндра \(n)", .warning,
                ["Обрыв или замыкание проводки форсунки", "Неисправная форсунка", "Окисленный разъём", "Редко — драйвер форсунки в блоке управления"],
                ["Осмотрите разъём и проводку форсунки", "Измерьте сопротивление форсунки (по данным производителя)", "Замените форсунку или промойте её", "Если ошибки на нескольких цилиндрах — проверьте блок управления и питание"])
        }

        add("P0217", "Перегрев двигателя", .critical,
            ["Низкий уровень охлаждающей жидкости или утечка", "Неисправен термостат", "Не включается вентилятор радиатора", "Неисправна помпа, забит радиатор"],
            ["Немедленно остановитесь и заглушите двигатель. Не открывайте крышку расширительного бачка на горячем двигателе", "После остывания проверьте уровень ОЖ и утечки", "Проверьте работу вентилятора и термостата", "Не ездите до устранения причины — риск повреждения ГБЦ"])
        add("P0230", "Цепь управления топливным насосом", .warning,
            ["Неисправно реле или предохранитель топливного насоса", "Неисправен топливный насос", "Проблемы проводки"],
            ["Проверьте предохранитель и реле насоса", "Проверьте напряжение на насосе", "Замените насос при необходимости"])
        add("P0234", "Избыточное давление наддува (турбина)", .warning,
            ["Заедает актуатор или вестгейт турбины", "Неисправен клапан управления наддувом", "Неисправен датчик давления наддува"],
            ["Проверьте шланги и актуатор вестгейта", "Проверьте электромагнитный клапан наддува", "Проверьте датчик давления наддува", "Обратитесь в сервис — избыточный наддув вредит двигателю"])
        add("P0299", "Недостаточное давление наддува (турбина)", .warning,
            ["Утечка воздуха в патрубках после турбины/интеркулера", "Неисправен вестгейт / геометрия турбины", "Износ или повреждение турбины", "Забит воздушный фильтр или катализатор/DPF"],
            ["Проверьте патрубки и хомуты интеркулера на лопнувшие места и масло", "Замените воздушный фильтр", "Проверьте работу актуатора турбины", "Проверьте люфт вала турбины в сервисе"])
        add("P0380", "Цепь свечей накала (A)", .warning,
            ["Перегорели свечи накала", "Неисправно реле свечей накала", "Окисление или обрыв проводки"],
            ["Измерьте сопротивление каждой свечи", "Проверьте реле и предохранитель", "Замените неисправные свечи накала"])
        add("P0670", "Цепь блока управления свечами накала", .warning,
            ["Неисправен блок управления свечами накала", "Проводка или предохранитель", "Неисправные свечи накала"],
            ["Проверьте предохранители и питание блока", "Проверьте свечи накала", "Замените блок управления свечами"])

        // Зажигание и пропуски
        add("P0300", "Случайные / множественные пропуски зажигания", .warning,
            ["Изношенные свечи зажигания", "Неисправные катушки или провода", "Подсос воздуха, плохое качество топлива", "Низкая компрессия, проблемы ГРМ", "Низкое давление топлива или неисправные форсунки"],
            ["Если лампа Check Engine мигает — прекратите поездку: пропуски портят катализатор", "Замените свечи зажигания", "Проверьте катушки зажигания (поменяйте местами для проверки)", "Проверьте давление топлива и подсосы воздуха", "При необходимости измерьте компрессию"])
        for n in 1...8 {
            add("P030\(n)", "Пропуски зажигания в цилиндре \(n)", .warning,
                ["Изношенная свеча или повреждённая катушка цилиндра \(n)", "Неисправная форсунка цилиндра \(n)", "Низкая компрессия в цилиндре \(n)", "Подсос воздуха около цилиндра \(n)"],
                ["Если Check Engine мигает — прекратите поездку, иначе пострадает катализатор", "Замените свечу цилиндра \(n)", "Поменяйте катушку с соседним цилиндром и посмотрите, переместилась ли ошибка", "Проверьте форсунку и компрессию цилиндра \(n)"])
            add("P035\(n)", "Цепь катушки зажигания цилиндра \(n)", .warning,
                ["Неисправная катушка зажигания", "Обрыв проводки или плохой контакт разъёма", "Редко — драйвер катушки в блоке управления"],
                ["Проверьте разъём и проводку катушки", "Поменяйте катушку с другим цилиндром для проверки", "Замените катушку и свечи"])
        }
        add("P0325", "Цепь датчика детонации (ряд 1)", .warning, circuitCauses, circuitFixes)
        add("P0335", "Цепь датчика положения коленвала", .critical,
            ["Неисправен датчик коленвала", "Повреждён задающий диск / шкив", "Проводка и разъём датчика"],
            ["Двигатель может внезапно заглохнуть — ограничьте поездки", "Проверьте разъём и проводку датчика", "Проверьте зазор и состояние зубчатого диска", "Замените датчик коленвала"])
        add("P0336", "Датчик коленвала: сигнал вне диапазона", .critical, t["P0335"]!.causes, t["P0335"]!.fixes)
        add("P0340", "Цепь датчика положения распредвала", .warning, circuitCauses, circuitFixes)
        add("P0341", "Датчик распредвала: сигнал вне диапазона", .warning,
            ["Неисправен датчик распредвала", "Растянута цепь ГРМ, нарушены фазы", "Проводка и разъём"],
            ["Проверьте проводку и разъём", "Проверьте состояние цепи/ремня ГРМ", "Замените датчик распредвала"])

        // Выбросы
        let egr = ["Закоксован или залип клапан EGR", "Забиты каналы рециркуляции нагаром", "Неисправен датчик или вакуумный привод клапана", "Проводка и разъём"]
        let egrFix = ["Снимите и очистите клапан EGR и каналы от нагара", "Проверьте вакуумные шланги или электропривод клапана", "Замените клапан EGR, если не помогло"]
        add("P0400", "Система рециркуляции отработавших газов (EGR)", .warning, egr, egrFix)
        add("P0401", "Недостаточный поток EGR", .warning, egr, egrFix)
        add("P0402", "Избыточный поток EGR", .warning, egr, egrFix)
        add("P0403", "Цепь управления клапаном EGR", .warning, egr, egrFix)
        add("P0411", "Неправильный поток системы вторичного воздуха", .info,
            ["Неисправен насос вторичного воздуха", "Забит клапан или шланги", "Проводка и реле"],
            ["Проверьте насос и реле", "Проверьте шланги и клапан вторичного воздуха", "Замените неисправный узел"])

        let cat = ["Катализатор выработал ресурс", "Неисправен лямбда-зонд после катализатора", "Утечка выхлопа до или в районе катализатора", "Длительные пропуски зажигания или богатая смесь, которые повредили катализатор"]
        let catFix = ["Сначала исключите причины: пропуски зажигания, утечки выхлопа, ошибки смеси", "Проверьте лямбда-зонды (до и после катализатора)", "Если всё исправно — замените катализатор", "Ехать можно, но не откладывайте: расход топлива и выбросы растут"]
        add("P0420", "Эффективность катализатора ниже порога (ряд 1)", .warning, cat, catFix)
        add("P0430", "Эффективность катализатора ниже порога (ряд 2)", .warning, cat, catFix)

        let evap = ["Плохо закрыта или повреждена крышка топливного бака", "Треснули или отсоединились шланги паров топлива", "Неисправен клапан продувки или вентиляции адсорбера", "Неисправен датчик давления в баке"]
        let evapFix = ["Плотно затяните крышку бака (до щелчков), при трещинах — замените", "Осмотрите шланги паров топлива и адсорбер", "Проверьте клапан продувки (EVAP purge) и клапан вентиляции", "Сотрите ошибку: если вернулась — поиск утечки дымовым тестом в сервисе"]
        add("P0440", "Система улавливания паров топлива (EVAP)", .info, evap, evapFix)
        add("P0441", "EVAP: неправильный поток продувки", .info, evap, evapFix)
        add("P0442", "EVAP: небольшая утечка", .info, evap, evapFix)
        add("P0443", "Цепь клапана продувки EVAP", .info, evap, evapFix)
        add("P0446", "Цепь клапана вентиляции EVAP", .info, evap, evapFix)
        add("P0455", "EVAP: большая утечка", .info, evap, evapFix)
        add("P0456", "EVAP: очень малая утечка", .info, evap, evapFix)

        add("P0480", "Цепь управления вентилятором охлаждения 1", .warning,
            ["Неисправен вентилятор или его реле", "Сгорел предохранитель", "Проводка"],
            ["Проверьте предохранитель и реле вентилятора", "Подайте напряжение напрямую на вентилятор для проверки", "Замените вентилятор или реле", "Следите за температурой — риск перегрева в пробках"])

        // Скорость / холостой ход / питание
        add("P0500", "Датчик скорости автомобиля", .warning, circuitCauses, ["Проверьте работу спидометра", "Проверьте разъём и проводку датчика скорости (или ABS-датчиков колёс)"] + circuitFixes.suffix(2))
        let idle = ["Загрязнён дроссель или регулятор холостого хода", "Подсос воздуха", "Неисправен датчик ДМРВ/MAP/температуры", "Проблемы со свечами и катушками"]
        let idleFix = ["Очистите дроссель и регулятор холостого хода", "Проверьте вакуумные шланги и впуск на подсосы", "Выполните адаптацию дросселя", "Проверьте свечи и датчики"]
        add("P0505", "Неисправность системы холостого хода", .warning, idle, idleFix)
        add("P0506", "Обороты холостого хода ниже нормы", .warning, idle, idleFix)
        add("P0507", "Обороты холостого хода выше нормы", .warning, idle, idleFix)
        add("P0520", "Цепь датчика давления масла", .warning, circuitCauses, circuitFixes)
        add("P0524", "Слишком низкое давление масла", .critical,
            ["Низкий уровень масла", "Износ масляного насоса или вкладышей", "Неисправный датчик давления масла (реже)", "Забит маслозаборник"],
            ["Немедленно заглушите двигатель и проверьте уровень масла", "Не ездите, пока не будет подтверждено нормальное давление механическим манометром", "Долейте масло, проверьте утечки", "Замените датчик, если давление в порядке"])
        add("P0562", "Низкое напряжение бортовой сети", .warning,
            ["Слабый аккумулятор", "Неисправен генератор или регулятор напряжения", "Окисленные клеммы, плохая масса"],
            ["Измерьте напряжение на клеммах: заведённый двигатель должен давать 13,5–14,7 В", "Очистите и затяните клеммы, проверьте массу", "Проверьте ремень и генератор", "Проверьте аккумулятор"])
        add("P0563", "Высокое напряжение бортовой сети", .warning,
            ["Неисправен регулятор напряжения генератора", "Проблемы с аккумулятором"],
            ["Измерьте напряжение при работающем двигателе (норма до ~14,7 В)", "Замените реле-регулятор или генератор", "Высокое напряжение вредит электронике — не затягивайте"])
        add("P0571", "Цепь выключателя стоп-сигнала", .info,
            ["Неисправен выключатель педали тормоза", "Не работают стоп-сигналы", "Регулировка выключателя сбита"],
            ["Проверьте, горят ли стоп-сигналы", "Отрегулируйте или замените выключатель педали тормоза", "Проверьте предохранитель"])

        // Блок управления
        add("P0600", "Ошибка связи внутри блока управления", .warning,
            ["Проблемы CAN-шины", "Неисправен блок управления", "Проводка, питание, масса"],
            ["Проверьте питание и массу блока управления", "Проверьте аккумулятор и клеммы", "При повторении — диагностика блока в сервисе"])
        add("P0601", "Ошибка памяти блока управления (контрольная сумма)", .warning,
            ["Сбой памяти блока управления", "Просадка питания при запуске", "Неудачная прошивка/чип-тюнинг"],
            ["Сотрите ошибку и проверьте, вернётся ли она", "Проверьте аккумулятор и массу", "При повторении — прошивка или замена блока"])
        add("P0606", "Ошибка процессора блока управления", .critical,
            ["Неисправен блок управления", "Проблемы питания или массы"],
            ["Проверьте питание, массу и аккумулятор", "Обратитесь в сервис: часто требуется ремонт или замена блока"])
        add("P0638", "Электронный дроссель: диапазон управления", .warning, tps, tpsFix)

        // Трансмиссия
        add("P0700", "Ошибка системы управления трансмиссией", .warning,
            ["Любая неисправность АКПП: блок управления коробкой сохранил свой код"],
            ["Считайте коды именно блока АКПП (нужен сканер с доступом к TCM)", "Проверьте уровень и состояние масла в коробке", "Обратитесь в сервис"])
        add("P0715", "Датчик входной скорости трансмиссии", .warning, circuitCauses, ["Проверьте уровень и состояние масла в АКПП"] + circuitFixes)
        add("P0720", "Датчик выходной скорости трансмиссии", .warning, circuitCauses, ["Проверьте уровень и состояние масла в АКПП"] + circuitFixes)
        add("P0730", "Неверное передаточное число", .warning,
            ["Низкий уровень или плохое состояние масла АКПП", "Износ фрикционов, проскальзывание", "Неисправные соленоиды"],
            ["Проверьте уровень и состояние масла АКПП", "Не эксплуатируйте с проскальзыванием: износ ускоряется", "Диагностика коробки в сервисе"])
        add("P0740", "Цепь муфты блокировки гидротрансформатора", .warning,
            ["Неисправен соленоид блокировки", "Грязное масло АКПП", "Износ гидротрансформатора"],
            ["Замените масло и фильтр АКПП", "Проверьте соленоид блокировки", "Диагностика в сервисе"])
        add("P0750", "Соленоид переключения передач A", .warning,
            ["Неисправен соленоид", "Грязное масло АКПП или забитый фильтр", "Проводка"],
            ["Проверьте уровень и состояние масла", "Замените масло и фильтр", "Проверьте или замените соленоид"])

        // P2xxx
        add("P2002", "Эффективность сажевого фильтра (DPF) ниже порога", .warning,
            ["DPF забит сажей", "Неудачные регенерации (много коротких поездок)", "Неисправны датчики давления/температуры DPF"],
            ["Совершите поездку 20–30 минут на высокой скорости для принудительной регенерации", "Проверьте уровень масла (при разбавлении топливом — устраните причину)", "Проверьте датчики DPF", "При необходимости — принудительная регенерация или чистка в сервисе"])
        add("P2101", "Цепь привода электронного дросселя", .warning, tps, tpsFix)
        add("P2135", "Рассогласование сигналов датчиков дросселя / педали", .warning, tps, tpsFix)
        add("P2279", "Подсос воздуха во впускной системе", .warning,
            ["Трещины гофры или патрубков впуска", "Неплотно закрыт клапан продувки или вентиляции картера"],
            ["Осмотрите весь впускной тракт на трещины", "Проверьте патрубки и хомуты", "Проверьте систему вентиляции картера"])

        // Связь
        let net = ["Низкое напряжение аккумулятора", "Обрыв или замыкание проводов шины CAN", "Неисправен один из блоков управления на шине", "Окисленные разъёмы"]
        let netFix = ["Проверьте аккумулятор и клеммы", "Проверьте разъёмы и проводку шины CAN", "Определите, какой блок не отвечает (нужен сканер с доступом ко всем блокам)", "Обратитесь в сервис — сетевые неисправности сложно искать вручную"]
        add("U0073", "Шина связи CAN отключена (Bus Off)", .warning, net, netFix)
        add("U0100", "Потеряна связь с блоком управления двигателем (ECM)", .warning, net, netFix)
        add("U0101", "Потеряна связь с блоком управления трансмиссией (TCM)", .warning, net, netFix)
        add("U0121", "Потеряна связь с блоком ABS", .warning, net, netFix)
        add("U0140", "Потеряна связь с блоком кузовной электроники (BCM)", .warning, net, netFix)

        // Шасси
        let wheels: [(String, String)] = [("C0035", "левое переднее"), ("C0040", "правое переднее"), ("C0045", "левое заднее"), ("C0050", "правое заднее")]
        for (code, pos) in wheels {
            add(code, "Датчик скорости колеса ABS: \(pos) (для большинства марок)", .warning,
                ["Загрязнён или повреждён датчик ABS", "Повреждён кольцевой магнитный / зубчатый ротор (на ступице)", "Обрыв проводки (часто у колеса)"],
                ["Проверьте, не загорелись ли лампы ABS/ESP — система может не работать", "Осмотрите датчик и ротор, очистите от грязи", "Проверьте проводку и разъём около колеса", "Замените датчик; тормоза остаются рабочими, но без ABS"])
        }
        return t
    }()
}

// MARK: - Гараж пользователя

struct GarageVehicle: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var vin: String
    var nickname: String
    var addedAt: Date = Date()
}

struct GarageView: View {
    @AppStorage("obdscanner.garage.vehicles") private var savedVehicles = "[]"
    @State private var vehicles: [GarageVehicle] = []
    @State private var showingAdd = false
    @State private var selectedVehicle: GarageVehicle?

    private var decodedVehicles: [GarageVehicle] {
        guard let data = savedVehicles.data(using: .utf8),
              let result = try? JSONDecoder().decode([GarageVehicle].self, from: data) else { return [] }
        return result
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        ScreenTitle(text: "Мой гараж")
                        HStack(spacing: 12) {
                            Image(systemName: "car.2.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(vehicles.count) автомобилей")
                                    .font(.title3.bold()).foregroundStyle(.white)
                                Text("Храните VIN и быстро открывайте карточку автомобиля")
                                    .font(.caption).foregroundStyle(Theme.text2)
                            }
                            Spacer()
                        }
                        .card()

                        Button { showingAdd = true } label: {
                            Label("Добавить автомобиль по VIN", systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(GlowButtonStyle())

                        if vehicles.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: "car.side")
                                    .font(.system(size: 48)).foregroundStyle(Theme.accent.opacity(0.8))
                                Text("Гараж пока пуст")
                                    .font(.headline).foregroundStyle(.white)
                                Text("Добавьте автомобиль — приложение сохранит его VIN на этом iPhone.")
                                    .font(.subheadline).multilineTextAlignment(.center)
                                    .foregroundStyle(Theme.text2)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 34).card()
                        } else {
                            ForEach(vehicles) { vehicle in
                                Button { selectedVehicle = vehicle } label: {
                                    HStack(spacing: 14) {
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(Theme.accent.opacity(0.14))
                                            .frame(width: 58, height: 58)
                                            .overlay(Image(systemName: "car.side.fill")
                                                .font(.system(size: 27)).foregroundStyle(Theme.accent))
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(vehicle.nickname.isEmpty ? "Автомобиль" : vehicle.nickname)
                                                .font(.headline).foregroundStyle(.white)
                                            Text(vehicle.vin)
                                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                                .foregroundStyle(Theme.text2).lineLimit(1)
                                            Text("Нажмите, чтобы открыть карточку")
                                                .font(.caption2).foregroundStyle(Theme.accent)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").foregroundStyle(Theme.text2)
                                    }
                                    .card()
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        delete(vehicle)
                                    } label: { Label("Удалить из гаража", systemImage: "trash") }
                                }
                            }
                        }
                        Text("Данные гаража хранятся локально на устройстве. Добавление автомобиля не подключает его к OBD-адаптеру.")
                            .font(.caption2).foregroundStyle(Theme.text2)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { vehicles = decodedVehicles }
            .sheet(isPresented: $showingAdd) {
                AddGarageVehicleView { vin, nickname in
                    let cleanVIN = vin.uppercased()
                    guard !vehicles.contains(where: { $0.vin == cleanVIN }) else { return }
                    vehicles.append(GarageVehicle(vin: cleanVIN, nickname: nickname))
                    persist()
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedVehicle) { vehicle in
                NavigationStack {
                    ZStack {
                        AppBackground()
                        ScrollView {
                            VStack(spacing: 16) {
                                VehicleShowcase(vin: vehicle.vin)
                                    .padding(.top, 16)
                                Button(role: .destructive) {
                                    delete(vehicle)
                                    selectedVehicle = nil
                                } label: {
                                    Label("Удалить автомобиль", systemImage: "trash")
                                        .frame(maxWidth: .infinity).padding()
                                        .background(Theme.bad.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                                }
                                .foregroundStyle(Theme.bad)
                            }
                            .padding(.horizontal, 18)
                        }
                    }
                    .navigationTitle(vehicle.nickname.isEmpty ? "Автомобиль" : vehicle.nickname)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Готово") { selectedVehicle = nil }
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(vehicles),
              let string = String(data: data, encoding: .utf8) else { return }
        savedVehicles = string
    }

    private func delete(_ vehicle: GarageVehicle) {
        vehicles.removeAll { $0.id == vehicle.id }
        persist()
    }
}

struct AddGarageVehicleView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var vin = ""
    @State private var nickname = ""
    let onSave: (String, String) -> Void

    private var cleanVIN: String { vin.uppercased().filter { $0.isLetter || $0.isNumber } }
    private var validVIN: Bool {
        cleanVIN.count == 17 && !cleanVIN.contains("I") && !cleanVIN.contains("O") && !cleanVIN.contains("Q")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                VStack(alignment: .leading, spacing: 16) {
                    Text("Добавить автомобиль")
                        .font(.title2.bold()).foregroundStyle(.white)
                    Text("Введите 17-значный VIN. После сохранения приложение попробует определить марку, модель и год выпуска.")
                        .font(.subheadline).foregroundStyle(Theme.text2)
                    TextField("VIN (17 символов)", text: $vin)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                        .padding(15)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke))
                    TextField("Название (например, Mustang)", text: $nickname)
                        .padding(15)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke))
                    Button {
                        onSave(cleanVIN, nickname.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    } label: {
                        Text("Сохранить автомобиль")
                    }
                    .buttonStyle(GlowButtonStyle())
                    .disabled(!validVIN)
                    .opacity(validVIN ? 1 : 0.45)
                    Spacer(minLength: 0)
                }
                .padding(22)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Отмена") { dismiss() }.foregroundStyle(Theme.accent)
                }
            }
        }
    }
}
