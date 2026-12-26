import Foundation
import CryptoKit
import CommonCrypto

/// Ausschließlich ausgehende Health-Daten. Separate Datei; Web-Sicherungen werden niemals überschrieben.
public final class DriveHealthBridge: @unchecked Sendable {
    public static let scope = "https://www.googleapis.com/auth/drive.appdata"
    public struct Key: Codable, Sendable { public var salt: String; public var iterations: Int; public var raw: Data }
    public enum BridgeError: LocalizedError {
        case message(String)
        public var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
    }
    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }
    private func request(_ url: String, token: String, method: String = "GET", body: Data? = nil, type: String = "application/json") async throws -> Data {
        var req = URLRequest(url: URL(string: url)!); req.httpMethod = method; req.httpBody = body
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if body != nil { req.setValue(type, forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await session.data(for: req)
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            throw BridgeError.message("Google-Drive-Abgleich fehlgeschlagen. Verbindung und Drive-Berechtigung prüfen; es wurden keine Web-Daten ersetzt.")
        }
        return data
    }
    private func files(token: String) async throws -> [[String: Any]] {
        var items: [[String:Any]] = [], page: String?
        repeat {
            var url = "https://www.googleapis.com/drive/v3/files?spaces=appDataFolder&pageSize=100&fields=nextPageToken,files(id,name,modifiedTime)&orderBy=name"
            if let page { url += "&pageToken=" + (page.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") }
            let object = try JSONSerialization.jsonObject(with: await request(url, token: token)) as? [String:Any]
            items += object?["files"] as? [[String:Any]] ?? []; page = object?["nextPageToken"] as? String
        } while page != nil
        return items
    }
    public static func derive(password: String, salt: String, iterations: Int = 310000) throws -> Key {
        guard password.count >= 10, (300000...2000000).contains(iterations), let saltData = Data(base64Encoded: salt), saltData.count >= 16 else { throw BridgeError.message("Sync-Passwort: mindestens 10 Zeichen; gültige Verschlüsselung nötig.") }
        let bytes = Array(password.precomposedStringWithCanonicalMapping.utf8), saltBytes = Array(saltData)
        var output = [UInt8](repeating: 0, count: 32)
        let status = bytes.withUnsafeBytes { pass in saltBytes.withUnsafeBytes { saltBuffer in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pass.baseAddress?.assumingMemoryBound(to: Int8.self), bytes.count, saltBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self), saltBytes.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations), &output, output.count)
        } }
        guard status == kCCSuccess else { throw BridgeError.message("Sync-Schlüssel konnte nicht erstellt werden.") }
        return Key(salt: salt, iterations: iterations, raw: Data(output))
    }
    public static func open(_ env: [String:Any], key: Key) throws -> [String:Any] {
        guard env["format"] as? String == "henda-sync", (env["version"] as? Int) == 1 else { throw BridgeError.message("Unbekannte Sync-Datei – bitte Henda aktualisieren.") }
        if env["encrypted"] as? Bool != true { return env["data"] as? [String:Any] ?? [:] }
        guard let kdf = env["kdf"] as? [String:Any], kdf["salt"] as? String == key.salt, kdf["iterations"] as? Int == key.iterations,
              let cipher = env["cipher"] as? [String:Any], let iv = Data(base64Encoded: cipher["iv"] as? String ?? ""),
              let ct = Data(base64Encoded: env["ciphertext"] as? String ?? ""), ct.count >= 16 else { throw BridgeError.message("Sync-Passwort erneut eingeben: Web-Schlüssel geändert oder Datei beschädigt.") }
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: ct.dropLast(16), tag: ct.suffix(16))
        return try JSONSerialization.jsonObject(with: AES.GCM.open(box, using: SymmetricKey(data:key.raw))) as? [String:Any] ?? [:]
    }
    public static func envelope(_ doc: [String:Any], key: Key, device: String) throws -> Data {
        let sealed = try AES.GCM.seal(JSONSerialization.data(withJSONObject: doc, options: [.sortedKeys, .withoutEscapingSlashes]), using: SymmetricKey(data: key.raw))
        return try JSONSerialization.data(withJSONObject: ["format":"henda-sync", "version":1, "updatedAt":ISO8601DateFormatter().string(from:Date()), "device":device, "encrypted":true,
            "kdf":["name":"PBKDF2","hash":"SHA-256","salt":key.salt,"iterations":key.iterations],
            "cipher":["name":"AES-GCM","iv":Data(sealed.nonce).base64EncodedString()],
            "ciphertext":(sealed.ciphertext + sealed.tag).base64EncodedString()])
    }
    /// Vorhandene Web-Verschlüsselung verwenden; ein falsches Passwort blockiert jeden Upload.
    public func prepareKey(token: String, password: String, ownName: String) async throws -> Key {
        let all = try await files(token: token)
        let file = all.first { $0["name"] as? String == "henda-sync.json" } ?? all.first { $0["name"] as? String == ownName } ?? all.first { ($0["name"] as? String)?.hasPrefix("henda-apple-health-") == true }
        var env: [String:Any] = [:]
        if let id = file?["id"] as? String { env = try JSONSerialization.jsonObject(with: await request("https://www.googleapis.com/drive/v3/files/\(id)?alt=media", token:token)) as? [String:Any] ?? [:] }
        let kdf = env["kdf"] as? [String:Any]
        let salt = kdf?["salt"] as? String ?? Data((0..<16).map { _ in UInt8.random(in:0...255) }).base64EncodedString()
        let key = try Self.derive(password:password,salt:salt,iterations:kdf?["iterations"] as? Int ?? 310000)
        if env["encrypted"] as? Bool == true { _ = try Self.open(env,key:key) }
        return key
    }
    private func uploadLarge(_ data: Data, token: String, name: String, id: String?) async throws {
        let address = id.map { "https://www.googleapis.com/upload/drive/v3/files/\($0)?uploadType=resumable" } ?? "https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable"
        var start = URLRequest(url:URL(string:address)!);start.httpMethod = id == nil ? "POST" : "PATCH"
        start.setValue("Bearer \(token)",forHTTPHeaderField:"Authorization");start.setValue("application/json",forHTTPHeaderField:"Content-Type")
        start.setValue("application/json",forHTTPHeaderField:"X-Upload-Content-Type");start.setValue(String(data.count),forHTTPHeaderField:"X-Upload-Content-Length")
        start.httpBody = try JSONSerialization.data(withJSONObject:id == nil ? ["name":name,"parents":["appDataFolder"],"mimeType":"application/json"] : [:])
        let (_,response) = try await session.data(for:start)
        guard let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode),let location=http.value(forHTTPHeaderField:"Location"),let url=URL(string:location),url.scheme=="https",url.host?.hasSuffix("googleapis.com")==true else { throw BridgeError.message("Große Health-Datei konnte nicht zum Upload vorbereitet werden.") }
        var put=URLRequest(url:url);put.httpMethod="PUT";put.httpBody=data;put.setValue("Bearer \(token)",forHTTPHeaderField:"Authorization");put.setValue("application/json",forHTTPHeaderField:"Content-Type")
        let (_,finished)=try await session.data(for:put)
        guard let status=(finished as? HTTPURLResponse)?.statusCode,(200..<300).contains(status) else { throw BridgeError.message("Health-Datei nicht vollständig übertragen; bitte erneut synchronisieren.") }
    }
    public func upload(token: String, key: Key, device: String, bundles: [ProfileBundle], metrics: [String: [String: [String: Double]]] = [:], ownerID: String? = nil) async throws {
        let all = try await files(token:token)
        // Nicht mit einem alten Schlüssel weiter veröffentlichen, wenn der Web-Schlüssel geändert wurde.
        if let main = all.first(where: { $0["name"] as? String == "henda-sync.json" }), let id = main["id"] as? String {
            let env = try JSONSerialization.jsonObject(with: await request("https://www.googleapis.com/drive/v3/files/\(id)?alt=media",token:token)) as? [String:Any] ?? [:]
            _ = try Self.open(env,key:key)
        }
        let now = Int64(Date().timeIntervalSince1970*1000), name = "henda-apple-health-\(device).json"
        var records: [String:Any] = [:]
        for bundle in bundles { var object = try JSONSerialization.jsonObject(with:bundle.encoded()) as! [String:Any]; if let values=metrics[bundle.profile.id] { object["webMetrics"]=values }; records[bundle.profile.id] = ["v":["bundle":object,"isDeviceProfile":bundle.profile.id == ownerID],"t":["bundle":now,"isDeviceProfile":now]] }
        let data = try Self.envelope(["schema":1,"collections":["apple.health":records]],key:key,device:device)
        if data.count > 4*1024*1024 { try await uploadLarge(data,token:token,name:name,id:all.first(where: { $0["name"] as? String == name })?["id"] as? String);return }
        if let file = all.first(where: { $0["name"] as? String == name }), let id = file["id"] as? String {
            _ = try await request("https://www.googleapis.com/upload/drive/v3/files/\(id)?uploadType=media",token:token,method:"PATCH",body:data)
        } else {
            let boundary = "henda-"+UUID().uuidString
            let meta = try JSONSerialization.data(withJSONObject:["name":name,"parents":["appDataFolder"],"mimeType":"application/json"])
            var body = Data("--\(boundary)\r\nContent-Type: application/json\r\n\r\n".utf8);body.append(meta)
            body.append(Data("\r\n--\(boundary)\r\nContent-Type: application/json\r\n\r\n".utf8));body.append(data);body.append(Data("\r\n--\(boundary)--\r\n".utf8))
            _ = try await request("https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart",token:token,method:"POST",body:body,type:"multipart/related; boundary=\(boundary)")
        }
    }
}
