// 원본: Sources/CheckMobileKit/Games/GamesStore.swift @ 1b8260d
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys as K
import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelStore
import com.yehsung.aingcheck.core.stores.tankduel.releaseKeys as tankReleaseKeys
import com.yehsung.aingcheck.core.stores.tankduel.reportAway as tankReportAway
import com.yehsung.aingcheck.core.stores.bumpsoccer.releaseKeys
import com.yehsung.aingcheck.core.stores.bumpsoccer.reportAway
import com.yehsung.aingcheck.core.stores.mahjong.refreshLobbyIfStale
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.reversi.ReversiNoticeText
import com.yehsung.aingcheck.core.stores.reversi.ReversiStore
import com.yehsung.aingcheck.core.stores.reversi.ReversiUser
import com.yehsung.aingcheck.core.stores.reversi.isAIMatch as reversiIsAIMatch
import com.yehsung.aingcheck.core.stores.reversi.stopWatching as reversiStopWatching
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub
import com.yehsung.aingcheck.core.stores.minigame.MiniGameExposure
import com.yehsung.aingcheck.core.rules.rummy.RummyCloseDecision
import com.yehsung.aingcheck.core.rules.rummy.RummyPhase
import com.yehsung.aingcheck.core.stores.rummy.GamesRummyInterfaceOrientation
import com.yehsung.aingcheck.core.stores.rummy.GamesRummyOrientationRule
import com.yehsung.aingcheck.core.stores.rummy.RummyAvailability
import com.yehsung.aingcheck.core.stores.rummy.RummyExitReason
import com.yehsung.aingcheck.core.stores.rummy.RummyPhoneText
import com.yehsung.aingcheck.core.stores.rummy.RummyRoomDeparture
import com.yehsung.aingcheck.core.stores.rummy.closeDecision
import com.yehsung.aingcheck.core.stores.rummy.defersMegaphoneBanner
import com.yehsung.aingcheck.core.stores.rummy.departRoom
import com.yehsung.aingcheck.core.stores.rummy.settleAfterLeaving
import com.yehsung.aingcheck.core.stores.tetris.delayMillis
import com.yehsung.aingcheck.core.stores.rummy.appDidBecomeActive as rummyAppDidBecomeActive
import com.yehsung.aingcheck.core.stores.rummy.appDidEnterBackground as rummyAppDidEnterBackground
import com.yehsung.aingcheck.core.stores.rummy.holdsLiveSeat
import com.yehsung.aingcheck.core.stores.rummy.isEngagedInCurrentMatch
import com.yehsung.aingcheck.core.stores.rummy.RummyStore
import com.yehsung.aingcheck.core.stores.rummy.pendingIncomingInviteCount
import com.yehsung.aingcheck.core.stores.rummy.windowDidClose as rummyWindowDidClose
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelUser
import com.yehsung.aingcheck.core.wire.SwiftUUID
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * 게임 탭에서 쌓는 화면(경로 원소).
 *
 * INV-GamesStore-ee149ab9 이식: **값을 더하면 게임 탭 화면(W4 — Android NavGraph 는 조정자 K11)의 목적지 when 을 같이 넓혀야 한다.**
 * Kotlin 은 `when` 이 sealed/enum 을 빠짐없이 가르면 컴파일러가 새 값을 막는다 — 화면 쪽에 `else ->` 를 두지 마라(모르는 목적지가 빈 화면으로
 * 오배달되지 않게).
 */
sealed interface GamesDestination {
    data class MiniGame(val kind: MiniGameKind) : GamesDestination
    data object Gomoku : GamesDestination
    data object Chess : GamesDestination

    /** 1:1 테트리스(1.0.11) — 로비·준비·판·결과·순위를 **입구 하나**로 연다(체스와 같은 구조). */
    data object TetrisDuel : GamesDestination

    /** 아잉 큐브(2~4인) — 로비·방·판·결과·순위를 **입구 하나**로 연다(테트리스와 같은 구조). */
    data object Rummy : GamesDestination

    /**
     * 아잉 뒤집기(판 7 — iOS 1.0.17 `GamesDestination.reversi`) — 로비·판·AI 연습·결과·관전·순위를 **입구 하나**로 연다(체스와 같은 구조 — 화면이
     * `phase`·`spectating` 으로 갈아 끼운다). 떼어 내기 깃발이 꺼진 조립(스토어 없음)에서는 이 목적지로 가는 문이 하나도 서지 않는다.
     */
    data object Reversi : GamesDestination

    /** 1:1 길건너(판 8 — iOS 1.0.18 `GamesDestination.crossyDuel`) — 로비 · 판 · 결과 · 순위를 **입구 하나**로 연다. */
    data object CrossyDuel : GamesDestination

    /** 1:1 알까기(판 8 — iOS 1.0.18) — 로비 · 판 · 결과 · 관전 · 순위 · 연습을 **입구 하나**로 연다. */
    data object Alkkagi : GamesDestination

    /** 아잉 마작(판 8 — iOS 1.0.18) — 로비 · 방 · 혼자 연습 · 판(가로) · 결과 · 순위를 **입구 하나**로 연다(큐브와 같은 구조). */
    data object Mahjong : GamesDestination

    /** 아잉 줄다리기(맥 feat/aing-tug · 대표 #d_xuZ8pQuBpRUh) — 로비 · 연습 · 판 · 결과 · 순위를 **입구 하나**로 연다(1:1 길건너와 같은 구조). */
    data object Tug : GamesDestination

    /** 아잉 윷놀이(맥 feat/aing-yut · 대표 #d_Z2rb2dQABrTX 1:1) — 로비 · 방 · 연습 · 판 · 결과 · 순위를 **입구 하나**로 연다(마작과 같은 방 구조). */
    data object Yut : GamesDestination

    /** 아잉 언덕 드라이브 1:1(2026-12-06) — 로비 · 판(유령 경주) · 결과 · 순위를 **입구 하나**로 연다(1:1 길건너와 같은 구조). */
    data object HillDuel : GamesDestination
    /**
     * 아잉 박치기 축구(2026-12-06 — 아이폰 `GamesDestination.bumpSoccer`) — 로비 · 컴퓨터와 연습 판을 **입구 하나**로 연다(화면이 판 유무로 갈아 끼운다).
     * 이번 물결은 연습만 — 1:1 칸은 로비에 '곧 열려요' 자리만 있고, 1:1 화면이 들어올 때 같은 입구에 붙는다. 데스크톱(Windows) 창에는 입구가 없다.
     */
    data object BumpSoccer : GamesDestination
    /**
     * 아잉 탱크(2026-12-07 — 혼자 20판 깨기) — 시작 카드 · 판 · 결과를 **입구 하나**로 연다. 폰 조립만 카드를 세운다(동결된 Windows 창엔 입구가 없다 —
     * 설계서 §7.3). 서버 순위는 서버 화이트리스트에 'tank' 가 들어온 뒤에 붙인다.
     */
    data object Tank : GamesDestination
    /** 아잉 탱크 1:1(12-18 · #d_n2D4WxXkAbNo — 아이폰 `GamesDestination.tankDuel`) — 로비 · 판 · 결과를 **입구 하나**로 연다(연습 칸 없음). */
    data object TankDuel : GamesDestination
}

/**
 * 지금 **사람과의** 판을 들고 있는 게임 — 한 사람 한 판(B8)의 까닭을 화면이 말할 수 있게 하는 값.
 *
 * 서버는 체스 쪽에서만 두 게임을 함께 본다(`chess__busy`): **오목 쪽 게이트는 체스·테트리스를 모른다**. 그래서 체스·테트리스 중인 사람이
 * 오목을 신청·수락하는 길은 **클라만** 막을 수 있다. 폰은 게임 입구를 한 화면에 같이 띄우므로 **네 방향**을 그려야 한다(아잉 큐브 1.0.x).
 *
 * ★ 값을 더하면 `ChessPhoneText.BusyGame`(rawValue 로 짝짓는다 — ui `chessText()` 가 `first` 로 찾는다)도 같이 넓힌다.
 */
enum class GamesBusyGame(val rawValue: String) {
    gomoku("gomoku"),
    chess("chess"),

    /** 1:1 테트리스(1.0.11). 서버 `chess__busy` 는 셋을 함께 보지만 **오목 쪽 게이트는 여전히 남을 모른다**. */
    tetris("tetris"),

    /** 아잉 큐브. 서버 `chess__busy` 는 모으는 방에 앉은 것(joined)과 판 중(playing)을 함께 바쁨으로 본다 — 방도 막는다. */
    rummy("rummy"),

    /**
     * 아잉 뒤집기(판 7). 서버 `game__busy_users()` 가 리버시 active 판까지 본다(다른 게임과 겹침을 서버도 막는다) — 클라는 **다섯 방향**을 막아
     * 어느 판 때문인지 먼저 그린다(iOS 1.0.17 `GamesBusyGame.reversi`).
     */
    reversi("reversi"),

    /** 1:1 길건너(판 8 — iOS 1.0.18). 서버 `game__busy_users()` 가 길건너 active 판까지 본다 — 클라는 여섯 방향을 막는다. */
    crossyDuel("crossyDuel"),

    /** 1:1 알까기 · 아잉 마작(판 8 — iOS 1.0.18). 마작은 방에 앉은 것(joined)도 바쁨이다. */
    alkkagi("alkkagi"),
    mahjong("mahjong"),

    /** 아잉 줄다리기. 서버 `game__busy_users()` 가 줄다리기 pending · active 판까지 본다(초안) — 클라는 아홉 방향을 막는다. 연습은 서버 판이 아니다. */
    tug("tug"),

    /** 아잉 윷놀이. 서버 `game__busy_users()` 가 윷 방에 앉은 것(joined)과 판 중(playing)을 함께 본다(초안) — 마작처럼 방도 막는다. 연습은 서버 판이 아니다. */
    yut("yut"),

    /** 아잉 언덕 드라이브 1:1(2026-12-06). 서버 `game__busy_users()` 가 언덕 active 판까지 본다 — 클라도 다른 입구를 막는다. */
    hillDuel("hillDuel"),
    /**
     * 아잉 박치기 축구 1:1(12-08 — 아이폰 `GamesBusyGame.bumpSoccer`). 서버 `game__busy_users()` 가 축구 active 판까지 본다 — 클라도 축구 판 중에는
     * 다른 여덟 입구를 막고 어느 판 때문인지 먼저 말한다. 연습은 서버가 모르는 판이라 막지 않는다(RULES §2.12).
     */
    bumpSoccer("bumpSoccer"),

    /** 아잉 탱크 1:1(12-18 — 아이폰 `GamesBusyGame.tankDuel`). 서버 `game__busy_users()` 가 탱크 active 판까지 본다. */
    tankDuel("tankDuel");

    /**
     * 문구 표가 쓰는 이름(Swift `ChessPhoneText.BusyGame.gameName` — 그 표는 W2-d 의 GamesChessText 다).
     * INV-GamesStore-a45f8c41 이식: **빠짐없이 가르는 when 으로 둔다.** 삼항으로 두면 새 게임이 들어올 때 조용히 엉뚱한 이름이 되고
     * (테트리스가 "오목" 으로 읽힌다) 시험은 초록이다 — 1.0.11 에서 실제로 그 꼴이 됐다.
     */
    val gameName: String
        get() = when (this) {
            gomoku -> "오목"
            chess -> "체스"
            tetris -> "1:1 테트리스"
            rummy -> "아잉 큐브"
            reversi -> ReversiNoticeText.gameName
            crossyDuel -> com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText.gameName
            alkkagi -> "1:1 알까기"
            mahjong -> "아잉 마작"
            tug -> com.yehsung.aingcheck.core.stores.tug.TugNoticeText.title
            yut -> com.yehsung.aingcheck.core.stores.yut.YutNoticeText.title
            hillDuel -> com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText.title
            bumpSoccer -> if (shipsBumpSoccer()) com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerNoticeText.gameName else rawValue
            tankDuel -> com.yehsung.aingcheck.core.stores.tankduel.TankDuelNoticeText.gameName
        }
}

/** 딥링크 한 건을 게임 탭 경로에 옮기는 동작([GamesStore.routeStep]). 화면은 돌려받은 대로 경로만 바꾼다. */
sealed interface GamesRouteStep {
    data object PopToRoot : GamesRouteStep
    data class Push(val destination: GamesDestination) : GamesRouteStep
}

/**
 * 게임 탭 딥링크 요청 — 앱 셸(W1-g/W2-f)이 `AingRoute` 를 이 값으로 옮겨 넘긴다(core/stores 는 앱 모듈의 `AingRoute` 를 볼 수 없다).
 *
 * INV-GamesStore-0dd92a43 이식: **빠짐없는 when 이어야 한다.** `AingRoute.MiniGame` → [MiniGameKind] 옮김은 앱 셸의 when 이 하고
 * (`else ->` 금지 — 모르는 값을 플래피로 오배달하지 않게), 이 요청은 종류를 그대로 실어 온다. 아래 [GamesStore.routeStep] 도 sealed 를
 * 빠짐없이 가른다.
 */
sealed interface GamesRouteRequest {
    /** `games` — 게임 탭 첫 화면. */
    data object Games : GamesRouteRequest
    data class MiniGame(val kind: MiniGameKind) : GamesRouteRequest
    data object GomokuLobby : GamesRouteRequest
    data class GomokuMatch(val matchID: String?) : GamesRouteRequest
    data class GomokuInvite(val inviteID: String) : GamesRouteRequest

    /**
     * 〔판 10 · WP-13〕 대결 받은 신청(앱 셸 `<게임>/invite/<id>` — 새 푸시 kind 여섯, 계약 §5-2). 그 게임 한 화면(로비 — 받은 신청 카드)을 연다.
     * [inviteID] 는 싣고만 온다(대결 화면은 입구 하나라 초점을 받지 않는다). 오목 · 체스는 자기 요청이 따로 있다.
     */
    data class DuelInvite(val game: DuelGame, val inviteID: String) : GamesRouteRequest

    /** 받은 신청 라우트가 있는 대결 여섯(이름은 [GamesBusyGame] 과 같다). */
    @Suppress("EnumEntryName")
    enum class DuelGame { tetris, reversi, crossyDuel, alkkagi, rummy, mahjong }

    /** 게임 탭 밖 라우트(앱 셸이 다른 탭으로 보낸다). */
    data object Other : GamesRouteRequest
}

/**
 * 게임 탭 스토어(SPEC-ios §3.5) — 탭 자리 API 를 지키고, 갈래를 잇는다.
 *
 * 1. **미니게임** — [miniGames]([GamesMiniGameHub]): 오늘 순위 · 로컬 최고 · 라운드 토큰 · 제출. 엔진은 코어 규칙.
 * 2. **1:1 오목**(W2-d 스토어 — [GamesContext.gomoku] 문). 이 스토어는 **창 수명**을 폰 수명에 옮긴다:
 *    - 오목 화면이 나타남 → `openWindow` + active 면 `windowDidShow`. 사라짐 → `stopWatching` · `windowDidHide` · `windowDidClose`.
 *    - 앱이 background → **가림**(폴링만 멈추고 판에서 나가지 않는다). active 로 돌아옴 → 가림 해제(또는 `windowDidShow`) + 따라잡기.
 *    - 판이 막 시작됨(`presentWindow`) → 앱이 active 면 오목 화면을 연다.
 * 3. **AI 대국** — 선택기는 W2-d 몫. 이 스토어는 "오목 화면이 보이고 앱이 active 인가"를 그 선택기의 허락으로 옮긴다.
 * 4. **1:1 체스**(W2-d — [GamesContext.chess] 문) — 오목과 **같은 세 걸음**.
 * 5. **1:1 테트리스**([GamesContext.tetris] — [TetrisDuelStore]). 체스와 **같은 세 걸음**을 옮기되 갈리는 것이 둘이다.
 *    - 떠나는 길에 `stopWatching()` 이 **없다**: 관전은 로비 탭이 끊는다(`GamesTetrisWatchPlan.tabDidChange`).
 *    - `appDidBecomeActive` 에 **else 가지가 있다**(P8): 화면이 보이면 가림 해제/`windowDidShow()` + `catchUp()`, **안 보이면** `systemDidWake()`.
 *
 * 탭 배지 = 받은 오목 신청 수(체스·테트리스는 안 센다, [badgeCount] 주석).
 *
 * **한 사람 한 판(B8)은 삼각이다** — 세 게임 입구가 한 화면에 있으므로 [chessEntryBlock]·[gomokuEntryBlock]·[tetrisEntryBlock] 셋을 그려야 한다.
 *
 * 화면 꺼짐 방지: Swift 는 `withObservationTracking` 으로 값이 바뀔 때마다 싱크에 넘긴다. Kotlin 은 Compose `snapshotFlow` 로 같은 일을 한다
 * ([installIdleTimerSink] — 싱크는 Android 조립 지점이 `FLAG_KEEP_SCREEN_ON` 으로 단다).
 */
class GamesStore(val context: GamesContext) {
    val miniGames: GamesMiniGameHub = GamesMiniGameHub(context)

    /** 오목 화면이 지금 떠 있다(내비게이션에 올라와 보인다). */
    var isGomokuScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 체스 화면이 지금 떠 있다(오목과 같은 뜻 — 코어의 '창 표시'를 폰 화면 수명으로 옮긴 값). */
    var isChessScreenVisible: Boolean by mutableStateOf(false)
        private set

    /**
     * 1:1 테트리스 화면이 지금 떠 있다. [appDidBecomeActive] 의 P8 분기가 이 값으로 갈린다 — 거짓인데 `windowDidShow()` 를 부르면
     * **보이지도 않는 판의 준비 보고가 나가고** 사용자는 못 보는 카운트다운에 끌려 들어가 판돈을 잃는다.
     */
    var isTetrisScreenVisible: Boolean by mutableStateOf(false)
        private set

    /**
     * 오목 · 체스 · 테트리스 · 아잉 큐브 · 아잉 뒤집기 화면 중 하나가 떠 있다. 생일 선물 축하 시트(v0.3.66)와 확성기 배너가 이때는 스스로 뜨지 않는다
     * (W2-c `presentCakeGiftIfDue` · PhoneAppModel.isMegaphoneBannerDeferred).
     *
     * 아잉 뒤집기는 **화면으로만** 가른다(오목·체스·테트리스와 같다 — iOS 1.0.17 91ea495d 와 같은 결정). 코어 `defersMegaphoneBanner`(phase == playing)를
     * 쓰지 않는 까닭: 폰 스토어는 같은 계정 **맥이 두는 판**도 로비 `active_match_id` 로 읽어 들고 있어(playing), 그 값을 쓰면 맥이 한 판 두는 동안
     * 폰의 확성기·생일 선물이 통째로 멎는다. 내 판이 흐르는 동안 다른 탭에 있으면 배너를 보는 것이 맞다(체스와 같은 대접).
     */
    val isAnyMatchScreenVisible: Boolean
        get() {
            if (isGomokuScreenVisible || isChessScreenVisible || isTetrisScreenVisible || isReversiScreenVisible || isCrossyDuelScreenVisible || isAlkkagiScreenVisible ||
                isMahjongScreenVisible || isTugScreenVisible || isYutScreenVisible || isHillDuelScreenVisible || (isBumpSoccerScreenVisible && bumpSoccer?.defersMegaphoneBanner == true) ||
                (isTankDuelScreenVisible && context.tankDuel?.defersMegaphoneBanner == true) ||
                // 〔12-22 입력 연결 검토 AND-F1〕 산타 보스전 판 화면 — 확성기 · 새 글 배너 · 선물 시트 · 한 번 확인이 판 위로 내려와 손가락을 먹고,
                // 새 글 배너를 누르면 대화로 넘어가 판이 버려졌다(도전 수는 이미 +1). 아이폰은 이미 넣었다(GamesStore.swift).
                isSantaBossScreenVisible
            ) return true
            // 아잉 마작: 이 기기가 연 판을 두는 중이면 다른 탭에서도 미룬다(코어 `defersMegaphoneBanner` — 연습판 · 이 기기 판만, 큐브와 같은 대접).
            if (context.mahjong?.defersMegaphoneBanner == true) return true
            // 큐브: 손댄 판에서 내 자리가 playing 이면 다른 탭에 있어도 참(언제든 차례가 돌아온다). 놀던 기기가 판을 읽기만 하는 동안 · 기권 뒤 구경은 거짓. 로비 · 방 · 결과 화면은 다른 대결 화면과 같은 대접(iOS 61d75d8c).
            val rummy = context.rummy ?: return false
            return rummy.defersMegaphoneBanner || (isRummyScreenVisible && rummy.phase != RummyPhase.playing)
        }

    /** 아잉 큐브 화면이 지금 떠 있다(코어 '창 표시'를 폰 화면 수명으로 옮긴 값). */
    var isRummyScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 〔12-21〕 산타 보스전 판 화면이 떠 있다(가로 — [rummyInterfaceOrientation]). 화면이 들어올 때 참 · 나갈 때 거짓(안드로이드 SantaBossRoute). */
    var isSantaBossScreenVisible: Boolean by mutableStateOf(false)

    /**
     * 아잉 뒤집기 화면이 지금 떠 있다(코어 '창 표시'를 폰 화면 수명으로 옮긴 값). [appDidBecomeActive] 가 이 값으로 갈린다 — 거짓인데 `windowDidShow()` 를
     * 부르면 보이지도 않는 판에 폴링이 돌고 AI 연습 판의 사람 시계가 흐른다.
     */
    var isReversiScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 1:1 길건너 화면(로비 · 판 · 결과)이 떠 있다(판 8 — iOS 1.0.18). */
    var isCrossyDuelScreenVisible: Boolean by mutableStateOf(false)

    /** 아잉 줄다리기 화면이 떠 있다(로비든 판이든). */
    var isTugScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 아잉 윷놀이 화면이 떠 있다(로비든 방이든 판이든). */
    var isYutScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 언덕 드라이브 1:1 화면(로비 · 판 · 결과)이 떠 있다(2026-12-06). [appDidBecomeActive] · 준비 보고의 문이 이 값으로 갈린다. */
    var isHillDuelScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 1:1 알까기 화면(로비 · 판 · 결과 · 관전 · 연습)이 떠 있다(판 8). */
    var isAlkkagiScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 아잉 마작 화면(로비 · 방 · 판 · 결과)이 떠 있다(판 8). */
    var isMahjongScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 아잉 마작 판 결과에서 [로비로]를 누른 판 id(코어가 그 판을 finished 로 들고 있어도 화면은 로비 — 맥 `dismissedMatchID` 와 같다). */
    var mahjongDismissedMatchID: String? by mutableStateOf(null)

    /** 아잉 마작 화면이 판을 그리는가(= 가로). 화면 고르기는 `GamesMahjongScreenRule` 한 곳. */
    val mahjongWantsLandscape: Boolean
        get() {
            val mahjong = context.mahjong ?: return false
            return isMahjongScreenVisible &&
                com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongScreenRule.of(mahjong, mahjongDismissedMatchID) ==
                com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongScreenRule.table
        }

    /** 결과에서 [최종 판]을 펴 둔 판. 판 id 를 쥐는 까닭: 다음 판의 결과가 이 표시를 물려받아 저절로 가로가 되면 안 된다. */
    private var rummyFinalBoardMatchID: SwiftUUID? by mutableStateOf(null)

    /** 방장이 방을 떠나려 한다 — 화면이 띄울 "방이 닫혀요" 확인([rummyDepartureAllowed]). */
    var rummyDeparturePrompt: RummyCloseDecision? by mutableStateOf(null)
        private set

    /** 수락하면 원래 가려던 곳으로 가는 일. */
    private var rummyDepartureResume: (() -> Unit)? = null

    /** 마지막 탭 이탈(되보내기를 기다리는 동안 포함). 새 이탈이 앞의 기다림을 끊는다. */
    private var rummyDepartureJob: Job? = null

    /** `rummy_leave` 가 지금 나가는 중이다 — 여럿이 눌러도 하나만 나간다. */
    var isRummyDepartureRunning: Boolean by mutableStateOf(false)
        private set

    /** 나가기를 서버가 확인하지 않은 방. 자리가 남아 있으니 카드가 그 사실을 말한다. */
    private var rummyUnconfirmedLeaveRoomID: SwiftUUID? by mutableStateOf(null)

    /** 나가기가 안 닿았을 때 화면 밖에서 다시 보내기까지(초). 합이 90초를 넘게 둔다: 화면 밖 방은 하트비트를 쉬므로([RummyStore.roomHeartbeatHeld]) 그때쯤이면 서버가 시작 검사에서 이 자리를 뺀다 — 그 전에 망이 돌아오면 이 되보내기가 먼저 나간다. */
    var rummyLeaveRetrySeconds: List<Double> = listOf(3.0, 10.0, 30.0, 60.0)

    /** 〔판 15 · 게임 끄고 켜기〕 꺼진 게임의 링크(푸시 · 위젯)를 열려다 첫 화면에 세웠다 — 게임 탭 토스트가 한 번 말하고 [consumeSwitchedOffNotice]. */
    var switchedOffNotice: String? by mutableStateOf(null)
        private set

    fun consumeSwitchedOffNotice() { switchedOffNotice = null }

    /**
     * 〔판 15 · 게임 스위치〕 [key] 게임이 쉬는 중이면 안내 한 줄을 세우고 참 — 링크를 여는 쪽이 게임 탭 첫 화면으로 돌린다.
     * routeStep 을 지나지 않는 링크(안드로이드 체스 셋 — PhoneAppModel.openRoute)가 쓴다.
     */
    fun blocksSwitchedOffLink(key: String): Boolean {
        if (!isSwitchedOff(key)) return false
        switchedOffRoute()
        return true
    }

    /** 꺼진 게임 링크 — 화면을 쌓지 않고 첫 화면 + 안내 한 줄(계약 §5). 스위치도 다시 읽는다(스로틀 — 켜졌을 수도 있다). */
    private fun switchedOffRoute(): GamesRouteStep {
        switchedOffNotice = com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off
        context.gameSwitches?.refresh()
        return GamesRouteStep.PopToRoot
    }

    /** 탭을 옮겨 방에서 나왔다 — 로비가 한 번 말한다(tabLeftNotice). 코어 notice 에 넣지 않는 까닭: 그 줄은 방 · 판 화면도 읽고, 판 화면에선 차례 안내를 밀어낸다. */
    var rummyLeftByTabNotice: String? by mutableStateOf(null)
        private set

    /** 위 줄을 화면이 한 번 보였다 — 다음에 떠날 때 지운다. 아직 안 보인 줄을 먼저 지우면 돌아온 사람이 못 본다. */
    private var rummyTabLeftNoticeSeen: Boolean = false

    /**
     * 사람이 문을 지나 큐브 화면을 떠났다. 화면은 나가는 전환(기본 700ms) 동안 합성에 남아 [isRummyScreenVisible] 이 아직 참이다 — 그 값으로 '보고 있다'를 재면 빠른 응답이
     * 탭 이탈 안내를 '봤음'으로 적고, 빠른 실패가 되보내기를 끊는다. iOS 는 onDisappear 가 응답보다 먼저 와 이 틈이 없다. 화면이 다시 서거나 사라지면 내린다.
     */
    private var rummyPersonLeftScreen: Boolean = false

    /** 사람이 지금 큐브 화면을 보고 있다(떠나는 길의 판단은 이 값을 본다). */
    private val isPersonOnRummyScreen: Boolean get() = isRummyScreenVisible && !rummyPersonLeftScreen

    /** 지금 판 결과에서 [최종 판]을 보는 중인가. */
    val isRummyFinalBoardShown: Boolean
        get() {
            val id = rummyFinalBoardMatchID ?: return false
            val rummy = context.rummy ?: return false
            return rummy.phase == RummyPhase.finished && rummy.match?.id == id
        }

    fun setRummyFinalBoardShown(shown: Boolean) {
        rummyFinalBoardMatchID = if (shown) context.rummy?.match?.id else null
    }

    /** 화면 방향 — 앱에서 단 하나의 답(GamesRummyOrientation.kt 머리말). 저장하지 않고 지금 상태에서 계산한다. 이 기기가 큐브를 못 하는 안내가 서 있으면 판을 그리지 않으니 세로다. */
    val rummyInterfaceOrientation: GamesRummyInterfaceOrientation
        get() {
            // 〔12-21〕 산타 보스전 판 화면(전체 화면 웹뷰)도 가로다 — 화면이 사라지면 그 순간 세로(SantaBossRoute 의 DisposableEffect).
            if (isSantaBossScreenVisible) return GamesRummyInterfaceOrientation.landscape
            // 아잉 마작 판(루비 판 · 연습판)도 가로다(iOS 1.0.18 — 큐브와 같은 '이 화면만 가로'). 로비 · 방은 세로.
            if (mahjongWantsLandscape) return GamesRummyInterfaceOrientation.landscape
            val rummy = context.rummy ?: return GamesRummyInterfaceOrientation.portrait
            return GamesRummyOrientationRule.orientation(
                phase = rummy.phase,
                isScreenVisible = isRummyScreenVisible && rummy.availability == RummyAvailability.available,
                finalBoardShown = isRummyFinalBoardShown,
            )
        }

    /** 앱이 active 다(로그인 상태에서 appDidBecomeActive ~ appDidEnterBackground). */
    var isAppActive: Boolean by mutableStateOf(false)
        private set

    /**
     * 오목 화면을 열 때 보여 줄 신청·판 id(딥링크 `gomoku/invite/<id>` · `gomoku/match/<id>`). 화면이 한 번 꺼내 쓴다.
     * 화면이 **이미 보이면** 여기 남기지 않는다([routeStep] 이 코어에 바로 넘긴다).
     */
    var pendingGomokuFocusID: String? = null

    // INV-GamesStore-e0f4d753 이식: Swift `demoChessRoute` 를 `#if DEBUG` 안에 두는 까닭은 "출시물에 데모 타입 이름 0" 이다. Android·Windows 는
    //   데모 경로를 아예 옮기지 않으므로(C§3.2 "Mob/Demo/* 옮기지 않음 — 픽스처 JSON 만 시험에 쓴다") 이 스토어에 데모 깃발·꼬리 칸이 없다 —
    //   같은 목적을 더 세게 지킨다(릴리스 assets 에 Fixtures 0 은 W1-g 구조 시험이 잰다).
    // INV-GamesStore-df2b4ca2 이식: 같은 근거(`demoTetrisRoute` 의 `#if DEBUG`) — 데모 꼬리 칸을 두지 않는다.

    /** 화면 꺼짐 방지를 실제로 거는 곳(Android 조립은 창 FLAG_KEEP_SCREEN_ON · 시험은 기록용). */
    private var idleTimerSink: ((Boolean) -> Unit)? = null
    private var idleTimerJob: Job? = null

    /** 마지막으로 싱크에 넘긴 값(같은 값은 다시 넘기지 않는다). 싱크가 없으면 null. */
    var appliedIdleTimerDisabled: Boolean? = null
        private set

    init {
        // 판이 막 시작됐다(내 신청이 수락됨 · 내가 수락함 · 앱을 다시 켜니 진행 중인 판) — 오목 화면을 연다.
        context.gomoku.presentWindow = { presentGomokuScreen() }
        // 체스도 같은 문이 필요하다. 맥에서 이 문을 안 물려 **판돈이 걸린 판을 조용히 시간패**했다.
        context.chess.presentWindow = { presentChessScreen() }
        // 테트리스도 **같은 문**이다. 안 물리면 수락·시작이 화면을 못 연다 — 테트리스는 15초 침묵(D5)이 붙어 **수락한 판이 화면 없이 그대로 진다.**
        context.tetris.presentWindow = { presentTetrisScreen() }
        // 아잉 큐브도 **같은 문**이다. 안 물리면 방장이 시작한 판이 화면 없이 흘러 시간 초과가 쌓이고 3회째 기권(꼴찌)이 된다. 스토어가 없는 조립(데스크톱)은 건너뛴다.
        context.rummy?.presentWindow = { presentRummyScreen() }
        // 방 화면을 떠나는 길은 이 문 하나를 지난다(탭 막대 · 푸시 · 딥링크 · 위젯 · 다른 대결 화면 열기).
        if (context.rummy != null) context.router.installDepartureGuard { resume -> rummyDepartureAllowed(resume) }
        // 방 화면이 설 때만 방 하트비트를 돌린다(rummyScreenDidAppear) — 어느 길로 화면 밖에 앉게 됐든(앱을 다시 켬 · 다른 게임 화면이 덮음) 모르는 사이 판돈이 걷히지 않는다.
        context.rummy?.roomHeartbeatHeld = true
        // 아잉 뒤집기도 **같은 문**이다. 안 물리면 수락·시작이 화면을 못 연다 — 신청자는 수락된 순간을 몰라 흑 30초를 흘리고 자동 착수가 쌓인다
        // (연속 3번이면 판돈째 진다). 코어가 부르는 자리 셋: `openWindow` · 수락 응답(`respond`) · 진행 판으로 처음 넘어갈 때(`noteMatchProgress`).
        // 로그아웃 `reset()` 이 부르는 `dismissWindow` 는 달지 않는다 — 폰은 로그아웃의 `router.reset()` 이 경로를 비운다. 스토어가 없는 조립은 건너뛴다.
        context.reversi?.presentWindow = { presentReversiScreen() }
        // 1:1 길건너도 **같은 문**이다(판 8 — iOS 1.0.18). 안 물리면 수락·시작이 화면을 못 연다 — 30초 준비 문이 닫히면 판돈이 돌아오지만 판은 안 선다.
        context.crossyDuel?.presentWindow = { presentCrossyDuelScreen() }
        // 언덕 드라이브 1:1 도 **같은 문**이다(수락 응답 · 판이 처음 서면 코어가 부른다 — 준비 보고는 화면이 보여야 나간다).
        context.hillDuel?.presentWindow = { presentHillDuelScreen() }
        // 판을 쥐었다 · 놓았다 → 화면 켜 두기를 다시 잰다(판이 초인종으로 시작되면 화면 수명 계기가 없다).
        context.hillDuel?.onHoldingActivityChange = { syncIdleTimer() }
        // 판이 시작되면 화면을 연다(받은 쪽이 화면을 닫고 수락만 했어도 — 준비 보고는 화면이 보여야 나간다).
        context.hillDuel?.onMatchStarted = { presentHillDuelScreen() }
        // 박치기 축구 1:1 도 **같은 문**이다(수락 응답 · 판이 처음 서면 코어가 부른다 — 준비 보고는 화면이 보여야 나간다).
        bumpSoccer?.presentWindow = { presentBumpSoccerScreen() }
        // 판을 쥐었다 · 놓았다 → 화면 켜 두기를 다시 잰다(판이 초인종으로 시작되면 화면 수명 계기가 없다).
        bumpSoccer?.onHoldingActivityChange = { syncIdleTimer() }
        // 판이 처음 진행 중으로 넘어가면(내 신청이 수락됨 · 대기방 참가 · 받은 쪽이 화면을 닫고 수락만 했어도) 화면을 연다 — 준비 보고는 화면이 보여야 나간다.
        // 아이폰 GamesStore 와 같은 갈래(12-08): **이 기기 판일 때만** 쌓는다(같은 계정 다른 기기 판에 폰 화면을 빼앗지 않는다). 연습 중이면 연습은 끝난다
        // (RULES §2.12). 앱이 뒤에 있으면 판 id 를 적어 두고 돌아올 때 쌓는다([pendingBumpSoccerPresentID] — 안 쌓으면 30초 뒤 no_show 로 닫힌다).
        bumpSoccer?.onMatchStarted = { match -> bumpSoccerMatchDidStart(match) }
        // 아잉 탱크 1:1 도 같은 문(아이폰 GamesStore 12-18 — 이 기기 판일 때만 쌓고, 앱이 뒤에 있으면 돌아올 때 쌓는다).
        context.tankDuel?.presentWindow = { presentTankDuelScreen() }
        context.tankDuel?.onHoldingActivityChange = { syncIdleTimer() }
        context.tankDuel?.onMatchStarted = { match -> tankDuelMatchDidStart(match) }
        // 1:1 알까기: 판이 처음 서면(이 기기든 같은 계정 다른 기기든) 코어가 부른다. 앱이 앞에 있을 때만 화면을 쌓는다.
        context.alkkagi?.presentWindow = { presentAlkkagiScreen() }
        // 아잉 마작: 이 기기가 연 판이 시작되면 코어가 부른다(장부 판만). 앱이 앞에 있을 때만 화면을 쌓는다.
        context.mahjong?.presentWindow = { presentMahjongScreen() }
        // 아잉 줄다리기: 수락 · 시작으로 판이 서면 코어가 부른다(20초 판 — 화면이 안 열리면 준비 보고가 늦어 판이 비어 끝난다).
        context.tug?.presentWindow = { presentTugScreen() }
        // 아잉 윷놀이: 코어가 부르는 자리는 `openWindow` 하나다(초대 말풍선 · 허브 카드). 판 시작은 방 화면이 이미 떠 있어 따로 쌓지 않는다.
        context.yut?.presentWindow = { presentYutScreen() }
    }

    // MARK: 자리 API

    /** 〔12-18 미니게임 끊긴 점수〕 망이 돌아왔다 — 못 올린 판을 백오프를 기다리지 않고 바로 민다(PhoneAppModel.networkDidReturn 이 부른다). */
    fun networkDidReturn() {
        miniGames.retryPendingSubmitAfterReconnect()
    }

    fun appDidBecomeActive() {
        isAppActive = true
        // 〔판 15 · 게임 끄고 켜기〕 앞으로 오면 스위치를 다시 읽는다(60초 스로틀 · 기다리지 않음).
        context.gameSwitches?.refresh()
        // 박치기 축구 1:1: 돌아오면 가림을 풀고 상태를 다시 읽는다(화면이 떠 있을 때). 화면 밖이면 가벼운 로비(문 먼저 · 코어 스로틀).
        bumpSoccerDidBecomeActive()
        tankDuelDidBecomeActive()
        syncAIThinker()
        // background 로 가며 끝낸 판의 제출이 네트워크로 실패했으면 **같은 토큰으로** 한 번 더(세 게임 모두 — 백오프도 푼다).
        miniGames.retryPendingSubmitAfterReconnect()
        // 켜 둔 화면의 오늘 순위 — 떠나 있는 사이 자정을 넘겼으면 어제 등수가 '오늘'로 남지 않게.
        miniGames.refreshBoardsOnReturn()
        val gomoku = context.gomoku
        // 받은 신청(탭 배지·첫 화면 카드)의 신선도. 60초 스로틀은 코어가 한다.
        gomoku.refreshInboxIfStale()
        if (isGomokuScreenVisible) {
            if (gomoku.isWindowVisible) gomoku.windowOcclusionDidChange(visible = true) else gomoku.windowDidShow()
            // background 동안 놓친 것(신청·수락·상대 수). 서버 시계는 그동안에도 흘렀다.
            context.scope.launch { gomoku.catchUp() }
        }
        // 체스: 같은 세 걸음. 체스는 시계가 **서버에서만** 흐르고 자동 착수가 없어 돌아온 순간의 따라잡기가 더 중요하다.
        val chess = context.chess
        chess.refreshLobbyIfStale()
        // INV-GamesStore-bb34b219 이식: 예전엔 여기가 `guard isChessScreenVisible else { return }` 였다. **`if` 로 바꾼 것이 계약이다** —
        //   아래 테트리스 가지가 이 함수의 꼬리에 붙으므로, guard 로 두면 "체스 화면이 안 보일 때"(= 거의 늘) 테트리스 따라잡기가
        //   **한 번도 안 돈다.** 새 게임을 더할 때도 꼬리에 guard(early return)를 쓰지 마라.
        if (isChessScreenVisible) {
            if (chess.isWindowVisible) chess.windowOcclusionDidChange(visible = true) else chess.windowDidShow()
            context.scope.launch { chess.catchUp() }
        }
        // 테트리스(P8): **깨어남은 한 번만 따라잡는다.**
        //  · 화면이 보이면 — 창이 서 있으면 가림만 풀고, 안 서 있으면 `windowDidShow()`. 그리고 `catchUp()`.
        //  · 안 보이면 — `systemDidWake()`. 받은 신청 칩과 한 사람 한 판의 `activeMatchID` 가 이 계기에 달려 있다. 체스처럼
        //    30초 스로틀을 쓰지 않는 까닭은 테트리스가 **판돈이 걸린 실시간 판**이라서다.
        // INV-GamesStore-93f09a31 이식: **두 가지를 겹쳐 부르지 마라.** `catchUp()` 과 `systemDidWake()` 는 **본문이 같다**(둘 다
        //   `refreshLobby()`). 겹쳐도 코어 `lobbyInFlight` 가드가 합치지만, `windowDidShow()` 를 화면 없이 부르면 **보이지 않는 판의 준비 보고가 나간다.**
        val tetris = context.tetris
        if (isTetrisScreenVisible) {
            if (tetris.isWindowVisible) tetris.windowOcclusionDidChange(visible = true) else tetris.windowDidShow()
            context.scope.launch { tetris.catchUp() }
        } else {
            tetris.systemDidWake()
        }
        // 아잉 큐브: 테트리스와 같은 두 가지(겹쳐 부르지 않는다) + 이 판에 쥔 자리의 하트비트를 **바로 한 번**(코어 appDidBecomeActive).
        // 꼬리에 guard 를 쓰지 않는다(위 INV-GamesStore-bb34b219 — 뒤에 올 게임을 죽인다).
        context.rummy?.let { rummy ->
            rummy.rummyAppDidBecomeActive()
            if (isRummyScreenVisible) {
                if (rummy.isWindowVisible) rummy.setWindowOccluded(false) else rummy.setWindowVisible(true)
                context.scope.launch { rummy.catchUp() }
            } else {
                rummy.systemDidWake()
            }
        }
        // 아잉 뒤집기: 체스와 같은 세 걸음이되 **두 갈래를 겹쳐 부르지 않는다**(iOS 1.0.17).
        //  · 화면이 보이면 — 창이 서 있으면 가림만 풀고(background 에서 '가림'으로 멈춘 폴링 · AI 사람 시계를 되살린다), 안 서 있으면 `windowDidShow()`.
        //    그리고 `catchUp()` 으로 background 동안 놓친 것을 읽는다(신청·수락·상대 수·서버가 대신 둔 수 — 시계는 서버에서 흘렀다).
        //  · 안 보이면 — `refreshLobbyIfStale()`(30초 스로틀). 탭 배지의 받은 신청과 한 사람 한 판의 `activeMatchID` 가 이 계기에 달려 있다.
        // 꼬리에 guard 를 쓰지 않는다(위 INV-GamesStore-bb34b219 — 뒤에 올 게임을 죽인다).
        context.reversi?.let { reversi ->
            if (isReversiScreenVisible) {
                if (reversi.isWindowVisible) reversi.windowOcclusionDidChange(visible = true) else reversi.windowDidShow()
                context.scope.launch { reversi.catchUp() }
            } else {
                reversi.refreshLobbyIfStale()
            }
        }
        // 1:1 길건너(판 8 — iOS 1.0.18): 화면이 보이면 가림을 풀거나 창을 세우고 신호 동기화 한 번, 안 보이면 가벼운 로비(30초 스로틀).
        context.crossyDuel?.let { duel ->
            if (isCrossyDuelScreenVisible) {
                if (duel.isWindowVisible) duel.windowOcclusionDidChange(visible = true) else duel.windowDidShow()
                duel.requestSync()
            } else {
                duel.refreshLobbyIfStale()
            }
        }
        context.alkkagi?.let { alk ->
            if (isAlkkagiScreenVisible) {
                if (alk.isWindowVisible) alk.windowOcclusionDidChange(visible = true) else alk.windowDidShow()
                alk.handleSignal()
            } else {
                alk.refreshLobbyIfStale()
            }
        }
        context.mahjong?.let { mj ->
            if (isMahjongScreenVisible) {
                if (mj.isWindowVisible) mj.windowOcclusionDidChange(visible = true) else mj.windowDidShow()
                mj.requestSync()
            } else {
                mj.refreshLobbyIfStale()
            }
        }
        // 아잉 줄다리기: 화면이 보이면 가림을 풀고(폴링) 신호 동기화 한 번, 안 보이면 가벼운 로비(30초 스로틀).
        context.tug?.let { tug ->
            if (isTugScreenVisible) {
                if (tug.isWindowVisible) tug.windowOcclusionDidChange(visible = true) else tug.windowDidShow()
                tug.handleSignal()
            } else {
                tug.refreshLobbyIfStale()
            }
        }
        // 아잉 윷놀이: 화면이 보이면 가림을 풀고(폴링 · 연습판 컴퓨터) 신호 동기화 한 번, 안 보이면 가벼운 로비(20초 스로틀).
        context.yut?.let { yut ->
            if (isYutScreenVisible) {
                if (yut.isWindowVisible) yut.windowOcclusionDidChange(visible = true) else yut.windowDidShow()
                yut.handleSignal()
            } else {
                yut.refreshLobbyIfStale()
            }
        }
        // 언덕 드라이브 1:1: 돌아오면 **상태 다시**(가림을 풀거나 화면을 세우고 신호 한 번 — 판 · 로비 · 보낸 신청). 화면 밖이면 가벼운 로비(문 먼저).
        context.hillDuel?.let { hill ->
            hill.appDidBecomeActive(screenVisible = isHillDuelScreenVisible)
            if (!isHillDuelScreenVisible) hill.refreshLobbyIfStale()
        }
        syncIdleTimer()
    }

    /**
     * 장면이 앞에서 물러난다(Android ON_PAUSE — iOS `.inactive`: 앱 전환 · 다중 창 · 잠금 직전). 도는 미니게임을 얼린다. 연결·폴링은 건드리지 않는다: 곧 돌아오는 일이 대부분이다.
     * 원본: Sources/CheckMobileKit/Games/GamesStore.swift:247-251 @ de5c153b.
     */
    fun sceneWillResignActive() {
        miniGames.appWillResignActive()
        // 언덕 드라이브 1:1: 누르고 있던 페달을 놓는다(페달 굳음 막기 — 손가락이 화면을 떠난 사이 차가 혼자 달리지 않게). 판은 멈추지 않는다.
        context.hillDuel?.sceneWillResignActive()
        // 박치기 축구 1:1: 누르던 단추를 놓는다(누름 굳음 막기 — 전화 · 알림 창 · 앱 전환기로 가면 놓음이 안 올 수 있다). 판은 멈추지 않는다.
        bumpSoccer?.releaseKeys()
        // 아잉 탱크 1:1: 쥔 막대를 놓는다(같은 까닭 — 판은 멈추지 않는다).
        context.tankDuel?.tankReleaseKeys()
    }

    /** 장면이 앞으로 왔다(ON_RESUME · 프로세스 ON_START). 얼어 있던 판의 상한을 재고 토큰을 챙긴다 — 자동으로 풀지는 않는다. */
    fun sceneDidComeForward() {
        miniGames.sceneDidComeForward()
    }

    fun appDidEnterBackground() {
        isAppActive = false
        // AI 탐색은 background 에서 돌지 않는다(돌아오면 처음부터 다시 생각한다).
        syncAIThinker()
        miniGames.appDidEnterBackground()
        // 오목은 **가림**으로 멈춘다 — 폴링만 멈추고 창은 닫지 않는다. `windowDidHide` 를 부르면 결과 화면인 채로 잠깐 앱을 나갔을 뿐인데
        // 그 판에서 '나간' 것이 되어(gomoku_leave) 인사 채팅이 서버에서 지워진다. 관전도 여기서 끊지 않는다.
        if (isGomokuScreenVisible && context.gomoku.isWindowVisible) context.gomoku.windowOcclusionDidChange(visible = false)
        // 체스도 **가림**이다(결과 화면 · 진행 중인 남의 판 관전을 지킨다).
        if (isChessScreenVisible && context.chess.isWindowVisible) context.chess.windowOcclusionDidChange(visible = false)
        // 테트리스도 **가림**이다. `windowDidHide()` 는 `windowDidClose()` 와 짝을 이뤄 끝난 판을 접는 길이라, 알림 하나 읽고 온 사람의
        // 결과 카드가 사라져 루비가 얼마 움직였는지 못 보고 로비로 떨어진다.
        // INV-GamesStore-e32aee34 이식: **판은 멈추지 않는다**(P7·D10). 가림은 폴링만 멈추고 눌린 키를 놓는다 — 조각은 단조 시계로 계속
        //   떨어지고, OS 가 판 루프를 재우면 서버가 15초 침묵으로 내 패(`disconnect`)로 닫는다. 그것이 의도다(화면을 가려 이득을 보는 길이
        //   없어야 한다). 그래서 화면이 **그 사실을 말한다** — "판 중에 앱을 나가면 져요".
        if (isTetrisScreenVisible && context.tetris.isWindowVisible) context.tetris.windowOcclusionDidChange(visible = false)
        // 아잉 큐브도 **가림**이다. 뒤로 가는 것은 기권이 아니다 — 정책은 코어 `appDidEnterBackground` 한 곳(서버 90초 규칙에 맡긴다).
        context.rummy?.let { rummy ->
            rummy.rummyAppDidEnterBackground()
            if (isRummyScreenVisible && rummy.isWindowVisible) rummy.setWindowOccluded(true)
        }
        // 아잉 뒤집기도 **가림**이다(체스와 같은 까닭 둘 — 결과 화면이 접히지 않고, 보던 관전이 끊기지 않는다). 가림은 폴링 · AI 사람 시계 · 뒤집기 그림만
        // 멈춘다. ★ **1:1 판은 멈추지 않는다** — 서버 시계가 흐르고 30초가 지나면 서버가 대신 둔다(연속 3번이면 패).
        context.reversi?.let { reversi ->
            if (isReversiScreenVisible && reversi.isWindowVisible) reversi.windowOcclusionDidChange(visible = false)
        }
        // 1:1 길건너도 **가림**이다(결과 카드를 지킨다). ★ 판은 멈추지 않는다 — 판 루프는 단조 시계로 흐르고 서버 시계도 흐른다.
        context.crossyDuel?.let { duel ->
            if (isCrossyDuelScreenVisible && duel.isWindowVisible) duel.windowOcclusionDidChange(visible = false)
        }
        // 1:1 알까기도 가림이다(폴링 · 관전 걸음만 쉰다 — 서버 시계는 흐른다).
        context.alkkagi?.let { alk -> if (isAlkkagiScreenVisible && alk.isWindowVisible) alk.windowOcclusionDidChange(visible = false) }
        // 아잉 마작도 가림이다(폴링 · 연습판만 멈춘다 — 루비 판은 서버 시계로 흐른다).
        context.mahjong?.let { mj -> if (isMahjongScreenVisible && mj.isWindowVisible) mj.windowOcclusionDidChange(visible = false) }
        // 아잉 줄다리기도 가림이다(폴링만 쉰다 — 판은 서버 시계로 흐르고, 결과 카드는 지킨다).
        context.tug?.let { tug -> if (isTugScreenVisible && tug.isWindowVisible) tug.windowOcclusionDidChange(visible = false) }
        // 아잉 윷놀이도 가림이다(폴링만 쉰다 — 판은 서버 시계로 흐르고 넘기면 서버가 대신 둔다).
        context.yut?.let { yut -> if (isYutScreenVisible && yut.isWindowVisible) yut.windowOcclusionDidChange(visible = false) }
        // 언덕 드라이브 1:1: **가림 + 곧바로 보고 한 번**(ON_STOP — 판 루프가 재워지기 전에 지금 거리를 서버에 남긴다). 판은 멈추지 않는다.
        context.hillDuel?.appDidEnterBackground()
        // 박치기 축구 1:1: **앱 내림 = 자리 비움 보고**(계약 §4.5 `away` — 서버가 이 시각부터 15초 몫을 센다) + 가림. 판은 멈추지 않는다.
        bumpSoccer?.let { duel ->
            duel.reportAway()
            duel.releaseKeys()
            if (isBumpSoccerScreenVisible && duel.isWindowVisible) duel.windowOcclusionDidChange(visible = false)
        }
        // 아잉 탱크 1:1: 축구와 같은 길(앱 내림 = 자리 비움 보고 + 가림 · 판은 멈추지 않는다).
        context.tankDuel?.let { duel ->
            duel.tankReportAway()
            duel.tankReleaseKeys()
            if (isTankDuelScreenVisible && duel.isWindowVisible) duel.windowOcclusionDidChange(visible = false)
        }
        syncIdleTimer()
    }

    fun reset() {
        miniGames.reset()
        isGomokuScreenVisible = false
        isChessScreenVisible = false
        isTetrisScreenVisible = false
        isRummyScreenVisible = false
        isReversiScreenVisible = false
        isCrossyDuelScreenVisible = false
        isAlkkagiScreenVisible = false
        isMahjongScreenVisible = false
        isTugScreenVisible = false
        isYutScreenVisible = false
        isHillDuelScreenVisible = false
        isBumpSoccerScreenVisible = false
        pendingBumpSoccerPresentID = null
        isTankDuelScreenVisible = false
        pendingTankDuelPresentID = null
        mahjongDismissedMatchID = null
        rummyPersonLeftScreen = false
        rummyFinalBoardMatchID = null
        rummyDeparturePrompt = null
        rummyDepartureResume = null
        rummyDepartureJob?.cancel()
        rummyDepartureJob = null
        isRummyDepartureRunning = false
        rummyUnconfirmedLeaveRoomID = null
        rummyLeftByTabNotice = null
        rummyTabLeftNoticeSeen = false
        context.rummy?.roomHeartbeatHeld = true
        pendingGomokuFocusID = null
        syncAIThinker()
        syncIdleTimer()
    }

    /** 코어 체스 스토어 문(= `context.chess`). */
    val chess: GamesBoardGameLink get() = context.chess

    /** 코어 테트리스 대결 스토어 줄임(= `context.tetris`). 화면·다른 갈래가 읽는 자리는 **두 이름이 같은 인스턴스**다. */
    val tetris: TetrisDuelStore get() = context.tetris

    /** 코어 아잉 뒤집기 스토어 줄임(= `context.reversi`). null = 이 조립에 리버시가 없다(Windows · 떼어 내기 깃발 끔) — 카드·화면 문을 세우지 않는다. */
    val reversi: ReversiStore? get() = context.reversi

    /** 코어 1:1 길건너 스토어 줄임(= `context.crossyDuel`, 판 8). null = 이 조립에 없다. */
    val crossyDuel: com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore? get() = context.crossyDuel

    /** 코어 아잉 줄다리기 스토어 줄임(= `context.tug`). null = 이 조립에 없다. */
    val tug: com.yehsung.aingcheck.core.stores.tug.TugStore? get() = context.tug

    /** 코어 아잉 윷놀이 스토어 줄임(= `context.yut`). null = 이 조립에 없다. */
    val yut: com.yehsung.aingcheck.core.stores.yut.YutStore? get() = context.yut

    /** 코어 1:1 알까기 스토어 줄임(= `context.alkkagi`, 판 8). */
    val alkkagi: com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore? get() = context.alkkagi

    /** 코어 언덕 드라이브 1:1 스토어 줄임(= `context.hillDuel`). null = 이 조립에 없다(떼어 내기 깃발 끔 · Windows). */
    val hillDuel: com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore? get() = context.hillDuel

    /** 코어 아잉 마작 스토어 줄임(= `context.mahjong`, 판 8). */
    val mahjong: com.yehsung.aingcheck.core.stores.mahjong.MahjongStore? get() = context.mahjong

    /**
     * 탭 배지: 만료 안 된 받은 오목 신청 수 + 받은 아잉 큐브 초대 수.
     *
     * 아잉 큐브를 세는 까닭: 체스·테트리스와 달리 초대 수명이 10분이고(60초 TTL 이 아니다) 'rummy' 초인종이 로비를 다시 읽어 숫자가 늦지 않는다.
     * 잠긴 빌드는 코어가 0 을 낸다(§8-17 #1).
     *
     * INV-GamesStore-7d3fdc37 이식: **체스 신청은 아직 안 센다.** 체스는 받은함 RPC 가 없어 받은 신청을 `chess_lobby` 로만 알고, 그 조회는
     * 허브·체스 화면에서만 나간다 — 배지에 넣으면 "60초 TTL 짜리 숫자가 30초 스로틀로 갱신되는" 꼴이 되어 없는 신청을 가리키거나 놓친다.
     * INV-GamesStore-3d7a8f45 이식: **테트리스 신청도 안 센다**(P5 — 같은 근거다). 받은 신청이 `tetris_lobby` 응답에만 실려 오고 그 조회는
     * **게임 탭·테트리스 화면에서만** 나간다. 알리는 자리는 **둘**이다: 게임 탭 테트리스 카드의 "받은 신청" 칩 · 테트리스 화면 로비 맨 위 신청 카드.
     *
     * **아잉 뒤집기 신청도 센다**(판 7 — iOS 1.0.17 `badgeCount` 와 같은 근거): 초인종을 잇는다('reversi' → `handleSignal` → 판이 없으면 로비). 신청이 오면
     * 그 자리에서 로비를 읽어 `me.incoming` 을 갈아 끼우고, 60초 만료는 코어 타이머가 `incoming` 에서 걷는다 — 숫자가 30초 스로틀에 묶이지 않는다.
     * 차단 거울·판돈 깃발(§8-17 #1 — 잠긴 빌드는 0)을 거친 값(`visibleIncomingInvites`)을 센다. 스토어가 없는 조립(떼어 내기 깃발 끔)은 판 7 이전 값 그대로다.
     */
    /**
     * 〔판 13 · G14〕 받은 **오목** 신청 수 — 게임 탭 오목 카드의 칩 · 한 줄이 쓴다(아이폰 `GamesStore.gomokuIncomingCount` 와 같은 값).
     * [badgeCount] 는 탭 배지 몫이라 다른 게임 신청까지 센다 — 오목 카드가 그것을 쓰면 뒤집기 신청만 와도 '받은 신청 N건'이라 말한다.
     */
    val gomokuIncomingCount: Int
        get() = context.gomoku.pendingIncomingInviteCount

    /** 〔판 15 · 게임 끄고 켜기〕 서버가 이 게임(스위치 키 — [com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys])을 꺼 두었는가. 모르면 켜짐. */
    fun isSwitchedOff(key: String): Boolean = context.gameSwitches?.isOff(key) == true

    /** 꺼진 게임이면 0(받은 신청 배지에서 뺀다 — 계약 §5). */
    private inline fun whenOn(key: String, count: () -> Int?): Int = if (isSwitchedOff(key)) 0 else (count() ?: 0)

    val badgeCount: Int
        get() = whenOn(K.gomoku) { context.gomoku.pendingIncomingInviteCount } + whenOn(K.rummy) { context.rummy?.pendingIncomingInviteCount } +
            whenOn(K.reversi) { context.reversi?.visibleIncomingInvites?.size } +
            // 1:1 길건너(판 8 — iOS 1.0.18 badgeCount): 초인종을 잇고 만료는 코어 타이머가 걷는다(뒤집기와 같은 근거). 판돈 깃발이 꺼진 빌드는 수락할 수 없어 0.
            whenOn(K.crossyDuel) { context.crossyDuel?.takeIf { it.duelsEnabled }?.visibleIncomingInvites?.size } +
            whenOn(K.alkkagi) { context.alkkagi?.takeIf { it.duelsEnabled }?.visibleIncomingInvites?.size } +
            // 아잉 마작도 받은 초대가 `mahjong_lobby` 로 온다(초대 수명 10분 · 초인종이 로비를 다시 읽는다 — 큐브와 같은 근거).
            whenOn(K.mahjong) { context.mahjong?.takeIf { it.duelsEnabled }?.visibleInvites?.size } +
            // 아잉 줄다리기: 받은 신청이 `tug_lobby` 로 온다(초인종 'tug' 가 로비를 다시 읽는다 · 만료는 코어가 걷는다).
            whenOn(K.tug) { context.tug?.takeIf { it.duelsEnabled }?.visibleInvites?.size } +
            // 아잉 윷놀이: 받은 초대가 `yut_lobby` 로 온다(초인종 'yut' 가 로비를 다시 읽는다 · 10분 만료는 코어가 걷는다). 루비를 걸지 않아 판돈 깃발과 상관없다.
            whenOn(K.yut) { context.yut?.visibleInvites?.size } +
            // 언덕 드라이브 1:1: 서버 문이 닫혀 있으면 코어 `visibleInvites` 가 빈 목록이다(규칙 5 — 배지도 같이 숨는다). 판돈 깃발이 꺼진 빌드도 0.
            whenOn(K.hillDuel) { context.hillDuel?.takeIf { it.duelsEnabled }?.visibleInvites?.size } +
            // 박치기 축구 1:1: 서버 문이 닫혀 있으면 코어 `visibleInvites` 가 빈 목록이다(배지도 같이 숨는다).
            whenOn(K.bumpSoccer) { bumpSoccer?.visibleInvites?.size } +
            // 아잉 탱크 1:1: 서버 문이 닫혀 있으면 코어 `visibleInvites` 가 빈 목록이다(배지도 같이 숨는다).
            whenOn(K.tankDuel) { context.tankDuel?.visibleInvites?.size }

    /** 게임 탭이 보여 주는 루비 잔액 — **공유 미러**를 먼저 읽는다(나 탭 상점 구매가 미러만 적는다). 미러를 모르면 테트리스 코어 값. */
    val rubyBalance: Long? get() = context.sharedRubyBalance ?: context.tetris.rubyBalance

    /**
     * 오목 로비의 **상대 고르기 목록** — 메시지 탭에서 차단해 숨긴 사람을 걷어낸 것. 화면이 읽는 자리는 여기 하나다.
     *
     * 차단 확인 시트가 "사람 찾기와 오목 신청에서 서로 보이지 않아요" 라고 약속하는데, 코어 `users` 는 서버 로비 응답 그대로라 방금 차단한
     * 사람이 [도전] 버튼과 함께 그대로 서 있었다 — 사용자가 방금 읽은 세 줄 중 한 줄이 눈앞에서 거짓이 된다(메시지 탭 `filteredDirectory` 와
     * 같은 근거 · 같은 방식). **거르는 것은 화면이 읽는 이 자리뿐**이다: 코어 목록은 서버가 답한 그대로 둬야 차단이 실패했을 때 그대로 돌아온다.
     * 서버도 로비 응답에서 서로 차단한 사람을 빼 줘야 **반대쪽**에서도 사라진다(`gomoku_lobby`).
     *
     * [gomoku] 는 오목 스토어(W2-d — [GamesLobbyRoster] 를 구현한다). 게임 탭 스토어는 그 사용자 타입을 모르므로 화면이 넘긴다.
     */
    fun <U> gomokuLobbyUsers(gomoku: GamesLobbyRoster<U>): List<U> = hidingBlockedPeers(gomoku.lobbyUsers, gomoku::lobbyUserID)

    /**
     * 체스 로비의 **상대 고르기 목록** — 같은 근거·같은 방식(위 오목 주석). 코어 `visibleUsers` 는 스토어가 쥔 `hiddenPeerIDs`(폰은 안
     * 채운다)까지 거른 값이고, 거기에 메시지 탭의 차단 목록을 한 번 더 겹친다. **정렬은 하지 않는다** — 코어 `applyLobby` 가 서버와 같은
     * 규칙(근무 중·가능 → 대국 중 → …)으로 이미 맞춰 뒀고, 화면이 다시 정렬하면 두 규칙이 갈린다.
     */
    fun <U> chessLobbyUsers(chess: GamesLobbyRoster<U>): List<U> = hidingBlockedPeers(chess.lobbyUsers, chess::lobbyUserID)

    /**
     * 테트리스 로비의 상대 고르기 목록 — 같은 근거·같은 방식(위 두 주석). 코어 `visibleUsers` 는 스토어가 쥔 `hiddenPeerIDs` 까지
     * 거른 값이고, 거기에 메시지 탭의 차단 목록을 한 번 더 겹친다. **정렬은 하지 않는다**(코어 `applyLobby` 가 서버와 같은 규칙으로 이미
     * 맞춰 뒀다 — 화면이 다시 정렬하면 두 규칙이 갈린다).
     */
    val tetrisLobbyUsers: List<TetrisDuelUser>
        get() = hidingBlockedPeers(context.tetris.visibleUsers) { it.id }

    /**
     * 아잉 뒤집기 로비의 상대 고르기 목록 — 같은 근거·같은 방식(위 세 주석). 코어 `visibleUsers` 는 차단 거울([syncReversiHiddenPeers])까지 거른 값이고,
     * 거기에 메시지 탭의 차단 목록을 **지금 값으로** 한 번 더 겹친다. **정렬은 하지 않는다**(코어 `sortedForLobby` 가 이미 맞춰 뒀다). 스토어가 없으면 빈 목록.
     */
    val reversiLobbyUsers: List<ReversiUser>
        get() = hidingBlockedPeers(context.reversi?.visibleUsers ?: emptyList()) { it.id }

    /** 세 로비가 같은 규칙으로 거른다: 메시지 탭 차단 목록이 비면 코어 목록 그대로(같은 순서), 아니면 그 사람만 뺀다. */
    private fun <U> hidingBlockedPeers(users: List<U>, id: (U) -> String): List<U> {
        val hidden = context.hiddenBlockedPeerIDs
        if (hidden.isEmpty()) return users
        return users.filter { id(it) !in hidden }
    }

    // MARK: 한 사람 한 판 (B8 — 세 방향)

    /**
     * 사람과의 **오목** 판이 지금 흐르고 있는가. 둘을 뺀다: **AI 판**과 **끝난 판**(결과 화면은 판이 아니다).
     * 서버가 말한 진행 판 id(`activeMatchID`)는 들고 있는 판이 없어도 참이다 — 앱을 막 켠 사람의 판이 그 갈래다.
     */
    val hasLiveGomokuMatch: Boolean
        get() {
            val gomoku = context.gomoku
            if (gomoku.activeMatchID != null) return true
            if (!gomoku.hasUnfinishedMatch) return false
            return !gomoku.isAIMatch
        }

    /** 사람과의 **체스** 판이 지금 흐르고 있는가(위와 같은 규칙 — 로봇 판·끝난 판은 아니다). */
    val hasLiveChessMatch: Boolean
        get() {
            val chess = context.chess
            if (chess.activeMatchID != null) return true
            if (!chess.hasUnfinishedMatch) return false
            return !chess.isAIMatch
        }

    /**
     * 사람과의 **테트리스** 대결이 지금 흐르고 있는가. 테트리스에는 AI 판이 없으므로 가를 것이 하나 적다.
     *
     * INV-GamesStore-a5e996d5 이식: **`activeMatchID` 를 먼저 본다**(오목·체스와 같은 순서). 서버가 말한 진행 판 id 는 **들고 있는 판이
     *   없어도 참**이고, 그 틈이 테트리스에서는 **열린 채로 남을 수 있다**: 로비 응답이 `active_match_id` 를 주면 코어가 곧바로
     *   `refreshMatch` 를 쏘지만 그 `tetris_state` 가 네트워크로 실패하면 `match` 는 영영 null 인 채 id 만 남는다. 그 사이 오목·체스 입구가
     *   열려 있고, 그 길로 오목을 수락하면 흐르던 테트리스 판은 15초 침묵으로 **판돈째 진다**(D5). 닫는 쪽으로 틀리는 것이 맞다.
     */
    val hasLiveTetrisMatch: Boolean
        get() {
            val tetris = context.tetris
            if (tetris.activeMatchID != null) return true
            val match = tetris.match ?: return false
            return !match.isFinished
        }

    /**
     * 사람과의 **아잉 큐브** 방·판이 지금 있는가. 서버 `chess__busy` 와 같은 술어다 — 모으는 방에 앉았거나(joined) 판 중(playing).
     * 서버가 말한 내 방·판 id 는 들고 있는 것이 없어도 참이다(테트리스와 같은 까닭 — 닫는 쪽으로 틀리는 것이 맞다). 단 **그 판을 들고 있으면 그 판으로 판단한다**(로비 id 는 낡을 수 있다 —
     * 끝난 판 · 내가 기권한 자리는 구경이다. 로비 재조회가 실패하면 id 가 남아 입구가 닫힌 채로 굳는다. iOS `hasLiveRummyMatch` 와 같다).
     */
    val hasLiveRummyMatch: Boolean
        get() {
            val rummy = context.rummy ?: return false
            val active = rummy.activeMatchID
            if (active != null && rummy.match?.id != active) return true
            return rummy.holdsLiveSeat
        }

    /**
     * 사람과의 **아잉 뒤집기** 판이 지금 흐르고 있는가(오목·체스와 같은 규칙 — AI 연습 판·끝난 판은 아니다). 스토어가 없는 조립은 늘 false.
     * ★ `activeMatchID` 를 먼저 본다(테트리스 주석과 같은 근거): 로비가 진행 판 id 를 주면 코어가 곧바로 `reversi_state` 를 쏘지만, 그 조회가 실패하면
     *   `match` 는 null 인 채 id 만 남는다. 그 틈에 오목을 수락하면 흐르던 리버시 판은 30초마다 서버가 대신 두고 3번째에 **판돈째 진다**. AI 판 id 는
     *   이 칸에 오르지 않는다(서버 판만 적는다).
     * ★ 같은 계정의 **다른 기기**(맥)가 두는 판도 막는다 — 한 사람은 한 판만이다(서버 `game__busy_users` 도 기기를 가리지 않는다).
     */
    val hasLiveReversiMatch: Boolean
        get() {
            val reversi = context.reversi ?: return false
            if (reversi.activeMatchID != null) return true
            val match = reversi.match ?: return false
            return !match.isFinished && !match.isAI
        }

    /**
     * **AI 연습 판**이 지금 진행 중인가(끝난 판은 아니다). 서버는 이 판을 볼 수 없다(행이 없다). 코어 `challenge`·`respond` 에는 AI 가드가 없어 1:1 판이
     * 서는 순간 두던 AI 판이 문구 없이 버려진다 — 신청은 [com.yehsung.aingcheck.core.stores.reversi.GamesReversiChallengeGate] 가, 수락은 화면 확인이 막는다.
     */
    /** 언덕 드라이브 1:1 진행 판. 서버가 말한 id(`active_match_id`) 또는 들고 있는 안 끝난 판. */
    val hasLiveHillDuelMatch: Boolean
        get() {
            val hill = context.hillDuel ?: return false
            if (hill.lobby?.me?.activeMatchId != null) return true
            val match = hill.match ?: return false
            return !match.isFinished
        }

    /** 언덕 드라이브 1:1 입구 막기(한 사람 한 판) — 다른 판이 흐르면 그 게임. */
    val hillDuelEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /**
     * 게임 탭에 언덕 1:1 입구(카드 · 방 칸)가 서는가(규칙 5) — 스토어가 있고 **서버 문이 열렸을 때만**. 문이 닫히면 카드 · 받은 신청 칩 · 탭 배지 ·
     * 방 칸이 함께 숨는다(배지는 [badgeCount] 가 코어 `visibleInvites` 로 센다 — 문이 닫히면 빈 목록).
     */
    val hillDuelEntryVisible: Boolean get() = context.hillDuel?.doorOpen == true

    /** 1:1 길건너 진행 판(사람끼리뿐). 서버가 말한 id 또는 들고 있는 안 끝난 판(판 8 — iOS 1.0.18). */
    val hasLiveCrossyDuelMatch: Boolean
        get() {
            val duel = context.crossyDuel ?: return false
            if (duel.activeMatchID != null) return true
            val match = duel.match ?: return false
            return !match.isFinished
        }

    /** 아잉 줄다리기 진행 판(사람끼리뿐 — 연습은 서버 판이 아니다). 서버가 말한 진행 판 id 도 본다(같은 계정 다른 기기의 판). */
    val hasLiveTugMatch: Boolean
        get() {
            val tug = context.tug ?: return false
            if (tug.hasLiveMatch) return true
            return tug.lobby?.me?.activeMatchId != null
        }

    /**
     * 아잉 윷놀이 자리(사람끼리뿐 — 연습은 서버 판이 아니다). 판 중만이 아니라 **방에 앉은 것**도 센다 — 서버 `game__busy_users()` 가 윷 방 joined 를
     * 바쁨으로 보므로(마작과 같다), 방에 앉은 채 다른 게임을 신청하면 서버가 busy 로 돌려보낸다. 서버가 말한 내 방 · 진행 판 id 도 본다(같은 계정 다른 기기).
     */
    val hasLiveYutMatch: Boolean
        get() {
            val yut = context.yut ?: return false
            if (yut.hasLiveMatch || yut.shownRoom != null || yut.matchToReturn != null) return true
            val me = yut.lobby?.me ?: return false
            return me.activeMatchId != null || me.room != null
        }

    /** 1:1 알까기 진행 판(사람끼리뿐 — 연습은 서버 판이 아니다). */
    val hasLiveAlkkagiMatch: Boolean
        get() {
            val state = context.alkkagi?.state ?: return false
            return state.phase != com.yehsung.aingcheck.core.wire.games.AlkkagiMatchPhase.finished
        }

    /** 아잉 마작 자리(서버 방에 앉았거나 판을 두는 중 — 서버 `game__busy_users` 의 joined · playing 과 같은 뜻). 연습판은 서버 자리가 아니다. */
    val hasLiveMahjongSeat: Boolean
        get() {
            val mahjong = context.mahjong ?: return false
            val header = mahjong.match?.match
            if (header != null && (mahjong.match?.mySeat != null || header.matchStatus == com.yehsung.aingcheck.core.stores.mahjong.MahjongMatchStatus.forming)) {
                return header.matchStatus == com.yehsung.aingcheck.core.stores.mahjong.MahjongMatchStatus.forming ||
                    header.matchStatus == com.yehsung.aingcheck.core.stores.mahjong.MahjongMatchStatus.active
            }
            return mahjong.lobbyRoom != null
        }

    val hasLiveReversiAIGame: Boolean
        get() {
            val reversi = context.reversi ?: return false
            val match = reversi.match ?: return false
            return reversi.reversiIsAIMatch && !match.isFinished
        }

    /** 체스 입구를 막는 까닭(없으면 null). 오목·테트리스·큐브·리버시 판이 흐르면 체스를 신청·수락할 수 없다 — 서버도 같은 판정을 한다. */
    val chessEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /**
     * 오목 입구를 막는 까닭(없으면 null).
     * INV-GamesStore-a6af4558 이식: **이 방향은 클라밖에 막는 데가 없다** — 서버의 오목 게이트는 체스·테트리스를 모른다.
     * 안 막으면 체스 중인 사람이 오목을 수락해 체스를 시간패한다.
     */
    val gomokuEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /**
     * 테트리스 입구를 막는 까닭(없으면 null). 테트리스는 **판돈이 걸린 실시간 판**이라 막는 쪽이 더 무겁다 —
     * 오목·체스 판을 두는 중에 테트리스를 수락하면 그 판은 15초 침묵으로 **진다**(서버 D5).
     */
    val tetrisEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /**
     * 아잉 큐브 입구(방 만들기 · 참가)를 막는 까닭(없으면 null). 넷째 방향이다 — 다른 판을 두는 중에 방에 앉으면 시작 때 서버가 빠뜨리거나(`seats_dropped`)
     * 그 판을 시간패한다. 만들기·참가는 서버도 `busy` 로 막지만 화면이 먼저 말한다.
     */
    val rummyEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /**
     * 아잉 뒤집기 입구를 막는 까닭(없으면 null) — 다섯 방향의 마지막 하나. 서버도 막는다(`reversi_challenge`·`reversi_respond` 가 `game__busy_users` 를 본다) —
     * 이 값은 **어느 판 때문인지** 화면이 먼저 말하게 한다. 판돈 걸린 다른 판을 두는 중에 리버시를 수락하면 그 판이 시간패한다(테트리스는 15초 침묵).
     */
    val reversiEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /** 1:1 길건너 입구 막기(판 8 — iOS 1.0.18) — 다른 1:1 중 하나가 흐르면 그 까닭을 먼저 말한다(서버도 `game__busy_users` 로 막는다). */
    val crossyDuelEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /** 1:1 알까기 입구 막기(판 8 — iOS 1.0.18) — 다른 1:1 중 하나가 흐르면 그 까닭을 먼저 말한다(서버도 막는다). */
    val alkkagiEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /**
     * 아잉 줄다리기 입구(신청 · 수락 · 연습) 막기 — 다른 1:1 중 하나가 흐르면 그 까닭을 먼저 말한다(서버 초안도 `game__busy_users` 로 막는다).
     * 연습도 막는다 — 맥과 같다(다른 판을 두는 중에 20초 연습을 돌리면 그 판의 차례를 놓친다).
     */
    val tugEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /**
     * 아잉 윷놀이 입구(방 만들기 · 참가 · 연습) 막기 — 다른 1:1 중 하나가 흐르면 그 까닭을 먼저 말한다(서버 초안도 `game__busy_users` 로 막는다).
     * 연습도 막는다 — 줄다리기와 같다(다른 판을 두는 중에 연습을 돌리면 그 판의 차례를 놓친다).
     */
    val yutEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveMahjongSeat) return GamesBusyGame.mahjong
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    /** 아잉 마작 입구 막기(판 8 — iOS 1.0.18) — 다른 일곱 판 중 하나가 흐르면 그 까닭을 먼저 말한다(서버도 시작 · 참가에서 막는다). */
    val mahjongEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveTankDuelMatch) GamesBusyGame.tankDuel else null
        }

    // MARK: 〔판 14〕 그룹 게임 잠그기 (CONTRACT-GGL §4 · §4-3 · 인계 §4 '게임 목록 · 입구')

    /** 막힘 키(§2) — 1:1 테트리스 · 길건너는 혼자 판과 한 키다. */
    private fun blockKey(game: GamesBusyGame): String = when (game) {
        GamesBusyGame.gomoku -> GameBlockKeys.gomoku
        GamesBusyGame.chess -> GameBlockKeys.chess
        GamesBusyGame.tetris -> GameBlockKeys.tetris
        GamesBusyGame.rummy -> GameBlockKeys.rummy
        GamesBusyGame.reversi -> GameBlockKeys.reversi
        GamesBusyGame.crossyDuel -> GameBlockKeys.crossy
        GamesBusyGame.alkkagi -> GameBlockKeys.alkkagi
        GamesBusyGame.mahjong -> GameBlockKeys.mahjong
        GamesBusyGame.tug -> GameBlockKeys.tug
        GamesBusyGame.yut -> GameBlockKeys.yut
        GamesBusyGame.hillDuel -> GameBlockKeys.hill
        GamesBusyGame.bumpSoccer -> GameBlockKeys.bumpSoccer
        GamesBusyGame.tankDuel -> GameBlockKeys.tank
    }

    /**
     * 그 게임에 **하던 판**(사람 판 · 서버가 말한 진행 판 id · 컴퓨터 상대 판 · 앉은 방)이 있는가. 있으면 막혀도 입구를 열어 둔다 —
     * §4-3 "하던 판은 끝까지"(판이 끝나 목록으로 돌아오면 자물쇠가 선다). 닫는 쪽이 아니라 **여는 쪽**으로 틀리는 것이 맞다: 서버가 새 판은 어차피 막는다.
     */
    private fun hasOngoing(game: GamesBusyGame): Boolean = when (game) {
        GamesBusyGame.gomoku -> hasActiveGomokuMatch
        GamesBusyGame.chess -> hasActiveChessMatch
        GamesBusyGame.tetris -> hasLiveTetrisMatch
        GamesBusyGame.rummy -> hasLiveRummyMatch
        GamesBusyGame.reversi -> hasLiveReversiMatch || hasLiveReversiAIGame
        GamesBusyGame.crossyDuel -> hasLiveCrossyDuelMatch
        GamesBusyGame.alkkagi -> hasLiveAlkkagiMatch
        GamesBusyGame.mahjong -> hasLiveMahjongSeat
        // 〔판 14〕 줄다리기 · 윷놀이 — 사람 판(윷은 앉은 방까지)과 컴퓨터 연습판(서버를 안 거침)이 끝나기 전에는 열어 둔다.
        GamesBusyGame.tug -> hasLiveTugMatch || hasLiveTugPractice
        GamesBusyGame.yut -> hasLiveYutMatch || hasLiveYutPractice
        GamesBusyGame.hillDuel -> hasLiveHillDuelMatch
        GamesBusyGame.bumpSoccer -> hasLiveBumpSoccerMatch
        GamesBusyGame.tankDuel -> hasLiveTankDuelMatch
    }

    /** 〔판 14〕 줄다리기 컴퓨터 연습판이 흐르는 중(끝나기 전). 하던 판은 끝까지(§4-3). */
    val hasLiveTugPractice: Boolean
        get() = context.tug?.match?.let { it.isPractice && !it.isFinished } ?: false

    /** 〔판 14〕 윷놀이 컴퓨터 연습판이 흐르는 중(승부가 나기 전). */
    val hasLiveYutPractice: Boolean
        get() = context.yut?.practice?.let { it.game.winnerSide == null } ?: false

    /**
     * **로봇 체스 판**이 지금 진행 중인가(끝난 판은 아니다).
     * INV-GamesStore-8001b21f 이식: 서버는 이 판을 **볼 수 없다.** `chess__busy` 는 `chess_matches`·`gomoku_matches` 만 보고 로봇 판은 서버에
     *   행이 없다. 그래서 로봇 판 중 → 1:1 신청·수락은 그대로 나간다(코어 `challenge` 에 `isAIMatch` 가드가 없다). 그러면 1:1 판이 서는 순간
     *   두던 로봇 판이 말없이 사라진다 — 신청은 게이트가([GamesChessChallengeGate]·[GamesChessStakeSend]), 수락은 확인 시트(화면)가 막는다.
     */
    val hasLiveChessRobotGame: Boolean
        get() {
            val chess = context.chess
            return chess.isAIMatch && chess.hasUnfinishedMatch
        }

    // MARK: 첫 화면

    /** 게임 탭 첫 화면이 보였다: 카드의 오늘 최고·순위 · 받은 신청. */
    fun hubDidAppear() {
        // 〔판 15 · 게임 끄고 켜기〕 게임 탭을 열면 스위치를 다시 읽는다(로그인 전에도 — anon 함수 · 60초 스로틀).
        context.gameSwitches?.refresh()
        if (!context.sessionStore.isSignedIn) return
        miniGames.refreshSummariesIfStale()
        context.gomoku.refreshInboxIfStale()
        // 체스는 **받은함 RPC 가 없다** — 받은 신청·진행 중 판·내 전적이 전부 `chess_lobby` 의 `me` 로 온다. 허브에서 한 번 당긴다(30초 스로틀).
        // INV-GamesStore-5bfb7b2a 이식: 조회를 더하는 값은 **한 사람 한 판**이다: 이 조회가 없으면 앱을 막 켠 사람의 `activeMatchID` 가 null 이라
        //   체스 판이 흐르는 중에도 오목 카드가 열려 있고, 그 길로 오목을 수락하면 체스가 시간패한다.
        // 가벼운 로비에는 전적이 없다 — 카드의 전적을 아직 모를 때 한 번만 전체로 읽는다(그 뒤로는 판 끝 · 화면 열기 · 당겨서 새로고침이 새로 준다). 아래 셋도 같다.
        context.chess.refreshLobbyIfStale(users = !context.chess.knowsRecord)
        // 테트리스도 **받은함 RPC 가 없다**(P5) — 받은 신청·보낸 신청·진행 중 판 id·내 전적이 전부 `tetris_lobby` 의 `me` 로 온다.
        // INV-GamesStore-3a18e01e 이식: 이 조회가 없으면 **둘이 함께 죽는다**: ① 카드의 "받은 신청" 칩이 영영 비어 있다(받은 신청을 알 자리가
        //   통째로 사라진다), ② 앱을 막 켠 사람의 `activeMatchID` 가 null 이라 테트리스 판이 흐르는 중에도 오목·체스 카드가 열려 있다.
        context.tetris.refreshLobbyIfStale(users = context.tetris.record == null)
        // 아잉 큐브도 받은함 RPC 가 없다 — 받은 초대(배지)·내 방·판 id 가 전부 `rummy_lobby` 로 온다(30초 스로틀 · 잠긴 빌드는 코어가 안 낸다).
        context.rummy?.let { it.refreshLobbyIfStale(users = it.lobby?.me?.games == null) }
        // 아잉 뒤집기도 **받은함 RPC 가 없다** — 받은 신청·보낸 신청·진행 판 id·전적이 전부 `reversi_lobby` 의 `me` 로 온다. 허브에서 한 번 당긴다(30초
        // 스로틀 — 로비는 사람마다 `reversi_capable` 을 부르는 무거운 조회라 스로틀을 꼭 지난다). 빠지면 둘이 함께 죽는다: ① 카드 칩과 탭 배지가 다음 초인종까지
        // 비고, ② 앱을 막 켠 사람의 `activeMatchID` 가 null 이라 리버시 판(같은 계정 맥의 판 포함)이 흐르는 중에도 다른 카드가 열려 있다.
        if (context.reversi != null) {
            syncReversiHiddenPeers()
            context.reversi?.let { it.refreshLobbyIfStale(users = it.record == null) }
        }
        // 1:1 길건너도 받은함 RPC 가 없다 — 받은 신청 · 진행 판 id 가 `crossy_duel_lobby` 로 온다(30초 스로틀).
        if (context.crossyDuel != null) {
            syncCrossyDuelHiddenPeers()
            context.crossyDuel?.refreshLobbyIfStale()
        }
        // 1:1 알까기도 받은함 RPC 가 없다 — 받은 신청 · 진행 판이 가벼운 `alkkagi_lobby` 로 온다(30초 스로틀).
        if (context.alkkagi != null) {
            syncAlkkagiHiddenPeers()
            context.alkkagi?.refreshLobbyIfStale()
        }
        // 아잉 마작도 받은 초대 · 내 방 · 진행 판 id 가 `mahjong_lobby` 로 온다(코어 스로틀).
        if (context.mahjong != null) {
            syncMahjongHiddenPeers()
            context.mahjong?.refreshLobbyIfStale()
        }
        // 아잉 줄다리기도 받은 신청 · 진행 판 id 가 `tug_lobby` 로 온다(30초 스로틀).
        if (context.tug != null) {
            syncTugHiddenPeers()
            context.tug?.refreshLobbyIfStale()
        }
        // 아잉 윷놀이도 받은 초대 · 내 방 · 진행 판 id 가 `yut_lobby` 로 온다(20초 스로틀).
        if (context.yut != null) {
            syncYutHiddenPeers()
            context.yut?.refreshLobbyIfStale()
        }
        // 언덕 드라이브 1:1 도 받은함 RPC 가 없다 — 받은 신청 · 진행 판 id 가 `hill_duel_lobby` 로 온다. 코어가 **문부터** 묻고(10분 스로틀) 닫혀 있으면 로비를 부르지 않는다.
        if (context.hillDuel != null) {
            syncHillDuelHiddenPeers()
            context.hillDuel?.refreshLobbyIfStale()
        }
        // 박치기 축구 1:1 도 받은함 RPC 가 없다 — 받은 신청 · 진행 판 id 가 `bump_soccer_lobby` 로 온다. 코어가 **문부터** 묻고 닫혀 있으면 로비를 부르지 않는다.
        if (bumpSoccer != null) {
            syncBumpSoccerHiddenPeers()
            bumpSoccer?.refreshLobbyIfStale()
        }
        // 아잉 탱크 1:1 도 같은 길(받은 신청 · 진행 판 id 가 `tank_duel_lobby` 로 온다 — 코어가 문부터 묻는다).
        if (context.tankDuel != null) {
            syncTankDuelHiddenPeers()
            context.tankDuel?.refreshLobbyIfStale()
        }
    }

    /** 차단 거울(맥 `WorkTimerStore` 의 `yut.hiddenPeerIDs = blockHiddenPeerIDs` 와 같은 길). 코어는 소문자 uuid. */
    fun syncYutHiddenPeers() {
        val yut = context.yut ?: return
        val hidden = context.hiddenBlockedPeerIDs.map { it.lowercase() }.toSet()
        if (yut.hiddenPeerIDs != hidden) yut.hiddenPeerIDs = hidden
    }

    /** 차단 거울(맥 `WorkTimerStore` 의 `tug.hiddenPeerIDs = blockHiddenPeerIDs` 와 같은 길). 코어는 소문자 uuid. */
    fun syncTugHiddenPeers() {
        val tug = context.tug ?: return
        val hidden = context.hiddenBlockedPeerIDs.map { it.lowercase() }.toSet()
        if (tug.hiddenPeerIDs != hidden) tug.hiddenPeerIDs = hidden
    }

    /** 차단 거울(맥 `WorkTimerStore` 의 `hillDuel.hiddenPeerIDs = blockHiddenPeerIDs` 와 같은 길). 코어는 소문자 uuid. */
    fun syncHillDuelHiddenPeers() {
        val hill = context.hillDuel ?: return
        val hidden = context.hiddenBlockedPeerIDs.map { it.lowercase() }.toSet()
        if (hill.hiddenPeerIDs != hidden) hill.hiddenPeerIDs = hidden
    }

    /** 차단 거울(맥 `WorkTimerStore` 의 `mahjong.setHiddenPeers(…)` 와 같은 길). */
    fun syncMahjongHiddenPeers() {
        val mj = context.mahjong ?: return
        val hidden = context.hiddenBlockedPeerIDs.mapNotNull { com.yehsung.aingcheck.core.wire.SwiftUUID.parse(it) }.toSet()
        if (mj.hiddenPeerIDs != hidden) mj.setHiddenPeers(hidden)
    }

    fun syncAlkkagiHiddenPeers() {
        val alk = context.alkkagi ?: return
        val hidden = context.hiddenBlockedPeerIDs.map { it.lowercase() }.toSet()
        if (alk.hiddenPeerIDs != hidden) alk.hiddenPeerIDs = hidden
    }

    /** 차단 거울(맥 `WorkTimerStore` 의 `crossyDuel.hiddenPeerIDs = blockHiddenPeerIDs` 와 같은 길). 코어는 소문자 uuid. */
    fun syncCrossyDuelHiddenPeers() {
        val duel = context.crossyDuel ?: return
        val hidden = context.hiddenBlockedPeerIDs.map { it.lowercase() }.toSet()
        if (duel.hiddenPeerIDs != hidden) duel.hiddenPeerIDs = hidden
    }

    /**
     * 아잉 뒤집기 차단 거울(맥 `WorkTimerStore` 의 `reversi.hiddenPeerIDs = blockHiddenPeerIDs` 와 같은 길). 코어가 로비 사람·받은 신청·탭 배지를 이 집합으로
     * 거른다. 코어 id 는 소문자 uuid 라 소문자로 맞춘다. 같은 값이면 쓰지 않는다(관찰을 깨우지 않게). 폰 조립은 메시지 탭의 차단 변화 때도 같은 값을 넣는다.
     */
    fun syncReversiHiddenPeers() {
        val reversi = context.reversi ?: return
        val hidden = context.hiddenBlockedPeerIDs.map { it.lowercase() }.toSet()
        if (reversi.hiddenPeerIDs != hidden) reversi.hiddenPeerIDs = hidden
    }

    /** 오목 카드의 한 줄 재료: 진행 중인 판이 있는가(서버가 말한 진행 판 id 또는 들고 있는 끝나지 않은 판). */
    val hasActiveGomokuMatch: Boolean get() = context.gomoku.hasUnfinishedMatch || context.gomoku.activeMatchID != null

    /** 체스 카드의 한 줄 재료(위와 같은 뜻 — **로봇 판도 포함**이다). */
    val hasActiveChessMatch: Boolean get() = context.chess.hasUnfinishedMatch || context.chess.activeMatchID != null

    /**
     * 테트리스 카드의 한 줄 재료. 지금은 [hasLiveTetrisMatch] 와 **같은 값**이다 — 테트리스에는 AI·로봇 판이 없다.
     * 그래도 **이름을 따로 둔다**: 저쪽은 *다른 게임 입구를 막는 판정*이고 이쪽은 *카드 한 줄의 재료*다.
     */
    val hasActiveTetrisMatch: Boolean
        get() {
            val tetris = context.tetris
            val match = tetris.match
            if (match != null && !match.isFinished) return true
            return tetris.activeMatchID != null
        }

    /**
     * 아잉 뒤집기 카드의 한 줄 재료(위 체스와 같은 뜻 — **AI 연습 판도 포함**이다. 카드가 '대국 중'을 앞세울지는 [com.yehsung.aingcheck.core.stores.reversi.GamesReversiCard]
     * 가 AI 판과 받은 신청을 함께 보아 정한다 — 체스 카드와 같은 관례).
     */
    val hasActiveReversiMatch: Boolean
        get() {
            val reversi = context.reversi ?: return false
            val match = reversi.match
            if (match != null && !match.isFinished) return true
            return reversi.activeMatchID != null
        }

    // MARK: 오목 화면 수명

    /** 오목 화면이 나타났다. */
    fun gomokuScreenDidAppear() {
        val gomoku = context.gomoku
        // 먼저 적는다 — openWindow 가 presentWindow 를 부르고, 그 문이 "이미 보인다"를 봐야 화면을 또 열지 않는다.
        isGomokuScreenVisible = true
        val focus = pendingGomokuFocusID
        pendingGomokuFocusID = null
        gomoku.openWindow(focus)
        if (isAppActive) gomoku.windowDidShow()
        syncAIThinker()
    }

    /**
     * 오목 화면이 사라졌다(뒤로 · 다른 탭으로 · 로그아웃). 폴링만 멈춘다. **관전은 여기서 끝낸다**(폰에서만 — 탭을 옮기는 것이 곧 "그만 볼게").
     * `leaveWatch()` 가 **아니다**: 그쪽은 네트워크 호출이라 화면을 떠나는 길에서 조회가 나간다. `stopWatching()` 은 요청 0건이다.
     *
     * INV-GamesStore-29eba479 이식: **`windowDidClose()` 가 마지막이다**(0.3.50 수리의 폰 몫). 폰에서 화면을 떠나는 것은 맥의 '최소화'가
     *   아니라 **'창을 정말 닫았다'**다. `windowDidHide()` 만 부르면 끝난 판이 그대로 남아 오목을 다시 누를 때 결과 화면이 다시 섰다.
     * INV-GamesStore-e47eea33 이식: **진행 중인 내 판은 그대로 남는다** — 가드는 코어 안에 있다(오목 `windowDidClose` 의 끝난 판 가드 — W2-d).
     * INV-GamesStore-bfefc172 이식: **순서는 맥과 같다**: 숨김 → 닫힘. 뒤집으면 접힌 뒤의 `windowDidHide` 가 빈 판을 본다.
     * INV-GamesStore-5d5e8c41 이식: **요청은 늘지 않는다.** `windowDidClose()` 는 조회를 쏘지 않고 겹치는 일은 멱등이다.
     */
    fun gomokuScreenDidDisappear() {
        if (!isGomokuScreenVisible) return
        isGomokuScreenVisible = false
        // 관전을 먼저 내린다(요청 없음). 뒤의 `windowDidHide` 는 **끝난** 관전만 내리므로 진행 중인 남의 판이 그대로 남았다.
        context.gomoku.stopWatching()
        context.gomoku.windowDidHide()
        // 폰에서 '떠남'은 맥의 '닫기'다 — 끝난 판을 접는 자리는 이 문뿐이다(진행 중인 판은 코어가 가른다).
        context.gomoku.windowDidClose()
        syncAIThinker()
    }

    // MARK: 체스 화면 수명 (오목에서 수리한 모양 그대로)

    /**
     * 체스 화면이 나타났다: 로비·진행 판을 읽고(`openWindow`) 앱이 active 면 창을 세운다(`windowDidShow`).
     *
     * INV-GamesStore-172c5161 이식: **`windowDidShow()` 가 이 화면의 두 번째 주 스위치다.** 코어 `isWindowVisible` 도 기본이 false 이고
     *   그 깃발을 켜는 문은 이것뿐이다. 꺼져 있으면 폴링 · 순위·관전 · 말 이동 애니메이션이 함께 죽는다(화면 시험 W4-a 가 결과로 잰다).
     * INV-GamesStore-fc987c18 이식: `focusMatchID` 는 **데모 라우트의 꼬리**(`games/chess/match/<id>`)다. 사람이 쓰는 길에서는 null 이고
     *   Android 는 데모 경로를 옮기지 않으므로 늘 null 을 넘긴다 — 코어가 로비 `me.active_match_id` 로 내 판을 스스로 연다.
     */
    fun chessScreenDidAppear() {
        val chess = context.chess
        isChessScreenVisible = true
        chess.openWindow(null)
        if (isAppActive) chess.windowDidShow()
    }

    /**
     * 체스 화면이 사라졌다(뒤로 · 다른 탭으로 · 로그아웃). **`stopWatching()` 이 먼저, `windowDidHide()` 가 나중이다.**
     *
     * INV-GamesStore-4f3ed0e5 이식: **`windowDidClose()` 가 마지막이다**(0.3.50 수리의 폰 몫 — 오목과 같은 결함이었다).
     * INV-GamesStore-1c5d81ac 이식: **진행 중인 판을 가르는 가드는 코어 안에 있다**(체스 `foldFinishedMatch` 첫 줄 — W2-d).
     * INV-GamesStore-4dbbd7d3 이식: **순서는 맥과 같다**: 숨김 → 닫힘.
     * INV-GamesStore-871f928e 이식: **겹치는 일은 해롭지 않다** — 닫힘이 다시 부르는 정리들은 null 가드가 달린 멱등 함수다(W2-d 코어).
     */
    fun chessScreenDidDisappear() {
        if (!isChessScreenVisible) return
        isChessScreenVisible = false
        context.chess.stopWatching()
        context.chess.windowDidHide()
        context.chess.windowDidClose()
    }

    // MARK: 테트리스 화면 수명 (오목·체스에서 수리한 모양 그대로)

    /**
     * 1:1 테트리스 화면이 나타났다: 로비·진행 판을 읽고(`openWindow`) 앱이 active 면 창을 세운다(`windowDidShow`).
     * [isTetrisScreenVisible] 을 **먼저** 적는다 — `openWindow` 가 `presentWindow` 를 부르고, 그 문이 "이미 보인다"를 봐야 화면을 또 열지 않는다.
     *
     * INV-GamesStore-d157a045 이식: **`windowDidShow()` 가 이 화면의 주 스위치다.** 코어 `isWindowVisible` 도 기본이 false 이고 그 깃발을 켜는
     *   문은 이것뿐이다. 꺼져 있으면 폴링 · 순위·로비 재조회 · **준비 보고의 문**(코어 머리말 ⑨)이 함께 죽는다 — 준비를 못 내면 서버는 30초 뒤
     *   `no_show` 무승부로 판돈을 돌려주는데 사용자 눈에는 수락했는데 아무 일도 안 일어난 화면이 30초 서 있다. 시험
     *   `GamesTetrisWiringTest.theScreenHookOpensTheReadyReport` 가 그 결과(보고가 나가는지)를 훅을 안 부른 기준선과 나란히 잰다.
     * INV-GamesStore-bc740758 이식: `focusMatchID` 는 **데모 라우트의 꼬리**(`games/tetris/match/<장면>`)다. 사람이 쓰는 길에서는 null 이고
     *   Android 는 데모 경로를 옮기지 않으므로 늘 null 을 넘긴다(코어가 로비 `me.active_match_id` 로 내 판을 스스로 연다).
     */
    fun tetrisScreenDidAppear() {
        val tetris = context.tetris
        isTetrisScreenVisible = true
        tetris.openWindow(null)
        if (isAppActive) tetris.windowDidShow()
    }

    /**
     * 테트리스 화면이 사라졌다(뒤로 · 다른 탭으로 · 로그아웃).
     *
     * **기권이 아니다.** 테트리스에는 `tetris_leave` 가 없고 진행 중인 판은 서버에서 계속 흐른다. 떠나는 길에서 **요청은 한 건도 나가지 않는다.**
     * INV-GamesStore-24e0c495 이식: **`windowDidClose()` 가 마지막이다** — `windowDidHide()` 만 부르면 끝난 판이 그대로 남아 테트리스를 다시
     *   누를 때 로비가 아니라 그 결과 카드가 다시 선다. `windowDidClose()` 가 그 판을 접는다.
     * INV-GamesStore-da445813 이식: **진행 중인 내 판은 그대로 남는다** — 가드는 코어 안에 있다(`TetrisDuelStore.foldFinishedMatch` 첫 줄이
     *   끝난 판만 접는다). 그래서 폰 배선에서 따로 가를 것이 없다.
     * INV-GamesStore-c6933096 이식: **순서는 맥과 같다**: 숨김 → 닫힘. 뒤집으면 접힌 뒤의 `windowDidHide` 가 빈 판을 본다.
     * INV-GamesStore-89cb03c0 이식: **겹치는 일은 해롭지 않다.** 둘 다 `releaseAllKeys()` 를 부르는데 멱등이고 조회도 쏘지 않는다.
     * INV-GamesStore-2a454719 이식: 관전은 이 문이 **끊지 않는다**(Swift 1.0.11 은 관전이 없어 비어 있던 자리) — 0.3.65 부터 테트리스 관전은
     *   코어 `windowDidClose()` 가 내린다(`stopWatching` — 요청 0건). 그래서 이 함수에 `stopWatching()` 을 따로 적지 않는다.
     */
    fun tetrisScreenDidDisappear() {
        if (!isTetrisScreenVisible) return
        isTetrisScreenVisible = false
        context.tetris.windowDidHide()
        // 폰에서 '떠남'은 맥의 '닫기'다 — 끝난 판을 접는 자리는 이 문뿐이다(진행 중인 판은 코어가 가른다).
        context.tetris.windowDidClose()
    }

    // MARK: 아잉 뒤집기 화면 수명 (체스에서 수리한 모양 그대로 — 관전이 있다 · 화면 갈래가 부른다)

    /**
     * 아잉 뒤집기 화면이 나타났다: 차단 거울을 맞추고 로비·진행 판을 읽고(`openWindow`) 앱이 active 면 창을 세운다(`windowDidShow`).
     * [isReversiScreenVisible] 을 **먼저** 적는다 — `openWindow` 가 `presentWindow` 를 부르고, 그 문이 "이미 보인다"를 봐야 화면을 또 열지 않는다.
     * ★★ **`windowDidShow()` 가 이 화면의 둘째 주 스위치다.** 코어 `isWindowVisible` 도 기본이 false 이고 그 깃발을 켜는 문은 이것뿐이다. 꺼져 있으면 넷이
     *   함께 죽는다: 폴링(상대 차례·보낸 신청 5초·로비 30초) · 순위·관전 · **뒤집기 그림** · **AI 연습의 사람 시계**.
     */
    fun reversiScreenDidAppear() {
        val reversi = context.reversi ?: return
        isReversiScreenVisible = true
        syncReversiHiddenPeers()
        reversi.openWindow(null)
        if (isAppActive) reversi.windowDidShow()
    }

    /**
     * 아잉 뒤집기 화면이 사라졌다(뒤로 · 다른 탭으로 · 로그아웃). **`stopWatching()` 이 먼저, `windowDidHide()` 가 나중이다**(체스와 같은 순서) —
     * 폰에서 그 통지는 "화면을 떠났다"다. `leaveWatch()` 가 **아니다**(로비·순위를 다시 읽는 네트워크 호출이다).
     * ★★ **`windowDidClose()` 가 마지막이다** — 빼면 끝난 내 판(결과 카드)이 남아 다시 누를 때 로비가 아니라 결과가 다시 선다. **진행 중인 판은 남는다**
     *   (코어 `foldFinishedMatch` 가 `isFinished` 를 먼저 본다 — 1:1 은 서버 시계로 계속 흐르고, AI 연습은 숨김이 사람 시계를 멈춘다). 요청은 한 건도 안 나간다.
     * ★ **규칙 시트도 접는다**(판 7 검토 S-F3 · U-F1 의 Android 몫). 시트의 주인은 코어 `isRulesVisible` 이라 화면이 빠져도 남는다 — 다른 탭에 있는 사이 신청이
     *   수락돼 판 시작 문이 화면을 다시 열면, 새 화면은 그 판 id 를 처음 보는 것이라 '새 판'을 못 알아보고 시트가 판과 30초 시계를 덮는다. 다른 시트(돌 색 · 판돈 ·
     *   확인)는 화면 상태라 화면과 함께 사라진다 — 같은 수명으로 맞춘다. 아이폰은 탭을 옮겨도 화면이 살아 있어 `onChange` 가 잡는다.
     */
    fun reversiScreenDidDisappear() {
        if (!isReversiScreenVisible) return
        isReversiScreenVisible = false
        val reversi = context.reversi ?: return
        if (reversi.isRulesVisible) reversi.isRulesVisible = false
        reversi.reversiStopWatching()
        reversi.windowDidHide()
        reversi.windowDidClose()
    }

    // MARK: 박치기 축구 1:1(2026-12-08 — 아이폰 bumpSoccerScreenDidAppear · showsBumpSoccerDuel)

    /** 박치기 축구 화면(로비 · 연습 · 1:1 판 · 결과)이 떠 있다. 준비 보고의 문 · 앱 복귀 재조회가 이 값으로 갈린다. */
    var isBumpSoccerScreenVisible: Boolean by mutableStateOf(false)
        private set

    /**
     * 박치기 축구 1:1 판이 처음 진행 중으로 넘어간 순간(`onMatchStarted`) 앱이 뒤에 있어 화면을 못 쌓은 판 id — 돌아오면 그때 쌓는다(아이폰
     * `pendingBumpSoccerPresentID` 와 같은 까닭: 화면이 안 서면 준비 보고가 안 나가고 30초 뒤 no_show 로 닫힌다).
     */
    var pendingBumpSoccerPresentID: String? = null
        private set

    /** 1:1 판이 이 기기에서 시작되면 연습을 접는다(아이폰 `soccerPractice.quit()` · RULES §2.12). 연습 모델은 앱에 하나라 폰 조립이 잇는다. */
    var quitBumpSoccerPractice: (() -> Unit)? = null

    /** 코어 `onMatchStarted` 의 자리(아이폰 GamesStore 의 `context.bumpSoccer.onMatchStarted` 클로저와 같은 갈래). */
    internal fun bumpSoccerMatchDidStart(match: com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelMatch) {
        if (match.otherDevice) return
        quitBumpSoccerPractice?.invoke()
        if (isAppActive) presentBumpSoccerScreen() else pendingBumpSoccerPresentID = match.id
    }

    /**
     * 박치기 축구 1:1 의 깨어남(아이폰 `bumpSoccerDidBecomeActive`) — **판 상태를 다시 묻는다**(내린 동안 자리 비움이 15초를 넘었으면 서버가 내 패로 닫았을 수 있다).
     *  · 화면이 보이고 창이 서 있으면: 가림을 풀고 초인종과 같은 조회 한 번(`handleSignal`). 화면이 보이는데 창이 안 섰으면 `windowDidShow()`.
     *  · 화면은 없는데 판이 흐르면: 뒤에 있는 동안 시작된 이 기기 판이면 화면을 쌓고, 아니면 판 state 를 곧바로(`handleSignal`).
     *  · 그 밖: 가벼운 로비(코어가 문을 먼저 본다).
     */
    private fun bumpSoccerDidBecomeActive() {
        val duel = bumpSoccer ?: return
        val pending = pendingBumpSoccerPresentID
        pendingBumpSoccerPresentID = null
        val match = duel.match
        when {
            isBumpSoccerScreenVisible -> if (duel.isWindowVisible) {
                duel.windowOcclusionDidChange(visible = true)
                duel.handleSignal()
            } else {
                duel.windowDidShow()
            }
            match != null && !match.isFinished ->
                if (pending != null && pending == match.id && !match.otherDevice) presentBumpSoccerScreen() else duel.handleSignal()
            else -> duel.refreshLobbyIfStale()
        }
    }

    /** 코어 박치기 축구 1:1 스토어 줄임(= `context.bumpSoccer`). null = 이 조립에 없다(떼어 내기 깃발 끔 · Windows · 내는 앱). 이 파일은 축구 스토어를 늘 이 문으로만 읽는다. */
    val bumpSoccer: BumpSoccerDuelStore? get() = if (shipsBumpSoccer()) context.bumpSoccer else null

    /** 박치기 축구 1:1 입구(로비 1:1 칸 · 카드 칩 · 배지)가 서는가 — 스토어가 있고 **서버 문이 열렸을 때만**. 닫히면 연습만 보인다. */
    val bumpSoccerEntryVisible: Boolean get() = bumpSoccer?.doorOpen == true

    /** 박치기 축구 1:1 진행 판(서버가 말한 id 또는 들고 있는 안 끝난 판). */
    val hasLiveBumpSoccerMatch: Boolean
        get() {
            // 아이폰 `hasLiveBumpSoccerMatch` 와 같은 갈래(12-08): 들고 있는 안 끝난 판이 먼저, 아니면 서버가 말한 진행 판 id(같은 계정 다른 기기 판 포함).
            // 들고 있는 판이 그 id 이고 끝났으면 막지 않는다 — 결과 카드는 판이 아니다(로비의 id 는 20초 낡을 수 있다).
            val duel = bumpSoccer ?: return false
            duel.match?.let { if (!it.isFinished) return true }
            val active = duel.lobby?.me?.activeMatchId?.lowercase() ?: return false
            duel.match?.let { if (it.id == active && it.isFinished) return false }
            return true
        }

    /** 박치기 축구 1:1 입구 막기(한 사람 한 판) — 다른 대결 판이 흐르면 그 게임(신청 · 수락 단추가 꺼진다). */
    val bumpSoccerEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveTankDuelMatch) return GamesBusyGame.tankDuel
            return if (hasLiveMahjongSeat) GamesBusyGame.mahjong else null
        }

    /** 차단 거울(아이폰 `hiddenBlockedPeerIDs` 와 같은 길). 코어는 소문자 uuid. */
    fun syncBumpSoccerHiddenPeers() {
        val duel = bumpSoccer ?: return
        val hidden = context.hiddenBlockedPeerIDs.map { it.lowercase() }.toSet()
        if (duel.hiddenPeerIDs != hidden) duel.hiddenPeerIDs = hidden
    }

    /** [isBumpSoccerScreenVisible] 을 **먼저** 적는다 — `openWindow` 가 `presentWindow` 를 부르고, 그 문이 "이미 보인다"를 봐야 화면을 또 쌓지 않는다. */
    fun bumpSoccerScreenDidAppear() {
        val duel = bumpSoccer ?: return
        isBumpSoccerScreenVisible = true
        pendingBumpSoccerPresentID = null
        syncBumpSoccerHiddenPeers()
        duel.openWindow()
        if (!isAppActive) duel.windowOcclusionDidChange(visible = false)
    }

    /** 박치기 축구 화면이 사라졌다. **닫기는 기권이 아니다** — 진행 중 판은 그대로 흐르고, 끝난 판(결과 카드)은 접는다. 단추는 놓는다. */
    fun bumpSoccerScreenDidDisappear() {
        if (!isBumpSoccerScreenVisible) return
        isBumpSoccerScreenVisible = false
        val duel = bumpSoccer ?: return
        duel.windowDidHide()
        duel.windowDidClose()
    }

    // MARK: 아잉 탱크 1:1(2026-12-18 · #d_n2D4WxXkAbNo — 아이폰 tankDuelScreenDidAppear · 축구 1:1 과 같은 꼴, 연습 없음)

    /** 탱크 1:1 화면(로비 · 판 · 결과)이 떠 있다. 준비 보고의 문 · 앱 복귀 재조회가 이 값으로 갈린다. */
    var isTankDuelScreenVisible: Boolean by mutableStateOf(false)
        private set

    /** 판이 처음 진행 중으로 넘어간 순간 앱이 뒤에 있어 화면을 못 쌓은 판 id — 돌아오면 그때 쌓는다(축구 [pendingBumpSoccerPresentID] 와 같은 까닭). */
    var pendingTankDuelPresentID: String? = null
        private set

    internal fun tankDuelMatchDidStart(match: com.yehsung.aingcheck.core.stores.tankduel.TankDuelMatch) {
        if (match.otherDevice) return
        if (isAppActive) presentTankDuelScreen() else pendingTankDuelPresentID = match.id
    }

    /** 탱크 1:1 의 깨어남(아이폰 `tankDuelDidBecomeActive`) — 축구와 같은 갈래(판 상태를 다시 묻는다). */
    private fun tankDuelDidBecomeActive() {
        val duel = context.tankDuel ?: return
        val pending = pendingTankDuelPresentID
        pendingTankDuelPresentID = null
        val match = duel.match
        when {
            isTankDuelScreenVisible -> if (duel.isWindowVisible) {
                duel.windowOcclusionDidChange(visible = true)
                duel.handleSignal()
            } else {
                duel.windowDidShow()
            }
            match != null && !match.isFinished ->
                if (pending != null && pending == match.id && !match.otherDevice) presentTankDuelScreen() else duel.handleSignal()
            else -> duel.refreshLobbyIfStale()
        }
    }

    /** 코어 탱크 1:1 스토어 줄임(= `context.tankDuel`). null = 이 조립에 없다(Windows). */
    val tankDuel: com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore? get() = context.tankDuel

    /** 탱크 1:1 입구(허브 칸 · 배지)가 서는가 — 스토어가 있고 **서버 문이 열렸을 때만**. */
    val tankDuelEntryVisible: Boolean get() = context.tankDuel?.doorOpen == true

    /** 탱크 1:1 진행 판(들고 있는 안 끝난 판 → 서버가 말한 진행 판 id — 축구와 같은 갈래). */
    val hasLiveTankDuelMatch: Boolean
        get() {
            val duel = context.tankDuel ?: return false
            duel.match?.let { if (!it.isFinished) return true }
            val active = duel.lobby?.me?.activeMatchId?.lowercase() ?: return false
            duel.match?.let { if (it.id == active && it.isFinished) return false }
            return true
        }

    /** 탱크 1:1 입구 막기(한 사람 한 판) — 다른 대결 판이 흐르면 그 게임(신청 · 수락 단추가 꺼진다). */
    val tankDuelEntryBlock: GamesBusyGame?
        get() {
            if (hasLiveGomokuMatch) return GamesBusyGame.gomoku
            if (hasLiveChessMatch) return GamesBusyGame.chess
            if (hasLiveTetrisMatch) return GamesBusyGame.tetris
            if (hasLiveRummyMatch) return GamesBusyGame.rummy
            if (hasLiveReversiMatch) return GamesBusyGame.reversi
            if (hasLiveCrossyDuelMatch) return GamesBusyGame.crossyDuel
            if (hasLiveAlkkagiMatch) return GamesBusyGame.alkkagi
            if (hasLiveTugMatch) return GamesBusyGame.tug
            if (hasLiveYutMatch) return GamesBusyGame.yut
            if (hasLiveHillDuelMatch) return GamesBusyGame.hillDuel
            if (hasLiveBumpSoccerMatch) return GamesBusyGame.bumpSoccer
            return if (hasLiveMahjongSeat) GamesBusyGame.mahjong else null
        }

    fun syncTankDuelHiddenPeers() {
        val duel = context.tankDuel ?: return
        val hidden = context.hiddenBlockedPeerIDs.map { it.lowercase() }.toSet()
        if (duel.hiddenPeerIDs != hidden) duel.hiddenPeerIDs = hidden
    }

    /** [isTankDuelScreenVisible] 을 **먼저** 적는다(축구 [bumpSoccerScreenDidAppear] 와 같은 까닭). */
    fun tankDuelScreenDidAppear() {
        val duel = context.tankDuel ?: return
        isTankDuelScreenVisible = true
        pendingTankDuelPresentID = null
        syncTankDuelHiddenPeers()
        duel.openWindow()
        if (!isAppActive) duel.windowOcclusionDidChange(visible = false)
    }

    /** 탱크 1:1 화면이 사라졌다. **닫기는 기권이 아니다** — 진행 중 판은 그대로 흐르고, 끝난 판(결과 카드)은 접는다. 막대는 놓는다. */
    fun tankDuelScreenDidDisappear() {
        if (!isTankDuelScreenVisible) return
        isTankDuelScreenVisible = false
        val duel = context.tankDuel ?: return
        duel.tankReleaseKeys()
        duel.windowDidHide()
        duel.windowDidClose()
    }

    // MARK: 1:1 길건너 화면 수명(판 8 — iOS 1.0.18)

    /**
     * 1:1 길건너 화면이 나타났다. [isCrossyDuelScreenVisible] 을 **먼저** 적는다 — `openWindow` 가 `presentWindow` 를 부르고, 그 문이 "이미 보인다"를
     * 봐야 화면을 또 열지 않는다. `windowDidShow()` 가 폴링 · **준비 보고의 문**이다(앱이 active 일 때만 — 안 보이는 판의 준비가 나가지 않게).
     */
    fun crossyDuelScreenDidAppear() {
        val duel = context.crossyDuel ?: return
        isCrossyDuelScreenVisible = true
        syncCrossyDuelHiddenPeers()
        duel.openWindow(null)
        if (isAppActive) duel.windowDidShow()
    }

    /** 1:1 길건너 화면이 사라졌다. **닫기는 기권이 아니다** — 진행 중 판은 그대로 흐르고, 끝난 판(결과 카드)은 접는다. */
    fun crossyDuelScreenDidDisappear() {
        if (!isCrossyDuelScreenVisible) return
        isCrossyDuelScreenVisible = false
        val duel = context.crossyDuel ?: return
        duel.windowDidHide()
        duel.windowDidClose()
    }

    // MARK: 아잉 줄다리기 화면 수명

    /**
     * [isTugScreenVisible] 을 **먼저** 적는다 — 코어가 `presentWindow` 를 부르면 그 문이 "이미 보인다"를 봐야 화면을 또 쌓지 않는다.
     * `windowDidShow()` 가 폴링 · 판 준비 보고의 문이다(앱이 active 일 때만).
     */
    fun tugScreenDidAppear() {
        val tug = context.tug ?: return
        isTugScreenVisible = true
        syncTugHiddenPeers()
        if (isAppActive) tug.windowDidShow()
        tug.scope.launch { tug.refreshAll() }
    }

    /** 화면을 떠났다. **닫기는 기권이 아니다** — 진행 중 판은 서버 시계로 흐르고, 끝난 판 · 연습판은 코어가 접는다(맥 창 닫기와 같다). */
    fun tugScreenDidDisappear() {
        if (!isTugScreenVisible) return
        isTugScreenVisible = false
        val tug = context.tug ?: return
        tug.windowDidHide()
        tug.windowDidClose()
    }

    // MARK: 아잉 윷놀이 화면 수명

    /** [isYutScreenVisible] 을 **먼저** 적는다 — 코어가 `presentWindow` 를 부르면 그 문이 "이미 보인다"를 봐야 화면을 또 쌓지 않는다. */
    fun yutScreenDidAppear() {
        val yut = context.yut ?: return
        isYutScreenVisible = true
        syncYutHiddenPeers()
        if (isAppActive) yut.windowDidShow() else yut.scope.launch { yut.refreshAll() }
    }

    /** 화면을 떠났다. **떠나기는 자리 비움이 아니다** — 진행 중 판은 서버가 15초마다 대신 두고, 끝난 판은 접고, 연습판은 컴퓨터만 멈춘다. */
    fun yutScreenDidDisappear() {
        if (!isYutScreenVisible) return
        isYutScreenVisible = false
        context.yut?.windowDidClose()
    }

    // MARK: 언덕 드라이브 1:1 화면 수명(2026-12-06)

    /** [isHillDuelScreenVisible] 을 **먼저** 적는다 — `openWindow` 가 `presentWindow` 를 부르고, 그 문이 "이미 보인다"를 봐야 화면을 또 쌓지 않는다. */
    fun hillDuelScreenDidAppear() {
        val hill = context.hillDuel ?: return
        isHillDuelScreenVisible = true
        syncHillDuelHiddenPeers()
        hill.openWindow()
        if (!isAppActive) hill.windowOcclusionDidChange(visible = false)
    }

    /** 언덕 1:1 화면이 사라졌다. **닫기는 기권이 아니다** — 진행 중 판은 그대로 흐르고(손 뗀 차가 선다), 끝난 판(결과 카드)은 접는다. 페달은 놓는다. */
    fun hillDuelScreenDidDisappear() {
        if (!isHillDuelScreenVisible) return
        isHillDuelScreenVisible = false
        val hill = context.hillDuel ?: return
        hill.windowDidHide()
        hill.windowDidClose()
    }

    // MARK: 1:1 알까기 화면 수명(판 8 — iOS 1.0.18)

    /** [isAlkkagiScreenVisible] 을 **먼저** 적는다 — `openWindow` 가 `presentWindow` 를 부르고, 그 문이 "이미 보인다"를 봐야 또 쌓지 않는다. */
    fun alkkagiScreenDidAppear() {
        val alk = context.alkkagi ?: return
        isAlkkagiScreenVisible = true
        syncAlkkagiHiddenPeers()
        alk.openWindow(null)
        if (isAppActive) alk.windowDidShow()
    }

    /** 화면을 떠났다 — 관전을 먼저 내리고 창 닫기(끝난 내 판은 코어가 떠난다). 진행 중인 내 판은 남는다(서버 시계). */
    fun alkkagiScreenDidDisappear() {
        if (!isAlkkagiScreenVisible) return
        isAlkkagiScreenVisible = false
        val alk = context.alkkagi ?: return
        alk.stopWatching()
        alk.windowDidHide()
        alk.windowDidClose()
    }

    // MARK: 아잉 마작 화면 수명(판 8 — iOS 1.0.18)

    /** [isMahjongScreenVisible] 을 **먼저** 적는다 — `openWindow` 가 `presentWindow` 를 부르고, 그 문이 "이미 보인다"를 봐야 또 쌓지 않는다. */
    fun mahjongScreenDidAppear() {
        val mj = context.mahjong ?: return
        isMahjongScreenVisible = true
        syncMahjongHiddenPeers()
        mj.openWindow(null)
        if (isAppActive) mj.windowDidShow()
        syncIdleTimer()
    }

    /** 화면을 떠났다(뒤로 · 다른 탭 · 로그아웃). 닫기는 기권이 아니다 — 판은 서버 시계로 계속된다. 연습판은 멈춘다. */
    fun mahjongScreenDidDisappear() {
        if (!isMahjongScreenVisible) return
        isMahjongScreenVisible = false
        val mj = context.mahjong ?: return
        mj.windowDidHide()
        mj.windowDidClose(byUser = true)
        syncIdleTimer()
    }

    // MARK: 아잉 큐브 화면 수명 (테트리스에서 수리한 모양 그대로 — GamesRummyScreen 이 부른다)

    /**
     * 아잉 큐브 화면이 나타났다: 로비·방·판을 읽고(`openWindow`) 앱이 active 면 창을 세운다(`setWindowVisible` — 폴링의 주 스위치).
     * [isRummyScreenVisible] 을 **먼저** 적는다 — `openWindow` 가 `presentWindow` 를 부르고, 그 문이 "이미 보인다"를 봐야 화면을 또 열지 않는다.
     * 이 문은 [presentRummyScreen] 이다.
     */
    fun rummyScreenDidAppear() {
        val rummy = context.rummy ?: return
        isRummyScreenVisible = true
        rummyPersonLeftScreen = false
        rummy.roomHeartbeatHeld = false
        if (rummyLeftByTabNotice != null) rummyTabLeftNoticeSeen = true
        rummy.openWindow(null)
        if (isAppActive) rummy.setWindowVisible(true)
    }

    /**
     * 아잉 큐브 화면이 사라졌다. **이것 자체는 이탈이 아니다** — 이 신호로는 요청이 한 건도 나가지 않는다(목적지가 다시 세워질 때도 온다). 방을 떠나는 판단은 사람의 행동을 보는 문([rummyDepartureAllowed])과
     * 뒤로 가기(코어 `requestBack`·`confirmBack`)가 먼저 했다. 끝난 판만 접는다(요청 0건 — 폰에서 '떠남'은 맥의 '닫기'다).
     */
    fun rummyScreenDidDisappear() {
        if (!isRummyScreenVisible) return
        isRummyScreenVisible = false
        rummyPersonLeftScreen = false
        rummyFinalBoardMatchID = null
        val rummy = context.rummy ?: return
        rummy.setWindowVisible(false)
        rummy.roomHeartbeatHeld = true
        rummy.rummyWindowDidClose()
        if (rummy.rulesShown) rummy.rulesShown = false
        if (rummyTabLeftNoticeSeen) rummyLeftByTabNotice = null
        rummyTabLeftNoticeSeen = false
        // 묻던 화면이 사라졌다 — 돌아왔을 때 낡은 확인이 뜨지 않게.
        cancelRummyDeparture()
    }

    // MARK: 아잉 큐브 방을 떠나는 문

    /**
     * 사용자 답(폰 아잉 큐브: 방에서 탭으로 나가도 자리를 남길까요?): **"맥처럼 방을 나가기"** — 모르는 사이 판돈이 걷히지 않게. 원본: Sources/CheckMobileKit/Games/GamesStore.swift @ ios-1017-cube dba0c647.
     *
     * | 지금(RummyCloseDecision)      | 이 문                                   |
     * |------------------------------|----------------------------------------|
     * | leaveRoom(손님)               | 곧바로 간다 + 뒤에서 나간다                |
     * | confirmCloseRoom(방장)        | 멈추고 묻는다 — 수락하면 나간 뒤 간다        |
     * | confirmForfeit(판 중)         | 그냥 간다 — 90초 규칙 그대로, 기권 아님     |
     * | close(로비·결과·놀던 기기)      | 그냥 간다 — 아무것도 안 보낸다             |
     *
     * 앱을 내리는 것과 로그아웃은 이 문을 지나지 않는다. 화면이 안 보이면 떠나는 것이 아니다.
     */
    private fun rummyDepartureAllowed(resume: () -> Unit): Boolean {
        if (!isRummyScreenVisible) return true
        if (isRummyDepartureRunning) {
            rummyPersonLeftScreen = true
            return true
        }
        val rummy = context.rummy ?: return true
        return when (rummy.closeDecision) {
            RummyCloseDecision.close, RummyCloseDecision.confirmForfeit -> true
            RummyCloseDecision.leaveRoom -> {
                rummyPersonLeftScreen = true
                startRummyDeparture(rummy, saysTabLeft = true)
                true
            }
            RummyCloseDecision.confirmCloseRoom -> {
                rummyDepartureResume = resume
                rummyDeparturePrompt = RummyCloseDecision.confirmCloseRoom
                if (rummy.rulesShown) rummy.rulesShown = false
                false
            }
        }
    }

    /**
     * 화면의 [나가기](손님) · [방 닫고 나가기](방장 — 이미 물었다). 탭 이탈과 같은 길이라 못 닿으면 방에 남아 사실을 말한다 — 접어 버리면 로비가 보이는데 서버엔 자리가 있다.
     * [onLeft] = 나간 뒤 할 일(화면이 아직 설 때만). 손님 뒤로는 부르는 쪽이 곧바로 화면을 내리고([personIsLeaving] 참), 그러면 여기서 되보내며 게임 탭 카드가 사실을 말한다.
     */
    fun leaveRummyRoomFromScreen(personIsLeaving: Boolean = false, onLeft: (() -> Unit)? = null) {
        if (isRummyDepartureRunning) return
        val rummy = context.rummy ?: return
        when (rummy.closeDecision) {
            RummyCloseDecision.leaveRoom, RummyCloseDecision.confirmCloseRoom -> {
                if (personIsLeaving) rummyPersonLeftScreen = true
                startRummyDeparture(rummy, saysTabLeft = false, onLeft = onLeft)
            }
            RummyCloseDecision.close, RummyCloseDecision.confirmForfeit -> Unit
        }
    }

    private fun startRummyDeparture(rummy: RummyStore, saysTabLeft: Boolean, onLeft: (() -> Unit)? = null) {
        rummyDepartureJob?.cancel()
        isRummyDepartureRunning = true
        rummyDepartureJob = context.scope.launch { runRummyDeparture(rummy, saysTabLeft, onLeft) }
    }

    /**
     * 보낸다. 화면 밖이면 서버가 확인할 때까지 몇 번 더 보낸다 — 방을 보고 있으면 그 사람에게 맡긴다(안내 줄이 서 있다). '보고 있다'는 [isPersonOnRummyScreen] 으로 잰다(나가는 전환 동안의 화면은 안 친다).
     * [onLeft](수락한 방장이 가려던 곳)는 **화면이 아직 설 때만** 간다: 나가는 중에 사람이 다른 탭으로 갔으면 그 탭이 답이다. 로비 조회를 기다리지 않고 간다 — 그 조회가 늦으면 사람이 빈 로비에 묶인다.
     */
    private suspend fun runRummyDeparture(rummy: RummyStore, saysTabLeft: Boolean, onLeft: (() -> Unit)?) {
        val generation = rummy.resetGeneration
        var outcome = sendRummyDeparture(rummy, saysTabLeft)
        if (outcome == RummyRoomDeparture.left && generation == rummy.resetGeneration && isPersonOnRummyScreen) onLeft?.invoke()
        for (seconds in rummyLeaveRetrySeconds) {
            if (outcome != RummyRoomDeparture.notConfirmed) break
            if (isPersonOnRummyScreen) return
            val roomID = rummy.match?.id
            delay(delayMillis(seconds))
            if (generation != rummy.resetGeneration || isPersonOnRummyScreen || rummy.phase != RummyPhase.room || rummy.match?.id != roomID) return
            isRummyDepartureRunning = true
            outcome = sendRummyDeparture(rummy, saysTabLeft)
        }
        if (outcome == RummyRoomDeparture.left && generation == rummy.resetGeneration) rummy.settleAfterLeaving()
    }

    /** 한 번 보내고 결과를 사람에게 남긴다(안내 줄 · 카드). 부르는 쪽이 [isRummyDepartureRunning] 을 세운다. */
    private suspend fun sendRummyDeparture(rummy: RummyStore, saysTabLeft: Boolean): RummyRoomDeparture {
        val generation = rummy.resetGeneration
        val outcome = rummy.departRoom(RummyExitReason.windowClosed)
        // 그새 로그아웃했으면 다음 사람에게 남길 말이 없다.
        if (generation != rummy.resetGeneration) return outcome
        isRummyDepartureRunning = false
        when (outcome) {
            RummyRoomDeparture.left -> {
                rummyUnconfirmedLeaveRoomID = null
                rummyLeftByTabNotice = if (saysTabLeft) RummyPhoneText.tabLeftNotice else null
                // 보고 있는 사람은 이미 봤다 — 다음에 떠날 때 지운다.
                rummyTabLeftNoticeSeen = saysTabLeft && isPersonOnRummyScreen
            }
            RummyRoomDeparture.notConfirmed -> rummyUnconfirmedLeaveRoomID = rummy.match?.id
            RummyRoomDeparture.startedMatch -> rummyUnconfirmedLeaveRoomID = null
        }
        return outcome
    }

    /** 로비를 떠나 새 방 · 판에 들었다 — 지난 방 이야기를 다음 로비까지 끌고 가지 않는다. */
    fun forgetRummyLeftByTabNotice() {
        rummyLeftByTabNotice = null
        rummyTabLeftNoticeSeen = false
    }

    /**
     * 방장의 [방 닫고 나가기]. **지금 판단으로 간다**(묻는 사이 판이 시작됐으면 나가지도 옮기지도 않는다 · 방이 없어졌으면 보낼 것 없이 간다).
     * 서버가 확인하지 않으면 옮기지 않는다 — 방이 안 닫혔는데 다른 탭으로 가면 다른 사람들이 빈 방에서 기다린다. 방 화면의 안내 줄이 말하고, 다시 누를 수 있다.
     */
    fun confirmRummyDeparture() {
        if (rummyDeparturePrompt == null) return
        val rummy = context.rummy ?: return
        val resume = rummyDepartureResume
        rummyDeparturePrompt = null
        rummyDepartureResume = null
        if (isRummyDepartureRunning) return
        when (rummy.closeDecision) {
            RummyCloseDecision.close -> resume?.invoke()
            RummyCloseDecision.confirmForfeit -> Unit
            RummyCloseDecision.leaveRoom, RummyCloseDecision.confirmCloseRoom -> startRummyDeparture(rummy, saysTabLeft = true, onLeft = resume)
        }
    }

    /** 방장의 [계속하기] — 아무것도 안 보내고 방에 남는다. 판이 시작돼 거둘 때도 부른다. */
    fun cancelRummyDeparture() {
        rummyDeparturePrompt = null
        rummyDepartureResume = null
    }

    /** 나가기를 서버가 확인하지 않은 그 방에 아직 앉아 있다. */
    val isRummyLeaveUnconfirmed: Boolean
        get() {
            val id = rummyUnconfirmedLeaveRoomID ?: return false
            val rummy = context.rummy ?: return false
            return rummy.phase == RummyPhase.room && rummy.match?.id == id
        }

    /** AI 선택기의 허락 = 오목 화면이 보이고 앱이 active. 거두면 도는 탐색이 곧바로 취소된다. */
    private fun syncAIThinker() {
        context.gomoku.setAIThinkerAllowed(isGomokuScreenVisible && isAppActive)
    }

    /**
     * 대국 중이라 화면이 꺼지면 안 된다(SPEC-ios §3.5). 앱이 active 이고 끝나지 않은 판이 있을 때. **어느 화면에 있든 같다.**
     * AI 판만 예외: 오목 화면이 보일 때만 켠다.
     */
    val wantsIdleTimerDisabled: Boolean
        get() {
            if (!isAppActive || !context.sessionStore.isSignedIn) return false
            // 미니게임: 끝나지 않은 판이 **돌고 있으면** 켠다(자동잠금은 판을 얼리고, 조각을 세워 두고 생각하는 무입력 구간이 있는 게임은 그 자리에서 판이 끊긴다).
            // ★ **정지 중에는 끈다**(폰 일시정지 — iOS de5c153b). 정지 카드를 띄운 채 폰을 내려놓으면 화면이 켜진 채로 남는다. 그 판은 이미 얼어 있어 자동잠금으로 더 잃을 것이 없다(상한은 벽시계라 잠겨 있어도 센다).
            // INV-GamesStore-78b92b69 이식: **타이밍 바만 뺀다.** 그 판은 **스스로 끝나지 않는다** — 탭을 받을 때까지 진행 중에 머문다.
            //   여기에 타이밍 바를 넣으면 화면이 **영원히** 켜져 있다(자동잠금이 유일한 상한이었다). 새 게임을 더할 때 이 성질을 확인할 것.
            val controller = miniGames.controller
            if (controller != null && controller.isPlaying && !controller.isFrozen && controller.kind != MiniGameKind.timingBar) return true
            // 체스: 1:1 판은 어느 화면에 있든 켜고, 로봇 판은 체스 화면이 보일 때만 켠다.
            if (context.chess.hasUnfinishedMatch) {
                if (context.chess.isAIMatch) {
                    if (isChessScreenVisible) return true
                } else {
                    return true
                }
            }
            // 테트리스: **어느 화면에 있든 켠다**(1:1 뿐이라 로봇 예외가 없다). 자동잠금이 닿으면 판 루프가 재워지고 서버는 15초 침묵에
            // **내 패**로 닫는다(D5 — 판돈을 잃는다).
            // INV-GamesStore-54545bcf 이식: [hasLiveTetrisMatch] 가 아니라 들고 있는 판을 본다: 서버가 말한 id 만 알고 판을 아직 못 읽은
            //   상태에서 화면을 8분까지 켜 두면 테트리스를 보고 있지도 않은 사람의 배터리를 태운다.
            // ★ 같은 계정의 **다른 기기**가 두는 판(코어 `playingElsewhere` · 0.3.69 — Swift 75c31cd2)은 켜지 않는다 — 이 폰에는 판 루프도
            //   보고도 없어 자동잠금이 닿아도 지는 사람이 없다. 켜 두면 남의 기기 판이 끝날 때까지(최대 8분) 배터리만 탄다.
            val tetrisMatch = context.tetris.match
            if (tetrisMatch != null && !tetrisMatch.isFinished && !context.tetris.playingElsewhere) return true
            // 아잉 큐브: 이 기기가 쥔 방·판이면 **어느 화면에 있든 켠다** — 남의 차례를 기다리는 동안(한 차례 60초 × 3명) 자동잠금이 닿으면 앱이 뒤로 가고 하트비트가 멈춰
            // 90초 뒤 끊김 기권으로 **판돈을 잃는다**. 놀던 기기 · 기권 뒤 구경은 쥐지 않는다(코어 `isHoldingMatch`).
            if (context.rummy?.isHoldingMatch == true) return true
            // 1:1 길건너(판 8): 이 기기가 두는 판이 카운트다운 · 달리기 중이면 **어느 화면에 있든** 켠다(코어 `holdsActivity` — 다른 기기 판은 아니다).
            //   자동잠금이 닿으면 판 루프가 재워지고 보고가 멎어 서버가 끊김으로 닫는다.
            if (context.crossyDuel?.holdsActivity == true) return true
            // 아잉 줄다리기: 카운트다운 · 20초 판(연습 포함)이 도는 동안 켠다 — 자동잠금이 닿으면 누른 기록 보고가 멎는다.
            if (context.tug?.isPlayingNow == true) return true
            // 아잉 윷놀이: 화면이 떠 있고 판(연습판 포함)이 도는 동안 켠다(한 결정 15초 — 화면이 꺼지면 서버가 대신 두고 세 번이면 자리 비움이 된다).
            if (isYutScreenVisible && context.yut?.screen == com.yehsung.aingcheck.core.stores.yut.YutScreen.playing) return true
            // 언덕 드라이브 1:1: 이 기기가 두는 안 끝난 판이면 **어느 화면에 있든** 켠다(자동잠금이 닿으면 보고가 멎어 15초 침묵 패 — 다른 기기 판은 아니다).
            if (context.hillDuel?.holdsActivity == true) return true
            // 박치기 축구 1:1: 이 기기가 두는 안 끝난 판이면 어느 화면에 있든 켠다(자동잠금이 닿으면 장이 멎어 상대 화면이 얼고 자리 비움이 쌓인다).
            if (bumpSoccer?.holdsActivity == true) return true
            // 아잉 탱크 1:1 도 같은 까닭.
            if (context.tankDuel?.holdsActivity == true) return true
            // 1:1 알까기: 진행 판(배치 · 조준 · 굴림)이면 어느 화면에 있든 켠다(한 수 30초 — 자동잠금이 닿으면 차례를 놓친다).
            if (hasLiveAlkkagiMatch) return true
            // 아잉 마작: 화면이 떠 있고 판(연습판 포함)이 도는 동안 켠다(한 수 5초 + 예비 — 화면이 꺼지면 자리 비움이 된다).
            if (isMahjongScreenVisible && context.mahjong?.phase == com.yehsung.aingcheck.core.stores.mahjong.MahjongPhase.playing) return true
            // 아잉 뒤집기: 1:1 판은 **어느 화면에 있든** 켠다(한 수 30초 — 자동잠금이 닿으면 소켓이 내려가 상대 수를 모르고, 서버가 대신 둔 수가 연속 3번이면
            // 판돈째 진다). AI 연습은 화면이 보일 때만(떠나면 코어가 사람 시계를 멈춘다 — 체스 로봇과 같다). '이 기기가 연 판' 장부가 없어 같은 계정 다른 기기의
            // 판에서도 켠다 — Android 오목과 같은 수준(ReversiStore 머리말 · 아이폰 1.0.17 은 `ownsMatch` 로 거른다).
            context.reversi?.match?.let { match ->
                if (!match.isFinished) {
                    if (match.isAI) {
                        if (isReversiScreenVisible) return true
                    } else {
                        return true
                    }
                }
            }
            if (!context.gomoku.hasMatch) return false
            if (context.gomoku.isAIMatch) return context.gomoku.hasUnfinishedMatch && isGomokuScreenVisible
            return context.gomoku.hasUnfinishedMatch
        }

    // MARK: 화면 꺼짐 방지(주인은 이 스토어 하나)

    /**
     * 화면 꺼짐 방지 싱크를 단다. **뒤의 호출이 앞을 갈아 끼운다** — 스토어는 앱 수명이고 싱크가 쥔 창은 Activity 수명이라, 첫 싱크만 쥐면 Activity 를 다시 만든 뒤 플래그가 죽은 창에 걸린다.
     * 새 창에는 플래그가 없으니 마지막 값을 잊고 지금 값을 곧바로 넘긴다. 떠나는 Activity 는 [uninstallIdleTimerSink] 로 푼다. 이후 [wantsIdleTimerDisabled] 가 바뀔 때마다 이 스토어가 넘긴다.
     * 재료(앱 active · 판 · 미니게임 구동기)는 Compose 스냅숏 상태다 — `snapshotFlow` 가 그 값이 바뀔 때마다 다시 읽는다(Swift
     * `withObservationTracking`). 스냅숏 쓰기 알림은 앱에서 compose-ui 의 전역 스냅숏 관리자가 보낸다. 로그인 상태는 세션 스토어의
     * StateFlow 라 스냅숏이 못 보므로 자리 API(active · background · 로그아웃 [reset])가 끝에서 [syncIdleTimer] 를 직접 부른다.
     * 지금 값은 **곧바로 한 번** 넘긴다(구독이 첫 값을 받기 전에도 싱크가 상태를 안다).
     */
    fun installIdleTimerSink(sink: (Boolean) -> Unit) {
        idleTimerSink = sink
        appliedIdleTimerDisabled = null
        syncIdleTimer()
        if (idleTimerJob != null) return
        idleTimerJob = context.scope.launch {
            snapshotFlow { wantsIdleTimerDisabled }.distinctUntilChanged().collect { syncIdleTimer() }
        }
    }

    /** 이 싱크를 푼다(Activity onDestroy — 죽은 창을 쥐지 않게). 이미 다른 싱크로 갈렸으면 아무것도 안 한다: 새 Activity 가 먼저 섰을 수 있다. */
    fun uninstallIdleTimerSink(sink: (Boolean) -> Unit) {
        if (idleTimerSink !== sink) return
        idleTimerSink = null
        appliedIdleTimerDisabled = null
    }

    /** 지금 값을 싱크에 넘긴다(같은 값은 다시 넘기지 않는다). */
    fun syncIdleTimer() {
        val sink = idleTimerSink ?: return
        val wants = wantsIdleTimerDisabled
        if (appliedIdleTimerDisabled == wants) return
        appliedIdleTimerDisabled = wants
        sink(wants)
    }

    // MARK: 딥링크

    /**
     * 게임 탭이 꺼낸 딥링크를 경로 동작으로 바꾼다. 게임 탭 밖 라우트면 null.
     *
     * 오목 라우트에서 **오목 화면이 이미 보이면** 대상 id 를 코어에 바로 넘긴다(`openWindow(focusMatchID)`). 경로는 그래도 다시 쌓는다.
     *
     * INV-GamesStore-6126529f 이식: **1:1 테트리스 가지는 여기 없다 — 그것이 결정이다**(1.0.11 레인 A). ① `games/tetris` 는 이미 **솔로**
     *   테트리스의 링크다(대결을 끼우면 이미 나간 솔로 딥링크의 뜻이 바뀐다) ② 대결 라우트는 `AingRoute` 에 **새 글자**가 필요하다(앱 셸 몫)
     *   ③ 지금 그 라우트를 쓸 소비자가 없다(푸시 `tetris_invite` 는 서버 범위 밖 — D8). 화면을 여는 길은 게임 탭 카드와 코어가 부르는
     *   `presentTetrisScreen()` 둘이다. 푸시·위젯이 대결을 열어야 하는 날 `games/tetris` 가 **아닌** 글자로 가지를 더하고 여기 [tetrisEntryBlock]
     *   가드를 지나는 가지를 더한다.
     *   〔판 10 · WP-13〕 그날이 왔다: 대결 신청 푸시 여섯(계약 §5-2)의 글자는 `<게임>/invite/<id>`([GamesRouteRequest.DuelInvite]) 이고, 그 가지가
     *   게임마다의 입구 막기(테트리스는 [tetrisEntryBlock])를 지난다. `games/tetris` 는 여전히 솔로다.
     *
     * Android(G §2-3 W2-e ④): 이 빌드에 보이지 않는 미니게임([MiniGameExposure.visible] 밖) 링크는 화면을 쌓지 않고 첫 화면에 세운다.
     * 〔12-12 내림〕 허브가 여는 목록([GamesMiniGameHub.visibleKinds] — 폰 조립은 내린 게임을 뺀 [MiniGameExposure.phoneVisible])도 본다:
     * 칸이 없는 게임(언덕 드라이브)의 `games/hill` 링크가 화면을 쌓지 않는다.
     */
    fun routeStep(request: GamesRouteRequest): GamesRouteStep? = when (request) {
        GamesRouteRequest.Games -> GamesRouteStep.PopToRoot
        // 〔판 15 · 게임 끄고 켜기〕 꺼진 게임 링크는 첫 화면 + 안내 한 줄(판 링크 GomokuMatch 는 내 판이라 그대로 연다).
        is GamesRouteRequest.MiniGame -> if (isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.forMiniGame(request.kind.rawValue))) switchedOffRoute() else
            if (MiniGameExposure.isVisible(request.kind) && request.kind in miniGames.visibleKinds) {
                GamesRouteStep.Push(GamesDestination.MiniGame(request.kind))
            } else {
                GamesRouteStep.PopToRoot
            }
        GamesRouteRequest.GomokuLobby -> if (isSwitchedOff(K.gomoku)) switchedOffRoute() else openGomokuRoute(null)
        is GamesRouteRequest.GomokuMatch -> openGomokuRoute(request.matchID)
        is GamesRouteRequest.GomokuInvite -> if (isSwitchedOff(K.gomoku)) switchedOffRoute() else openGomokuRoute(request.inviteID)
        // 〔판 10 · WP-13〕 대결 받은 신청: 다른 판이 흐르면(그 게임의 입구 막기 — 한 사람 한 판) 화면을 쌓지 않고 첫 화면에 세운다(오목 링크와 같은 꼴).
        //   떼어 낸 게임(스토어 없음 — 깃발 끔)도 첫 화면이다(허브에 카드가 없는 게임 화면을 링크로 열지 않는다).
        is GamesRouteRequest.DuelInvite -> if (isSwitchedOff(duelSwitchKey(request.game))) switchedOffRoute() else {
            val (block, destination) = when (request.game) {
                GamesRouteRequest.DuelGame.tetris -> tetrisEntryBlock to GamesDestination.TetrisDuel
                GamesRouteRequest.DuelGame.reversi -> reversiEntryBlock to GamesDestination.Reversi.takeIf { context.reversi != null }
                GamesRouteRequest.DuelGame.crossyDuel -> crossyDuelEntryBlock to GamesDestination.CrossyDuel.takeIf { context.crossyDuel != null }
                GamesRouteRequest.DuelGame.alkkagi -> alkkagiEntryBlock to GamesDestination.Alkkagi.takeIf { context.alkkagi != null }
                GamesRouteRequest.DuelGame.rummy -> rummyEntryBlock to GamesDestination.Rummy.takeIf { context.rummy != null }
                GamesRouteRequest.DuelGame.mahjong -> mahjongEntryBlock to GamesDestination.Mahjong.takeIf { context.mahjong != null }
            }
            if (block != null || destination == null) GamesRouteStep.PopToRoot else GamesRouteStep.Push(destination)
        }
        GamesRouteRequest.Other -> null
    }

    /** 받은 신청 링크의 게임 → 스위치 키(테트리스 · 길건너는 1:1 키 — 혼자 하기와 따로 끈다). */
    private fun duelSwitchKey(game: GamesRouteRequest.DuelGame): String = when (game) {
        GamesRouteRequest.DuelGame.tetris -> K.tetrisDuel
        GamesRouteRequest.DuelGame.reversi -> K.reversi
        GamesRouteRequest.DuelGame.crossyDuel -> K.crossyDuel
        GamesRouteRequest.DuelGame.alkkagi -> K.alkkagi
        GamesRouteRequest.DuelGame.rummy -> K.rummy
        GamesRouteRequest.DuelGame.mahjong -> K.mahjong
    }

    private fun openGomokuRoute(focusID: String?): GamesRouteStep {
        if (gomokuEntryBlock != null) return blockedGomokuRoute()
        openGomoku(focusID)
        return GamesRouteStep.Push(GamesDestination.Gomoku)
    }

    /**
     * 체스·**테트리스** 판이 흐르는 동안 들어온 오목 링크(푸시·위젯)를 **열지 않는다** — 게임 탭 첫 화면에 세운다.
     * 카드만 막으면 이 길이 남는다: 오목 로비의 [수락]은 아무 게이트도 없고, 서버의 오목 쪽 게이트는 체스·테트리스를 모른다.
     *
     * INV-GamesStore-72b0b7e9 이식: 부르는 자리의 가드는 [gomokuEntryBlock] 하나다 — 그 값이 **세 방향 가운데 둘**(체스·테트리스)을 이미 함께
     *   보므로 이 길에 조건을 더 적지 않는다. 두 곳에 적으면 한 곳만 넓히는 날 조용히 갈린다.
     */
    private fun blockedGomokuRoute(): GamesRouteStep {
        pendingGomokuFocusID = null
        return GamesRouteStep.PopToRoot
    }

    private fun openGomoku(focusID: String?) {
        if (!isGomokuScreenVisible) {
            // 화면이 곧 나타난다(push) — 나타날 때 꺼내 쓴다.
            pendingGomokuFocusID = focusID
            return
        }
        pendingGomokuFocusID = null
        context.gomoku.openWindow(focusID)
    }

    private fun presentGomokuScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isGomokuScreenVisible) return
        context.router.present(GamesDestination.Gomoku)
    }

    /** 체스 판이 막 열렸다 — 체스 화면을 연다(게임 탭을 고르고 · 쌓인 화면을 비우고 · 체스를 쌓는다). */
    private fun presentChessScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isChessScreenVisible) return
        context.router.present(GamesDestination.Chess)
    }

    /**
     * 테트리스 판이 막 열렸다(내 신청이 수락됨 · 내가 수락함 · 앱을 다시 켜니 진행 중인 판) — 테트리스 화면을 연다.
     *
     * INV-GamesStore-c97985ac 이식: 이 문이 **없으면 수락이 화면을 못 연다.** 수락 뒤 30초 안에 준비 보고를 못 내면 `no_show` 무승부이고(D4),
     *   준비는 **창이 보일 때만** 나간다(코어 머리말 ⑨). 즉 화면이 안 열리면 수락한 판이 통째로 흘러간다.
     * INV-GamesStore-4b5947a1 이식: `!isTetrisScreenVisible` 가드가 **화면을 두 번 쌓는 것**을 막는다 — [tetrisScreenDidAppear] 가 깃발을
     *   먼저 적는 까닭이 이것이다(그 안의 `openWindow` 가 이 문을 부른다).
     */
    private fun presentTetrisScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isTetrisScreenVisible) return
        context.router.present(GamesDestination.TetrisDuel)
    }

    /**
     * 아잉 큐브 판이 막 열렸다 — 큐브 화면을 연다. `!isRummyScreenVisible` 가드가 화면을 두 번 쌓는 것을 막는다([rummyScreenDidAppear] 가 깃발을 먼저 적는 까닭).
     * **이 기기가 손댄 판에서만 연다**(iOS GamesStore.swift `presentRummyScreen` @ ios-1017-cube): 다른 기기로 하는 판을 읽기만 한 기기가 보던 탭에서 끌려 나와 가로로 돌면 안 된다.
     * 여기서 보낸 만들기 · 참가 · 시작은 보내기 전에 장부에 적으므로 이 기기의 판은 언제나 열린다. 놀던 기기의 판은 게임 탭 카드로 들어간다.
     */
    private fun presentRummyScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isRummyScreenVisible || context.rummy?.isEngagedInCurrentMatch != true) return
        context.router.present(GamesDestination.Rummy)
    }

    /**
     * 아잉 뒤집기 판이 막 열렸다(내 신청이 수락됨 · 내가 수락함 · 앱을 다시 켜니 진행 중인 판) — 아잉 뒤집기 화면을 연다(게임 탭을 고르고 · 쌓인 화면을
     * 비우고 · 쌓는다). 딥링크·푸시 가지는 없다(결정 "채팅·푸시 없음"). `!isReversiScreenVisible` 가드가 화면을 두 번 쌓는 것을 막는다.
     * ★ 큐브와 달리 **'이 기기가 손댄 판' 가드가 없다**(장부 미이식 — ReversiStore 머리말): 같은 계정의 다른 기기(맥)가 연 판에서도 이 문이 열린다 —
     *   Android 오목과 같은 수준이다. 아이폰 1.0.17 은 `ownsMatch` 로 막는다.
     */
    private fun presentReversiScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isReversiScreenVisible || context.reversi == null) return
        context.router.present(GamesDestination.Reversi)
    }

    /** 1:1 길건너 판이 막 열렸다 — 화면을 연다(판 8 — iOS 1.0.18). 코어는 **이 기기가 두는 판**에서만 부른다(한 판 한 기기). */
    /** 아잉 마작 판이 막 열렸다 — 화면을 연다(판 8). 코어는 이 기기가 연 판에서만 부른다. */
    private fun presentMahjongScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isMahjongScreenVisible || context.mahjong == null) return
        context.router.present(GamesDestination.Mahjong)
    }

    /** 1:1 알까기 판이 막 열렸다 — 화면을 연다(판 8). */
    private fun presentAlkkagiScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isAlkkagiScreenVisible || context.alkkagi == null) return
        context.router.present(GamesDestination.Alkkagi)
    }

    private fun presentHillDuelScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isHillDuelScreenVisible || context.hillDuel == null) return
        context.router.present(GamesDestination.HillDuel)
    }
    private fun presentBumpSoccerScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isBumpSoccerScreenVisible || bumpSoccer == null) return
        context.router.present(GamesDestination.BumpSoccer)
    }
    private fun presentTankDuelScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isTankDuelScreenVisible || context.tankDuel == null) return
        context.router.present(GamesDestination.TankDuel)
    }

    private fun presentCrossyDuelScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isCrossyDuelScreenVisible || context.crossyDuel == null) return
        context.router.present(GamesDestination.CrossyDuel)
    }

    /** 아잉 줄다리기 판이 막 섰다 — 화면을 연다. 앱이 앞에 있을 때만 쌓는다. */
    private fun presentTugScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isTugScreenVisible || context.tug == null) return
        context.router.present(GamesDestination.Tug)
    }

    /** 아잉 윷놀이 화면을 연다(코어 `openWindow`). 앱이 앞에 있을 때만 쌓는다. */
    private fun presentYutScreen() {
        if (!isAppActive || !context.sessionStore.isSignedIn || isYutScreenVisible || context.yut == null) return
        context.router.present(GamesDestination.Yut)
    }
}

/** 체스 입구 판정이 읽는 체스 스토어 사실(W2-d `ChessStore` 가 구현한다 — Swift `GamesChessChallengeGate` 가 읽는 칸 그대로). */
interface GamesChessGateFacts {
    /** 보낸 체스 신청이 있다(Swift `store.outgoing != nil`). */
    val hasOutgoing: Boolean

    /** 판을 들고 있다(1:1·**로봇** 둘 다 — Swift `store.match != nil`). */
    val hasMatch: Boolean
    val isBusy: Boolean
}

/**
 * 체스 로비 [도전] 활성 조건 — 맥 `ChessOpponentRow.canChallenge`(`isCapable && !inMatch && !isBusy`)에 **폰에서 셋을 더한** 것이다:
 * 보낸 신청 · 내 판 · **다른 게임의 판**(한 사람 한 판). Android 는 넷째로 **판돈 대결 빌드 깃발**(G §8-17 #1 `duelsEnabled`)을 더한다.
 *
 * INV-GamesStore-8a3da434 이식: 왜 화면이 아니라 여기 있나: 체스 화면(W4-a Compose)은 판정을 묻어 두면 JVM 시험이 값으로 못 잰다.
 *   게이트를 화면에 적으면 되돌려도 빨개지는 시험이 없다.
 * INV-GamesStore-8ba74b82 이식: `userIsCapable` 은 서버 `capable` 이 **null 이면 false** 다(W2-d `ChessStore.user(from:)` 의 계약 — 그 값을
 *   그대로 넘긴다). 모르는 상대에게 신청해 `target_outdated` 를 받는 것보다, 모르면 막는 것이 낫다.
 */
object GamesChessChallengeGate {
    fun isEnabled(
        userIsCapable: Boolean, userInMatch: Boolean, store: GamesChessGateFacts, blockedBy: GamesBusyGame?, duelsEnabled: Boolean,
        /** 〔판 14 · CONTRACT-GGL §6-1〕 상대가 체스를 못 한다(로비 `game_blocked`). */
        userGameBlocked: Boolean = false,
    ): Boolean = duelsEnabled &&
        blockedBy == null &&
        !userGameBlocked &&
        userIsCapable &&
        !userInMatch &&
        !store.hasOutgoing &&
        // INV-GamesStore-9d8d4f3f 이식: `hasMatch` 가 **로봇 판까지** 막는 자리다([GamesStore.hasLiveChessRobotGame] 머리말) — 코어 `challenge` 에는
        //   `isAIMatch` 가드가 없어 여기를 열면 요청이 그대로 나가고, 1:1 판이 서는 순간 두던 로봇 판이 말없이 사라진다. 예외로 빼지 마라.
        !store.hasMatch &&
        !store.isBusy
}

/**
 * 판돈 시트의 [도전하기] 가 **실제로 요청을 낼 수 있는가**(낼 수 있으면 그 판돈, 못 내면 null). 판돈은 서버 CHECK 3·5·10 의 정수다.
 *
 * INV-GamesStore-be0e2038 이식: 왜 화면이 아니라 여기 있나: 신청이 나가는 **마지막 문**이라 "버튼이 비활성"이 아니라 **요청 0건**을 재야 하고
 *   (들어오는 다른 경로가 생기면 버튼 단언은 못 잡는다), 화면은 JVM 시험이 못 본다.
 */
object GamesChessStakeSend {
    fun sendable(selected: Int?, store: GamesChessGateFacts, balance: Long?, blockedBy: GamesBusyGame?, duelsEnabled: Boolean): Int? {
        if (selected == null || !duelsEnabled) return null
        if (!GamesChessStakeSelection.affordable(selected, balance)) return null
        if (store.isBusy || blockedBy != null) return null
        // 내 판(1:1·**로봇** 둘 다) · 보낸 신청이 있으면 낼 수 없다 — 게이트가 열린 뒤 상태가 바뀐 틈을 막는다.
        if (store.hasMatch || store.hasOutgoing) return null
        return selected
    }
}

/** 판돈 고르기(맥 `ChessStakePrompt` 와 같은 규약 — 고른 판돈을 다시 누르면 해제 · 잔액을 **모르면 막지 않는다**). */
object GamesChessStakeSelection {
    fun toggled(current: Int?, tapped: Int): Int? = if (current == tapped) null else tapped

    /** 이 판돈을 걸 수 있는가. **잔액을 모르면(null) 막지 않는다**(맥 0.3.29 규칙 — 서버가 거절하면 그때 안내한다). */
    fun affordable(stake: Int, balance: Long?): Boolean = balance == null || balance >= stake
}
