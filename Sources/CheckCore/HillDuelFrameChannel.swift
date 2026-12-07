import Foundation

// 아잉 언덕 드라이브 1:1 판 방송 전용 **둘째 소켓**(계약 §7 · 설계서 §9.3). **`TugFrameChannel.swift`(← 길건너)를 베꼈다** —
// 그 파일들은 자기 프레임 타입 · 접두사에 묶여 있고, 나간 길건너 · 테트리스 코드를 건드리지 않으려고 게임마다 사본이다(지도 §3.1).
// 바꾼 것은 타입 이름 · 프레임 타입(`HillDuelFrame`) · 토픽 접두사(`hill_duel:`)뿐이다.
//
// ── 지키는 것 ──
//  ① 조인은 언제나 `private:true` · `broadcast.self:false` · `broadcast.ack:false`(`RealtimeFrame.join` 그대로).
//  ② **`poke:` 토픽에 싣지 않는다** — `hill_duel:` 로 시작하지 않는 토픽은 열지 않는다.
//  ③ REST 전송은 없다. ④ 방송은 **표시 전용**이다(유령 · 진행 막대) — 승패 · 루비는 서버 보고(hill_duel_report)만 정한다.

/// 프레임 소켓에서 올라오는 사건.
package enum HillDuelFrameChannelEvent: Equatable, Sendable {
    /// 소켓 · 채널 사건(열림 · join · 거절 · 닫힘 · 하트비트). 스토어가 받아 재시도를 정한다.
    case transport(RealtimeTransportEvent)
    /// 모양을 통과한 상대 프레임 한 장.
    case frame(HillDuelFrame)
    /// 우리 토픽의 `frame` 이었지만 모양이 깨졌다(로그용 — 아무것도 바꾸지 않는다).
    case rejected(HillDuelFrameRejection)
}

/// 판 표시 프레임 소켓의 **유일한** 추상화. 모든 메서드가 "부수효과를 명령한다"이고 반환이 없다.
@MainActor
package protocol HillDuelFrameChannel: AnyObject {
    var onEvent: ((HillDuelFrameChannelEvent) -> Void)? { get set }
    /// 이 토픽으로 private join 을 연다(이미 열려 있으면 닫고 새로 연다). `hill_duel:` 로 시작하지 않으면 열지 않고 `.closed`.
    func connect(url: URL, apiKey: String, accessToken: String, topic: String)
    /// join 된 채널에 broadcast 한 건. 열려 있지 않으면 버린다(`ack:false`).
    func send(event: String, payload: [String: Any])
    /// 열린 채널에 새 토큰을 밀어 넣는다(판 중 세션 토큰이 바뀌었다).
    func pushAccessToken(_ token: String)
    func disconnect()
}

// MARK: - 해석 (순수)

/// 들어온 텍스트 한 건 → 사건. 라이브 소켓과 시험 스텁이 함께 쓴다.
package enum HillDuelFrameWire {
    package static func event(text: String, topic: String, joinRef: String?) -> HillDuelFrameChannelEvent? {
        if let broadcast = RealtimeFrame.decodeBroadcastPayload(text: text, channel: topic) {
            guard broadcast.event == HillDuelFrame.event else { return nil }
            switch HillDuelFrame.decode(payload: broadcast.payload) {
            case .success(let frame): return .frame(frame)
            case .failure(let rejection): return .rejected(rejection)
            }
        }
        guard let event = RealtimeFrame.decode(text: text, channel: topic, joinRef: joinRef) else { return nil }
        if case .broadcast = event { return nil }
        return .transport(event)
    }

    /// 열어도 되는 토픽인가 — `hill_duel:` 로 시작하고 그 뒤가 비지 않았다.
    package static func isFrameTopic(_ topic: String) -> Bool {
        topic.hasPrefix(HillDuelWire.frameTopicPrefix) && topic.count > HillDuelWire.frameTopicPrefix.count
    }
}

// MARK: - 라이브 소켓

/// 진짜 소켓. **테스트 프로세스에서는 태어나지 못한다**(`CheckPanelVisibility.isRunningTests` 하나 — 두 번째 판정을 심지 않는다).
/// 하트비트를 스스로 25초마다 보내고, 답 없이 다음 하트비트가 오면 `.heartbeatTimedOut` 을 내고 멈춘다(줄다리기 소켓과 같다).
@MainActor
package final class LiveHillDuelFrameChannel: NSObject, HillDuelFrameChannel {
    package var onEvent: ((HillDuelFrameChannelEvent) -> Void)?

    private let session: URLSession
    private let heartbeatSeconds: TimeInterval
    private var task: URLSessionWebSocketTask?
    private var topic: String?
    private var joinRef: String?
    private var refCounter = 0
    private var pendingHeartbeat = false
    private var heartbeatTask: Task<Void, Never>?
    /// 이 세대의 소켓만 사건을 낼 수 있다 — disconnect 뒤에도 살아 있는 receive 콜백이 다음 판을 흔들지 못하게.
    private var generation = 0

    /// - Returns: 테스트 프로세스면 **nil**(fail-closed).
    package init?(session: URLSession = .shared,
                  heartbeatSeconds: TimeInterval = RealtimeLinkConstants.heartbeatIntervalSeconds,
                  environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard !CheckPanelVisibility.isRunningTests || environment["CHECK_E2E"] == "1" else { return nil }
        self.session = session
        self.heartbeatSeconds = max(1, heartbeatSeconds)
        super.init()
    }

    package func connect(url: URL, apiKey: String, accessToken: String, topic: String) {
        disconnect()
        generation &+= 1
        let currentGeneration = generation
        guard HillDuelFrameWire.isFrameTopic(topic),
              let socketURL = RealtimeFrame.socketURL(projectURL: url, apiKey: apiKey) else {
            emit(.transport(.closed(code: nil)), generation: currentGeneration)
            return
        }
        self.topic = topic
        refCounter = 0
        pendingHeartbeat = false
        let newTask = session.webSocketTask(with: socketURL)
        task = newTask
        newTask.resume()
        emit(.transport(.opened), generation: currentGeneration)

        let ref = nextRef()
        joinRef = ref
        send(RealtimeFrame.join(channel: topic, accessToken: accessToken, isPrivate: true, ref: ref),
             generation: currentGeneration)
        receive(generation: currentGeneration)
        startHeartbeat(generation: currentGeneration)
    }

    package func send(event: String, payload: [String: Any]) {
        guard let topic, let joinRef else { return }
        send(RealtimeFrame.broadcast(channel: topic, event: event, payload: payload, ref: nextRef(), joinRef: joinRef),
             generation: generation)
    }

    package func pushAccessToken(_ token: String) {
        guard let topic, let joinRef else { return }
        send(RealtimeFrame.accessToken(channel: topic, token: token, ref: nextRef(), joinRef: joinRef),
             generation: generation)
    }

    package func disconnect() {
        generation &+= 1
        heartbeatTask?.cancel()
        heartbeatTask = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        topic = nil
        joinRef = nil
        pendingHeartbeat = false
    }

    private func nextRef() -> String {
        refCounter &+= 1
        return String(refCounter)
    }

    private func startHeartbeat(generation: Int) {
        heartbeatTask?.cancel()
        let interval = heartbeatSeconds
        heartbeatTask = Task { @MainActor [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(interval))
                guard let self, !Task.isCancelled, generation == self.generation, self.task != nil else { return }
                if self.pendingHeartbeat {
                    self.emit(.transport(.heartbeatTimedOut), generation: generation)
                    return
                }
                self.pendingHeartbeat = true
                self.send(RealtimeFrame.heartbeat(ref: self.nextRef()), generation: generation)
            }
        }
    }

    private func send(_ text: String, generation: Int) {
        guard let task, generation == self.generation else { return }
        task.send(.string(text)) { [weak self] error in
            guard error != nil else { return }
            Task { @MainActor in self?.emit(.transport(.closed(code: nil)), generation: generation) }
        }
    }

    private func receive(generation: Int) {
        guard let task, generation == self.generation else { return }
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, generation == self.generation else { return }
                switch result {
                case .failure:
                    self.emit(.transport(.closed(code: nil)), generation: generation)
                case .success(let message):
                    let text: String?
                    switch message {
                    case .string(let value): text = value
                    case .data(let data): text = String(data: data, encoding: .utf8)
                    @unknown default: text = nil
                    }
                    if let text, let topic = self.topic,
                       let event = HillDuelFrameWire.event(text: text, topic: topic, joinRef: self.joinRef) {
                        if case .transport(.heartbeatAck) = event { self.pendingHeartbeat = false }
                        self.emit(event, generation: generation)
                    }
                    self.receive(generation: generation)
                }
            }
        }
    }

    private func emit(_ event: HillDuelFrameChannelEvent, generation: Int) {
        guard generation == self.generation else { return }
        onEvent?(event)
    }
}

// MARK: - 프레임 본문

/// 판 방송 한 장(이벤트 `frame`, 형식 버전 1 · 설계서 §9.3) — **표시 전용**. 약 80바이트, 200ms(5 Hz)마다.
///   `v` 1 · `u` 보낸 쪽 프레임 번호(판마다 1 부터 늘기만) · `t` 엔진 걸음(`HillGame.tick`) · `x` · `y` 차체 중심 세계 좌표(cm, 내림) ·
///   `a` 차체 각(한 바퀴 4096칸, 0…4095) · `d` 거리(m, `HillGame.score`) · `st` 0 달림 | 1 넘어짐 멈춤 | 2 연료 끝 | 3 결승.
/// 세계 좌표는 같은 씨앗 · 같은 지형 생성기라 두 기기에서 같은 땅 위의 자리다 — 받은 쪽은 자기 지형 위에 그대로 그린다.
/// 폰 · 안드로이드도 이 변환(`init(game:seq:)`)을 같게 쓴다: x = (cx · 100) >> 24, a = (a & 0xFFFFFF) >> 12.
package struct HillDuelFrame: Equatable, Sendable {
    package static let event = "frame"
    package static let formatVersion = 1
    /// 칸 범위(받는 쪽이 거른다). 걸음은 3분(21,600) + 끝 연출을 넉넉히 덮는다.
    package static let maxTick = 40_000
    package static let maxCentimeters = 2_000_000_000
    package static let angleSteps = 4_096
    package static let maxDistance = 100_000

    package var version: Int
    package var seq: Int
    package var tick: Int
    package var xCentimeters: Int
    package var yCentimeters: Int
    package var angle4096: Int
    package var distance: Int
    package var status: HillGame.DuelStatus

    package init(version: Int = HillDuelFrame.formatVersion, seq: Int, tick: Int, xCentimeters: Int, yCentimeters: Int,
                 angle4096: Int, distance: Int, status: HillGame.DuelStatus) {
        self.version = version
        self.seq = seq
        self.tick = tick
        self.xCentimeters = xCentimeters
        self.yCentimeters = yCentimeters
        self.angle4096 = angle4096
        self.distance = distance
        self.status = status
    }

    /// 지금 판 한 장 → 프레임(보내는 쪽). Q24 m → cm 는 산술 시프트(음수도 내림), 각은 위 12비트.
    package init(game: HillGame, seq: Int) {
        let car = game.car
        self.init(seq: seq, tick: game.tick,
                  xCentimeters: Int((car.cx &* 100) >> 24), yCentimeters: Int((car.cy &* 100) >> 24),
                  angle4096: Int((car.a & HillFixed.turnMask) >> 12), distance: game.score, status: game.duelStatus)
    }

    package var payload: [String: Any] {
        ["v": version, "u": seq, "t": tick, "x": xCentimeters, "y": yCentimeters, "a": angle4096, "d": distance,
         "st": status.rawValue]
    }

    /// 받은 본문 → 프레임. 모양만 본다(모르는 키는 무시 — 운영 realtime 이 `id` 를 덧붙인다).
    package static func decode(payload: [String: Any]) -> Result<HillDuelFrame, HillDuelFrameRejection> {
        guard let version = integer(payload["v"]) else { return .failure(.malformed) }
        guard version == formatVersion else { return .failure(.unknownVersion) }
        guard let seq = integer(payload["u"]), let tick = integer(payload["t"]), let x = integer(payload["x"]),
              let y = integer(payload["y"]), let a = integer(payload["a"]), let d = integer(payload["d"]),
              let st = integer(payload["st"]) else { return .failure(.malformed) }
        guard seq >= 0, (0...maxTick).contains(tick), abs(x) <= maxCentimeters, abs(y) <= maxCentimeters,
              (0..<angleSteps).contains(a), (0...maxDistance).contains(d), let status = HillGame.DuelStatus(rawValue: st)
        else { return .failure(.outOfRange) }
        return .success(HillDuelFrame(version: version, seq: seq, tick: tick, xCentimeters: x, yCentimeters: y, angle4096: a,
                                      distance: d, status: status))
    }

    /// 길건너 · 테트리스 · 줄다리기 프레임과 같은 판정(참거짓 · 소수는 정수가 아니다).
    static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber else { return nil }
        if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
        if CFNumberIsFloatType(number) { return nil }
        return number.intValue
    }
}

package enum HillDuelFrameRejection: Error, Equatable, Sendable {
    /// 칸이 없다 · 타입이 다르다.
    case malformed
    /// `v` 가 1 이 아니다.
    case unknownVersion
    /// 칸 범위 밖(각 · 상태 · 거리 · 걸음).
    case outOfRange
}
