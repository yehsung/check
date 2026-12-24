// 정본: .claude/mobile-design-1207/handoff/stage3-4-1211.md §1 · 시안 mock/s34-1211(a-r1 · a-r4 · a-r5 · a-r6 · 밝은 l-mist-a-r*)
//
// 〔새 디자인 3단계 · 순위〕 폰 순위 탭(isPhone · 그룹 사진 켬 — 안드로이드 조립과 같다) 두 모드 기준 그림 + 화면 뜻.
//  ① 기준 그림: 근무(그룹 리그) · 사람별(그룹 고름) · AI 토큰 · 미니게임 × 어둡게 · 밝게 — 골든 ui/snapshots/screens/rankings/desktop/phone-rankings-*.png.
//     W4c 세 판정(세 번 같다 · 골든과 같다 · 한 군데 다른 기준선은 다르다). 기준선 = 이름 한 칸만 다르다.
//  ② 화면 뜻: 판 이름 '근무' · 긴 설명 없음 · 기간 줄 글 · 막대 없는 토큰 줄 · 게임 그림 칩 · 맨 아래 상금 한 줄 · 두 모드 같은 구성(색만 다름).
package com.yehsung.aingcheck.ui.screens.rankings

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.hasContentDescription
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowTeamRosterRow
import com.yehsung.aingcheck.core.stores.now.NowTeamRoster
import com.yehsung.aingcheck.ui.screens.groups.GroupReportTags
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.click
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsNodeInteractionsProvider
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.stores.rankings.RankingsScope
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesBoardScopeTags
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixture
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class PhoneRankingsDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val meFace = RankingsMyFace("fox", CharacterMood.Working)

    private fun scene(store: RankingsStore, dark: Boolean, menuOpen: Boolean = false, liftAtStart: String? = null): @Composable () -> Unit = {
        ScreenScene(dark, art, Modifier.size(W.dp, H.dp)) { modifier ->
            val scope = rememberCoroutineScope()
            CompositionLocalProvider(LocalScopeMenuOpenAtStart provides menuOpen, LocalLeagueLiftAtStart provides liftAtStart) {
                RankingsScreen(
                    store, meFace, scope, onSelectBoard = { store.select(it) }, modifier = modifier, scrollable = false, isPhone = true, groupPhotos = true,
                    person = personDeps[store],
                )
            }
        }
    }

    // ---------------------------------------------------------------- 서버 응답(시안 a-r1 · a-r4 과 같은 사람들)

    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open","member_count":6,"weekly_goal_hours":40,
         "joined_at":"2026-09-01T00:00:00+00:00","prefs":{"show_work":true}},
        {"team_id":"team-2","name":"새벽 스터디","role":"owner","visibility":"private","join_policy":"approval","member_count":4,"weekly_goal_hours":20,
         "joined_at":"2026-09-01T00:00:00+00:00","prefs":{"show_work":true}}
    ]}"""

    private fun leagueRow(id: String, name: String, members: Int, avg: Long, working: Int, goal: Int, mine: Boolean, rank: Int) =
        """{"team_id":"$id","name":"$name","visible_members":$members,"avg_seconds":$avg,"total_seconds":${avg * members},"working_count":$working,"weekly_goal_hours":$goal,"is_mine":$mine,"rank":$rank}"""

    private fun league(topName: String = "새벽 커피단") = """{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[
        ${leagueRow("g-1", topName, 5, 90420, 2, 40, false, 1)},
        ${leagueRow("team-1", "아잉 데모팀", 6, 72300, 1, 40, true, 2)},
        ${leagueRow("g-3", "모각코 부산", 4, 54000, 0, 40, false, 3)},
        ${leagueRow("team-2", "새벽 스터디", 4, 25200, 1, 20, true, 4)},
        ${leagueRow("g-5", "주말 독서회", 3, 9000, 0, 20, false, 5)}
    ]}"""

    private fun person(id: String, name: String, seconds: Long, rank: Long) =
        """{"person":{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"week_seconds":$seconds,"rank":$rank}"""

    private fun people(topName: String = "라떼") = """{"status":"ok","week_start":"2026-09-14","rows":[
        ${person("u-1", topName, 93900, 1)},${person(DemoFixtures.DEMO_USER, "새벽", 72300, 2)},${person("u-3", "구름", 61200, 3)},
        ${person("u-4", "호두", 40200, 4)},${person("u-5", "모카", 12600, 5)}]}"""

    private val rank = """{"token":{"group":true,"global":true},"minigame":{"group":true,"global":true},"duel":{"group":true,"global":false}}"""

    private fun routes(topName: String? = null): (RecordedRequest) -> String? = { r ->
        when (r.rpcName) {
            "team_mine" -> teamMine
            "team_league" -> league(topName ?: "새벽 커피단")
            "team_person_ranking" -> people(topName ?: "라떼")
            "my_account" -> """{"status":"ok","rank":$rank}"""
            "token_usage_board" -> if (topName != null) {
                DemoFixture("rankings/rpc.token_usage_board.json").read().replaceFirst("\"display_name\": \"", "\"display_name\": \"${topName.take(1)}") // 한 글자만 — 이름이 길면 총합이 아랫줄로 내려가 판 전체가 밀린다(판 20).
            } else null
            "minigame_yesterday_winner" -> if (topName != null) {
                DemoFixture("rankings/_rankings-minigame/rpc.minigame_yesterday_winner.json").read().replace("라떼", topName)
            } else null
            else -> null
        }
    }

    /** 〔§1-6〕 사람 줄 상태 — 지금 탭이 받은 같은 그룹 명단(시안 a-r4: 근무 중 둘 · 쉬는 중 · 끊김 · 모름 하나). */
    private fun rosterRow(id: String, name: String, working: Boolean, stale: Boolean = false, elapsed: Int? = null, isMe: Boolean = false) = NowTeamRosterRow(
        id = id, name = name, avatarURL = null, center = null, isMe = isMe, isWorking = working, isStale = stale, elapsedSeconds = elapsed,
        lastSeenAt = null, statusMessage = null, weekSeconds = 0, goalProgress = 0.0, isGoalMet = false,
    )

    private val roster = NowTeamRoster(
        working = listOf(rosterRow("u-1", "라떼", true, elapsed = 4800), rosterRow(DemoFixtures.DEMO_USER, "새벽", true, elapsed = 1500, isMe = true),
            rosterRow("u-4", "호두", true, stale = true, elapsed = 3600)),
        resting = listOf(rosterRow("u-3", "구름", false)),
    )

    /** 스토어마다 사람 줄 재료(상태 명단을 실을 때만). 없으면 줄은 누를 수 없고 상태 없이 한 줄(옛 기준 그림과 같은 길). */
    private val personDeps = java.util.IdentityHashMap<RankingsStore, RankingsPersonDeps>()

    private fun store(
        board: RankingsBoard, people: Boolean = false, topName: String? = null, allTime: Boolean = false,
        presence: ((String) -> NowTeamRoster?)? = null,
    ): RankingsStore {
        lateinit var store: RankingsStore
        runTest {
            val scenario = when (board) {
                RankingsBoard.league -> null
                RankingsBoard.tokens -> "rankings-tokens"
                RankingsBoard.minigame -> "rankings-minigame"
            }
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.rankings), scenario)
            h.serverMode = TestServerMode.group
            h.override = routes(topName)
            h.signIn()
            advanceUntilIdle()
            store = RankingsStore(h.context, h.storeScope, ScreenTestCollation)
            if (presence != null) personDeps[store] = RankingsPersonDeps(MessagesStore(h.context, h.storeScope, ScreenTestCollation), presence = presence) {}
            if (allTime) store.select(MiniGameBoardScope.allTime)
            store.tabDidAppear()
            advanceUntilIdle()
            if (board != RankingsBoard.league) {
                store.select(board)
                advanceUntilIdle()
            }
            if (people) {
                store.selectScope(RankingsScope.group)
                advanceUntilIdle()
            }
        }
        return store
    }

    private fun theme(dark: Boolean) = if (dark) "dark" else "light"

    private fun check(name: String, dark: Boolean, menuOpen: Boolean = false, liftAtStart: String? = null, make: (topName: String?) -> RankingsStore) =
        W4cDesktopSnapshots.check(
            "screens/rankings", "phone-rankings-$name-${theme(dark)}", W, H,
            scene(make(null), dark, menuOpen, liftAtStart), scene(make("한밤라면"), dark, menuOpen, liftAtStart),
        )

    // ---------------------------------------------------------------- ① 기준 그림(두 모드)

    @Test fun leagueDark() = check("league", true) { store(RankingsBoard.league, topName = it) }
    @Test fun leagueLight() = check("league", false) { store(RankingsBoard.league, topName = it) }
    @Test fun peopleDark() = check("people", true) { store(RankingsBoard.league, people = true, topName = it, presence = { roster }) }
    @Test fun peopleLight() = check("people", false) { store(RankingsBoard.league, people = true, topName = it, presence = { roster }) }
    @Test fun tokensDark() = check("tokens", true) { store(RankingsBoard.tokens, topName = it) }
    @Test fun tokensLight() = check("tokens", false) { store(RankingsBoard.tokens, topName = it) }
    @Test fun miniGameDark() = check("minigame", true) { store(RankingsBoard.minigame, topName = it) }
    @Test fun miniGameLight() = check("minigame", false) { store(RankingsBoard.minigame, topName = it) }

    /** 〔B11d〕 머리 알약을 누른 메뉴(시안 a-r2): '전체'(체크) → 구분선 + '내 그룹' 머리 → 내 그룹 둘. */
    @Test fun scopeMenuDark() = check("scope-menu", true, menuOpen = true) { store(RankingsBoard.league, topName = it) }
    @Test fun scopeMenuLight() = check("scope-menu", false, menuOpen = true) { store(RankingsBoard.league, topName = it) }

    /** 〔B11a〕 1위 줄(바깥 그룹)을 길게 누른 겹(시안 a-r3): 덮개 + 흐림 · 떠오른 줄 · 아래 '신고하기' 메뉴. 기준선 = 떠오른 줄 이름만 다르다(뒤 판은 흐려 못 잰다). */
    @Test fun liftDark() = check("lift", true, liftAtStart = "g-1") { store(RankingsBoard.league, topName = it) }
    @Test fun liftLight() = check("lift", false, liftAtStart = "g-1") { store(RankingsBoard.league, topName = it) }

    // ---------------------------------------------------------------- ② 화면 뜻

    /** 보이는 글(합친 나무) 전부 — 두 모드 구성 비교용. */
    private fun SemanticsNodeInteractionsProvider.texts(): List<String> =
        onRoot(useUnmergedTree = true).fetchSemanticsNode().let { root ->
            val out = ArrayList<String>()
            fun walk(n: androidx.compose.ui.semantics.SemanticsNode) {
                n.config.getOrNull(SemanticsProperties.Text)?.forEach { out += it.text }
                n.config.getOrNull(SemanticsProperties.ContentDescription)?.forEach { out += it }
                n.children.forEach(::walk)
            }
            walk(root)
            out
        }

    // 없으면: 판 이름이 옛 '그룹 리그'로 남거나, 판 위 긴 설명('여러 그룹 근무는…')이 그대로 서거나, 기간 줄이 옛 머리('그룹별 …')로 남는다.
    @Test
    fun leagueSaysWorkAndShortPeriod() = runComposeUiTest {
        val league = store(RankingsBoard.league)
        setContent { scene(league, dark = true)() }
        onNodeWithText("근무").assertExists()
        onAllNodesWithText("그룹 리그").assertCountEquals(0)
        onAllNodesWithTag(RankingsTags.LEAGUE_NOTE).assertCountEquals(0)
        onNodeWithTag(PhoneRankingsTags.PERIOD, useUnmergedTree = true).assertExists()
        onNodeWithText("이번 주 · 1인당 평균", useUnmergedTree = true).assertExists()
        // 줄은 한 문장으로 읽힌다 — 순위 · 이름 · 값 · 목표 대비.
        val row = onNodeWithTag(PhoneRankingsTags.leagueRow("g-1")).fetchSemanticsNode()
        val said = row.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString().orEmpty()
        assertTrue(said.startsWith("1위, 새벽 커피단"), said)
        assertTrue("목표 대비" in said, said)
    }

    // 없으면: 그룹을 골랐는데 기간 줄이 그룹 인원을 말하지 않거나, 옛 긴 설명(근태 아님 …)이 남는다.
    @Test
    fun peopleSaysWeekAndMembers() = runComposeUiTest {
        val people = store(RankingsBoard.league, people = true)
        setContent { scene(people, dark = false)() }
        onNodeWithTag(RankingsTags.PEOPLE).assertExists()
        onNodeWithText("이번 주 · 6명", useUnmergedTree = true).assertExists()
        onAllNodesWithText(RankingsText.peopleNote).assertCountEquals(0)
    }

    // 없으면: 토큰 줄 오른쪽이 한 줄 값만이거나('오늘' 줄 빠짐) 기간 줄이 옛 머리 글로 남는다.
    @Test
    fun tokensShowTodayUnderTheValue() = runComposeUiTest {
        val tokens = store(RankingsBoard.tokens)
        assertTrue(tokens.tokenBoard.isNotEmpty(), "데모 픽스처로 토큰 판이 선다")
        setContent { scene(tokens, dark = true)() }
        onNodeWithText(RankingsText.tokenPeriod(tokens.tokenMonth, tokens.context.clock.now(), true), useUnmergedTree = true).assertExists()
        val todayKey = tokens.todayKey
        onNodeWithText(RankingsText.tokenTodayNumber(tokens.tokenBoard.first(), todayKey), useUnmergedTree = true).assertExists()
    }

    // 없으면: 게임을 칩이 아니라 옛 메뉴로 고르거나, [오늘│역대]가 옛 작은 알약으로 남거나, 상금 줄이 옛 긴 글('…에게 루비')로 남는다.
    @Test
    fun miniGameHasChipsScopeChampionAndPrizeLine() = runComposeUiTest {
        val mini = store(RankingsBoard.minigame)
        setContent { scene(mini, dark = false)() }
        onNodeWithTag(PhoneRankingsTags.GAME_CHIPS).assertExists()
        onNodeWithTag(PhoneRankingsTags.gameChip(MiniGameKind.timingBar)).assertExists()
        onNodeWithTag(PhoneRankingsTags.CHAMPION).assertExists()
        onNodeWithTag(PhoneRankingsTags.PRIZE).assertExists()
        onNodeWithText(RankingsText.prizeShortLead, useUnmergedTree = true).assertExists()
        onNodeWithTag(GamesBoardScopeTags.segment(MiniGameBoardScope.allTime)).performClick()
        waitForIdle()
        assertEquals(MiniGameBoardScope.allTime, mini.miniGameScope)
        onAllNodesWithTag(PhoneRankingsTags.CHAMPION).assertCountEquals(0)
    }

    // 〔B11a〕 없으면: 깃발이 남거나, 길게 눌러도 아무것도 안 뜨거나, 내 그룹 줄도 떠오르거나, '신고하기'가 신고 창을 안 열거나, 밖을 눌러도 안 닫힌다.
    @Test
    fun longPressLiftsOnlyOtherGroupsAndOpensTheReport() = runComposeUiTest {
        val league = store(RankingsBoard.league)
        setContent { scene(league, dark = true)() }
        onAllNodesWithTag(RankingsTags.REPORT_PREFIX + "g-1", useUnmergedTree = true).assertCountEquals(0)
        // 화면 읽기: 바깥 그룹 셋(g-1 · g-3 · g-5)에만 사용자 동작 '신고하기'.
        onAllNodes(SemanticsMatcher("신고 동작") { n -> n.config.getOrNull(SemanticsActions.CustomActions)?.any { it.label == BlockReportText.reportAction } == true })
            .assertCountEquals(3)
        // 내 그룹 줄은 길게 눌러도 그대로.
        onNodeWithTag(PhoneRankingsTags.leagueRow("team-1")).performTouchInput { longClick(durationMillis = 800) }
        waitForIdle()
        onAllNodesWithTag(PhoneRankingsTags.LIFT_SCRIM).assertCountEquals(0)
        // 짧게 누르면(0.3초) 아무것도 — 0.5초 문턱.
        onNodeWithTag(PhoneRankingsTags.leagueRow("g-3")).performTouchInput {
            down(center)
            advanceEventTime(300)
            up()
        }
        waitForIdle()
        onAllNodesWithTag(PhoneRankingsTags.LIFT_SCRIM).assertCountEquals(0)
        // 바깥 그룹 줄: 덮개 · 떠오른 줄 · 메뉴. 밖(덮개)을 누르면 닫힌다.
        onNodeWithTag(PhoneRankingsTags.leagueRow("g-3")).performTouchInput { longClick(durationMillis = 800) }
        waitForIdle()
        onNodeWithTag(PhoneRankingsTags.LIFT_SCRIM).assertExists()
        onNodeWithTag(PhoneRankingsTags.LIFTED_ROW, useUnmergedTree = true).assertExists()
        onNodeWithTag(PhoneRankingsTags.LIFT_SCRIM).performTouchInput { click(Offset(10f, 10f)) }
        waitForIdle()
        onAllNodesWithTag(PhoneRankingsTags.LIFT_SCRIM).assertCountEquals(0)
        // 다시 길게 눌러 '신고하기' → 겹이 닫히고 지금 신고 창(이름 하나면 이름 신고 창 바로).
        onNodeWithTag(PhoneRankingsTags.leagueRow("g-3")).performTouchInput { longClick(durationMillis = 800) }
        waitForIdle()
        onNodeWithTag(PhoneRankingsTags.LIFT_REPORT).performClick()
        waitForIdle()
        onAllNodesWithTag(PhoneRankingsTags.LIFT_SCRIM).assertCountEquals(0)
        onNodeWithTag(GroupReportTags.SHEET, useUnmergedTree = true).assertExists()
    }

    // 〔B11d〕 없으면: 토큰 판 메뉴에 '모든 그룹'이 빠지거나, 그룹을 골라도 지금 탭과 같은 고른 그룹이 안 바뀌거나, '전체'로 못 돌아간다.
    @Test
    fun tokensMenuPicksAllGroupsAGroupAndAll() = runComposeUiTest {
        val tokens = store(RankingsBoard.tokens)
        setContent { scene(tokens, dark = false)() }
        val pill = { onNodeWithTag(PhoneScopeTags.PILL).fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString().orEmpty() }
        assertEquals("${RankingsText.scopeMenuLabel}, ${RankingsText.allGroupsChip}", pill())
        onNodeWithTag(PhoneScopeTags.PILL).performClick()
        waitForIdle()
        onNodeWithTag(PhoneScopeTags.ALL_GROUPS).assertIsSelected()
        onNodeWithTag(PhoneScopeTags.group("team-2")).performClick()
        waitForIdle()
        assertEquals("team-2", tokens.selectedChipGroupID)
        assertEquals("team-2", tokens.selectedGroupID, "지금 탭과 같은 고른 그룹")
        assertEquals("${RankingsText.scopeMenuLabel}, 새벽 스터디", pill())
        onNodeWithTag(PhoneScopeTags.PILL).performClick()
        waitForIdle()
        onNodeWithTag(PhoneScopeTags.ALL).performClick()
        waitForIdle()
        assertEquals(RankingsScope.all, tokens.currentScope)
        onAllNodesWithTag(PhoneScopeTags.MENU).assertCountEquals(0)
    }

    // 없으면: 그룹이 없을 때 '내 그룹' 머리 아래 빈 메뉴가 되거나, 알약 글이 고른 값과 어긋난다.
    @Test
    fun scopeRowsFollowTheBoardAndTheGroups() {
        val a = GroupSummary(teamId = "a", name = "가나")
        val b = GroupSummary(teamId = "b", name = null)
        val none = PhoneScopeRules.rows(RankingsBoard.league, RankingsScope.group, groupsOpen = true, groups = emptyList(), chip = null)
        assertEquals(listOf(ScopeMenuKind.All, ScopeMenuKind.Mine), none.map { it.kind })
        assertEquals(RankingsText.scopeGroup, PhoneScopeRules.pillLabel(none))
        val league = PhoneScopeRules.rows(RankingsBoard.league, RankingsScope.group, groupsOpen = true, groups = listOf(a, b), chip = "a")
        assertEquals(listOf(ScopeMenuKind.All, ScopeMenuKind.Header, ScopeMenuKind.Group, ScopeMenuKind.Group), league.map { it.kind })
        assertEquals("가나", PhoneScopeRules.pillLabel(league))
        assertEquals(RankingsText.scopeGroup, league.last().label, "이름 없는 그룹은 '내 그룹'")
        val tokens = PhoneScopeRules.rows(RankingsBoard.tokens, RankingsScope.group, groupsOpen = true, groups = listOf(a, b), chip = null)
        assertEquals(ScopeMenuKind.AllGroups, tokens[2].kind)
        assertEquals(RankingsText.allGroupsChip, PhoneScopeRules.pillLabel(tokens))
        val all = PhoneScopeRules.rows(RankingsBoard.minigame, RankingsScope.all, groupsOpen = true, groups = listOf(a), chip = "a")
        assertEquals(RankingsText.scopeAll, PhoneScopeRules.pillLabel(all))
        assertEquals(1, all.count { it.selected })
        val closed = PhoneScopeRules.rows(RankingsBoard.tokens, RankingsScope.group, groupsOpen = false, groups = listOf(a), chip = null)
        assertEquals(listOf(ScopeMenuKind.All, ScopeMenuKind.Mine), closed.map { it.kind }, "그룹 화면 문이 닫히면 그룹 줄 없음")
    }

    // 〔§1-6〕 없으면: 사람 줄에 근무 상태가 안 보이거나, 지금 탭이 다른 그룹 명단을 들고 있을 때 남의 그룹 상태를 이 그룹 사람에게 붙인다.
    @Test
    fun peopleRowsShowWorkStatusOnlyFromTheSameGroup() {
        var asked: String? = null
        val same = store(RankingsBoard.league, people = true, presence = { team -> asked = team; if (team == "team-1") roster else null })
        runComposeUiTest {
            setContent { scene(same, dark = true)() }
            onNodeWithText("근무 중 · 1시간 20분째", useUnmergedTree = true).assertExists()
            onNodeWithText(NowText.teamRosterResting, useUnmergedTree = true).assertExists()
            onNodeWithText(NowText.connectionLost, useUnmergedTree = true).assertExists()
            // 화면 읽기도 같은 사실(쉼표로).
            onNode(hasContentDescription("1위, 라떼, 근무 중, 1시간 20분째", substring = true)).assertExists()
            // 명단에 없는 사람(모카)은 상태 없이 한 줄.
            onNode(hasContentDescription("5위, 모카, ", substring = true)).assertExists()
            onAllNodes(hasContentDescription("5위, 모카, 근무", substring = true)).assertCountEquals(0)
        }
        assertEquals("team-1", asked, "고른 그룹 id 로 묻는다")
        val other = store(RankingsBoard.league, people = true, presence = { null })
        runComposeUiTest {
            setContent { scene(other, dark = true)() }
            onAllNodesWithText(NowText.teamRosterResting, useUnmergedTree = true).assertCountEquals(0)
            onAllNodesWithText("근무 중 · 1시간 20분째", useUnmergedTree = true).assertCountEquals(0)
        }
    }

    // 대표 상시 규칙(#r_HxsSbcUerv2o): 어둡게 · 밝게는 색만 다르다 — 같은 판의 글 · 말 차례가 두 모드에서 똑같다.
    @Test
    fun darkAndLightSayTheSameThings() {
        for (board in RankingsBoard.entries) {
            val s = store(board)
            var dark: List<String> = emptyList()
            var light: List<String> = emptyList()
            runComposeUiTest { setContent { scene(s, dark = true)() }; dark = texts() }
            runComposeUiTest { setContent { scene(s, dark = false)() }; light = texts() }
            assertTrue(dark.isNotEmpty(), "$board 글이 있다")
            assertEquals(dark, light, "$board 두 모드 구성")
        }
    }

    private companion object {
        const val W = 380
        const val H = 860
    }
}
