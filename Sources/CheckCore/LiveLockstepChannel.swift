import Foundation

// 되감기 입력 채널의 **진짜 소켓**(계약 CONTRACT-bump-soccer §7 · NET §3.6). 언덕 1:1 `LiveHillDuelFrameChannel`(← 길건너
// `LiveCrossyDuelFrameChannel`)을 베꼈고, 바꾼 것은 사건 타입(`LockstepChannelEvent`) · 토픽 검사(`LockstepTopic.isValid`) ·
// 보내는 글자(`LockstepChannelWire.outgoingText`)뿐이다.
//
// ── 지키는 것 ──
//  ① 조인은 언제나 `private:true` · `broadcast.self:false` · `broadcast.ack:false`(`RealtimeFrame.join` 그대로).
//  ② `ls:<게임>:<uuid 소문자>` 가 아닌 토픽은 열지 않는다(`poke:` 에 싣지 않는다 · 꼬리 쌍점 별명 토픽도 거절).
//  ③ REST 보내기는 없다. ④ 승패는 서버 최종 보고만 — 장은 입력만 나른다.
//  ⑤ 25초 하트비트 · 답 없이 다음 하트비트가 오면 `.heartbeatTimedOut` · 보내기 · 받기 실패는 `.closed`.
//  ⑥ **세대 번호** — `disconnect`/`connect` 뒤에 살아 있는 옛 receive 콜백이 다음 판을 흔들지 못하게.
//  ⑦ 받은 글자는 **받은 순서대로** 메인 액터에서 낸다 — `receive` 는 한 번에 하나만 걸어 두고(앞 글자를 다 낸 뒤 다음을 건다)
//     콜백마다 `Task { @MainActor }` 를 띄우지 않고 메인 큐에 차례로 싣는다(되감기 세션은 장 순서가 바뀌어도 맞지만, 메아리 · 받은 끝
//     표본이 뒤섞이지 않게).

@MainActor
package final class LiveLockstepChannel: NSObject, LockstepChannel {
    package var onEvent: ((LockstepChannelEvent) -> Void)?

    private let session: URLSession
    private let heartbeatSeconds: TimeInterval
    /// 열어도 되는 게임 글자(nil 이면 아무 게임 — 토픽 꼴만 본다).
    private let game: String?
    private var task: URLSessionWebSocketTask?
    private var topic: String?
    private var joinRef: String?
    private var refCounter = 0
    private var pendingHeartbeat = false
    private var heartbeatTask: Task<Void, Never>?
    private var generation = 0

    /// - Returns: 테스트 프로세스면 **nil**(fail-closed — `CHECK_E2E=1` 만 예외).
    /// 받는 장 판(축구 1 · 탱크 2 — `TankDuelLockstep.game` 이면 2).
    package let wireVersion: Int64

    package init?(game: String? = BumpSoccerLockstep.game, session: URLSession = .shared,
                  heartbeatSeconds: TimeInterval = RealtimeLinkConstants.heartbeatIntervalSeconds,
                  environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard !CheckPanelVisibility.isRunningTests || environment["CHECK_E2E"] == "1" else { return nil }
        wireVersion = game == TankDuelLockstep.game ? LockstepWireFrame.wideVersion : LockstepWireFrame.version
        self.session = session
        self.heartbeatSeconds = max(1, heartbeatSeconds)
        self.game = game
        super.init()
    }

    package var currentGeneration: Int { generation }

    package func connect(url: URL, apiKey: String, accessToken: String, topic: String) {
        disconnect()
        generation &+= 1
        let current = generation
        guard LockstepTopic.isValid(topic, game: game),
              let socketURL = RealtimeFrame.socketURL(projectURL: url, apiKey: apiKey) else {
            emit(.transport(.closed(code: nil)), generation: current)
            return
        }
        self.topic = topic
        refCounter = 0
        pendingHeartbeat = false
        let newTask = session.webSocketTask(with: socketURL)
        task = newTask
        newTask.resume()
        emit(.transport(.opened), generation: current)
        let ref = nextRef()
        joinRef = ref
        sendText(RealtimeFrame.join(channel: topic, accessToken: accessToken, isPrivate: true, ref: ref), generation: current)
        receive(generation: current)
        startHeartbeat(generation: current)
    }

    package func send(_ frame: LockstepWireFrame) {
        guard let topic, let joinRef else { return }
        sendText(LockstepChannelWire.outgoingText(frame, topic: topic, ref: nextRef(), joinRef: joinRef), generation: generation)
    }

    package func pushAccessToken(_ token: String) {
        guard let topic, let joinRef else { return }
        sendText(RealtimeFrame.accessToken(channel: topic, token: token, ref: nextRef(), joinRef: joinRef), generation: generation)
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
                self.sendText(RealtimeFrame.heartbeat(ref: self.nextRef()), generation: generation)
            }
        }
    }

    private func sendText(_ text: String, generation: Int) {
        guard let task, generation == self.generation else { return }
        task.send(.string(text)) { [weak self] error in
            guard error != nil else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.emit(.transport(.closed(code: nil)), generation: generation) }
            }
        }
    }

    /// 한 번에 하나만 걸어 둔다 — 받은 글자를 메인 큐에서 낸 **뒤에** 다음 receive 를 건다(받은 순서 지킴).
    private func receive(generation: Int) {
        guard let task, generation == self.generation else { return }
        task.receive { [weak self] result in
            let text: String?
            var failed = false
            switch result {
            case .failure:
                failed = true
                text = nil
            case .success(let message):
                switch message {
                case .string(let value): text = value
                case .data(let data): text = String(data: data, encoding: .utf8)
                @unknown default: text = nil
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, generation == self.generation else { return }
                    if failed {
                        self.emit(.transport(.closed(code: nil)), generation: generation)
                        return
                    }
                    self.deliver(text, generation: generation)
                    self.receive(generation: generation)
                }
            }
        }
    }

    /// 받은 글자 하나 → 사건(하트비트 응답이면 기다림을 푼다).
    func deliver(_ text: String?, generation: Int) {
        guard let text, let topic,
              let event = LockstepChannelWire.event(text: text, topic: topic, joinRef: joinRef, wireVersion: wireVersion) else { return }
        if case .transport(.heartbeatAck) = event { pendingHeartbeat = false }
        emit(event, generation: generation)
    }

    private func emit(_ event: LockstepChannelEvent, generation: Int) {
        guard generation == self.generation else { return }
        onEvent?(event)
    }
}
