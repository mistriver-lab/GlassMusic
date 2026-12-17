import Foundation

// MARK: - Audio resolution: Piped first, YouTube InnerTube second, NetEase last
//
// Spotube's idea, hardened:
//  * All requests go through URLSession's default configuration, which
//    honours the system proxy — in China that is what makes YouTube /
//    Piped reachable at all (via Loon). No hard-coded IPs.
//  * iOS AVPlayer CANNOT play Opus/WebM. Piped/YouTube return opus/webm
//    streams first, so we must explicitly prefer MP4/M4A (AAC) streams.
//    Returning an opus URL to AVPlayer fails silently — the exact
//    "stuck at 00:00" symptom the user saw in Spotube v6.2.0.
//  * Every JSON field is Optional (decodeIfPresent). A null anywhere must
//    degrade to the next fallback, never crash.

enum AudioService {
    /// Ordered by live verification from this VM on 2026-12-17:
    /// the first two return HTTP 200 search results for "稻香" (20 items);
    /// the rest were dead that day (521 / 410 Gone / 502 / no route) and
    /// are kept only as last-resort fallbacks. The app tries them in
    /// order at runtime and uses the first one that answers — never a
    /// single hard-coded instance.
    static let pipedInstances = [
        "https://api.piped.private.coffee",
        "https://pipedapi.ducks.party",
        "https://pipedapi.kavin.rocks",
        "https://pipedapi.adminforge.de",
        "https://pipedapi.leptons.xyz",
        "https://pipedapi.drgns.space",
        "https://pipedapi.reallyaweso.me",
        "https://pipedapi.owo.si",
        "https://pipedapi.orangenet.cc",
    ]

    /// URLSession.shared honours the system proxy (Loon in China).
    /// A dedicated session instance would be a non-Sendable static under
    /// Swift 6 strict concurrency, so per-request timeouts are set instead.
    static func request(url: URL, timeout: TimeInterval = 12) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        return request
    }

    enum ResolvedSource: String {
        case demo, piped, youtube, netease, local

        /// 设置页「音源」显示用。
        var label: String {
            switch self {
            case .demo: return "演示直链"
            case .piped: return "Piped"
            case .youtube: return "YouTube"
            case .netease: return "NetEase"
            case .local: return "本地已下载"
            }
        }
    }

    /// Resolves a playable audio URL for a track, trying sources in order.
    /// v0.4: a track that already carries a YouTube video ID (from a
    /// scored search) resolves straight from Piped streams; a Spotify
    /// track first gets a scored Piped search so the match is not just
    /// "first result". InnerTube and NetEase stay as fallbacks.
    static func resolve(_ track: Track) async -> (url: URL, source: ResolvedSource)? {
        if let direct = track.directAudioURL {
            return (direct, .demo)
        }
        if track.youtubeVideoID != nil || track.id.hasPrefix("piped:") {
            if let resolved = await RealAudioService.resolveReal(track: track) {
                return resolved
            }
        } else {
            let query = "\(track.title) \(track.artist)".trimmingCharacters(in: .whitespaces)
            let scored = await RealAudioService.searchReal(query: query)
            if let best = scored.candidates.first {
                if let resolved = await RealAudioService.resolveReal(track: best.track) {
                    return resolved
                }
            }
        }
        if let url = await resolveViaInnerTube(query: "\(track.title) \(track.artist)".trimmingCharacters(in: .whitespaces)) {
            return (url, .youtube)
        }
        if let url = await resolveViaNetEase(query: "\(track.title) \(track.artist)".trimmingCharacters(in: .whitespaces)) {
            return (url, .netease)
        }
        return nil
    }

    /// Search used by SearchView when the user is not logged into Spotify.
    /// v0.4: scored Piped search (Spotube table) — results carry a
    /// confidence value and a YouTube video ID, sorted best match first.
    static func searchTracks(_ query: String) async -> [Track] {
        let result = await RealAudioService.searchReal(query: query)
        return result.candidates.map { $0.track }
    }

    // MARK: - Piped

    static func resolveViaPiped(query: String) async -> URL? {
        for instance in pipedInstances {
            guard let searchURL = URL(string: "\(instance)/api/search?q=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") else { continue }
            do {
                let (searchData, _) = try await URLSession.shared.data(for: request(url: searchURL))
                let search = try JSONDecoder().decode(PipedSearchResponse.self, from: searchData)
                guard let first = (search.items ?? []).first(where: { $0.type == "stream" }),
                      let watchURL = first.url else { continue }
                let videoID = watchURL.replacingOccurrences(of: "/watch?v=", with: "")
                guard !videoID.isEmpty,
                      let streamsURL = URL(string: "\(instance)/api/streams?v=\(videoID)") else { continue }
                let (streamsData, _) = try await URLSession.shared.data(for: request(url: streamsURL))
                let streams = try JSONDecoder().decode(PipedStreamsResponse.self, from: streamsData)
                if let url = Self.bestMP4AudioURL(from: streams.audioStreams) {
                    return url
                }
            } catch {
                continue
            }
        }
        return nil
    }

    /// Prefer MP4/M4A (AAC) — the only audio container AVPlayer reliably
    /// plays. Never return an opus/webm URL as the first choice.
    /// itag 140 (AAC 128k) wins outright; otherwise highest bitrate wins.
    static func bestMP4AudioURL(from streams: [PipedAudioStream]?) -> URL? {
        guard let streams, !streams.isEmpty else { return nil }
        let mp4 = streams.filter { stream in
            let mime = stream.mimeType ?? ""
            let format = stream.format ?? ""
            return mime.lowercased().contains("mp4") || format.uppercased().contains("M4A")
        }
        if mp4.isEmpty { return nil }
        let sorted = mp4.sorted { first, second in
            let firstIs140 = first.itag == 140
            let secondIs140 = second.itag == 140
            if firstIs140 != secondIs140 { return firstIs140 }
            return (first.bitrate ?? 0) > (second.bitrate ?? 0)
        }
        if let best = sorted.first, let urlString = best.url, let url = URL(string: urlString) {
            return url
        }
        return nil
    }

    // MARK: - YouTube InnerTube (JSONSerialization walk — deeply nested, many nulls)

    static func resolveViaInnerTube(query: String) async -> URL? {
        guard let videoID = await innerTubeSearchVideoID(query: query) else { return nil }
        return await innerTubeAudioURL(videoID: videoID)
    }

    private static let innerTubeKey = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"

    private static func innerTubeSearchVideoID(query: String) async -> String? {
        guard let url = URL(string: "https://www.youtube.com/youtubei/v1/search?key=\(innerTubeKey)") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "context": ["client": ["clientName": "WEB", "clientVersion": "2.20240111.09.00"]],
            "query": query,
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            return Self.firstVideoID(in: json)
        } catch {
            return nil
        }
    }

    private static func firstVideoID(in json: [String: Any]) -> String? {
        // contents.twoColumnSearchResultsRenderer.primaryContents.sectionListRenderer.contents[]
        //   -> itemSectionRenderer.contents[] -> videoRenderer.videoId
        guard
            let contents = json["contents"] as? [String: Any],
            let twoCol = contents["twoColumnSearchResultsRenderer"] as? [String: Any],
            let primary = twoCol["primaryContents"] as? [String: Any],
            let sectionList = primary["sectionListRenderer"] as? [String: Any],
            let sections = sectionList["contents"] as? [[String: Any]]
        else { return nil }
        for section in sections {
            guard
                let itemSection = section["itemSectionRenderer"] as? [String: Any],
                let items = itemSection["contents"] as? [[String: Any]]
            else { continue }
            for item in items {
                if let renderer = item["videoRenderer"] as? [String: Any],
                   let videoID = renderer["videoId"] as? String, !videoID.isEmpty {
                    return videoID
                }
            }
        }
        return nil
    }

    private static func innerTubeAudioURL(videoID: String) async -> URL? {
        guard let url = URL(string: "https://www.youtube.com/youtubei/v1/player?key=\(innerTubeKey)") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "context": ["client": ["clientName": "WEB", "clientVersion": "2.20240111.09.00"]],
            "videoId": videoID,
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            guard
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let streaming = json["streamingData"] as? [String: Any],
                let formats = streaming["adaptiveFormats"] as? [[String: Any]]
            else { return nil }
            let mp4 = formats.filter { format in
                guard let mime = format["mimeType"] as? String else { return false }
                return mime.lowercased().contains("audio/mp4")
            }
            let sorted = mp4.sorted { ($0["bitrate"] as? Int ?? 0) > ($1["bitrate"] as? Int ?? 0) }
            if let best = sorted.first,
               let urlString = best["url"] as? String,
               let url = URL(string: urlString) {
                return url
            }
            return nil
        } catch {
            return nil
        }
    }

    // MARK: - NetEase (unofficial web API, last fallback)

    static func resolveViaNetEase(query: String) async -> URL? {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let searchURL = URL(string: "https://music.163.com/api/search/get/web?s=\(encoded)&type=1&offset=0&limit=5") else { return nil }
        var request = URLRequest(url: searchURL)
        request.timeoutInterval = 12
        request.setValue("https://music.163.com", forHTTPHeaderField: "Referer")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(NetEaseSearchResponse.self, from: data)
            guard let songID = response.result?.songs?.first?.id else { return nil }
            guard let playerURL = URL(string: "https://music.163.com/api/song/enhance/player/url/v1?ids=[\(songID)]&level=standard") else { return nil }
            var playerRequest = URLRequest(url: playerURL)
            playerRequest.timeoutInterval = 12
            playerRequest.setValue("https://music.163.com", forHTTPHeaderField: "Referer")
            let (playerData, _) = try await URLSession.shared.data(for: playerRequest)
            let player = try JSONDecoder().decode(NetEasePlayerResponse.self, from: playerData)
            if let urlString = player.data?.first?.url, !urlString.isEmpty {
                return URL(string: urlString)
            }
            return nil
        } catch {
            return nil
        }
    }
}

// MARK: - Piped models (all Optional)

struct PipedSearchItem: Decodable {
    var type: String?
    var title: String?
    var url: String?
    var uploaderName: String?
    var duration: Int?
    var thumbnail: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        uploaderName = try c.decodeIfPresent(String.self, forKey: .uploaderName)
        duration = try c.decodeIfPresent(Int.self, forKey: .duration)
        thumbnail = try c.decodeIfPresent(String.self, forKey: .thumbnail)
    }

    enum CodingKeys: String, CodingKey {
        case type, title, url, duration, thumbnail
        case uploaderName = "uploaderName"
    }
}

struct PipedSearchResponse: Decodable {
    var items: [PipedSearchItem]?
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decodeIfPresent([PipedSearchItem].self, forKey: .items)
    }
    enum CodingKeys: String, CodingKey { case items }
}

struct PipedAudioStream: Decodable {
    var url: String?
    var format: String?
    var mimeType: String?
    var bitrate: Int?
    var quality: String?
    /// YouTube itag; 140 = AAC 128k, the stream AVPlayer wants.
    var itag: Int?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        format = try c.decodeIfPresent(String.self, forKey: .format)
        mimeType = try c.decodeIfPresent(String.self, forKey: .mimeType)
        bitrate = try c.decodeIfPresent(Int.self, forKey: .bitrate)
        quality = try c.decodeIfPresent(String.self, forKey: .quality)
        itag = try c.decodeIfPresent(Int.self, forKey: .itag)
    }

    enum CodingKeys: String, CodingKey { case url, format, mimeType, bitrate, quality, itag }
}

struct PipedStreamsResponse: Decodable {
    var audioStreams: [PipedAudioStream]?
    var title: String?
    var duration: Int?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        audioStreams = try c.decodeIfPresent([PipedAudioStream].self, forKey: .audioStreams)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        duration = try c.decodeIfPresent(Int.self, forKey: .duration)
    }

    enum CodingKeys: String, CodingKey { case audioStreams, title, duration }
}

// MARK: - NetEase models (all Optional)

struct NetEaseArtist: Decodable {
    var name: String?
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name)
    }
    enum CodingKeys: String, CodingKey { case name }
}

struct NetEaseSong: Decodable {
    var id: Int?
    var name: String?
    var artists: [NetEaseArtist]?
    var duration: Int?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        artists = try c.decodeIfPresent([NetEaseArtist].self, forKey: .artists)
        duration = try c.decodeIfPresent(Int.self, forKey: .duration)
    }

    enum CodingKeys: String, CodingKey { case id, name, artists, duration }
}

struct NetEaseSearchResult: Decodable {
    var songs: [NetEaseSong]?
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        songs = try c.decodeIfPresent([NetEaseSong].self, forKey: .songs)
    }
    enum CodingKeys: String, CodingKey { case songs }
}

struct NetEaseSearchResponse: Decodable {
    var result: NetEaseSearchResult?
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        result = try c.decodeIfPresent(NetEaseSearchResult.self, forKey: .result)
    }
    enum CodingKeys: String, CodingKey { case result }
}

struct NetEasePlayerItem: Decodable {
    var id: Int?
    var url: String?
    var br: Int?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        br = try c.decodeIfPresent(Int.self, forKey: .br)
    }

    enum CodingKeys: String, CodingKey { case id, url, br }
}

struct NetEasePlayerResponse: Decodable {
    var data: [NetEasePlayerItem]?
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        data = try c.decodeIfPresent([NetEasePlayerItem].self, forKey: .data)
    }
    enum CodingKeys: String, CodingKey { case data }
}
