// 계약: server-contract.md §3-3 team_league · team_person_ranking · §3-10 · §13-6 H · §13-7 (g1) · WBS WP-10 시험(UI 스냅숏: 리그 group · 사람별 ·
//       opt-in 카드) · layout-B.md(순위 탭 맨 위 [전체 | 내 그룹] · 그룹 칩)
//
// 〔판 10 · WP-10〕 데스크톱 오프스크린(java.awt.headless=true) 두 갈래:
//  ① 스냅숏(밝음 — W4c 하네스의 세 판정: 세 번 그려 같다 · 골든과 같다 · 한 군데 다른 기준선은 다르다). 골든: ui/snapshots/screens/rankings/desktop/.
//  ② 화면 의미: group 은 범위 칸 · 머리 한 줄 · 바깥 줄 신고 깃발(내 줄은 없음) · [내 그룹] = 사람별 · [전체] 켜기 카드 / legacy 는 셋 다 없다 ·
//     설정: group 이면 스위치 여섯(토큰 · 미니게임 · 대결 × 그룹 · 전체), legacy 는 판 9 두 줄만(짝 게이트 — 스토어와 화면이 함께).
package com.yehsung.aingcheck.ui.screens.rankings

import androidx.compose.ui.test.hasAnyAncestor
import com.yehsung.aingcheck.ui.screens.settingscommon.NotificationTags
import com.yehsung.aingcheck.ui.screens.settingscommon.RankVisibilityScreen
import com.yehsung.aingcheck.core.stores.me.MeText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.unit.Density
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.games.DuelGroupState
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.me.MeLinks
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.settingsDidAppear
import com.yehsung.aingcheck.core.stores.rankings.RankSwitchesStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.stores.rankings.RankingsScope
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.wire.games.DuelRankQuery
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.games.duel.DuelRankScopeBar
import com.yehsung.aingcheck.ui.games.duel.DuelRankScopeTags
import com.yehsung.aingcheck.ui.games.duel.LocalDuelRankScope
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.FixedNotificationSettings
import com.yehsung.aingcheck.ui.screens.settingscommon.NotificationPermission
import com.yehsung.aingcheck.ui.screens.settingscommon.RankingsLegacyScene
import com.yehsung.aingcheck.ui.screens.settingscommon.RankingsScene
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsScene
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsTags
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingAppearanceMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class RankingsGroupDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val meFace = RankingsMyFace("fox", CharacterMood.Working)

    private fun scene(store: RankingsStore): @Composable () -> Unit = {
        ScreenScene(false, art, Modifier.size(W.dp, H.dp)) { RankingsScene(store, meFace, it, isPhone = true) }
    }

    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open","member_count":3,"weekly_goal_hours":40,
         "joined_at":"2026-09-01T00:00:00+00:00","prefs":{"show_work":true}},
        {"team_id":"team-2","name":"비밀 스터디","role":"owner","visibility":"private","join_policy":"approval","member_count":2,"weekly_goal_hours":20,
         "joined_at":"2026-09-01T00:00:00+00:00","prefs":{"show_work":true}}
    ]}"""

    private fun league(topAvg: Long = 9000) = """{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[
        {"team_id":"g-out","name":"바깥 그룹","visible_members":5,"avg_seconds":$topAvg,"total_seconds":45000,"working_count":2,"weekly_goal_hours":40,"is_mine":false,"rank":1},
        {"team_id":"team-2","name":"비밀 스터디","visible_members":2,"avg_seconds":5400,"total_seconds":10800,"working_count":1,"weekly_goal_hours":20,"is_mine":true,"rank":2},
        {"team_id":"team-1","name":"아잉 데모팀","visible_members":3,"avg_seconds":1800,"total_seconds":5400,"working_count":0,"weekly_goal_hours":40,"is_mine":true,"rank":3}
    ]}"""

    private fun person(id: String, name: String, seconds: Long, rank: Long) =
        """{"person":{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"week_seconds":$seconds,"rank":$rank}"""

    private fun people(topSeconds: Long = 25200) = """{"status":"ok","week_start":"2026-09-14","rows":[
        ${person(DemoFixtures.DEMO_USER, "새벽", topSeconds, 1)},${person("u-2", "구름", 18000, 2)},${person("u-3", "바람", 3600, 3)}]}"""

    private fun rank(tokenGlobal: Boolean = false, miniGameGlobal: Boolean = false) =
        """{"token":{"group":true,"global":$tokenGlobal},"minigame":{"group":true,"global":$miniGameGlobal},"duel":{"group":true,"global":false}}"""

    private fun groupRoutes(leagueBody: String = league(), peopleBody: String = people()): (RecordedRequest) -> String? = { r ->
        when (r.rpcName) {
            "team_mine" -> teamMine
            "team_league" -> leagueBody
            "team_person_ranking" -> peopleBody
            "my_account" -> """{"status":"ok","rank":${rank()}}"""
            "token_usage_board", "minigame_board", "minigame_yesterday_winner" -> "[]"
            else -> if (r.path == "/rest/v1/profiles" && r.method == "GET") """[{"token_usage_public":true}]""" else null
        }
    }

    /** 데모 픽스처 + 덮어쓰기로 채운 순위 스토어(가상 시간 안에서 다 받은 뒤 그린다). */
    private fun store(mode: TestServerMode, routes: (RecordedRequest) -> String?, prepare: suspend TestScope.(RankingsStore) -> Unit = {}): RankingsStore {
        lateinit var store: RankingsStore
        runTest {
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.rankings), null)
            h.serverMode = mode
            h.override = routes
            h.signIn()
            advanceUntilIdle()
            store = RankingsStore(h.context, h.storeScope, ScreenTestCollation)
            store.tabDidAppear()
            advanceUntilIdle()
            prepare(store)
            advanceUntilIdle()
        }
        return store
    }

    private fun groupLeague(topAvg: Long = 9000) = store(TestServerMode.group, groupRoutes(leagueBody = league(topAvg)))

    private fun groupPeople(topSeconds: Long = 25200) = store(TestServerMode.group, groupRoutes(peopleBody = people(topSeconds))) {
        it.selectScope(RankingsScope.group)
    }

    private fun optIn(board: RankingsBoard, monthsBack: Int = 0) = store(TestServerMode.group, groupRoutes()) {
        it.select(board)
        advanceUntilIdle()
        it.selectScope(RankingsScope.all)
        advanceUntilIdle()
        repeat(monthsBack) { _ -> it.stepTokenMonth(-1) }
    }

    // ---------------------------------------------------------------- ① 스냅숏

    /** 그룹 리그: 범위 칸 · 머리 한 줄 · 서버 순위 · 내 그룹 두 줄 강조 · '우리만 봐요' · 바깥 줄 신고 깃발 · 센터 칩 없음. 기준선 = 1위 평균 1분 다름. */
    @Test
    fun leagueGroupLight() = W4cDesktopSnapshots.check(
        "screens/rankings", "rankings-league-group-light", W, H, scene(groupLeague()), scene(groupLeague(topAvg = 9060)),
    )

    /** 사람별(고른 그룹): 그룹 칩 · 그룹 이름 · 주 · 근태 아님 한 줄 · 서버 순위 줄. 기준선 = 1위 시간 1분 다름. */
    @Test
    fun peopleLight() = W4cDesktopSnapshots.check(
        "screens/rankings", "rankings-people-light", W, H, scene(groupPeople()), scene(groupPeople(topSeconds = 25260)),
    )

    /** [전체] 인데 '전체 순위 공개'를 안 켰다: 켜기 카드. 기준선 = 지난달로 옮긴 같은 카드(판 머리 달 이름 · 화살표만 다름). */
    @Test
    fun optInCardLight() = W4cDesktopSnapshots.check(
        "screens/rankings", "rankings-opt-in-light", W, H, scene(optIn(RankingsBoard.tokens)), scene(optIn(RankingsBoard.tokens, monthsBack = 2)),
    )

    // ---------------------------------------------------------------- ② 화면 의미

    // 없으면: legacy(켜는 날 전)에 범위 칸 · 신고 깃발이 새거나, group 에서 내 그룹 줄에도 깃발이 선다.
    @Test
    fun groupShowsScopeNoteAndFlagsLegacyShowsNone() = runComposeUiTest {
        val group = groupLeague()
        setContent { scene(group)() }
        // 〔B11d〕 범위는 머리 오른쪽 알약 '전체 ▾' — 옛 [전체 │ 내 그룹] 세그먼트는 없다.
        onNodeWithTag(PhoneScopeTags.PILL).assertExists()
        onAllNodesWithTag(RankingsTags.SCOPE_PREFIX + RankingsScope.all.rawValue).assertCountEquals(0)
        // 〔새 디자인 3단계 §1-3〕 폰 순위 탭은 판 위 긴 설명('여러 그룹 근무는 …')을 뺐다 — 판 이름도 '근무' 하나.
        onAllNodesWithTag(RankingsTags.LEAGUE_NOTE).assertCountEquals(0)
        onNodeWithText(RankingsText.privateOursChip, useUnmergedTree = true).assertExists()
        // 〔WP-19〕 그룹 화면 문이 열렸다 — 스토어 머리는 '그룹별' · 내 줄 칩 '내 그룹'(DV-09), '팀' 낱말은 없다.
        onNodeWithText("근무").assertExists()
        onAllNodesWithText("그룹 리그").assertCountEquals(0)
        assertTrue(group.leagueTitle.startsWith("그룹별 "), group.leagueTitle)
        onAllNodesWithText("팀 리그").assertCountEquals(0)
        onAllNodesWithText(RankingsText.myTeamChip, useUnmergedTree = true).assertCountEquals(0)
        // 〔B11a〕 깃발은 없다(길게 누르기) — 신고는 바깥 그룹 줄 하나의 화면 읽기 사용자 동작 '신고하기'로도 닿는다. 내 그룹 줄에는 없다.
        onAllNodesWithTag(RankingsTags.REPORT_PREFIX + "g-out", useUnmergedTree = true).assertCountEquals(0)
        onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.ContentDescription) and
            SemanticsMatcher("신고 동작") { node -> node.config.getOrNull(SemanticsActions.CustomActions)?.any { it.label == BlockReportText.reportAction } == true })
            .assertCountEquals(1)
        // 메뉴에서 내 그룹 하나를 고르면 사람별 판이 선다. 근무 판 메뉴에는 '모든 그룹'이 없다(사람별은 한 그룹씩).
        onNodeWithTag(PhoneScopeTags.PILL).performClick()
        waitForIdle()
        onAllNodesWithTag(PhoneScopeTags.ALL_GROUPS).assertCountEquals(0)
        onNodeWithTag(PhoneScopeTags.group("team-1")).performClick()
        waitForIdle()
        assertTrue(group.showsPeople)
        onNodeWithTag(RankingsTags.PEOPLE).assertExists()
        onAllNodesWithTag(RankingsTags.CHIP_PREFIX + "team-1").assertCountEquals(0)
    }

    @Test
    fun legacyLeagueHasNoGroupThings() = runComposeUiTest {
        val legacy = store(TestServerMode.legacy, { r -> if (r.rpcName == "team_league") RankingsLegacyScene.teamLeagueNotEnabled else null })
        setContent { scene(legacy)() }
        // 〔WP-19〕 legacy 스토어 글은 판 9 그대로('팀별' · '우리 팀' — DV-09). 〔새 디자인 3단계〕 폰 판 이름은 '근무' 하나 · 기간 줄은 짧은 꼴이라
        // 화면에 '팀 리그' · '그룹' 낱말이 하나도 없다.
        onNodeWithText("근무").assertExists()
        onNodeWithText(RankingsText.leaguePeriod(legacy.leagueWeekKey, legacy.leagueNow), useUnmergedTree = true).assertExists()
        assertTrue(legacy.leagueTitle.startsWith("팀별 "), legacy.leagueTitle)
        onAllNodesWithText("팀 리그").assertCountEquals(0)
        onAllNodesWithText("그룹 리그").assertCountEquals(0)
        onAllNodesWithText("내 그룹").assertCountEquals(0)
        onAllNodesWithTag(PhoneScopeTags.PILL).assertCountEquals(0)
        onAllNodesWithTag(RankingsTags.LEAGUE_NOTE).assertCountEquals(0)
        onAllNodesWithTag(RankingsTags.OPT_IN_CARD).assertCountEquals(0)
        assertTrue(legacy.leagueDisplay.isNotEmpty(), "데모 픽스처(옛 길)로 리그가 선다")
        for (entry in legacy.leagueDisplay) onAllNodesWithTag(RankingsTags.REPORT_PREFIX + entry.id, useUnmergedTree = true).assertCountEquals(0)
    }

    @Test
    fun optInCardHasTheButton() = runComposeUiTest {
        val tokens = optIn(RankingsBoard.tokens)
        assertTrue(tokens.showsOptInCard)
        setContent { scene(tokens)() }
        onNodeWithTag(RankingsTags.OPT_IN_CARD).assertExists()
        onNodeWithTag(RankingsTags.OPT_IN_BUTTON).assertExists()
        // 〔아이폰 16d876b7 맞춤〕 폰 카드 = 한 줄 + 켜면 무엇이 보이는지 + [켜기] + 설정 안내(세 기기 같은 글).
        onNodeWithText(RankingsText.optInTitle).assertExists()
        onNodeWithText(RankingsText.optInBodyPhone).assertExists()
        onNodeWithText(RankingsText.optInSettingsHint).assertExists()
        onNodeWithTag(PhoneScopeTags.PILL).assertExists()
    }

    // ---------------------------------------------------------------- 설정 스위치(짝 게이트)

    private fun settings(mode: TestServerMode, tokenGlobal: Boolean = true): MeStore {
        lateinit var me: MeStore
        runTest {
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
            h.serverMode = mode
            h.override = { r ->
                when {
                    r.rpcName == "team_mine" && mode == TestServerMode.group -> teamMine
                    r.rpcName == "my_account" -> """{"status":"ok","rank":${rank(tokenGlobal = tokenGlobal)}}"""
                    r.rpcName == "register_device_fcm" -> """{"status":"ok","device_id":"dev-1"}"""
                    r.path == "/rest/v1/profiles" && r.query.any { it.second.contains("minigame_public") } -> """[{"minigame_public":true}]"""
                    else -> null
                }
            }
            h.signIn()
            advanceUntilIdle()
            val switches = RankSwitchesStore(h.context, h.storeScope)
            me = h.meStore(object : MeLinks {
                override val rankSwitches: RankSwitchesStore get() = switches
            })
            me.settingsDidAppear()
            advanceUntilIdle()
        }
        return me
    }

    private val notifications = FixedNotificationSettings(NotificationPermission.Granted, PushPrefs(message = true, gomokuInvite = true, feedbackReply = true), emptySet())

    private val boards = listOf(RankBoardKind.token, RankBoardKind.minigame, RankBoardKind.duel)
    private val scopes = listOf(RankScope.group, RankScope.global)

    private fun rankPage(store: MeStore, fontScale: Float = 1f): @Composable () -> Unit = {
        ScreenScene(false, art, Modifier.size(W.dp, 1200.dp)) { m ->
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) { RankVisibilityScreen(store, m, scrollable = false) }
        }
    }

    // 없으면: 스토어는 여섯 길을 아는데 화면이 판 9 두 줄만 그리거나(짝 게이트), 스위치가 이름 없이 읽히거나, 눌러도 다른 칸이 바뀐다.
    @Test
    fun rankPageIsATableOfSixNamedSwitches() = runComposeUiTest {
        val group = settings(TestServerMode.group)
        setContent(rankPage(group))
        for (board in boards) for (scope in scopes) onNodeWithTag(SettingsTags.rankSwitch(board, scope)).assertExists()
        for (header in listOf(MeText.rankTokenHeader, MeText.rankMiniGameHeader, MeText.rankDuelHeader)) for (column in listOf(MeText.rankColumnGroup, MeText.rankColumnGlobal)) {
            onNodeWithContentDescription("$header, $column").assertExists()
        }
        onNodeWithTag(SettingsTags.rankSwitch(RankBoardKind.token, RankScope.global)).assertIsOn()
        onNodeWithTag(SettingsTags.rankSwitch(RankBoardKind.duel, RankScope.global)).assertIsOff()
        // 루비가 걸린 조건은 표가 돼도 남는다.
        onNodeWithText("미니게임 상금도 켠 사람끼리 겨뤄요", substring = true).assertExists()
        onAllNodesWithText(MeText.rankGroupTitle).assertCountEquals(0)
    }

    @Test
    fun rankPageUnfoldsToSixRowsForLargeText() = runComposeUiTest {
        val group = settings(TestServerMode.group)
        setContent(rankPage(group, fontScale = 1.6f))
        onAllNodesWithText(MeText.rankGroupTitle).assertCountEquals(3)
        onAllNodesWithText(MeText.rankGlobalTitle).assertCountEquals(3)
        for (board in boards) for (scope in scopes) onNodeWithTag(SettingsTags.rankSwitch(board, scope)).assertExists()
    }

    @Test
    fun rankPageLegacyKeepsTwoSwitches() = runComposeUiTest {
        val legacy = settings(TestServerMode.legacy)
        setContent(rankPage(legacy))
        onNodeWithText(MeText.tokenPublicTitle).assertExists()
        onNodeWithText(MeText.miniGamePublicTitle).assertExists()
        for (board in boards) for (scope in scopes) onAllNodesWithTag(SettingsTags.rankSwitch(board, scope)).assertCountEquals(0)
    }

    /** 첫 화면에는 스위치가 없고 지금 값만 선다(토큰 전체만 켜 둔 계정 → '일부만'). */
    @Test
    fun firstScreenShowsOnlyTheRankValue() = runComposeUiTest {
        val group = settings(TestServerMode.group)
        setContent { ScreenScene(false, art, Modifier.size(W.dp, 1200.dp)) { SettingsScene(group, AingAppearanceMode.Light, notifications, it) } }
        onNode(hasText("일부만") and hasAnyAncestor(hasTestTag(SettingsTags.ROW_RANK))).assertExists()
        onNode(hasText("모두 켜짐") and hasAnyAncestor(hasTestTag(SettingsTags.ROW_NOTIFICATIONS))).assertExists()
        onNode(hasText("라이트") and hasAnyAncestor(hasTestTag(SettingsTags.ROW_APPEARANCE))).assertExists()
        for (board in boards) for (scope in scopes) onAllNodesWithTag(SettingsTags.rankSwitch(board, scope)).assertCountEquals(0)
        onAllNodesWithTag(NotificationTags.row("message")).assertCountEquals(0)
    }

    private fun rankShot(dark: Boolean) {
        fun page(store: MeStore): @Composable () -> Unit = { ScreenScene(dark, art, Modifier.size(W.dp, RANK_H.dp)) { RankVisibilityScreen(store, it, scrollable = false) } }
        W4cDesktopSnapshots.check(
            "screens/settingscommon", "settings-rank-${if (dark) "dark" else "light"}", W, RANK_H,
            page(settings(TestServerMode.group)), page(settings(TestServerMode.group, tokenGlobal = false)),
        )
    }

    @Test fun rankPageLight() = rankShot(false)
    @Test fun rankPageDark() = rankShot(true)

    // ---------------------------------------------------------------- 〔WP-10 검토〕 대결 순위 [전체] 켜기 안내

    /** 대결 순위 범위 칸만 그린다(순위 탭 스토어의 스위치 한 벌 — 폰 조립과 같다). 돌려준 값(안내가 섰나)을 [shown] 에 적는다. */
    private fun duelBar(store: RankingsStore, duel: DuelGroupState, shown: (Boolean) -> Unit): @Composable () -> Unit = {
        ScreenScene(false, art, Modifier.size(W.dp, H.dp)) { modifier ->
            CompositionLocalProvider(LocalDuelRankScope provides store.switches) { shown(DuelRankScopeBar(duel, modifier) {}) }
        }
    }

    // 없으면: 대결 순위 [전체] 인데 '전체 순위 공개'를 안 켰을 때 켜기 안내 아래 절이 목록 자리(빈 표 · 불러오는 중)까지 그린다 — 토큰 · 미니게임과 다른 꼴.
    @Test
    fun duelScopeBarSaysWhenTheOptInCardStands() = runComposeUiTest {
        val group = store(TestServerMode.group, groupRoutes())
        assertTrue(group.switches.knowsGlobalOff(RankBoardKind.duel), "기준선: 대결 전체 스위치는 꺼졌다고 안다")
        val duel = DuelGroupState().also { it.setRankQuery(DuelRankQuery.global) }
        var shown: Boolean? = null
        setContent { duelBar(group, duel) { shown = it }() }
        onNodeWithTag(DuelRankScopeTags.OPT_IN).assertExists()
        assertEquals(true, shown, "안내가 섰다고 알린다 — 절은 목록을 그리지 않는다")
        // [내 그룹] 으로 돌아가면 안내도 없고 목록을 그린다.
        onNodeWithTag(DuelRankScopeTags.segment(RankingsScope.group)).performClick()
        waitForIdle()
        onAllNodesWithTag(DuelRankScopeTags.OPT_IN).assertCountEquals(0)
        assertEquals(false, shown)
    }

    @Test
    fun legacyDuelScopeBarDrawsNothing() = runComposeUiTest {
        val legacy = store(TestServerMode.legacy, { r -> if (r.rpcName == "team_league") RankingsLegacyScene.teamLeagueNotEnabled else null })
        val duel = DuelGroupState().also { it.setRankQuery(DuelRankQuery.global) }
        var shown: Boolean? = null
        setContent { duelBar(legacy, duel) { shown = it }() }
        onAllNodesWithTag(DuelRankScopeTags.OPT_IN).assertCountEquals(0)
        onAllNodesWithTag(DuelRankScopeTags.segment(RankingsScope.all)).assertCountEquals(0)
        assertEquals(false, shown, "legacy 는 판 9 — 범위 칸도 안내도 없다")
    }

    private companion object {
        const val W = 380
        const val H = 660
        const val RANK_H = 360
    }
}
