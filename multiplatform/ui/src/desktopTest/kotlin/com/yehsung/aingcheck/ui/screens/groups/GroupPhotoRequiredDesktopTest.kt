// 계약: .claude/group-photo-required-1211/HANDOFF-common.md §1 · §3 · §4 · §6 · §7 — 결재 #d_m5z8s2VhxRtW · #d_rHCheXp7xG1x
// 〔판 14 · 그룹 만들 때 사진 필수〕 화면 뜻(사진 칸 · 꺼진 단추 누름 · 안내 줄 · 띠 네 갈래 · [지우기] 없음 · 아잉이 표지) + 두 모드 기준 그림.
//  기준 그림 = ui/snapshots/screens/groups/desktop/group-photo-required-*.png(만들기 빈 칸 · 고른 뒤 · 꺼진 단추 누름 · 띠 ① ② · 설정 사진 칸 · 찾기 줄).
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsNodeInteractionsProvider
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.stores.groups.GroupCreateStore
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoBand
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.groups.PublicGroupRowState
import com.yehsung.aingcheck.core.stores.rankings.RankingsScope
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.CharacterArt
import com.yehsung.aingcheck.ui.components.CharacterExpression
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.screens.rankings.RankingsMyFace
import com.yehsung.aingcheck.ui.screens.rankings.RankingsScreen
import com.yehsung.aingcheck.ui.screens.session.kit.AvatarPhotoLoader
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt as LocalKitScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt as KitScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.runBlocking
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.padding
import org.jetbrains.compose.resources.decodeToImageBitmap
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.jetbrains.skia.Color
import org.jetbrains.skia.EncodedImageFormat
import org.jetbrains.skia.Paint
import org.jetbrains.skia.Rect
import org.jetbrains.skia.Surface
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class GroupPhotoRequiredDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    /** 폰 조립과 같은 꼴(그룹 사진 앞머리 있음 · 사진 받기는 늘 실패 = 아잉이). 아잉이 얼굴은 미리 풀어 첫 장부터 그린다(기준 그림이 굳게). */
    private val kit = KitScreenArt(AvatarPhotoLoader { null }, groupPhotoBase = "https://golden.invalid").also { art ->
        runBlocking { checkNotNull(art.bundled.get(CharacterArt.portraitPath("aing", CharacterExpression.Neutral))) { "아잉이 얼굴 그림" } }
    }

    private fun frame(dark: Boolean, heightDp: Int, art: KitScreenArt? = kit, content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(dark, W, heightDp) {
            if (art != null) CompositionLocalProvider(LocalKitScreenArt provides art) { content() } else content()
        }

    /** 고른 사진 대신(384 정사각 JPEG — 라벤더 → 남색 비스듬 + 둥근 해). */
    private val jpeg: ByteArray by lazy {
        val surface = Surface.makeRasterN32Premul(384, 384)
        val canvas = surface.canvas
        for (band in 0 until 8) {
            val t = band / 7f
            val r = (201 + (40 - 201) * t).toInt()
            val g = (184 + (42 - 184) * t).toInt()
            val bl = (255 + (90 - 255) * t).toInt()
            canvas.drawRect(Rect.makeXYWH(0f, band * 48f, 384f, 48f), Paint().apply { color = Color.makeRGB(r, g, bl) })
        }
        canvas.drawCircle(250f, 140f, 70f, Paint().apply { color = Color.makeRGB(255, 214, 120) })
        canvas.drawRect(Rect.makeXYWH(0f, 280f, 384f, 104f), Paint().apply { color = Color.makeRGB(30, 34, 60) })
        val image = surface.makeImageSnapshot()
        checkNotNull(image.encodeToData(EncodedImageFormat.JPEG, 90)).bytes
    }

    // ---------------------------------------------------------------- 조립

    private fun row(role: String, photo: String?, extra: String, name: String, showWork: Boolean): String =
        """{"team_id":"g-1","name":"$name","role":"$role","visibility":"public","join_policy":"open","admin_managed":false,"member_count":6,""" +
            """"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":$showWork,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,""" +
            """"invite_by_members":false,"photo_path":${photo?.let { "\"$it\"" } ?: "null"}$extra}"""

    private fun TestScope.groups(
        role: String = "owner", photoSwitch: Boolean = true, photo: String? = null, extra: String = "", name: String = "주말 스터디",
        showWork: Boolean = true,
    ): Pair<ScreenHarness, GroupsStore> {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        val boot = ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup, on = photoSwitch)
        val mine = """{"status":"ok","mode":"group","teams":[${row(role, photo, extra, name, showWork)}],"requests_out":[]}"""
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
        return h to groups
    }

    private fun TestScope.createStore(
        name: String = "새벽 커피단", photoSwitch: Boolean = true, picked: Boolean = false, nudged: Boolean = false, picking: Boolean = true,
    ): GroupCreateStore {
        val (_, groups) = groups(photoSwitch = photoSwitch)
        val store = GroupCreateStore(groups, photoPicking = picking)
        store.name = name
        if (picked) store.setPhoto(jpeg)
        if (nudged) store.nudgePhoto()
        return store
    }

    private object NoCreate : GroupCreateActions {
        override fun back() = Unit
        override fun openGroup(teamID: String) = Unit
        override fun copy(text: String) = Unit
        override fun share(text: String) = Unit
    }

    private fun infoActions(pick: (() -> Unit)? = {}) = GroupInfoActions({}, {}, {}, {}, {}, pickGroupPhoto = pick)

    /** 보이는 글 · 읽는 말 차례(두 모드 구성 비교). */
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

    /** 칸이 읽히는 말(칸 아래 글은 같은 말이라 읽기에서 숨긴다 — 두 번 읽히지 않게). */
    private fun SemanticsNodeInteractionsProvider.spoken(): String =
        onNodeWithTag(GroupTags.PHOTO_SLOT, useUnmergedTree = true).fetchSemanticsNode()
            .config[SemanticsProperties.ContentDescription].joinToString()

    // ================================================================ 만들기 사진 칸

    // ⑥ 없으면: 고르기 길이 없는 판 · 사진 문이 닫힌 판에도 사진 칸이 서서 만들기가 막힌다.
    @Test
    fun photoSlotStandsOnlyWithAPickerAndTheDoorOpen() = runTest {
        data class Case(val name: String, val store: GroupCreateStore, val pick: (() -> Unit)?, val shown: Boolean)
        val cases = listOf(
            Case("고르기 길 + 문 열림", createStore(), {}, true),
            Case("고르기 길 없음(조립이 넘기지 않음)", createStore(picking = false), null, false),
            Case("문 닫힘", createStore(photoSwitch = false), {}, false),
        )
        for (c in cases) runComposeUiTest {
            setContent { frame(false, CREATE_H) { GroupCreateScreen(c.store, NoCreate, pickPhoto = c.pick) }() }
            waitForIdle()
            onAllNodesWithTag(GroupTags.PHOTO_SLOT).assertCountEquals(if (c.shown) 1 else 0)
            onAllNodesWithTag(GroupTags.CREATE_HINT).assertCountEquals(if (c.shown) 1 else 0)
            if (c.shown) onNodeWithTag(GroupTags.SUBMIT).assertIsNotEnabled() else onNodeWithTag(GroupTags.SUBMIT).assertIsEnabled()
        }
    }

    // ① ② 없으면: 사진 없이 꺼진 [만들기]를 눌러도 아무 일이 없거나(무엇이 빠졌는지 모름), 서버를 부르거나, 사진을 골라도 단추가 켜지지 않는다.
    @Test
    fun pressingTheOffButtonWithoutAPhotoTurnsTheSlotRedThenAPhotoEnablesCreate() = runTest {
        val store = createStore()
        var picks = 0
        runComposeUiTest {
            setContent { frame(false, CREATE_H) { GroupCreateScreen(store, NoCreate, pickPhoto = { picks += 1 }) }() }
            waitForIdle()
            assertEquals(GroupPhotoText.createPick, spoken())

            onNodeWithTag(GroupTags.SUBMIT_NUDGE).performClick()
            waitForIdle()
            assertEquals(1, store.photoNudge, "한 번 흔들림")
            assertEquals(GroupPhotoText.createNeedPhoto, spoken())
            assertEquals(null, store.created)

            onNodeWithTag(GroupTags.PHOTO_SLOT).performClick()
            assertEquals(1, picks, "칸을 누르면 고르기 길")

            store.setPhoto(jpeg)
            waitForIdle()
            assertEquals(GroupPhotoText.createPickedSpoken, spoken())
            onNodeWithTag(GroupTags.SUBMIT).assertIsEnabled()
            onAllNodesWithTag(GroupTags.SUBMIT_NUDGE).assertCountEquals(0)
            onAllNodesWithTag(GroupTags.CREATE_HINT).assertCountEquals(0)
        }
    }

    // ================================================================ 그룹 화면 띠

    // ⑤ 없으면: 그룹원에게 띠가 서거나, 갈래마다 단추가 틀리거나([다시 올리기]가 고르기부터 시킴), Windows 판에 띠가 새로 선다.
    @Test
    fun bandKindsButtonsAndWhoSeesIt() = runTest {
        data class Case(val name: String, val store: GroupSettingsStore, val band: GroupPhotoBand?, val art: KitScreenArt? = kit)
        val (_, failedGroups) = groups()
        failedGroups.holdPhoto("g-1", jpeg)
        val cases = listOf(
            Case("① 사진 없음", GroupSettingsStore(groups().second, "g-1"), GroupPhotoBand.Prompt),
            Case("② 만든 직후 실패", GroupSettingsStore(failedGroups, "g-1"), GroupPhotoBand.Failed),
            Case("③ 가림", GroupSettingsStore(groups(extra = ""","photo_hidden":true""").second, "g-1"), GroupPhotoBand.Hidden),
            Case("④ 잠금", GroupSettingsStore(groups(extra = ""","photo_locked":true""").second, "g-1"), GroupPhotoBand.Locked),
            Case("그룹원", GroupSettingsStore(groups(role = "member").second, "g-1"), null),
            Case("부그룹장", GroupSettingsStore(groups(role = "deputy").second, "g-1"), GroupPhotoBand.Prompt),
            Case("사진 있음", GroupSettingsStore(groups(photo = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg").second, "g-1"), null),
            Case("문 닫힘", GroupSettingsStore(groups(photoSwitch = false).second, "g-1"), null),
            Case("앞머리 없음(Windows)", GroupSettingsStore(groups().second, "g-1"), null, art = null),
        )
        for (c in cases) {
            var picks = 0
            runComposeUiTest {
                setContent { frame(true, INFO_H, art = c.art) { GroupInfoScreen(c.store, infoActions { picks += 1 }, scrollable = false) }() }
                waitForIdle()
                onAllNodesWithTag(GroupTags.PHOTO_BAND).assertCountEquals(if (c.band == null) 0 else 1)
                val band = c.band ?: return@runComposeUiTest
                onAllNodesWithText(band.title).assertCountEquals(1)
                val button = band.button
                onAllNodesWithTag(GroupTags.PHOTO_BAND_BUTTON).assertCountEquals(if (button == null) 0 else 1)
                if (button != null && band != GroupPhotoBand.Failed) {
                    onNodeWithTag(GroupTags.PHOTO_BAND_BUTTON).performClick()
                    assertEquals(1, picks, "${c.name}: [올리기] = 고르기 길")
                }
            }
        }
    }

    // ================================================================ 설정 · 표지

    // 공통 §4 · §7 없으면: 설정에 [지우기]가 남거나, 사진 없는 칸이 이름을 읽거나 아무 말도 하지 않는다.
    @Test
    fun settingsPhotoCardHasNoRemoveAndSpeaksNoPhoto() = runTest {
        val (_, g) = groups()
        val store = GroupSettingsStore(g, "g-1")
        runComposeUiTest {
            setContent { frame(false, SETTINGS_H) { GroupSettingsScreen(store, GroupSettingsActions({}, {}, {}, {}, pickGroupPhoto = {}), scrollable = false) }() }
            waitForIdle()
            onAllNodesWithTag(GroupPhotoTags.CARD).assertCountEquals(1)
            onAllNodesWithText("지우기").assertCountEquals(0)
            onAllNodesWithTag(GroupPhotoTags.AING, useUnmergedTree = true).assertCountEquals(1)
            onAllNodesWithContentDescription(GroupPhotoText.noPhotoSpoken, useUnmergedTree = true).assertCountEquals(1)
        }
    }

    // 대표 상시 규칙(#r_HxsSbcUerv2o): 어둡게 · 밝게는 색만 다르다 — 만들기 세 상태 · 띠 두 갈래의 글 · 말 차례가 두 모드에서 똑같다.
    @Test
    fun darkAndLightSayTheSameThings() = runTest {
        val scenes: List<Pair<String, (Boolean) -> @Composable () -> Unit>> = listOf(
            "만들기 빈 칸" to createStore().let { s -> { dark: Boolean -> frame(dark, CREATE_H) { GroupCreateScreen(s, NoCreate, pickPhoto = {}, reduceMotion = true) } } },
            "만들기 고른 뒤" to createStore(picked = true).let { s -> { dark: Boolean -> frame(dark, CREATE_H) { GroupCreateScreen(s, NoCreate, pickPhoto = {}, reduceMotion = true) } } },
            "만들기 누름" to createStore(nudged = true).let { s -> { dark: Boolean -> frame(dark, CREATE_H) { GroupCreateScreen(s, NoCreate, pickPhoto = {}, reduceMotion = true) } } },
            "띠" to GroupSettingsStore(groups().second, "g-1").let { s -> { dark: Boolean -> frame(dark, INFO_H) { GroupInfoScreen(s, infoActions(), scrollable = false) } } },
        )
        for ((name, scene) in scenes) {
            var dark: List<String> = emptyList()
            var light: List<String> = emptyList()
            runComposeUiTest { setContent { scene(true)() }; waitForIdle(); dark = texts() }
            runComposeUiTest { setContent { scene(false)() }; waitForIdle(); light = texts() }
            assertTrue(dark.isNotEmpty(), "$name 글이 있다")
            assertEquals(dark, light, "$name 두 모드 구성")
        }
    }

    // ================================================================ '만들었어요' 카드 표지(검토 12-11 · REVIEW-1211 안드로이드 한 곳)

    /** 올린 사진을 받을 수 있는 판(앞머리 + 받기가 [jpeg] 를 돌려줌 — 미리 받아 첫 장부터 그린다). */
    private val photoKit: KitScreenArt by lazy {
        KitScreenArt(AvatarPhotoLoader { url -> if (url.endsWith(CREATED_PATH)) jpeg.decodeToImageBitmap() else null }, groupPhotoBase = "https://golden.invalid").also { art ->
            runBlocking {
                checkNotNull(art.bundled.get(CharacterArt.portraitPath("aing", CharacterExpression.Neutral))) { "아잉이 얼굴 그림" }
                checkNotNull(art.groupPhotos.get(checkNotNull(art.groupPhotoURL(CREATED_PATH)))) { "올린 사진" }
            }
        }
    }

    private fun createdCard(name: String, photoPath: String?): @Composable () -> Unit = {
        androidx.compose.foundation.layout.Box(Modifier.padding(16.dp)) {
            GroupCreatedCard(name, "AB12CD34", null, onCopy = {}, onShare = {}, photoPath = photoPath)
        }
    }

    // 없으면(판 14 검토 12-11): 만들기 + 사진 올리기에 성공해도 '만들었어요' 카드 표지가 늘 기본 아잉이다(아이폰 1.0.25 · 맥 0.4.5 와 다름).
    @Test
    fun createdCardShowsTheUploadedPhotoAndAingOnlyWhenTheUploadFailed() {
        for ((photoPath, tag) in listOf(CREATED_PATH to GroupPhotoTags.PHOTO, null to GroupPhotoTags.AING)) runComposeUiTest {
            setContent { frame(false, CARD_H, photoKit) { createdCard("새벽 커피단", photoPath)() }() }
            waitForIdle()
            onAllNodesWithTag(tag, useUnmergedTree = true).assertCountEquals(1)
            onAllNodesWithTag(if (tag == GroupPhotoTags.PHOTO) GroupPhotoTags.AING else GroupPhotoTags.PHOTO, useUnmergedTree = true).assertCountEquals(0)
        }
    }

    private fun createdShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/groups", "group-photo-required-created-photo-${theme(dark)}", W, CARD_H,
        frame(dark, CARD_H, photoKit) { createdCard("새벽 커피단", CREATED_PATH)() },
        frame(dark, CARD_H, photoKit) { createdCard("새벽 커피단", null)() },
        maxChangedFraction = 0.2,
    )

    @Test fun createdPhotoDark() = createdShot(true)
    @Test fun createdPhotoLight() = createdShot(false)

    // ================================================================ 두 모드 기준 그림(검토 캡처 — 공통 §6 · §7)

    private fun theme(dark: Boolean) = if (dark) "dark" else "light"

    private fun createShot(state: String, dark: Boolean, picked: Boolean = false, nudged: Boolean = false) = runTest {
        val scene = createStore(picked = picked, nudged = nudged)
        val other = createStore(name = "한밤 라면단", picked = picked, nudged = nudged)
        W4cDesktopSnapshots.check(
            "screens/groups", "group-photo-required-create-$state-${theme(dark)}", W, CREATE_H,
            frame(dark, CREATE_H) { GroupCreateScreen(scene, NoCreate, pickPhoto = {}, reduceMotion = true) },
            frame(dark, CREATE_H) { GroupCreateScreen(other, NoCreate, pickPhoto = {}, reduceMotion = true) },
        )
    }

    @Test fun createEmptyDark() = createShot("empty", true)
    @Test fun createEmptyLight() = createShot("empty", false)
    @Test fun createPickedDark() = createShot("picked", true, picked = true)
    @Test fun createPickedLight() = createShot("picked", false, picked = true)
    @Test fun createNudgeDark() = createShot("nudge", true, nudged = true)
    @Test fun createNudgeLight() = createShot("nudge", false, nudged = true)

    private fun bandShot(kind: String, dark: Boolean, failed: Boolean) = runTest {
        fun store(name: String): GroupSettingsStore {
            val (_, g) = groups(name = name)
            if (failed) g.holdPhoto("g-1", jpeg)
            return GroupSettingsStore(g, "g-1")
        }
        val scene = store("주말 스터디")
        val other = store("한밤 라면단")
        W4cDesktopSnapshots.check(
            "screens/groups", "group-photo-required-band-$kind-${theme(dark)}", W, INFO_H,
            frame(dark, INFO_H) { GroupInfoScreen(scene, infoActions(), scrollable = false) },
            frame(dark, INFO_H) { GroupInfoScreen(other, infoActions(), scrollable = false) },
        )
    }

    @Test fun bandPromptDark() = bandShot("prompt", true, failed = false)
    @Test fun bandPromptLight() = bandShot("prompt", false, failed = false)
    @Test fun bandFailedDark() = bandShot("failed", true, failed = true)
    @Test fun bandFailedLight() = bandShot("failed", false, failed = true)

    private fun settingsShot(dark: Boolean) = runTest {
        val scene = GroupSettingsStore(groups().second, "g-1")
        // 설정 화면엔 그룹 이름이 없다 — 기준선 = '내 근무 보이기' 스위치만 꺼진 판.
        val other = GroupSettingsStore(groups(showWork = false).second, "g-1")
        val actions = GroupSettingsActions({}, {}, {}, {}, pickGroupPhoto = {})
        W4cDesktopSnapshots.check(
            "screens/groups", "group-photo-required-settings-${theme(dark)}", W, SETTINGS_H,
            frame(dark, SETTINGS_H) { GroupSettingsScreen(scene, actions, scrollable = false) },
            frame(dark, SETTINGS_H) { GroupSettingsScreen(other, actions, scrollable = false) },
        )
    }

    @Test fun settingsDark() = settingsShot(true)
    @Test fun settingsLight() = settingsShot(false)

    @Composable
    private fun discover(firstName: String) {
        val query = remember { TextFieldState("아잉") }
        val rows = listOf(
            DiscoverRowModel("p-1", firstName, "7명 · 주 40시간", approval = false, state = PublicGroupRowState.Joinable, notice = null, isCancelling = false),
            DiscoverRowModel("p-2", "아잉 디자인", "12명 · 주 30시간", approval = true, state = PublicGroupRowState.Joinable, notice = null, isCancelling = false),
            DiscoverRowModel("p-3", "아잉 새벽반", "4명 · 주 20시간", approval = true, state = PublicGroupRowState.Requested,
                notice = GroupListText.requested, isCancelling = false),
        )
        GroupDiscoverContent(
            query = query, body = DiscoverBody.Rows, rows = rows, loadedQuery = "아잉", notice = null, noticeIsError = false, showWork = null,
            reportAvailable = true, hasMore = false, isLoadingMore = false, loadMoreFailed = false, isLoading = false,
            onBack = {}, onJoin = {}, onCancel = {}, onReport = {}, onMore = {}, onRetry = {},
        )
    }

    private fun discoverShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/groups", "group-photo-required-discover-${theme(dark)}", W, DISCOVER_H,
        frame(dark, DISCOVER_H) { discover("아잉 개발") },
        frame(dark, DISCOVER_H) { discover("아잉 기획") },
    )

    @Test fun discoverDark() = discoverShot(true)
    @Test fun discoverLight() = discoverShot(false)

    // 공통 §7 없으면: 찾기 줄 표지에 첫 글자가 남는다(사진 없는 그룹 = 아잉이 얼굴).
    @Test
    fun discoverRowsShowAingNotInitials() = runComposeUiTest {
        setContent { frame(true, DISCOVER_H) { discover("아잉 개발") }() }
        waitForIdle()
        assertEquals(3, onAllNodesWithTag(GroupPhotoTags.AING, useUnmergedTree = true).fetchSemanticsNodes().size)
        onAllNodesWithTag(GroupPhotoTags.INITIAL, useUnmergedTree = true).assertCountEquals(0)
        assertNotNull(kit.bundled.peek(CharacterArt.portraitPath("aing", CharacterExpression.Neutral)))
    }

    // ---------------------------------------------------------------- 순위 리그 줄(사진 없는 그룹 = 아잉이 · 공통 §7 검토 캡처)

    private fun leagueBody(first: String) = """{"status":"ok","week_start":"2026-12-07","min_visible":3,"rows":[
        {"team_id":"g-a","name":"$first","visible_members":6,"avg_seconds":61200,"total_seconds":367200,"working_count":2,"weekly_goal_hours":40,"is_mine":false,"rank":1},
        {"team_id":"g-1","name":"주말 스터디","visible_members":6,"avg_seconds":43200,"total_seconds":259200,"working_count":1,"weekly_goal_hours":40,"is_mine":true,"rank":2},
        {"team_id":"g-c","name":"아침 달리기","visible_members":4,"avg_seconds":21600,"total_seconds":86400,"working_count":0,"weekly_goal_hours":30,"is_mine":false,"rank":3}
    ]}"""

    private fun TestScope.league(first: String): RankingsStore {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.rankings), null)
        h.serverMode = TestServerMode.group
        h.override = { r ->
            when (r.rpcName) {
                "app_bootstrap" -> ServerModeFixtures.withTeamPhoto(ServerModeFixtures.appBootstrapGroup)
                "team_mine" -> """{"status":"ok","mode":"group","requests_out":[],"teams":[${row("member", null, "", "주말 스터디", true)}]}"""
                "team_league" -> leagueBody(first)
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
        store.selectScope(RankingsScope.all)
        advanceUntilIdle()
        return store
    }

    @Composable
    private fun leagueScene(store: RankingsStore) {
        val scope = rememberCoroutineScope()
        RankingsScreen(store, RankingsMyFace("aing", CharacterMood.Working), scope, onSelectBoard = {}, scrollable = false, isPhone = true, groupPhotos = true)
    }

    private fun leagueShot(dark: Boolean) = runTest {
        val scene = league("새벽 코딩")
        val other = league("새벽 기획")
        W4cDesktopSnapshots.check(
            "screens/groups", "group-photo-required-league-${theme(dark)}", W, LEAGUE_H,
            frame(dark, LEAGUE_H) { leagueScene(scene) },
            frame(dark, LEAGUE_H) { leagueScene(other) },
        )
    }

    @Test fun leagueDark() = leagueShot(true)
    @Test fun leagueLight() = leagueShot(false)

    // 공통 §7 없으면: 순위 리그 줄 표지에 첫 글자가 남는다.
    @Test
    fun leagueRowsShowAingNotInitials() = runTest {
        val store = league("새벽 코딩")
        runComposeUiTest {
            setContent { frame(true, LEAGUE_H) { leagueScene(store) }() }
            waitForIdle()
            assertTrue(onAllNodesWithTag(GroupPhotoTags.AING, useUnmergedTree = true).fetchSemanticsNodes().size >= 3, "리그 세 줄 = 아잉이")
            onAllNodesWithTag(GroupPhotoTags.INITIAL, useUnmergedTree = true).assertCountEquals(0)
        }
    }

    private companion object {
        const val LEAGUE_H = 440
        const val W = 390
        const val CREATE_H = 860
        const val CARD_H = 360
        const val CREATED_PATH = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
        const val INFO_H = 420
        const val SETTINGS_H = 520
        const val DISCOVER_H = 420
    }
}
