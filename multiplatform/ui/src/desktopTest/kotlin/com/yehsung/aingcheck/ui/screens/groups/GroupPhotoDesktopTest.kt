// 계약: .claude/group-photo-1206/CONTRACT.md §1 · §3 · §8-2-4 · §8-3-5 · §8-5-2 · §8-5-4 · §8-7 · HANDOFF-android 8절 ui desktopTest
// 〔판 13 · 그룹 사진〕 표지 부품 · 설정 '그룹 사진' 칸 · [이 그룹 신고] 줄 · 순위 리그(폰만 켬 — Windows 는 지금 그대로). 기준선은 늘 한 칸만 다른 입력.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.rankings.RankingsMyFace
import com.yehsung.aingcheck.ui.screens.rankings.RankingsScreen
import com.yehsung.aingcheck.ui.screens.rankings.PhoneRankingsTags
import com.yehsung.aingcheck.ui.screens.rankings.RankingsTags
import com.yehsung.aingcheck.ui.screens.session.kit.AvatarPhotoLoader
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt as LocalKitScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt as KitScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class GroupPhotoDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val good = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
    private val asked = java.util.Collections.synchronizedList(ArrayList<String>())
    private val repoArt = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    /** 폰 조립과 같은 꼴(그룹 사진 앞머리 있음). [base] 가 null 이면 Windows · 지금 시험과 같다. */
    private fun kit(base: String? = "https://golden.invalid") =
        KitScreenArt(AvatarPhotoLoader { url -> asked += url; ImageBitmap(4, 4) }, groupPhotoBase = base)

    private fun frame(art: KitScreenArt?, content: @Composable () -> Unit): @Composable () -> Unit = {
        ScreenScene(false, repoArt, Modifier) {
            val body: @Composable () -> Unit = { Box(Modifier.size(380.dp, 2600.dp)) { content() } }
            if (art != null) CompositionLocalProvider(LocalKitScreenArt provides art) { body() } else body()
        }
    }

    // ================================================================ 표지 부품

    // 없으면: 꼴 틀린 경로로 주소를 지어 부르거나, 사진이 있는데도 표지 그림을 그리거나, 이름 옆 표지가 이름을 두 번 읽힌다.
    // 〔판 14 · 공통 §7〕 사진 없음 · 꼴 틀림은 첫 글자가 아니라 기본 아잉이 얼굴이고, 홀로 읽히면 '그룹 사진 없음'.
    @Test
    fun iconDrawsPhotoOnlyForServerShapedPathsElseAingAndSpeaksOnlyWhenAlone() = runComposeUiTest {
        val art = kit()
        setContent {
            frame(art) {
                androidx.compose.foundation.layout.Column {
                    Box(Modifier.size(80.dp)) { GroupPhotoIcon(good, "새벽반", 72.dp, Modifier, spoken = true) }
                    Box(Modifier.size(80.dp)) { GroupPhotoIcon(good, "아침반", 72.dp) }
                    Box(Modifier.size(80.dp)) { GroupPhotoIcon("a/$good", "저녁반", 40.dp, Modifier, spoken = true) }
                    Box(Modifier.size(80.dp)) { GroupPhotoIcon(null, "밤반", 40.dp, Modifier, spoken = true) }
                }
            }()
        }
        waitUntil(timeoutMillis = 5_000) { onAllNodesWithTag(GroupPhotoTags.PHOTO, useUnmergedTree = true).fetchSemanticsNodes().size == 2 }
        onAllNodesWithTag(GroupPhotoTags.AING, useUnmergedTree = true).assertCountEquals(2)
        onAllNodesWithTag(GroupPhotoTags.INITIAL, useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithText("저", useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithText("밤", useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithContentDescription(GroupPhotoText.noPhotoSpoken, useUnmergedTree = true).assertCountEquals(2)
        onNodeWithContentDescription("새벽반 그룹 사진", useUnmergedTree = true).assertExists()
        onAllNodesWithContentDescription("아침반 그룹 사진", useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithContentDescription("저녁반 그룹 사진", useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithContentDescription("밤반 그룹 사진", useUnmergedTree = true).assertCountEquals(0)
        assertEquals(listOf("https://golden.invalid/storage/v1/object/public/team-photos/$good"), asked.distinct(), "꼴 틀린 경로는 부르지 않는다")
    }

    // 〔판 14 · 공통 §7〕 없으면: 받는 중에 아잉이를 잠깐 보였다가 사진으로 바꾸거나(깜빡임), 받기 실패에 빈 네모가 남는다.
    @Test
    fun loadingIsAnEmptySquareAndAFailedLoadIsAing() = runComposeUiTest {
        val gate = kotlinx.coroutines.CompletableDeferred<ImageBitmap?>()
        val slow = KitScreenArt(AvatarPhotoLoader { gate.await() }, groupPhotoBase = "https://golden.invalid")
        setContent { frame(slow) { GroupPhotoIcon(good, "새벽반", 72.dp) }() }
        waitForIdle()
        onAllNodesWithTag(GroupPhotoTags.LOADING, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GroupPhotoTags.AING, useUnmergedTree = true).assertCountEquals(0)
        gate.complete(null)
        waitUntil(timeoutMillis = 5_000) { onAllNodesWithTag(GroupPhotoTags.AING, useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
        onAllNodesWithTag(GroupPhotoTags.LOADING, useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithTag(GroupPhotoTags.PHOTO, useUnmergedTree = true).assertCountEquals(0)
    }

    @Test
    fun withoutGroupPhotoBaseEverythingIsTheInitialSquare() = runComposeUiTest {
        setContent { frame(kit(base = null)) { GroupPhotoIcon(good, "새벽반", 72.dp, Modifier, spoken = true) }() }
        waitForIdle()
        onAllNodesWithTag(GroupPhotoTags.PHOTO, useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithTag(GroupPhotoTags.INITIAL, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GroupPhotoTags.AING, useUnmergedTree = true).assertCountEquals(0)
        assertTrue(asked.isEmpty())
    }

    // ================================================================ 설정 '그룹 사진' 칸 · [이 그룹 신고]

    private fun row(role: String, photo: String? = good, extra: String = ""): String =
        """{"team_id":"g-1","name":"새벽반","role":"$role","visibility":"private","join_policy":"open","admin_managed":false,"member_count":3,""" +
            """"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,""" +
            """"invite_by_members":false,"photo_path":${photo?.let { "\"$it\"" } ?: "null"}$extra}"""

    private fun TestScope.settings(role: String, photoSwitch: Boolean = true, suspended: Boolean = false, photo: String? = good, extra: String = ""): GroupSettingsStore {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        var boot = ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup, on = photoSwitch)
        if (suspended) boot = boot.replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":\"시험\"}")
        val mine = """{"status":"ok","mode":"group","teams":[${row(role, photo, extra)}],"requests_out":[]}"""
        h.override = { r ->
            when (r.rpcName) {
                "team_mine" -> mine
                "app_bootstrap" -> boot
                else -> null
            }
        }
        h.signIn(DemoFixtures.DEMO_USER)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        check(groups.isOpen && groups.groups.size == 1) { "시험 조립: group 문 · 그룹 하나" }
        return GroupSettingsStore(groups, "g-1")
    }

    private val pickPhoto: () -> Unit = {}
    private fun actions(pick: (() -> Unit)? = pickPhoto) = GroupSettingsActions({}, {}, {}, {}, pickGroupPhoto = pick)

    // 없으면: 스위치가 꺼진 서버에서도 사진 칸이 서서 그룹장이 not_enabled 오류를 본다(#d_7oTkpPLM8cQ6), 또는 그룹원에게 칸이 선다.
    @Test
    fun photoCardStandsOnlyForStaffWithTheSwitchOn() = runTest {
        data class Case(val name: String, val store: GroupSettingsStore, val pick: (() -> Unit)?, val shown: Boolean)
        val cases = listOf(
            Case("그룹장 + 스위치", settings("owner"), pickPhoto, true),
            Case("부그룹장 + 스위치", settings("deputy"), pickPhoto, true),
            Case("그룹장 + 스위치 꺼짐", settings("owner", photoSwitch = false), pickPhoto, false),
            Case("그룹원", settings("member"), pickPhoto, false),
            Case("고르기 길 없음(Windows · 미리보기)", settings("owner"), null, false),
        )
        for (c in cases) runComposeUiTest {
            setContent { frame(kit()) { GroupSettingsScreen(c.store, actions(c.pick), scrollable = false) }() }
            waitForIdle()
            onAllNodesWithTag(GroupPhotoTags.CARD).assertCountEquals(if (c.shown) 1 else 0)
            if (c.shown) {
                onNodeWithTag(GroupPhotoTags.CHANGE).assertIsEnabled()
                // 〔판 14 · 공통 §4〕 사진이 있어도 [지우기]가 없다.
                onAllNodesWithText("지우기").assertCountEquals(0)
                onNodeWithContentDescription("새벽반 그룹 사진", useUnmergedTree = true).assertExists()
            }
        }
    }

    // 없으면: 정지 계정이 단추를 눌러 서버 거절을 보거나, 정지 한 줄이 칸 안팎에 두 번 선다. 잠금이면 단추가 켜진 채 남는다. 가림이면 새 사진도 못 올린다.
    @Test
    fun suspendedLockedAndHiddenGuides() = runTest {
        val suspended = settings("owner", suspended = true)
        runComposeUiTest {
            setContent { frame(kit()) { GroupSettingsScreen(suspended, actions(), scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupPhotoTags.CHANGE).assertIsNotEnabled()
            onNodeWithTag(GroupPhotoTags.GUIDE).assert(hasAnyDescendant(hasText(GroupManageText.suspended)))
            onAllNodesWithText(GroupManageText.suspended).assertCountEquals(1)
        }
        val locked = settings("owner", extra = ""","photo_locked":true""")
        runComposeUiTest {
            setContent { frame(kit()) { GroupSettingsScreen(locked, actions(), scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupPhotoTags.CHANGE).assertIsNotEnabled()
            onNodeWithTag(GroupPhotoTags.GUIDE).assert(hasAnyDescendant(hasText(GroupPhotoText.locked)))
        }
        val hidden = settings("owner", photo = null, extra = ""","photo_hidden":true""")
        runComposeUiTest {
            setContent { frame(kit()) { GroupSettingsScreen(hidden, actions(), scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupPhotoTags.CHANGE).assertIsEnabled()
            onAllNodesWithText("지우기").assertCountEquals(0)
            onNodeWithTag(GroupPhotoTags.GUIDE).assert(hasAnyDescendant(hasText(GroupPhotoText.hidden)))
        }
        val plain = settings("owner", photo = null)
        runComposeUiTest {
            setContent { frame(kit()) { GroupSettingsScreen(plain, actions(), scrollable = false) }() }
            waitForIdle()
            onAllNodesWithTag(GroupPhotoTags.GUIDE).assertCountEquals(0) // 기준선: photo_hidden 만 다름
        }
    }

    // 없으면: 그룹원이 자기 그룹 사진을 신고할 길이 없거나(§8-5-2), 내가 올린 사진을 나에게 신고하게 한다.
    @Test
    fun reportRowPicksTargetThenOpensTheRightSheet() = runTest {
        val member = settings("member", extra = ""","photo_mine":false""")
        runComposeUiTest {
            setContent { frame(kit()) { GroupSettingsScreen(member, actions(), scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupManageTags.ROW_REPORT).assert(hasAnyDescendant(hasText(GroupManageText.reportGroupRow))).performClick()
            waitForIdle()
            onNodeWithTag(GroupReportTags.TARGET_SHEET).assertExists()
            onNodeWithTag(GroupReportTags.TARGET_NAME).assertExists()
            onNodeWithTag(GroupReportTags.TARGET_PHOTO).performClick()
            waitForIdle()
            onAllNodesWithText(GroupPhotoText.reportPhotoTitle).assertCountEquals(1)
        }
        val mine = settings("member", extra = ""","photo_mine":true""")
        runComposeUiTest {
            setContent { frame(kit()) { GroupSettingsScreen(mine, actions(), scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupManageTags.ROW_REPORT).performClick()
            waitForIdle()
            onAllNodesWithTag(GroupReportTags.TARGET_SHEET).assertCountEquals(0) // 기준선: photo_mine 만 다름 → 고르기 없이 이름 시트
            onNodeWithTag(GroupReportTags.SHEET).assertExists()
        }
        val ownerOwnPhoto = settings("owner", extra = ""","photo_mine":true""")
        runComposeUiTest {
            setContent { frame(kit()) { GroupSettingsScreen(ownerOwnPhoto, actions(), scrollable = false) }() }
            waitForIdle()
            onAllNodesWithTag(GroupManageTags.ROW_REPORT).assertCountEquals(0) // 그룹장 + 내 사진 = 고를 것 없음
        }
    }

    // ================================================================ 순위 리그(폰만 켬)

    private val leagueBody = """{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[
        {"team_id":"g-hidden","name":null,"name_hidden":true,"photo_path":"$good","visible_members":4,"avg_seconds":7200,"total_seconds":28800,"working_count":1,"weekly_goal_hours":40,"is_mine":false,"rank":1},
        {"team_id":"g-plain","name":"보이는 그룹","visible_members":5,"avg_seconds":900,"total_seconds":4500,"working_count":0,"weekly_goal_hours":40,"is_mine":false,"rank":2}
    ]}"""

    private fun TestScope.rankings(): RankingsStore {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.rankings), null)
        h.serverMode = TestServerMode.group
        h.override = { r ->
            when (r.rpcName) {
                "app_bootstrap" -> ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup)
                "team_mine" -> """{"status":"ok","mode":"group","requests_out":[],"teams":[${row("member", photo = null)}]}"""
                "team_league" -> leagueBody
                "my_account" -> """{"status":"ok","rank":{"token":{"group":true,"global":true},"minigame":{"group":true,"global":true},"duel":{"group":true,"global":true}}}"""
                "token_usage_board", "minigame_board", "minigame_yesterday_winner" -> "[]"
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = RankingsStore(h.context, h.storeScope, ScreenTestCollation)
        store.tabDidAppear()
        advanceUntilIdle()
        store.selectScope(com.yehsung.aingcheck.core.stores.rankings.RankingsScope.all)
        advanceUntilIdle()
        return store
    }

    // 없으면: Windows 리그 얼굴이 원에서 네모로 바뀌거나(계약 §8-2-4), 폰에서 이름 가린 그룹의 사진을 신고할 길이 없다.
    @Test
    fun leagueFacesAndFlagsChangeOnlyWhenThePhoneAsks() = runTest {
        for (phone in listOf(false, true)) {
            val store = rankings()
            runComposeUiTest {
                setContent {
                    frame(kit()) {
                        val scope = rememberCoroutineScope()
                        RankingsScreen(store, RankingsMyFace("fox", CharacterMood.Working), scope, onSelectBoard = {}, scrollable = false, isPhone = true, groupPhotos = phone)
                    }()
                }
                waitForIdle()
                val faces = onAllNodesWithTag(GroupPhotoTags.INITIAL, useUnmergedTree = true).fetchSemanticsNodes().size +
                    onAllNodesWithTag(GroupPhotoTags.PHOTO, useUnmergedTree = true).fetchSemanticsNodes().size +
                    onAllNodesWithTag(GroupPhotoTags.AING, useUnmergedTree = true).fetchSemanticsNodes().size
                if (phone) {
                    assertTrue(faces >= 2, "폰: 리그 줄 표지(둥근 네모) — $faces")
                    // 〔B11a〕 깃발 대신 줄을 길게 누른다 → 떠오른 줄 · '신고하기' 메뉴 → 이름 가린 그룹은 사진 신고 창으로 바로.
                    onNodeWithTag(PhoneRankingsTags.leagueRow("g-hidden")).performTouchInput { longClick(durationMillis = 800) }
                    waitForIdle()
                    onNodeWithTag(PhoneRankingsTags.LIFT_REPORT).performClick()
                    waitForIdle()
                    onAllNodesWithTag(PhoneRankingsTags.LIFT_SCRIM).assertCountEquals(0)
                    onAllNodesWithTag(GroupReportTags.TARGET_SHEET).assertCountEquals(0)
                    onAllNodesWithText(GroupPhotoText.reportPhotoTitle).assertCountEquals(1)
                } else {
                    assertEquals(0, faces, "Windows(기본): 리그 얼굴은 원 그대로")
                    // 사진 신고 길이 꺼졌으면 이름 가린 그룹은 신고할 것이 없다 — 길게 눌러도 아무것도 뜨지 않는다.
                    onNodeWithTag(PhoneRankingsTags.leagueRow("g-hidden")).performTouchInput { longClick(durationMillis = 800) }
                    waitForIdle()
                    onAllNodesWithTag(PhoneRankingsTags.LIFT_SCRIM).assertCountEquals(0)
                }
            }
        }
    }

    // ================================================================ 자르기 화면(세 기기 맞춤)

    // 〔아이폰 1.0.24 · 맥 0.4.4 맞춤〕 없으면: 올리는 동안 [취소] · [완료]를 또 눌러 겹쳐 올리거나 화면을 닫아 결과를 못 보고, 하루 한도 · 올리기 실패 한 줄이
    // 자르기 화면 아래 칸에 숨어 보이지 않는다. 기준선: 같은 화면에서 sending 만 다르다.
    @Test
    fun cropScreenKeepsItsLineAndLocksButtonsWhileSending() = runComposeUiTest {
        var sending by mutableStateOf(false)
        var notice by mutableStateOf<String?>(GroupPhotoText.rateLimited)
        var done = 0
        setContent {
            frame(null) {
                GroupPhotoCropScreen(ImageBitmap(40, 30), onCancel = {}, onDone = { _, _ -> done += 1 }, sending = sending, notice = notice)
            }()
        }
        waitForIdle()
        onNodeWithTag(GroupPhotoTags.CROP_NOTICE).assert(hasAnyDescendant(hasText(GroupPhotoText.rateLimited)))
        onNodeWithTag(GroupPhotoTags.CROP_CANCEL).assertIsEnabled()
        onNodeWithTag(GroupPhotoTags.CROP_DONE).assertIsEnabled().performClick()
        waitForIdle()
        assertEquals(1, done, "기준선: 보내지 않는 동안 [완료]가 먹는다")
        assertEquals(0, onAllNodesWithTag(GroupPhotoTags.CROP_PROGRESS).fetchSemanticsNodes().size)

        sending = true
        notice = null
        waitForIdle()
        onNodeWithTag(GroupPhotoTags.CROP_CANCEL).assertIsNotEnabled()
        onNodeWithTag(GroupPhotoTags.CROP_DONE).assertIsNotEnabled()
        onNodeWithTag(GroupPhotoTags.CROP_PROGRESS).assertTextContains(GroupPhotoText.uploading)
        onNodeWithTag(GroupPhotoTags.CROP_DONE).performClick()
        waitForIdle()
        assertEquals(1, done, "올리는 동안 [완료]는 먹지 않는다")
        assertEquals(0, onAllNodesWithTag(GroupPhotoTags.CROP_NOTICE).fetchSemanticsNodes().size)

        sending = false
        notice = GroupPhotoText.uploadFailed
        waitForIdle()
        onNodeWithTag(GroupPhotoTags.CROP_NOTICE).assert(hasAnyDescendant(hasText(GroupPhotoText.uploadFailed)))
        onNodeWithTag(GroupPhotoTags.CROP_DONE).assertIsEnabled()
    }
}
