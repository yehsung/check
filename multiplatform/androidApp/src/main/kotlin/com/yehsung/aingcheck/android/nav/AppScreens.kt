// 원본: Sources/CheckMobileKit/App/MobileAppModel.swift · MobileRootView.swift @ ios-1014 (앱 모델 한 벌 → 탭 화면 · 이동 요청)
// 조립 파일(K11, 7차): 폰 앱 모델(W2-f PhoneAppModel) 하나를 화면 갈래(W3-a · W3-b · W4-a · W4-b · W4-c · W5-c) 진입 함수가 받는 값으로 푼다.
// 스토어를 새로 만들지 않는다 — 세션 · 지금 · 메시지 · 순위 · 나 · 게임 스토어와 루비 칸은 전부 앱 모델의 한 벌이다(§8-18 4 "같은 루비 칸").
// NavGraph · AingShell 은 이 값이 null 이면 자리표시를 그린다(셸 시험이 화면 없이 탭 · 딥링크만 잰다).
package com.yehsung.aingcheck.android.nav

import androidx.navigation.NavHostController
import com.yehsung.aingcheck.android.lifecycle.AppLifecycle
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteTargets
import com.yehsung.aingcheck.android.screens.account.AndroidAccountCleanup
import com.yehsung.aingcheck.android.screens.games.chess.ChessRoute
import com.yehsung.aingcheck.android.screens.games.gomoku.GomokuRoute
import com.yehsung.aingcheck.android.screens.me.MeDestinations
import com.yehsung.aingcheck.android.screens.now.NowWorkActions
import com.yehsung.aingcheck.android.screens.session.W3aScreenDeps
import com.yehsung.aingcheck.android.screens.settings.NotificationPrimerPort
import com.yehsung.aingcheck.android.screens.settings.PushPrefsSaves
import com.yehsung.aingcheck.android.screens.settings.PushSettingsPort
import com.yehsung.aingcheck.android.screens.settings.SessionPushSettingsPort
import com.yehsung.aingcheck.android.widget.rankingsMood
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.session.social.SocialSignInStore
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.now.NowMyCard
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.feature.phone.app.PhoneAppModel
import com.yehsung.aingcheck.feature.phone.push.PhonePushAuthorization
import com.yehsung.aingcheck.feature.phone.push.PhonePushKind
import com.yehsung.aingcheck.feature.phone.push.PhonePushText
import com.yehsung.aingcheck.feature.phone.routing.PhoneNavRequest
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.ReportDrafts
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerArt
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerArtSource
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameMe
import com.yehsung.aingcheck.ui.games.rummy.GamesRummyArt
import com.yehsung.aingcheck.ui.games.rummy.GamesRummyArtSource
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.AppearanceStore
import com.yehsung.aingcheck.ui.screens.settingscommon.NotificationPrimerContent
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * 화면 갈래 진입 함수의 의존 한 벌(앱에 하나 — AppContainer 가 만든다. 계측 시험은 스텁 서버의 앱 모델로 같은 것을 만든다).
 *
 * @param accountCleanup 계정 삭제 뒤 이 기기 정리(알림 서랍 · FCM 토큰 · 위젯 — W3-b).
 * @param screenArt 그림 캐시(초상 · 이모티콘 · 사진 — 앱에 하나, W3-a §4).
 */
class AppScreens(
    val phone: PhoneAppModel,
    val appearance: AppearanceStore,
    val prefs: KeyValueStore,
    val lifecycle: AppLifecycle,
    val currentBuild: Long,
    val accountCleanup: AndroidAccountCleanup,
    val screenArt: ScreenArt,
    /** 알림 권한 설명 시트를 띄울 때(W2-f AndroidPushSystem.isPrimerVisible). */
    val primerVisible: StateFlow<Boolean> = MutableStateFlow(false),
    /** 아잉 큐브 그림 받기·디스크(AndroidRummyArtSource). null 이면 번들 그림만(계측 시험 — 망을 타지 않는다). */
    rummyArtSource: GamesRummyArtSource? = null,
    /** 아잉 탱크 그림 받기·디스크(AndroidTankArtSource). null 이면 벡터만(계측 시험 — 망을 타지 않는다). */
    tankArtSource: com.yehsung.aingcheck.ui.games.tank.TankArtSource? = null,
    /**
     * 〔판 10 WP-16〕 구글·애플 로그인 스토어(앱에 하나 — 셸이 복귀 Intent 를 넘기고 로그인 · 가입 · 계정 삭제 화면이 쓴다). null 이면 소셜 로그인을 잇지
     * 않은 조립(계측 시험 스텁 — 단추는 꺼진 채).
     */
    val social: SocialSignInStore? = null,
    /** 아잉 박치기 축구 그림 받기·디스크(AndroidBumpSoccerArtSource). null 이면 벡터만(계측 시험 — 망을 타지 않는다). */
    bumpSoccerArtSource: BumpSoccerArtSource? = null,
    /** 〔B9〕 게임 칸 그림 받기·디스크(AndroidHubArtSource). null 이면 앱 안 그림만(계측 시험 — 망을 타지 않는다). */
    hubArtSource: com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubArtSource? = null,
    /** 〔판 15〕 윷놀이 · 줄다리기 새 판 그림 받기·디스크(AndroidYutTugArtSource). null 이면 벡터만(계측 시험 — 망을 타지 않는다). */
    yutTugArtSource: com.yehsung.aingcheck.ui.games.yuttug.YutTugArtSource? = null,
) {
    /** 〔판 15〕 윷놀이 · 줄다리기 새 판 그림 저장소(앱에 하나 — 받기는 실행에 한 번 · 없는 그림은 벡터). */
    val yutTugArt: com.yehsung.aingcheck.ui.games.yuttug.YutTugArt = com.yehsung.aingcheck.ui.games.yuttug.YutTugArt(yutTugArtSource)

    /** 〔B9〕 게임 칸 그림 저장소(앱에 하나 — 게임 고르기를 처음 열 때 실행에 한 번 받는다 · 없으면 앱 안 그림). */
    val hubArt: com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubArt = com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubArt(hubArtSource)

    /** 아잉 큐브 그림 저장소(앱에 하나 — 받기는 실행에 한 번). */
    val rummyArt: GamesRummyArt = GamesRummyArt(rummyArtSource)

    /** 아잉 박치기 축구 그림 저장소(앱에 하나 — 받기는 실행에 한 번 · 없는 그림은 벡터). */
    val bumpSoccerArt: BumpSoccerArt = BumpSoccerArt(bumpSoccerArtSource)

    /**
     * 아잉 박치기 축구 연습(앱에 하나 — 화면을 떠났다 와도 정지한 판이 남는다 · 세기는 기기 값 `bumpSoccer.practiceLevel`).
     * 연습(컴퓨터 상대)은 그룹이 막지 않는다(GGL v2).
     */
    val bumpSoccerPractice: BumpSoccerPracticeModel = BumpSoccerPracticeModel(prefs).also { practice ->
        // 1:1 판이 이 기기에서 시작되면 연습을 접는다(아이폰 onMatchStarted 의 `soccerPractice.quit()` · RULES §2.12 — 12-08).
        phone.games.quitBumpSoccerPractice = { practice.quit() }
    }
    /** 아잉 탱크 그림 저장소(앱에 하나 — 받기는 실행에 한 번 · 없는 그림은 벡터). */
    val tankArt: com.yehsung.aingcheck.ui.games.tank.TankArt = com.yehsung.aingcheck.ui.games.tank.TankArt(tankArtSource)

    /**
     * 아잉 탱크 혼자 판(앱에 하나 — 화면을 떠났다 와도 정지한 판이 남는다). 이어하기 자리 · 내 최고는 계정별 기기 값(`aing.minigame.tank.*.<uid>`)이고
     * 로그아웃 사슬에서 지운다. 혼자 판이라 그룹이 막지 않는다(GGL v2).
     */
    val tankPlay: com.yehsung.aingcheck.core.stores.tank.TankPlayModel =
        com.yehsung.aingcheck.core.stores.tank.TankPlayModel(
            prefs, userID = { phone.session.userID },
        )

    /**
     * 아잉 탱크 서버 점수 올리기(판 시작 토큰 → 판 끝 제출 → 순위 새로 고침). 미니게임 허브와 같은 문맥 · 같은 받기 · 같은 공개 여부(game 'tank').
     * 막힘은 판 모델과 **같은 고리**(스위치 꺼짐이면 늘 열림). 서버에 'tank' 가 없는 창에서는 토큰이 없어 조용히 지나간다.
     */
    val tankRecorder: com.yehsung.aingcheck.core.stores.tank.TankRoundRecorder =
        com.yehsung.aingcheck.core.stores.tank.TankRoundRecorder.of(phone.games.miniGames)

    /**
     * 게임 고르기 탱크 칸의 오늘 순위(앱에 하나 — 탱크 화면의 순위 칸과 같은 받기 · game 'tank'). 아이폰은 탱크가 미니게임 종류라 허브 요약이 함께 받는다 —
     * 여기서는 [refreshTankHubBoard] 가 같은 규칙(60초 스로틀 · 새 판이 서버에 올라갔으면 바로)으로 받는다.
     */
    val tankHubBoard: com.yehsung.aingcheck.core.stores.tank.TankBoardModel =
        com.yehsung.aingcheck.core.stores.tank.TankBoardModel.of(phone.games.miniGames.context)
    private var tankHubLoadedAt: com.yehsung.aingcheck.core.wire.SwiftDate? = null
    private var tankHubRevision: Long = -1L
    private var tankHubUser: String? = null

    /** 게임 고르기를 열 때(GamesHubTank.refresh). 계정이 바뀌었거나 · 새 판이 올라갔거나 · 60초가 지났으면 오늘 순위를 받는다. */
    suspend fun refreshTankHubBoard() {
        val now = phone.environment.clock.now()
        val user = phone.session.userID
        val last = tankHubLoadedAt
        val fresh = last != null && user == tankHubUser && tankRecorder.recordedRevision == tankHubRevision &&
            now.timeIntervalSince(last) < com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub.summaryThrottleSeconds
        if (fresh || tankHubBoard.board.loading) return
        tankHubLoadedAt = now
        tankHubUser = user
        tankHubRevision = tankRecorder.recordedRevision
        tankHubBoard.loadToday(withWinner = false)
    }

    init {
        // 로그아웃 사슬(PhoneAppModel.sessionDidSignOut 끝) — 앞 계정의 이어하기 · 최고를 지우고 돌던 판을 접는다. 앞 계정의 토큰 · 인편도 버린다.
        phone.signOutListeners += {
            tankPlay.sessionDidSignOut()
            tankRecorder.reset()
            // 신고 창에 쓰던 글도 앞 계정의 것이다(직접 로그아웃 · 저절로 풀림 모두 이 사슬을 지난다).
            ReportDrafts.clearAll()
        }
        // 앞으로 올 때 · 로그인 — 지난 실행이 기기에 남긴 탱크 점수를 민다(탱크 화면을 안 열어도).
        phone.activeListeners += { tankRecorder.flush() }
        tankPlay.onRoundStarted = { tankRecorder.roundStarted() }
        tankPlay.onRoundFinished = { score -> tankRecorder.roundFinished(score) }
    }

    /** 〔판 10 · WP-03〕 내 그룹 소속(고른 그룹 — 지금 탭 칩 · 순위 탭 칩 · 나 탭 '내 그룹' 줄이 함께 읽는다). 앱 모델의 한 벌이다. */
    val groups: com.yehsung.aingcheck.core.stores.groups.GroupsStore get() = phone.groups

    /** W3-a 화면(세션 · 지금 · 메시지). 착용 캐릭터 · 루비는 나 탭 스토어(같은 루비 칸)에서 읽는다. */
    val w3a: W3aScreenDeps = W3aScreenDeps(
        session = phone.session,
        messages = phone.messages,
        now = phone.now,
        nowWork = PhoneNowWork(phone),
        characterID = { phone.me.equippedServerID },
        rubyBalance = { phone.me.rubyBalance },
        currentBuild = currentBuild,
    )

    /** 설정 화면의 서버 선호값 문(세션 스토어의 기기 등록 응답 · savePushPrefs — 푸시 조정자와 같은 원천). */
    val pushSettings: PushSettingsPort = SessionPushSettingsPort(phone.session)

    /** 알림 종류 저장 줄 — 세션 자리에서 돈다(설정 화면을 떠나도 저장이 끝나 세션 값이 서버를 따른다 — iOS 비구조 Task 와 같다). */
    val pushPrefsSaves: PushPrefsSaves = PushPrefsSaves(pushSettings, phone.session.scope)

    /**
     * 알림 권한 설명 시트(글자는 W2-f 한 벌). 〔판 14 출시 전 R27〕 그룹 문이 열렸으면([groupWording]) 아이폰 1.0.25 와 같은 묶음 다섯 줄
     * (메시지 · 그룹 · 대결 신청 · 제보 답장 · 근무 확인), 닫힌 legacy 는 판 9 다섯 줄 그대로(DV-09).
     */
    fun primerContent(groupWording: Boolean): NotificationPrimerContent = NotificationPrimerContent(
        title = PhonePushText.primerTitle,
        body = PhonePushText.primerBody,
        macNote = PhonePushText.primerMacNote,
        settingsNote = PhonePushText.primerSettingsNote,
        allow = PhonePushText.primerAllow,
        later = PhonePushText.primerLater,
        kinds = PhonePushKind.primerKinds(groupWording).map {
            if (groupWording) NotificationPrimerContent.Kind(it.rawValue, it.primerTitle, it.primerDetail)
            else NotificationPrimerContent.Kind(it.rawValue, it.settingTitle, it.settingDetail)
        },
    )

    val primerPort: NotificationPrimerPort = object : NotificationPrimerPort {
        override val isRequesting: Boolean get() = phone.push.isRequestingAuthorization
        override suspend fun allow() = phone.push.primerAllow()
        override fun later() = phone.push.primerLater()
    }

    /** 내 근무 상태(지금 탭 내 카드 — 없으면 null). 나 탭 무대 · 순위 내 얼굴 · 대국 내 얼굴이 같은 판정을 쓴다. */
    fun myMood(): CharacterMood? = phone.now.myCard(phone.environment.clock.now())?.let { card ->
        if (card.isWorking) (if (card.isStale) CharacterMood.Lost else CharacterMood.Working) else CharacterMood.Off
    }

    /** 대국 화면의 내 얼굴(W4-a §4 · 대국 · 결과 · 판 머리). 로그인 전이면 모름. 출처 규칙은 [BoardGameMeRule](iOS `GamesMeIdentity.current`). */
    fun boardGameMe(): BoardGameMe {
        if (!phone.session.isSignedIn) return BoardGameMe.unknown
        val snapshot = phone.widgets.current
        return BoardGameMeRule.of(
            meName = phone.me.displayName,
            teamStatusName = phone.now.myStatus?.name,
            meEquippedLoaded = phone.me.equippedLoaded,
            meEquippedCharacterID = phone.me.equippedServerID,
            snapshotCharacterID = snapshot?.characterID,
            nowCard = phone.now.myCard(phone.environment.clock.now()),
            snapshotMood = snapshot?.rankingsMood(),
        )
    }
}

/**
 * 대국 화면 '나' 얼굴의 출처(원본: Sources/CheckMobileKit/Games/GamesComponents.swift:86-107 `GamesMeIdentity.current` @ 3bd04bd).
 *  · 캐릭터: 나 탭이 착용을 읽었으면 그 값, 아니면 위젯 스냅숏의 지난 값.
 *  · 표정: 지금 탭 내 카드(근무 중 → 신호가 끊겼으면 연결 끊김) → 카드가 없으면 스냅숏 상태 → 둘 다 모르면 **표정 없음(plain)** —
 *    모르는 것을 '근무 안 함'으로 말하지 않는다(7차 전 Android 는 카드가 없으면 늘 근무 안 함이었다).
 *  · 이름: 나 탭 이름 → 없으면 팀 상태의 내 이름(앞뒤 공백을 걷고 비면 모름).
 * '연결 끊김'은 카드가 끊겼다고 할 때만 나온다 — 그 판정(팀 상태를 받은 시각에 last_seen_at 나이 > 90초)은 iOS 와 같은 NowStore.myCard 다.
 */
object BoardGameMeRule {
    fun of(
        meName: String?,
        teamStatusName: String?,
        meEquippedLoaded: Boolean,
        meEquippedCharacterID: String?,
        snapshotCharacterID: String?,
        nowCard: NowMyCard?,
        snapshotMood: CharacterMood?,
    ): BoardGameMe {
        val characterID = if (meEquippedLoaded) meEquippedCharacterID else snapshotCharacterID
        val mood = when {
            nowCard != null -> if (nowCard.isWorking) (if (nowCard.isStale) CharacterMood.Lost else CharacterMood.Working) else CharacterMood.Off
            snapshotMood != null -> snapshotMood
            else -> CharacterMood.Plain
        }
        val name = (meName ?: teamStatusName)?.trim()?.takeIf { it.isNotEmpty() }
        return BoardGameMe(name = name, characterID = characterID, mood = mood)
    }
}

/** 지금 탭 근무 버튼 문(W2-f PhoneWorkController 를 그대로 옮긴다 — 화면은 판정을 다시 적지 않는다). */
class PhoneNowWork(private val phone: PhoneAppModel) : NowWorkActions {
    override val showsWorkControl: Boolean get() = phone.work.showsWorkControl
    override val showsDisabledWorkControlForNoTeam: Boolean get() = phone.work.showsDisabledWorkControlForNoTeam
    override val isMyWorkOpen: Boolean get() = phone.work.isMyWorkOpen
    override val myWorkOrigin: NowWorkOrigin get() = phone.work.myWorkOrigin
    override val isPushDenied: Boolean get() = phone.push.authorization == PhonePushAuthorization.denied
    override val isWorkCheckOff: Boolean get() = phone.push.workCheckOff
    override val isCheckUnsent: Boolean get() = phone.work.checkUnsent
    override suspend fun clockIn() = phone.work.clockIn()
    override suspend fun clockOut() = phone.work.clockOut()
}

/**
 * 폰 라우터의 이동 요청(W2-f §3 표)을 NavController 로 옮긴다. 딥링크 · 알림 · 허브 카드가 모두 이 한 문을 지난다
 * (셸이 router.open 을 직접 부르지 않는다 — PhoneSourceContractTest).
 */
object NavRequests {
    fun apply(request: PhoneNavRequest, nav: NavHostController, navigator: ShellNavigator) {
        when (request) {
            is PhoneNavRequest.Open -> when (val target = request.target) {
                // 〔WP-18〕 가입 결과 알림의 안쪽 대상(글자는 아이폰과 같은 `teams` · `team/<id>` — 화면만 안드로이드 몫): 거절 = 공개 그룹 찾기,
                // 승인 = 지금 탭(앱 모델이 열기 전에 지금 탭 + 고르기로 풀지만, 혹시 넘어와도 상세가 아니라 지금 탭).
                PhoneRouteTarget.GroupFind -> navigator.open(RoutePlans.groupFind)
                is PhoneRouteTarget.GroupOnNow -> navigator.open(AingRoute.Now)
                else -> RouteTargets.route(target)?.let(navigator::open)
            }
            is PhoneNavRequest.PresentGames -> {
                navigator.popToRoot(com.yehsung.aingcheck.android.routing.AingTab.GAMES)
                val dest: Any? = when (val d = request.destination) {
                    GamesDestination.Gomoku -> GomokuRoute.lobby()
                    GamesDestination.Chess -> ChessRoute.lobby()
                    GamesDestination.TetrisDuel -> Dest.TetrisDuel
                    GamesDestination.Rummy -> Dest.Rummy
                    // 아잉 뒤집기(판 7). 스토어가 없는 조립(떼어 내기 깃발 끔)에서는 게임 탭 스토어가 이 요청을 아예 내지 않는다(presentReversiScreen 가드).
                    GamesDestination.Reversi -> Dest.Reversi
                    GamesDestination.CrossyDuel -> Dest.CrossyDuel
                    GamesDestination.Alkkagi -> Dest.Alkkagi
                    GamesDestination.Mahjong -> Dest.Mahjong
                    GamesDestination.Tug -> Dest.Tug
                    GamesDestination.Yut -> Dest.Yut
                    GamesDestination.HillDuel -> Dest.HillDuel
                    GamesDestination.BumpSoccer -> Dest.BumpSoccer
                    GamesDestination.Tank -> Dest.Tank
                    GamesDestination.TankDuel -> Dest.TankDuel
                    is GamesDestination.MiniGame -> RouteTargets.miniGame(d.kind)?.let { Dest.MiniGame(it.raw) }
                }
                dest?.let { nav.navigate(it) { launchSingleTop = true } }
            }
            is PhoneNavRequest.PushMe -> {
                navigator.selectTab(com.yehsung.aingcheck.android.routing.AingTab.ME)
                // 〔WP-03〕 다른 탭에 사는 목적지('내 그룹' → 지금 탭)는 그 탭으로 옮겨 쌓는다(나 탭 줄과 같은 한 길).
                MeDestinations.open(request.destination, { nav.navigate(it) }, navigator)
            }
            is PhoneNavRequest.PopToRoot -> navigator.popToRoot(RouteTargets.tab(request.tab))
        }
    }
}

/** 탭 뿌리로(탭 막대 다시 누름 · PopToRoot). */
fun ShellNavigator.popToRoot(tab: com.yehsung.aingcheck.android.routing.AingTab) {
    selectTab(tab)
    val root = RoutePlans.defaultRoot(tab)
    nav.popBackStack(root, inclusive = false)
}
