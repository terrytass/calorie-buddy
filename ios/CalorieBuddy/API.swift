import Foundation
import Security
import UIKit

// Talks to the Calorie Buddy server (Supabase edge function). Same endpoints the web app and Siri shortcuts use.
enum API {
    static let base = URL(string: "https://zlanpgstrxnfgvkjkvlg.supabase.co/functions/v1/calorie-buddy")!
    static let keyName = "cb_key"
    static let signupToken = "cb-ios-7f3a9c2e51"

    /// The person's private key. Kept in the iCloud Keychain so it survives reinstalling the app
    /// and follows them to a new iPhone.
    static var key: String? {
        get { Keychain.read(keyName) ?? UserDefaults.standard.string(forKey: keyName) }
        set {
            if let newValue { Keychain.write(keyName, newValue) } else { Keychain.delete(keyName) }
            UserDefaults.standard.set(newValue, forKey: keyName)
        }
    }

    /// First launch for a new person: make them their own log, set up for where they live.
    static func signup(name: String) async throws -> String {
        var req = URLRequest(url: URL(string: base.absoluteString + "?view=signup")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(signupToken, forHTTPHeaderField: "x-signup-token")
        let loc = Locale.current
        let code = loc.region?.identifier ?? "US"
        let country = Locale(identifier: "en_US").localizedString(forRegionCode: code) ?? "the United States"
        let body: [String: Any] = [
            "name": name,
            "timezone": TimeZone.current.identifier,
            "unit": loc.measurementSystem == .us ? "lb" : "kg",
            "region": code == "US" ? "the United States" : country,
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 30
        let (data, resp) = try await URLSession.shared.data(for: req)
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let k = obj?["key"] as? String else {
            throw Failure.server((obj?["error"] as? String) ?? "Couldn't start your log. Check your internet connection and try again.")
        }
        return k
    }

    /// Accepts a pasted invite link (…#k=KEY), a caloriebuddy://k=KEY link, or a bare key.
    static func extractKey(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = t.range(of: #"k=([0-9a-fA-F]{16,})"#, options: .regularExpression) {
            return String(t[r].dropFirst(2))
        }
        if let r = t.range(of: #"key=([0-9a-fA-F]{16,})"#, options: .regularExpression) {
            return String(t[r].dropFirst(4))
        }
        if t.range(of: #"^[0-9a-fA-F]{16,}$"#, options: .regularExpression) != nil { return t }
        return nil
    }

    enum Failure: LocalizedError {
        case badKey, server(String)
        var errorDescription: String? {
            switch self {
            case .badKey: return "That link or key didn't work. Please check it."
            case .server(let m): return m
            }
        }
    }

    private static func url(_ query: [String: String] = [:], key: String? = nil) -> URL {
        var c = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "key", value: key ?? API.key ?? "")]
        for (k, v) in query { items.append(URLQueryItem(name: k, value: v)) }
        c.queryItems = items
        return c.url!
    }

    private static func send(_ req: URLRequest) async throws -> Data {
        var req = req
        req.timeoutInterval = 90
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw Failure.badKey }
        if !(200..<300).contains(code) {
            throw Failure.server(String(data: data, encoding: .utf8) ?? "Something went wrong. Please try again.")
        }
        return data
    }

    // MARK: Dashboard data

    static func load(date: String?, key: String? = nil) async throws -> DayData {
        var q = ["view": "data"]
        if let date { q["date"] = date }
        let data = try await send(URLRequest(url: url(q, key: key)))
        return try JSONDecoder().decode(DayData.self, from: data)
    }

    // MARK: Actions (add, edit, correct, delete, weight, goals)

    struct ActionReply: Decodable { let message: String }

    @discardableResult
    static func act(_ body: [String: Any]) async throws -> String {
        var req = URLRequest(url: url(["view": "action"]))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await send(req)
        return (try? JSONDecoder().decode(ActionReply.self, from: data).message) ?? "Done."
    }

    // MARK: Free-form voice/text (same brain as Siri: meals, weight, corrections, undo, goals)

    static func say(_ text: String) async throws -> String {
        var req = URLRequest(url: url())
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["text": text])
        return String(data: try await send(req), encoding: .utf8) ?? ""
    }

    // MARK: Ask about food (answers only, never logs)

    static func ask(_ question: String) async throws -> String {
        try await act(["action": "ask", "text": String(question.prefix(300))])
    }

    // MARK: Meal photo

    static func photo(_ image: UIImage, note: String = "", date: String?) async throws -> String {
        let jpeg = shrink(image).jpegData(compressionQuality: 0.85) ?? Data()
        let boundary = "cb-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
        }
        if !note.isEmpty { field("note", note) }
        if let date { field("date", date) }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"meal.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(jpeg)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        var req = URLRequest(url: url())
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        return String(data: try await send(req), encoding: .utf8) ?? ""
    }

    private static func shrink(_ img: UIImage, maxSide side: CGFloat = 1200) -> UIImage {
        let s = min(1, side / max(img.size.width, img.size.height))
        if s >= 1 { return img }
        let size = CGSize(width: img.size.width * s, height: img.size.height * s)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
    }
}

// MARK: - Models (match the server's view=data JSON)

struct DayData: Decodable {
    let today: String
    let date: String
    let settings: UserSettings
    let meals: [Meal]
    let days: [DayTotal]
    let weights: [Weight]
}

struct UserSettings: Decodable {
    let name: String?
    let unit: String?
    let start_weight: Double?
    let start_date: String?
    let goal_weight: Double?
    let daily_calorie_goal: Int
    let timezone: String?
    var u: String { unit ?? "lb" }
}

struct MealItem: Decodable, Hashable {
    let name: String
    let portion: String?
    let calories: Int?
}

struct Meal: Decodable, Identifiable, Hashable {
    let id: Int
    let meal_type: String
    let description: String
    let calories: Int
    let qty: Int?
    let items: [MealItem]?
    let protein_g: Double?
    let carbs_g: Double?
    let fat_g: Double?
    let source: String?
    let t: String?
}

struct DayTotal: Decodable, Identifiable {
    let d: String
    let c: Int
    var id: String { d }
}

struct Weight: Decodable, Identifiable {
    let id: Int
    let d: String
    let w: Double
}

// MARK: - Date helpers ("YYYY-MM-DD" strings, as the server uses)

enum Day {
    static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func date(_ s: String) -> Date { parser.date(from: s) ?? Date() }
    static func add(_ s: String, _ n: Int) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return parser.string(from: cal.date(byAdding: .day, value: n, to: date(s))!)
    }
    static func pretty(_ s: String) -> String {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "EEEE, MMM d"
        return f.string(from: date(s))
    }
    static func short(_ s: String) -> String {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "EEE d"
        return f.string(from: date(s))
    }
}

extension Int {
    var grouped: String { NumberFormatter.localizedString(from: NSNumber(value: self), number: .decimal) }
}

// MARK: - Keychain (synced with iCloud Keychain when it's on)

enum Keychain {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.terrytass.caloriebuddy",
         kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: kCFBooleanTrue!]
    }
    static func read(_ account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func write(_ account: String, _ value: String) {
        delete(account)
        var q = query(account)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
    static func delete(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}
