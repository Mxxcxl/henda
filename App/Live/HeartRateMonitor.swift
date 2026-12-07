import Foundation
import CoreBluetooth
import Observation

/// Standard-UUIDs (Bluetooth SIG): Heart Rate Service / Heart Rate Measurement.
private let heartRateServiceUUID = CBUUID(string: "180D")
private let heartRateMeasurementUUID = CBUUID(string: "2A37")

/// Verbindet sich per Bluetooth LE mit einem Gerät, das den Standard-
/// „Heart Rate Service“ (0x180D) anbietet – Fitbit Air mit eingeschaltetem
/// „Herzfrequenz teilen“, Brustgurte, viele Uhren im Broadcast-Modus.
///
/// Nur lesend: abonniert ausschließlich die Standard-Charakteristik 0x2A37.
/// Keine proprietären Fitbit-Dienste, kein Schreiben aufs Gerät.
@MainActor
@Observable
final class HeartRateMonitor: NSObject {
    enum State: Equatable {
        case off
        case unauthorized
        case unsupported
        case idle
        case scanning
        case connecting(String)
        case connected(String)
        case reconnecting(String)
    }

    struct Device: Identifiable, Equatable {
        let id: UUID
        var name: String
        var rssi: Int
        var lastSeen: Date
    }

    private static let restoreID = "de.vitalcockpit.app.central"
    private static let savedDeviceKey = "live.savedDeviceUUID"
    private static let savedDeviceNameKey = "live.savedDeviceName"

    private(set) var state: State = .idle
    private(set) var discovered: [Device] = []
    private(set) var lastMeasurement: HeartRateMeasurement?
    private(set) var lastMeasurementAt: Date?
    /// true, sobald ein Paket mit RR-Intervallen kam (dann ist Live-HRV möglich).
    private(set) var deviceSendsRR = false
    private(set) var savedDeviceName: String?

    /// Wird bei jeder gültigen Messung aufgerufen (Hauptthread).
    @ObservationIgnored var onMeasurement: (@MainActor (HeartRateMeasurement, Date) -> Void)?

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripheral: CBPeripheral?
    @ObservationIgnored private var wantsConnection = false
    /// Scan angefordert, bevor Bluetooth bereit war.
    @ObservationIgnored private var wantsScan = false
    @ObservationIgnored private var reconnectAttempt = 0

    override init() {
        super.init()
        savedDeviceName = UserDefaults.standard.string(forKey: Self.savedDeviceNameKey)
    }

    var hasSavedDevice: Bool {
        UserDefaults.standard.string(forKey: Self.savedDeviceKey) != nil
    }

    var isConnected: Bool {
        if case .connected = state { return true }
        return false
    }

    var connectedName: String? {
        switch state {
        case .connected(let name), .connecting(let name), .reconnecting(let name): return name
        default: return nil
        }
    }

    /// Erzeugt den Bluetooth-Manager (löst beim ersten Mal die iOS-Abfrage aus)
    /// und verbindet sich mit dem gespeicherten Gerät, falls vorhanden.
    func activate(autoConnect: Bool) {
        wantsConnection = autoConnect && hasSavedDevice
        if central == nil {
            central = CBCentralManager(
                delegate: self,
                queue: .main,
                options: [CBCentralManagerOptionRestoreIdentifierKey: Self.restoreID]
            )
        } else if wantsConnection {
            connectSaved()
        }
    }

    func startScan() {
        wantsScan = true
        guard let central else {
            activate(autoConnect: true)
            return
        }
        guard central.state == .poweredOn else { return }
        discovered = discovered.filter { Date().timeIntervalSince($0.lastSeen) < 30 }
        central.scanForPeripherals(withServices: [heartRateServiceUUID], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        // Bereits verbundene Geräte (z. B. von einer anderen App) tauchen im Scan nicht auf.
        for p in central.retrieveConnectedPeripherals(withServices: [heartRateServiceUUID]) {
            upsertDiscovered(p, rssi: -50)
        }
        if case .connected = state { return }
        state = .scanning
    }

    func stopScan() {
        wantsScan = false
        central?.stopScan()
        if state == .scanning { state = .idle }
    }

    func connect(_ device: Device) {
        guard let central else { return }
        guard let p = central.retrievePeripherals(withIdentifiers: [device.id]).first else { return }
        wantsScan = false
        central.stopScan()
        UserDefaults.standard.set(device.id.uuidString, forKey: Self.savedDeviceKey)
        UserDefaults.standard.set(device.name, forKey: Self.savedDeviceNameKey)
        savedDeviceName = device.name
        wantsConnection = true
        reconnectAttempt = 0
        connectPeripheral(p, name: device.name)
    }

    /// Trennt die Verbindung. `forget` löscht das gespeicherte Gerät.
    func disconnect(forget: Bool) {
        wantsConnection = false
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        if forget {
            UserDefaults.standard.removeObject(forKey: Self.savedDeviceKey)
            UserDefaults.standard.removeObject(forKey: Self.savedDeviceNameKey)
            savedDeviceName = nil
        }
        state = .idle
    }

    // MARK: - Intern

    private func connectSaved() {
        guard let central, central.state == .poweredOn,
              let idString = UserDefaults.standard.string(forKey: Self.savedDeviceKey),
              let id = UUID(uuidString: idString) else { return }
        if let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            connectPeripheral(p, name: p.name ?? savedDeviceName ?? "Sensor")
        } else if let p = central.retrieveConnectedPeripherals(withServices: [heartRateServiceUUID]).first(where: { $0.identifier == id }) {
            connectPeripheral(p, name: p.name ?? savedDeviceName ?? "Sensor")
        }
    }

    private func connectPeripheral(_ p: CBPeripheral, name: String) {
        peripheral = p
        p.delegate = self
        state = reconnectAttempt > 0 ? .reconnecting(name) : .connecting(name)
        // Ohne Timeout: iOS verbindet automatisch, sobald das Gerät wieder in
        // Reichweite ist – auch im Hintergrund.
        central?.connect(p, options: [CBConnectPeripheralOptionNotifyOnDisconnectionKey: false])
    }

    private func upsertDiscovered(_ p: CBPeripheral, rssi: Int, advertisedName: String? = nil) {
        let name = advertisedName ?? p.name ?? "Herzfrequenz-Sensor"
        if let index = discovered.firstIndex(where: { $0.id == p.identifier }) {
            discovered[index].rssi = rssi
            discovered[index].name = name
            discovered[index].lastSeen = Date()
        } else {
            discovered.append(Device(id: p.identifier, name: name, rssi: rssi, lastSeen: Date()))
            discovered.sort { $0.rssi > $1.rssi }
        }
    }

    private func handleStateUpdate(_ managerState: CBManagerState) {
        switch managerState {
        case .poweredOn:
            if case .connected = state { return }
            state = .idle
            if wantsConnection { connectSaved() }
            if wantsScan { startScan() }
        case .poweredOff:
            state = .off
        case .unauthorized:
            state = .unauthorized
        case .unsupported:
            state = .unsupported
        default:
            state = .idle
        }
    }

    private func handleConnected(_ p: CBPeripheral) {
        reconnectAttempt = 0
        let name = p.name ?? savedDeviceName ?? "Sensor"
        state = .connected(name)
        p.delegate = self
        p.discoverServices([heartRateServiceUUID])
    }

    private func handleDisconnected(_ p: CBPeripheral) {
        let name = p.name ?? savedDeviceName ?? "Sensor"
        guard wantsConnection else {
            state = .idle
            return
        }
        reconnectAttempt += 1
        connectPeripheral(p, name: name)
    }

    private func handleValue(_ data: Data) {
        guard let m = HeartRateMeasurement.parse(data) else { return }
        guard m.isPlausible else { return }
        let now = Date()
        lastMeasurement = m
        lastMeasurementAt = now
        if !m.rrIntervalsMs.isEmpty { deviceSendsRR = true }
        onMeasurement?(m, now)
    }
}

// MARK: - CoreBluetooth-Delegates (laufen auf der Main-Queue)

extension HeartRateMonitor: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let s = central.state
        MainActor.assumeIsolated { self.handleStateUpdate(s) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral]) ?? []
        MainActor.assumeIsolated {
            if let p = restored.first {
                self.peripheral = p
                p.delegate = self
                self.wantsConnection = true
                if p.state == .connected {
                    self.handleConnected(p)
                }
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let rssi = RSSI.intValue
        MainActor.assumeIsolated {
            self.upsertDiscovered(peripheral, rssi: rssi, advertisedName: name)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated { self.handleConnected(peripheral) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated { self.handleDisconnected(peripheral) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated { self.handleDisconnected(peripheral) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == heartRateServiceUUID }) else { return }
        peripheral.discoverCharacteristics([heartRateMeasurementUUID], for: service)
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristic = service.characteristics?.first(where: { $0.uuid == heartRateMeasurementUUID }) else { return }
        peripheral.setNotifyValue(true, for: characteristic)
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, characteristic.uuid == heartRateMeasurementUUID,
              let data = characteristic.value else { return }
        MainActor.assumeIsolated { self.handleValue(data) }
    }
}
