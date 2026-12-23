import Foundation

/// Settings shared by the app, its widgets and Live Activity (App Group).
enum Shared {
    static let group = "group.ph.hackathon.bantaylola"
    static let defaults = UserDefaults(suiteName: group) ?? .standard

    static let liveServer = "https://bantay-pamilya.vercel.app"
    /// The deployed web app. Set http://localhost:3000 in Settings to use a local `npm run dev`.
    static var server: String {
        get { defaults.string(forKey: "server") ?? liveServer }
        set { defaults.set(newValue, forKey: "server") }
    }
    /// Which demo family on the server. "main" is shared with the watch and with /?family=main on the web.
    static var familyKey: String {
        get { defaults.string(forKey: "familyKey") ?? "main" }
        set { defaults.set(newValue, forKey: "familyKey") }
    }
    /// "Viewing as" (demo login). A real app takes this from a signed-in session.
    static var viewer: String {
        get { defaults.string(forKey: "viewer") ?? "ana" }
        set { defaults.set(newValue, forKey: "viewer") }
    }
    static var viewerShort: String {
        get { defaults.string(forKey: "viewerShort") ?? "Ana" }
        set { defaults.set(newValue, forKey: "viewerShort") }
    }
}

struct APIError: LocalizedError {
    var message: String
    var errorDescription: String? { message }
}

/// Thin client for the web app's API (web/app/api). Privacy filtering happens on the server.
enum API {
    static func url(_ path: String) -> URL { URL(string: Shared.server.trimmingCharacters(in: .init(charactersIn: "/")) + path)! }

    static func family(viewer: String = Shared.viewer) async throws -> FamilyResponse {
        var c = URLComponents(url: url("/api/family"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "viewer", value: viewer)]
        var req = URLRequest(url: c.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        req.httpMethod = "GET"
        let data = try await send(req)
        return try JSONDecoder.api.decode(FamilyResponse.self, from: data)
    }

    @discardableResult
    static func json(_ path: String, _ body: [String: Any], method: String = "POST") async throws -> Data {
        var req = URLRequest(url: url(path), timeoutInterval: 10)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(req)
    }

    static func event(member: String, type: String, detail: String = "", by: String = Shared.viewerShort, source: String = "phone") async throws {
        try await json("/api/events", ["member": member, "type": type, "detail": detail, "by": by, "byId": Shared.viewer, "source": source])
    }

    /// Order = who is asked first. The server lets others only add or remove themselves.
    static func setHelpers(member: String, _ helpers: [String]) async throws {
        try await json("/api/helpers", ["member": member, "viewer": Shared.viewer, "helpers": helpers], method: "PATCH")
    }

    static func task(_ id: String?, delta: Int? = nil, off: Bool? = nil) async throws {
        var b: [String: Any] = ["member": Shared.viewer, "viewer": Shared.viewer]
        if let id { b["task"] = id }
        if let delta { b["delta"] = delta }
        if let off { b["off"] = off }
        try await json("/api/tasks", b)
    }

    static func simulateMiss(member: String) async throws { try await json("/api/demo", ["member": member]) }

    static func setSharing(member: String, _ patch: [String: Bool]) async throws {
        // Only the member themselves may change sharing; the server checks viewer == member.
        try await json("/api/sharing", ["member": member, "viewer": Shared.viewer, "sharing": patch], method: "PATCH")
    }

    static func addMeds(member: String, meds: [[String: Any]]) async throws -> Data {
        try await json("/api/meds", ["member": member, "meds": meds, "by": Shared.viewerShort])
    }

    static func removeMed(member: String, id: String) async throws {
        var c = URLComponents(url: url("/api/meds"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "member", value: member), URLQueryItem(name: "id", value: id)]
        var req = URLRequest(url: c.url!); req.httpMethod = "DELETE"
        _ = try await send(req)
    }

    static func join(name: String, relation: String, avatar: String, code: String) async throws {
        try await json("/api/family", ["name": name, "relation": relation, "avatar": avatar, "code": code])
    }

    static func resetDemo() async throws {
        var req = URLRequest(url: url("/api/family")); req.httpMethod = "DELETE"
        _ = try await send(req)
    }

    static func uploadVitals(member: String, _ body: [String: Any]) async throws {
        var b = body; b["member"] = member
        try await json("/api/vitals", b)
    }

    /// Sends a JPEG to the AI reader. The answer is always reviewed by a person before saving.
    static func readPrescription(jpeg: Data) async throws -> RxRead {
        let boundary = "bantay-\(UUID().uuidString)"
        var body = Data()
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"rx.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(jpeg)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        var req = URLRequest(url: url("/api/prescription"), timeoutInterval: 90)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        return try JSONDecoder.api.decode(RxRead.self, from: try await send(req))
    }

    private static func send(_ req: URLRequest) async throws -> Data {
        var req = req
        req.setValue(Shared.familyKey, forHTTPHeaderField: "x-bantay-family")
        let (data, res): (Data, URLResponse)
        do { (data, res) = try await URLSession.shared.data(for: req) }
        catch { throw APIError(message: "Can't reach the Bantay server at \(Shared.server). Check your internet, or the server address in Settings.") }
        if let http = res as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw APIError(message: msg ?? "Server error \(http.statusCode).")
        }
        return data
    }
}
