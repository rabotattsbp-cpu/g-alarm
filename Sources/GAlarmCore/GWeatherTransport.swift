import Foundation

/// A narrow transport policy for the optional weather service, not a general HTTP client.
public enum GWeatherTransport {
    public static let maxBytes = 128 * 1024
    public static func accepts(url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == "https" && url.host == "api.open-meteo.com" &&
            url.path == "/v1/forecast" && url.port == nil && url.user == nil &&
            url.password == nil && url.fragment == nil
    }
    public static func acceptsResponse(url: URL?, status: Int, mime: String?, length: Int64) -> Bool {
        accepts(url:url) && status == 200 && mime?.lowercased() == "application/json" &&
            (length == -1 || (0...Int64(maxBytes)).contains(length))
    }
    public static func cityQuery(_ raw: String) -> String? {
        guard raw.utf8.count <= 256, !raw.contains("\n"), !raw.contains("\r") else { return nil }
        let text = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
