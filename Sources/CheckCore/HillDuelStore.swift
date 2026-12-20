import Foundation
import Observation
import OSLog

// 아잉 언덕 드라이브 1:1 유령 경주 스토어(내부 이름 hill_duel — 계약 CONTRACT-hill-duel.md · 설계서 §9).
// 줄다리기 스토어(TugStore)의 틀에 길건너 스토어(CrossyDuelStore)의 다섯 규칙을 그대로 넣었다.
//
//  ① 서버 권위 — 승패 · 루비 · 판 규칙 값(씨앗 · 결승 · 판 길이)은 서버 state 만. 내 차는 내 엔진(`HillGame` .duel), 상대는
//     방송 프레임(표시 전용 유령)과 state 의 `opponent.dist_m`.
//  ② 판 시계는 **단조 시계**(`uptime`). 서버 `start_at_ms` 를 처음 안 순간 한 번 단조 시각으로 굳힌다. 출발은 그 시각의
//     `action()` 뿐이다 — 3-2-1 동안 누른 페달은 엔진이 저장만 했다가 첫 걸음부터 듣는다.
//  ③ 늦은 응답 버리기 — 같은 판의 낮은 seq · 끝난 판의 진행 중 응답은 버린다(`applyState`).
//  ④ 판 밖 폴링은 창이 보이고 안 가려졌을 때만(로비 20초 · 보낸 신청 3초). 판 중 조회는 보고 응답이 대신한다.
//     초인종('hill_duel')은 조회 한 번(겹치면 끝난 뒤 한 번 더).
//  ⑤ 창 밖 표면(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선 · 사이드바 점)은 `visibleInvites` 하나만 읽는다. 만료는 스토어 타이머가 걷는다.
//  ⑥ 문(능력 협상) — 서버 `hill_duel_min_build()` 가 이 앱 build 이하일 때만 `doorOpen`. 닫혀 있으면 입구(사이드바 줄)를 안 세우고
//     팝오버 · 초인종 조회도 하지 않는다.
//  ⑦ 문구는 `HillDuelNoticeText` 한 곳.
//
// 1:1 대결 스토어 다섯 규칙(메모 duel-store-alert-doorbell-rules):
//  1. 말풍선 문 = `isWindowVisible && !isWindowOccluded` — 판 시작 주의(`onAttention`)는 창이 안 보이거나 가려졌을 때만.
//  2. `windowDidShow` 는 열린 채 가려진 창을 다시 부를 때 가림 기록을 지우지 않는다.
//  3. 로비 조회 합치기 `lobbyAgain`(+ 사람 목록을 원한 부름이 하나라도 있으면 그 바퀴는 전체 로비).
//  4. 폴링 걸음의 조회는 `outsidePolling`(취소 밖 Task + .value) + 걸음 사이 가드(보임 · 안 가림 · 취소 안 됨).
//  5. 나르던 작업이 취소돼 로비 조회가 접히면 합쳐진 부름은 `handOffLobby` 로 취소 밖에 넘긴다.

package typealias HillDuelStoreHost = GomokuStoreHost

/// 화면 단계.
package nonisolated enum HillDuelScreen: Equatable, Sendable { case lobby, waiting, countdown, playing, finished }

package nonisolated enum HillDuelOutcome: Equatable, Sendable { case win, loss, draw }

/// 판 시작 주의(창이 안 보이거나 가려졌을 때만 — 규칙 1).
package nonisolated enum HillDuelAttention: Equatable, Sendable { case matchStarted(matchID: String, opponentName: String) }

/// 서버 판 하나 — 화면은 `snapshot(at:)` 으로 읽는다.
package nonisolated struct HillDuelMatch: Equatable, Sendable {
    package var id: String
    package var stake: Int
    package var opponentID: String
    package var opponentName: String
    package var opponentCharacter: String?
    package var opponentAvatarURL: String?
    package var seed: UInt64?
    package var goalM: Int
    package var limitS: Int
    /// 판 행의 판 번호가 이 앱 엔진과 같은가(다르면 출발하지 않는다 — 서버가 수락 때 막으므로 드물다).
    package var versionsMatchApp: Bool
    /// 서버 시각(ms). 시작 전 nil.
    package var startAtServerMs: Double?
    package var endAtServerMs: Double?
    package var readyDeadlineServerMs: Double?
    /// 판이 끝난 서버 시각(ms — `finished_at_ms`, 없으면 끝난 판을 처음 받은 응답의 `server_now_ms`). 끝나기 전 nil.
    /// 결과 카드 뒤 남은 시간은 이 시각의 판 시계로 선다(12-07 결정 H3 · G1).
    package var finishedAtServerMs: Double?
    package var meReady: Bool
    package var opponentReady: Bool
    /// 서버가 아는 내 seq · 거리.
    package var mySeq: Int
    package var myServerDist: Int
    package var myServerOut: Bool
    package var myServerGoal: Bool
    package var opponentServerDist: Int
    /// 서버에 굳은 상대 끝(goal_at · out_at). 서버에서 한 번 서면 안 지워진다 — 같은 판이면 앞 값을 들고 간다(늦게 온 옛 state 가 끄지 않게).
    package var opponentGoal: Bool
    package var opponentOut: Bool
    package var reportMs: Int
    package var checkpointMs: Int
    package var frameMs: Int
    package var isFinished: Bool
    package var outcome: HillDuelOutcome?
    package var endReason: HillDuelEndReason?
    package var finalMe: Int?
    package var finalOpponent: Int?
    package var rubyDelta: Int?
    package var otherDevice: Bool
    /// 방송 토픽(서버가 켰을 때만).
    package var frameTopic: String?

    package init(id: String, stake: Int = 0, opponentID: String, opponentName: String, opponentCharacter: String? = nil,
                 opponentAvatarURL: String? = nil, seed: UInt64? = nil, goalM: Int = 1_000, limitS: Int = 180,
                 versionsMatchApp: Bool = true, startAtServerMs: Double? = nil, endAtServerMs: Double? = nil,
                 readyDeadlineServerMs: Double? = nil, finishedAtServerMs: Double? = nil, meReady: Bool = false, opponentReady: Bool = false, mySeq: Int = 0,
                 myServerDist: Int = 0, myServerOut: Bool = false, myServerGoal: Bool = false, opponentServerDist: Int = 0,
                 opponentGoal: Bool = false, opponentOut: Bool = false, reportMs: Int = 1_000, checkpointMs: Int = 3_000,
                 frameMs: Int = 200, isFinished: Bool = false, outcome: HillDuelOutcome? = nil, endReason: HillDuelEndReason? = nil,
                 finalMe: Int? = nil, finalOpponent: Int? = nil, rubyDelta: Int? = nil, otherDevice: Bool = false,
                 frameTopic: String? = nil) {
        self.id = id
        self.stake = stake
        self.opponentID = opponentID
        self.opponentName = opponentName
        self.opponentCharacter = opponentCharacter
        self.opponentAvatarURL = opponentAvatarURL
        self.seed = seed
        self.goalM = goalM
        self.limitS = limitS
        self.versionsMatchApp = versionsMatchApp
        self.startAtServerMs = startAtServerMs
        self.endAtServerMs = endAtServerMs
        self.readyDeadlineServerMs = readyDeadlineServerMs
        self.finishedAtServerMs = finishedAtServerMs
        self.meReady = meReady
        self.opponentReady = opponentReady
        self.mySeq = mySeq
        self.myServerDist = myServerDist
        self.myServerOut = myServerOut
        self.myServerGoal = myServerGoal
        self.opponentServerDist = opponentServerDist
        self.opponentGoal = opponentGoal
        self.opponentOut = opponentOut
        self.reportMs = reportMs
        self.checkpointMs = checkpointMs
        self.frameMs = frameMs
        self.isFinished = isFinished
        self.outcome = outcome
        self.endReason = endReason
        self.finalMe = finalMe
        self.finalOpponent = finalOpponent
        self.rubyDelta = rubyDelta
        self.otherDevice = otherDevice
        self.frameTopic = frameTopic
    }

    /// 판 길이(걸음) — 엔진 `.duel(limitTicks:)`.
    package var limitTicks: Int { limitS * HillGame.stepsPerSecond }
}

/// 화면 한 장(TimelineView 틱마다).
package nonisolated struct HillDuelSnapshot: Equatable, Sendable {
    package var screen: HillDuelScreen
    /// 카운트다운 남은 초(카운트다운 아니면 nil).
    package var countdown: Double?
    /// 남은 초 — **판 시계**(12-07 결정 H3): 엔진 걸음이 아니라 서버 출발 시각 + 판 길이(서버 시계로 맞춘 단조 시각 `startUptime`).
    /// 그래서 다시 켠 판 · 내 판이 먼저 끝난 판(결승 · 커피 끝)에서도 상대가 달리는 동안 실제 남은 시간이 흐른다. 출발 전은 판 길이 그대로,
    /// 끝난 판은 판이 끝난 서버 시각의 판 시계로 선다(G1 — 3분 끝이면 0). 출발 시각을 모르면 nil(화면은 3:00).
    package var remainingSeconds: Int?
    package var myDistance: Int
    package var opponentDistance: Int
    package var goal: Int
    package var myStatus: HillGame.DuelStatus
    package var opponentStatus: HillGame.DuelStatus?
    /// 내 넘어짐 멈춤 남은 초(올림 — 멈춤 아니면 nil).
    package var respawnSeconds: Int?
    package var myCrashes: Int
    package var opponentCrashes: Int
    /// 내 판은 끝났고(결승 · 커피 끝 · 3분) 서버 결과를 기다린다.
    package var waitingForResult: Bool
    /// 유령이 있다(프레임을 한 장이라도 받았다).
    package var hasGhost: Bool
    /// 프레임이 1초 넘게 안 온다 — 유령 흐리게 + '연결 확인 중'. 상대 판이 끝났으면(결승 · 커피 끝 · 3분 끝) 거짓(방송이 멎는 것이 정상).
    package var ghostStale: Bool
    /// 다시 켠 앱의 내 판이 **다시 켠 자리에서 멈췄다**(12-07 결정 G2) — 다시 켠 엔진이 따라잡는 사이(다시 켠 순간 앞)에 커피가 떨어졌다.
    /// 출발 30초(커피 한 통)가 지난 판에서 앱을 다시 켜면 늘 이렇다(새 엔진은 출발선에서 손 뗀 채 구른다 — 엔진을 이어 붙일 수 없다).
    /// 규칙은 그대로(커피 끝 `p_out` · 서버 거리 그대로)이고 **글만** 바뀐다: 끝 알약 · 결과 까닭이 '커피가 떨어졌어요' 대신
    /// `HillDuelNoticeText.relaunchStopped`. 다시 켠 판인지는 스토어의 '다시 켬' 표시(`HillDuelStore.resumedAtTick`)로 가른다 —
    /// 내 판이 이미 끝난 뒤(서버에 내 커피 끝 · 결승) 다시 켠 앱은 아니다(커피 글 그대로).
    package var stoppedByRelaunch: Bool = false
    /// 다시 켠 앱이 **3분이 지난 뒤**(판정을 기다리는 사이) 켜졌다(12-07 결정 H4) — 내 판은 다시 켜기 전에 3분으로 끝났다.
    /// 다시 켠 엔진이 따라잡다 커피가 떨어져도 끝 알약은 '다시 켬'(`stoppedByRelaunch`) · 커피 글이 아니라 3분 끝 글
    /// (`HillDuelNoticeText.endLine(_:)`). 이때 `stoppedByRelaunch` 는 거짓이다.
    package var relaunchedAfterTimeUp: Bool = false

    /// 나 − 상대(m). 양수면 내가 앞.
    package var gap: Int { myDistance - opponentDistance }
}

@MainActor
@Observable
package final class HillDuelStore {
    package nonisolated static let logger = Logger(subsystem: "kingcheck", category: "hill-duel")

    @ObservationIgnored package weak var host: (any HillDuelStoreHost)?

    package internal(set) var lobby: HillDuelLobbyResponse?
    package internal(set) var match: HillDuelMatch?
    package internal(set) var ranking: HillDuelRankingResponse?
    package internal(set) var notice: String?
    package internal(set) var isWorking = false
    package internal(set) var updateRequired = false
    package internal(set) var serverMissing = false
    package internal(set) var lobbyLoadFailed = false
    package internal(set) var isWindowVisible = false
    package internal(set) var isWindowOccluded = false
    package internal(set) var connectionTrouble = false
    /// 문(능력 협상 ⑥). 서버 `hill_duel_min_build()` ≤ 이 앱 build 일 때만 참. 모르면 거짓(입구를 세우지 않는다).
    package internal(set) var doorOpen = false
    /// 서버 시계 − 기기 시계(ms).
    package internal(set) var serverClockOffsetMs: Double = 0
    /// 차단해서 걷어낸 사람(소문자 id — 소유자 `blockHiddenPeerIDs` 의 거울).
    package var hiddenPeerIDs: Set<String> = []
    package var selectedStake: Int = 3

    // 앱이 잇는 문(CheckApp.wireHillDuel).
    @ObservationIgnored package var presentWindow: (() -> Void)?
    @ObservationIgnored package var dismissWindow: (() -> Void)?
    @ObservationIgnored package var onMatchFinished: (() -> Void)?
    /// 〔GGL〕 그룹 게임 잠그기 거절 고리(앱 조립이 넣는다 — `GameBlockHook`). 없으면 `game_blocked` 글이 이름 없이 그대로 보인다.
    package var gameBlockHook: GameBlockHook?
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(앱이 `GameSwitchStore` 값으로 넣는다 — 계약 CONTRACT-game-switch §5).
    /// 켜지면 밖에 보이는 받은 신청이 빈다(`isHiddenBySwitch`). 판 · 관전 · 순위는 막지 않는다.
    package var isSwitchedOff = false
    /// 〔GGL §4-3〕 수락했는데 서버가 `game_blocked`(같은 그룹 사람끼리 — 함께 든 그룹이 언덕을 막음)로 거절한 받은 신청 id(소문자). 서버는 신청을 지우지 않는다(만료로 사라짐) —
    /// 그 카드는 까닭 한 줄(`inviteBlockReason`)을 보이고 [거절]만 남긴다. 상대 쪽 막힘(`target_game_blocked`)은 넣지 않는다(안내줄 한 줄로 끝).
    package internal(set) var blockedInviteIDs: Set<String> = []
    /// 〔게임 스위치〕 수락했는데 서버가 `game_off` 로 거절한 받은 신청 id(소문자) — 서버는 신청을 지우지 않으므로(만료로 사라짐) 다음 로비가
    /// 되살리지 않게 숨긴다(같은 거절을 되풀이하지 않게). 계정을 바꾸면(`reset`) 지운다.
    package internal(set) var switchedOffInviteIDs: Set<String> = []
    @ObservationIgnored package var onInviteArrived: ((HillDuelInviteRow) -> Void)?
    @ObservationIgnored package var onMatchStarted: ((HillDuelMatch) -> Void)?
    /// 판 시작 주의 — 창이 안 보이거나 가려졌을 때만 부른다(규칙 1).
    @ObservationIgnored package var onAttention: ((HillDuelAttention) -> Void)?

    // 시험이 바꾸는 박자 · 시계.
    @ObservationIgnored package var clock: () -> Date = { Date() }
    @ObservationIgnored package var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    @ObservationIgnored package var lobbyPollSeconds: Double = 20
    @ObservationIgnored package var outgoingPollSeconds: Double = 3
    @ObservationIgnored package var pollStepSeconds: Double = 1
    @ObservationIgnored package var loopStepSeconds: Double = 0.02
    @ObservationIgnored package var doorRecheckSeconds: Double = 600
    /// 문 RPC 이름(능력 협상 ⑥). 맥은 기본값(`hill_duel_min_build`), 폰 앱 모델은 `HillDuelWire.iosDoorRPC` 로 바꿔 끼운다 —
    /// 서버가 기기마다 문을 따로 둔다(계약 §11). 폰이 맥 문을 읽으면 맥 build 숫자와 아이폰 build 를 견주게 된다.
    @ObservationIgnored package var doorRPCName: String = HillDuelWire.doorRPC
    /// 이 앱 build(문 비교). 못 읽으면 nil → 문은 닫힘.
    @ObservationIgnored package var appBuild: () -> Int? = {
        AppVersionReport.fromInfoDictionary(Bundle.main.infoDictionary)?.build
    }
    /// 방송 소켓 문(시험이 스텁을 끼운다 · 기본은 리얼타임 스위치를 따른다).
    @ObservationIgnored package var makeFrameChannel: @MainActor () -> (any HillDuelFrameChannel)? = {
        RealtimeFeature.isEnabled(defaults: .standard) ? LiveHillDuelFrameChannel() : nil
    }

    // 판 장부(관찰 대상 아님 — 화면은 snapshot · game 으로 읽는다).
    /// 내 엔진(판 행의 씨앗 · 결승 · 판 길이로 만든다). 서버 판이 없으면 nil.
    @ObservationIgnored package internal(set) var game: HillGame?
    /// 상대 유령.
    @ObservationIgnored package internal(set) var ghost = HillDuelGhost()
    /// 판 시작의 단조 시각(초). 처음 안 순간 굳힌다.
    @ObservationIgnored package internal(set) var startUptime: TimeInterval?
    /// 출발 뒤 엔진에 먹인 시간(1/120,000초 단위).
    @ObservationIgnored package internal(set) var fedUnits = 0
    /// '다시 켬' 표시(12-07 결정 G2) — 이 엔진은 **다시 켠 앱**이 만들었다: 엔진을 만드는 순간 서버엔 내 보고가 있는데(`me.seq > 0` ·
    /// 첫 보고가 준비) 이 앱은 이 판에 아직 하나도 안 냈고(`lastSentSeq == 0` — 보고 번호를 `me.seq + 1` 부터 잇는 앱과 같은 사실)
    /// **내 판이 서버에서 아직 안 끝났다**(내 결승 · 커피 끝 없음). 처음 판을 받은 앱은 엔진을 먼저 만들고 그 뒤에 준비를 낸다.
    /// 내 판이 이미 끝난 뒤(앞 앱이 커피 끝 · 결승을 적었다) 다시 켠 앱은 다시 켠 자리에서 멈춘 판이 아니다 — 커피는 정말 떨어졌다
    /// (안드로이드 `resumedRun` 과 같은 뜻 · 12-07 애플 검토). 값은 그 순간이 출발 뒤 몇 걸음인가(서버 시계 `server_now_ms − start_at_ms` ·
    /// 출발 전이면 0). 다시 켠 판이 아니면 nil. 판을 비우면(`resetRun`) 지운다.
    /// 다시 켠 엔진이 이 걸음 안(따라잡는 사이)에 커피가 떨어지면 '다시 켠 자리에서 멈춘 판'이다(`HillDuelSnapshot.stoppedByRelaunch`).
    @ObservationIgnored package internal(set) var resumedAtTick: Int?
    @ObservationIgnored package internal(set) var gasHeld = false
    @ObservationIgnored package internal(set) var brakeHeld = false
    @ObservationIgnored var loopTask: Task<Void, Never>?
    @ObservationIgnored package internal(set) var reportInFlight = false
    /// 나가 있는 보고를 낸 단조 시각 — `reportStallSeconds` 넘게 답이 없으면 버리고 새로 낸다(길건너 · 테트리스 꼴).
    @ObservationIgnored var reportSentUptime: TimeInterval?
    /// 보고 표 — 버린 보고 · 접은 판 보고의 늦은 답이 지금 나가 있는 보고의 자리를 풀지 못하게.
    @ObservationIgnored var reportTicket = 0
    /// 나가 있는 보고가 준비(첫 보고)인가 — 버리면 준비를 다시 낸다.
    @ObservationIgnored var reportInFlightIsReady = false
    /// 판 루프가 낸 state 조회의 단조 시각 · 표(조회가 멎어도 1초마다 쌓이지 않게 — 멎은 지 3초가 지나면 새로 낸다).
    @ObservationIgnored var statePollSentUptime: TimeInterval?
    @ObservationIgnored var statePollTicket = 0
    @ObservationIgnored var readySent = false
    @ObservationIgnored package internal(set) var lastSentSeq = 0
    @ObservationIgnored package internal(set) var lastReportUptime: TimeInterval = -.infinity
    @ObservationIgnored var endReportSent = false
    @ObservationIgnored var reportFailures = 0
    @ObservationIgnored var lastFinalPollUptime: TimeInterval = -.infinity
    @ObservationIgnored package internal(set) var frameSeq = 0
    @ObservationIgnored var lastFrameUptime: TimeInterval = -.infinity
    @ObservationIgnored var endedUptime: TimeInterval?
    @ObservationIgnored var frameChannel: (any HillDuelFrameChannel)?
    @ObservationIgnored package internal(set) var frameTopicOpen: String?
    @ObservationIgnored package internal(set) var framesJoined = false
    /// 잇단 방송 실패 수(붙으면 0 으로 — '세 번까지'는 잇달아 끊긴 수다).
    @ObservationIgnored package internal(set) var frameRetries = 0
    /// 방송을 접은 토큰 — nil 이 아니면 이 판에서 같은 토큰으로 방송을 다시 열지 않는다(정책 거절 · 잇단 실패 세 번). 거절 뒤에도 보고
    /// 응답마다 `applyState` 가 `openFramesIfNeeded` 를 불러 1초마다 소켓을 다시 붙였다 거절당하던 길을 막는다(12-07 안드로이드 검토 ·
    /// 맥 · 아이폰도 같은 자리). 로그인 토큰이 바뀌거나 · 서버가 방송을 껐다 켜거나(frames null) · 새 판이면 풀린다.
    @ObservationIgnored package internal(set) var framesGaveUpToken: String?
    /// 끊긴 방송을 다시 여는 데 기다리는 시간(초). 시험이 줄인다.
    @ObservationIgnored package var frameRetryDelaySeconds: TimeInterval = 1
    /// 방송 채널을 연(또는 마지막으로 밀어 넣은) 세션 토큰 — 판 중 토큰이 바뀌면 `pushFrameTokenIfChanged`.
    @ObservationIgnored package internal(set) var frameAccessToken: String?
    /// App Nap 붙들기 신호(맥 `HillDuelActivityHold` — 길건너 `onHoldingActivityChange` 꼴). 값이 바뀔 때만 부른다.
    @ObservationIgnored package var onHoldingActivityChange: ((Bool) -> Void)?
    @ObservationIgnored private var lastHoldingActivity = false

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
    @ObservationIgnored private var dismissedMatchIDs: Set<String> = []
    @ObservationIgnored private(set) var lastLobbyAt: Date?
    @ObservationIgnored private var lastOutgoingPollAt: Date?
    @ObservationIgnored private var lastDoorCheckAt: Date?
    @ObservationIgnored private var inviteExpiryTask: Task<Void, Never>?
    @ObservationIgnored private var hasClockOffset = false
    /// 판을 세울 코스. 앱은 늘 `HillCourse.current`(12-18 묘기 코스). 와이어 · 서버 왕복 시험만 고전 코스로 돌린다
    /// (가속만 밟는 대본이 1,000 m 를 가는 판 — 묘기 코스는 `HillStuntGoldenTests` 가 잰다).
    @ObservationIgnored package var course: HillGame.Course = HillCourse.current

    package init() {}

    package func attach(host: any HillDuelStoreHost) {
        self.host = host
    }

    // MARK: 파생

    package var myUserID: String? { host?.session?.userID.lowercased() }

    /// 받은 신청(창 로비 · 메뉴바 점 · 팝오버 배너 · 말풍선 · 사이드바 점이 모두 이것 하나). 지금 내 판 · 차단한 사람은 뺀다.
    /// **문이 닫혀 있으면 비어 있다**(⑥) — 사이드바 입구가 숨는데 팝오버 배너 · 메뉴바 점 · 말풍선만 남는 길(문이 판 중에 닫힘 ·
    /// `unsupported_client` · 서버 함수 없음 뒤 남은 옛 로비)을 한 곳에서 막는다.
    /// 〔게임 스위치〕 스위치가 이 게임을 숨기면 비어 있다(`isHiddenBySwitch`) · `game_off` 로 거절된 신청(`switchedOffInviteIDs`)은 뺀다.
    package var visibleInvites: [HillDuelInviteRow] {
        guard doorOpen, !isHiddenBySwitch else { return [] }
        let current = match?.id.lowercased()
        return (lobby?.me?.incoming ?? []).filter { row in
            if let current, row.matchId.lowercased() == current { return false }
            if switchedOffInviteIDs.contains(row.matchId.lowercased()) { return false }
            return !hiddenPeerIDs.contains((row.from?.id ?? "").lowercased())
        }
    }
    /// 〔게임 스위치〕 스위치가 지금 이 게임을 숨기는가 — 꺼짐 ∧ 내 판이 흐르지 않음(준비 · 3-2-1 · 달리는 중 · 결과 기다림 — 다른 기기 판 포함). 받은 신청(배너 · 메뉴바 점 · 말풍선 ·
    /// 사이드바 점 · 창 로비)이 이 값 하나로 빈다. 허브 칸 · 사이드바 문도 이 값으로 거르면 된다(하던 판은 끝까지 — 계약 §5).
    package var isHiddenBySwitch: Bool { isSwitchedOff && !(match.map { !$0.isFinished } ?? false) }
    package var hasIncomingInvite: Bool { !visibleInvites.isEmpty }
    package var outgoing: HillDuelInviteRow? { lobby?.me?.outgoing }
    /// 신청할 사람(차단한 사람은 뺀다).
    /// 〔GGL §6-1〕 이 게임을 못 하는 사람(`game_blocked`)은 빼지 않고 **맨 뒤**로(서로의 차례는 서버 그대로 — 안정 정렬).
    package var visibleUsers: [HillDuelUserRow] {
        let rows = (lobby?.users ?? []).filter { !hiddenPeerIDs.contains($0.id.lowercased()) }
        return rows.filter { !$0.isGameBlocked } + rows.filter(\.isGameBlocked)
    }
    /// 〔GGL §4-3〕 이 받은 신청의 수락이 `game_blocked` 로 거절됐으면 까닭 한 줄(그룹 이름 — 고리가 아직 모르면 이름 없는 글), 아니면 nil.
    /// 화면은 이 값이 있으면 그 카드에 자물쇠 + 까닭을 보이고 [수락]을 빼 [거절]만 남긴다.
    package func inviteBlockReason(_ matchID: String) -> String? {
        guard blockedInviteIDs.contains(matchID.lowercased()) else { return nil }
        return gameBlockHook?.pairReason(GameBlockKey.hill) ?? GameBlockText.blockedFallback
    }
    /// 판돈 목록 — 서버 값 그대로(그룹 모드면 0 이 들어온다 — M13). 모르면 기본 셋.
    package var stakes: [Int] { lobby?.stakes ?? [3, 5, 10] }
    package var estimatedServerNowMs: Double { clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs }
    /// 확성기 배너를 미룬다(카운트다운 · 판 중).
    package var defersMegaphoneBanner: Bool {
        let screen = self.screen
        return screen == .countdown || screen == .playing
    }

    package var screen: HillDuelScreen { snapshot(at: uptime()).screen }

    /// App Nap 을 붙들어야 하는가 — **이 기기가 두는** 진행 중 판(준비 기다림 · 3-2-1 · 달리는 중 · 결과 기다림)이 있는 동안.
    /// 창을 가리거나 다른 앱을 앞에 두면 macOS 가 타이머를 합쳐 늦춰 보고가 15초 넘게 밀린다(서버 침묵 패 — 거짓 패배).
    /// 끝난 판 · 다른 기기 판 · 판 없음은 놓는다.
    package var holdsActivity: Bool {
        guard let match else { return false }
        return !match.isFinished && !match.otherDevice
    }

    /// `holdsActivity` 가 바뀌었으면 한 번 알린다(판 적용 · 판 접기 · 계정 바꿈 끝에서).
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
        // 열린 채 가려진 창을 다시 부르는 길(판 시작의 `presentWindow`)이면 가림 기록을 **그대로 둔다**(규칙 2).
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
        releasePedals()
        stopPolling()
    }

    /// 창을 닫았다 — **닫기는 기권이 아니다**(판은 계속 흐르고 보고도 간다). 끝난 판은 접는다.
    package func windowDidClose() {
        if isWindowVisible { isWindowVisible = false }
        if isWindowOccluded { isWindowOccluded = false }
        releasePedals()
        stopPolling()
        if let match, match.isFinished { backToLobby() }
    }

    /// 창의 가림 상태가 바뀌었다. 폴링을 멈추고 되살린다 — `isWindowVisible` 은 건드리지 않는다.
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
        notice = HillDuelNoticeText.checkConnection
    }

    /// 서버 시계 보정 — 판 시작을 굳힌 뒤에는 250ms 넘게 어긋날 때만 다시 잰다(판 시계를 흔들지 않게).
    func noteServerNow(_ ms: Double?) {
        guard let ms else { return }
        let fresh = ms - clock().timeIntervalSince1970 * 1000
        if !hasClockOffset || abs(fresh - serverClockOffsetMs) > 250 || startUptime == nil {
            serverClockOffsetMs = fresh
            hasClockOffset = true
        }
    }

    @discardableResult
    func handle(_ result: Result<HillDuelActionResponse, any Error>?) -> HillDuelActionResponse? {
        guard let result else { return nil }
        switch result {
        case .failure(let error):
            noteFailure(error)
            return nil
        case .success(let response):
            noteServerNow(response.serverNowMs ?? response.state?.serverNowMs)
            if response.status == .unsupportedClient {
                updateRequired = true
                doorOpen = false
            }
            if response.status == .versionMismatch { updateRequired = true }
            if let line = statusNotice(response.status) { notice = line } else if response.status == .ok { notice = nil }
            if let state = response.state { applyState(state) }
            if let ruby = response.state?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
            return response
        }
    }

    /// 서버 상태값 → 안내줄 글(한 문). 〔GGL〕 `game_blocked` 글은 이름 붙은 까닭으로 바꾸고 `team_mine` 을 다시 읽게 한다(고리가 없으면 그대로).
    func statusNotice(_ status: HillDuelRPCStatus) -> String? {
        let line = HillDuelNoticeText.status(status)
        return gameBlockHook.map { $0.resolve(line, game: GameBlockKey.hill) } ?? line
    }

    func act(_ operation: @escaping @Sendable (SupabaseWorkService, String) async throws -> HillDuelActionResponse) async
        -> HillDuelActionResponse?
    {
        isWorking = true
        defer { isWorking = false }
        return handle(await perform(operation))
    }

    // MARK: 문(능력 협상)

    /// 서버 문을 다시 읽는다(`doorRecheckSeconds` 스로틀 — `force` 면 바로). 실패하면 지난 값을 둔다.
    package func refreshDoor(force: Bool = false) async {
        guard host?.session != nil else { return }
        let now = clock()
        if !force, let last = lastDoorCheckAt, now.timeIntervalSince(last) < doorRecheckSeconds { return }
        lastDoorCheckAt = now
        let rpc = doorRPCName
        guard let result = await perform({ service, token in try await service.hillDuelMinBuild(accessToken: token, rpc: rpc) }) else {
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

    /// 창 경로 → 사람 목록까지.
    package func refreshLobby() async { await loadLobby(users: true) }

    /// 로비를 읽는다. 도는 중에 또 불리면 끝난 뒤 **한 번 더**(규칙 3). 합친 부름 중 하나라도 사람 목록을 원했으면 그 바퀴는 전체 로비.
    /// 나르던 작업이 취소돼 조회가 접히면 합쳐진 부름은 취소 밖으로 넘긴다(규칙 5).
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
            // 루프 **안에서 먼저** 내린다 — 이번 조회가 도는 동안 온 초인종을 지우지 않게.
            if owed { users = lobbyAgainWantsUsers }
            lobbyAgain = false
            lobbyAgainWantsUsers = false
            let full = users
            guard let result = await perform({ service, token in try await service.hillDuelLobby(accessToken: token, users: full) })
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

    /// 로비를 나르던 작업 자체가 취소돼 조회가 접혔는데 합쳐진 부름이 남았다 — 그 한 번을 **취소 밖** Task 로 낸다(규칙 5).
    private func handOffLobby(users: Bool, generation: Int, sessionGeneration: Int?) {
        Task { @MainActor [weak self] in
            guard let self, generation == self.resetGeneration, self.host?.sessionGeneration == sessionGeneration,
                  !self.lobbyInFlight else { return }
            await self.loadLobby(users: users)
        }
    }

    /// 로비 응답을 옮긴다. 가벼운 로비(`p_users` false)는 사람 목록 · 전적을 덮지 않는다.
    package func applyLobby(_ response: HillDuelLobbyResponse, users: Bool) async {
        lastLobbyAt = clock()
        noteServerNow(response.serverNowMs)
        if response.status == .unsupportedClient {
            updateRequired = true
            doorOpen = false
            return
        }
        guard response.status == .ok else {
            if let line = statusNotice(response.status) { notice = line }
            return
        }
        serverMissing = false
        if lobbyLoadFailed { lobbyLoadFailed = false }
        if notice == HillDuelNoticeText.checkConnection { notice = nil }
        if !response.versionsMatchApp { updateRequired = true }
        var next = response
        if !users, let previous = lobby {
            next.users = previous.users
            next.me?.wins = previous.me?.wins
            next.me?.losses = previous.me?.losses
            next.me?.draws = previous.me?.draws
        }
        lobby = next
        if let stakes = next.stakes, !stakes.isEmpty, !stakes.contains(selectedStake) {
            selectedStake = stakes.first(where: { $0 > 0 }) ?? stakes[0]
        }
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

    /// 만료된 받은 신청을 목록에서 걷고, 남은 것 가운데 가장 이른 만료에 다시 깨어난다(창이 닫혀 있어도).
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
        guard let result = await perform({ service, token in try await service.hillDuelRanking(accessToken: token, scope: scope) })
        else { return }
        if case .success(let response) = result, response.status == .ok { ranking = response }
    }

    // MARK: 신청

    package func challenge(userID: String) async {
        guard match == nil || match?.isFinished == true else { return }
        let stake = selectedStake
        let response = await act { service, token in
            try await service.hillDuelChallenge(accessToken: token, opponentID: userID, stake: stake)
        }
        if response?.status == .ok { await loadLobby(users: false) }
    }

    package func cancelChallenge() async {
        guard let id = outgoing?.matchId else { return }
        _ = await act { service, token in try await service.hillDuelCancel(accessToken: token, matchID: id) }
        await loadLobby(users: false)
    }

    /// 받은 신청 수락 · 거절. 수락이면 창을 연다(배너 · 말풍선 경로도 이것 하나).
    package func respond(matchID: String, accept: Bool) async {
        let response = await act { service, token in
            try await service.hillDuelRespond(accessToken: token, matchID: matchID, accept: accept)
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
        guard let result = await perform({ service, token in try await service.hillDuelState(accessToken: token, matchID: id) })
        else { return }
        switch result {
        case .failure(let error):
            noteFailure(error)
        case .success(let response):
            noteServerNow(response.state?.serverNowMs ?? response.serverNowMs)
            if response.status == .notFound, match?.id == id.lowercased() { clearMatch(); return }
            if let state = response.state { applyState(state) }
            if let ruby = response.state?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
        }
    }

    package enum ApplyOutcome: Equatable, Sendable { case applied, ignored }

    /// 서버 state 적용(③). 닫힌 신청 · 보낸 신청(pending)은 판으로 받지 않는다.
    @discardableResult
    package func applyState(_ state: HillDuelStatePayload) -> ApplyOutcome {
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
            // 다른 진행 중 판이 이미 있다 — 모르는 상태의 다른 판 응답은 받지 않는다.
            return .ignored
        }
        let previous = match?.id == id ? match : nil
        if previous == nil { resetRun() }
        let myID = myUserID
        let seed = state.seed
        let versionsMatch = (state.terrainVersion ?? HillDuelWire.terrainVersion) == HillDuelWire.terrainVersion
            && (state.physicsVersion ?? HillDuelWire.physicsVersion) == HillDuelWire.physicsVersion
        var next = HillDuelMatch(
            id: id, stake: state.stake ?? 0, opponentID: (state.opponent?.id ?? "").lowercased(),
            opponentName: state.opponent?.name ?? HillDuelNoticeText.someone, opponentCharacter: state.opponent?.character,
            opponentAvatarURL: state.opponent?.avatarUrl, seed: seed, goalM: state.goalM ?? previous?.goalM ?? 1_000,
            limitS: state.limitS ?? previous?.limitS ?? 180, versionsMatchApp: versionsMatch,
            startAtServerMs: state.startAtMs, endAtServerMs: state.endAtMs, readyDeadlineServerMs: state.readyDeadlineMs,
            finishedAtServerMs: state.isFinished ? (state.finishedAtMs ?? previous?.finishedAtServerMs ?? state.serverNowMs) : nil,
            meReady: state.me?.ready ?? false, opponentReady: state.opponent?.ready ?? false,
            mySeq: max(state.me?.seq ?? 0, previous?.mySeq ?? 0), myServerDist: state.me?.distM ?? 0,
            myServerOut: state.me?.outAtMs != nil, myServerGoal: state.me?.goalAtMs != nil,
            opponentServerDist: max(state.opponent?.distM ?? 0, previous?.opponentServerDist ?? 0),
            // 상대 끝은 줄지 않는다(거리처럼) — 결승 직후 늦게 온 옛 state(같은 내 seq · 상대 끝 없음)가 끝을 지우면 끝 장을 놓친 판에서
            // 상대가 '달림'으로 돌아가 '연결 확인 중'이 다시 떴다(12-07 검토 F1 경계).
            opponentGoal: state.opponent?.goalAtMs != nil || (previous?.opponentGoal ?? false),
            opponentOut: state.opponent?.outAtMs != nil || (previous?.opponentOut ?? false),
            reportMs: state.reportMs ?? 1_000, checkpointMs: state.checkpointMs ?? 3_000, frameMs: state.frameMs ?? 200,
            isFinished: state.isFinished, otherDevice: state.isOtherDevice, frameTopic: state.frames?.activeTopic)
        if state.isFinished {
            next.outcome = Self.outcome(result: state.result, winner: state.winner, myID: myID)
            next.endReason = state.endReason
            next.finalMe = state.final?.meM ?? state.me?.distM
            next.finalOpponent = state.final?.opponentM ?? state.opponent?.distM
            if let outcome = next.outcome, !(state.endReason?.isVoidLike ?? false) {
                next.rubyDelta = outcome == .win ? (state.stake ?? 0) : (outcome == .loss ? -(state.stake ?? 0) : 0)
            } else {
                next.rubyDelta = 0
            }
        }
        match = next
        if game == nil, state.isActive, let seed, versionsMatch, !next.otherDevice {
            game = HillGame(seed: seed, mode: .duel(goalMeters: next.goalM, limitTicks: next.limitTicks), course: course)
            fedUnits = 0
            game?.setControls(gas: gasHeld, brake: brakeHeld)
            // 다시 켬 = 서버엔 내 보고가 있고 · 이 앱은 아직 안 냈고 · 내 판이 서버에서 안 끝났다(안드로이드 `resumedRun` 과 같은 뜻).
            let revived = next.mySeq > 0 && lastSentSeq == 0 && !next.myServerOut && !next.myServerGoal
            resumedAtTick = revived ? Self.ticksSinceStart(state) : nil
        }
        if let start = state.startAtMs, startUptime == nil {
            let localStartMs = start - serverClockOffsetMs
            startUptime = uptime() + (localStartMs - clock().timeIntervalSince1970 * 1000) / 1000
        }
        if state.isActive, !startedSeen.contains(id) {
            startedSeen.insert(id)
            let windowWasCurrent = isWindowVisible && !isWindowOccluded
            onMatchStarted?(next)
            // 말풍선 문(규칙 1) — 창이 보이고 안 가려졌으면 주의를 끌 필요가 없다.
            if !windowWasCurrent { onAttention?(.matchStarted(matchID: id, opponentName: next.opponentName)) }
        }
        if state.isFinished {
            closeFrames()
            releasePedals()
            if previous?.isFinished != true, finishedSeen.insert(id).inserted, state.endReason != .void { onMatchFinished?() }
        } else {
            // 계약 §7 "`state.frames` 가 있을 때만 연다 · null 이 되면 닫는다"(되돌리기 1단계 — 서버 방송 스위치 끔). 열린 채널을
            // 그대로 두면 이미 붙은 채널로 프레임이 계속 오가 3초 박자가 남는다(서버는 보고만 본다).
            // 접어 둔 방송(정책 거절 · 잇단 실패)도 서버가 한 번 끄면 풀린다 — 다시 켜졌을 때 열어 본다.
            if next.frameTopic == nil {
                if frameTopicOpen != nil { closeFrames() } else { clearFramesGiveUp() }
            }
            openFramesIfNeeded()
            ensureLoop()
        }
        syncHoldingActivity()
        return .applied
    }

    /// state 가 말하는 지금이 출발 뒤 몇 걸음인가(서버 시계끼리 — 기기 시계 어긋남이 안 섞인다). 출발 전 · 시각 모름이면 0.
    nonisolated static func ticksSinceStart(_ state: HillDuelStatePayload) -> Int {
        guard let start = state.startAtMs, let now = state.serverNowMs, now > start else { return 0 }
        return Int(((now - start) * Double(HillGame.stepsPerSecond) / 1_000).rounded(.down))
    }

    nonisolated static func outcome(result: String?, winner: String?, myID: String?) -> HillDuelOutcome? {
        guard let result else { return nil }
        if result == "draw" { return .draw }
        guard let winner, let myID else { return nil }
        return winner.lowercased() == myID ? .win : .loss
    }

    package func resign() async {
        guard let match, !match.isFinished else { return }
        let id = match.id
        _ = await act { service, token in try await service.hillDuelResign(accessToken: token, matchID: id) }
    }

    /// 끝난 판 화면 → 로비.
    package func backToLobby() {
        if let match { dismissedMatchIDs.insert(match.id) }
        clearMatch()
        Task { [weak self] in await self?.loadLobby(users: true) }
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
        game = nil
        ghost = HillDuelGhost()
        startUptime = nil
        fedUnits = 0
        resumedAtTick = nil
        // 앞 판에서 밟힌 채 남은 페달이 다음 판 엔진으로 옮겨 가지 않게(새 엔진은 `setControls(gas: gasHeld, …)` 로 태어난다).
        gasHeld = false
        brakeHeld = false
        // 나가 있던 보고 · 조회는 앞 판 것이다 — 표를 넘겨 늦은 답이 새 판의 자리를 풀지 못하게 하고, 새 판 준비는 바로 낼 수 있게.
        reportTicket &+= 1
        reportInFlight = false
        reportSentUptime = nil
        reportInFlightIsReady = false
        statePollTicket &+= 1
        statePollSentUptime = nil
        readySent = false
        lastSentSeq = 0
        lastReportUptime = -.infinity
        endReportSent = false
        reportFailures = 0
        lastFinalPollUptime = -.infinity
        frameSeq = 0
        lastFrameUptime = -.infinity
        endedUptime = nil
        connectionTrouble = false
        closeFrames()
    }

    // MARK: 초인종 · 폴링

    /// 실시간 'hill_duel' 신호 — 조회 한 번(겹친 신호는 끝난 뒤 한 번 더). 문이 닫혀 있고 판도 없으면 아무것도 안 한다.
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

    /// 소켓이 다시 붙었다 · 맥이 깨어났다 — 끊긴 사이 온 신청과 시작된 판을 초인종과 같은 조회로 따라잡는다.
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

    /// 폴링 한 걸음의 조회를 **폴링 작업의 취소 밖에서** 돌리고 끝날 때까지 기다린다(규칙 4).
    private func outsidePolling(_ body: @escaping @MainActor (HillDuelStore) async -> Void) async {
        await Task { @MainActor [weak self] in
            guard let self else { return }
            await body(self)
        }.value
    }

    /// 판 밖 폴링 한 걸음 — 보낸 신청이 있으면 3초마다 그 판, 로비를 보고 있으면 20초마다 로비. **창이 안 보이거나 가려졌으면
    /// 아무것도 하지 않는다**(걸음 사이사이 다시 본다 — 규칙 4). 판 중은 보고 루프가 읽는다.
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
        releasePedals()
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
        lastLobbyAt = nil
        lastOutgoingPollAt = nil
        lastDoorCheckAt = nil
        hasClockOffset = false
    }
}
