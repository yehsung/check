import Foundation
import Observation
import OSLog

// 아잉 박치기 축구 1:1 스토어(서버 이름 bump_soccer — 계약 CONTRACT-bump-soccer.md · NET.md · RULES.md).
// 언덕 1:1 스토어(HillDuelStore 0e7a0174 · bb540cd4)의 틀 그대로 — 다섯 규칙 · 문 · 신청 줄 · 초인종 · 멎은 보고 3초 · 문 닫히면 신청
// 표면 숨김 · 다른 기기 판 조회 · App Nap. 판 구동만 다르다: 유령 경주 대신 **되감기 입력 채널**(`BumpSoccerDuelSession` + `LockstepChannel`).
//
//  ① 서버 권위 — 승패 · 루비 · 판 규칙 값(씨앗 · 자리 · 규칙 · D/De/W/Hz)은 서버 state 만. 엔진 · 세션은 그 값으로 만든다(계약 §2).
//  ② 판 시계는 단조 시계(`uptime`). 서버 `start_at_ms` 를 처음 안 순간 `LockstepStartClock` 으로 한 번 굳힌다(걸음 0 = start_at).
//  ③ 늦은 응답 버리기 — 같은 판의 낮은 seq · 끝난 판의 진행 중 응답은 버린다(`applyState`).
//  ④ 판 밖 폴링은 창이 보이고 안 가려졌을 때만(로비 20초 · 보낸 신청 3초). 판 중 조회는 판 루프가 한다.
//  ⑤ 창 밖 표면(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선 · 사이드바 점)은 `visibleInvites` 하나만 읽는다. 문이 닫히면 비어 있다.
//  ⑥ 문(능력 협상) — 서버 `bump_soccer_min_build()` ≤ 이 앱 build 일 때만 `doorOpen`(로비 1:1 칸 · 초인종 조회).
//  ⑦ 문구는 `BumpSoccerDuelText` 한 곳. 그룹 게임 막기 까닭은 공용 GGL 코어(`GameBlockHook` — 앱 조립이 넣는다 · 글은 `GameBlockText`).
//
// 1:1 대결 스토어 다섯 규칙(메모 duel-store-alert-doorbell-rules):
//  1. 말풍선 문 = `isWindowVisible && !isWindowOccluded` — 판 시작 주의(`onAttention`)는 창이 안 보이거나 가려졌을 때만.
//  2. `windowDidShow` 는 열린 채 가려진 창을 다시 부를 때 가림 기록을 지우지 않는다.
//  3. 로비 조회 합치기 `lobbyAgain`(+ 사람 목록을 원한 부름이 하나라도 있으면 그 바퀴는 전체 로비).
//  4. 폴링 걸음의 조회는 `outsidePolling`(취소 밖 Task + .value) + 걸음 사이 가드(보임 · 안 가림 · 취소 안 됨).
//  5. 나르던 작업이 취소돼 로비 조회가 접히면 합쳐진 부름은 `handOffLobby` 로 취소 밖에 넘긴다.

package typealias BumpSoccerDuelStoreHost = GomokuStoreHost

/// 화면 단계.
package nonisolated enum BumpSoccerDuelScreen: Equatable, Sendable {
    case lobby
    /// 수락 뒤 · 핑 · 준비 기다림(시작 시각 없음).
    case waiting
    /// 느린 연결 카드(둘 다 [계속]이어야 시작).
    case slowLink
    case countdown
    case playing
    case finished
}

/// 판 시작 주의(창이 안 보이거나 가려졌을 때만 — 규칙 1).
package nonisolated enum BumpSoccerDuelAttention: Equatable, Sendable { case matchStarted(matchID: String, opponentName: String) }

/// 서버 판 하나(굵은 값 — 프레임마다 안 바뀐다).
package nonisolated struct BumpSoccerDuelMatch: Equatable, Sendable {
    package var id: String
    package var stake: Int = 0
    package var opponentID: String = ""
    package var opponentName: String = BumpSoccerDuelText.someone
    package var opponentCharacter: String?
    package var opponentAvatarURL: String?
    /// 상대 기기(`mac` · `ios` · `android` · `windows` — state `opponent.platform`). 상대 카드의 기기 글자(RULES §2.9). 모르면 nil.
    package var opponentPlatform: String?
    package var seed: Int64?
    package var seat: BumpSoccerSeat?
    package var rules: BumpSoccerDuelRules?
    package var net: BumpSoccerDuelNet?
    package var versionsMatchApp = true
    package var startAtServerMs: Double?
    package var readyDeadlineServerMs: Double?
    package var capAtServerMs: Double?
    package var meReady = false
    package var opponentReady = false
    package var mySeq = 0
    package var slowLink: BumpSoccerDuelSlowLink?
    package var slowLinkOK = false
    package var myAwayLeftMs: Int64?
    package var opponentAwayLeftMs: Int64?
    /// 서버 남은 자리 비움이 앞 답보다 줄었다 = 지금 열린 틈이 서버에서 세어지는 중(가림막 N 을 답 사이에도 줄인다).
    package var myAwayAccruing = false
    package var opponentAwayAccruing = false
    package var meFinalSent = false
    /// 판 상태를 잃은 이 실행(다시 켠 앱)이 `resign(lost_state)` 를 냈다 — 판은 내 쪽에서 끝났고 기권 답 · 결과만 기다린다(계약 §6-9).
    /// 서버 값이 아니라 이 실행의 값이다(스토어 `lostStateResigned` 를 판 값마다 옮겨 싣는다). 가운데 카드는 '결과 확인 중…'(12-08).
    package var lostStateResignSent = false
    package var opponentFinalSent = false
    package var isFinished = false
    package var outcome: BumpSoccerOutcome?
    package var endReason: BumpSoccerEndReason?
    package var endNote: String?
    /// 서버 확정 점수(L · R). 끝난 판의 정본.
    package var goalsL: Int64?
    package var goalsR: Int64?
    package var rubyDelta: Int?
    package var otherDevice = false
    /// 입력 채널 토픽(서버가 켰을 때만 · 이 기기 판일 때만).
    package var frameTopic: String?

    package init(id: String) { self.id = id }

    /// 하늘(두 기기 같게 — 판 씨앗).
    package var backdrop: BumpSoccerBackdrop { BumpSoccerBackdrop.duel(seed: seed ?? 0) }
    package var heartbeatSeconds: Double { Double(net?.heartbeatMs ?? 3_000) / 1_000 }
    package var reportFloorSeconds: Double { Double(net?.reportFloorMs ?? 250) / 1_000 }
    package var awayBudgetSeconds: Double { Double(net?.awayBudgetMs ?? 15_000) / 1_000 }
    /// 끝난 판의 내 골 · 상대 골(서버 값, 자리 기준).
    package var myFinalGoals: Int64? { seat == .right ? goalsR : goalsL }
    package var theirFinalGoals: Int64? { seat == .right ? goalsL : goalsR }
    package var isVoid: Bool { endReason?.isVoid ?? false }
}

/// 확정된 골 하나(골! 연출 — 확정 걸음 뒤에만).
package nonisolated struct BumpSoccerDuelGoalFlash: Equatable, Sendable {
    /// 골 걸음.
    package var tick: Int64
    /// 넣은 자리(화면 기준 — 0 = 나 · 1 = 상대).
    package var screenScorer: Int
    package var own: Bool
}

@MainActor
@Observable
package final class BumpSoccerDuelStore {
    package nonisolated static let logger = Logger(subsystem: "kingcheck", category: "bump-soccer-duel")

    @ObservationIgnored package weak var host: (any BumpSoccerDuelStoreHost)?

    package internal(set) var lobby: BumpSoccerDuelLobbyResponse?
    package internal(set) var match: BumpSoccerDuelMatch?
    package internal(set) var ranking: BumpSoccerDuelRankingResponse?
    package internal(set) var notice: String?
    package internal(set) var isWorking = false
    package internal(set) var updateRequired = false
    package internal(set) var serverMissing = false
    package internal(set) var lobbyLoadFailed = false
    package internal(set) var isWindowVisible = false
    package internal(set) var isWindowOccluded = false
    package internal(set) var connectionTrouble = false
    /// 문(능력 협상 ⑥). 모르면 거짓.
    package internal(set) var doorOpen = false
    /// 서버 시계 − 기기 시계(ms).
    package internal(set) var serverClockOffsetMs: Double = 0
    /// 차단해서 걷어낸 사람(소문자 id — 소유자 `blockHiddenPeerIDs` 의 거울).
    package var hiddenPeerIDs: Set<String> = []
    package var selectedStake: Int = 0

    // 판 화면 굵은 값(바뀔 때만 쓴다 — 캔버스는 `session` 을 TimelineView 틱마다 읽는다).
    package internal(set) var myGoals: Int64 = 0
    package internal(set) var theirGoals: Int64 = 0
    package internal(set) var goalFlash: BumpSoccerDuelGoalFlash?
    /// '연장!' 이 확정된 걸음.
    package internal(set) var goldenTick: Int64?
    package internal(set) var waitLevel: LockstepWaitLevel = .none
    /// 준비에 실은 왕복(ms) — 느린 연결 카드 · 진단.
    package internal(set) var readyRTTMs: Int64?
    /// 내 최종 보고가 나갔다(결과를 기다리는 중).
    package internal(set) var finalSent = false
    /// 결과 단추가 살아났는가(결과가 뜬 뒤 1초 — 판 끝에 누르던 손이 바로 다음 판을 열지 않게 · 연습과 같다).
    package internal(set) var resultUnlocked = false
    /// 느린 연결 카드에서 고른 답(서버에 적히기 전까지 — 단추를 다시 못 누르게 · 보고가 나가 있으면 다음 걸음에 낸다).
    package internal(set) var slowAnswer: Bool?

    // 앱이 잇는 문(CheckApp.wireBumpSoccer).
    @ObservationIgnored package var presentWindow: (() -> Void)?
    @ObservationIgnored package var dismissWindow: (() -> Void)?
    @ObservationIgnored package var onMatchFinished: (() -> Void)?
    @ObservationIgnored package var onInviteArrived: ((BumpSoccerDuelInviteRow) -> Void)?
    @ObservationIgnored package var onMatchStarted: ((BumpSoccerDuelMatch) -> Void)?
    @ObservationIgnored package var onAttention: ((BumpSoccerDuelAttention) -> Void)?
    /// App Nap 붙들기 신호(값이 바뀔 때만).
    @ObservationIgnored package var onHoldingActivityChange: ((Bool) -> Void)?
    /// 〔GGL〕 그룹 게임 잠그기 거절 고리(앱 조립이 넣는다 — `GameBlockHook` · 다른 1:1 스토어와 같은 자리). 없으면 `game_blocked` 글이
    /// 이름 없이 그대로 보인다. 연습(컴퓨터 상대)은 그룹이 막지 않는다(GGL v2).
    package var gameBlockHook: GameBlockHook?
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(앱이 `GameSwitchStore` 값으로 넣는다 — 계약 CONTRACT-game-switch §5).
    /// 켜지면 밖에 보이는 받은 신청이 빈다(`isHiddenBySwitch`). 판 · 관전 · 순위는 막지 않는다.
    package var isSwitchedOff = false
    /// 〔GGL §4-3〕 수락했는데 서버가 `game_blocked`(같은 그룹 사람끼리 — 함께 든 그룹이 박치기 축구를 막음)로 거절한 받은 신청 id(소문자). 서버는 신청을 지우지 않는다
    /// (만료로 사라짐) — 그 카드는 까닭 한 줄(`inviteBlockReason`)을 보이고 [거절]만 남긴다. 상대 쪽 막힘(`target_game_blocked`)은 넣지 않는다.
    package internal(set) var blockedInviteIDs: Set<String> = []
    /// 〔게임 스위치〕 수락했는데 서버가 `game_off` 로 거절한 받은 신청 id(소문자) — 서버는 신청을 지우지 않으므로(만료로 사라짐) 다음 로비가
    /// 되살리지 않게 숨긴다(같은 거절을 되풀이하지 않게). 계정을 바꾸면(`reset`) 지운다.
    package internal(set) var switchedOffInviteIDs: Set<String> = []

    // 시험이 바꾸는 박자 · 시계.
    @ObservationIgnored package var clock: () -> Date = { Date() }
    @ObservationIgnored package var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    @ObservationIgnored package var lobbyPollSeconds: Double = 20
    @ObservationIgnored package var outgoingPollSeconds: Double = 3
    @ObservationIgnored package var pollStepSeconds: Double = 1
    /// 판 루프 박자 — 세션은 프레임 한 번에 최대 4걸음이라 120Hz 걸음을 따라가려면 초당 30번 넘게 불러야 한다.
    @ObservationIgnored package var loopStepSeconds: Double = 1.0 / 120.0
    @ObservationIgnored package var doorRecheckSeconds: Double = 600
    @ObservationIgnored package var frameRetryDelaySeconds: TimeInterval = 1
    /// 문 RPC 이름(⑥). 맥 = `bump_soccer_min_build` · 폰 앱 모델이 `BumpSoccerDuelWire.iosDoorRPC` 로 바꿔 끼운다.
    @ObservationIgnored package var doorRPCName: String = BumpSoccerDuelWire.doorRPC
    /// 신청 · 수락 · 준비 보고에 싣는 기기 이름(`p_platform`). 맥 = `mac` · 폰 = `ios`.
    @ObservationIgnored package var platformName: String = BumpSoccerDuelWire.platform
    @ObservationIgnored package var appBuild: () -> Int? = {
        AppVersionReport.fromInfoDictionary(Bundle.main.infoDictionary)?.build
    }
    /// 입력 채널 소켓 문(시험이 메모리 채널을 끼운다 · 기본은 리얼타임 스위치를 따른다).
    @ObservationIgnored package var makeChannel: @MainActor () -> (any LockstepChannel)? = {
        RealtimeFeature.isEnabled(defaults: .standard) ? LiveLockstepChannel() : nil
    }

    // 판 장부(관찰 대상 아님).
    @ObservationIgnored package internal(set) var session: BumpSoccerDuelSession?
    @ObservationIgnored package internal(set) var startClock: LockstepStartClock?
    @ObservationIgnored package internal(set) var latch = BumpSoccerInputLatch()
    @ObservationIgnored package internal(set) var pinger: LockstepPinger?
    /// 세션이 서기 전에 온 상대 장(시작 직후 상대가 조금 앞선 때) — 세션이 서면 첫 프레임에 넣는다.
    @ObservationIgnored var pendingInbox: [LockstepWireFrame] = []
    @ObservationIgnored var inbox: [LockstepWireFrame] = []
    @ObservationIgnored package internal(set) var effects: [BumpSoccerEffect] = []
    @ObservationIgnored package internal(set) var heldLeftKeys: Set<UInt16> = []
    @ObservationIgnored package internal(set) var heldRightKeys: Set<UInt16> = []
    @ObservationIgnored var loopTask: Task<Void, Never>?
    @ObservationIgnored package internal(set) var reportInFlight = false
    @ObservationIgnored var reportSentUptime: TimeInterval?
    @ObservationIgnored var reportTicket = 0
    @ObservationIgnored var reportInFlightKind: BumpSoccerDuelReportKind?
    @ObservationIgnored var statePollSentUptime: TimeInterval?
    @ObservationIgnored var statePollTicket = 0
    @ObservationIgnored var readySent = false
    @ObservationIgnored package internal(set) var lastSentSeq = 0
    @ObservationIgnored package internal(set) var lastBeatUptime: TimeInterval = -.infinity
    @ObservationIgnored package internal(set) var beatsSent = 0
    @ObservationIgnored var desyncReported = false
    @ObservationIgnored var reportFailures = 0
    @ObservationIgnored var lastPollUptime: TimeInterval = -.infinity
    @ObservationIgnored var lostStateResigned: Set<String> = []
    /// 이번 실행에서 **시작 전**(시작 시각 없음 · 아직 안 옴)으로 본 판. 이 판은 시작 시각을 늦게 알아도(카운트다운 중 네트워크가
    /// 몇 초 멎음) 판 상태를 잃은 것이 아니다 — 상대가 받은 끝을 못 받았으니 걸음 0 부터 다시 보내 준다. 다시 켠 앱만 lost_state 다.
    @ObservationIgnored var preStartSeen: Set<String> = []
    /// 이번 실행에서 세션을 세운 판(세션이 사라진 채 다시 오면 판 상태를 잃은 것이다).
    @ObservationIgnored var sessionStartedIDs: Set<String> = []
    /// 상대가 끝 걸음까지 받았다고 한 때(그 뒤 1초까지만 장을 보낸다).
    @ObservationIgnored var caughtUpUptime: TimeInterval?
    /// 마지막 입력 채널 닫힘(다음 하트비트에 한 번 싣는다 — `p_rt_close`).
    @ObservationIgnored package internal(set) var pendingRTClose: BumpSoccerDuelRTClose?
    @ObservationIgnored var channel: (any LockstepChannel)?
    @ObservationIgnored package internal(set) var frameTopicOpen: String?
    @ObservationIgnored package internal(set) var framesJoined = false
    @ObservationIgnored package internal(set) var frameRetries = 0
    @ObservationIgnored package internal(set) var framesGaveUpToken: String?
    @ObservationIgnored package internal(set) var frameAccessToken: String?
    @ObservationIgnored private var lastHoldingActivity = false
    @ObservationIgnored package internal(set) var resultShownUptime: TimeInterval?
    /// 마지막으로 서버 `away_left_ms` 를 받은 단조 시각(가림막 N 을 답 사이에 줄이는 기준).
    @ObservationIgnored package internal(set) var awayLeftUptime: TimeInterval?
    @ObservationIgnored var resultUnlockTask: Task<Void, Never>?
    @ObservationIgnored var slowAnswerSent = false
    /// 결과가 뜬 뒤 누름을 버리는 시간(초).
    package nonisolated static let resultLockSeconds: TimeInterval = 1

    @ObservationIgnored package internal(set) var resetGeneration = 0
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var pollToken = 0
    @ObservationIgnored private var signalRunning = false
    @ObservationIgnored private var signalAgain = false
    @ObservationIgnored private var lobbyInFlight = false
    @ObservationIgnored private var lobbyAgain = false
    @ObservationIgnored private var lobbyAgainWantsUsers = false
    @ObservationIgnored private var seenInviteIDs: Set<String> = []
    @ObservationIgnored private var finishedSeen: Set<String> = []
    @ObservationIgnored private var startedSeen: Set<String> = []
    @ObservationIgnored var dismissedMatchIDs: Set<String> = []
    @ObservationIgnored private(set) var lastLobbyAt: Date?
    @ObservationIgnored private var lastOutgoingPollAt: Date?
    @ObservationIgnored private var lastDoorCheckAt: Date?
    @ObservationIgnored private var inviteExpiryTask: Task<Void, Never>?
    @ObservationIgnored private var hasClockOffset = false

    package init() {}

    package func attach(host: any BumpSoccerDuelStoreHost) {
        self.host = host
    }

    // MARK: 파생

    package var myUserID: String? { host?.session?.userID.lowercased() }

    /// 받은 신청(창 로비 · 메뉴바 점 · 팝오버 배너 · 말풍선 · 사이드바 점이 모두 이것 하나). 지금 내 판 · 차단한 사람은 뺀다.
    /// **문이 닫혀 있으면 비어 있다**(⑥ · 언덕 bb540cd4).
    /// 〔게임 스위치〕 스위치가 이 게임을 숨기면 비어 있다(`isHiddenBySwitch`) · `game_off` 로 거절된 신청(`switchedOffInviteIDs`)은 뺀다.
    package var visibleInvites: [BumpSoccerDuelInviteRow] {
        guard doorOpen, !isHiddenBySwitch else { return [] }
        let current = match?.id.lowercased()
        return (lobby?.me?.incoming ?? []).filter { row in
            if let current, row.matchId.lowercased() == current { return false }
            if switchedOffInviteIDs.contains(row.matchId.lowercased()) { return false }
            return !hiddenPeerIDs.contains((row.from?.id ?? "").lowercased())
        }
    }
    /// 〔게임 스위치〕 스위치가 지금 이 게임을 숨기는가 — 꺼짐 ∧ 내 판이 흐르지 않음(준비 · 3-2-1 · 판 중 · 결과 기다림 — 다른 기기 판 포함. 연습은 `BumpSoccerPracticeRun` 몫). 받은 신청(배너 · 메뉴바 점 · 말풍선 ·
    /// 사이드바 점 · 창 로비)이 이 값 하나로 빈다. 허브 칸 · 사이드바 문도 이 값으로 거르면 된다(하던 판은 끝까지 — 계약 §5).
    package var isHiddenBySwitch: Bool { isSwitchedOff && !(match.map { !$0.isFinished } ?? false) }
    package var hasIncomingInvite: Bool { !visibleInvites.isEmpty }
    package var outgoing: BumpSoccerDuelInviteRow? { lobby?.me?.outgoing }
    /// 신청할 사람(차단한 사람은 뺀다). 〔GGL §6-1〕 이 게임을 못 하는 사람(`game_blocked`)은 빼지 않고 **맨 뒤**로(서로의 차례는 서버
    /// 그대로 — 안정 정렬). 칸이 없으면(꺼짐 · 옛 서버) 차례가 지금과 같다.
    package var visibleUsers: [BumpSoccerDuelUserRow] {
        let rows = (lobby?.users ?? []).filter { !hiddenPeerIDs.contains($0.id.lowercased()) }
        return rows.filter { !$0.isGameBlocked } + rows.filter(\.isGameBlocked)
    }
    /// 〔GGL §4-3〕 이 받은 신청의 수락이 `game_blocked` 로 거절됐으면 까닭 한 줄(그룹 이름 — 고리가 아직 모르면 이름 없는 글), 아니면 nil.
    /// 화면은 이 값이 있으면 그 카드에 자물쇠 + 까닭을 보이고 [수락]을 빼 [거절]만 남긴다.
    package func inviteBlockReason(_ matchID: String) -> String? {
        guard blockedInviteIDs.contains(matchID.lowercased()) else { return nil }
        return gameBlockHook?.pairReason(GameBlockKey.bumpSoccer) ?? GameBlockText.blockedFallback
    }
    /// 판돈 목록 — 서버 값 그대로(처음 `[0]`). 다툼 잠금이면 0 만.
    package var stakes: [Int] {
        let all = lobby?.stakes ?? [0]
        return lobby?.me?.disputeHold == true ? all.filter { $0 == 0 } : all
    }
    package var estimatedServerNowMs: Double { clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs }
    /// 확성기 배너를 미룬다(카운트다운 · 판 중).
    package var defersMegaphoneBanner: Bool {
        let screen = self.screen
        return screen == .countdown || screen == .playing
    }

    /// App Nap 을 붙들어야 하는가 — **이 기기가 두는** 진행 중 판이 있는 동안(준비 · 3-2-1 · 판 · 결과 기다림).
    package var holdsActivity: Bool {
        guard let match else { return false }
        return !match.isFinished && !match.otherDevice
    }

    func syncHoldingActivity() {
        let holding = holdsActivity
        guard holding != lastHoldingActivity else { return }
        lastHoldingActivity = holding
        onHoldingActivityChange?(holding)
    }

    // MARK: 창

    package func openWindow() {
        presentWindow?()
        windowDidShow()
    }

    /// 창이 실제로 보이기 시작했다. 폴링 시작 · 로비 재조회 · **준비 보고의 문이 열린다**.
    package func windowDidShow() {
        let reshownWhileOccluded = isWindowVisible && isWindowOccluded
        if !isWindowVisible { isWindowVisible = true }
        if !reshownWhileOccluded, isWindowOccluded { isWindowOccluded = false }
        startPolling()
        if match != nil { tick() }
        guard host?.session != nil else { return }
        Task { [weak self] in
            guard let self else { return }
            await self.refreshDoor()
            await self.refreshAll()
        }
        ensureLoop()
    }

    package func windowDidHide() {
        if isWindowVisible { isWindowVisible = false }
        if isWindowOccluded { isWindowOccluded = false }
        releaseKeys()
        stopPolling()
    }

    /// 창을 닫았다 — **닫기는 기권이 아니다**(판은 계속 흐르고 장 · 보고도 간다). 끝난 판은 접는다.
    package func windowDidClose() {
        if isWindowVisible { isWindowVisible = false }
        if isWindowOccluded { isWindowOccluded = false }
        releaseKeys()
        stopPolling()
        if let match, match.isFinished { backToLobby() }
    }

    package func windowOcclusionDidChange(visible: Bool) {
        if isWindowOccluded != !visible { isWindowOccluded = !visible }
        if visible { startPolling() } else { stopPolling() }
    }

    // MARK: 공용 호출

    func perform<T: Sendable>(
        _ operation: @escaping @Sendable (SupabaseWorkService, String) async throws -> T
    ) async -> Result<T, any Error>? {
        guard let host, host.session != nil else { return nil }
        let sessionGeneration = host.sessionGeneration
        let generation = resetGeneration
        let service = host.service
        do {
            let value = try await host.withSessionRetry { session in
                try await operation(service, session.accessToken)
            }
            guard host.sessionGeneration == sessionGeneration, generation == resetGeneration else { return nil }
            return .success(value)
        } catch {
            guard host.sessionGeneration == sessionGeneration, generation == resetGeneration else { return nil }
            if error is CancellationError || (error as? URLError)?.code == .cancelled { return nil }
            if case .cancelled = host.classifyAuthError(error) { return nil }
            return .failure(error)
        }
    }

    func noteFailure(_ error: any Error) {
        if (error as? SupabaseWorkServiceError) == .databaseSchemaMissing {
            serverMissing = true
            doorOpen = false
        }
        notice = BumpSoccerDuelText.checkConnection
    }

    /// 서버 시계 보정 — 판 시계를 굳힌 뒤에는 250ms 넘게 어긋날 때만 다시 잰다.
    func noteServerNow(_ ms: Double?) {
        guard let ms else { return }
        let fresh = ms - clock().timeIntervalSince1970 * 1000
        if !hasClockOffset || abs(fresh - serverClockOffsetMs) > 250 || startClock == nil {
            serverClockOffsetMs = fresh
            hasClockOffset = true
        }
    }

    /// 서버 상태값 → 안내줄 글(한 문). 〔GGL〕 `game_blocked` 글은 이름 붙은 까닭으로 바꾸고 `team_mine` 을 다시 읽게 한다(고리가 없으면 그대로).
    func statusNotice(_ status: BumpSoccerDuelStatus) -> String? {
        let line = BumpSoccerDuelText.status(status)
        return gameBlockHook.map { $0.resolve(line, game: GameBlockKey.bumpSoccer) } ?? line
    }

    /// 상태 → 안내 한 줄(문 닫힘 · 판 번호 다름도 여기서).
    func noteStatus(_ status: BumpSoccerDuelStatus) {
        if status == .unsupportedClient {
            updateRequired = true
            doorOpen = false
        }
        if status == .updateRequired { updateRequired = true }
        if let line = statusNotice(status) {
            notice = line
        } else if status == .ok {
            notice = nil
        }
    }

    @discardableResult
    func handle(_ result: Result<BumpSoccerDuelActionResponse, any Error>?, sentAt: TimeInterval? = nil)
        -> BumpSoccerDuelActionResponse?
    {
        guard let result else { return nil }
        switch result {
        case .failure(let error):
            noteFailure(error)
            return nil
        case .success(let response):
            noteServerNow(response.serverNowMs ?? response.state?.serverNowMs)
            noteStatus(response.status)
            if let state = response.state { applyState(state, sentAt: sentAt) }
            if let ruby = response.state?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
            return response
        }
    }

    func act(_ operation: @escaping @Sendable (SupabaseWorkService, String) async throws -> BumpSoccerDuelActionResponse) async
        -> BumpSoccerDuelActionResponse?
    {
        isWorking = true
        defer { isWorking = false }
        let sentAt = uptime()
        return handle(await perform(operation), sentAt: sentAt)
    }

    // MARK: 문(능력 협상)

    package func refreshDoor(force: Bool = false) async {
        guard host?.session != nil else { return }
        let now = clock()
        if !force, let last = lastDoorCheckAt, now.timeIntervalSince(last) < doorRecheckSeconds { return }
        lastDoorCheckAt = now
        let rpc = doorRPCName
        guard let result = await perform({ service, token in try await service.bumpSoccerMinBuild(accessToken: token, rpc: rpc) }) else {
            return
        }
        switch result {
        case .success(let minBuild):
            let open = appBuild().map { $0 >= minBuild } ?? false
            if doorOpen != open { doorOpen = open }
            if open, serverMissing { serverMissing = false }
        case .failure(let error):
            if (error as? SupabaseWorkServiceError) == .databaseSchemaMissing {
                serverMissing = true
                if doorOpen { doorOpen = false }
            }
        }
    }

    // MARK: 로비

    package func refreshAll() async {
        await loadLobby(users: true)
        if let match, !match.isFinished {
            await refreshState(matchID: match.id)
        }
    }

    package func refreshLobby() async { await loadLobby(users: true) }

    /// 로비를 읽는다(규칙 3 · 5).
    package func loadLobby(users wantsUsers: Bool) async {
        guard host?.session != nil else { return }
        if lobbyInFlight {
            lobbyAgain = true
            if wantsUsers { lobbyAgainWantsUsers = true }
            return
        }
        lobbyInFlight = true
        let generation = resetGeneration
        let sessionGeneration = host?.sessionGeneration
        var handOff = false
        var handOffUsers = false
        defer { if handOff { handOffLobby(users: handOffUsers, generation: generation, sessionGeneration: sessionGeneration) } }
        defer { if generation == resetGeneration { lobbyInFlight = false } }
        var owed = false
        var users = wantsUsers
        repeat {
            if owed { users = lobbyAgainWantsUsers }
            lobbyAgain = false
            lobbyAgainWantsUsers = false
            let full = users
            guard let result = await perform({ service, token in try await service.bumpSoccerLobby(accessToken: token, users: full) })
            else {
                handOff = Task.isCancelled && (owed || lobbyAgain)
                handOffUsers = lobbyAgainWantsUsers || full
                return
            }
            switch result {
            case .failure(let error):
                noteFailure(error)
                if !lobbyLoadFailed { lobbyLoadFailed = true }
            case .success(let response):
                await applyLobby(response, users: full)
            }
            owed = true
        } while lobbyAgain && generation == resetGeneration
    }

    private func handOffLobby(users: Bool, generation: Int, sessionGeneration: Int?) {
        Task { @MainActor [weak self] in
            guard let self, generation == self.resetGeneration, self.host?.sessionGeneration == sessionGeneration,
                  !self.lobbyInFlight else { return }
            await self.loadLobby(users: users)
        }
    }

    /// 로비 응답을 옮긴다. 가벼운 로비(`p_users` false)는 사람 목록 · 전적을 덮지 않는다.
    package func applyLobby(_ response: BumpSoccerDuelLobbyResponse, users: Bool) async {
        lastLobbyAt = clock()
        noteServerNow(response.serverNowMs)
        if response.status == .unsupportedClient {
            updateRequired = true
            doorOpen = false
            return
        }
        guard response.status == .ok else {
            noteStatus(response.status)
            return
        }
        serverMissing = false
        if lobbyLoadFailed { lobbyLoadFailed = false }
        if notice == BumpSoccerDuelText.checkConnection { notice = nil }
        if !response.versionsMatchApp { updateRequired = true }
        var next = response
        if !users, let previous = lobby {
            next.users = previous.users
            next.me?.wins = previous.me?.wins
            next.me?.losses = previous.me?.losses
            next.me?.draws = previous.me?.draws
        }
        lobby = next
        let allowed = stakes
        if !allowed.isEmpty, !allowed.contains(selectedStake) { selectedStake = allowed[0] }
        if let ruby = next.me?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
        pruneExpiredInvites()
        for row in next.me?.incoming ?? [] where seenInviteIDs.insert(row.matchId.lowercased()).inserted {
            if visibleInvites.contains(where: { $0.matchId == row.matchId }) { onInviteArrived?(row) }
        }
        if match == nil || match?.isFinished == true, let active = next.me?.activeMatchId,
           !dismissedMatchIDs.contains(active.lowercased()) {
            await refreshState(matchID: active)
        }
    }

    package func pruneExpiredInvites() {
        inviteExpiryTask?.cancel()
        inviteExpiryTask = nil
        guard var current = lobby, var me = current.me else { return }
        let nowMs = estimatedServerNowMs
        let incoming = me.incoming ?? []
        let alive = incoming.filter { ($0.expiresAtMs ?? .infinity) > nowMs }
        var changed = alive != incoming
        me.incoming = alive
        if let out = me.outgoing, (out.expiresAtMs ?? .infinity) <= nowMs {
            me.outgoing = nil
            changed = true
        }
        if changed {
            current.me = me
            lobby = current
        }
        let deadlines = alive.compactMap(\.expiresAtMs) + [me.outgoing?.expiresAtMs].compactMap { $0 }
        guard let next = deadlines.min() else { return }
        let wait = max(0.05, (next - nowMs) / 1000 + 0.25)
        let generation = resetGeneration
        inviteExpiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, self.resetGeneration == generation else { return }
            self.pruneExpiredInvites()
        }
    }

    /// 팝오버가 열릴 때(로비 박자 스로틀) — 문을 보고, 열려 있으면 가벼운 로비로 받은 신청만 따라잡는다.
    package func refreshLobbyIfStale() {
        guard host?.session != nil else { return }
        if let last = lastLobbyAt, clock().timeIntervalSince(last) <= lobbyPollSeconds { return }
        lastLobbyAt = clock()
        Task { [weak self] in
            guard let self else { return }
            await self.refreshDoor()
            guard self.doorOpen else { return }
            await self.loadLobby(users: false)
        }
    }

    package func loadRanking(scope: String? = nil) async {
        guard let result = await perform({ service, token in try await service.bumpSoccerRanking(accessToken: token, scope: scope) })
        else { return }
        if case .success(let response) = result, response.status == .ok { ranking = response }
    }

    // MARK: 신청

    package func challenge(userID: String) async {
        guard match == nil || match?.isFinished == true else { return }
        let stake = selectedStake
        let platform = platformName
        let response = await act { service, token in
            try await service.bumpSoccerChallenge(accessToken: token, opponentID: userID, stake: stake, platform: platform)
        }
        if let stakes = response?.stakes, response?.status == .disputeHold || response?.status == .pairHold || response?.status == .invalid,
           !stakes.isEmpty, !stakes.contains(selectedStake) {
            selectedStake = stakes[0]
        }
        if response?.status == .ok { await loadLobby(users: false) }
    }

    package func cancelChallenge() async {
        guard let id = outgoing?.matchId else { return }
        _ = await act { service, token in try await service.bumpSoccerCancel(accessToken: token, matchID: id) }
        await loadLobby(users: false)
    }

    /// 받은 신청 수락 · 거절. 수락이면 창을 연다(배너 · 말풍선 경로도 이것 하나).
    package func respond(matchID: String, accept: Bool) async {
        let platform = platformName
        let response = await act { service, token in
            try await service.bumpSoccerRespond(accessToken: token, matchID: matchID, accept: accept, platform: platform)
        }
        if accept, response?.status == .ok { openWindow() }
        // 〔GGL §4-3 · v2〕 같은 그룹 사람끼리라 수락이 거절됐다 — 그 카드는 까닭 + [거절]만(서버는 신청을 지우지 않는다).
        if accept, response?.status == .gameBlocked { blockedInviteIDs.insert(matchID.lowercased()) }
        // 〔게임 스위치〕 꺼진 게임이라 수락이 거절됐다 — 그 카드를 숨긴다(서버는 신청을 지우지 않는다 · 다시 읽기는 안내줄 고리).
        if accept, response?.status == .gameOff { switchedOffInviteIDs.insert(matchID.lowercased()) }
        await loadLobby(users: false)
    }

    // MARK: 판

    package func refreshState(matchID: String? = nil) async {
        guard let id = matchID ?? match?.id else { return }
        let sentAt = uptime()
        guard let result = await perform({ service, token in try await service.bumpSoccerState(accessToken: token, matchID: id) })
        else { return }
        switch result {
        case .failure(let error):
            noteFailure(error)
        case .success(let response):
            noteServerNow(response.state?.serverNowMs ?? response.serverNowMs)
            if response.status == .notFound, match?.id == id.lowercased() { clearMatch(); return }
            if let state = response.state { applyState(state, sentAt: sentAt) }
            if let ruby = response.state?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
        }
    }

    package enum ApplyOutcome: Equatable, Sendable { case applied, ignored }

    /// 서버 state 적용(③). 닫힌 신청 · 보낸 신청(pending)은 판으로 받지 않는다. `sentAt` = 그 요청을 낸 단조 시각(시작 시계 왕복).
    @discardableResult
    package func applyState(_ state: BumpSoccerDuelState, sentAt: TimeInterval? = nil) -> ApplyOutcome {
        let id = state.matchId.lowercased()
        guard !dismissedMatchIDs.contains(id) else { return .ignored }
        if state.isPending || state.isClosedInvite {
            if match?.id == id, state.isClosedInvite { clearMatch() }
            return .ignored
        }
        if let current = match, current.id == id {
            if current.isFinished, !state.isFinished { return .ignored }
            if (state.me?.seq ?? 0) < current.mySeq, !state.isFinished { return .ignored }
        } else if let current = match, !current.isFinished, !state.isFinished, !state.isActive {
            return .ignored
        }
        let previous = match?.id == id ? match : nil
        if previous == nil { resetRun() }
        let myID = myUserID
        var next = BumpSoccerDuelMatch(id: id)
        next.stake = state.stake ?? previous?.stake ?? 0
        next.opponentID = (state.opponent?.id ?? previous?.opponentID ?? "").lowercased()
        next.opponentName = state.opponent?.name ?? previous?.opponentName ?? BumpSoccerDuelText.someone
        next.opponentCharacter = state.opponent?.character ?? previous?.opponentCharacter
        next.opponentAvatarURL = state.opponent?.avatarUrl ?? previous?.opponentAvatarURL
        next.opponentPlatform = state.opponent?.platform ?? previous?.opponentPlatform
        next.seed = state.seed ?? previous?.seed
        next.seat = state.seat(myID: myID) ?? previous?.seat
        next.rules = state.rules ?? previous?.rules
        next.net = state.net ?? previous?.net
        next.versionsMatchApp = state.versionsMatchApp
        next.startAtServerMs = state.startAtMs ?? previous?.startAtServerMs
        next.readyDeadlineServerMs = state.readyDeadlineMs
        next.capAtServerMs = state.capAtMs
        next.meReady = state.me?.ready ?? false
        next.opponentReady = state.opponent?.ready ?? false
        next.mySeq = max(state.me?.seq ?? 0, previous?.mySeq ?? 0)
        next.slowLink = state.slowLink
        next.slowLinkOK = state.slowLinkOk ?? false
        next.myAwayLeftMs = state.me?.awayLeftMs
        next.opponentAwayLeftMs = state.opponent?.awayLeftMs
        next.myAwayAccruing = Self.awayAccruing(new: next.myAwayLeftMs, old: previous?.myAwayLeftMs)
        next.opponentAwayAccruing = Self.awayAccruing(new: next.opponentAwayLeftMs, old: previous?.opponentAwayLeftMs)
        if next.myAwayLeftMs != nil || next.opponentAwayLeftMs != nil { awayLeftUptime = uptime() }
        next.meFinalSent = state.me?.finalSent ?? false
        next.lostStateResignSent = lostStateResigned.contains(id)
        next.opponentFinalSent = state.opponent?.finalSent ?? false
        next.isFinished = state.isFinished
        next.otherDevice = state.isOtherDevice
        next.frameTopic = state.isOtherDevice ? nil : state.frames?.activeTopic
        next.goalsL = state.goalsL
        next.goalsR = state.goalsR
        if state.isFinished {
            let reason = BumpSoccerEndReason(server: state.endReason)
            next.endReason = reason
            next.endNote = state.endNote
            next.outcome = Self.outcome(result: state.result, winner: state.winner, myID: myID)
            if let outcome = next.outcome, !reason.isVoid, reason != .noShow {
                next.rubyDelta = outcome == .win ? next.stake : (outcome == .loss ? -next.stake : 0)
            } else {
                next.rubyDelta = 0
            }
        }
        match = next
        if state.isActive, !next.otherDevice {
            if pinger == nil, let seat = next.seat { pinger = LockstepPinger(side: seat.side) }
            startSessionIfReady(state: state, sentAt: sentAt)
        }
        if state.isActive, !startedSeen.contains(id) {
            startedSeen.insert(id)
            let windowWasCurrent = isWindowVisible && !isWindowOccluded
            onMatchStarted?(next)
            if !windowWasCurrent { onAttention?(.matchStarted(matchID: id, opponentName: next.opponentName)) }
        }
        if state.isFinished {
            closeFrames()
            releaseKeys()
            if previous?.isFinished != true { markResult() }
            if previous?.isFinished != true, finishedSeen.insert(id).inserted, !(next.endReason?.isVoid ?? false),
               next.endReason != .noShow {
                onMatchFinished?()
            }
        } else {
            // 계약 §5 "`frames` 가 null 이 되면 판 채널을 닫는다"(되돌리기 · 다른 기기). 접어 둔 채널도 서버가 한 번 끄면 풀린다.
            if next.frameTopic == nil {
                if frameTopicOpen != nil { closeFrames() } else { clearFramesGiveUp() }
            }
            openFramesIfNeeded()
            ensureLoop()
        }
        syncHoldingActivity()
        return .applied
    }

    /// 세션을 세운다 — 진행 중 · 이 기기 판 · 시작 시각 · 규칙 · 통신 값 · 자리가 다 왔을 때 한 번.
    /// 판 도중 다시 켜진 앱(시작이 `lostStateGraceSeconds` 넘게 지났는데 세션이 없음)은 판 상태를 잃었으니 곧바로
    /// `resign(lost_state)`(계약 §6-9) — 걸음 0 부터 다시 굴리면 상대와 어긋나 판이 멈춘 채 무효가 된다. 갈래는 `lateStart`.
    func startSessionIfReady(state: BumpSoccerDuelState, sentAt: TimeInterval?) {
        guard let match, !match.isFinished, !match.otherDevice else { return }
        let serverNow = state.serverNowMs ?? estimatedServerNowMs
        if state.startAtMs.map({ serverNow <= $0 }) ?? true { preStartSeen.insert(match.id) }
        guard session == nil, let startMs = state.startAtMs, let seat = match.seat else { return }
        switch Self.lateStart(sinceStartMs: serverNow - startMs, sawPreStart: preStartSeen.contains(match.id),
                              hadSession: sessionStartedIDs.contains(match.id), finalSent: match.meFinalSent) {
        case .start:
            break
        case .waitResult:
            return
        case .resign:
            if lostStateResigned.insert(match.id).inserted {
                Self.logger.notice("lost state — resign lost_state")
                Task { [weak self] in await self?.resign(reason: "lost_state") }
            }
            // 기권 답을 기다리는 동안 가운데 카드는 '곧 시작해요'가 아니라 결과 기다림이다(12-08 · 세 기기 같은 글).
            if self.match?.lostStateResignSent == false { self.match?.lostStateResignSent = true }
            return
        }
        guard match.versionsMatchApp, let rules = match.rules?.engineRules, let config = match.net?.lockstepConfig else {
            updateRequired = true
            notice = BumpSoccerDuelText.updateRequired
            return
        }
        let now = uptime()
        let roundTrip = sentAt.map { max(0, now - $0) } ?? 0
        startClock = LockstepStartClock(startAtMs: Int64(startMs), serverNowMs: Int64(serverNow), receivedAt: now, roundTrip: roundTrip)
        session = BumpSoccerLockstep.session(seat: seat, rules: rules, config: config)
        sessionStartedIDs.insert(match.id)
        session?.setLink(up: framesJoined, at: startClock?.seconds(localNow: now) ?? 0)
        inbox = pendingInbox
        pendingInbox = []
    }

    /// 세션 없는 진행 판에 시작 시각이 왔을 때 — 세운다 · 결과만 기다린다 · 기권(lost_state).
    package enum LateStart: Equatable, Sendable { case start, waitResult, resign }

    /// 순수 판정(시험이 값으로 잰다).
    ///  · 내 최종 보고가 이미 서버에 있음(`me.final_sent`) → **결과만 기다린다**. 판은 내 쪽에서 끝났고 결과는 서버가 낸다(계약 §6-6
    ///    "final 뒤에는 finished 까지 state 폴링"). 여기서 기권하면 서버는 판정이 아직이라 곧바로 상대 승 `resign` 으로 닫는다 —
    ///    이긴 판을 넘긴다. 세션도 세우지 않는다(걸음 0 부터 다시 굴리면 어긋남 깃발로 판을 무효로 만들 수 있다).
    ///  · 이번 실행에서 시작 전부터 본 판(세션을 세운 적 없음) → 늦게 알아도 **세운다**. 같은 실행이라 판 상태를 잃지 않았고,
    ///    상대는 내 받은 끝(핑의 [0, 0])을 못 받았으니 걸음 0 부터 다시 보내 준다. 여기서 기권하면 카운트다운 중 네트워크가 몇 초
    ///    멎은 것만으로 '앱이 다시 켜져 이번 판은 졌어요'가 뜬다.
    ///  · 그 밖(다시 켜진 앱 · 이번 실행의 세션을 잃음) → 시작 뒤 여유를 넘었으면 기권, 아니면 세운다.
    package nonisolated static func lateStart(sinceStartMs: Double, sawPreStart: Bool, hadSession: Bool,
                                              finalSent: Bool) -> LateStart {
        if finalSent { return .waitResult }
        if sawPreStart, !hadSession { return .start }
        return sinceStartMs > lostStateGraceSeconds * 1_000 ? .resign : .start
    }

    /// 서버 남은 자리 비움이 줄고 있는가(앞 답보다 작다 — 서버 식은 틈이 4초를 넘은 뒤부터 1초에 1초씩 센다).
    nonisolated static func awayAccruing(new: Int64?, old: Int64?) -> Bool {
        guard let new, let old else { return false }
        return new < old
    }

    /// 판 도중 다시 켜진 앱으로 보는 시작 뒤 여유(초).
    package nonisolated static let lostStateGraceSeconds: Double = 5

    nonisolated static func outcome(result: String?, winner: String?, myID: String?) -> BumpSoccerOutcome? {
        guard let result else { return nil }
        if result == "draw" { return .draw }
        guard let winner, let myID else { return nil }
        return winner.lowercased() == myID ? .win : .loss
    }

    /// 점수를 모르는가 — 판은 시작됐는데 이 실행에 판 세션이 없다(내 최종 보고 뒤 다시 켠 앱 · 판 도중 다시 켜져 기권한 앱 · 다른 기기 판).
    /// 화면은 점수판 · 시계 · 옆 카드 골 자리 · 결과 카드 점수를 '—' 로 둔다(12-07 K5 — '0:0 · 1:00' 은 틀린 말이다).
    ///  · 끝난 판은 서버 점수가 있으면 안다(두 보고대로 정산한 판 — 점수판은 서버 점수 · 시계만 '—'). 무효 · 기권 · 자리 비움 패는
    ///    서버 점수가 없어 '—' 다(검토 12-07: 다시 켠 앱이 결과를 받으면 점수판이 '0:0 · 1:00' 으로 돌아갔다).
    ///  · 시작 전에 끝난 판(준비 안 함 · 느린 연결 — 시작 시각 없음)은 0:0 이 맞다.
    ///  · 진행 판은 시작 시각이 있는데 세션이 없으면 모른다(12-08 · 검토: 다시 켠 앱이 결과를 기다리는 동안 — lost_state 기권 답을
    ///    기다리는 몇 초 포함 — 점수판이 '0:0 · 1:00' 이었다). 세션은 시작 시각을 받은 그 state 적용 안에서 바로 서니(`startSessionIfReady`),
    ///    시작 시각 + 세션 없음은 결과 기다림 · 기권 답 기다림 · 다른 기기 판 · 판 번호 다름(판을 못 굴림)뿐이다.
    package var scoreUnknown: Bool {
        guard let match, session == nil else { return false }
        if match.isFinished { return match.startAtServerMs != nil && match.myFinalGoals == nil }
        return match.meFinalSent || match.startAtServerMs != nil
    }

    /// 기권 단추를 켜는가 — 끝난 판 · 다른 기기 판 · **내 최종 보고 뒤**(이 실행이 냈든 앞 실행이 냈든 — 서버 `me.final_sent`)는 끈다.
    /// 다시 켠 앱이 `lost_state` 기권 답을 기다리는 동안(`lostStateResignSent`)도 끈다 — 가운데 카드가 '결과 확인 중…'인 동안
    /// 켜진 [기권]은 이미 낸 기권을 한 번 더 내는 단추다(12-08 · 세 기기 같은 규칙 · `BumpSoccerDuelText.awaitsResult` 와 같은 값).
    package var canResign: Bool {
        guard let match, !match.isFinished, !match.otherDevice else { return false }
        return !finalSent && !BumpSoccerDuelText.awaitsResult(match)
    }

    /// 기권(판 중 · 카운트다운 · 느린 연결 대기 중에도 된다). `reason` = nil 또는 `lost_state`.
    /// 내 최종 보고가 서버에 있으면 내지 않는다 — 판정 전 기권은 곧바로 상대 승으로 닫혀 내 보고(이겼을 수도 있다)를 덮는다.
    package func resign(reason: String? = nil) async {
        guard let match, !match.isFinished, !finalSent, !match.meFinalSent else { return }
        let id = match.id
        _ = await act { service, token in try await service.bumpSoccerResign(accessToken: token, matchID: id, reason: reason) }
    }

    /// 느린 연결 카드의 [계속] · [그만두기]. 한 번만(서버에 적히면 카드가 상대 답을 기다린다). 보고가 나가 있으면 다음 걸음에 낸다.
    package func answerSlowLink(continuePlay: Bool) {
        guard let match, !match.isFinished, match.slowLink != nil, match.slowLink?.me == nil, slowAnswer == nil else { return }
        slowAnswer = continuePlay
        slowAnswerSent = false
        sendSlowAnswerIfNeeded()
    }

    func sendSlowAnswerIfNeeded() {
        guard let answer = slowAnswer, !slowAnswerSent, !reportInFlight, let match, !match.isFinished else { return }
        slowAnswerSent = true
        sendReport(answer ? .slowOK : .slowNo)
    }

    /// 결과 카드 [로비로](뜬 뒤 1초 안이면 버린다).
    @discardableResult
    package func leaveResult() -> Bool {
        guard acceptsResultButton else { return false }
        backToLobby()
        return true
    }

    /// 결과 단추를 받아도 되는가(뜬 뒤 1초).
    package var acceptsResultButton: Bool {
        guard let match, match.isFinished, let shown = resultShownUptime else { return false }
        return uptime() - shown >= Self.resultLockSeconds
    }

    func markResult() {
        resultShownUptime = uptime()
        if resultUnlocked { resultUnlocked = false }
        resultUnlockTask?.cancel()
        let generation = resetGeneration
        resultUnlockTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.resultLockSeconds))
            guard !Task.isCancelled, let self, self.resetGeneration == generation, self.match?.isFinished == true else { return }
            self.resultUnlocked = true
        }
    }

    /// 끝난 판 화면 → 로비.
    package func backToLobby() {
        if let match { dismissedMatchIDs.insert(match.id) }
        clearMatch()
        Task { [weak self] in await self?.loadLobby(users: true) }
    }

    /// 끝난 판 → 같은 상대에게 다시 신청(로비로 돌아가며).
    package func rematch() async {
        guard let match, match.isFinished, acceptsResultButton else { return }
        let opponent = match.opponentID
        backToLobby()
        guard !opponent.isEmpty else { return }
        await challenge(userID: opponent)
    }

    func clearMatch() {
        loopTask?.cancel()
        loopTask = nil
        closeFrames()
        match = nil
        resetRun()
        connectionTrouble = false
        syncHoldingActivity()
    }

    /// 판 하나의 장부를 비운다(새 판 · 판 접기).
    func resetRun() {
        session = nil
        startClock = nil
        latch = BumpSoccerInputLatch()
        pinger = nil
        pendingInbox = []
        inbox = []
        effects = []
        heldLeftKeys = []
        heldRightKeys = []
        reportTicket &+= 1
        reportInFlight = false
        reportSentUptime = nil
        reportInFlightKind = nil
        statePollTicket &+= 1
        statePollSentUptime = nil
        readySent = false
        lastSentSeq = 0
        lastBeatUptime = -.infinity
        beatsSent = 0
        desyncReported = false
        reportFailures = 0
        lastPollUptime = -.infinity
        pendingRTClose = nil
        caughtUpUptime = nil
        if myGoals != 0 { myGoals = 0 }
        if theirGoals != 0 { theirGoals = 0 }
        if goalFlash != nil { goalFlash = nil }
        if goldenTick != nil { goldenTick = nil }
        if waitLevel != .none { waitLevel = .none }
        if readyRTTMs != nil { readyRTTMs = nil }
        if finalSent { finalSent = false }
        if resultUnlocked { resultUnlocked = false }
        if slowAnswer != nil { slowAnswer = nil }
        slowAnswerSent = false
        resultShownUptime = nil
        awayLeftUptime = nil
        resultUnlockTask?.cancel()
        resultUnlockTask = nil
        connectionTrouble = false
        closeFrames()
    }

    // MARK: 초인종 · 폴링

    /// 실시간 'bump_soccer' 신호 — 조회 한 번(겹친 신호는 끝난 뒤 한 번 더).
    package func handleSignal() {
        guard host?.session != nil else { return }
        if signalRunning { signalAgain = true; return }
        signalRunning = true
        Task { [weak self] in
            guard let self else { return }
            repeat {
                self.signalAgain = false
                if let match = self.match, !match.isFinished {
                    await self.refreshState()
                }
                if self.doorOpen || self.match != nil || self.isWindowVisible {
                    await self.loadLobby(users: self.isWindowVisible)
                }
                if let id = self.lobby?.me?.outgoing?.matchId, self.match == nil || self.match?.isFinished == true {
                    await self.refreshState(matchID: id)
                }
            } while self.signalAgain
            self.signalRunning = false
        }
    }

    package func realtimeDidJoin() {
        guard host?.session != nil else { return }
        Task { [weak self] in
            await self?.refreshDoor()
            self?.handleSignal()
        }
    }
    package func systemDidWake() { handleSignal() }

    package func startPolling() {
        guard pollTask == nil, isWindowVisible, !isWindowOccluded else { return }
        pollToken &+= 1
        let token = pollToken
        pollTask = Task { @MainActor [weak self] in
            while true {
                let step = self?.pollStepSeconds ?? 1
                try? await Task.sleep(for: .seconds(step))
                guard let self else { return }
                guard !Task.isCancelled, token == self.pollToken, self.isWindowVisible, !self.isWindowOccluded else {
                    if token == self.pollToken { self.pollTask = nil }
                    return
                }
                await self.pollTick(at: self.clock())
            }
        }
    }

    package func stopPolling() {
        pollToken &+= 1
        pollTask?.cancel()
        pollTask = nil
    }

    private func outsidePolling(_ body: @escaping @MainActor (BumpSoccerDuelStore) async -> Void) async {
        await Task { @MainActor [weak self] in
            guard let self else { return }
            await body(self)
        }.value
    }

    /// 판 밖 폴링 한 걸음(규칙 4) — 보낸 신청이 있으면 3초마다 그 판, 로비를 보고 있으면 20초마다 로비.
    package func pollTick(at now: Date) async {
        guard isWindowVisible, !isWindowOccluded, host?.session != nil else { return }
        if let match, !match.isFinished { return }
        if let out = outgoing, lastOutgoingPollAt.map({ now.timeIntervalSince($0) >= outgoingPollSeconds }) ?? true {
            lastOutgoingPollAt = now
            let id = out.matchId
            await outsidePolling { await $0.refreshState(matchID: id) }
        }
        guard isWindowVisible, !isWindowOccluded, !Task.isCancelled else { return }
        if match == nil || match?.isFinished == true,
           lastLobbyAt.map({ now.timeIntervalSince($0) >= lobbyPollSeconds }) ?? true {
            await outsidePolling { await $0.loadLobby(users: true) }
        }
    }

    /// 로그아웃 · 계정 바꿈. **배선 값**(시계 · 주기 · UI 문)은 건드리지 않는다.
    package func reset() {
        resetGeneration += 1
        stopPolling()
        inviteExpiryTask?.cancel()
        inviteExpiryTask = nil
        clearMatch()
        releaseKeys()
        lobby = nil
        ranking = nil
        notice = nil
        isWorking = false
        updateRequired = false
        serverMissing = false
        lobbyLoadFailed = false
        doorOpen = false
        lobbyInFlight = false
        lobbyAgain = false
        lobbyAgainWantsUsers = false
        signalRunning = false
        signalAgain = false
        seenInviteIDs = []
        blockedInviteIDs = []
        switchedOffInviteIDs = []
        finishedSeen = []
        startedSeen = []
        dismissedMatchIDs = []
        lostStateResigned = []
        preStartSeen = []
        sessionStartedIDs = []
        lastLobbyAt = nil
        lastOutgoingPollAt = nil
        lastDoorCheckAt = nil
        hasClockOffset = false
        selectedStake = 0
    }
}
