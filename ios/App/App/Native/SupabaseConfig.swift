import Foundation

/// Connection facts for Pet Keeper's own Supabase project — the same
/// project the web app at yourpetkeeper.com talks to. The publishable
/// key is a PUBLIC client key (it ships in the web page source today);
/// it is not a secret. Row-level security on the database is what
/// actually protects each person's rows: a signed-out request can
/// read nothing, and a signed-in request can only read its own rows.
enum SupabaseConfig {
    static let projectURL = URL(string: "https://iuaibtdrcoxcrgihzfmi.supabase.co")!
    static let publishableKey = "sb_publishable_O8GS4YTIuK3tEkkmdGoF_Q_EASb1cJh"

    static var authTokenURL: URL {
        projectURL.appendingPathComponent("auth/v1/token")
    }

    static var logoutURL: URL {
        projectURL.appendingPathComponent("auth/v1/logout")
    }

    static var signupURL: URL {
        projectURL.appendingPathComponent("auth/v1/signup")
    }

    static var recoverURL: URL {
        projectURL.appendingPathComponent("auth/v1/recover")
    }

    /// An Edge Function's invoke door (functions/v1/<name>) — the
    /// same doors the web app knocks on (read-receipt, send-feedback,
    /// send-help-photo, delete-account).
    static func functionURL(_ name: String) -> URL {
        projectURL.appendingPathComponent("functions/v1/\(name)")
    }

    /// The Storage upload door for one object in one bucket.
    static func storageObjectURL(bucket: String, path: String) -> URL {
        projectURL.appendingPathComponent("storage/v1/object/\(bucket)/\(path)")
    }

    /// The public read door for one object in a PUBLIC bucket —
    /// the pet-photos bucket is public, so this URL is the photo
    /// link the web app stores on the pet row (photo_url).
    static func storagePublicURL(bucket: String, path: String) -> URL {
        projectURL.appendingPathComponent("storage/v1/object/public/\(bucket)/\(path)")
    }

    static func restURL(_ path: String) -> URL {
        projectURL.appendingPathComponent("rest/v1/\(path)")
    }

    /// Headers every Supabase REST/Auth call needs.
    static func baseHeaders(accessToken: String? = nil) -> [String: String] {
        var headers = [
            "apikey": publishableKey,
            "Content-Type": "application/json",
        ]
        if let accessToken {
            headers["Authorization"] = "Bearer \(accessToken)"
        }
        return headers
    }
}
