// 원본: Sources/CheckMobileKit/App/MobileAppModel.swift · Sources/CheckMobileKit/App/MobileEnvironment.swift(조립 재료) @ 3bd04bd
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import com.yehsung.aingcheck.core.net.fetchGameSwitches
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.stores.rooms.adoptRoomMatch
import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.foundation.platform.InstallationIdentity
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.foundation.platform.Logger
import com.yehsung.aingcheck.core.foundation.platform.SingleInstanceGuard
import com.yehsung.aingcheck.core.foundation.platform.TokenVault
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransport
import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.session.app.AppInfo
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.stores.characters.AppUserCharacterStore
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.chess.isAIMatch
import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.core.stores.games.GamesRouteStep
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.gomoku.SessionGomokuHost
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.stores.teamchat.noteBlockedFromTeamChat
import com.yehsung.aingcheck.core.stores.messages.loadBlocks
import com.yehsung.aingcheck.core.stores.me.DrawableCharacterSource
import com.yehsung.aingcheck.core.stores.me.MeRoute
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.RubyBalanceCell
import com.yehsung.aingcheck.core.stores.me.equippedCharacterID
import com.yehsung.aingcheck.core.stores.me.presentCakeGiftIfDue
import com.yehsung.aingcheck.core.stores.me.refreshAchievementsAfterGameResult
import com.yehsung.aingcheck.core.stores.me.streakDays
import com.yehsung.aingcheck.core.stores.me.weeklyWorkDidChange
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerStore
import com.yehsung.aingcheck.feature.phone.messages.MessageBannerStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowTodoStorage
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.stores.reversi.ReversiStore
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.stores.crossy.SocketCrossyDuelFrameChannel
import com.yehsung.aingcheck.core.net.realtime.BroadcastFrameSocket
import com.yehsung.aingcheck.core.net.realtime.RealtimeFeature
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerLockstep
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelLockstep
import com.yehsung.aingcheck.core.stores.rummy.RummyStore
import com.yehsung.aingcheck.core.stores.rummy.setHiddenPeers
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.wire.SwiftUUID
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.NoticePlatform
import com.yehsung.aingcheck.feature.phone.push.PhoneFeedbackDiagnostics
import com.yehsung.aingcheck.feature.phone.push.PhonePushCoordinator
import com.yehsung.aingcheck.feature.phone.connectivity.PhoneConnectivity
import com.yehsung.aingcheck.feature.phone.realtime.PhoneRealtimeRunner
import com.yehsung.aingcheck.feature.phone.realtime.RealtimeSignalReceiver
import com.yehsung.aingcheck.feature.phone.routing.PhoneBadges
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouter
import com.yehsung.aingcheck.feature.phone.routing.PhoneTab
import com.yehsung.aingcheck.feature.phone.widget.NowWidgetSnapshotSink
import com.yehsung.aingcheck.feature.phone.widget.WidgetSnapshotFile
import com.yehsung.aingcheck.feature.phone.widget.WidgetSnapshotWriter
import com.yehsung.aingcheck.feature.phone.work.PhoneWorkController
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.yield

/**
 * 폰 앱 조립 재료(Swift `MobileEnvironment`). 조립 지점(Android `AppContainer` — K11 조정자)이 플랫폼 구현을 채워 넘긴다. 벽시계([clock])·
 * HTTP 엔진([service])·금고·설치 식별자는 전부 조립 지점에서만 만든다(구조 시험 R2 · 단일 HTTP 팩토리 G §8-12).
 */
class PhoneEnvironment(
    val service: SupabaseWorkService,
    val vault: TokenVault,
    val prefs: KeyValueStore,
    val appInfo: AppInfo,
    val installationIdentity: InstallationIdentity,
    val clock: SessionClock,
    val instanceGuard: SingleInstanceGuard,
    /** 앱 구성(판돈 대결 깃발 — §8-17 #1, BuildConfig 를 읽는 곳은 조립 한 곳). */
    val appConfig: AppConfig,
    /** 스토어·세션이 도는 자리(앱 = `Dispatchers.Main.immediate` 한 줄기). */
    val scope: CoroutineScope,
    /** 실시간 소켓(시험 프로세스에서는 null — 실 전송자는 시험에서 태어나지 못한다, C§4 #17). */
    val realtimeTransport: RealtimeTransport?,
    /** 벽시계 타이머(실시간 주기 점검 · 지금 탭 60초 새로고침)를 띄울지. 시험·데모 고정 시계는 false. */
    val runsTimers: Boolean,
    /** 위젯 스냅숏 파일(앱 전용 폴더의 `widget-snapshot.json`). */
    val widgetFile: WidgetSnapshotFile,
    /** 위젯 타임라인 새로고침(Glance `updateAll` — 조립이 넣는다). */
    val reloadWidgetTimelines: () -> Unit,
    /** 할 일 파일 자리(위젯 체크와 같은 파일 — W2-b). */
    val todoStorage: NowTodoStorage,
    /** 이름 정렬(Swift `localizedStandardCompare` — W1-c NaturalKoCollation). */
    val collation: Collation,
    /** K9: 번들에 초상이 실린 캐릭터(ui `CharacterArt.drawableCharacterSource`). */
    val drawableCharacters: DrawableCharacterSource,
    /** 이 빌드가 초상을 그릴 수 있는 캐릭터 id(캐릭터 한 표 — 모르는 id 를 입은 사람은 이니셜). */
    val knownCharacterIDs: List<String>,
    val logger: Logger? = null,
    /** 사진 줄이기(판 9 — 제보 캡처 · Android BitmapFactory). null 이면 캡처 입구가 숨는다(시험 기본). */
    val photoEncoder: com.yehsung.aingcheck.core.stores.me.PhotoEncoding? = null,
    /** 데모 조립(stub 변형). 스토어는 이 값으로 동작을 바꾸지 않는다 — 설명 시트만 띄우지 않는다. */
    val isDemo: Boolean = false,
    /**
     * 1:1 길건너 판 표시 프레임 소켓(둘째 소켓 — 판 8). 조립 지점이 Ktor 로 만든다. 시험 프로세스·리얼타임 킬스위치면 null 을 돌려준다 — 그러면 판은
     * 대체 길(DB 보고만)로 돌고 상대 반투명 그림자는 안 보인다. 기본(null 함수)은 프레임 없음.
     */
    val frameSocketFactory: (() -> BroadcastFrameSocket?)? = null,
    /**
     * 〔판 14 · A45〕 운영체제가 주는 이 기기 이름 · 모델 · 판(등록 `ok` 뒤 device_describe). null 이면 보내지 않는다(시험 기본).
     * 못 얻은 칸은 null — 지어내지 않는다(대표 #d_z4QSuTzlzLFN "기기 이름은 기기에 설정된 이름 그대로").
     */
    val deviceDescriber: (() -> com.yehsung.aingcheck.core.wire.models.DeviceDescription)? = null,
    /**
     * 〔판 14 · A48〕 내 주간 목표. null = 읽지 않는다(시험 기본 — 판 13 과 같은 호출). Android 조립은 `BuildConfig.DEBUG` 를 넘긴다:
     * false(출시) = 서버 스위치가 꺼져 있으면 설정 줄이 숨고 고리는 지금 그대로 · true(디버그) = 꺼져 있어도 설정 줄 · '켠 뒤 미리 보기' 고리.
     */
    val weeklyGoalPreview: Boolean? = null,
    /** 〔판 22 · 대표 #d_k4xs0wi71Lmo〕 마지막에 본 '지금' 파일(앱 전용 폴더). null = 이 기능이 없는 조립(시험 기본 — 판 21 과 같은 그림 · 같은 호출). */
    val nowLastSeen: com.yehsung.aingcheck.core.stores.now.NowLastSeenStorage? = null,
)

/**
 * 폰 앱의 컨테이너(Swift `MobileAppModel` · SPEC-ios-build §1-4). 세션 · 라우터 · 실시간 · 위젯 스냅숏 · 오목·체스·테트리스 · 탭 스토어 5개 · 폰 근무 ·
 * 푸시를 한 번 만들고 수명을 잇는다. Android 조립(K11)은 [PhoneEnvironment] 를 채워 이것을 하나 만들고, 셸의 수명 사건을 이 문으로 넘긴다
 * (조립 순서는 저장소 밖 assembly.md).
 *
 * 수명 규칙(탭 스토어가 기대해도 되는 것 — Swift 그대로)
 * - 스토어는 앱 실행 동안 하나다. 로그인 전에도 만들어져 있다.
 * - [sceneDidBecomeActive] 는 프로세스가 앞으로 올 때(`ProcessLifecycleOwner` ON_START). 스토어 활성화는 **로그인 상태에서만**.
 * - [sceneDidEnterBackground] 는 ON_STOP(ON_PAUSE 는 끊지 않는다 — E§5.1).
 * - 세대가 바뀌면(로그아웃·치명 만료) 전부 `reset()` 한다 — 오목·체스·테트리스·라우터·루비 미러·실시간·위젯도 함께.
 */
class PhoneAppModel(val environment: PhoneEnvironment) {
    val session: SessionStore
    val router: PhoneRouter = PhoneRouter()
    val realtime: PhoneRealtimeRunner

    /** 〔판 14 · B44〕 망 상태 한 칸(어댑터가 알리고 셸이 '연결 끊김' 한 줄을 그린다). 돌아오면 [networkDidReturn]. */
    val connectivity: PhoneConnectivity = PhoneConnectivity(environment.scope).also { it.onReturn = { networkDidReturn() } }
    val widgets: WidgetSnapshotWriter

    /** 루비 칸 **하나**(오목·체스·테트리스·확성기·나 탭·폰 근무 지갑). */
    val ruby: RubyBalanceCell = RubyBalanceCell()
    val links: PhoneStoreLinks = PhoneStoreLinks()
    val context: PhoneContext
    val gomokuHost: SessionGomokuHost
    val gomoku: GomokuStore
    val chess: ChessStore
    val tetris: TetrisDuelStore

    /** 아잉 큐브(2~4인). 화면은 다음 단계 — 지금은 초대 배지 · 한 사람 한 판 · 확성기 미룸 · 실시간까지 잇는다. */
    val rummy: RummyStore

    /**
     * 아잉 뒤집기(판 7 — 대표 답 #d_DdwzmxPClGqk "다 넣기 (루비 걸기 포함)"). **떼어 내기 깃발**(`AppConfig.reversiEnabled`)이 꺼지면 null 이다 — 스토어를
     * 만들지 않으니 요청 · 실시간 가지 · 카드 · 배지 · 입구 막기 · 미션 꼬리 숨김이 전부 판 7 이전과 같다(PhoneReversiWiringTest 가 잰다).
     */
    val reversi: ReversiStore?

    /** 1:1 길건너(판 8 — 아이폰 1.0.18 맞추기). 떼어 내기 깃발(`AppConfig.crossyDuelEnabled`)이 꺼지면 null. */
    val crossyDuel: CrossyDuelStore?

    /** 아잉 언덕 드라이브 1:1(2026-12-06). 떼어 내기 깃발(`AppConfig.hillDuelEnabled`)이 꺼지면 null. 입구는 서버 문이 따로 가린다. */
    val hillDuel: com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore?
    /** 아잉 박치기 축구 1:1(12-08). 떼어 내기 깃발(`AppConfig.bumpSoccerDuelEnabled`)이 꺼지거나 내는 앱이면 null. 입구는 서버 문이 따로 가린다. */
    val bumpSoccer: com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelStore? get() = if (shipsBumpSoccer()) context.bumpSoccer else null
    /** 아잉 탱크 1:1(12-18 · #d_n2D4WxXkAbNo). 떼어 내기 깃발(`AppConfig.tankDuelEnabled`)이 꺼지면 null. 입구는 서버 문 · 스위치 `tank_duel` 이 따로 가린다. */
    val tankDuel: com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore?

    /** 1:1 알까기(판 8 — 아이폰 1.0.18 맞추기). 떼어 내기 깃발(`AppConfig.alkkagiEnabled`)이 꺼지면 null. */
    val alkkagi: com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore?

    /** 아잉 마작(판 8 — 아이폰 1.0.18 맞추기). 떼어 내기 깃발(`AppConfig.mahjongEnabled`)이 꺼지면 null. */
    val mahjong: com.yehsung.aingcheck.core.stores.mahjong.MahjongStore?

    /** 아잉 줄다리기. 떼어 내기 깃발(`AppConfig.tugEnabled`)이 꺼지면 null. */
    val tug: com.yehsung.aingcheck.core.stores.tug.TugStore?

    /** 아잉 윷놀이(1:1 · 루비 없음). 떼어 내기 깃발(`AppConfig.yutEnabled`)이 꺼지면 null. */
    val yut: com.yehsung.aingcheck.core.stores.yut.YutStore?
    val characters: AppUserCharacterStore
    val push: PhonePushCoordinator

    /**
     * 〔판 10 · WP-03〕 내 그룹 소속(team_mine · 고른 그룹 — 지금 탭 · 순위 탭이 함께 쓴다). 값의 주인은 세션 프로필이고 이 스토어가 화면 값으로 비춘다.
     * 세션의 소속 고리를 쥐므로 앱에 하나다.
     */
    val groups: GroupsStore

    /** 〔판 10 · WP-12〕 그룹 대화방(메시지 탭 맨 위 절 · 방 · 안 읽은 수). 문이 닫히면(legacy · team_chat 꺼짐) 호출 0. */
    val teamChat: TeamChatStore
    val now: NowStore
    val messages: MessagesStore

    /** 확성기 배너(2026-10-30 — Swift `MobileAppModel.megaphoneBanner` @ a6791165). 셸이 탭 위 오버레이로 [MegaphoneBannerStore.current] 를 그린다. */
    val megaphoneBanner: MegaphoneBannerStore

    /** 〔판 14 · B10 · #d_SYtpjKuTFxfA〕 앞에서 받은 1:1 · 그룹 대화방 새 글의 앱 안 배너. 셸이 확성기 배너와 같은 자리에 그린다(둘은 차례로). */
    val messageBanner: MessageBannerStore

    /** 지금 시트·대화상자가 떠 있는가(셸이 채운다 — 오버레이가 그 밑에 깔리면 미룬다). Swift `megaphoneModalProbe`. */
    var megaphoneModalProbe: () -> Boolean = { false }
    val rankings: RankingsStore
    val gamesContext: PhoneGamesContext

    /** 〔판 15 · 게임 끄고 켜기〕 서버가 꺼 둔 게임 키(게임 탭 · 링크 · 배지가 읽는다). */
    val gameSwitches: com.yehsung.aingcheck.core.stores.games.GameSwitchStore
    val games: GamesStore
    val me: MeStore
    val work: PhoneWorkController
    val widgetSink: NowWidgetSnapshotSink

    var isSceneActive: Boolean = false
        private set
    private var started = false
    private var startJob: Job? = null

    /** 〔판 10〕 앞에 있는 동안 5분마다 서버 문을 다시 묻는 타이머(백그라운드에서 멈춘다 · [PhoneEnvironment.runsTimers] 를 따른다). */
    private var serverGateTimer: Job? = null

    /** 서버 문 주기 타이머가 돌고 있는가(시험 · 진단). */
    val isServerGateTimerRunning: Boolean get() = serverGateTimer?.isActive == true

    /**
     * 실행 복원(`Launching`) 중에 온 딥링크. 로그인 상태가 되는 순간 연다 — 복원이 로그아웃·업데이트 필요로 끝나면 버린다(앱이 꺼진 채 위젯·알림으로
     * 열리면 링크가 client_release 왕복보다 먼저 온다 — dbase-fix 검증 V1).
     */
    var pendingLaunchRoute: PhoneRouteTarget? = null
        private set

    /**
     * 〔판 10 · WP-13〕 로그인 전에 받은 그룹 초대 링크의 코드(정규화). 다른 링크와 달리 **로그아웃이어도 버리지 않는다** — 남의 화면을 여는 링크가 아니라
     * 가입하러 온 사람의 첫 링크다(아이폰 `MobileAppModel.keepsWhileSignedOut` 와 같은 결정). 로그아웃 화면이 가입 초대 칸에 채우고([dropPendingInvite] —
     * 가입이 그 칸으로 합류해 보면 지운다), 로그인되면 서버 문을 다시 물은 뒤 연다([openRoute]).
     */
    var pendingInviteCode: String? by mutableStateOf(null)
        private set

    init {
        val env = environment
        val scope = env.scope
        session = SessionStore(
            service = env.service,
            vault = env.vault,
            prefs = env.prefs,
            appInfo = env.appInfo,
            installationIdentity = env.installationIdentity,
            clock = env.clock,
            instanceGuard = env.instanceGuard,
            parentScope = scope,
        )
        session.deviceDescriber = env.deviceDescriber
        realtime = PhoneRealtimeRunner(env.service, env.realtimeTransport, env.clock, scope, runsTimers = env.runsTimers)
        realtime.attach(session)
        widgets = WidgetSnapshotWriter(env.widgetFile, env.clock, scope, env.reloadWidgetTimelines)
        context = PhoneContext(session, env.appConfig, ruby, router, realtime, widgets, links, scope, env.collation, env.logger)

        gomokuHost = SessionGomokuHost(context, ruby, realtime = { realtime.state }, logger = env.logger)
        gomoku = GomokuStore(scope, gomokuHost)
        // 순위표·관전의 **주 스위치**. 기본이 꺼짐이라 이 한 줄이 없으면 `gomoku_ranking`·`gomoku_watch` 가 한 번도 안 나간다 — 화면이 죽는데
        // 빨간 시험이 없다(Swift 머리말). "기본값이니 지워도 되겠지"로 지우지 마라(PhoneAppModelTest 가 요청 건수로 잰다).
        gomoku.spectatorFeaturesEnabled = true
        // 판 8 — 오목 AI 난이도를 이 기기에 기억한다(맥 · 폰과 같은 열쇠 gomoku.aiDifficulty, 처음은 보통).
        gomoku.aiDifficultyPrefs = env.prefs
        chess = ChessStore(scope, gomokuHost)
        // 체스 순위·관전의 주 스위치(오목 한 줄과 짝).
        chess.spectatorFeaturesEnabled = true
        tetris = TetrisDuelStore(PhoneTetrisHost(context, ruby), scope, clock = { env.clock.now() }, collation = env.collation, logger = env.logger)
        // 한 판 한 기기(0.3.69 — 코어 머리말 ⑩ · Swift MobileAppModel 75c31cd2): '이 기기가 연 판' 기록을 둘 곳. 빠지면 기록이 프로세스 안에만
        // 살아, 판 중에 앱을 다시 켠 폰이 옛 서버(my_device 없음)에서 자기 판을 못 알아본다.
        tetris.defaults = env.prefs
        // 테트리스 순위 · 관전의 주 스위치(순위와 관전은 **따로** — 코어 규약).
        tetris.rankingEnabled = true
        tetris.spectatorFeaturesEnabled = true
        // 아잉 큐브 — 호스트는 오목과 같은 하나(같은 루비 칸 · 같은 깃발 문). 맥 `wireRummy` 의 저장소 둘과 순위 주 스위치: 이 줄들이 없으면 앱을 다시 켠 폰이 쥐던 판의
        // 하트비트를 잃어(90초 끊김 기권) 받침대 자리도 처음으로 돌아가고, 순위 요청은 한 번도 안 나간다.
        rummy = RummyStore(scope, gomokuHost)
        rummy.rackDefaults = env.prefs
        rummy.engagedDefaults = env.prefs
        rummy.rankingEnabled = true
        // 아잉 뒤집기 — 호스트는 위 넷과 같은 하나(루비 미러 한 칸 · 같은 판돈 깃발 문). 떼어 내기 깃발이 꺼지면 만들지 않는다.
        reversi = if (env.appConfig.reversiEnabled) ReversiStore(scope, gomokuHost) else null
        reversi?.let { store ->
            // 순위·관전의 **주 스위치 둘**(코어 기본 false — 따로 두는 것이 코어 규약이다). 이 두 줄이 없으면 `reversi_ranking`·`reversi_watch` 가 한 번도 안 나간다 —
            // "기본값이니 지워도 되겠지"로 지우지 마라(PhoneReversiWiringTest 가 요청 건수로 잰다).
            store.rankingEnabled = true
            store.spectatorFeaturesEnabled = true
            // 실시간 'reversi' 초인종을 받을 자리. 빠지면 받은 신청이 다음 허브 진입(30초 스로틀)까지 안 서고, 조인 따라잡기도 안 돈다.
            realtime.reversi = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.handleSignal()
                override fun realtimeDidJoin() = store.realtimeDidJoin()
            }
        }
        realtime.gomoku = object : RealtimeSignalReceiver {
            override fun handleSignal() = gomoku.handleSignal()
            override fun realtimeDidJoin() = gomoku.realtimeDidJoin()
        }
        // 〔판 22 · 23〕 실시간 'chess' 초인종 — [chessListens] 일 때만 넘긴다. 이 줄이 없으면 내 차례에 상대가 기권한 것과 끝난 화면에 온 [다시 신청]을
        // 모른다. 화면 밖의 받은 신청은 지금처럼 푸시와 로비가 알린다.
        realtime.chess = object : RealtimeSignalReceiver {
            override fun handleSignal() { if (chessListens) chess.handleSignal() }
            override fun realtimeDidJoin() { if (chessListens) chess.realtimeDidJoin() }
        }
        // 실시간 'tetris' 초인종을 받을 자리(오목 바로 옆 · 같은 꼴). 이 줄이 없으면 러너의 테트리스 가지가 아무 일도 안 한다 — 방해 줄이
        // 자기 보고 왕복(1초)까지 늦고, 조인 따라잡기도 안 돈다.
        realtime.tetris = object : RealtimeSignalReceiver {
            override fun handleSignal() = tetris.handleSignal()
            override fun realtimeDidJoin() = tetris.realtimeDidJoin()
        }
        // 실시간 'rummy' 초인종을 받을 자리. 이 줄이 없으면 방 참가·시작·차례가 안전망 폴링까지 늦고 화면 밖에서는 초대 배지가 안 선다.
        realtime.rummy = object : RealtimeSignalReceiver {
            override fun handleSignal() = rummy.handleSignal()
            override fun realtimeDidJoin() = rummy.realtimeDidJoin()
        }
        // 1:1 길건너(판 8) — 호스트는 위 다섯과 같은 하나(루비 미러 한 칸 · 같은 판돈 깃발 문). 떼어 내기 깃발이 꺼지면 만들지 않는다.
        crossyDuel = if (env.appConfig.crossyDuelEnabled) {
            CrossyDuelStore(gomokuHost, scope, clock = { env.clock.now() }, collation = env.collation, logger = env.logger)
        } else {
            null
        }
        crossyDuel?.let { store ->
            // 한 판 한 기기: '이 기기가 연 판' 장부를 둘 곳(빠지면 판 중에 앱을 다시 켠 폰이 옛 서버에서 자기 판을 못 알아본다).
            store.deviceLedger.defaults = env.prefs
            // 순위 주 스위치(코어 기본 false). 이 줄이 없으면 `crossy_duel_ranking` 이 한 번도 안 나간다.
            store.rankingEnabled = true
            // 판 표시 프레임(상대 반투명 그림자). 킬스위치(`check.realtimeEnabled`)는 처음 필요할 때 한 번만 읽는다 — 실행 중에 뒤집히지 않게.
            val makeSocket = env.frameSocketFactory
            store.makeFrameChannel = {
                if (makeSocket == null || !RealtimeFeature.isEnabled(env.prefs.getBoolean(RealtimeFeature.defaultsKey), emptyMap())) null
                else makeSocket()?.let(::SocketCrossyDuelFrameChannel)
            }
            // 실시간 'crossy_duel' 초인종을 받을 자리. 빠지면 받은 신청이 다음 허브 진입(30초 스로틀)까지 안 서고 판 시작을 늦게 안다.
            realtime.crossyDuel = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.handleSignal()
                override fun realtimeDidJoin() = store.realtimeDidJoin()
            }
        }
        // 아잉 언덕 드라이브 1:1(2026-12-06) — 호스트는 위와 같은 하나(루비 미러 · 판돈 깃발 · 그룹 문). 떼어 내기 깃발이 꺼지면 만들지 않는다.
        hillDuel = if (env.appConfig.hillDuelEnabled) {
            com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore(gomokuHost, scope, clock = { env.clock.now() }, logger = env.logger)
        } else {
            null
        }
        hillDuel?.let { store ->
            // 문(규칙 5)을 잴 이 앱 build — 판 머리글(`x-aing-client`)을 거꾸로 읽지 않고 앱 신원에서 바로 준다. 머리글을 안 다는 조립(기기 스텁 등)에서
            // 머리글 읽기는 null → 문이 늘 닫혀 입구가 영영 안 선다(12-07 에뮬레이터 증거 실행에서 잡힘).
            store.appBuild = { env.appInfo.identity.build }
            // 판 방송(상대 유령). 킬스위치(`check.realtimeEnabled`)는 처음 필요할 때 한 번만 읽는다(길건너와 같다).
            val makeSocket = env.frameSocketFactory
            store.makeFrameChannel = {
                if (makeSocket == null || !RealtimeFeature.isEnabled(env.prefs.getBoolean(RealtimeFeature.defaultsKey), emptyMap())) null
                else makeSocket()?.let { com.yehsung.aingcheck.core.stores.hillduel.SocketHillDuelFrameChannel(it) }
            }
            // 실시간 'hill_duel' 초인종. 빠지면 받은 신청 · 판 시작 · 정산을 다음 허브 진입까지 늦게 안다.
            realtime.hillDuel = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.handleSignal()
                override fun realtimeDidJoin() = store.realtimeDidJoin()
            }
        }
        // 아잉 박치기 축구 1:1(12-08) — 호스트는 위와 같은 하나(루비 미러 · 같은 세션). 떼어 내기 깃발이 꺼지면 만들지 않는다. 내는 앱에는 싣지 않는다(shipsBumpSoccer).
        if (shipsBumpSoccer() && env.appConfig.bumpSoccerDuelEnabled) {
            val store = com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelStore(gomokuHost, scope, clock = { env.clock.now() }, logger = env.logger)
            context.bumpSoccer = store
            // 문(`bump_soccer_android_min_build`)을 잴 이 앱 build — 판 머리글을 거꾸로 읽지 않고 앱 신원에서 바로 준다(머리글을 안 다는 조립에서도 문이 열리게).
            store.appBuild = { env.appInfo.build }
            // 입력 채널(되감기 장 · 핑). 킬스위치(`check.realtimeEnabled`)는 처음 필요할 때 한 번만 읽는다(길건너와 같다). 빠지면 판이 영영 못 선다(30초 no_show).
            val makeSocket = env.frameSocketFactory
            store.makeChannel = {
                if (makeSocket == null || !RealtimeFeature.isEnabled(env.prefs.getBoolean(RealtimeFeature.defaultsKey), emptyMap())) null
                else makeSocket()?.let { com.yehsung.aingcheck.core.stores.lockstep.SocketLockstepChannel(it, BumpSoccerLockstep.game) }
            }
            // 실시간 'bump_soccer' 초인종. 빠지면 받은 신청 · 판 시작 · 정산을 다음 허브 진입까지 늦게 안다.
            realtime.bumpSoccer = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.handleSignal()
                override fun realtimeDidJoin() = store.realtimeDidJoin()
            }
        }
        // 아잉 탱크 1:1(12-18) — 축구 1:1 과 같은 조립(같은 호스트 · 문 `tank_duel_android_min_build` · 입력 채널 v2 · 초인종 'tank_duel').
        tankDuel = if (env.appConfig.tankDuelEnabled) {
            com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore(gomokuHost, scope, clock = { env.clock.now() }, logger = env.logger)
        } else {
            null
        }
        tankDuel?.let { store ->
            store.appBuild = { env.appInfo.build }
            val makeSocket = env.frameSocketFactory
            store.makeChannel = {
                if (makeSocket == null || !RealtimeFeature.isEnabled(env.prefs.getBoolean(RealtimeFeature.defaultsKey), emptyMap())) null
                else makeSocket()?.let { com.yehsung.aingcheck.core.stores.lockstep.SocketLockstepChannel(it, TankDuelLockstep.game) }
            }
            realtime.tankDuel = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.handleSignal()
                override fun realtimeDidJoin() = store.realtimeDidJoin()
            }
        }
        // 1:1 알까기(판 8) — 서버 스냅숏이 권위인 스토어(호스트는 같은 하나 — 루비 미러 · 판돈 깃발 문).
        alkkagi = if (env.appConfig.alkkagiEnabled) {
            com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore(scope, clock = { env.clock.now() }, collation = env.collation, logger = env.logger)
        } else {
            null
        }
        alkkagi?.let { store ->
            store.attach(gomokuHost)
            // 순위 · 관전 주 스위치(코어 기본 false — 이 줄이 없으면 `alkkagi_ranking` · `alkkagi_watch_live` 가 한 번도 안 나간다).
            store.rankingEnabled = true
            store.spectatorFeaturesEnabled = true
            realtime.alkkagi = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.handleSignal()
                override fun realtimeDidJoin() = store.realtimeDidJoin()
            }
        }
        // 아잉 마작(판 8) — 4인 판 스토어(호스트는 같은 하나 — 루비 미러 · 판돈 깃발 문). 연습판 봇은 메인 밖(기본 Dispatchers.Default)에서 생각한다.
        mahjong = if (env.appConfig.mahjongEnabled) {
            com.yehsung.aingcheck.core.stores.mahjong.MahjongStore(gomokuHost, scope, clock = { env.clock.now() })
        } else {
            null
        }
        mahjong?.let { store ->
            store.deviceLedger.defaults = env.prefs
            store.aidsDefaults = env.prefs
            // 폰 기본(두 번 눌러 버리기 켜짐)을 처음 한 번 심는다(iOS GamesMahjongPhoneAids.seedIfNeeded).
            com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongPhoneAids.seedIfNeeded(store, env.prefs)
            // 순위 주 스위치(코어 기본 false — 이 줄이 없으면 `mahjong_ranking` 이 한 번도 안 나간다).
            store.rankingEnabled = true
            store.timersEnabled = env.runsTimers
            realtime.mahjong = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.requestSync()
                override fun realtimeDidJoin() = store.requestSync()
            }
        }
        // 아잉 줄다리기 — 호스트는 위와 같은 하나(루비 미러 · 판돈 깃발 문). 판은 서버 권위 · 프레임(상대 막대)은 표시용.
        tug = if (env.appConfig.tugEnabled) {
            com.yehsung.aingcheck.core.stores.tug.TugStore(gomokuHost, scope, clock = { env.clock.now() })
        } else {
            null
        }
        tug?.let { store ->
            // 판 표시 프레임(상대 누른 기록). 킬스위치(`check.realtimeEnabled`)는 처음 필요할 때 한 번만 읽는다(길건너와 같은 꼴).
            val makeSocket = env.frameSocketFactory
            store.makeFrameChannel = {
                if (makeSocket == null || !RealtimeFeature.isEnabled(env.prefs.getBoolean(RealtimeFeature.defaultsKey), emptyMap())) null
                else makeSocket()?.let { com.yehsung.aingcheck.core.stores.tug.SocketTugFrameChannel(it) }
            }
            // 실시간 'tug' 초인종을 받을 자리. 빠지면 받은 신청이 다음 허브 진입(30초 스로틀)까지 안 서고 판 시작을 늦게 안다.
            realtime.tug = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.handleSignal()
                override fun realtimeDidJoin() = store.realtimeDidJoin()
            }
        }
        // 아잉 윷놀이 — 호스트는 위와 같은 하나. 판은 서버 권위(15초 결정 · 넘기면 서버가 대신 둔다) · 연습판만 이 기기 엔진. 판돈이 없어 판돈 깃발과 상관없다.
        yut = if (env.appConfig.yutEnabled) {
            com.yehsung.aingcheck.core.stores.yut.YutStore(gomokuHost, scope, clock = { env.clock.now() })
        } else {
            null
        }
        yut?.let { store ->
            // 실시간 'yut' 초인종을 받을 자리. 빠지면 받은 초대가 다음 허브 진입(20초 스로틀)까지 안 서고 넘어간 차례를 폴링으로만 안다.
            realtime.yut = object : RealtimeSignalReceiver {
                override fun handleSignal() = store.handleSignal()
                override fun realtimeDidJoin() = store.realtimeDidJoin()
            }
        }
        characters = AppUserCharacterStore(context, scope, env.knownCharacterIDs)
        context.gomoku = gomoku
        context.chess = chess
        context.tetris = tetris
        context.rummy = rummy
        context.reversi = reversi
        context.crossyDuel = crossyDuel
        context.hillDuel = hillDuel
        context.tankDuel = tankDuel
        context.alkkagi = alkkagi
        context.tug = tug
        context.yut = yut
        // 1:1 대기방(판 9 · 아이폰 1.0.19 — 맥 0.3.83 과 같은 코어 스토어 · 서버 duel-rooms). 방에서 선 판은 이 기기가 연 판이다 —
        // 방장(숨이 '시작됨')과 참가자(참가 ok) 모두 그 게임 스토어가 받아(adoptRoomMatch) 원래 길로 판 화면을 연다. 문(서버 duel__capable 의
        // android 갈래)이 닫혀 있으면 로비에 절이 없다.
        val rooms = com.yehsung.aingcheck.core.stores.rooms.DuelRoomStore(
            scope, com.yehsung.aingcheck.core.stores.rooms.DuelRoomLiveService(context), clockMs = { env.clock.now().timeIntervalSince1970 * 1000 },
        )
        rooms.rubyBalanceSource = { ruby.rubyBalance }
        val adoptRoomMatch: (com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame, String) -> Unit = { game, matchID ->
            scope.launch {
                when (game) {
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.gomoku -> gomoku.adoptRoomMatch(matchID)
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.chess -> chess.adoptRoomMatch(matchID)
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.tetris -> tetris.adoptRoomMatch(matchID)
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.reversi -> reversi?.adoptRoomMatch(matchID)
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.crossyDuel -> crossyDuel?.adoptRoomMatch(matchID)
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.alkkagi -> alkkagi?.adoptRoomMatch(matchID)
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.hillDuel -> hillDuel?.adoptRoomMatch(matchID)
                    // 박치기 축구 1:1(12-08 — 아이폰 MobileAppModel `case .bumpSoccer`). 떼어 내기 깃발이 꺼진 조립은 스토어가 없다(null — 받을 판 없음).
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.bumpSoccer -> bumpSoccer?.adoptRoomMatch(matchID)
                    // 아잉 탱크 1:1(12-18 — 아이폰 MobileAppModel `case .tankDuel`).
                    com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.tankDuel -> tankDuel?.adoptRoomMatch(matchID)
                }
            }
        }
        rooms.onRoomStarted = adoptRoomMatch
        rooms.onJoined = adoptRoomMatch
        realtime.duelRooms = { rooms.handleGameSignal() }
        context.duelRooms = rooms
        context.mahjong = mahjong
        context.characters = characters

        push = PhonePushCoordinator(context, isDemo = env.isDemo)
        groups = GroupsStore(context, scope)
        links.groups = groups
        // 〔WP-12〕 대화방 — 사진 줄이기는 1:1 메시지와 같은 것 · 탭 배지 합은 링크(PhoneStoreLinks.badges) 한 곳.
        teamChat = TeamChatStore(context, groups, scope).also { it.photoEncoder = env.photoEncoder }
        links.teamChat = teamChat
        // 〔판 10 · WP-17〕 공지 카드(app_notice_feed(p_platform:'android') — 지금 탭 맨 위)는 폰 조립만 켠다.
        now = NowStore(
            context, scope, env.todoStorage, runsPeriodicRefresh = env.runsTimers, noticePlatform = NoticePlatform.android,
            weeklyGoalPreview = env.weeklyGoalPreview, lastSeenStorage = env.nowLastSeen,
        )
        // 집중 모드 보내기 게이트(판 7 · 대표 요청 5·6)는 폰만 켠다 — 같은 스토어를 쓰는 Windows 는 v1 동결로 꺼 둔다(MessagesStore.focusSendGate).
        // "기본값이 꺼짐이니 빼도 되겠지"로 지우지 마라 — 이 줄이 없으면 폰에서 상대 '집중' 표시 · 보내기 잠금 · 내 집중 안내가 모두 사라진다.
        // 채팅 서식(판 7 — 제목·굵게·링크)도 폰만 켠다(MessagesStore.chatMarkdown). 이 인자가 빠지면 폰 말풍선이 기호째 보이고 링크가 안 열린다.
        // 〔판 13 · A05〕 1:1 대화마다 알림 끄기(대화 머리 종)도 폰만 켠다(MessagesStore.perPeerMuteGate). 빠지면 종이 서지 않는다.
        // 〔판 13 · 반응〕 1:1 이모지 반응도 폰만 켠다(MessagesStore.chatReactionsGate). 빠지면 칩 · [반응 달기]가 서지 않는다.
        messages = MessagesStore(
            context, scope, env.collation, megaphoneHost = PhoneMegaphoneHost(context, ruby), focusSendGate = true, chatMarkdown = true, perPeerMuteGate = true,
            chatReactionsGate = true,
        )
        // 메시지 사진(판 9): 줄이기가 있는 조립(Android)만 [사진] 버튼이 선다.
        messages.photoEncoder = env.photoEncoder
        megaphoneBanner = MegaphoneBannerStore(PhoneMegaphoneHost(context, ruby), scope, env.prefs, clock = { env.clock.now() })
        messageBanner = MessageBannerStore(scope, clock = { env.clock.now() })
        rankings = RankingsStore(context, scope, env.collation)
        // 〔판 10 · WP-10 검토〕 대결 순위 8종의 [전체] 켜기 안내 — 전체 순위 문이 열렸고 내 대결 '전체 순위 공개'가 꺼졌다고 알면 순위 적재가 묻지 않는다
        // (서버는 빈 배열뿐, §13-6 H). 순위 스위치는 순위 탭 스토어의 한 벌(게임 탭 범위 칸 · 나 탭 설정과 같은 값). 문이 닫히면(legacy) 늘 false — 판 9 그대로.
        val duelRankOff = { context.serverGate.globalRankOpen && rankings.switches.knowsGlobalOff(RankBoardKind.duel) }
        listOfNotNull(gomoku.duelGroup, chess.duelGroup, tetris.duelGroup, rummy.duelGroup, reversi?.duelGroup, crossyDuel?.duelGroup, alkkagi?.duelGroup, mahjong?.duelGroup, hillDuel?.duelGroup)
            .forEach { it.globalRankOffKnown = duelRankOff }
        gamesContext = PhoneGamesContext(context, PhoneGomokuLink(gomoku), PhoneChessLink(chess))
        // 〔판 15 · 게임 끄고 켜기 — 상시 규칙 #r_YBPkONiO6CrC〕 서버가 꺼 둔 게임(앱에 하나 · 계정과 무관 — anon 읽기). 저장값으로 먼저 그리고
        //   뒤에서 읽는다(기다리지 않음). 게임 탭 칸 · 받은 신청 배지 · 링크가 이 값을 읽는다. 다시 읽기: 앱 켤 때(아래) · 앞으로 올 때 · 게임 탭 열 때 ·
        //   서버가 `game_off` 로 거절할 때(곧바로).
        gameSwitches = com.yehsung.aingcheck.core.stores.games.GameSwitchStore(scope, env.prefs, fetch = { env.service.fetchGameSwitches() })
        gamesContext.gameSwitches = gameSwitches
        games = GamesStore(gamesContext)
        // 〔판 14 · GGL v2〕 게임 스토어 · 대기방이 한 문으로 서버 `game_blocked` 거절 글에 그룹 이름을 붙이고 그룹 목록을 다시 읽는다.
        //   빠지면 거절 한 줄에 그룹 이름이 없다(이름 없는 한 줄 "같은 그룹 사람끼리는 할 수 없는 게임이에요"는 남는다). 입구를 미리 잠그지 않는다.
        val blockHook = object : com.yehsung.aingcheck.core.stores.games.GameBlockHook {
            override fun reason(key: String): String? =
                groups.gameBlocks.blockingGroupNames(key).takeIf { it.isNotEmpty() }?.let { com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.pairReason(it) }
            override fun serverRefused() = gamesContext.refreshGameBlocks(force = true)
            // 〔판 15〕 서버가 `game_off` 로 거절했다 — 스위치를 곧바로 다시 읽는다(받으면 그 칸이 숨는다).
            override fun switchedOff() = gameSwitches.refresh(force = true)
        }
        gomoku.gameBlockHook = blockHook
        chess.gameBlockHook = blockHook
        tetris.gameBlockHook = blockHook
        rummy.gameBlockHook = blockHook
        reversi?.gameBlockHook = blockHook
        crossyDuel?.gameBlockHook = blockHook
        alkkagi?.gameBlockHook = blockHook
        mahjong?.gameBlockHook = blockHook
        // 〔판 14〕 아잉 줄다리기 · 아잉 윷놀이도 같은 문(연습판 막기 · 거절의 그룹 이름).
        tug?.gameBlockHook = blockHook
        yut?.gameBlockHook = blockHook
        // 〔판 14 · 대표 #d_kYCWMB54nmSW〕 1:1 언덕 드라이브도 같은 문(거절의 그룹 이름 · 받은 신청 수락 막기).
        hillDuel?.gameBlockHook = blockHook
        // 〔판 14 · 대표 #d_ln8ChyZNC6hy〕 1:1 박치기 축구도 같은 문(거절의 그룹 이름 · 받은 신청 수락 막기). 대기방은 아래 한 줄이 같은 키로 덮는다.
        bumpSoccer?.gameBlockHook = blockHook
        // 아잉 탱크 1:1 도 같은 문(그룹 잠금 키 'tank' — 같은 그룹 사람끼리 막힘).
        tankDuel?.gameBlockHook = blockHook
        context.duelRooms?.gameBlockHook = blockHook
        // 폰 미니게임 일시정지의 주 스위치(iOS 폰 1.0.16 de5c153b). 기본이 꺼짐(Windows 창)이라 이 줄이 없으면 앱을 내리는 순간 판이 끝나고 [이어하기] 가 올 판이 없다 —
        // "기본값이니 지워도 되겠지"로 지우지 마라(PhoneAppModelTest 가 잰다).
        games.miniGames.phonePauseRules = true
        // 〔판 15〕 혼자 판 시작 · 탱크 토큰이 `game_off` 로 거절되면 스위치를 곧바로 다시 읽는다. 앱을 켤 때 한 번 읽는다.
        games.miniGames.onSwitchedOff = { gameSwitches.refresh(force = true) }
        gameSwitches.refresh()
        // 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 폰 허브가 여는 미니게임 = 증거 깃발 − 내린 게임(언덕 드라이브). 칸 · 오늘 순위 받기 ·
        // openScreen · 링크(routeStep) · MiniGameRoute 가 이 목록 하나를 본다. 다시 열 때는 GamesTakedown 에서 빼면 된다(이 줄은 그대로).
        games.miniGames.visibleKinds = com.yehsung.aingcheck.core.stores.minigame.MiniGameExposure.phoneVisible
        me = MeStore(context, scope, env.drawableCharacters)
        me.photoEncoder = env.photoEncoder
        // 〔판 14 · A48〕 설정 '내 주간 목표' 줄은 지금 탭 고리와 같은 한 벌을 쓴다(저장하면 고리 · 위젯이 함께 바뀐다).
        me.weeklyGoal = now.weeklyGoal
        work = PhoneWorkController(now, ruby, weeklyWorkDidChange = { me.weeklyWorkDidChange() }, reloadWidgets = env.reloadWidgetTimelines)
        widgetSink = NowWidgetSnapshotSink(
            now = now,
            writer = widgets,
            equippedCharacterID = { if (me.equippedLoaded) me.equippedCharacterID else null },
            characterFor = { userID -> characters.directory.characterID(userID) },
        )

        links.push = push
        links.now = now
        // 〔판 14 · B49〕 제보 진단 줄(알림 권한 · 알림 기기 · 초인종) — 보낼 때 그 순간 값을 읽는다.
        me.feedbackDiagnostics = {
            PhoneFeedbackDiagnostics.lines(
                authorization = push.authorization,
                device = session.deviceRegistrationStatus,
                tokenFetchFailed = push.lastRegistrationError != null,
                realtime = realtime.state,
                transportAvailable = realtime.transport != null,
            )
        }
        links.messages = messages
        // 〔WP-12 검토〕 대화방에서 막은 사람도 1:1 · 사람 찾기 · 게임 상대 줄에서 같은 순간 걷는다(차단은 앱 전체 일 — 1:1 시트 차단과 같은 결과).
        teamChat.onBlocked = { userID -> messages.noteBlockedFromTeamChat(userID) }
        // 〔판 13 · 멘션 — 계약 §5〕 '@' 고르기 목록에서 내가 차단한 사람을 뺀다(차단 목록 + 방금 차단해 걷은 사람). 목록을 아직 안 받았으면 받는다.
        teamChat.blockedPeerIDs = { messages.blockedPeople.map { it.userID }.toSet() + messages.hiddenBlockedPeerIDs }
        teamChat.loadBlockedPeers = { messages.loadBlocks() }
        links.rankings = rankings
        links.games = games
        links.me = me
        links.work = work
        links.widgetSink = widgetSink
        links.megaphoneBanner = megaphoneBanner
        // 확성기 배너 배선(Swift cec08cb1 · 8b40bd44): 메시지함 필터(visibleHistory · 요약 v2) · 미룸 · 실시간 'megaphone' · 보낸 뒤 내 배너.
        // 메시지 스토어에 이 한 줄이 없으면 확성기 줄이 메시지로 남고 요약은 옛 함수다(배너와 메시지함에 두 번 보인다).
        messages.megaphoneBanner = megaphoneBanner
        megaphoneBanner.isBannerDeferred = { isMegaphoneBannerDeferred }
        // 〔판 15 · 배너 ··· §3-4 · §5-1 4〕 차단이 성공하면 그 사람의 남은 배너를 줄에서 뺀다 · 차단한 사람의 확성기는 푸시로도 띄우지 않는다.
        messages.onPeerBlocked = { peer -> megaphoneBanner.dropSender(peer) }
        megaphoneBanner.isSenderBlocked = { peer -> messages.hiddenBlockedPeerIDs.any { it.equals(peer, ignoreCase = true) } }
        // 〔판 14 · B10〕 새 글 배너: 화면 바쁨은 확성기와 같은 판정 · 확성기가 떠 있으면 기다림 · 닫히면 기다리던 확성기를 깨움 · 누르면 그 대화.
        links.messageBanner = messageBanner
        messageBanner.isScreenBusy = { isInAppBannerScreenBusy }
        messageBanner.isBlocked = { megaphoneBanner.current != null }
        messageBanner.isViewing = { banner ->
            banner.peerID?.let { peer -> router.visibleConversationPeerID?.equals(peer, ignoreCase = true) } == true ||
                banner.teamID?.let { team -> teamChat.openTeamID?.equals(team, ignoreCase = true) } == true
        }
        messageBanner.onCleared = { syncMegaphoneBannerDeferral() }
        messageBanner.onOpen = { content -> openRoute(content.target) }
        // 필터가 켜지거나 꺼지면 메시지함이 요약 함수 짝을 다시 맞춘다 — refresh 가 실시간·푸시 어느 길로 왔든(Swift f3360b47).
        megaphoneBanner.onCapabilityChange = { messages.megaphoneFilterDidSettle() }
        realtime.megaphone = {
            scope.launch { megaphoneBanner.refresh() }
            // 지난 확성기(판 9 · 아이폰 1.0.19): 같은 'megaphone' 신호로 **열린 페이지만** 다시 읽는다(배너 스토어와 따로 · 자동 호출 없음).
            if (messages.megaphoneFeed.isOpen) messages.megaphoneFeed.refresh()
        }
        messages.megaphone.onSent = { body, megaphoneID ->
            megaphoneBanner.presentOwn(body, me.displayName.orEmpty(), me.avatarURL, megaphoneID)
        }
        // 딥링크 대상 해석 한 문 — 푸시 조정자(알림 탭 · [수락] 뒤 열기)가 라우터를 바로 부르지 않고 이 규칙을 지난다(W2-f 검증 7차 지적).
        links.routeResolver = { target -> openRoute(target) }
        now.phoneWork = work
        now.widgetSink = widgetSink
        now.focusShownSource = { messages.showsFocusModeSwitch }
        // 방금 차단한 사람의 상태메시지가 옛 사람 목록으로 명단에 남지 않게(Swift `NowStore.teamRoster` 의 links.messages).
        now.hiddenPeerIDs = { messages.hiddenBlockedPeerIDs }
        // 지금 탭 칩의 연속 근무일은 나 탭 미션 조회의 값이다(Swift `NowStore.myStreakDays` 의 links.me) — 칩 때문에 조회를 늘리지 않는다.
        now.streakDaysSource = { me.streakDays }
        messages.nowStore = now
        // 지금 탭 60초 틱에 내 집중 다시 묻기를 잇는다(켜짐으로 알고 메시지 화면(목록 · 대화)이 떠 있을 때만 — 조건은 메시지 스토어가 판정한다).
        now.onPeriodicTick = { messages.refreshMyFocusModeIfFocused() }
        // 지금 탭 근무 중 줄의 '집중' 칩은 메시지 스토어의 집합을 그대로 읽는다(출처 한 곳 · 차단 거르기도 거기서 — 대표 답 #d_6A32rmcoJZZd).
        now.focusedPeerIDsSource = { messages.focusedPeerIDs }
        // 지금 탭 명부가 새로 서면 서버 거절로 세운 '집중 중' 문구를 상태로 넘긴다(집중 판정은 이 명부가 이긴다 — MessagesStore.settleFocusNotices).
        now.onDirectoryApplied = { messages.settleFocusNotices() }
        messages.router = router
        // 차단은 메시지·찌르기·게임을 **함께** 막는 관계다 — 차단한 사람이 큐브 로비·공개 방·받은 초대에 남지 않게(맥 WorkTimerStore `rummy.setHiddenPeers`). 스토어는 UUID 로 받는다.
        // 아잉 뒤집기도 같은 관계다(맥 WorkTimerStore `reversi.hiddenPeerIDs = blockHiddenPeerIDs`) — 차단한 사람이 로비·받은 신청·탭 배지에 남지 않게. 코어는 소문자 uuid.
        messages.onHiddenBlockedPeersChange = { ids ->
            rummy.setHiddenPeers(ids.mapNotNull { SwiftUUID.parse(it) }.toSet())
            reversi?.let { store ->
                val hidden = ids.map { it.lowercase() }.toSet()
                if (store.hiddenPeerIDs != hidden) store.hiddenPeerIDs = hidden
            }
            crossyDuel?.let { store ->
                val hidden = ids.map { it.lowercase() }.toSet()
                if (store.hiddenPeerIDs != hidden) store.hiddenPeerIDs = hidden
            }
            bumpSoccer?.let { store ->
                val hidden = ids.map { it.lowercase() }.toSet()
                if (store.hiddenPeerIDs != hidden) store.hiddenPeerIDs = hidden
            }
            tankDuel?.let { store ->
                val hidden = ids.map { it.lowercase() }.toSet()
                if (store.hiddenPeerIDs != hidden) store.hiddenPeerIDs = hidden
            }
            alkkagi?.let { store ->
                val hidden = ids.map { it.lowercase() }.toSet()
                if (store.hiddenPeerIDs != hidden) store.hiddenPeerIDs = hidden
            }
            hillDuel?.let { store ->
                val hidden = ids.map { it.lowercase() }.toSet()
                if (store.hiddenPeerIDs != hidden) store.hiddenPeerIDs = hidden
            }
            mahjong?.let { store ->
                val hidden = ids.mapNotNull { com.yehsung.aingcheck.core.wire.SwiftUUID.parse(it) }.toSet()
                if (store.hiddenPeerIDs != hidden) store.setHiddenPeers(hidden)
            }
            tug?.let { store ->
                val hidden = ids.map { it.lowercase() }.toSet()
                if (store.hiddenPeerIDs != hidden) store.hiddenPeerIDs = hidden
            }
            yut?.let { store ->
                val hidden = ids.map { it.lowercase() }.toSet()
                if (store.hiddenPeerIDs != hidden) store.hiddenPeerIDs = hidden
            }
        }
        // 메시지 탭이 실시간 신호를 받는 자리(Swift 는 MessagesStore.init 이 등록했다 — Kotlin 은 조립이 잇는다). `.drain` 은 take_pokes 가 아니라
        // 이 조회다(C§4 #15).
        realtime.onMessageActivity { messages.realtimeMessageActivity() }
        realtime.onMessageRead { messages.realtimeMessageRead() }
        // 표가 바뀌면 위젯 근무 중 얼굴도 다시 쓴다(지금 탭이 위젯의 유일한 작성자 — 같은 값이면 쓰기 창구가 건너뛴다).
        characters.onDirectoryChange = { widgetSink.writeAfterDirectoryChange() }
        // 일일 미션(v0.3.64) — 1:1 판이 끝난 것을 처음 보는 자리. 게임 이름은 서버 `daily_mission_defs()` 의 game 값이다(1:1 테트리스는 `tetris_duel`).
        gomoku.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_GOMOKU) }
        chess.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_CHESS) }
        tetris.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_TETRIS_DUEL) }
        rummy.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_RUMMY) }
        // 아잉 뒤집기 — 서버 `daily_reversi` 의 game 값. 코어는 **1:1 판에서만** 부른다(AI 연습은 미션을 채우지 않는다 — 서버가 안 센다).
        reversi?.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_REVERSI) }
        // 1:1 길건너 — 서버 `daily_mission_defs()` 의 game 값 `crossy_duel`(iOS 1.0.18 MobileAppModel 과 같다).
        crossyDuel?.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_CROSSY_DUEL) }
        alkkagi?.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_ALKKAGI) }
        // 아잉 마작 — 서버 `daily_mahjong` 의 game 값. 코어는 루비 판이 끝났을 때만 부른다(연습판 · 무효 판 제외).
        mahjong?.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_MAHJONG) }
        // 아잉 줄다리기 — 서버 `daily_tug` 의 game 값. 코어는 사람 판이 끝났을 때만 부른다(연습판은 서버가 안 센다).
        tug?.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_TUG) }
        // 아잉 윷놀이 — 서버 `daily_yut` 의 game 값. 코어는 사람 판이 끝났을 때만 부른다(연습판 · 무효 판은 서버가 안 센다).
        yut?.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_YUT) }
        // 아잉 탱크 1:1(12-18 — 아이폰 `onMatchFinished("tank_duel")` 과 같은 값).
        tankDuel?.onMatchFinished = { me.refreshAchievementsAfterGameResult(GAME_TANK_DUEL) }

        session.onSignedIn = { sessionDidSignIn() }
        session.onSignedOut = { sessionDidSignOut() }
        // 〔판 10〕 서버가 이 판을 막았다(로그아웃 아님 — 금고 · 푸시 토큰 · 스토어 값은 그대로). 실시간을 내려놓고 폴링을 멈춘다. 풀리면 onSignedIn 이 다시 깨운다.
        session.onUpdateBlocked = { sessionDidBlockForUpdate() }
        // 〔판 10〕 운영자 방송 'app_config'(켜는 날 · 되돌리는 날) → client_release + app_bootstrap 다시 묻기(본문은 믿지 않는다 — 계약 §5-1).
        // 〔WP-03〕 재확인이 끝나면 소속도 다시 읽는다 — 모드가 바뀌면 길(team_mine 만 / legacy 옛 길)이 바뀐다(WBS §1-1).
        realtime.appConfig = {
            val recheck = session.recheckServerGate(ServerGateRecheckReason.appConfig)
            scope.launch {
                recheck?.join()
                groups.serverGateDidChange()
                now.appNotice?.serverConfigDidChange() // 〔WP-17〕 켜는 날 · 되돌리는 날 공지도 다시 읽는다(스로틀 없음)
            }
        }
        // 〔WP-03〕 실시간 'team'(들어옴 · 나감 · 내보냄 · 역할 · 요청 · 승인 · 해산 · 설정) → team_mine 다시 읽기(본문은 버린다 — 계약 §5-1).
        // 〔판 14 · B43〕 'team' 본문(내보냄 · 해산 · 나감 — 같은 프레임의 초인종보다 먼저)을 그룹 스토어에 적는다. 다시 읽기는 아래 초인종이 그대로 시킨다.
        realtime.transport?.onTeamChange = { signal -> groups.noteTeamChange(signal) }
        realtime.team = {
            groups.handleTeamSignal()
            // 〔판 13 · 멘션 · 계약 §5〕 그룹원이 바뀌었을 수 있다 — '@' 고르기 명단을 다음에 다시 받는다.
            teamChat.teamMembersMayHaveChanged()
        }
        // 〔WP-12〕 실시간 'team_chat' → 1초 합치기 → team_chat_unread + 열린 방 이어 읽기(본문은 버린다 — 계약 §5-1).
        realtime.teamChat = { teamChat.handleSignal() }
        // 〔판 13 · 반응 · 가리기 계약 §2-4〕 'team_chat_update' — 열린 방의 받아 둔 글 다시 읽기 + 안 읽은 수(1초 합치기).
        realtime.teamChatUpdate = { teamChat.handleUpdateSignal() }
        // 〔판 13 · 반응 계약 §3-3〕 'message_reaction' — 열린 1:1 대화의 받아 둔 최근 100개 반응을 다시 읽는다(닫혀 있으면 아무것도 안 한다).
        realtime.messageReaction = { messages.reactions.signalArrived() }
        // 〔판 16 다음 · A06 계약 §4〕 'message_update' — 상대 · 내 다른 기기가 1:1 글을 지웠다 → 열린 대화 · 목록 다시 읽기.
        realtime.messageUpdate = { messages.realtimeMessageUpdate() }
        // 〔판 16 다음 · A11 계약〕 'focus_update' — 서버 예약이 내 집중을 켜거나 껐다 → 집중 · 예약 다시 읽기(페이로드는 믿지 않는다).
        realtime.focusUpdate = { messages.realtimeFocusUpdate() }
        // 〔12-18 미니게임 끊긴 점수 맞춤 ⑤〕 실시간이 다시 붙으면(서버에 다시 닿음) 못 올린 판을 민다 — 망 돌아옴과 같은 일.
        realtime.miniGamesPending = { games.networkDidReturn() }
        // 〔WP-12 검토〕 대화방 문이 열리는 순간(로그인 뒤 app_bootstrap · 켜는 날 app_config · 앞으로 올 때 재확인) 안 읽은 수(+ last)를 한 번 묻는다.
        // 로그인 직후는 지난 실행의 저장본이 없으면(로그아웃이 지움) 문이 app_bootstrap 뒤에야 열린다 — sessionDidSignIn 만으로는 그 순간을 놓친다.
        // 스토어가 문 · 로그인 · 세대를 다시 보고 겹친 읽기는 하나로 합친다.
        scope.launch {
            context.serverGate.stateFlow.map { it.chatOpen }.distinctUntilChanged().collect { open -> if (open) teamChat.sessionDidSignIn() }
        }
        session.onAccessTokenChanged = { token -> realtime.accessTokenDidChange(token) }
        // 로컬 사용자 데이터를 지운 직후(로그아웃 · 만료 · 삭제) 위젯 스냅숏을 지우고 바로 새로 그린다(위젯이 앞 계정을 그리지 않게).
        // 〔판 22〕 마지막에 본 '지금'도 같은 자리에서.
        session.onLocalUserDataCleared = {
            widgets.clear()
            now.forgetLastSeen()
        }
    }

    /**
     * 체스 신호(초인종 · 다시 붙음)를 스토어에 넘길 때인가(iOS `chessListens` 0ff2a6c91 과 같은 셋): 체스 화면이 떠 있거나 · 보낸 신청이
     * 있거나(다른 화면에 간 사이 수락되면 판이 열려야 한다) · 두던 1:1 판을 들고 있을 때. 늘 넘기면 **맥에서 두는 판**이 폰에 들어와 폰에서
     * 보던 로봇 판 · 관전이 닫히고, 체스를 안 보는 폰도 수마다 조회한다.
     */
    internal val chessListens: Boolean
        get() {
            if (chess.isWindowVisible || chess.outgoing != null) return true
            val held = chess.match ?: return false
            return !held.isFinished && !chess.isAIMatch
        }

    /** 탭 배지(메시지 · 게임 · 나). */
    val badges: PhoneBadges get() = links.badges

    /**
     * 탭을 바꿨을 때(탭 막대). 캐릭터 한 표만 60초 스로틀로 다시 묻는다. 대국·관전 화면 때문에 미뤄 둔 생일 선물 축하 시트도 이때 띄운다 —
     * 게임 탭으로 **들어갈** 때는 띄우지 않는다(그 탭의 대국 화면은 곧 선다).
     */
    fun tabDidChange(tab: PhoneTab) {
        router.selectedTab = tab
        if (!session.isSignedIn) return
        characters.refreshIfStale()
        if (tab != PhoneTab.games) me.presentCakeGiftIfDue()
    }

    // ---------------------------------------------------------------- 시작 · 수명 · 딥링크

    /** 한 번만 돈다: client_release → 세션 복원. 복원이 로그아웃·업데이트 필요로 끝나면 붙잡은 링크를 버린다. */
    fun start(): Job? {
        if (started) return startJob
        started = true
        val job = environment.scope.launch {
            session.launch()
            if (!session.isSignedIn) pendingLaunchRoute = null
        }
        startJob = job
        return job
    }

    fun sceneDidBecomeActive() {
        // 아래 가드는 background 에서 돌아온 것만 통과한다 — 미니게임 정지 상한은 ON_PAUSE 에서 돌아온 것도 잰다(Swift MobileAppModel.swift:240-241 @ de5c153b).
        games.sceneDidComeForward()
        if (isSceneActive) return
        isSceneActive = true
        // 〔판 10〕 앞으로 올 때 서버 문을 다시 묻는다(세션 — 실행 중이면 건너뛴다) · 앞에 있는 동안 5분마다.
        session.appDidBecomeActive()
        startServerGateTimer()
        realtime.appDidBecomeActive()
        if (!session.isSignedIn) return
        activateStores()
        // 〔WP-03〕 앞으로 올 때만 소속을 다시 읽는다 — 로그인 직후 활성화([activateStores] 를 sessionDidSignIn 도 부른다)는 세션이 이미 읽고 있다(두 번 보내지 않게).
        groups.appDidBecomeActive()
        // 〔WP-12 검토〕 뒤에 있는 동안 실시간이 끊겨 놓친 대화방 신호를 메운다 — 안 읽은 수 + 열린 방 첫 쪽(문이 닫혔으면 호출 0).
        teamChat.appDidBecomeActive()
    }

    /**
     * 〔판 14 · B44〕 망이 끊겼다 돌아왔다(연결 칸이 부른다): 앞에 있고 로그인이면 실시간을 바로 다시 붙이고 지금 탭을 바로 새로 받는다
     * (예전엔 실시간 최대 30초 · 지금 탭 최대 60초를 기다렸다). 뒤에 있으면 앞으로 올 때의 다시 붙기가 맡는다.
     */
    fun networkDidReturn() {
        if (!isSceneActive || !session.isSignedIn) return
        realtime.networkDidReturn()
        now.refresh()
        // 〔판 16 · 2번〕 못 보낸 '아직 근무 중' 답을 곧바로 다시.
        work.networkDidReturn()
        // 〔12-18 미니게임 끊긴 점수〕 끊긴 동안 끝낸 판을 곧바로 올린다.
        games.networkDidReturn()
    }

    fun sceneDidEnterBackground() {
        if (!isSceneActive) return
        isSceneActive = false
        stopServerGateTimer()
        realtime.appDidEnterBackground()
        now.appDidEnterBackground()
        messages.appDidEnterBackground()
        rankings.appDidEnterBackground()
        games.appDidEnterBackground()
        me.appDidEnterBackground()
        push.appDidEnterBackground()
        widgets.flushPendingReload()
    }

    /**
     * 딥링크(위젯 · 알림 · `aingcheck://`)로 열기. 실행 복원 중이면 붙잡아 두었다가 로그인 상태가 되면 연다(true). 로그아웃·업데이트 필요 상태면
     * 무시한다(false) — 로그인 화면 뒤에 남의 대화가 열리지 않게. 〔WP-13〕 초대 링크만은 그때도 쥔다([pendingInviteCode]).
     */
    fun handleOpenRoute(target: PhoneRouteTarget): Boolean {
        // 〔WP-13〕 초대 링크만은 로그인 전(실행 복원 · 로그아웃 · 업데이트 필요)에도 쥔다 — 실행 복원이 로그아웃으로 끝나도 버리지 않는다(start 의 버리기는 pendingLaunchRoute 만).
        if (target is PhoneRouteTarget.GroupInvite && !session.isSignedIn) {
            if (target.code.isEmpty()) return false
            pendingInviteCode = target.code
            return true
        }
        if (session.phase == SessionPhase.Launching) {
            pendingLaunchRoute = target
            return true
        }
        if (!session.isSignedIn) return false
        openRoute(target)
        return true
    }

    /**
     * **딥링크 대상 해석** — 대상을 그 탭 스토어의 규칙으로 걸러 라우터에 쌓는다(Swift 는 탭이 `consumePendingRoute` 로 꺼내 이 일을 했다. Android 는
     * 셸이 탭별 백스택을 쥐므로 여는 순간 한 번에 정한다). 딥링크·위젯([handleOpenRoute]) · 알림 탭·[수락]([PhonePushCoordinator] —
     * [PhoneStoreLinks.routeResolver] 로 이 함수에 닿는다)이 모두 이 한 문을 지난다.
     * - 게임(오목 셋 · 미니게임): W2-e `GamesStore.routeStep` — 체스·테트리스 판이 흐르는 동안 온 오목 링크와 이 빌드에 보이지 않는 미니게임
     *   (길건너 — §8-18 #7)은 게임 탭 첫 화면에 세운다. 오목 화면이 이미 떠 있으면 대상 판을 코어에 바로 넘긴다.
     *   INV-MobileAppModel-14155396 이식: (딥링크 몫) `games/tetris` 한 토막은 **솔로** 테트리스 미니게임 링크다 — 1:1 테트리스로 가로채면 이미
     *   나간 솔로 딥링크가 조용히 사라진다. 그래서 미니게임 요청은 다시 판정하지 않고 게임 탭 규칙(`routeStep`) 한 곳에 그대로 넘긴다
     *   (데모 장면 접두 `games/tetris/…` 는 Android 에 없다 — 데모 라우트 몫 둘은 해당 없음, 조정자 패치 inv-na).
     * - 체스(Android 만): 오목·테트리스 판이 흐르면([GamesStore.chessEntryBlock]) 게임 탭 첫 화면에 세운다(한 사람 한 판 — 세 방향).
     * - 나: 탭을 뿌리로 열고 `MeStore.open` 이 하위 화면을 쌓는다(제보 링크는 그 제보에 초점).
     * - 순위: 판을 고른다. 그 밖(지금 · 메시지)은 그대로 연다.
     * - 〔판 10 · WP-13〕 그룹(초대 · 목록 · 상세 · 요청 · 대화방): 문이 닫혀 있으면 지금 탭으로 접는다 — 초대는 판 9 합류 카드에 코드를 채운다(A-30).
     *   대결 받은 신청 여섯은 게임 갈래 그대로(`routeStep` 이 그 게임의 입구 막기를 본다).
     * - 〔판 10 · WP-18〕 가입 요청(푸시 `team_join_request`): 내 목록이 그 그룹의 역할을 그룹원으로 알면(역할을 잃음) 요청 화면 대신 그룹 상세.
     *   모르면 요청 화면을 열고 서버가 가른다(`forbidden` → 화면이 상세로 돌아간다). 가입 결과(`team_join_result`): 승인 = 지금 탭에서 그 그룹을
     *   고른다(목록에 아직 없으면 소속을 다시 읽은 뒤) · 거절 = 공개 그룹 찾기. 문이 닫혀 있으면 모두 지금 탭.
     */
    fun openRoute(target: PhoneRouteTarget) {
        // 떠나는 문을 **먼저** 지난다 — 나 · 순위 갈래는 router.open 뒤에 쌓기를 더 하니, 방장이 멈춰 묻는 동안 그 뒤 일이 먼저 나가면 안 된다. 수락하면 이 대상을 그때의 규칙으로 다시 푼다.
        router.departing {
            when (target) {
                is PhoneRouteTarget.Games -> when (val step = games.routeStep(target.request)) {
                    null -> Unit
                    GamesRouteStep.PopToRoot -> router.open(PhoneRouteTarget.Games(GamesRouteRequest.Games))
                    is GamesRouteStep.Push -> router.open(target)
                }
                // 〔판 15 · 게임 스위치〕 쉬는 중인 체스의 로비 · 신청 링크는 첫 화면 + 안내 한 줄(판 링크는 내 판이라 그대로).
                PhoneRouteTarget.ChessLobby, is PhoneRouteTarget.ChessInvite ->
                    if (games.blocksSwitchedOffLink(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.chess) || games.chessEntryBlock != null) {
                        router.open(PhoneRouteTarget.Games(GamesRouteRequest.Games))
                    } else {
                        router.open(target)
                    }
                is PhoneRouteTarget.ChessMatch ->
                    if (games.chessEntryBlock != null) router.open(PhoneRouteTarget.Games(GamesRouteRequest.Games)) else router.open(target)
                is PhoneRouteTarget.Me -> {
                    router.open(PhoneRouteTarget.Me(MeRoute.Me))
                    if (target.route != MeRoute.Me) me.open(target.route)
                }
                is PhoneRouteTarget.Rankings -> {
                    router.open(target)
                    rankings.open(target.board)
                }
                PhoneRouteTarget.Now, PhoneRouteTarget.Messages, is PhoneRouteTarget.Message -> router.open(target)
                // 〔판 10 · WP-13〕 그룹 라우트: 그룹 화면 문(`mode == group ∧ groups_ui`)이 닫혀 있으면 지금 탭으로 접는다(목적지가 없는 판 9 모습).
                // 초대: 문이 열렸으면 코드로 들어가기 시트(미리보기 `team_preview` → `team_join` — WP-07 시트). 닫혀 있으면(legacy · A-30) 지금 탭을 열고
                // 판 9 합류 카드에 코드를 채운다 — 팀이 있으면 카드 대신 '곧 열려요' 한 줄(NowStore.holdInviteLink). 새 RPC 는 부르지 않는다.
                is PhoneRouteTarget.GroupInvite -> when {
                    target.code.isEmpty() -> router.open(PhoneRouteTarget.Now)
                    groups.isOpen -> router.open(target)
                    else -> {
                        now.holdInviteLink(target.code)
                        router.open(PhoneRouteTarget.Now)
                    }
                }
                PhoneRouteTarget.Groups, is PhoneRouteTarget.Group, PhoneRouteTarget.GroupFind ->
                    router.open(if (groups.isOpen) target else PhoneRouteTarget.Now)
                is PhoneRouteTarget.GroupRequests -> router.open(
                    when {
                        !groups.isOpen -> PhoneRouteTarget.Now
                        knownMemberOnly(target.teamID) -> PhoneRouteTarget.Group(target.teamID)
                        else -> target
                    },
                )
                is PhoneRouteTarget.GroupOnNow -> {
                    router.open(PhoneRouteTarget.Now)
                    if (groups.isOpen) selectJoinedGroup(target.teamID)
                }
                // 대화방은 대화방 문(`team_chat`)까지 — 그룹 문만 열렸으면 그 그룹 상세로.
                is PhoneRouteTarget.TeamChat -> router.open(
                    when {
                        groups.chatOpen -> target
                        groups.isOpen -> PhoneRouteTarget.Group(target.teamID)
                        else -> PhoneRouteTarget.Now
                    },
                )
            }
        }
    }

    /** 〔WP-18〕 내 목록(team_mine)이 그 그룹에서 내 역할을 그룹원으로 안다 — 가입 요청을 볼 수 없다(목록에 없으면 모름 = false). */
    private fun knownMemberOnly(teamID: String): Boolean {
        val group = groups.groups.firstOrNull { it.teamId.equals(teamID, ignoreCase = true) } ?: return false
        return !GroupRole.canManageRequests(group.role)
    }

    /**
     * 〔WP-18〕 가입 승인 푸시를 눌렀다: 지금 탭에서 그 그룹을 고른다. 알림을 뒤에서 받았으면 내 목록이 아직 옛것일 수 있다 — 고르기가 실패하면 소속을
     * 한 번 다시 읽고 다시 고른다(그 사이 로그아웃 · 문 닫힘이면 그만둔다). 끝내 목록에 없으면(그 사이 나감 · 해산) 지금 탭 그대로다.
     */
    private fun selectJoinedGroup(teamID: String) {
        if (groups.select(teamID)) return
        val generation = context.generation
        environment.scope.launch {
            groups.refresh()?.join()
            if (generation != context.generation || !session.isSignedIn || !groups.isOpen) return@launch
            groups.groups.firstOrNull { it.teamId.equals(teamID, ignoreCase = true) }?.let { groups.select(it.teamId) }
        }
    }

    /** 〔WP-13〕 가입 화면이 초대 칸의 코드로 합류를 해 봤다(SignUpStore.onInviteCodeUsed) — 쥐고 있던 초대 링크는 다 썼다. */
    fun dropPendingInvite() {
        pendingInviteCode = null
    }

    /**
     * 〔WP-13〕 로그인 뒤 쥐고 있던 초대 링크를 연다 — 로그인 직후 서버 문 재확인(`app_bootstrap`)이 끝난 **뒤**에. 숨김 계정(Phase B)은 로그인 전
     * `client_release` 가 일반 쪽(legacy)이라 지금 열면 판 9 길로 접힌다(◇39). 재확인은 로그인 고리가 막 띄우므로 한 번 양보한 뒤 기다린다.
     * 그 사이 로그아웃했으면 쥔 채로 둔다(다음 로그인에 연다).
     */
    private fun openPendingInviteAfterGate() {
        if (pendingInviteCode == null) return
        environment.scope.launch {
            yield()
            session.pendingServerGateCheck?.join()
            val code = pendingInviteCode ?: return@launch
            if (!session.isSignedIn) return@launch
            pendingInviteCode = null
            openRoute(PhoneRouteTarget.GroupInvite(code))
        }
    }

    // ---------------------------------------------------------------- 세션 사건

    private fun sessionDidSignIn() {
        realtime.sessionDidSignIn()
        push.sessionDidSignIn()
        // 착용 캐릭터 한 칸만 미리 받는다 — 나 탭을 열기 전에도 지금·순위·게임·탭 막대가 내 캐릭터로 선다.
        me.primeEquippedCharacter()
        // 캐릭터 한 표도 로그인 직후 한 번(그 뒤는 기존 갱신 시점에 60초 스로틀).
        characters.refresh()
        // 〔WP-12 검토〕 대화방 안 읽은 수(+ last) — 문이 이미 열려 있을 때(복원 · 같은 기기 저장본). 아직 닫혀 있으면 문이 열리는 순간 위 감시가 부른다.
        teamChat.sessionDidSignIn()
        if (isSceneActive) activateStores()
        val route = pendingLaunchRoute
        if (route != null) {
            pendingLaunchRoute = null
            openRoute(route)
        }
        openPendingInviteAfterGate()
    }

    /**
     * 로그아웃 사슬 끝에 붙는 조립 쪽 정리(앱 모델 밖에 사는 화면 모델 — 아잉 탱크 혼자 판의 이어하기 · 최고 저장 칸). 사슬의 다른 스토어 뒤에 돈다.
     */
    val signOutListeners: MutableList<() -> Unit> = mutableListOf()

    /**
     * 〔12-08〕 스토어 활성화(로그인한 채 앞으로 올 때 · 앞에서 로그인할 때) 끝에 붙는 조립 쪽 일 — 아잉 탱크의 못 올린 점수 밀기
     * (허브 인편이 [GamesStore.appDidBecomeActive] 에서 밀리는 것과 같은 방아쇠). 다른 스토어 뒤에 돈다.
     */
    val activeListeners: MutableList<() -> Unit> = mutableListOf()

    private fun sessionDidSignOut() {
        realtime.sessionDidSignOut()
        gomoku.reset()
        // 체스도 같은 사슬이다 — 안 넣으면 다음 사람의 로비에 앞 사람의 판·신청·순위가 남는다.
        chess.reset()
        // 테트리스도 같은 사슬이다 — 판 구동기와 1초 보고가 살아 있으면 로그아웃한 사람의 판에 새 계정의 토큰으로 보고가 나간다.
        tetris.reset()
        // 아잉 큐브도 같은 사슬이다 — 빠뜨리면 다음 사람이 앞 계정의 방·판·랙·초대를 보고, 앞 판의 하트비트가 새 토큰으로 나간다.
        rummy.reset()
        // 아잉 뒤집기도 같은 사슬이다 — 안 넣으면 다음 사람의 로비에 앞 사람의 판·신청·순위·루비가 남고, 앞 계정의 신호 재조회가 다음 사람의 화면에 신청을
        // 세운다. `reset()` 은 배선 값(주 스위치 둘 · 문 · 시계)을 건드리지 않는다.
        reversi?.reset()
        // 1:1 길건너도 같은 사슬이다 — 판 루프 · 보고 · 프레임 소켓이 살아 있으면 로그아웃한 사람의 판에 새 계정 토큰으로 보고가 나간다.
        crossyDuel?.reset()
        // 박치기 축구 1:1 도 같은 사슬이다 — 판 루프 · 보고 · 입력 채널이 살아 있으면 로그아웃한 사람의 판에 새 계정 토큰으로 보고가 나간다.
        bumpSoccer?.reset()
        // 아잉 탱크 1:1 도 같은 사슬이다.
        tankDuel?.reset()
        // 1:1 알까기도 같은 사슬이다(배선 값 — 서비스 · 호스트 · 주 스위치는 남긴다).
        alkkagi?.reset()
        // 언덕 드라이브 1:1 도 같은 사슬이다 — 판 루프 · 보고 · 방송 채널이 살아 있으면 로그아웃한 사람의 판에 새 계정 토큰으로 보고가 나간다.
        hillDuel?.reset()
        // 1:1 대기방도 같은 사슬이다(앞 사람의 방 · 숨 · 목록이 다음 사람 화면에 남지 않게). 서비스 배선은 그대로 둔다.
        context.duelRooms?.reset()
        // 아잉 마작도 같은 사슬이다 — 연습판 봇 · 깨우기 · 폴링이 살아 있으면 다음 사람 화면에 앞 계정의 방 · 판이 남는다.
        mahjong?.reset()
        // 아잉 줄다리기도 같은 사슬이다 — 판 루프 · 보고 · 프레임 소켓이 살아 있으면 로그아웃한 사람의 판에 새 계정 토큰으로 보고가 나간다.
        tug?.reset()
        // 아잉 윷놀이도 같은 사슬이다 — 연습판 컴퓨터 · 폴링 · 초대 만료 타이머가 살아 있으면 다음 사람 화면에 앞 계정의 방 · 판이 남는다.
        yut?.reset()
        ruby.rubyBalance = null
        router.reset()
        widgets.forgetCurrent()
        // 〔WP-03〕 소속도 같은 사슬이다 — 빠뜨리면 다음 사람의 지금 탭 칩 · 나 탭 '내 그룹' 줄에 앞 계정의 그룹이 남는다.
        groups.reset()
        // 〔WP-12〕 대화방도 같은 사슬이다 — 빠뜨리면 다음 사람의 메시지 탭에 앞 계정의 방 · 글 · 안 읽은 수가 남는다.
        teamChat.reset()
        now.reset()
        // 배너 스토어가 먼저 — 메시지 스토어의 필터가 앞 계정의 확성기 id 로 다음 계정의 줄을 거르지 않게.
        megaphoneBanner.reset()
        messageBanner.reset()
        messages.reset()
        rankings.reset()
        games.reset()
        me.reset()
        push.reset()
        characters.reset()
        for (listener in signOutListeners.toList()) listener()
    }

    /**
     * 〔판 10〕 막기 고리(checkcore-group-layer.md §2-2 동작): 로그아웃하지 않는다 · 오프라인 근무 대기열을 버리지 않는다 · 폴링 · 하트비트 ·
     * 실시간 재조회를 멈춘다. 스토어 값은 지우지 않는다(`reset` 은 로그아웃 사슬 몫) — 풀리면 [sessionDidSignIn] 이 소켓을 붙이고 스토어를 깨운다.
     * 서버 문 5분 타이머는 그대로 둔다(그것이 막기를 푸는 길이다).
     */
    private fun sessionDidBlockForUpdate() {
        realtime.sessionDidBlockForUpdate()
        if (!isSceneActive) return
        now.appDidEnterBackground()
        messages.appDidEnterBackground()
        rankings.appDidEnterBackground()
        games.appDidEnterBackground()
        me.appDidEnterBackground()
        push.appDidEnterBackground()
    }

    private fun startServerGateTimer() {
        if (!environment.runsTimers || serverGateTimer != null) return
        serverGateTimer = environment.scope.launch {
            while (isActive) {
                delay(SERVER_GATE_RECHECK_MILLIS)
                session.recheckServerGate(ServerGateRecheckReason.periodic)
            }
        }
    }

    private fun stopServerGateTimer() {
        serverGateTimer?.cancel()
        serverGateTimer = null
    }

    private fun activateStores() {
        now.appDidBecomeActive()
        messages.appDidBecomeActive()
        rankings.appDidBecomeActive()
        games.appDidBecomeActive()
        me.appDidBecomeActive()
        push.appDidBecomeActive()
        characters.refreshIfStale()
        activeListeners.forEach { it() }
    }

    companion object {
        /** 〔판 10〕 앞에 있는 동안 서버 문 재확인 간격(계약 §7-2 "5분마다"). */
        const val SERVER_GATE_RECHECK_MILLIS: Long = 5 * 60 * 1000L

        /** 서버 `daily_mission_defs()` 의 game 값(일일 미션 판정 — 솔로 `tetris` 가 아니다). */
        const val GAME_GOMOKU: String = "gomoku"
        const val GAME_CHESS: String = "chess"
        const val GAME_TETRIS_DUEL: String = "tetris_duel"
        const val GAME_RUMMY: String = "rummy"
        const val GAME_REVERSI: String = "reversi"
        const val GAME_CROSSY_DUEL: String = "crossy_duel"
        const val GAME_ALKKAGI: String = "alkkagi"
        const val GAME_MAHJONG: String = "mahjong"
        const val GAME_TUG: String = "tug"
        const val GAME_YUT: String = "yut"
        const val GAME_TANK_DUEL: String = "tank_duel"
    }
}
