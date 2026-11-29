import Foundation

public enum OnConsentError: Error, LocalizedError, Equatable {
    /// The server refused the call. `code` is stable and safe to switch on (for example "not_pending", "invalid_signature").
    case api(status: Int, code: String, message: String)
    case network(String)
    /// No approval key on this phone yet. Call `registerDevice` first.
    case noDeviceKey
    case userCancelled
    case tokenUnavailable(String)

    public var errorDescription: String? {
        switch self {
        case let .api(_, _, message): return message
        case let .network(m): return m
        case .noDeviceKey: return "This phone has no approval key yet."
        case .userCancelled: return "Cancelled."
        case let .tokenUnavailable(m): return m
        }
    }
}
