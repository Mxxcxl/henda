import Foundation

/// Eine Messung der Standard-Bluetooth-Charakteristik „Heart Rate Measurement“
/// (UUID 0x2A37, Heart Rate Service 0x180D).
///
/// Aufbau laut Bluetooth-Spezifikation:
/// - Byte 0 = Flags. Bit 0: Puls als UInt16 (sonst UInt8). Bit 1–2: Hautkontakt
///   (Bit 2 = unterstützt, Bit 1 = erkannt). Bit 3: Energie-Feld (UInt16, kJ).
///   Bit 4: ein oder mehrere RR-Intervalle (UInt16, Einheit 1/1024 s).
/// - Alle Mehrbyte-Werte sind Little-Endian.
///
/// Der Fitbit Air sendet laut Community-Messung immer Flags `0x01`, also nur den
/// Puls (1 Hz) ohne RR-Intervalle. Brustgurte (z. B. Polar H10) senden RR-Werte –
/// dann ist Live-HRV möglich.
public struct HeartRateMeasurement: Sendable, Equatable {
    public var bpm: Int
    /// nil = Gerät meldet keinen Hautkontakt-Status.
    public var sensorContact: Bool?
    public var energyExpendedKJ: Int?
    /// RR-Intervalle in Millisekunden (roh, ungefiltert).
    public var rrIntervalsMs: [Double]

    public init(bpm: Int, sensorContact: Bool? = nil, energyExpendedKJ: Int? = nil, rrIntervalsMs: [Double] = []) {
        self.bpm = bpm
        self.sensorContact = sensorContact
        self.energyExpendedKJ = energyExpendedKJ
        self.rrIntervalsMs = rrIntervalsMs
    }

    /// Parst die Rohbytes; nil bei abgeschnittenen oder leeren Daten.
    public static func parse(_ bytes: [UInt8]) -> HeartRateMeasurement? {
        guard let flags = bytes.first else { return nil }
        var index = 1

        func readUInt16() -> Int? {
            guard index + 1 < bytes.count else { return nil }
            let value = Int(bytes[index]) | (Int(bytes[index + 1]) << 8)
            index += 2
            return value
        }

        let bpm: Int
        if flags & 0x01 != 0 {
            guard let value = readUInt16() else { return nil }
            bpm = value
        } else {
            guard index < bytes.count else { return nil }
            bpm = Int(bytes[index])
            index += 1
        }

        var contact: Bool?
        if flags & 0x04 != 0 {
            contact = flags & 0x02 != 0
        }

        var energy: Int?
        if flags & 0x08 != 0 {
            guard let value = readUInt16() else { return nil }
            energy = value
        }

        var rr: [Double] = []
        if flags & 0x10 != 0 {
            while index + 1 < bytes.count {
                guard let raw = readUInt16() else { break }
                rr.append(Double(raw) * 1000.0 / 1024.0)
            }
        }

        return HeartRateMeasurement(bpm: bpm, sensorContact: contact, energyExpendedKJ: energy, rrIntervalsMs: rr)
    }

    public static func parse(_ data: Data) -> HeartRateMeasurement? {
        parse([UInt8](data))
    }

    /// Plausibler Messwert (0 bpm senden manche Geräte ohne Hautkontakt).
    public var isPlausible: Bool {
        bpm >= 25 && bpm <= 240 && sensorContact != false
    }
}
