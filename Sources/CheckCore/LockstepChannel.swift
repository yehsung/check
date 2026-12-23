import Foundation

// MARK: - 되감기 입력 채널(둘째 소켓) — 추상화 · 해석 · 메모리 구현
//
// 정본: NET §3.6 · CONTRACT-bump-soccer §7. 토픽 `ls:<게임>:<판 uuid 소문자>` · 이벤트 `in` · 조인 `private:true` ·
// `broadcast.self:false` · `broadcast.ack:false`(`RealtimeFrame.join` 그대로). `poke:` 에는 싣지 않는다. REST 보내기는 없다.
//
// ── 이 파일의 세 층(길건너 `CrossyDuelFrameChannel` 과 같은 꼴) ──
//   · `LockstepChannel`        — 화면 · 스토어가 보는 유일한 추상화. 결과는 `onEvent` 로만 온다(반환 없음).
//   · `LockstepChannelWire`    — 들어온 텍스트 한 건 → 사건(순수). 라이브 소켓과 메모리 구현이 같은 해석을 쓴다.
//   · `MemoryLockstepHub/Channel` — 시험 · 모의용 메모리 소켓. 보낸 장을 **Phoenix 봉투 글자로** 만들어 상대 쪽에서 같은 해석으로 푼다.
// 라이브 소켓(`URLSessionWebSocketTask` — 테스트 프로세스에서는 nil)은 맥 1:1 화면 갈래가 이 프로토콜 위에 붙인다
// (`LiveCrossyDuelFrameChannel` 꼴: 25초 하트비트 · 세대 번호 · 토픽 검사 · 실패 시 `.closed`).

/// 입력 채널에서 올라오는 사건.
package enum LockstepChannelEvent: Equatable, Sendable {
    /// 소켓 · 채널 사건(열림 · join · 거절 · 닫힘 · 하트비트).
    case transport(RealtimeTransportEvent)
    /// 모양을 통과한 상대 장 한 장(누가 · 어느 걸음인지는 세션이 본다).
    case frame(LockstepWireFrame)
    /// 우리 토픽의 `in` 이었지만 모양이 깨졌다(로그용 — 아무것도 바꾸지 않는다).
    case rejected(LockstepWireRejection)
}

/// 되감기 입력 소켓의 **유일한** 추상화. 모든 메서드가 부수효과 명령이고 반환이 없다(`RealtimeTransport` 와 같은 규칙).
@MainActor
package protocol LockstepChannel: AnyObject {
    var onEvent: ((LockstepChannelEvent) -> Void)? { get set }
    /// 이 토픽으로 private join 을 연다(이미 열려 있으면 닫고 새로 연다). `LockstepTopic.isValid` 가 아니면 열지 않고 `.closed` 를 낸다.
    func connect(url: URL, apiKey: String, accessToken: String, topic: String)
    /// join 된 채널에 장 한 장(`in`). 열려 있지 않으면 버린다(`ack:false` — 성공 여부는 모른다. 다음 장이 다시 싣는다).
    func send(_ frame: LockstepWireFrame)
    /// 판 중 세션 토큰이 바뀌었다(안 보내면 만료 때 채널이 닫힌다).
    func pushAccessToken(_ token: String)
    func disconnect()
}

/// 토픽 글자. 서버 `ls_frame_allowed` 가 대문자 uuid · 꼬리 붙은 토픽 · 다른 게임 글자를 거절하므로 여기서도 같은 모양만 만든다.
package enum LockstepTopic {
    package static let prefix = "ls:"

    /// `ls:<game>:<uuid 소문자>`. game 은 소문자 · 숫자 · `_` 만, uuid 는 36자 꼴이어야 한다.
    package static func make(game: String, matchID: String) -> String? {
        guard isGame(game), let id = UUID(uuidString: matchID) else { return nil }
        return "\(prefix)\(game):\(id.uuidString.lowercased())"
    }

    /// 열어도 되는 토픽인가(게임을 주면 그 게임만).
    package static func isValid(_ topic: String, game: String? = nil) -> Bool {
        guard topic.hasPrefix(prefix) else { return false }
        let rest = topic.dropFirst(prefix.count)
        let parts = rest.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, isGame(String(parts[0])) else { return false }
        if let game, String(parts[0]) != game { return false }
        let id = String(parts[1])
        guard id.count == 36, id == id.lowercased(), let uuid = UUID(uuidString: id) else { return false }
        return uuid.uuidString.lowercased() == id
    }

    private static func isGame(_ g: String) -> Bool {
        !g.isEmpty && g.count <= 32 && g.unicodeScalars.allSatisfy { ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x30 && $0.value <= 0x39) || $0 == "_" }
    }
}

/// 들어온 텍스트 한 건 → 사건(순수).
package enum LockstepChannelWire {
    /// - Returns: 우리 토픽의 `in` → `.frame`/`.rejected`, 그 밖의 broadcast → nil, 조인 응답 · 오류 · 닫힘 · 하트비트 응답 → `.transport`.
    package static func event(text: String, topic: String, joinRef: String?,
                              wireVersion: Int64 = LockstepWireFrame.version) -> LockstepChannelEvent? {
        if let broadcast = RealtimeFrame.decodeBroadcastPayload(text: text, channel: topic) {
            guard broadcast.event == LockstepWireFrame.event else { return nil }
            switch LockstepWire.decode(payload: broadcast.payload, wireVersion: wireVersion) {
            case .success(let frame): return .frame(frame)
            case .failure(let why): return .rejected(why)
            }
        }
        guard let event = RealtimeFrame.decode(text: text, channel: topic, joinRef: joinRef) else { return nil }
        if case .broadcast = event { return nil }
        return .transport(event)
    }

    /// 보낼 Phoenix 글자(라이브 소켓 · 메모리 구현 공용).
    package static func outgoingText(_ frame: LockstepWireFrame, topic: String, ref: String, joinRef: String) -> String {
        RealtimeFrame.broadcast(channel: topic, event: LockstepWireFrame.event, payload: LockstepWire.payload(frame), ref: ref,
                                joinRef: joinRef)
    }
}

// MARK: - 메모리 구현(시험 · 모의)

/// 메모리 '서버'. 같은 토픽에 붙은 **다른** 채널에게만 건넨다(`self:false`). 건넴은 `deliver` 를 부를 때만 — 시험이 순서 · 잃음을 쥔다.
@MainActor
package final class MemoryLockstepHub {
    package struct Envelope: Equatable, Sendable {
        package let from: Int
        package let topic: String
        package let text: String
    }

    private var members: [Int: (topic: String, channel: MemoryLockstepChannel)] = [:]
    private var nextID = 0
    /// 아직 안 건넨 글자(보낸 순서).
    package private(set) var inFlight: [Envelope] = []
    /// 건넨 글자 수 · 받을 사람이 없어 사라진 수.
    package private(set) var delivered = 0
    package private(set) var orphaned = 0

    package init() {}

    func join(_ channel: MemoryLockstepChannel, topic: String) -> Int {
        nextID += 1
        members[nextID] = (topic, channel)
        return nextID
    }

    func leave(_ id: Int) { members[id] = nil }

    func post(from id: Int, topic: String, text: String) {
        inFlight.append(Envelope(from: id, topic: topic, text: text))
    }

    /// 날고 있는 글자를 건넨다. `keep` 가 false 인 글자는 버린다(잃음). `limit` 만큼만(없으면 전부).
    package func deliver(limit: Int? = nil, keep: (Envelope) -> Bool = { _ in true }) {
        let n = min(limit ?? inFlight.count, inFlight.count)
        let batch = Array(inFlight.prefix(n))
        inFlight.removeFirst(n)
        for env in batch where keep(env) {
            var got = false
            for (id, m) in members where id != env.from && m.topic == env.topic {
                m.channel.incoming(env.text)
                got = true
            }
            if got { delivered += 1 } else { orphaned += 1 }
        }
    }

    /// 날고 있는 글자 순서를 바꾼다(시험 — 뒤바뀐 도착).
    package func reorderInFlight(_ order: [Int]) {
        precondition(order.sorted() == Array(inFlight.indices), "순서표가 날고 있는 글자와 맞지 않는다")
        inFlight = order.map { inFlight[$0] }
    }
}

/// 메모리 채널 하나. 보내기는 Phoenix broadcast 글자를 만들어 허브에 싣고, 받기는 `LockstepChannelWire.event` 로 푼다.
@MainActor
package final class MemoryLockstepChannel: LockstepChannel {
    package var onEvent: ((LockstepChannelEvent) -> Void)?
    private let hub: MemoryLockstepHub
    private var memberID: Int?
    private var topic: String?
    private var joinRef: String?
    private var refCounter = 0
    /// 마지막으로 받은 토큰(시험 확인용).
    package private(set) var lastToken: String?
    package private(set) var sentCount = 0

    /// 받는 장 판(축구 1 · 탱크 2).
    package let wireVersion: Int64

    package init(hub: MemoryLockstepHub, wireVersion: Int64 = LockstepWireFrame.version) {
        self.hub = hub
        self.wireVersion = wireVersion
    }

    package var isJoined: Bool { memberID != nil }

    package func connect(url: URL, apiKey: String, accessToken: String, topic: String) {
        disconnect()
        guard LockstepTopic.isValid(topic) else {
            onEvent?(.transport(.closed(code: nil)))
            return
        }
        lastToken = accessToken
        self.topic = topic
        refCounter = 1
        joinRef = "1"
        onEvent?(.transport(.opened))
        memberID = hub.join(self, topic: topic)
        onEvent?(.transport(.joined))
    }

    package func send(_ frame: LockstepWireFrame) {
        guard let memberID, let topic, let joinRef else { return }
        refCounter += 1
        hub.post(from: memberID, topic: topic,
                 text: LockstepChannelWire.outgoingText(frame, topic: topic, ref: String(refCounter), joinRef: joinRef))
        sentCount += 1
    }

    package func pushAccessToken(_ token: String) { lastToken = token }

    package func disconnect() {
        if let memberID { hub.leave(memberID) }
        memberID = nil
        topic = nil
        joinRef = nil
    }

    /// 허브가 건넨 글자 → 사건.
    func incoming(_ text: String) {
        guard let topic, let event = LockstepChannelWire.event(text: text, topic: topic, joinRef: joinRef, wireVersion: wireVersion)
        else { return }
        onEvent?(event)
    }
}
