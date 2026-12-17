import Foundation

// MARK: - Real audio: Piped search + Spotube-style matching + AAC resolve
//
// What Spotube does (studied 2026-12-17, team-spotube/spotube v6.2.0):
//  * Spotify data and audio are separate. Audio = search YouTube, score
//    the candidates, play the best match. Matching scores (out of 1.0):
//    title match +0.3, uploader is the artist +0.3, duration within 10s
//    +0.2 (within 30s +0.1), title contains artist +0.1, title contains
//    album +0.1, uploader is "Artist - Topic" +0.1. Minimum 0.3 to keep,
//    0.6+ counts as a confident match. Search order: ISRC first, then
//    "title artist", then title alone. This file ports that table to Swift.
//
// What was verified from this VM on 2026-12-17 (see STATE.md for the full
// log, do not claim more than this):
//  * Piped SEARCH works on api.piped.private.coffee and pipedapi.ducks.party
//    (HTTP 200, 20 results for "稻香", correct titles/durations).
//    Every other public instance tried was dead (521 / 410 Gone / 502 /
//    connection failure / shutdown). The list below is ordered: verified
//    instances first, dead ones kept as last-resort fallbacks.
//  * Piped /streams is CURRENTLY BROKEN on both working instances:
//    Jay Chou videos return SignInConfirmNotBotException ("Sign in to
//    confirm that you're not a bot", LOGIN_REQUIRED) and other videos
//    return an empty audioStreams array. The code below still tries every
//    instance and records the exact error, so the app can recover the
//    moment an instance works again — but it must NOT pretend playback
//    is proven until a real iPhone actually plays a real song.
//  * YouTube watch pages no longer carry a direct audio URL in
//    ytInitialPlayerResponse (SABR era: adaptiveFormats have no `url`
//    field, only serverAbrStreamingUrl). InnerTube /v1/player returns
//    empty from this VM. yt-dlp CAN still extract itag 140 (AAC, 130k,
//    HEAD 200 audio/mp4, range GET 206, ftypdash) — proof the audio
//    exists — but yt-dlp is a Python binary and cannot run on iOS.
//  * Kugou search works but its play URL is empty (errcode 20028);
//    QQ Music search returned 0 results; Invidious is dead (403 /
//    endpoint disabled). None of those are wired in as resolvers.

enum RealAudioService {
    /// Diagnostics for the Settings page. Written from async tasks, read
    /// from the main actor; nonisolated(unsafe) is the honest annotation.
    nonisolated(unsafe) static var lastInstanceUsed: String?
    nonisolated(unsafe) static var lastResolveError: String?

    // MARK: - Query parsing

    /// "稻香 周杰伦" -> ("稻香", "周杰伦"); "稻香" -> ("稻香", "").
    /// Last whitespace-separated token is treated as the artist.
    static func parseQuery(_ query: String) -> (title: String, artist: String) {
        let parts = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard parts.count >= 2 else {
            return (query.trimmingCharacters(in: .whitespaces), "")
        }
        let artist = parts.last ?? ""
        let title = parts.dropLast().joined(separator: " ")
        return (title, artist)
    }

    // MARK: - Spotube matching score

    /// Normalise for comparison: lowercase, drop spaces and punctuation
    /// that differ between YouTube titles and clean track names.
    static func normalised(_ text: String) -> String {
        let lowered = text.lowercased()
        let kept = lowered.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar)
        }
        return String(String.UnicodeScalarView(kept))
    }

    /// Spotube's scoring table (see header). All inputs are plain strings;
    /// empty expected values simply score 0 on their lines.
    static func score(
        candidateTitle: String,
        uploader: String,
        duration: TimeInterval?,
        expectedTitle: String,
        expectedArtist: String,
        expectedAlbum: String,
        expectedDuration: TimeInterval?
    ) -> Double {
        var points = 0.0
        let title = normalised(candidateTitle)
        let wantedTitle = normalised(expectedTitle)
        let wantedArtist = normalised(expectedArtist)
        let wantedAlbum = normalised(expectedAlbum)
        let uploaderNorm = normalised(uploader)

        if !wantedTitle.isEmpty, title.contains(wantedTitle) || wantedTitle.contains(title) {
            points += 0.3
        }
        let uploaderIsArtist = !wantedArtist.isEmpty && (uploaderNorm.contains(wantedArtist) || wantedArtist.contains(uploaderNorm))
        if uploaderIsArtist {
            points += 0.3
        }
        if let duration, let expectedDuration {
            let diff = abs(duration - expectedDuration)
            if diff <= 10 {
                points += 0.2
            } else if diff <= 30 {
                points += 0.1
            }
        }
        if !wantedArtist.isEmpty, title.contains(wantedArtist) {
            points += 0.1
        }
        if !wantedAlbum.isEmpty, title.contains(wantedAlbum) {
            points += 0.1
        }
        if uploader.lowercased().contains("- topic"), uploaderIsArtist {
            points += 0.1
        }
        return min(points, 1.0)
    }

    // MARK: - Real search (Piped, scored)

    static func searchReal(query: String) async -> RealSearchResult {
        let (title, artist) = parseQuery(query)
        var variants: [String] = []
        let combined = "\(title) \(artist)".trimmingCharacters(in: .whitespaces)
        if !combined.isEmpty { variants.append(combined) }
        if !title.isEmpty, title != combined { variants.append(title) }

        var best: [MatchCandidate] = []
        var lastError: String?
        var instanceUsed: String?
        for variant in variants {
            for instance in AudioService.pipedInstances {
                guard let url = URL(string: "\(instance)/api/search?q=\(variant.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")&filter=music_songs") else { continue }
                do {
                    let (data, _) = try await URLSession.shared.data(for: AudioService.request(url: url))
                    let response = try JSONDecoder().decode(PipedSearchResponse.self, from: data)
                    let items = (response.items ?? []).filter { $0.type == "stream" }
                    if items.isEmpty { continue }
                    instanceUsed = instance
                    lastInstanceUsed = instance
                    let scored = items.compactMap { item -> MatchCandidate? in
                        guard let watchURL = item.url else { return nil }
                        let videoID = watchURL.replacingOccurrences(of: "/watch?v=", with: "")
                        guard !videoID.isEmpty else { return nil }
                        let confidence = score(
                            candidateTitle: item.title ?? "",
                            uploader: item.uploaderName ?? "",
                            duration: item.duration.map { TimeInterval($0) },
                            expectedTitle: title,
                            expectedArtist: artist,
                            expectedAlbum: "",
                            expectedDuration: nil
                        )
                        guard confidence >= 0.3 else { return nil }
                        let track = Track(
                            id: "piped:\(videoID)",
                            title: item.title ?? "",
                            artist: item.uploaderName ?? "",
                            duration: item.duration.map { TimeInterval($0) },
                            artworkURL: item.thumbnail.flatMap { URL(string: $0) },
                            youtubeVideoID: videoID,
                            matchConfidence: confidence
                        )
                        return MatchCandidate(track: track, videoID: videoID, confidence: confidence)
                    }.sorted { $0.confidence > $1.confidence }
                    if !scored.isEmpty {
                        best = scored
                        if let top = scored.first, top.confidence >= 0.6 {
                            return RealSearchResult(candidates: best, instanceUsed: instanceUsed, error: nil)
                        }
                    }
                } catch {
                    lastError = error.localizedDescription
                    continue
                }
            }
        }
        if best.isEmpty {
            return RealSearchResult(candidates: [], instanceUsed: instanceUsed, error: lastError)
        }
        return RealSearchResult(candidates: best, instanceUsed: instanceUsed, error: nil)
    }

    // MARK: - Real resolve (Piped streams -> AAC itag 140)

    /// Resolves a playable AAC URL for a track that already carries a
    /// YouTube video ID (from a scored search). Tries every Piped
    /// instance; a streams response that decodes to {"error": ...} is
    /// recorded and skipped, never treated as success.
    static func resolveReal(track: Track) async -> (url: URL, source: AudioService.ResolvedSource)? {
        let videoID = track.youtubeVideoID ?? track.id.replacingOccurrences(of: "piped:", with: "")
        guard !videoID.isEmpty, !videoID.contains(":") else { return nil }
        lastResolveError = nil
        for instance in AudioService.pipedInstances {
            guard let url = URL(string: "\(instance)/streams/\(videoID)") else { continue }
            do {
                let (data, _) = try await URLSession.shared.data(for: AudioService.request(url: url, timeout: 15))
                if let errorResponse = try? JSONDecoder().decode(PipedErrorResponse.self, from: data),
                   let message = errorResponse.error, !message.isEmpty {
                    lastResolveError = String(message.prefix(120))
                    continue
                }
                let streams = try JSONDecoder().decode(PipedStreamsResponse.self, from: data)
                if let audioURL = AudioService.bestMP4AudioURL(from: streams.audioStreams) {
                    lastInstanceUsed = instance
                    return (audioURL, .piped)
                }
                lastResolveError = "该实例返回了空的音频流列表"
            } catch {
                lastResolveError = error.localizedDescription
                continue
            }
        }
        return nil
    }
}

// MARK: - Models (all Optional)

struct MatchCandidate: Identifiable, Hashable {
    var track: Track
    var videoID: String
    var confidence: Double
    var id: String { videoID }
}

struct RealSearchResult {
    var candidates: [MatchCandidate]
    var instanceUsed: String?
    var error: String?
}

struct PipedErrorResponse: Decodable {
    var error: String?
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        error = try c.decodeIfPresent(String.self, forKey: .error)
    }
    enum CodingKeys: String, CodingKey { case error }
}
