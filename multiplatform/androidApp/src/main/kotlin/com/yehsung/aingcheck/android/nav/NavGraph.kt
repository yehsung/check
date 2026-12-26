// 원본: 없음 — Android 조립(K11). W3-a 패치 02: 세션·지금·메시지 목적지를 W3-a 진입 함수로(W3aScreenDeps 가 있을 때 — 없으면 자리표시 그대로).
// 조립 파일(K11): 목적지 → 화면. W1 동안 W1-g, 그 뒤로는 조정자만 고친다 — 화면 갈래는 자기 화면 파일만 내고,
// 조정자가 여기서 자리표시 한 줄을 그 화면으로 바꾼다.
//
// 구조(W0-f E-U16 실측): NavController 하나 + 탭별 중첩 그래프 + saveState/restoreState. 프로세스 죽음 뒤에도 탭별 스택이 돌아온다.
// **목적지에 navDeepLink 를 달지 않는다**: NavController 가 NEW_TASK 딥링크를 받으면 CLEAR_TASK 로 작업을 다시 세워(flags 0x1000c000)
// 작업 뿌리 Intent 가 VIEW 가 되고, 그 뒤 프로세스가 죽은 채 런처 아이콘을 누르면 Activity 가 둘이 된다(W0-f 실측 instances=2).
// 딥링크는 셸이 AingRoute 로 풀어 [ShellNavigator.open] 으로 연다(MainActivity 는 singleTask — 매니페스트).
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import com.yehsung.aingcheck.core.foundation.ship.shipsSoloTank
import androidx.compose.foundation.layout.consumeWindowInsets
import com.yehsung.aingcheck.core.stores.messages.FocusScheduleText
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalText
import com.yehsung.aingcheck.android.screens.me.MeSubpageFrame
import androidx.compose.animation.AnimatedContentScope
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import com.yehsung.aingcheck.ui.games.duel.LocalDuelRankScope
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.navigation.NavBackStackEntry
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.window.DialogProperties
import com.yehsung.aingcheck.android.screens.account.AccountDeletionRouteScreen
import com.yehsung.aingcheck.android.screens.groupchat.teamChatEntries
import com.yehsung.aingcheck.android.screens.groups.groupListEntries
import com.yehsung.aingcheck.android.screens.groups.groupManageEntries
import com.yehsung.aingcheck.android.screens.games.chess.ChessDestination
import com.yehsung.aingcheck.android.screens.games.gomoku.GomokuDestination
import com.yehsung.aingcheck.android.screens.games.hub.GamesHubGroupRoute
import com.yehsung.aingcheck.android.screens.games.hub.GamesHubRoute
import com.yehsung.aingcheck.android.screens.games.minigame.MiniGameRoute
import com.yehsung.aingcheck.android.screens.games.reversi.ReversiDestination
import com.yehsung.aingcheck.android.screens.games.crossy.CrossyDuelRoute
import com.yehsung.aingcheck.android.screens.games.alkkagi.AlkkagiRoute
import com.yehsung.aingcheck.android.screens.games.bumpsoccer.BumpSoccerRoute
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBumpSoccer
import com.yehsung.aingcheck.android.screens.games.mahjong.MahjongRoute
import com.yehsung.aingcheck.android.screens.games.rummy.RummyRoute
import com.yehsung.aingcheck.android.screens.games.tetris.TetrisDuelRoute
import com.yehsung.aingcheck.android.screens.me.CharacterPickerRouteScreen
import com.yehsung.aingcheck.android.screens.me.FeedbackRouteScreen
import com.yehsung.aingcheck.android.screens.me.GrassDetailRouteScreen
import com.yehsung.aingcheck.android.screens.me.MeDestinations
import com.yehsung.aingcheck.android.screens.me.MeHomeRouteScreen
import com.yehsung.aingcheck.android.screens.me.ProfileRouteScreen
import com.yehsung.aingcheck.android.screens.rankings.RankingsRouteScreen
import com.yehsung.aingcheck.android.widget.rankingsMood
import com.yehsung.aingcheck.android.screens.settings.BlockedPeopleRouteScreen
import com.yehsung.aingcheck.android.screens.groups.InviteSheetEntry
import com.yehsung.aingcheck.android.screens.settings.AppearanceRouteScreen
import com.yehsung.aingcheck.android.screens.settings.NotificationSettingsRouteScreen
import com.yehsung.aingcheck.android.screens.settings.RankVisibilityRouteScreen
import com.yehsung.aingcheck.android.screens.settings.SettingsInnerPages
import com.yehsung.aingcheck.android.screens.settings.SignedInDevicesRouteScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.FocusScheduleScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.WeeklyGoalScreen
import com.yehsung.aingcheck.android.screens.settings.NotificationPrimerRouteScreen
import com.yehsung.aingcheck.android.screens.settings.SettingsRouteScreen
import com.yehsung.aingcheck.android.screens.shop.GachaMachineRoute
import com.yehsung.aingcheck.android.screens.shop.GachaOddsRoute
import com.yehsung.aingcheck.android.screens.shop.MissionsRoute
import com.yehsung.aingcheck.android.screens.shop.ShopRoute
import com.yehsung.aingcheck.android.screens.shop.RubyLedgerRoute
import com.yehsung.aingcheck.android.screens.stage.AingStage
import com.yehsung.aingcheck.core.rules.rummy.RummySeatFace
import com.yehsung.aingcheck.core.stores.me.refreshSantaBossState
import com.yehsung.aingcheck.core.stores.me.santaBossRow
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.core.stores.rummy.RummyPhoneText
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameSafety
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFacts
import com.yehsung.aingcheck.ui.screens.me.MeHomeRules
import com.yehsung.aingcheck.ui.screens.messages.MessagesBlockConfirmSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesReportSheet
import com.yehsung.aingcheck.android.screens.messages.ReportSubject
import com.yehsung.aingcheck.ui.screens.messages.LocalOpenFeedback
import com.yehsung.aingcheck.core.stores.messages.ReportRoute
import com.yehsung.aingcheck.ui.screens.messages.MessagesReportTarget
import com.yehsung.aingcheck.ui.screens.rankings.RankingsPersonDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.rankings.RankingsScreenRules
import com.yehsung.aingcheck.ui.shop.MeCakeGiftReopenRow
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavDestination.Companion.hierarchy
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavGraphBuilder
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.dialog
import androidx.navigation.compose.navigation
import androidx.navigation.toRoute
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.routing.RouteTargets
import com.yehsung.aingcheck.android.screens.messages.BlockConfirmEntry
import com.yehsung.aingcheck.android.screens.messages.ConversationEntry
import com.yehsung.aingcheck.android.screens.messages.MessagesListEntry
import com.yehsung.aingcheck.android.screens.messages.NewConversationSheetEntry
import com.yehsung.aingcheck.android.screens.messages.ReportSheetEntry
import com.yehsung.aingcheck.android.screens.now.NowHomeEntry
import com.yehsung.aingcheck.android.screens.now.TeamGoalSheetEntry
import com.yehsung.aingcheck.android.screens.now.TeamJoinSheetEntry
import com.yehsung.aingcheck.android.screens.now.TeamRosterEntry
import com.yehsung.aingcheck.android.screens.session.PasswordResetEntry
import com.yehsung.aingcheck.android.screens.session.SignUpEntry
import com.yehsung.aingcheck.android.screens.session.SignedOutEntry
import com.yehsung.aingcheck.android.screens.session.W3aScreenDeps
import com.yehsung.aingcheck.android.screens.account.AccountDeletionPlaceholder
import com.yehsung.aingcheck.android.screens.games.ChessPlaceholder
import com.yehsung.aingcheck.android.screens.games.GamesHomePlaceholder
import com.yehsung.aingcheck.android.screens.games.GomokuPlaceholder
import com.yehsung.aingcheck.android.screens.games.MiniGamePlaceholder
import com.yehsung.aingcheck.android.screens.games.RummyPlaceholder
import com.yehsung.aingcheck.android.screens.games.ReversiPlaceholder
import com.yehsung.aingcheck.android.screens.games.CrossyDuelPlaceholder
import com.yehsung.aingcheck.android.screens.games.AlkkagiPlaceholder
import com.yehsung.aingcheck.android.screens.games.MahjongPlaceholder
import com.yehsung.aingcheck.android.screens.games.StakeSheetPlaceholder
import com.yehsung.aingcheck.android.screens.games.TetrisDuelPlaceholder
import com.yehsung.aingcheck.android.screens.me.CharacterPickerPlaceholder
import com.yehsung.aingcheck.android.screens.me.FeedbackPlaceholder
import com.yehsung.aingcheck.android.screens.me.GrassDetailPlaceholder
import com.yehsung.aingcheck.android.screens.me.MeHomePlaceholder
import com.yehsung.aingcheck.android.screens.me.ProfilePlaceholder
import com.yehsung.aingcheck.android.screens.messages.BlockConfirmPlaceholder
import com.yehsung.aingcheck.android.screens.messages.ConversationPlaceholder
import com.yehsung.aingcheck.android.screens.messages.MegaphoneSheetPlaceholder
import com.yehsung.aingcheck.android.screens.messages.MessagesListPlaceholder
import com.yehsung.aingcheck.android.screens.messages.NewConversationSheetPlaceholder
import com.yehsung.aingcheck.android.screens.messages.ReportSheetPlaceholder
import com.yehsung.aingcheck.android.screens.now.NowHomePlaceholder
import com.yehsung.aingcheck.android.screens.now.TeamGoalSheetPlaceholder
import com.yehsung.aingcheck.android.screens.now.TeamJoinSheetPlaceholder
import com.yehsung.aingcheck.android.screens.now.TeamRosterPlaceholder
import com.yehsung.aingcheck.android.screens.rankings.RankingsHomePlaceholder
import com.yehsung.aingcheck.android.screens.session.LoginPlaceholder
import com.yehsung.aingcheck.android.screens.session.PasswordResetPlaceholder
import com.yehsung.aingcheck.android.screens.session.SignUpPlaceholder
import com.yehsung.aingcheck.android.screens.settings.BlockedPeoplePlaceholder
import com.yehsung.aingcheck.android.screens.settings.NotificationPrimerPlaceholder
import com.yehsung.aingcheck.android.screens.settings.SettingsPlaceholder
import com.yehsung.aingcheck.android.screens.shop.GachaMachinePlaceholder
import com.yehsung.aingcheck.android.screens.shop.GachaOddsSheetPlaceholder
import com.yehsung.aingcheck.android.screens.shop.ShopPlaceholder
import com.yehsung.aingcheck.android.screens.shop.RubyLedgerPlaceholder
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding

/** 로그인 뒤 탭 다섯(시작 = 지금). [screens] 가 있으면 W3-a 화면(지금 · 메시지)을, 없으면 자리표시를 그린다. */
@Composable
fun TabsNavHost(
    navController: NavHostController,
    modifier: Modifier = Modifier,
    shellBars: PaddingValues = NoShellBars,
    // 판 상태(셸이 탭 막대 숨김에 쓰는 같은 값) — 판일 때만 막대 뒤까지 그리는 목적지(ShellSystemBarRules — 1:1 언덕 판)가 읽는다.
    shellPlay: ShellTabBarRules.Play = ShellTabBarRules.Play(),
    screens: W3aScreenDeps? = null,
    app: AppScreens? = null,
    onTabBarHidden: (Boolean) -> Unit = {},
) {
    val open: (Any) -> Unit = { navController.navigate(it) }
    val back: () -> Unit = { navController.popBackStack() }
    val toMessagesList: () -> Unit = { navController.popBackStack(Dest.MessagesList, inclusive = false) }
    val openRoute: (AingRoute) -> Unit = { ShellNavigator(navController).open(it) }
    // 〔판 10 · WP-10〕 게임 탭 대결 순위 [전체 | 내 그룹] 의 재료(순위 스위치 한 벌 — 순위 탭 스토어 것). 없으면(자리표시 조립) 칸을 그리지 않는다.
    // 〔판 10 · WP-17〕 정지된 계정의 신고 시트 [제보하기] → 나 탭 제보(LocalOpenFeedback — 세 신고 시트가 읽는다).
    val openFeedback: () -> Unit = { openRoute(AingRoute.Feedback(null)) }
    // 〔다음 판 · 프로필 12-05〕 프로필 시트 재료 한 벌(이동 람다는 navController 가 있는 여기서 한 번 만든다 — 인계 3절 '배선').
    // [메시지 보내기]는 다른 탭(지금 · 명단 · 그룹원 · 순위)에서 메시지 탭을 뿌리부터, 메시지 탭 안 대화방은 [chatNav] 가 그 위에 쌓기로 바꾼다.
    // [내 프로필 고치기]는 나 탭 '프로필' 화면(나 탭 '내 그룹' 줄과 같은 탭 옮겨 쌓기 · 폰 라우터 고른 탭도 함께).
    val profile: PersonProfileDeps? = remember(app, navController) {
        app?.let { a ->
            val p = a.phone
            PersonProfileDeps(
                messages = p.messages,
                groups = a.groups,
                openConversation = { peer -> AingRoute.safeId(peer)?.let { id -> openRoute(AingRoute.Message(id)) } },
                openMyProfile = {
                    ShellNavigator(navController).openInTab(AingTab.ME, Dest.Profile)
                    p.tabDidChange(RouteTargets.tab(AingTab.ME))
                },
                stage = { spec, m -> AingStage(spec.characterId, spec.mood, m, artSize = spec.artSize, floor = spec.floor) },
                now = p.now,
                rankings = p.rankings,
                teamChat = p.teamChat,
            )
        }
    }
    CompositionLocalProvider(
        LocalShellBars provides shellBars, LocalShellPlay provides shellPlay, LocalDuelRankScope provides app?.let { it.phone.rankings.switches }, LocalOpenFeedback provides openFeedback,
    ) {
    NavHost(navController, startDestination = Dest.NowGraph, modifier = modifier) {
        val w3a = screens ?: app?.w3a
        // [전체 보기]: 빠르게 두 번 눌러도 명단은 한 장만 쌓인다 — 두 장이면 뒤로를 두 번 눌러야 한다(Swift `NowStore.openTeamRoster`).
        val openFromNow: (Any) -> Unit = { d -> if (d is Dest.TeamRoster) navController.navigate(d) { launchSingleTop = true } else open(d) }
        // 〔판 10 · WP-03〕 그룹 목적지는 지금 탭(목록 · 상세 · 관리)과 메시지 탭(대화방) 그래프 안에 둔다 — B안 입구 자리.
        val groupNav = GroupNavDeps(app, if (w3a == null) open else openFromNow, back, profile)
        if (w3a == null) nowGraph(open, groupNav) else nowGraph(w3a, openFromNow, back, openRoute, groupNav)
        val chatNav = GroupNavDeps(app, open, back, profile?.withConversation { peer -> AingRoute.safeId(peer)?.let { id -> open(Dest.Conversation(id)) } })
        if (w3a == null) messagesGraph(open, chatNav) else messagesGraph(w3a, open, back, toMessagesList, chatNav)
        if (app == null) {
            rankingsGraph()
            gamesGraph(open)
            meGraph(open)
            dialog<Dest.NotificationPrimerSheet> { NotificationPrimerPlaceholder() }
        } else {
            // 7차 조립(K11): 순위 · 게임 · 나 탭과 설명 시트를 화면 갈래 진입 함수로(assembly-all §1).
            val navigator = ShellNavigator(navController)
            rankingsGraph(app, openRoute, profile)
            gamesGraph(app, navController, navigator, open, onTabBarHidden)
            meGraph(app, navController, open)
            dialog<Dest.NotificationPrimerSheet> {
                NotificationPrimerRouteScreen(app.primerContent(com.yehsung.aingcheck.ui.components.LocalGroupWording.current), app.primerPort)
                DisposableEffect(Unit) { onDispose { app.phone.push.primerDidDisappear() } } // 끌어내림 · 뒤로가기 포함
            }
        }
    }
    }
}

internal val NoShellBars = PaddingValues(0.dp)

/** 셸(Scaffold)이 내려 준 시스템 막대 · 탭 막대 몫 여백. [shellScreen] 만 읽는다. */
internal val LocalShellBars = compositionLocalOf { NoShellBars }

/** 막대 뒤로 지나가는 탭 화면 목록의 끝 여백(셸이 준다 — ShellTabBarLayout.contentBottom). 그 밖의 화면은 읽지 않는다. */
internal val LocalShellContentBottom = compositionLocalOf { 24.dp }

/** 셸의 판 상태(탭 막대 숨김과 같은 값). [shellScreen] 이 판 상태에 따라 막대 뒤까지 그리는 목적지를 가를 때 읽는다. */
internal val LocalShellPlay = compositionLocalOf { ShellTabBarRules.Play() }

/**
 * 탭 목적지 한 칸 — 셸 여백을 **NavHost 가 아니라 화면마다** 입힌다. NavHost 한 벌에 입히면 여백이 꼭대기 목적지 기준으로 즉시 바뀌어,
 * 뽑기 진입 · 종료 페이드(기본 700ms) 동안 나가는 화면이 상태 바 높이만큼 튄다(ShellBarsTransitionTest). 막대 뒤까지 그리는 목적지([ShellSystemBarRules])만 여백을 안 받는다.
 */
internal inline fun <reified T : Any> NavGraphBuilder.shellScreen(
    noinline content: @Composable AnimatedContentScope.(NavBackStackEntry) -> Unit,
) = composable<T> { entry ->
    val shell = LocalShellBars.current
    val bars = when {
        ShellSystemBarRules.drawsBehindSystemBars(entry.destination, LocalShellPlay.current) -> NoShellBars
        // 〔새 디자인 C13〕 목록이 떠 있는 탭 막대 뒤로 지나가는 화면 — 아래 여백은 목록이 contentPadding(LocalShellContentBottom)으로 받는다.
        ShellTabBarRules.scrollsBehindTabBar(entry.destination) -> PaddingValues(
            start = shell.calculateStartPadding(LocalLayoutDirection.current),
            top = shell.calculateTopPadding(),
            end = shell.calculateEndPadding(LocalLayoutDirection.current),
        )
        else -> shell
    }
    // 〔판 20〕 입힌 여백을 알린다 — 안쪽 `imePadding` 이 이미 비운 아래 자리를 자판 높이에서 뺀다(안 알리면 입력칸이 자판에서 그만큼 더 뜬다).
    Box(Modifier.fillMaxSize().padding(bars).consumeWindowInsets(bars)) { content(entry) }
}

/**
 * 로그인 전 단계(로그인 · 가입 · 재설정). [screens] 가 있으면 W3-a 로그인 흐름 — 로그인 화면이 가입 · 인증코드 · 재설정을 자기 스택에 쌓는다
 * (쳐 둔 이메일을 들고 가야 해서 — SignedOutEntry). Dest.SignUp · PasswordReset 은 딥링크·데모로 바로 열 때만 쓴다.
 */
@Composable
fun SessionNavHost(
    navController: NavHostController,
    modifier: Modifier = Modifier,
    screens: W3aScreenDeps? = null,
    // 〔판 10 · WP-13〕 로그인 전에 받은 초대 링크의 코드(앱 모델 pendingInviteCode) — 가입 초대 칸에 채운다 · 가입이 그 칸으로 합류해 보면 [onInviteUsed].
    inviteCode: String? = null,
    onInviteUsed: () -> Unit = {},
) {
    val open: (Any) -> Unit = { navController.navigate(it) }
    NavHost(navController, startDestination = Dest.SessionGraph, modifier = modifier) {
        navigation<Dest.SessionGraph>(startDestination = Dest.Login) {
            composable<Dest.Login> {
                if (screens == null) LoginPlaceholder(open) else SignedOutEntry(screens.session, inviteCode = inviteCode, onInviteUsed = onInviteUsed)
            }
            composable<Dest.SignUp> {
                if (screens == null) SignUpPlaceholder() else SignUpEntry(screens.session, confirmEmail = null, inviteCode = inviteCode, onInviteUsed = onInviteUsed)
            }
            composable<Dest.PasswordReset> {
                if (screens == null) PasswordResetPlaceholder() else PasswordResetEntry(screens.session, screens.session.storedEmail ?: "")
            }
        }
    }
}

private fun NavGraphBuilder.nowGraph(open: (Any) -> Unit, groups: GroupNavDeps) =
    navigation<Dest.NowGraph>(startDestination = Dest.NowHome) {
        shellScreen<Dest.NowHome> { NowHomePlaceholder(open) }
        dialog<Dest.TeamGoalSheet> { TeamGoalSheetPlaceholder() }
        dialog<Dest.TeamJoinSheet> { TeamJoinSheetPlaceholder() }
        shellScreen<Dest.TeamRoster> { TeamRosterPlaceholder() }
        groupListEntries(groups) // 〔WP-03〕 WP-07 몫
        groupManageEntries(groups) // 〔WP-03〕 WP-08 몫
    }

private fun NavGraphBuilder.nowGraph(
    screens: W3aScreenDeps,
    open: (Any) -> Unit,
    back: () -> Unit,
    openRoute: (AingRoute) -> Unit,
    groups: GroupNavDeps,
) =
    navigation<Dest.NowGraph>(startDestination = Dest.NowHome) {
        shellScreen<Dest.NowHome> {
            // 〔판 10 · 합친 뒤〕 그룹 한 줄 알림 · 카드 [대화방 n] 은 앱 조립의 그룹 · 대화방 스토어(셸 시험 · W3-a 만이면 없음).
            NowHomeEntry(
                screens.now, screens.nowWork, screens.characterID(), open, openRoute, groups = groups.app?.groups, teamChat = groups.app?.phone?.teamChat,
                focus = screens.messages, // 〔WP-17 검토〕 제목 오른쪽 위 [집중](layout-B)
                personProfile = groups.profile, // 〔프로필 12-05〕 근무 중 같은 그룹 줄 → 프로필
            )
        }
        dialog<Dest.TeamGoalSheet> { TeamGoalSheetEntry(screens.now, back) }
        dialog<Dest.TeamJoinSheet> { TeamJoinSheetEntry(screens.now, back) }
        shellScreen<Dest.TeamRoster> { TeamRosterEntry(screens.now, back, groups.profile) }
        groupListEntries(groups) // 〔WP-03〕 WP-07 몫
        groupManageEntries(groups) // 〔WP-03〕 WP-08 몫
    }

private fun NavGraphBuilder.messagesGraph(screens: W3aScreenDeps, open: (Any) -> Unit, back: () -> Unit, toList: () -> Unit, groups: GroupNavDeps) =
    navigation<Dest.MessagesGraph>(startDestination = Dest.MessagesList) {
        shellScreen<Dest.MessagesList> { MessagesListEntry(screens.messages, open, teamChat = groups.app?.phone?.teamChat, groups = groups.app?.groups, rubyBalance = { screens.rubyBalance() }) } // 〔WP-12〕 맨 위 대화방 절
        shellScreen<Dest.Conversation> { ConversationEntry(screens.messages, it.toRoute<Dest.Conversation>().peerId, back, toList, profile = groups.profile) }
        dialog<Dest.NewConversationSheet> { NewConversationSheetEntry(screens.messages, open, back) }
        // 〔판 15 · #d_okUkxdWNd3VK〕 확성기 쓰기 창은 목록이 아래 시트로 띄운다(MessagesListEntry · MegaphoneSheetHost) — 내비 dialog(가운데 창)를 걷었다.
        dialog<Dest.ReportSheet> {
            val d = it.toRoute<Dest.ReportSheet>()
            ReportSheetEntry(screens.messages, d.subjectId, back, toList, ReportSubject.route(d.kind, d.ref, d.teamId)) // 〔WP-17〕 넓힌 대상
        }
        dialog<Dest.BlockConfirm> { BlockConfirmEntry(screens.messages, it.toRoute<Dest.BlockConfirm>().peerId, back, toList) }
        teamChatEntries(groups) // 〔WP-03〕 WP-12 몫
    }

private fun NavGraphBuilder.messagesGraph(open: (Any) -> Unit, groups: GroupNavDeps) =
    navigation<Dest.MessagesGraph>(startDestination = Dest.MessagesList) {
        shellScreen<Dest.MessagesList> { MessagesListPlaceholder(open) }
        shellScreen<Dest.Conversation> { ConversationPlaceholder(it.toRoute<Dest.Conversation>().peerId, open) }
        dialog<Dest.NewConversationSheet> { NewConversationSheetPlaceholder() }
        dialog<Dest.MegaphoneSheet> { MegaphoneSheetPlaceholder() }
        dialog<Dest.ReportSheet> { ReportSheetPlaceholder(it.toRoute<Dest.ReportSheet>().subjectId) }
        dialog<Dest.BlockConfirm> { BlockConfirmPlaceholder(it.toRoute<Dest.BlockConfirm>().peerId) }
        teamChatEntries(groups) // 〔WP-03〕 WP-12 몫
    }

// ---------- 〔판 10 · WP-03〕 그룹 목적지 뼈대 — 등록 자리만 여기, 몸통은 WP 별 파일(GroupListEntries · GroupManageEntries · TeamChatEntries) ----------

/**
 * 그룹 화면 진입 함수가 받는 것. [app] 이 null 이면 셸 시험(자리표시만 — 스토어 없음).
 * 〔프로필 12-05〕 [profile] = 사람을 누르면 뜨는 프로필 시트 재료(그래프마다 [메시지 보내기] 길이 다르다 — TabsNavHost 가 만든다). null 이면 누름 없음.
 */
class GroupNavDeps(val app: AppScreens?, val open: (Any) -> Unit, val back: () -> Unit, val profile: PersonProfileDeps? = null)

// ---------- 〔WP-03〕 그룹 목적지 뼈대 끝 ----------

private fun NavGraphBuilder.rankingsGraph() =
    navigation<Dest.RankingsGraph>(startDestination = Dest.RankingsHome()) {
        shellScreen<Dest.RankingsHome> { RankingsHomePlaceholder(it.toRoute<Dest.RankingsHome>().board) }
    }

private fun NavGraphBuilder.gamesGraph(open: (Any) -> Unit) =
    navigation<Dest.GamesGraph>(startDestination = Dest.GamesHome) {
        shellScreen<Dest.GamesHome> { GamesHomePlaceholder(open) }
        shellScreen<Dest.MiniGame> { MiniGamePlaceholder(it.toRoute<Dest.MiniGame>().game) }
        shellScreen<Dest.Gomoku> { GomokuPlaceholder(it.toRoute<Dest.Gomoku>(), open) }
        shellScreen<Dest.Chess> { ChessPlaceholder(it.toRoute<Dest.Chess>(), open) }
        shellScreen<Dest.TetrisDuel> { TetrisDuelPlaceholder(open) }
        shellScreen<Dest.Rummy> { RummyPlaceholder() }
        shellScreen<Dest.Reversi> { ReversiPlaceholder() }
        shellScreen<Dest.CrossyDuel> { CrossyDuelPlaceholder() }
        shellScreen<Dest.Alkkagi> { AlkkagiPlaceholder() }
        shellScreen<Dest.Mahjong> { MahjongPlaceholder() }
        shellScreen<Dest.Tug> { com.yehsung.aingcheck.android.screens.games.TugPlaceholder() }
        shellScreen<Dest.Yut> { com.yehsung.aingcheck.android.screens.games.YutPlaceholder() }
        shellScreen<Dest.HillDuel> { com.yehsung.aingcheck.android.screens.games.HillDuelPlaceholder() }
        if (shipsBumpSoccer()) shellScreen<Dest.BumpSoccer> { com.yehsung.aingcheck.android.screens.games.BumpSoccerPlaceholder() }
        if (shipsSoloTank()) shellScreen<Dest.Tank> { com.yehsung.aingcheck.android.screens.games.TankPlaceholder() }
        shellScreen<Dest.TankDuel> { com.yehsung.aingcheck.android.screens.games.TankDuelPlaceholder() }
        dialog<Dest.StakeSheet> { StakeSheetPlaceholder(it.toRoute<Dest.StakeSheet>().game) }
    }

private fun NavGraphBuilder.meGraph(open: (Any) -> Unit) =
    navigation<Dest.MeGraph>(startDestination = Dest.MeHome) {
        shellScreen<Dest.MeHome> { MeHomePlaceholder(open) }
        shellScreen<Dest.Shop> { ShopPlaceholder(open) }
        shellScreen<Dest.RubyLedger> { RubyLedgerPlaceholder() }
        dialog<Dest.GachaOddsSheet> { GachaOddsSheetPlaceholder() }
        shellScreen<Dest.GachaMachine> { GachaMachinePlaceholder() }
        shellScreen<Dest.CharacterPicker> { CharacterPickerPlaceholder() }
        shellScreen<Dest.Profile> { ProfilePlaceholder() }
        shellScreen<Dest.Feedback> { FeedbackPlaceholder(it.toRoute<Dest.Feedback>().reportId) }
        shellScreen<Dest.Settings> { SettingsPlaceholder(open) }
        shellScreen<Dest.BlockedPeople> { BlockedPeoplePlaceholder() }
        shellScreen<Dest.AccountDeletion> { AccountDeletionPlaceholder() }
        shellScreen<Dest.GrassDetail> { GrassDetailPlaceholder(it.toRoute<Dest.GrassDetail>().axis) }
    }

// ---------- 7차 조립(K11) — 순위(W3-b) · 게임(W4-a · W4-b) · 나(W3-b · W4-c · W5-c) ----------

private fun NavGraphBuilder.rankingsGraph(app: AppScreens, openRoute: (AingRoute) -> Unit, profile: PersonProfileDeps? = null) =
    navigation<Dest.RankingsGraph>(startDestination = Dest.RankingsHome()) {
        shellScreen<Dest.RankingsHome> {
            val p = app.phone
            val snapshot = p.widgets.current
            val me = RankingsScreenRules.myFace(
                meEquippedLoaded = p.me.equippedLoaded,
                meEquippedCharacterID = p.me.equippedServerID,
                snapshotCharacterID = snapshot?.characterID,
                nowCard = p.now.myCard(p.environment.clock.now()),
                snapshotMood = snapshot?.rankingsMood(),
            )
            // 〔다듬기 3〕 사람별 순위 줄 → 사람 시트: [메시지 보내기]는 메시지 탭의 그 사람 대화로(셸 라우트 — 탭별 스택에 쌓는다).
            // 〔프로필 12-05〕 프로필 재료가 있으면 옛 사람 시트 대신 프로필 시트(내 줄도 열린다).
            // 〔새 디자인 3단계 §1-6〕 사람 줄 근무 상태 = 지금 탭이 이미 받은 같은 그룹 명단(다른 그룹이면 상태 없이).
            val person = remember(p.messages, profile, p.now) {
                RankingsPersonDeps(
                    p.messages, profile,
                    presence = { team -> if (p.now.boardGroupID == team) p.now.teamRoster(p.environment.clock.now()) else null },
                ) { peer -> AingRoute.safeId(peer)?.let { id -> openRoute(AingRoute.Message(id)) } }
            }
            RankingsRouteScreen(store = p.rankings, boardArg = it.toRoute<Dest.RankingsHome>().board, me = me, person = person)
        }
    }

/** 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 셸이 칸 재료 · 화면 자리를 거두는 두 게임(스위치는 GamesTakedown 한 곳). */
internal val tankHidden: Boolean get() = com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown.hidesSolo(com.yehsung.aingcheck.core.rules.minigame.tank.TankGroupBlock.key)
internal val bumpSoccerHidden: Boolean get() = com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown.hides(com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys.bumpSoccer)

private fun NavGraphBuilder.gamesGraph(
    app: AppScreens,
    nav: NavHostController,
    navigator: ShellNavigator,
    open: (Any) -> Unit,
    onTabBarHidden: (Boolean) -> Unit,
) = navigation<Dest.GamesGraph>(startDestination = Dest.GamesHome) {
    val p = app.phone
    // 대국 화면은 두 겹 쌓지 않는다(W4-a §1 끝 — 알림 · 딥링크 · 허브 카드 모두).
    val openGame: (Any) -> Unit = { d -> if (d is Dest.Gomoku || d is Dest.Chess || d is Dest.Reversi) nav.navigate(d) { launchSingleTop = true } else open(d) }
    // 박치기 축구 · 탱크 칸 재료(폰만) — 게임 고르기 첫 화면 · 무리 격자가 같은 한 벌을 본다.
    // 1:1 칩(받은 신청 N건 · 대국 중)은 서버 문이 열렸을 때만(GamesHubBumpSoccer.duelChip — 닫히면 배지와 같이 숨는다).
    // 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 내린 게임(GamesTakedown)이면 재료를 주지 않는다 — 칸이 서지 않고 탱크 오늘 순위도 받지 않는다.
    // 두 게임은 내는 앱에 싣지 않는다 — 칸 재료 · 화면 자리를 만드는 곳마다 shipsBumpSoccer() · shipsSoloTank() 로 바로 묻는다.
    val bumpSoccerTile = if (shipsBumpSoccer()) {
        GamesHubBumpSoccer(chip = { GamesHubBumpSoccer.duelChip(p.games) }).takeUnless { bumpSoccerHidden }
    } else {
        null
    }
    // 칸 딱지 = 오늘 순위표 내 줄('1위 · 13번째 판 · 1:23.4' — 아이폰과 같은 글) · 게임 고르기를 열 때 받는다(SoloTankParts.refreshHubBoard).
    val tankTile = if (shipsSoloTank()) {
        com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTank(
            todayRank = { app.soloTank?.hubBoard?.myRank(p.session.userID) },
            todayBest = { app.soloTank?.hubBoard?.myTodayBest(p.session.userID) },
            refresh = { app.soloTank?.refreshHubBoard() },
        ).takeUnless { tankHidden }
    } else {
        null
    }
    // 〔12-23 · 대표 #d_V4bzaYoVdSR2〕 게임 고르기 맨 위 산타 카드 — 미션 화면 산타 줄과 같은 값 · 같은 목적지.
    val santaCard = com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubSanta(
        row = { p.me.santaBossRow },
        readIfUnknown = { if (p.me.santaBossState == null) p.me.refreshSantaBossState() },
        open = { nav.navigate(Dest.SantaBoss) { launchSingleTop = true } },
    )
    shellScreen<Dest.GamesHome> {
        // 〔B9〕 받은 칸 그림(없으면 앱 안 그림) — 게임 고르기 · 무리 격자가 같은 한 벌을 본다.
        androidx.compose.runtime.CompositionLocalProvider(com.yehsung.aingcheck.ui.games.minigame.hub.LocalGamesHubArt provides app.hubArt) { GamesHubRoute(
            store = p.games,
            facts = remember { GamesHubBoardFacts.of(p.gomoku, p.chess) },
            now = { p.environment.clock.now() },
            open = openGame,
            onOpenShop = { open(Dest.Shop) },
            bumpSoccer = bumpSoccerTile,
            tank = tankTile,
            santa = santaCard,
        ) }
    }
    shellScreen<Dest.GamesGroup> {
        androidx.compose.runtime.CompositionLocalProvider(com.yehsung.aingcheck.ui.games.minigame.hub.LocalGamesHubArt provides app.hubArt) { GamesHubGroupRoute(
            store = p.games,
            facts = remember { GamesHubBoardFacts.of(p.gomoku, p.chess) },
            group = it.toRoute<Dest.GamesGroup>().group,
            now = { p.environment.clock.now() },
            open = openGame,
            onBack = { nav.popBackStack() },
            bumpSoccer = bumpSoccerTile,
            tank = tankTile,
        ) }
    }
    if (shipsSoloTank()) shellScreen<Dest.Tank> {
        // 〔12-12 내림〕 내린 게임이면 화면을 세우지 않고 곧바로 물러난다(칸이 없는 게임을 다른 길로 열지 않게 — HillDuelRoute 가 스토어 없음에 하는 일과 같다).
        val solo = app.soloTank
        if (tankHidden || solo == null) {
            androidx.compose.runtime.LaunchedEffect(Unit) { nav.popBackStack() }
            return@shellScreen
        }
        // 아래 줄 서버 순위(minigame_board 'tank') — 미니게임 허브와 같은 문맥 · 같은 받기. 계정이 바뀌면 새로(화면을 열 때마다 받는다).
        val myID = p.session.userID
        val tankBoard = remember(myID) { com.yehsung.aingcheck.core.stores.tank.TankBoardModel.of(p.games.miniGames.context) }
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.tank)) {
            com.yehsung.aingcheck.android.screens.games.tank.TankRoute(
                model = solo.play,
                art = app.tankArt,
                onBack = { nav.popBackStack() },
                onTabBarHidden = onTabBarHidden,
                board = tankBoard,
                recorder = solo.recorder,
                myUserID = myID,
                isPublic = p.games.miniGames.isPublic,
            )
        }
    }
    shellScreen<Dest.MiniGame> {
        // 길건너 · 모르는 글자 → onBack(§8-18 7 — 화면 없음).
        // 링크 글자(timing)가 아니라 엔진 종류의 원값(timing_bar)이 스위치 키다 — 단 언덕은 hill_head(12-25 · GameSwitchKeys.forMiniGame).
        val miniKey = com.yehsung.aingcheck.android.routing.AingMiniGame.fromRaw(it.toRoute<Dest.MiniGame>().game)?.let { g ->
            com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.forMiniGame(RouteTargets.miniGame(g).rawValue)
        }
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(miniKey != null && p.games.isSwitchedOff(miniKey)) {
            MiniGameRoute(store = p.games, game = it.toRoute<Dest.MiniGame>().game, myUserID = p.session.userID, onBack = { nav.popBackStack() })
        }
    }
    shellScreen<Dest.Gomoku> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.gomoku)) {
            GomokuDestination(
                dest = it.toRoute<Dest.Gomoku>(),
                games = p.games,
                gomoku = p.gomoku,
                me = app.boardGameMe(),
                onLeave = { nav.popBackStack() },
                safety = BoardGameSafety(
                    block = { peerID -> p.messages.blockPeer(peerID) }, // 확인 덮개를 지난 뒤에만 불린다
                    reportSheet = { target, onSent, onClose ->
                        // 〔판 10 · WP-17〕 그 판(matchID)을 넓힌 대상으로 싣는다 — group 이면 report_target('duel_match', p_ref=판 id), legacy 는 사람 신고 그대로.
                        MessagesReportSheet(
                            p.messages, MessagesReportTarget(target.peerID, target.peerName, route = target.matchID?.let(ReportRoute::duelMatch)), onSent, onClose,
                        )
                    },
                    blockConfirmSheet = { peerName, onConfirm, onClose -> MessagesBlockConfirmSheet(peerName, onConfirm, onClose) },
                ),
                onTabBarHidden = onTabBarHidden,
            )
        }
    }
    shellScreen<Dest.Chess> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.chess)) {
            ChessDestination(
                dest = it.toRoute<Dest.Chess>(),
                games = p.games,
                chess = p.chess,
                me = app.boardGameMe(),
                onLeave = { nav.popBackStack() },
                onTabBarHidden = onTabBarHidden,
            )
        }
    }
    shellScreen<Dest.TetrisDuel> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.tetrisDuel)) {
            TetrisDuelRoute(
                store = p.games,
                lifecycle = app.lifecycle,
                myUserID = p.session.userID,
                meName = p.me.displayName,
                onBack = { nav.popBackStack() },
                // 결과 덮개의 내 캐릭터 — 오목 · 체스와 같은 착용값(BoardGameMeRule).
                meCharacterID = app.boardGameMe().characterID,
            )
        }
    }
    shellScreen<Dest.Rummy> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.rummy)) {
            RummyRoute(
                store = p.games,
                art = app.rummyArt,
                myUserID = p.session.userID,
                me = RummySeatFace(name = p.me.displayName ?: RummyPhoneText.me, avatarUrl = p.me.avatarURL?.toString(), characterId = p.me.equippedServerID),
                onLeave = { nav.popBackStack() },
            )
        }
    }
    shellScreen<Dest.Alkkagi> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.alkkagi)) {
            AlkkagiRoute(store = p.games, myUserID = p.session.userID, myName = p.me.displayName, onBack = { nav.popBackStack() }, myCharacterID = p.me.equippedServerID, onTabBarHidden = onTabBarHidden)
        }
    }
    shellScreen<Dest.Mahjong> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.mahjong)) {
            MahjongRoute(store = p.games, myName = p.me.displayName, myCharacter = p.me.equippedServerID, onBack = { nav.popBackStack() }, myUserID = p.session.userID)
        }
    }
    shellScreen<Dest.Tug> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.tug)) {
            com.yehsung.aingcheck.android.screens.games.tug.TugRoute(store = p.games, myUserID = p.session.userID, onBack = { nav.popBackStack() }, art = app.yutTugArt)
        }
    }
    shellScreen<Dest.Yut> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.yut)) {
            com.yehsung.aingcheck.android.screens.games.yut.YutRoute(store = p.games, myUserID = p.session.userID, onBack = { nav.popBackStack() }, art = app.yutTugArt)
        }
    }
    shellScreen<Dest.CrossyDuel> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.crossyDuel)) {
            CrossyDuelRoute(
                store = p.games,
                myUserID = p.session.userID,
                onBack = { nav.popBackStack() },
                meCharacterID = app.boardGameMe().characterID,
            )
        }
    }
    shellScreen<Dest.HillDuel> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.hillDuel)) {
            com.yehsung.aingcheck.android.screens.games.hillduel.HillDuelRoute(
                store = p.games,
                myUserID = p.session.userID,
                onBack = { nav.popBackStack() },
            )
        }
    }
    if (shipsBumpSoccer()) shellScreen<Dest.BumpSoccer> {
        // 〔12-12 내림〕 연습 판(컴퓨터와)도 같은 화면이라 함께 숨는다 — 닿으면 곧바로 물러난다(1:1 스토어는 AndroidAppConfig 가 만들지 않는다).
        val soccer = app.bumpSoccer
        if (bumpSoccerHidden || soccer == null) {
            androidx.compose.runtime.LaunchedEffect(Unit) { nav.popBackStack() }
            return@shellScreen
        }
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.bumpSoccer)) {
            BumpSoccerRoute(
                model = soccer.practice,
                art = soccer.art,
                onBack = { nav.popBackStack() },
                onTabBarHidden = onTabBarHidden,
                // 1:1(12-08) — 게임 탭 스토어의 박치기 축구 1:1(떼어 내기 깃발 끔이면 null → 연습만).
                games = p.games,
            )
        }
    }
    shellScreen<Dest.TankDuel> {
        // 아잉 탱크 1:1(12-18). 서버 스위치 `tank_duel` 이 꺼지면 새 판 문이 닫힌다(흐르는 판은 끝까지 — GamesNewRoundsGate).
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.tankDuel)) {
            com.yehsung.aingcheck.android.screens.games.tankduel.TankDuelRoute(
                games = p.games,
                art = app.tankArt,
                onBack = { nav.popBackStack() },
                onTabBarHidden = onTabBarHidden,
                myUserID = p.session.userID,
                myCharacterID = { p.me.equippedServerID },
            )
        }
    }
    shellScreen<Dest.Reversi> {
        com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.reversi)) {
            ReversiDestination(
                games = p.games,
                me = app.boardGameMe(),
                onLeave = { nav.popBackStack() },
                onTabBarHidden = onTabBarHidden,
            )
        }
    }
    dialog<Dest.StakeSheet> { StakeSheetPlaceholder(it.toRoute<Dest.StakeSheet>().game) }
}

private fun NavGraphBuilder.meGraph(app: AppScreens, nav: NavHostController, open: (Any) -> Unit) =
    navigation<Dest.MeGraph>(startDestination = Dest.MeHome) {
        val p = app.phone
        val back: () -> Unit = { nav.popBackStack() }
        val navigator = ShellNavigator(nav)
        shellScreen<Dest.MeHome> {
            MeHomeRouteScreen(
                store = p.me,
                presence = MeHomeRules.presence(p.now.myCard(p.environment.clock.now())),
                // 〔WP-03〕 다른 탭에 사는 목적지('내 그룹' → 지금 탭)는 그 탭으로 옮겨 쌓는다(MeDestinations.open).
                open = { d -> MeDestinations.open(d, open, navigator) { tab -> p.tabDidChange(RouteTargets.tab(tab)) } },
                // 〔새 디자인 2단계 · C18〕 무대 칸(나 탭 170 — 카드 뒤에 선다 · 발밑 빛 · 그림자 없음) — 크기는 MeStageSpec 이 modifier 에 이미 걸었다.
                stage = { spec, m -> AingStage(spec.characterId, spec.mood, m, artSize = spec.artSize, floor = spec.floor, shadow = spec.shadow) },
                cakeGiftRow = { MeCakeGiftReopenRow(p.me) },
                groups = app.groups, // 〔WP-03〕 '내 그룹' 줄
            )
        }
        shellScreen<Dest.Shop> { ShopRoute(p.me, onBack = back, onOpenMachine = { open(Dest.GachaMachine) }, onOpenLedger = { open(Dest.RubyLedger) }, onPlaySanta = { nav.navigate(Dest.SantaBoss) { launchSingleTop = true } }) }
        shellScreen<Dest.RubyLedger> { RubyLedgerRoute(p.me, back) }
        dialog<Dest.GachaOddsSheet>(dialogProperties = DialogProperties(usePlatformDefaultWidth = false)) { GachaOddsRoute(p.me, back) }
        shellScreen<Dest.GachaMachine> { GachaMachineRoute(p.me, back) }
        // 〔12-21〕 산타 보스전 판 화면 — 미션 화면 산타 줄의 [도전]. 방향은 게임 탭 스토어의 답 하나(isSantaBossScreenVisible → 가로).
        shellScreen<Dest.SantaBoss> { com.yehsung.aingcheck.android.screens.games.santa.SantaBossRoute(p.me, p.games, back) }
        shellScreen<Dest.CharacterPicker> {
            // W3-b 고르기 화면 한 벌에 W4-c 상점 · 뽑기 단추를 넘긴다(겹치는 목적지 하나로). 머리 그림 = W5-c 무대(92 · 발밑 빛 회색).
            CharacterPickerRouteScreen(
                store = p.me,
                openShop = { open(Dest.Shop) },
                openGachaMachine = { open(Dest.GachaMachine) },
                // 〔새 디자인 2단계 · SCREENS §5 캐릭터 바꾸기〕 발밑 빛 · 그림자 없앰(무대 C18 과 같은 결).
                hero = { spec, m -> AingStage(spec.characterId, null, m, artSize = spec.artSize, floor = false, shadow = false) },
                onBack = back, // 〔새 디자인 2단계 · C12〕 하위 머리줄
            )
        }
        shellScreen<Dest.Profile> { ProfileRouteScreen(p.me, openCharacters = { open(Dest.CharacterPicker) }, onBack = back) }
        shellScreen<Dest.Feedback> { FeedbackRouteScreen(p.me, onBack = back) }
        shellScreen<Dest.Settings> {
            SettingsRouteScreen(
                store = p.me,
                appearance = app.appearance,
                push = app.pushPrefsSaves,
                prefs = app.prefs,
                openBlockedPeople = { open(Dest.BlockedPeople) },
                openAccountDeletion = { open(Dest.AccountDeletion) },
                messages = p.messages, // 〔WP-17〕 '집중 모드' 스위치
                openSignedInDevices = { open(Dest.SignedInDevices) },
                openWeeklyGoal = { open(Dest.WeeklyGoal) },
                openFocusSchedule = { open(Dest.FocusSchedule) },
                inner = SettingsInnerPages(
                    notifications = { open(Dest.NotificationSettings) },
                    rankVisibility = { open(Dest.RankVisibility) },
                    appearance = { open(Dest.AppearanceSettings) },
                    invite = { open(Dest.SettingsInvite(it)) },
                ),
                signOutGuard = SignOutGuards.of(p),
                onBack = back, // 〔판 20〕 제목과 뒤로가 없던 설정 · 그 아래 네 화면(차단한 사람 · 로그인한 기기 · 주간 목표 · 집중 모드 예약)
            )
        }
        shellScreen<Dest.NotificationSettings> { NotificationSettingsRouteScreen(p.me, app.pushPrefsSaves, app.prefs, onBack = back) }
        shellScreen<Dest.RankVisibility> { RankVisibilityRouteScreen(p.me, onBack = back) }
        shellScreen<Dest.AppearanceSettings> { AppearanceRouteScreen(app.appearance, onBack = back) }
        dialog<Dest.SettingsInvite> { InviteSheetEntry(app.groups, it.toRoute<Dest.SettingsInvite>().teamId, it, back) }
        shellScreen<Dest.BlockedPeople> { BlockedPeopleRouteScreen(p.messages, onBack = back) }
        shellScreen<Dest.SignedInDevices> { SignedInDevicesRouteScreen(p.me, signOutGuard = SignOutGuards.of(p), onBack = back) }
        // 〔판 14 · A48〕 줄은 내 주간 목표를 아는 조립에서만 선다 — 없으면(되돌린 조립) 빈 화면 대신 뒤로.
        shellScreen<Dest.WeeklyGoal> { p.me.weeklyGoal?.let { goal -> MeSubpageFrame(WeeklyGoalText.rowTitle, back) { m -> WeeklyGoalScreen(goal, m) } } ?: androidx.compose.runtime.LaunchedEffect(Unit) { back() } }
        shellScreen<Dest.FocusSchedule> { MeSubpageFrame(FocusScheduleText.row, back) { m -> FocusScheduleScreen(p.messages, onClose = { back() }, m) } }
        shellScreen<Dest.AccountDeletion> { AccountDeletionRouteScreen(p.me, app.accountCleanup, onClose = back) }
        shellScreen<Dest.GrassDetail> { GrassDetailRouteScreen(p.me, it.toRoute<Dest.GrassDetail>().axis, onBack = back) }
        // 〔판 16 · 12-18 기능 조사 17번 · #d_wqMeLLwyqyGx〕 아직 안 한 미션 줄 → 그 게임(게임 탭 스택에 쌓는다) · 할 일(지금 탭). 꺼진 게임은 줄을 누를 수 없다.
        shellScreen<Dest.Missions> {
            MissionsRoute(
                p.me, back,
                com.yehsung.aingcheck.ui.missions.MissionOpener(
                    isOpen = { key -> !p.games.isSwitchedOff(key) },
                    open = { d -> MissionOpens.open(d, navigator) { tab -> p.tabDidChange(RouteTargets.tab(tab)) } },
                    // 〔12-21〕 '크리스마스 이벤트' 산타 줄의 [도전] → 판 화면(같은 나 탭 스택).
                    openSantaBoss = { nav.navigate(Dest.SantaBoss) { launchSingleTop = true } }, // 빠르게 두 번 눌러도 판 하나
                ),
            )
        }
    }

/** 탭 막대와 라우트 열기. 탭마다 자기 백스택을 지킨다(saveState/restoreState). */
class ShellNavigator(val nav: NavHostController) {
    /** 탭 막대: 그 탭의 저장된 스택으로 돌아간다. */
    fun selectTab(tab: AingTab) {
        nav.navigate(RoutePlans.graphOf(tab)) {
            popUpTo(nav.graph.findStartDestination().id) { saveState = true }
            launchSingleTop = true
            restoreState = true
        }
    }

    /**
     * 탭 막대 한 번. 다른 탭이면 떠나는 문([door] — 폰 라우터 `departing`)을 지나 옮긴다. **고른 탭 다시 누르기는 묻지 않는다** — 이 앱은 탭 뿌리로 안 가고 그 화면에 머문다(iOS 는 뿌리로 가니 경로 쪽에서 묻는다).
     * [after] = 옮긴 뒤 할 일. 방장이 멈춰 묻는 동안은 안 돌고, 수락하면 나간 뒤 돈다.
     */
    fun tapTab(tab: AingTab, door: (() -> Unit) -> Unit, after: () -> Unit) {
        val go = {
            selectTab(tab)
            after()
        }
        if (isCurrentTab(tab)) go() else door(go)
    }

    /**
     * 〔판 10 · WP-03〕 다른 탭 그래프의 목적지를 그 탭 스택에 쌓는다(나 탭 '내 그룹' 줄 → 지금 탭 내 그룹 목록). 탭은 저장된 스택으로 돌아가고
     * ([selectTab]) 그 위에 [child] 를 한 장만 얹는다(이미 맨 위면 그대로).
     */
    fun openInTab(tab: AingTab, child: Any) {
        selectTab(tab)
        nav.navigate(child) { launchSingleTop = true }
    }

    /** 지금 목적지가 이 탭 그래프 안인가. */
    fun isCurrentTab(tab: AingTab): Boolean =
        nav.currentDestination?.hierarchy?.any { it.hasRoute(RoutePlans.graphOf(tab)::class) } == true

    /** 라우트 열기(딥링크·알림·위젯): 그 탭을 뿌리부터 다시 세우고 자식 목적지를 쌓는다. */
    fun open(route: AingRoute) = open(RoutePlans.plan(route))

    /** 계획 열기 — 글자 없는 목적지(〔WP-18〕 가입 거절 알림의 공개 그룹 찾기 [RoutePlans.groupFind])도 라우트와 같은 길로 연다. */
    fun open(plan: RoutePlan) {
        val graph = RoutePlans.graphOf(plan.tab)
        nav.navigate(graph) {
            popUpTo(nav.graph.findStartDestination().id) { saveState = true }
            launchSingleTop = true
            restoreState = false
        }
        if (plan.root != RoutePlans.defaultRoot(plan.tab)) {
            // 뿌리 인자가 기본과 다르다(순위 세그먼트): 탭 그래프 안을 비우고 뿌리를 갈아 끼운다.
            nav.navigate(plan.root) { popUpTo(graph) { inclusive = false } }
        }
        plan.children.forEach { nav.navigate(it) }
    }
}
