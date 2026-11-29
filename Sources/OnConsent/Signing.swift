import Foundation

/// The exact bytes the phone signs. Must match the server: a fixed prefix, then JSON with keys in this order.
/// Shared test vectors keep every SDK identical to the server.
enum Signing {
    static func approvalMessage(requestId: String, tool: String, argsHash: String, amount: String?, expiry: Int64, mode: ApprovalMode) -> Data {
        let body = "{" + [
            "\"requestId\":" + jsonString(requestId),
            "\"tool\":" + jsonString(tool),
            "\"argsHash\":" + jsonString(argsHash),
            "\"amount\":" + (amount.map(jsonString) ?? "null"),
            "\"expiry\":" + String(expiry),
            "\"mode\":" + jsonString(mode.rawValue),
        ].joined(separator: ",") + "}"
        return Data(("onconsent/approval/v1\n" + body).utf8)
    }

    /// JSON string escaping identical to JavaScript's JSON.stringify for the characters that can occur in ids and amounts.
    static func jsonString(_ s: String) -> String {
        var out = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
            }
        }
        return out + "\""
    }
}
