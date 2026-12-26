// Diadaptasi dari modul `engine` Auvalys 5.0.0 (c) DAPZ.DEV, GPL-3.0.
// Jalur InnerTube tidak resmi: YouTube bisa mengubahnya kapan saja.
import Foundation

struct YouTubeError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Cara aplikasi memperkenalkan diri ke YouTube. Kalau pemutaran berhenti bekerja,
/// bagian ini yang paling mungkin perlu diperbarui.
struct ClientProfile {
    let name: String
    let id: Int
    let version: String
    let userAgent: String
    let host: String
    var extra: [String: String] = [:]

    static let webMusic = ClientProfile(
        name: "WEB_REMIX", id: 67, version: "1.20260707.12.00",
        userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36",
        host: "music.youtube.com")

    static let visionOS = ClientProfile(
        name: "VISIONOS", id: 101, version: "1.02",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        host: "www.youtube.com",
        extra: ["deviceMake": "Apple", "deviceModel": "RealityDevice17,1", "osName": "visionOS", "osVersion": "26.5.23O471"])

    static let iosProducer = ClientProfile(
        name: "IOS_PRODUCER", id: 92, version: "0.147.945",
        userAgent: "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
        host: "www.youtube.com",
        extra: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.3.2.22D82"])
}

struct AudioStream {
    let url: URL
    let userAgent: String
    let duration: Double?
}

actor YouTube {
    static let shared = YouTube()
    private var visitor = UserDefaults.standard.string(forKey: "visitor")

    /// Parameter filter "Lagu" di pencarian YouTube Music.
    private let songsFilter = "EgWKAQIIAWoSEAQQAxAFEAkQChAVEA4QEBAR"

    func search(_ query: String) async throws -> [Song] {
        let root = try await call(.webMusic, "search", ["query": query, "params": songsFilter])
        var songs: [Song] = []
        collectRows(root, into: &songs)
        return songs
    }

    func stream(videoId: String) async throws -> AudioStream {
        var reason = "tidak ada audio"
        for profile in [ClientProfile.visionOS, .iosProducer] {
            do {
                let root = try await call(profile, "player", [
                    "videoId": videoId, "contentCheckOk": true, "racyCheckOk": true,
                    "playbackContext": ["contentPlaybackContext": ["html5Preference": "HTML5_PREF_WANTS"]],
                ])
                let status = root["playabilityStatus"] as? [String: Any]
                if status?["status"] as? String != "OK" {
                    reason = status?["reason"] as? String ?? reason
                    continue
                }
                let formats = (root["streamingData"] as? [String: Any])?["adaptiveFormats"] as? [[String: Any]] ?? []
                // AVPlayer: pilih AAC (audio/mp4) dengan bitrate tertinggi.
                let best = formats
                    .filter { ($0["mimeType"] as? String)?.hasPrefix("audio/mp4") == true && $0["url"] != nil }
                    .max { ($0["bitrate"] as? Int ?? 0) < ($1["bitrate"] as? Int ?? 0) }
                if let text = best?["url"] as? String, let url = URL(string: text) {
                    let seconds = (root["videoDetails"] as? [String: Any])?["lengthSeconds"] as? String
                    return AudioStream(url: url, userAgent: profile.userAgent, duration: seconds.flatMap(Double.init))
                }
            } catch {
                reason = error.localizedDescription
            }
        }
        throw YouTubeError(message: "Lagu tidak bisa diputar: \(reason)")
    }

    private func call(_ profile: ClientProfile, _ endpoint: String, _ body: [String: Any]) async throws -> [String: Any] {
        var client: [String: String] = ["clientName": profile.name, "clientVersion": profile.version, "hl": "id", "gl": "ID"]
        client.merge(profile.extra) { _, new in new }
        if let visitor { client["visitorData"] = visitor }

        var payload = body
        payload["context"] = ["client": client]

        var request = URLRequest(url: URL(string: "https://\(profile.host)/youtubei/v1/\(endpoint)?prettyPrint=false")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(profile.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(String(profile.id), forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(profile.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.setValue("https://\(profile.host)", forHTTPHeaderField: "Origin")
        if let visitor { request.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }

        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200, let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw YouTubeError(message: "YouTube menjawab HTTP \(code)")
        }
        if visitor == nil, let new = (root["responseContext"] as? [String: Any])?["visitorData"] as? String {
            visitor = new
            UserDefaults.standard.set(new, forKey: "visitor")
        }
        return root
    }

    /// Menelusuri jawaban pencarian dan mengambil setiap baris lagu.
    private func collectRows(_ node: Any, into songs: inout [Song]) {
        if let list = node as? [Any] {
            for item in list { collectRows(item, into: &songs) }
        } else if let object = node as? [String: Any] {
            if let row = object["musicResponsiveListItemRenderer"] as? [String: Any] {
                if let song = song(from: row) { songs.append(song) }
            } else {
                // urutan kunci kamus acak, tetapi hasil ada di dalam array sehingga urutannya tetap
                for value in object.values { collectRows(value, into: &songs) }
            }
        }
    }

    private func song(from row: [String: Any]) -> Song? {
        guard let videoId = (row["playlistItemData"] as? [String: Any])?["videoId"] as? String else { return nil }
        let columns = (row["flexColumns"] as? [[String: Any]] ?? []).map { column -> [String] in
            let renderer = column["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any]
            let runs = (renderer?["text"] as? [String: Any])?["runs"] as? [[String: Any]] ?? []
            return runs.compactMap { $0["text"] as? String }
        }
        guard let title = columns.first?.joined(), !title.isEmpty else { return nil }
        // kolom kedua: "Artis • Album • 3:45"
        let details = columns.count > 1 ? columns[1].joined() : ""
        let parts = details.components(separatedBy: " • ")
        let thumbs = (((row["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"]
            as? [String: Any])?["thumbnails"] as? [[String: Any]]
        return Song(
            title: title,
            artist: parts.first ?? "",
            source: .youtube(videoId: videoId),
            artwork: (thumbs?.last?["url"] as? String).flatMap(URL.init(string:)))
    }
}
