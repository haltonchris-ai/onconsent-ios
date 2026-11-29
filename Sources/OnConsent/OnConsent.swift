import Foundation

public enum Environment {
    /// Sandbox customers and keys (ik_test_…). Nothing real can happen.
    case sandbox
    case production
}

/// Entry point. Make one per signed-in customer and keep it for the life of the screen or app session.
///
///     let oc = OnConsent(tokenProvider: { try await myBackend.fetchOnConsentToken() })
///     try await oc.registerDevice(name: "Alex's iPhone")
///     let waiting = try await oc.pendingApprovals()
///     try await oc.approve(waiting[0])
public final class OnConsent {
    public static let defaultBaseURL = URL(string: "https://onconsent.com")!

    private let baseURL: URL
    private let tokenProvider: () async throws -> String
    private let session: URLSession
    public let keys: DeviceKeyStore
    private let now: () -> Date

    /// - Parameter tokenProvider: returns the customer's OnConsent token. Your server gets it from `POST /issuer/v1/customers`
    ///   and hands it to the app. Called again automatically if the server says the token expired.
    public init(tokenProvider: @escaping () async throws -> String,
                baseURL: URL = OnConsent.defaultBaseURL,
                keys: DeviceKeyStore = DeviceKeyStore(),
                session: URLSession = .shared,
                now: @escaping () -> Date = Date.init) {
        self.tokenProvider = tokenProvider; self.baseURL = baseURL; self.keys = keys; self.session = session; self.now = now
    }

    // MARK: Device

    /// Whether this phone already has an approval key registered.
    public var isRegistered: Bool { keys.deviceId != nil && keys.publicKeyBase64 != nil }

    /// Creates the approval key on this phone and registers it. Safe to call again: does nothing if already registered.
    /// A customer's first phone registers freely. Adding a second phone needs the first to approve it (see docs).
    @discardableResult
    public func registerDevice(name: String) async throws -> Device {
        if let id = keys.deviceId, let pub = keys.publicKeyBase64 { return Device(id: id, name: name, publicKey: pub) }
        let pub = try keys.createKey()
        let res: DeviceCreated = try await call("POST", "/api/devices", body: ["name": name, "publicKey": pub])
        keys.saveDeviceId(res.id)
        return Device(id: res.id, name: res.name, publicKey: res.publicKey)
    }

    // MARK: Approvals

    public func pendingApprovals() async throws -> [Approval] { try await approvals(status: [.pending]) }

    public func approvals(status: [ApprovalStatus]? = nil) async throws -> [Approval] {
        var path = "/api/approvals"
        if let status = status { path += "?status=" + status.map { $0.rawValue }.joined(separator: ",") }
        let list: ApprovalList = try await call("GET", path)
        return list.approvals
    }

    public func approval(id: String) async throws -> Approval { try await call("GET", "/api/approvals/" + id) }

    /// Asks the customer to confirm with Face ID / passcode, signs the decision on the phone and sends it.
    /// - Parameters:
    ///   - mode: `.once` allows this request only.
    ///   - validFor: how long the signed approval can be used. The server caps this.
    public func approve(_ approval: Approval, mode: ApprovalMode = .once, validFor: TimeInterval = 300,
                        prompt: String = "Approve this request") async throws -> Approval {
        guard let deviceId = keys.deviceId else { throw OnConsentError.noDeviceKey }
        let expiry = Int64(now().timeIntervalSince1970 * 1000) + Int64(validFor * 1000)
        let message = Signing.approvalMessage(requestId: approval.id, tool: approval.tool, argsHash: approval.argsHash,
                                              amount: approval.amount, expiry: expiry, mode: mode)
        let signature: String
        do { signature = try keys.sign(message, prompt: prompt) } catch let e as OnConsentError { throw e } catch { throw OnConsentError.userCancelled }
        return try await call("POST", "/api/approvals/" + approval.id + "/approve",
                              body: ["deviceId": deviceId, "mode": mode.rawValue, "expiry": expiry, "signature": signature])
    }

    public func deny(_ approval: Approval) async throws -> Approval { try await call("POST", "/api/approvals/" + approval.id + "/deny", body: [:]) }

    // MARK: Agents

    /// Makes an address and secret the customer pastes into their AI assistant. Shown once: display it, then discard it.
    public func connectAgent(name: String, validFor: TimeInterval = 30 * 86400) async throws -> AgentConnection {
        try await call("POST", "/api/agents", body: ["name": name, "expiresInSec": Int(validFor)])
    }
    public func agents() async throws -> [Agent] { let l: AgentList = try await call("GET", "/api/agents"); return l.agents }
    /// Cuts off one agent immediately.
    public func revokeAgent(_ id: String) async throws { let _: Empty = try await call("DELETE", "/api/agents/" + id) }

    // MARK: Safety controls

    /// Stops every agent for this customer immediately.
    public func pauseAllAgents(_ paused: Bool = true) async throws { let _: Empty = try await call("PUT", "/api/pause", body: ["paused": paused]) }

    // MARK: Networking

    private struct Empty: Decodable {}
    private struct DeviceCreated: Decodable { let id: String; let name: String; let publicKey: String }
    private struct ErrorBody: Decodable { let error: String?; let message: String? }

    private func call<T: Decodable>(_ method: String, _ path: String, body: [String: Any]? = nil, retried: Bool = false) async throws -> T {
        let token: String
        do { token = try await tokenProvider() } catch { throw OnConsentError.tokenUnavailable(error.localizedDescription) }
        guard let url = URL(string: path, relativeTo: baseURL) else { throw OnConsentError.network("bad address") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.setValue("onconsent-sdk-ios/0.1.0", forHTTPHeaderField: "x-onconsent-sdk")
        if let body = body { req.httpBody = try JSONSerialization.data(withJSONObject: body); req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let data: Data, resp: URLResponse
        do { (data, resp) = try await session.data(for: req) } catch { throw OnConsentError.network(error.localizedDescription) }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) {
            if T.self == Empty.self { return Empty() as! T }
            return try JSONDecoder().decode(T.self, from: data)
        }
        let parsed = try? JSONDecoder().decode(ErrorBody.self, from: data)
        throw OnConsentError.api(status: status, code: parsed?.error ?? "error", message: parsed?.message ?? "Request failed (\(status)).")
    }
}
