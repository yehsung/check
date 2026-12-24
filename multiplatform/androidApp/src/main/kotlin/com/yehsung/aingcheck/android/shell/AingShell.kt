// 원본: Sources/CheckMobileKit/App/MobileRootView.swift:51-64(루트 단계 분기) · AingRoute.swift(AingTab) @ ios-1011(988609b)
// 루트 단계: 실행 중 → 업데이트 필요 → 로그인 → 탭(E§3). 탭 막대는 지금·메시지·순위·게임·나.
// edge-to-edge 는 끌 수 없다(API 36, E§1.3) — Scaffold 가 막대·제스처 영역 인셋을 나눠 준다.
// 라우트(딥링크·알림)는 로그인 전이면 기다렸다가 탭 단계가 되면 연다(iOS "실행 복원 중이면 끝날 때까지 기다린다").
// 〔판 10 WP-04〕 로그인 뒤 탭 앞에 온보딩 문(OnboardingGate — 별명 정하기 → 만 14세 · 약관 한 번 확인 → 탭)을 두고,
//   정지 중이면 지금 · 나 탭 뿌리 위에 정지 띠를 단다(B안).
// 〔판 10 WP-16〕 별명 정하기 화면(구글·애플 첫 로그인)을 문에 달고, 앱의 소셜 로그인 스토어를 [LocalSocialSignIn] 으로 내린다
//   (로그인 · 가입 단추 · 계정 삭제 재로그인이 NavGraph 를 고치지 않고 같은 스토어를 받는다).
package com.yehsung.aingcheck.android.shell

import androidx.compose.ui.platform.testTag
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelPhase
import com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongScreenRule
import com.yehsung.aingcheck.core.stores.yut.YutScreen
import androidx.compose.runtime.CompositionLocalProvider
import com.yehsung.aingcheck.android.nav.AppScreens
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.NavRequests
import com.yehsung.aingcheck.android.routing.RouteTargets
import com.yehsung.aingcheck.android.screens.session.LaunchEntry
import com.yehsung.aingcheck.android.screens.session.LocalSocialSignIn
import com.yehsung.aingcheck.core.stores.me.signOut
import com.yehsung.aingcheck.ui.screens.session.ProfileCompletionScreen
import com.yehsung.aingcheck.android.screens.session.UpdateRequiredEntry
import com.yehsung.aingcheck.android.screens.shop.CakeGiftSheetRoute
import com.yehsung.aingcheck.android.screens.stage.AingStage
import com.yehsung.aingcheck.android.screens.stage.StageAssets
import com.yehsung.aingcheck.android.screens.stage.StageClock
import com.yehsung.aingcheck.android.screens.stage.StageHandle
import com.yehsung.aingcheck.android.widget.rankingsMood
import com.yehsung.aingcheck.ui.screens.session.kit.rememberPortrait
import com.yehsung.aingcheck.core.rules.rummy.RummyPhase
import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.ui.screens.session.kit.LocalAppUserCharacters
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.shop.LiveCharacterPreview
import com.yehsung.aingcheck.ui.shop.LocalLiveCharacterPreview
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import com.yehsung.aingcheck.ui.components.ConnectionLostLine
import com.yehsung.aingcheck.ui.components.SuspendedBanner
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.components.LocalGroupWording
import com.yehsung.aingcheck.ui.components.LocalModalPresence
import com.yehsung.aingcheck.ui.components.ModalPresence
import com.yehsung.aingcheck.feature.phone.app.syncMegaphoneBannerDeferral
import com.yehsung.aingcheck.feature.phone.connectivity.ConnectivityText
import com.yehsung.aingcheck.feature.phone.messages.MegaphoneBannerPhoneRules
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.ui.platform.LocalContext
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavDestination.Companion.hierarchy
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.yehsung.aingcheck.android.nav.CurrentDest
import com.yehsung.aingcheck.android.nav.RoutePlans
import com.yehsung.aingcheck.android.nav.SessionNavHost
import com.yehsung.aingcheck.android.nav.ShellNavigator
import com.yehsung.aingcheck.core.stores.me.startSuspensionAppeal
import com.yehsung.aingcheck.ui.components.kit.LocalSuspensionAppeal
import com.yehsung.aingcheck.android.nav.ShellSystemBarRules
import com.yehsung.aingcheck.android.nav.ShellTabBarRules
import com.yehsung.aingcheck.android.nav.TabsNavHost
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.session.LaunchPlaceholder
import com.yehsung.aingcheck.android.screens.session.UpdateRequiredPlaceholder
import kotlinx.coroutines.flow.Flow
import com.yehsung.aingcheck.android.nav.LocalShellContentBottom
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.WindowInsets

/** 루트 단계(iOS MobileRootView 의 분기). 원천은 세션 스토어(W2-a). */
enum class ShellPhase {
    LAUNCHING,
    NEEDS_UPDATE,
    SIGNED_OUT,
    SIGNED_IN,
}

/**
 * @param requests 열 라우트(딥링크·알림). 한 번씩 소비된다.
 * @param onVisibleRoute 지금 화면의 라우트(푸시 숨김 판정 — VisibleRoute).
 * @param onAccept 수락 증표가 맞은 신청 [수락](오목·체스 스토어가 respond 를 부른다 — W2-d).
 * @param app 조립(K11) 화면 의존 한 벌. null 이면 자리표시 셸(셸 시험 — 탭 · 딥링크 · 단계만 잰다).
 */
@Composable
fun AingShell(
    phase: ShellPhase,
    requests: Flow<RouteRequest>,
    onVisibleRoute: (AingRoute?) -> Unit,
    onAccept: (AingRoute) -> Unit,
    app: AppScreens? = null,
) {
    if (app != null) {
        AssembledShell(phase, requests, onVisibleRoute, onAccept, app)
        return
    }
    // 로그인 전에 온 라우트는 탭 단계까지 기다린다. 프로세스 죽음 뒤에도 남도록 URL 글자로 저장한다(수락은 싣지 않는다 — 한 번만).
    var pendingUrl by rememberSaveable { mutableStateOf<String?>(null) }
    var pendingAccept by remember { mutableStateOf(false) }

    LaunchedEffect(requests) {
        requests.collect { request ->
            pendingUrl = request.route.url
            pendingAccept = request.accept
        }
    }

    when (phase) {
        ShellPhase.LAUNCHING -> LaunchPlaceholder()
        ShellPhase.NEEDS_UPDATE -> UpdateRequiredPlaceholder()
        ShellPhase.SIGNED_OUT -> {
            LaunchedEffect(Unit) { onVisibleRoute(null) }
            SessionNavHost(rememberNavController())
        }
        ShellPhase.SIGNED_IN -> {
            val navController = rememberNavController()
            val navigator = remember(navController) { ShellNavigator(navController) }
            val entry by navController.currentBackStackEntryAsState()
            val destination = entry?.destination
            LaunchedEffect(entry) { onVisibleRoute(entry?.let { RoutePlans.routeOf(CurrentDest.of(it)) }) }
            LaunchedEffect(pendingUrl) {
                val route = pendingUrl?.let(AingRoute::parse) ?: return@LaunchedEffect
                navigator.open(route)
                if (pendingAccept) onAccept(route)
                pendingUrl = null
                pendingAccept = false
            }
            // 자리표시 셸도 떠 있는 막대(C13)를 얹는다 — 내용은 막대 자리만큼 비운다(자리표시 화면은 목록을 막대 뒤로 옮기지 않는다).
            val navInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
            Box(Modifier.fillMaxSize()) {
                Scaffold { padding ->
                    TabsNavHost(navController, Modifier.padding(ShellTabBarLayout.bars(padding, LocalLayoutDirection.current, navInset, showTabBar = true)))
                }
                ShellTabBarFade(Modifier.align(Alignment.BottomCenter))
                // 자리표시 셸에는 나 탭 얼굴 원천(앱 모델)이 없다 — 사람 기호로 접는다. 배지도 없다.
                AingTabBar(
                    selected = { tab -> destination?.hierarchy?.any { it.hasRoute(RoutePlans.graphOf(tab)::class) } == true },
                    badge = { 0 },
                    meFace = null,
                    onSelect = { tab -> navigator.selectTab(tab) },
                    modifier = Modifier.align(Alignment.BottomCenter),
                )
            }
        }
    }
}

/** 세션 단계(W2-a) → 셸 단계. 다른 실행이 가드를 쥐었으면 실행 중 화면에 머문다(세션을 시작하지 않는다). */
object ShellPhases {
    fun of(phase: SessionPhase): ShellPhase = when (phase) {
        SessionPhase.Launching, SessionPhase.AnotherInstanceRunning -> ShellPhase.LAUNCHING
        is SessionPhase.NeedsUpdate -> ShellPhase.NEEDS_UPDATE
        SessionPhase.SignedOut -> ShellPhase.SIGNED_OUT
        SessionPhase.SignedIn -> ShellPhase.SIGNED_IN
    }
}

/**
 * 조립 셸(K11, 7차): 단계 화면은 W3-a 진입 함수, 탭은 화면 갈래 진입 함수(NavGraph), 이동은 폰 라우터 한 문(W2-f §3).
 * 딥링크 · 알림은 앱 모델의 handleOpenRoute 로 넘긴다(실행 복원 중이면 붙잡았다가 로그인되면 연다 — 로그아웃으로 끝나면 버린다).
 */
@Composable
private fun AssembledShell(
    phase: ShellPhase,
    requests: Flow<RouteRequest>,
    onVisibleRoute: (AingRoute?) -> Unit,
    onAccept: (AingRoute) -> Unit,
    app: AppScreens,
) {
    val phone = app.phone
    LaunchedEffect(requests) {
        requests.collect { request ->
            // [수락]은 푸시 조정자가 세션을 기다렸다가 응답 · 화면 열기를 한다(onAccept → handleResponse). 화면만 여는 링크는 라우터 한 문.
            // 〔WP-18〕 가입 결과 알림 탭은 표식으로 안쪽 대상(지금 탭에서 고르기 · 공개 찾기)이 된다 — RouteTargets.target(RouteRequest).
            if (request.accept) onAccept(request.route) else phone.handleOpenRoute(RouteTargets.target(request))
        }
    }
    // 〔판 10 · WP-19〕 화면 글자 '팀' ↔ '그룹'(DV-09) — 스토어 없이 그리는 공용 조각(차단 확인 등)이 읽는다. 켜는 날 문이 바뀌면 다시 그린다.
    val wordingGate by phone.session.serverGate.stateFlow.collectAsState()
    CompositionLocalProvider(
        LocalGroupWording provides wordingGate.groupWording,
        LocalScreenArt provides app.screenArt,
        LocalAppUserCharacters provides phone.characters.directory,
        // W5-c 살아 있는 미리보기(고르기 머리 · 선물 받은 뒤 그림 — W4-c §5).
        LocalLiveCharacterPreview provides shellLivePreview(),
        // 〔판 10 WP-16〕 구글·애플 로그인 스토어(앱에 하나).
        LocalSocialSignIn provides app.social,
        // 〔새 디자인 4단계〕 게임 화면 새 모양은 폰만(Windows 게임 창은 같은 화면을 옛 모양으로 — v1 동결).
        com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign provides true,
        // 〔새 디자인 4단계 · 로그인 · 공통 상태 · 설정〕 공용 화면의 폰 새 모양(Windows 는 같은 화면을 옛 모양으로 — v1 동결).
        com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign provides true,
    ) {
        // 〔판 22 · 대표 #d_k4xs0wi71Lmo "마지막 값을 먼저 보이기"〕 로그인한 적이 있고 마지막 '지금'이 있으면 실행 중에도 탭을 그린다(아무것도 안 눌린다).
        // 뒤에서 도는 판 확인 · 열쇠 새로 받기의 차례는 그대로고, 끝나면 **같은 자리에 선 같은 화면**이 그대로 살아난다(갈래를 나누면 화면이 새로 서며 깜빡인다).
        // 지난 실행이 다른 화면에서 끊겨 되살아나는 때(프로세스 복원 — 이동 쌓기도 되살아난다)는 예전 실행 화면 그대로다: '지금'이 아닌 화면이 값 없이 서지 않게.
        var enteredTabs by rememberSaveable { mutableStateOf(false) }
        val launchLook = LaunchLookRules.shows(phase, enteredTabs, phone.now.showsLaunchLook)
        if (phase == ShellPhase.SIGNED_IN) LaunchedEffect(Unit) { enteredTabs = true }
        when (if (launchLook) ShellPhase.SIGNED_IN else phase) {
            ShellPhase.LAUNCHING -> LaunchEntry()
            ShellPhase.NEEDS_UPDATE -> {
                // 〔판 10〕 막기 본문은 세션이 고른다(문지기 거절 = 서버 문구 → 기본 문구 · 최소 빌드 = 지금 본문). 최소 빌드를 모르면 그 줄을 숨긴다.
                val message by phone.session.updateMessageFlow.collectAsState()
                UpdateRequiredEntry((phone.session.phase as? SessionPhase.NeedsUpdate)?.minBuild, app.currentBuild, message = message)
            }
            ShellPhase.SIGNED_OUT -> {
                LaunchedEffect(Unit) { onVisibleRoute(null) }
                // 〔판 10 · WP-13〕 로그인 전에 받은 초대 링크는 앱 모델이 쥐고 가입 초대 칸에 채운다(로그인 뒤엔 들어가기 시트).
                SessionNavHost(rememberNavController(), screens = app.w3a, inviteCode = phone.pendingInviteCode, onInviteUsed = phone::dropPendingInvite)
            }
            ShellPhase.SIGNED_IN -> {
                val signOutScope = rememberCoroutineScope()
                LaunchLookHost(launchLook) {
                    OnboardingGate(
                        app, onVisibleRoute,
                        displayNameStep = { store -> ProfileCompletionScreen(store, onSignOut = { signOutScope.launch { app.phone.me.signOut() } }) },
                    ) { SignedInTabs(onVisibleRoute, app) }
                }
            }
        }
    }
}

/** 〔판 22〕 실행 중에 마지막 '지금'을 그릴까(순수 — 시험이 잰다). */
internal object LaunchLookRules {
    fun shows(phase: ShellPhase, enteredTabs: Boolean, hasLastSeen: Boolean): Boolean = phase == ShellPhase.LAUNCHING && !enteredTabs && hasLastSeen
}

/** 실행 중에는 위에 덮개를 얹어 아무것도 안 눌리게 한다(모양은 그대로 · 읽기 도구에는 앱 이름만). 덮개가 걷혀도 [content] 는 같은 자리다. */
@Composable
internal fun LaunchLookHost(isLaunching: Boolean, content: @Composable () -> Unit) {
    Box(Modifier.fillMaxSize()) {
        Box(if (isLaunching) Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = LAUNCH_SPOKEN } else Modifier.fillMaxSize()) { content() }
        if (isLaunching) {
            Box(
                Modifier.fillMaxSize().testTag(LAUNCH_COVER_TAG).pointerInput(Unit) {
                    awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } }
                },
            )
        }
    }
}

internal const val LAUNCH_COVER_TAG = "shell-launch-cover"
private const val LAUNCH_SPOKEN = "아잉체크"

@Composable
@OptIn(ExperimentalLayoutApi::class)
private fun SignedInTabs(onVisibleRoute: (AingRoute?) -> Unit, app: AppScreens) {
    val phone = app.phone
    val navController = rememberNavController()
    val navigator = remember(navController) { ShellNavigator(navController) }
    val entry by navController.currentBackStackEntryAsState()
    val destination = entry?.destination
    var screenHidesTabBar by remember { mutableStateOf(false) }
    LaunchedEffect(entry) {
        val route = entry?.let { RoutePlans.routeOf(CurrentDest.of(it)) }
        onVisibleRoute(route)
        // 〔판 14 · B10〕 폰 로직도 지금 열린 1:1 대화를 안다(라우터 몫 — 아이폰은 대화 화면이 적는다). 확성기 뒤에서 기다린 새 글 배너가
        // 그 대화를 보는 중에 뜨지 않게. 알림 숨김(서비스)은 예전처럼 VisibleRoute 를 본다.
        phone.router.visibleConversationPeerID = (route as? AingRoute.Message)?.peerId
    }
    // 폰 라우터의 이동 요청(딥링크 · 알림 · 허브 · 나 탭 고리)을 차례로 옮긴다. 일련번호가 바뀔 때마다 깬다(같은 요청이 다시 와도).
    val serial = phone.router.requestSerial
    LaunchedEffect(serial) { phone.router.drainRequests().forEach { NavRequests.apply(it, navController, navigator) } }
    // 알림 권한 설명 시트(W2-f §3): 푸시 시스템이 띄우라고 하면 대화상자 목적지로, 내리라고 하면 닫는다.
    val primer by app.primerVisible.collectAsState()
    LaunchedEffect(primer) {
        val showing = navController.currentDestination?.hasRoute(Dest.NotificationPrimerSheet::class) == true
        if (primer && !showing) navController.navigate(Dest.NotificationPrimerSheet)
        if (!primer && showing) navController.popBackStack()
    }
    // 탭 막대 숨김 표는 한 자리(ShellTabBarRules — iOS TabBarPolicy 화면 전부 + 뽑기 기계). 오목·체스 판은 화면이 알리고(W4-a),
    // 그 알림은 위에 대화상자가 떠도 살아 있게 표 밖에서도 한 번 더 본다.
    val rummyPhase = phone.rummy.phase
    val play = ShellTabBarRules.Play(
        tetrisMatch = phone.games.tetris.match != null,
        boardScreenHides = screenHidesTabBar,
        rummyMatch = rummyPhase == RummyPhase.playing || rummyPhase == RummyPhase.finished,
        hillDuelMatch = phone.games.hillDuel?.match != null,
        tugMatch = phone.games.tug?.match != null,
        alkkagiMatch = phone.games.alkkagi?.state != null,
        yutMatch = phone.games.yut?.let { it.table != null && (it.screen == YutScreen.playing || it.screen == YutScreen.finished) } == true,
        mahjongMatch = phone.games.mahjong?.let { GamesMahjongScreenRule.of(it, phone.games.mahjongDismissedMatchID) } == GamesMahjongScreenRule.table,
        crossyMatch = phone.games.crossyDuel?.let { it.phase != CrossyDuelPhase.lobby && it.match != null } == true,
    )
    val hideTabBar = screenHidesTabBar || ShellTabBarRules.hidesTabBar(destination, play)
    // 키보드가 뜨면 떠 있는 막대를 숨긴다(C13 — 입력칸 위에 막대가 뜨지 않게).
    val showTabBar = !hideTabBar && !WindowInsets.isImeVisible
    val navInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    // 확성기 배너 미룸(iOS MegaphoneBannerModalProbe): 대화상자 목적지(시트 · 알림 권한 설명)나 화면 안에서 직접 띄운 시트·대화상자
    // (ModalBottomSheet · AlertDialog — 액티비티 위 별도 창, LocalModalPresence 로 센다)가 떠 있으면 배너가 그 밑에 깔린다 — 미룬다.
    // 창 수가 바뀌면 바로 맞추고, 그 밖의 미룸 판정(목적지 · 대결 화면 · 미니게임 판)은 다시 보기 고리가 1초마다 맞춘다(배너가 떠 있거나 기다릴 때만).
    val modals = remember(phone) { ModalPresence(onChange = { phone.syncMegaphoneBannerDeferral() }) }
    phone.megaphoneModalProbe = ShellMegaphoneDeferral.modalProbe({ navController.currentDestination?.navigatorName }, modals)
    val banner = phone.megaphoneBanner
    val pollKey = MegaphoneBannerPhoneRules.deferralPollKey(banner.current?.megaphoneID, banner.queue.size)
    LaunchedEffect(pollKey, destination, phone.games.isAnyMatchScreenVisible) {
        phone.syncMegaphoneBannerDeferral()
        while (pollKey != null) {
            delay((MegaphoneBannerPhoneRules.deferralPollSeconds * 1000).toLong())
            phone.syncMegaphoneBannerDeferral()
        }
    }
    // 〔판 10 WP-04〕 정지 띠(지금 · 나 탭 뿌리 위 — B안). 위 막대 자리에 두면 Scaffold 가 그 높이만큼 화면을 내려 준다(띠가 내용을 가리지 않는다).
    val gate by phone.session.serverGate.stateFlow.collectAsState()
    val suspension = gate.suspended
    val showsSuspendedBanner = OnboardingGateRules.showsSuspendedBanner(entry?.let { CurrentDest.of(it) }, suspension != null)
    // 〔판 16 다음 · A15〕 정지 중이면 '정지로 막혔다' 안내 줄 옆에 [이의 신청](키트 안내 줄이 읽는다) — 누르면 나 탭 제보(종류 요청 · 머리 채움).
    val appealAction = remember(navigator, phone) { { phone.me.startSuspensionAppeal(); navigator.open(AingRoute.Feedback(null)) } }
    CompositionLocalProvider(LocalModalPresence provides modals, LocalSuspensionAppeal provides appealAction.takeIf { suspension != null }) {
    Box(Modifier.fillMaxSize()) {
    // 〔판 14 · B44〕 끊긴 동안(2초 뒤부터) 모든 화면 위 '연결 끊김' 한 줄 — 정지 띠와 같은 위 막대 자리(내용을 가리지 않고 내린다). 돌아오면 곧바로 사라진다.
    // 막대 뒤까지 그리는 화면(뽑기 기계)만 뺀다(ShellSystemBarRules.showsConnectionLine).
    val offline = ShellSystemBarRules.showsConnectionLine(phone.connectivity.showsOfflineLine, ShellSystemBarRules.drawsBehindSystemBars(destination))
    Scaffold(
        topBar = {
            if (offline || (showsSuspendedBanner && suspension != null)) {
                Column(Modifier.fillMaxWidth().background(AingTheme.colors.background).statusBarsPadding()) {
                    if (offline) {
                        ConnectionLostLine(
                            ConnectivityText.offline,
                            Modifier.padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space1, bottom = if (showsSuspendedBanner) 0.dp else AingDimens.space1),
                        )
                    }
                    if (showsSuspendedBanner && suspension != null) {
                        SuspendedBanner(suspension, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.space2), groupWording = gate.groupWording)
                    }
                }
            }
        },
    ) { padding ->
        // 〔새 디자인 C13〕 탭 막대는 Scaffold bottomBar 가 아니라 이 Box 위에 떠 있다(아래). 화면 여백: 막대가 보이면 막대 자리(64 + 바닥 거리) ·
        // 숨으면 내비 인셋 그대로. 목록을 막대 뒤로 지나가게 옮긴 탭 화면(ShellTabBarRules.scrollsBehindTabBar)은 아래 여백 0 + 목록 contentPadding
        // (LocalShellContentBottom = 막대 자리 + 24)을 받는다 — NavGraph.shellScreen 이 가른다.
        // 뽑기 기계처럼 배경을 막대 뒤까지 까는 목적지는 셸 여백을 받지 않는다(ShellSystemBarRules — 내용 inset 은 그 화면이 스스로 단다).
        // 여백은 화면마다 입는다(NavGraph.shellScreen) — 여기서 꼭대기 목적지로 가르면 전환 동안 나가는 화면이 튄다.
        // 판 상태도 넘긴다 — 1:1 언덕 판 · 결과는 판 창을 막대 뒤까지 깐다(ShellSystemBarRules · 로비는 셸 여백 그대로).
        val bars = ShellTabBarLayout.bars(padding, LocalLayoutDirection.current, navInset, showTabBar)
        CompositionLocalProvider(LocalShellContentBottom provides ShellTabBarLayout.contentBottom(padding, navInset, showTabBar)) {
            TabsNavHost(navController, shellBars = bars, shellPlay = play, app = app, onTabBarHidden = { screenHidesTabBar = it })
        }
    }
    if (showTabBar) {
        ShellTabBarFade(Modifier.align(Alignment.BottomCenter))
        AingTabBar(
            selected = { tab -> destination?.hierarchy?.any { it.hasRoute(RoutePlans.graphOf(tab)::class) } == true },
            badge = { tab -> phone.badges.badge(RouteTargets.tab(tab)) ?: 0 },
            meFace = rememberMeTabFace(app),
            onSelect = { tab ->
                // 탭 막대도 떠나는 문을 지난다(아잉 큐브 방 — 손님은 뒤에서 나가고 방장은 묻는다). 고른 탭 다시 누르기는 그 화면에 머물러 떠나는 길이 아니다(ShellDepartureTest).
                navigator.tapTab(tab, phone.router::departing) { phone.tabDidChange(RouteTargets.tab(tab)) }
            },
            modifier = Modifier.align(Alignment.BottomCenter),
        )
    }
    // 확성기 배너 — 어느 탭이든 위에서 내려온다(iOS TabView .overlay(alignment: .top)). 카드만 손을 받는다.
    // 〔판 15 · 결재 #d_UMZl7FceLmbN〕 남의 배너 ··· → 신고 · 차단. 시트 · 결과 한 줄은 카드 밖 이 뿌리에서(MegaphoneBannerActionHost).
    val bannerActions = remember { MegaphoneBannerActionState() }
    MegaphoneBannerOverlay(
        banner,
        modifier = Modifier.align(Alignment.TopCenter),
        me = phone.session.userID,
        onAction = bannerActions::pick,
    )
    // 〔판 14 · B10〕 앞에서 받은 다른 대화 · 방의 새 글 — 확성기 배너와 같은 자리(둘은 차례로 뜬다 — 스토어가 서로 기다린다).
    MessageBannerOverlay(
        phone.messageBanner,
        avatarURL = { peer -> phone.messages.peerAvatarURL(peer) },
        groupPhotoPath = { team -> phone.teamChat.rooms.firstOrNull { it.teamID.equals(team, ignoreCase = true) }?.photoPath },
        modifier = Modifier.align(Alignment.TopCenter),
    )
    // 〔판 14 · B43〕 내보내짐 · 해산 한 줄 — 그룹 화면은 그 순간 닫히므로 어느 탭이든 탭 막대 위에서 한 번(4초 · 눌러 닫기).
    GroupDepartureNoticeOverlay(
        // 판 화면이 떠 있으면 미룬다(조작 띠를 덮지 않게 — GroupDepartureNoticeRules).
        text = GroupDepartureNoticeRules.shownText(phone.groups.departureNotice, phone.games.isAnyMatchScreenVisible),
        tabBarShown = showTabBar,
        onDismiss = { phone.groups.dismissDepartureNotice(it) },
        modifier = Modifier.align(Alignment.BottomCenter),
    )
    // 〔판 15〕 배너 ··· 에서 고른 신고 시트 · 차단 확인 · 결과 한 줄(어느 탭이든 탭 막대 위 12).
    MegaphoneBannerActionHost(bannerActions, phone.messages, tabBarShown = showTabBar, modifier = Modifier.align(Alignment.BottomCenter))
    }
    // 생일 선물 고르기 창 — 어느 탭에 있든 뜬다(W4-c §4, 스토어가 대국 · 관전 중엔 스스로 안 띄운다).
    CakeGiftSheetRoute(phone.me)
    }
}

/** 셸의 확성기 배너 미룸 판정 한 자리(AingShell 이 쓰고 ShellMegaphoneDeferralTest 가 같은 함수를 잰다). */
internal object ShellMegaphoneDeferral {
    /** 대화상자 목적지 **또는** 화면 안 시트·대화상자가 하나라도 떠 있으면 참. [navigatorName] = 지금 목적지의 navigator 이름. */
    fun modalProbe(navigatorName: () -> String?, modals: ModalPresence): () -> Boolean =
        { navigatorName() == "dialog" || modals.isPresented }
}

/**
 * 셸이 꽂는 살아 있는 미리보기(W5-c — 고르기 머리 · 케이크 시트 · 뽑기 공개 자리). **공개 번호 0 = 아직 공개 없음 → 열쇠 없음**:
 * 0 을 열쇠로 넘기면 고르기 머리 · 케이크 시트(둘 다 revealSerial 기본 0)가 처음 열릴 때마다 한 바퀴 돈다. iOS 는 그 두 자리가 정지 초상
 * (MeCakeGiftViews `CharacterPortrait(framed: false)`)이라 열 때 돌지 않는다. 1 이상(뽑기 결과)만 새 값마다 한 바퀴.
 * [assets] · [clock] · [handle] 은 시험이 넘긴다(AingStageComposeTest).
 */
internal fun shellLivePreview(assets: StageAssets? = null, clock: StageClock = StageClock.System, handle: StageHandle? = null): LiveCharacterPreview =
    LiveCharacterPreview { id, size, m, serial ->
        AingStage(id, null, m, artSize = size, revealKey = serial.takeIf { it > 0 }, assets = assets ?: StageAssets.of(LocalContext.current), clock = clock, handle = handle)
    }

/** '나' 탭 얼굴(iOS meLabel — CharacterTabIcon(displayedCharacterID, displayedMood)). 그림을 아직 못 읽었으면 art = null → 사람 기호. */
@Composable
private fun rememberMeTabFace(app: AppScreens): MeTabFace {
    val p = app.phone
    val snapshot = p.widgets.current
    val face = ShellTabFace.of(
        equippedLoaded = p.me.equippedLoaded,
        equippedCharacterID = p.me.equippedServerID,
        snapshotCharacterID = snapshot?.characterID,
        nowCard = p.now.myCard(p.environment.clock.now()),
        snapshotMood = snapshot?.rankingsMood(),
    )
    val id = face.characterID ?: DEFAULT_CHARACTER
    val art = rememberPortrait(id, face.mood.expression)
    return MeTabFace(art, face.mood, id)
}

private const val DEFAULT_CHARACTER = "aing"
