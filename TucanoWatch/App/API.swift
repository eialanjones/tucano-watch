import Foundation

enum APIError: Error, Sendable {
    case unpaired
    /// 403: the device is paired, but this action is not allowed for it. The pairing stays.
    case forbidden
    case decided(by: String?, state: String?)
    case answered
    case hold
    case onlyInApp
    case offline
    case server(Int)
    case badResponse
    /// 404 {error:"gone"}: the item was already handled.
    case gone
    /// 429: too many attempts.
    case rateLimited
    /// 400 on a skill decision: the server refused with a sentence meant for the person.
    case rejected(String)
}

enum PairPoll: Sendable {
    case waiting
    case key(String)
    case expired
}

/// Thin client for `/api/watch/*` and `/pair/watch/*`. The device key travels as the `tucano=` cookie.
struct API: Sendable {
    let baseURL: URL
    let key: String?

    // MARK: Endpoints

    func state() async throws -> WatchState {
        try await call(request("GET", "/api/watch/state"))
    }

    func usage() async throws -> WatchUsage {
        let tz = TimeZone.current.secondsFromGMT() / 60
        return try await call(request("GET", "/api/watch/usage", query: [URLQueryItem(name: "tz", value: String(tz))]))
    }

    func decide(id: String, _ body: DecideRequest) async throws {
        let _: OkResponse = try await call(request("POST", "/api/watch/approvals/\(id)", json: body))
    }

    func answer(id: String, text: String) async throws {
        let _: OkResponse = try await call(request("POST", "/api/watch/questions/\(id)", json: AnswerRequest(text: text)))
    }

    /// `target` is where speech goes when no agent is named: "tuca", "auto" or "agent:<id>" (nil = server default).
    func hear(wav: Data, target: String? = nil) async throws -> HearResponse {
        let query = target.map { [URLQueryItem(name: "to", value: $0)] } ?? []
        return try await call(request("POST", "/api/watch/hear", query: query, body: wav, contentType: "audio/wav", timeout: 30))
    }

    func say(_ body: SayRequest) async throws -> SayResponse {
        try await call(request("POST", "/api/watch/say", json: body))
    }

    func reply(id: String) async throws -> WatchReply {
        try await call(request("GET", "/api/watch/replies/\(id)"))
    }

    /// One page of the replies inbox. The first page (no `before`) has every unread one, then the read ones of the
    /// last 7 days; later pages hold read ones older than `before` (ms since 1970).
    func replies(before: Double?, agentId: String?) async throws -> WatchReplyPage {
        var query: [URLQueryItem] = []
        if let before { query.append(URLQueryItem(name: "before", value: String(Int64(before)))) }
        if let agentId { query.append(URLQueryItem(name: "agent", value: agentId)) }
        return try await call(request("GET", "/api/watch/replies", query: query))
    }

    func markReplyRead(id: String) async throws {
        let _: OkResponse = try await call(request("POST", "/api/watch/replies/\(id)/read"))
    }

    /// Marks the replies up to `upTo` (ms since 1970) as read. Returns how many changed.
    func markAllRepliesRead(upTo: Int64) async throws -> Int {
        let response: ReadAllRepliesResponse = try await call(request("POST", "/api/watch/replies/read", json: ReadAllRepliesRequest(upTo: upTo)))
        return response.count ?? 0
    }

    /// The briefing clip of one reply (the agent's name and the start of the reply), as MP3.
    func briefSpeech(reply: String, own: Bool) async throws -> Data {
        try await speechBrief(reply: reply, own: own, ask: false)
    }

    /// The briefing clip of one reply. With `ask`, the clip starts with an echo of what the person asked.
    func speechBrief(reply: String, own: Bool, ask: Bool) async throws -> Data {
        var query = [
            URLQueryItem(name: "reply", value: reply),
            URLQueryItem(name: "own", value: own ? "1" : "0"),
        ]
        if ask { query.append(URLQueryItem(name: "ask", value: "1")) }
        return try await bytes(request("GET", "/api/watch/speech/brief", query: query, accept: "audio/mpeg", timeout: 30))
    }

    func skill(id: String) async throws -> SkillBody {
        try await call(request("GET", "/api/watch/skills/\(id)"))
    }

    func decideSkill(id: String, approve: Bool) async throws -> SkillDecideResponse {
        let req = request("POST", "/api/watch/skills/\(id)", json: SkillDecideRequest(decision: approve ? "approved" : "refused"))
        return try await call(req, userFacing400: true)
    }

    func undoSkill(id: String, versionId: Int?) async throws {
        let _: OkResponse = try await call(request("POST", "/api/watch/skills/\(id)/undo", json: SkillUndoRequest(versionId: versionId)))
    }

    /// One spoken part of a reply, as MP3.
    func speech(reply: String, part: Int, own: Bool) async throws -> Data {
        let query = [
            URLQueryItem(name: "reply", value: reply),
            URLQueryItem(name: "part", value: String(part)),
            URLQueryItem(name: "own", value: own ? "1" : "0"),
        ]
        return try await bytes(request("GET", "/api/watch/speech", query: query, accept: "audio/mpeg", timeout: 30))
    }

    /// A short sample of an agent's voice, as MP3.
    func sample(agentId: String) async throws -> Data {
        let query = [URLQueryItem(name: "agentId", value: agentId)]
        return try await bytes(request("GET", "/api/watch/speech/sample", query: query, accept: "audio/mpeg", timeout: 30))
    }

    // MARK: Attention

    func prefs() async throws -> WatchPrefs {
        try await call(request("GET", "/api/watch/prefs"))
    }

    func savePrefs(_ patch: PrefsPatch?, device: DeviceAttention? = nil, clearDevice: Bool = false) async throws -> WatchPrefs {
        try await call(request("PUT", "/api/watch/prefs", json: SavePrefsRequest(prefs: patch, device: device, clearDevice: clearDevice)))
    }

    func mute(_ body: MuteRequest) async throws {
        let _: OkResponse = try await call(request("POST", "/api/watch/mute", json: body))
    }

    func noticeWhy(id: String) async throws -> WhyResponse {
        try await call(request("GET", "/api/watch/notices/\(id)/why"))
    }

    func decideTask(id: String, _ body: TaskDecision) async throws {
        let _: OkResponse = try await call(request("POST", "/api/watch/tasks/\(id)", json: body))
    }

    func decideDelivery(id: String, _ body: DeliveryDecision) async throws {
        let _: OkResponse = try await call(request("POST", "/api/watch/deliveries/\(id)", json: body))
    }

    func registerPush(_ body: PushRequest) async throws {
        let _: OkResponse = try await call(request("POST", "/api/watch/push", json: body))
    }

    func pairStart() async throws -> PairStart {
        try await call(request("POST", "/pair/watch/start"))
    }

    func pairPoll(_ pairId: String) async throws -> PairPoll {
        let req = request("GET", "/pair/watch/poll", query: [URLQueryItem(name: "pairId", value: pairId)])
        let (data, status) = try await raw(req)
        switch status {
        case 200:
            guard let key = try? JSONDecoder().decode(PairKey.self, from: data) else { throw APIError.badResponse }
            return .key(key.key)
        case 202: return .waiting
        case 410: return .expired
        case 429: throw APIError.rateLimited
        default: throw APIError.server(status)
        }
    }

    // MARK: Plumbing

    private func request(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        body: Data? = nil,
        contentType: String? = nil,
        accept: String = "application/json",
        timeout: TimeInterval = 15
    ) -> URLRequest {
        var comps = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false) ?? URLComponents()
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url ?? baseURL, timeoutInterval: timeout)
        req.httpMethod = method
        req.httpShouldHandleCookies = false
        req.setValue(accept, forHTTPHeaderField: "Accept")
        if let key { req.setValue("tucano=\(key)", forHTTPHeaderField: "Cookie") }
        if let body {
            req.httpBody = body
            req.setValue(contentType ?? "application/json", forHTTPHeaderField: "Content-Type")
        }
        return req
    }

    private func request(_ method: String, _ path: String, json: some Encodable) -> URLRequest {
        request(method, path, body: try? JSONEncoder().encode(json), contentType: "application/json")
    }

    private func raw(_ req: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else { throw APIError.badResponse }
            return (data, http.statusCode)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw APIError.offline
        }
    }

    private func call<T: Decodable>(_ req: URLRequest, userFacing400: Bool = false) async throws -> T {
        let (data, status) = try await raw(req)
        if (200..<300).contains(status) {
            guard let value = try? JSONDecoder().decode(T.self, from: data) else { throw APIError.badResponse }
            return value
        }
        throw failure(status, data, userFacing400: userFacing400)
    }

    /// A binary body (audio). Failures map the same way as JSON calls.
    private func bytes(_ req: URLRequest) async throws -> Data {
        let (data, status) = try await raw(req)
        guard (200..<300).contains(status) else { throw failure(status, data) }
        guard !data.isEmpty else { throw APIError.badResponse }
        return data
    }

    /// `userFacing400` is true only where a 400 body is a sentence for the person (the skill decision).
    private func failure(_ status: Int, _ data: Data, userFacing400: Bool = false) -> APIError {
        switch status {
        case 400:
            guard userFacing400 else { return .server(400) }
            let text = ((try? JSONDecoder().decode(APIErrorBody.self, from: data))?.error ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let generic: Set<String> = ["bad request", "not a wav", "failed"]
            if text.isEmpty || generic.contains(text.lowercased()) { return .server(400) }
            return .rejected(text)
        case 401:
            return .unpaired
        case 403:
            return .forbidden
        case 404:
            let body = try? JSONDecoder().decode(APIErrorBody.self, from: data)
            return body?.error == "gone" ? .gone : .server(404)
        case 429:
            return .rateLimited
        case 409:
            let body = try? JSONDecoder().decode(APIErrorBody.self, from: data)
            if body?.error == "answered" { return .answered }
            return .decided(by: body?.by, state: body?.state)
        case 422:
            let body = try? JSONDecoder().decode(APIErrorBody.self, from: data)
            return body?.error == "hold" ? .hold : .onlyInApp
        default:
            return .server(status)
        }
    }
}
