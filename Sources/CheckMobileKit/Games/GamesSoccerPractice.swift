import CheckCore
import Foundation
import Observation

// MARK: - 아잉 박치기 축구 — 폰 연습(컴퓨터 살구 아잉 · 서버 없음 · RULES §3 · 맥 `BumpSoccerPracticeModel` 꼴)
//
// 판 구동은 코어 `BumpSoccerPracticeRun` 그대로다(프레임 → 정수 걸음 · 새 누름은 첫 걸음에만 · 정지 → [이어하기] 3-2-1). 이 모델은 화면 쪽 한 겹:
// 세기 기억(기기에 남는 값은 이것 하나) · 손가락 단추 → 누름 · 장면 내림 / 앱 내림 → 정지 · 결과 단추 1초 잠금 · 골 햅틱 번호.
// 맥과 다른 곳: 키가 아니라 손가락 단추 넷(◀ ▶ 누르고 있기 · 점프 · 차기 닿는 순간 한 번)이고, 정지는 툴바 [일시정지] · 장면 내림이다.

/// 판 아래 단추 넷.
package enum GamesSoccerButton: String, CaseIterable, Hashable, Sendable {
    case left, right, jump, kick

    /// 코어 1:1 스토어는 같은 쪽 두 키를 따로 센다(키 번호) — 손가락 단추는 쪽마다 하나라 고정 번호 하나씩.
    package static let leftCode: UInt16 = 0xF001
    package static let rightCode: UInt16 = 0xF002

    /// 누르고 있기인가(◀ ▶). 점프 · 차기는 닿는 순간 한 번.
    package var isHold: Bool { self == .left || self == .right }
}

@MainActor
@Observable
package final class GamesSoccerPracticeModel {
    package enum Phase: Equatable {
        case playing
        case paused
        case countdown
        case finished
    }

    /// 마지막 세기(맥과 같은 열쇠 — 기기에 남는 값은 이것 하나).
    package static let levelKey = "bumpSoccer.practiceLevel"
    /// 결과가 뜬 뒤 누름을 버리는 시간(RULES §2.7).
    package static let resultLockSeconds: TimeInterval = 1
    /// 프레임 한 번에 넘기는 시간 상한(초 — 구동이 다시 1/30초로 자른다).
    package static let frameGapCap: TimeInterval = 1

    package private(set) var level: BumpSoccerPracticeLevel
    package private(set) var run: BumpSoccerPracticeRun?
    package private(set) var phase: Phase = .playing
    package private(set) var resultUnlocked = false
    /// 골이 날 때마다 1 씩(햅틱 방아쇠 — 넣을 때 · 먹을 때 한 번씩).
    package private(set) var goalSerial = 0

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored package var makeSeed: () -> UInt64 = { UInt64.random(in: 1...UInt64.max) }
    @ObservationIgnored package var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    /// 연습 입구 잠금 까닭(그룹 게임 막기 — 계정의 `blocked_games` 에 'bump_soccer'). nil = 열림. 앱 배선이 1:1 스토어에 잇는다.
    @ObservationIgnored package var lockReason: @MainActor () -> String? = { nil }
    @ObservationIgnored private var lastFrame: Date?
    @ObservationIgnored private var resultShownAt: TimeInterval?
    @ObservationIgnored private var unlockTask: Task<Void, Never>?
    @ObservationIgnored private var lastGoalTick: Int64?
    @ObservationIgnored private(set) var held: Set<GamesSoccerButton> = []

    package init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        level = defaults.string(forKey: Self.levelKey).flatMap(BumpSoccerPracticeLevel.init(rawValue:)) ?? .normal
    }

    // MARK: 읽기

    /// 판이 섰는가(로비가 아니라 판 화면).
    package var isActive: Bool { run != nil }
    /// 화면 꺼짐을 막는가(판 · 3-2-1 동안만).
    package var holdsActivity: Bool { run?.holdsActivity ?? false }
    /// 프레임 루프를 돌려야 하는가.
    package var runsFrameLoop: Bool { run?.runsFrameLoop ?? false }
    /// 결과 단추를 받아도 되는가(뜬 뒤 1초).
    package var acceptsResultButton: Bool {
        guard phase == .finished, let shown = resultShownAt else { return false }
        return uptime() - shown >= Self.resultLockSeconds
    }

    /// 지금 그릴 장면(판이 없으면 nil).
    package var scene: GamesSoccerScene? { run.map(GamesSoccerScene.init(run:)) }

    // MARK: 흐름

    /// 세기를 기억에 적는다(로비 고르기 — 시작은 [연습 시작]).
    package func choose(_ chosen: BumpSoccerPracticeLevel) {
        if level != chosen { level = chosen }
        defaults.set(chosen.rawValue, forKey: Self.levelKey)
    }

    /// 고른 세기로 바로 한 경기.
    package func start(_ chosen: BumpSoccerPracticeLevel? = nil) {
        guard lockReason() == nil else { return }
        choose(chosen ?? level)
        run = BumpSoccerPracticeRun(level: level, seed: makeSeed())
        lastFrame = nil
        resultShownAt = nil
        lastGoalTick = nil
        unlockTask?.cancel()
        if resultUnlocked { resultUnlocked = false }
        held = []
        sync()
    }

    /// 프레임 하나(TimelineView 날짜). 첫 프레임은 0초.
    package func frame(at date: Date) {
        var nanos: Int64 = 0
        if let last = lastFrame {
            let gap = min(max(date.timeIntervalSince(last), 0), Self.frameGapCap)
            nanos = Int64((gap * 1_000_000_000).rounded())
        }
        lastFrame = date
        advance(nanoseconds: nanos)
    }

    /// 흐른 나노초만큼 판을 민다(시험이 직접 부른다). 반환 = 돈 걸음 수.
    @discardableResult
    package func advance(nanoseconds: Int64) -> Int {
        guard var current = run else { return 0 }
        current.setHeld(left: held.contains(.left), right: held.contains(.right))
        let steps = current.advance(nanoseconds: nanoseconds)
        run = current
        sync()
        return steps
    }

    /// 손가락 단추 하나(누름 · 놓음). 점프 · 차기는 누름만 쓴다.
    package func setButton(_ button: GamesSoccerButton, pressed: Bool) {
        guard run != nil else { return }
        if button.isHold {
            if pressed { held.insert(button) } else { held.remove(button) }
            return
        }
        guard pressed else { return }
        mutate { button == .jump ? $0.pressJump() : $0.pressKick() }
    }

    /// 툴바 [일시정지] · [이어하기].
    package func togglePause() {
        if phase == .paused { resume() } else { pause() }
    }

    /// 정지(판 · 3-2-1 에서만 — 정지 · 결과 · 판 없음은 아무것도 안 한다). 장면 내림 · 앱 내림 · 화면 떠남이 부른다.
    package func pause() {
        held = []
        mutate { $0.pause() }
    }

    /// [이어하기] → 3-2-1.
    package func resume() {
        lastFrame = nil
        held = []
        mutate { $0.resume() }
    }

    /// [그만하기] — 묻지 않고 로비로(잃을 것이 없다). 1:1 판이 서면 앱이 부른다(RULES §2.12).
    package func quit() {
        guard run != nil else { return }
        run = nil
        lastFrame = nil
        unlockTask?.cancel()
        resultShownAt = nil
        held = []
        sync()
    }

    /// 결과 [다시 하기](같은 세기). 뜬 뒤 1초 안이면 버린다.
    @discardableResult
    package func again() -> Bool {
        guard acceptsResultButton else { return false }
        start(level)
        return true
    }

    /// 결과 [로비로]. 뜬 뒤 1초 안이면 버린다.
    @discardableResult
    package func toLobby() -> Bool {
        guard acceptsResultButton else { return false }
        quit()
        return true
    }

    /// 눌림을 모두 놓는다(장면 내림 · 앱 내림 — 놓음을 못 받을 수 있는 출구).
    package func releaseAll() {
        held = []
        guard var current = run else { return }
        current.releaseAll()
        if current != run { run = current }
    }

    // MARK: 안쪽

    private func mutate(_ change: (inout BumpSoccerPracticeRun) -> Void) {
        guard var current = run else { return }
        change(&current)
        if current != run { run = current }
        sync()
    }

    /// 굵은 거울 값을 판 값에 맞춘다(바뀐 것만 쓴다 — 같은 값 대입도 관찰자를 깨운다).
    private func sync() {
        let next: Phase
        switch run?.stage {
        case .paused: next = .paused
        case .resuming: next = .countdown
        case .finished: next = .finished
        case .playing, nil: next = .playing
        }
        if next != phase {
            phase = next
            if next == .finished { markResult() }
        }
        if let goal = run?.goalTick, goal != lastGoalTick {
            lastGoalTick = goal
            goalSerial += 1
        }
    }

    private func markResult() {
        held = []
        resultShownAt = uptime()
        if resultUnlocked { resultUnlocked = false }
        unlockTask?.cancel()
        unlockTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.resultLockSeconds))
            guard let self, !Task.isCancelled, self.phase == .finished else { return }
            self.resultUnlocked = true
        }
    }
}
