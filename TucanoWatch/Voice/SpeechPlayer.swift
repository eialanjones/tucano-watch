import AVFAudio
import Foundation
import MediaPlayer
import Observation

/// Tells the main-actor player that an `AVAudioPlayer` finished. A small nonisolated NSObject, because the
/// delegate callbacks do not come from the main actor.
private final class FinishBridge: NSObject, AVAudioPlayerDelegate, @unchecked Sendable {
    var onFinish: (@Sendable (ObjectIdentifier) -> Void)?

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onFinish?(ObjectIdentifier(player))
    }
}

/// Reads a reply aloud, one spoken part at a time, through headphones. The server makes the audio (MP3 per part);
/// the next part downloads while the current one plays. Nothing plays without headphones.
@Observable @MainActor
final class SpeechPlayer {
    static let shared = SpeechPlayer()

    enum Failure: Equatable {
        case noHeadphones, offline, busy, other

        var message: String {
            switch self {
            case .noHeadphones: "Conecte os fones para ouvir"
            case .offline: "Sem conexão. Tente de novo."
            case .busy: "Muitos pedidos de voz. Espere um minuto."
            case .other: "A voz não respondeu. Tente de novo."
            }
        }
    }

    enum Phase: Equatable {
        case idle, loading, playing, paused, finished
        case failed(Failure)
    }

    private(set) var phase: Phase = .idle
    private(set) var reply: WatchReply?
    /// Set while a briefing plays: one short clip per reply, in the order they are read (see SpeechPlayer+Brief).
    private(set) var briefItems: [WatchReplyItem]?
    /// Set while the clip that answers a request plays: one clip, with an echo of the request (see SpeechPlayer+Brief).
    private(set) var arrivalClip: ArrivalClip?
    private(set) var agentId: String?
    private(set) var partIndex = 0
    private(set) var hasHeadphones = false
    private(set) var routeName: String?
    /// True while the voice sample from Settings is loading or playing.
    private(set) var testing = false

    /// The clip of one answer: its reply, and whether it opens with an echo of what the person asked.
    struct ArrivalClip: Equatable {
        let replyId: String
        let withAsk: Bool
    }

    /// What to read: one reply in full, a briefing made of one clip per reply, or the one clip of an answer.
    enum Source {
        case reply(WatchReply, agentId: String?)
        case brief([WatchReplyItem])
        case arrival(ArrivalClip, agentId: String?)
    }

    private struct Config {
        let api: API
        let speed: Double
        let own: Bool
    }

    /// Called with a briefing item's id once its clip finished or was skipped forward.
    @ObservationIgnored var briefRead: (@MainActor (String) -> Void)?
    @ObservationIgnored private var config: Config?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var fetches: [Int: Task<Data, Error>] = [:]
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var sessionActive = false
    @ObservationIgnored private var remoteInstalled = false
    @ObservationIgnored private var autoRead: Set<String> = []
    /// The reply an automatic start is for. It counts as read aloud only once the audio really began.
    @ObservationIgnored private var autoPending: String?
    /// Kept so the chime is not cut short by being released.
    @ObservationIgnored private var chimePlayer: AVAudioPlayer?
    /// True when an audio interruption (a call, Siri) paused a part that was playing, so it may resume afterwards.
    @ObservationIgnored private var pausedByInterruption = false
    @ObservationIgnored private let bridge = FinishBridge()

    /// The watch's own outputs. Anything else (AirPods, any Bluetooth or wired headphones) counts as headphones.
    private static let builtInPorts: Set<AVAudioSession.Port> = [.builtInSpeaker, .builtInReceiver]

    private init() {
        bridge.onFinish = { [weak self] id in
            Task { @MainActor in self?.playerFinished(id) }
        }
        refreshRoute()
        observeSession()
    }

    // MARK: Reading state

    var partCount: Int { briefItems?.count ?? (arrivalClip != nil ? 1 : reply?.parts.count ?? 0) }
    var isActive: Bool { phase == .loading || phase == .playing || phase == .paused }

    /// How far into the current part the audio is, in media time, and how long the part lasts.
    var currentTime: Double { player?.currentTime ?? 0 }
    var duration: Double { player?.duration ?? 0 }

    func hasAutoRead(_ id: String) -> Bool { autoRead.contains(id) }

    func isReading(_ id: String) -> Bool { reply?.id == id && isActive }

    /// This reply is the one being read (in full or as the answer's clip), whatever the phase.
    func concerns(_ id: String) -> Bool { reply?.id == id || arrivalClip?.replyId == id }

    // MARK: Route

    /// Reads the current audio route. Headphones are Bluetooth ones or wired ones.
    func refreshRoute() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let match = outputs.first { !Self.builtInPorts.contains($0.portType) }
        hasHeadphones = match != nil
        routeName = match?.portName
    }

    /// Call when the system says the route changed: taking the headphones off pauses the reading.
    func routeChanged() {
        refreshRoute()
        if phase == .playing, !hasHeadphones { pause() }
    }

    // MARK: Start & stop

    /// Starts reading `reply` from the first part. `auto` means nobody asked: it only goes on when headphones are
    /// already connected, so it never opens the route picker. Otherwise the failure shows on screen.
    func start(_ reply: WatchReply, agentId: String?, api: API, speed: Double, own: Bool, auto: Bool) {
        // Its own task: leaving the screen that asked must not cut the audio session setup short.
        Task { [weak self] in
            await self?.launch(.reply(reply, agentId: agentId), api: api, speed: speed, own: own, auto: auto)
        }
    }

    /// The one entry point for a reading: a reply or a briefing share the headphone check, the audio session,
    /// the remote commands and the prefetching.
    func launch(_ source: Source, api: API, speed: Double, own: Bool, auto: Bool) async {
        stop()
        let gen = generation
        refreshRoute()
        switch source {
        case .reply(let reply, let agentId):
            // An automatic start that cannot play yet (no headphones) is not counted: it is tried again later.
            if auto { guard hasHeadphones, !reply.parts.isEmpty else { return } }
            autoPending = auto ? reply.id : nil
            self.reply = reply
            self.agentId = agentId
            briefRead = nil
        case .brief(let items):
            briefItems = items
            agentId = items.first?.agentId
        case .arrival(let clip, let agentId):
            if auto { guard hasHeadphones else { return } }
            autoPending = auto ? clip.replyId : nil
            arrivalClip = clip
            self.agentId = agentId
            briefRead = nil
        }
        partIndex = 0
        guard partCount > 0 else { phase = .finished; return }
        config = Config(api: api, speed: speed, own: own)
        phase = .loading
        if hasHeadphones { prefetch(0) }
        let routed: Bool
        do {
            routed = try await activate()
        } catch {
            guard gen == generation else { return }
            phase = .failed(.other)
            return
        }
        guard gen == generation else {
            // stop() ran while the session was being activated: nothing will play, so let the session go.
            if phase == .idle { deactivateUnlessRecording() }
            return
        }
        refreshRoute()
        // watchOS only activates long-form audio on a Bluetooth route (never the watch speaker), so its answer is
        // the one to trust: right after activation the route list can still read as empty.
        guard routed || hasHeadphones else {
            deactivate()
            phase = .failed(.noHeadphones)
            return
        }
        hasHeadphones = true
        prefetch(0)
        installRemote()
        // A short chime tells the person the answer is about to be read, when nobody asked for it.
        if auto, arrivalClip != nil {
            await playChime()
            guard gen == generation else { return }
        }
        playPart(0)
    }

    func stop() {
        generation &+= 1
        player?.stop()
        player = nil
        for task in fetches.values { task.cancel() }
        fetches = [:]
        phase = .idle
        reply = nil
        briefItems = nil
        arrivalClip = nil
        autoPending = nil
        chimePlayer?.stop()
        chimePlayer = nil
        agentId = nil
        config = nil
        testing = false
        pausedByInterruption = false
        setRemote(enabled: false)
        deactivate()
    }

    // MARK: Controls

    /// Replays the part that failed, for the "Tentar de novo" button. When the session or the headphones are
    /// gone, it starts again through `start`, the same entry point as the first play, so the headphone check runs.
    func retryCurrent() {
        guard let config else { return }
        if !sessionActive {
            if let items = briefItems {
                startBrief(items, api: config.api, speed: config.speed, own: config.own, onRead: briefRead)
            } else if let clip = arrivalClip {
                startArrival(replyId: clip.replyId, agentId: agentId, withAsk: clip.withAsk, api: config.api,
                             speed: config.speed, own: config.own, auto: false)
            } else if let reply {
                start(reply, agentId: agentId, api: config.api, speed: config.speed, own: config.own, auto: false)
            }
            return
        }
        playPart(partIndex)
    }

    func pause() {
        guard phase == .playing else { return }
        player?.pause()
        phase = .paused
    }

    func resume() {
        guard phase == .paused, let player, sessionActive else { return }
        player.play()
        phase = .playing
    }

    func toggle() {
        if phase == .playing { pause() } else { resume() }
    }

    func next() {
        guard isActive else { return }
        // A briefing clip that ended, or that the person skipped, counts as heard.
        if let items = briefItems, items.indices.contains(partIndex) { briefRead?(items[partIndex].id) }
        if partIndex + 1 < partCount { playPart(partIndex + 1) } else { complete() }
    }

    /// Back to the start of this part, or to the part before when it just began.
    func previous() {
        guard isActive else { return }
        if let player, player.currentTime > 2 {
            player.currentTime = 0
        } else {
            playPart(max(partIndex - 1, 0))
        }
    }

    // MARK: Voice sample

    /// Plays a short sample of an agent's voice. Returns why it could not, or nil when it played.
    func playSample(api: API, agentId: String) async -> Failure? {
        stop()
        let gen = generation
        refreshRoute()
        guard hasHeadphones else { return .noHeadphones }
        testing = true
        do {
            async let data = api.sample(agentId: agentId)
            try await activate()
            let audio = try await data
            guard gen == generation else {
                if phase == .idle { deactivateUnlessRecording() }
                return nil
            }
            let sample = try AVAudioPlayer(data: audio)
            sample.delegate = bridge
            guard sample.prepareToPlay(), sample.play() else { throw APIError.badResponse }
            player = sample
            return nil
        } catch {
            guard gen == generation else { return nil }
            testing = false
            deactivate()
            return Self.failure(error)
        }
    }

    /// Plays the two-note chime and waits for it to end. The session is already active on the headphones.
    private func playChime() async {
        guard let chime = try? AVAudioPlayer(data: SpeechChime.wav) else { return }
        chime.volume = 0.7
        guard chime.prepareToPlay(), chime.play() else { return }
        chimePlayer = chime
        try? await Task.sleep(for: .milliseconds(Int(chime.duration * 1000) + 40))
        if chimePlayer === chime { chimePlayer = nil }
    }

    // MARK: Parts

    private func playPart(_ index: Int) {
        guard reply != nil || briefItems != nil || arrivalClip != nil, index >= 0, index < partCount else { return }
        generation &+= 1
        let gen = generation
        player?.stop()
        player = nil
        partIndex = index
        phase = .loading
        for key in fetches.keys where key < index { fetches[key] = nil }
        let fetch = fetchTask(index)
        Task { [weak self] in
            do {
                let data = try await fetch.value
                self?.begin(data, index: index, gen: gen)
            } catch {
                self?.fail(error, index: index, gen: gen)
            }
        }
    }

    private func begin(_ data: Data, index: Int, gen: Int) {
        guard gen == generation, let config else { return }
        do {
            let next = try AVAudioPlayer(data: data)
            next.enableRate = true
            next.rate = Float(config.speed)
            next.delegate = bridge
            guard next.prepareToPlay() else { throw APIError.badResponse }
            // An interruption that began while this part was loading keeps it paused until the system says it ended.
            if pausedByInterruption {
                phase = .paused
            } else {
                guard next.play() else { throw APIError.badResponse }
                phase = .playing
                // Now it really plays: an automatic start counts as done and is not tried again.
                if let id = autoPending { autoRead.insert(id); autoPending = nil }
            }
            player = next
            updateNowPlaying()
            prefetch(index + 1)
        } catch {
            fetches[index] = nil
            phase = .failed(.other)
        }
    }

    private func fail(_ error: Error, index: Int, gen: Int) {
        guard gen == generation, !(error is CancellationError) else { return }
        fetches[index] = nil
        phase = .failed(Self.failure(error))
    }

    private func playerFinished(_ id: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == id else { return }
        if testing {
            testing = false
            self.player = nil
            deactivate()
            return
        }
        next()
    }

    private func complete() {
        player?.stop()
        player = nil
        phase = .finished
        setRemote(enabled: false)
        deactivate()
    }

    private func fetchTask(_ index: Int) -> Task<Data, Error> {
        if let task = fetches[index] { return task }
        if let config, let clip = arrivalClip, index == 0 {
            let task = Task { try await config.api.speechBrief(reply: clip.replyId, own: config.own, ask: clip.withAsk) }
            fetches[index] = task
            return task
        }
        if let config, let items = briefItems, items.indices.contains(index) {
            let id = items[index].id
            let task = Task { try await config.api.briefSpeech(reply: id, own: config.own) }
            fetches[index] = task
            return task
        }
        guard let config, let id = reply?.id else { return Task { throw APIError.badResponse } }
        let task = Task { try await config.api.speech(reply: id, part: index, own: config.own) }
        fetches[index] = task
        return task
    }

    private func prefetch(_ index: Int) {
        guard index < partCount else { return }
        _ = fetchTask(index)
    }

    private static func failure(_ error: Error) -> Failure {
        switch error as? APIError {
        case .offline?: .offline
        case .rateLimited?: .busy
        default: .other
        }
    }

    // MARK: Audio session

    /// True when the system activated the session on a route it can play long-form audio to (headphones).
    @discardableResult
    private func activate() async throws -> Bool {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio, options: [])
        let activated = try await session.activate(options: [])
        sessionActive = true
        return activated
    }

    private func deactivate() {
        guard sessionActive else { return }
        sessionActive = false
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    /// Lets the session go, unless the recorder has taken it over: the recording needs it active.
    private func deactivateUnlessRecording() {
        let category = AVAudioSession.sharedInstance().category
        guard category != .record, category != .playAndRecord else { return }
        deactivate()
    }

    // MARK: System notices

    /// Route and interruption notices arrive on the main queue. Only primitive values cross into the main actor.
    private func observeSession() {
        let center = NotificationCenter.default
        _ = center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in self?.routeNoticed(reasonRaw: reason) }
        }
        _ = center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor in self?.interruptionNoticed(typeRaw: type, optionsRaw: options) }
        }
    }

    private func routeNoticed(reasonRaw: UInt?) {
        // Unplugging the headphones pauses, the same as routeChanged(). Any other change only refreshes the status.
        if reasonRaw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
            routeChanged()
        } else {
            refreshRoute()
        }
    }

    private func interruptionNoticed(typeRaw: UInt?, optionsRaw: UInt) {
        guard let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
        switch type {
        case .began:
            if phase == .loading {
                // The part is still downloading: hold it back when it arrives.
                pausedByInterruption = true
                return
            }
            guard phase == .playing else { return }
            pausedByInterruption = true
            pause()
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            let shouldResume = pausedByInterruption && options.contains(.shouldResume)
            pausedByInterruption = false
            if shouldResume { resume() }
        @unknown default:
            break
        }
    }

    // MARK: Remote commands (AirPods, Now Playing)

    /// Handlers are built outside the main actor: the system calls them from its own queue.
    private nonisolated static func handler(_ action: @escaping @Sendable @MainActor () -> Void)
        -> @Sendable (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { _ in
            Task { @MainActor in action() }
            return .success
        }
    }

    private func installRemote() {
        if !remoteInstalled {
            remoteInstalled = true
            let center = MPRemoteCommandCenter.shared()
            _ = center.playCommand.addTarget(handler: Self.handler { SpeechPlayer.shared.resume() })
            _ = center.pauseCommand.addTarget(handler: Self.handler { SpeechPlayer.shared.pause() })
            _ = center.togglePlayPauseCommand.addTarget(handler: Self.handler { SpeechPlayer.shared.toggle() })
            _ = center.nextTrackCommand.addTarget(handler: Self.handler { SpeechPlayer.shared.next() })
            _ = center.previousTrackCommand.addTarget(handler: Self.handler { SpeechPlayer.shared.previous() })
        }
        setRemote(enabled: true)
    }

    private func setRemote(enabled: Bool) {
        guard remoteInstalled else { return }
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = enabled
        center.pauseCommand.isEnabled = enabled
        center.togglePlayPauseCommand.isEnabled = enabled
        center.nextTrackCommand.isEnabled = enabled
        center.previousTrackCommand.isEnabled = enabled
        if !enabled { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
    }

    private func updateNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: briefItems == nil ? "Resposta do Tucano" : "Respostas novas do Tucano"]
    }
}
