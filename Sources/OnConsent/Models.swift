import Foundation
#if canImport(CoreImage) && canImport(UIKit)
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
#endif

public enum ApprovalMode: String, Codable { case once, always }

public enum ApprovalStatus: String, Codable {
    case pending, approved, denied, expired, failed
    case other
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ApprovalStatus(rawValue: raw) ?? .other
    }
}

/// One thing an agent wants to do that needs the customer's decision.
public struct Approval: Codable, Identifiable, Equatable {
    public let id: String
    public let agentId: String?
    public let tool: String
    public let argsHash: String
    /// Decimal string such as "482.00", or nil when the action has no amount.
    public let amount: String?
    public let status: ApprovalStatus
    public let createdAt: Int64
    public let expiresAt: Int64
    public var isPending: Bool { status == .pending }
}

public struct Device: Codable, Identifiable, Equatable {
    public let id: String
    public let name: String
    public let publicKey: String
}

struct ApprovalList: Codable { let approvals: [Approval] }
struct DeviceList: Codable { let devices: [DeviceInfo] }
struct DeviceInfo: Codable { let id: String; let name: String; let publicKey: String; let revokedAt: Int64? }

/// Shown once, right after `connectAgent`. The customer pastes `urlWithToken` (or `url` plus `token`) into their AI assistant.
public struct AgentConnection: Codable, Equatable {
    public let agentId: String
    /// Secret. Treat it like a password: show it once, never log it.
    public let token: String
    public let expiresAt: Int64
    public let url: String
    public let urlWithToken: String
    enum CodingKeys: String, CodingKey { case agentId, token, expiresAt, url = "mcpUrl", urlWithToken = "mcpUrlWithToken" }
}

public struct Agent: Codable, Identifiable, Equatable {
    public let id: String
    public let name: String
    public let createdAt: Int64
    public let active: Bool
}
struct AgentList: Codable { let agents: [Agent] }

#if canImport(CoreImage) && canImport(UIKit)
public extension AgentConnection {
    /// A QR code of the address, for customers who set up their assistant on another screen. Contains the secret: show it once.
    func qrImage(size: CGFloat = 240) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(urlWithToken.utf8)
        guard let out = f.outputImage else { return nil }
        let scale = size / out.extent.width
        let scaled = out.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return UIImage(ciImage: scaled)
    }
}
#endif
