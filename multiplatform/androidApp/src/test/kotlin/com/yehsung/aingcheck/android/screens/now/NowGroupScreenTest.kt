// 화면 자리: layout-B.md(B안) ① 지금 탭 · 계약 server-contract.md §3-2 team_mine · §3-3 team_status_board · my_work_state (g1) · WBS WP-06 시험 줄(UI 스냅숏 · 짝 게이트)
// 〔판 10 · WP-06〕 지금 탭 group 모드 화면 — 의미 트리로 잰다(픽셀 골든은 켜는 날 전 화면이 그대로라 기존 골든이 판 9 모습을 지킨다):
//  · 그룹 카드: 〔다음 판 · 대표 #d_IfKcSmb5GTMo〕 맨 위 칩 줄 없음 — 카드 첫 줄 이름(▾) 팝업(내 그룹 · 고른 그룹 체크 · '+ 그룹')으로 고른다 ·
//    이름 · 배지 · [대화방 n][초대][순위] · 톱니 · 카드/단추가 등록된 목적지를 연다.
//  · 개인 카드: 칩 · 팝업 없음 · 안내 카드 [만들기][찾기][코드] · 목표 없는 내 카드(연필 · % 없음) · 근무 단추가 켜져 있다(짝 게이트 — 실제 PhoneWorkController).
//  · 그룹장 연필 있음 / 그룹원 · 운영자 관리 그룹 연필 없음 · 운영자 관리 그룹은 [초대] 없음.
//  · legacy(문 닫힘): 칩 · 카드가 없다(판 9 모습).
// 〔합친 뒤〕 [초대] → WP-08 초대 시트(역할표 그대로 — invite_by_members 그룹원도) · [대화방 n] = WP-12 입구 단추(대화방 스토어의 안 읽은 수 — 칩과 같은 값) ·
//  그룹 한 줄 알림(GroupsStore.notice — 닫기 · 보인 뒤 떠나면 걷힘) · 정지면 [+ 그룹] · [초대] · 목표 연필 · 개인 카드 단추 없음(읽기 · 대화방 입구는 그대로).
package com.yehsung.aingcheck.android.screens.now

import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.Density
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.runtime.CompositionLocalProvider
import com.yehsung.aingcheck.core.stores.now.NowLastSeenStorage
import com.yehsung.aingcheck.core.wire.models.WorkStatus
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.screens.groups.GroupManageDest
import com.yehsung.aingcheck.android.screens.groups.groupInviteDestination
import com.yehsung.aingcheck.core.foundation.identity.ClientIdentity
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.foundation.platform.InstallationIdentity
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.foundation.platform.SingleInstanceGuard
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.rules.text.RulesWireTextRules
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.session.SessionPrefsKeys
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionVaultKeys
import com.yehsung.aingcheck.core.session.app.AppInfo
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.me.RubyBalanceCell
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowTodoStorage
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.core.stores.now.todo.JvmTodoFileSystem
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.feature.phone.work.PhoneWorkController
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.vault.InMemoryTokenVault
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.MockEngineConfig
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.nio.file.Files
import java.util.Base64
import java.util.concurrent.Executors
import android.graphics.Bitmap
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.test.espresso.Espresso

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h800dp-xhdpi")
class NowGroupScreenTest {
    private val me = "d0000000-0000-4000-8000-000000000001"
    private val clock = SessionClock.fixed(SessionClock.demoInstant)
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "now-group-harness").apply { isDaemon = true } }
    private val dispatcher = executor.asCoroutineDispatcher()
    private val scope = CoroutineScope(SupervisorJob() + dispatcher)
    private val todoDir: File = Files.createTempDirectory("aingcheck-now-group-todo").toFile()

    /** 장면 칸(시험이 load 전에 고른다). */
    @Volatile private var groupMode = true
    @Volatile private var teams: List<String> = emptyList()
    @Volatile private var myWorkBody: String = MY_WORK_OFF
    /** 〔합친 뒤〕 정지(app_bootstrap.me.suspended) · 대화방 안 읽은 수(team_chat_unread) 장면 칸. */
    @Volatile private var suspended = false
    @Volatile private var chatUnreadBody: String = """{"status":"ok","items":[]}"""

    private fun group(
        id: String, name: String, role: String, adminManaged: Boolean = false, unread: Int = 0, visibility: String = "public", inviteCode: String? = null,
    ): String {
        val invite = inviteCode?.let { """{"code":"$it","expires_at":null,"max_uses":null,"uses":0,"link":"https://aing-check.vercel.app/g/$it"}""" } ?: "null"
        return """{"team_id":"$id","name":"$name","role":"$role","visibility":"$visibility","join_policy":"open","admin_managed":$adminManaged,"member_count":6,""" +
            """"member_cap":50,"weekly_goal_hours":20,"invite":$invite,"pending_requests":0,"chat_unread":$unread}"""
    }

    private val board = """{"status":"ok","team":{"team_id":"g-1","name":"주말 스터디","weekly_goal_hours":20,"member_count":6,"my_role":"owner"},
        "week_start":"2026-09-14","now":"2026-09-17T05:05:00Z","members":[
        {"user_id":"$me","display_name":"나","avatar_url":null,"character":"aing","status_message":null,"role":"owner","center":null,"focus_mode":false,"badge":null,
         "work":{"visible":true,"is_working":false,"working_since":null,"today_seconds":3600,"week_seconds":7200,"stale":false}},
        {"user_id":"u-dana","display_name":"다나","avatar_url":null,"character":"fox","status_message":null,"role":"deputy","center":null,"focus_mode":false,"badge":null,
         "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":4800,"week_seconds":93900,"stale":false}}]}"""

    private fun reply(path: String): Pair<Int, String> {
        val rpc = path.substringAfter("/rest/v1/rpc/", "")
        return when {
            rpc == "client_release" -> 200 to """{"status":"ok","platform":"android","min_build":1,"latest_build":1}"""
            rpc == ServerModeFixtures.APP_BOOTSTRAP ->
                200 to if (!groupMode) ServerModeFixtures.appBootstrapLegacy else if (suspended) SUSPENDED_BOOTSTRAP else ServerModeFixtures.appBootstrapGroup
            // 대화방 안 읽은 수(대화방 스토어가 부를 때만 — 이 시험은 부르는 자리를 직접 정한다).
            rpc == "team_chat_unread" -> 200 to chatUnreadBody
            rpc == ServerModeFixtures.TEAM_MINE ->
                if (groupMode) 200 to """{"status":"ok","mode":"group","teams":[${teams.joinToString(",")}],"requests_out":[]}""" else 404 to MISSING
            rpc == "register_device_fcm" -> 200 to """{"status":"ok","device_id":"dev-1"}"""
            rpc == "app_user_directory" -> 200 to "[]"
            rpc == "team_status_board" -> 200 to board
            rpc == "my_work_state" -> 200 to myWorkBody
            // 앞으로 올 때 생존 신호(근무 중 아님) — 함수 없음으로 답하면 폰 근무 단추 자체가 숨는다(phoneWorkAvailable=false).
            rpc == "work_phone_touch" -> 200 to """{"status":"not_working","last":null}"""
            rpc == "todo_sync" -> 200 to """{"status":"ok","items":[],"watermark_ms":1,"rejected":[],"full":true}"""
            path.endsWith("/rest/v1/memberships") -> 200 to """[{"team_id":"team-1","role":"member","teams":{"name":"아잉 데모팀","weekly_goal_hours":40}}]"""
            path.startsWith("/rest/v1/work_") -> 200 to "[]"
            else -> 404 to MISSING
        }
    }

    /** 받은 요청 경로(시험 조립이 멈췄을 때 문구에 싣는다). */
    private val paths = java.util.Collections.synchronizedList(mutableListOf<String>())

    private val engine = MockEngine(
        MockEngineConfig().apply {
            dispatcher = this@NowGroupScreenTest.dispatcher
            addHandler { request ->
                paths += request.url.encodedPath
                val (status, text) = reply(request.url.encodedPath)
                respond(text, HttpStatusCode.fromValue(status), headersOf(HttpHeaders.ContentType, "application/json"))
            }
        },
    )
    private val vault = InMemoryTokenVault()
    private val prefs = object : KeyValueStore {
        val values = HashMap<String, Any>()
        override fun getString(key: String) = values[key] as? String
        override fun putString(key: String, value: String) { values[key] = value }
        override fun getLong(key: String) = values[key] as? Long
        override fun putLong(key: String, value: Long) { values[key] = value }
        override fun getBoolean(key: String) = values[key] as? Boolean
        override fun putBoolean(key: String, value: Boolean) { values[key] = value }
        override fun remove(key: String) { values.remove(key) }
    }
    private val session = newSession()

    private fun newSession() = SessionStore(
        service = SupabaseWorkService("https://demo.invalid", "stub-anon-key", HttpClient(engine) { SupabaseWorkService.clientConfig(this) },
            { clock.now() }, RulesWireTextRules, { "ABCDEF12-0000-4000-8000-000000000000" }),
        vault = vault, prefs = prefs,
        appInfo = AppInfo(ClientIdentity(ClientPlatform.ANDROID, 1, "0.1.0"), "Android 16"),
        installationIdentity = object : InstallationIdentity { override fun installationId() = "d0000000-0000-4000-8000-0000000000aa" },
        clock = clock,
        instanceGuard = object : SingleInstanceGuard {
            override fun tryAcquire() = true
            override fun release() {}
        },
        parentScope = scope,
    )
    private val context = SessionContext(session)
    private lateinit var store: NowStore
    private lateinit var controller: PhoneWorkController
    /** 앱 조립과 같은 짝(그룹 스토어 위 대화방 스토어) — 지금 탭 한 줄 알림 · [대화방 n]. */
    private lateinit var groups: GroupsStore
    private lateinit var teamChat: TeamChatStore

    /** 조립(AppScreens.PhoneNowWork)과 같은 옮김 — 판정은 실제 PhoneWorkController 가 한다(짝 게이트의 스토어 몫). */
    private val work: NowWorkActions
        get() = object : NowWorkActions {
            override val showsWorkControl: Boolean get() = controller.showsWorkControl
            override val showsDisabledWorkControlForNoTeam: Boolean get() = controller.showsDisabledWorkControlForNoTeam
            override val isMyWorkOpen: Boolean get() = controller.isMyWorkOpen
            override val myWorkOrigin: NowWorkOrigin get() = controller.myWorkOrigin
            override val isPushDenied: Boolean = false
            override suspend fun clockIn() = controller.clockIn()
            override suspend fun clockOut() = controller.clockOut()
        }

    private fun load() {
        runBlocking(dispatcher) {
            val exp = (clock.now().timeIntervalSince1970 + 3_600).toLong()
            val b64 = Base64.getUrlEncoder().withoutPadding()
            vault.write("hdr." + b64.encodeToString("""{"sub":"$me","exp":$exp}""".toByteArray()) + ".sig", SessionVaultKeys.accessToken)
            vault.write("r0", SessionVaultKeys.refreshToken)
            prefs.putString(SessionPrefsKeys.userID, me)
            session.launch()
            check(session.phase == SessionPhase.SignedIn)
            withTimeoutOrNull(10_000) { while (session.profile?.groupsLoaded != true || session.serverGate.state.isGroupMode != groupMode) delay(10) }
            check(session.profile?.groupsLoaded == true && session.serverGate.state.isGroupMode == groupMode) {
                "시험 조립: 소속 · 서버 문을 기다리다 멈췄다 — profile=${session.profile} mode=${session.serverGate.state.mode} paths=$paths"
            }
            groups = GroupsStore(context, scope)
            teamChat = TeamChatStore(context, groups, scope)
            store = NowStore(context, scope, NowTodoStorage(todoDir.absolutePath, JvmTodoFileSystem()), lastSeenStorage = lastSeen)
            controller = PhoneWorkController(store, RubyBalanceCell())
            store.phoneWork = controller
            store.appDidBecomeActive()
            withTimeout(10_000) { while (!(store.hasFinishedRefreshAttempt && !store.isRefreshing)) delay(10) }
        }
    }

    /** 〔판 22〕 마지막에 본 '지금' 파일(null = 이 기능이 없는 조립 — 다른 시험들). */
    private var lastSeen: MemoryLastSeen? = null

    private class MemoryLastSeen(@Volatile var text: String? = null) : NowLastSeenStorage {
        override fun read(): String? = text
        override fun write(text: String) { this.text = text }
        override fun remove() { text = null }
    }

    /** 같은 기기에서 앱을 다시 켠 순간(서버에 아직 아무것도 안 물었다 — 실행 확인도 안 끝났다). */
    private fun restart() {
        val fresh = SessionContext(newSession())
        groups = GroupsStore(fresh, scope)
        teamChat = TeamChatStore(fresh, groups, scope)
        store = NowStore(fresh, scope, NowTodoStorage(todoDir.absolutePath, JvmTodoFileSystem()), lastSeenStorage = lastSeen)
        controller = PhoneWorkController(store, RubyBalanceCell())
        store.phoneWork = controller
    }

    /** 칸들의 위 · 아래 자리(dp). 그룹 카드는 답 전([NowGroupTags.SAVED_CARD])과 뒤([NowGroupTags.GROUP_CARD])의 표식이 다르다. */
    @OptIn(ExperimentalTestApi::class)
    private fun places(fontScale: Float): Map<String, Pair<Float, Float>> {
        val found = LinkedHashMap<String, Pair<Float, Float>>()
        runComposeUiTest {
            setContent {
                CompositionLocalProvider(LocalDensity provides Density(2f, fontScale)) { AingTheme(dark = false) { nowScreen() } }
            }
            waitForIdle()
            val group = if (onAllNodesWithTag(NowGroupTags.SAVED_CARD).fetchSemanticsNodes().isEmpty()) NowGroupTags.GROUP_CARD else NowGroupTags.SAVED_CARD
            for ((name, tag) in listOf("내 카드" to NowTags.STATUS_CARD, "그룹 카드" to group, "할 일" to NowTags.TODO_FIELD)) {
                val b = onNodeWithTag(tag).fetchSemanticsNode().let { it.positionInRoot.y to it.positionInRoot.y + it.size.height }
                found[name] = b
            }
        }
        return found
    }

    /** 〔판 22 · 대표 #d_k4xs0wi71Lmo〕 서버 답 앞뒤로 칸의 자리가 같다(큰 글자 포함) — 답이 와도 아래가 밀리지 않는다. */
    @Test
    fun theFirstScreenStandsWhereTheAnsweredScreenStands() {
        teams = listOf(group("g-1", "주말 스터디", role = "owner", inviteCode = "ABCD2345"))
        lastSeen = MemoryLastSeen()
        load()
        val answered = listOf(1f, 1.5f).associateWith(::places)
        restart()
        assertEquals("전제: 이번 실행은 아직 아무것도 안 받았다", null, store.myWork)
        for ((scale, places) in answered) assertEquals("글자 크기 $scale", places, places(scale))
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun theFirstScreenShowsTheLastValuesAndNothingCanBePressed() {
        teams = listOf(group("g-1", "주말 스터디", role = "owner", inviteCode = "ABCD2345"))
        lastSeen = MemoryLastSeen()
        load()
        restart()
        show {
            onNodeWithTag(NowGroupTags.SAVED_CARD).assert(hasContentDescription("주말 스터디, 1명 근무 중 · 방금"))
            onNodeWithTag(NowTags.WORK_START).assertExists().assertIsNotEnabled()
            onNodeWithText(NowText.groupNobodyWorking).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PERSONAL_CARD).assertDoesNotExist()
            for (x in listOf(0.2f, 0.5f, 0.8f)) for (y in listOf(0.2f, 0.85f)) {
                onNodeWithTag(NowGroupTags.SAVED_CARD).performTouchInput { click(Offset(width * x, height * y)) }
            }
            onNodeWithTag(NowTags.WORK_START).performTouchInput { click() }
            waitForIdle()
            assertEquals("서버가 답하기 전인데 눌렸다", emptyList<String>(), opened)
            assertNull(store.pendingWork)
        }
    }

    /** 저장한 것이 없으면(새로 설치) 자리만 — 거짓 글이 없다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun theVeryFirstLaunchShowsOnlyPlaces() {
        teams = listOf(group("g-1", "주말 스터디", role = "owner"))
        load()
        lastSeen = MemoryLastSeen()
        restart()
        show {
            onNodeWithTag(NowGroupTags.SAVED_CARD).assertExists()
            onNodeWithTag(NowTags.WORK_START).assertIsNotEnabled()
            for (text in listOf("주말 스터디", NowText.groupNobodyWorking, NowText.notWorking, "0:00:00")) onNodeWithText(text).assertDoesNotExist()
            onNodeWithTag(NowTags.WORKING_FACES).assertDoesNotExist()
        }
    }

    @After
    fun close() {
        scope.cancel()
        executor.shutdownNow()
        todoDir.deleteRecursively()
    }

    private val opened = mutableListOf<String>()
    private val nav = NowGroupNav(
        openGroups = { opened += "groups" },
        openGroup = { opened += "group:$it" },
        openCreate = { opened += "create" },
        openFind = { opened += "find" },
        openJoin = { opened += "join" },
        openChat = { opened += "chat:$it" },
        openInvite = { opened += "invite:$it" },
        openRankings = { opened += "rankings" },
        openSettings = { opened += "settings:$it" },
    )

    @Composable
    private fun nowScreen() =
        NowScreen(store, work, characterID = null, onTalk = {}, onEditGoal = { opened += "goal" }, onOpenUpdate = {}, groupNav = nav, groups = groups, teamChat = teamChat)

    @OptIn(ExperimentalTestApi::class)
    private fun show(block: androidx.compose.ui.test.ComposeUiTest.() -> Unit) = runComposeUiTest {
        setContent { AingTheme(dark = false) { nowScreen() } }
        waitForIdle()
        block()
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun groupCardChipsAndOwnerPencil() {
        teams = listOf(
            group("g-1", "주말 스터디", role = "owner", unread = 3, inviteCode = "ABCD2345"),
            // 운영자 관리 그룹은 코드가 실려 와도 [초대]가 없다(B안).
            group("g-2", "호두 연구소", role = "member", adminManaged = true, unread = 12, inviteCode = "SOMA0015"),
        )
        load()
        assertTrue(store.groupsOpen)
        show {
            onNodeWithTag(OLD_CHIPS).assertDoesNotExist() // 〔다음 판〕 맨 위 칩 줄 없음
            onNodeWithTag(NowGroupTags.PICKER).assert(hasContentDescription("주말 스터디")).assert(hasClickLabel(NowText.pickerHint))
            onNodeWithTag(NowGroupTags.PICKER_MENU).assertDoesNotExist() // 누르기 전엔 팝업 없음
            onNodeWithTag(NowGroupTags.PICKER).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.pickerItem("g-1")).assertIsSelected()
            onNodeWithTag(NowGroupTags.pickerItem("g-2")).assertIsNotSelected()
            onNodeWithTag(NowGroupTags.PICKER_ADD).assertExists()
            assertEquals(
                "팝업 차례 = team_mine 순서 → '+ 그룹'(아이폰 pickerEntries)",
                listOf(NowGroupTags.pickerItem("g-1"), NowGroupTags.pickerItem("g-2"), NowGroupTags.PICKER_ADD),
                onAllNodes(hasTestTagStartingWith("now-group-picker-")).fetchSemanticsNodes().map { it.config[SemanticsProperties.TestTag] }
                    .filter { it != NowGroupTags.PICKER_MENU },
            )
            onNodeWithText("호두 연구소 12").assertDoesNotExist() // 팝업 줄은 이름만(인원 · 안 읽은 수 없음)
            Espresso.pressBack()
            waitForIdle()
            onNodeWithTag(NowGroupTags.PICKER_MENU).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.GROUP_CARD).assertExists()
            onNodeWithText("그룹장").assertDoesNotExist() // 〔B3〕 역할 칩은 그룹 화면에만
            onNodeWithText("1명 근무 중 · 다나").assertExists() // 보이는 근무 중 그룹원
            // [대화방 n] = WP-12 입구 단추(대화방 스토어 — team_chat_unread 전에는 team_mine.chat_unread 3).
            onNodeWithTag(TeamChatTags.entry("g-1")).assert(hasContentDescription(TeamChatText.rowAccessibility("주말 스터디", 3, false)))
            onNodeWithTag(NowGroupTags.GROUP_INVITE).assertExists()
            onNodeWithTag(NowGroupTags.GROUP_RANKING).assertExists()
            onNodeWithTag(NowGroupTags.GROUP_SETTINGS).assertDoesNotExist() // 〔B3〕 톱니 없음(설정 = 그룹 화면 머리 톱니)
            onNodeWithTag(NowGroupTags.PERSONAL_CARD).assertDoesNotExist()
            onNodeWithTag(NowTags.EDIT_GOAL).assertExists() // 그룹장 연필
            onNodeWithTag(NowTags.TEAM_JOIN).assertDoesNotExist()
            onNodeWithContentDescription("주말 스터디 목표 · 1인당 주 20시간", substring = true).assertExists()

            onNodeWithTag(TeamChatTags.entry("g-1")).performClick()
            onNodeWithTag(NowGroupTags.GROUP_INVITE).performClick()
            onNodeWithTag(NowGroupTags.GROUP_RANKING).performClick()
            onNodeWithTag(NowGroupTags.PICKER).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.PICKER_ADD).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.PICKER_MENU).assertDoesNotExist() // 고르면 닫힌다
            // [초대] = 그 그룹의 초대 시트(공유 시트는 시트 안 [초대 링크 보내기] — 서버 링크 그대로, ◇38).
            assertEquals(listOf("chat:g-1", "invite:g-1", "rankings", "groups"), opened)

            // 이름 팝업으로 호두 연구소(운영자 관리 · 그룹원)를 고른다 → 카드 이름이 바뀜 · 연필 없음 · [초대] 없음 · 배지 '운영자 관리'.
            onNodeWithTag(NowGroupTags.PICKER).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.pickerItem("g-2")).performClick()
            waitForIdle()
            runBlocking(dispatcher) { withTimeout(10_000) { while (store.membership?.teamID != "g-2" || store.isRefreshing) delay(10) } }
            waitForIdle()
            onNodeWithTag(NowGroupTags.PICKER).assert(hasContentDescription("호두 연구소"))
            onNodeWithTag(NowGroupTags.PICKER).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.pickerItem("g-2")).assertIsSelected()
            onNodeWithTag(NowGroupTags.pickerItem("g-1")).assertIsNotSelected()
            Espresso.pressBack()
            waitForIdle()
            onNodeWithText("운영자 관리").assertExists()
            onNodeWithTag(NowGroupTags.GROUP_INVITE).assertDoesNotExist()
            onNodeWithTag(NowTags.EDIT_GOAL).assertDoesNotExist()
        }
        assertEquals("g-2", session.profile?.selectedGroupID)
    }

    /**
     * 〔B3 · 동작 바뀜 — 대표 #d_4ipI2nzxoLHP〕 카드 머리(이름 줄)를 누르면 그룹 화면 · 이름(▾)은 그룹 고르기(겹치지 않는다) ·
     * 머리 오른쪽 = 근무 중 얼굴(최대 3) + › — 톱니 · 역할 칩 없음. 옛 머리(톱니 · '그룹장')면 실패한다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun groupCardHeadOpensTheGroupWithWorkingFacesInsteadOfGearAndRole() {
        teams = listOf(group("g-1", "주말 스터디", role = "owner", unread = 3, inviteCode = "ABCD2345"))
        load()
        show {
            onNodeWithTag(NowGroupTags.GROUP_SETTINGS).assertDoesNotExist()
            onNodeWithText(NowText.roleOwner).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.GROUP_FACES, useUnmergedTree = true).assertExists()
            val working = store.teamMembers.filter { it.workVisible && !it.suspended && it.status == WorkStatus.working }
            assertTrue("근무 중 그룹원이 있는 장면이어야 한다", working.isNotEmpty())
            for (m in working.take(3)) onNodeWithTag(NowGroupTags.groupFace(m.id), useUnmergedTree = true).assertExists()
            // 이름(▾) = 그룹 고르기 팝업 — 그룹 화면으로 가지 않는다.
            onNodeWithTag(NowGroupTags.PICKER).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.PICKER_MENU).assertExists()
            Espresso.pressBack()
            waitForIdle()
            assertEquals(emptyList<String>(), opened)
            // 머리 줄 오른쪽(얼굴 · ›)을 누르면 그룹 화면 — 머리 줄 누름의 일부다.
            onNodeWithContentDescription(NowText.groupOpenDetail("주말 스터디")).assertExists()
            onNodeWithTag(NowGroupTags.GROUP_FACES, useUnmergedTree = true).performClick()
            waitForIdle()
            assertEquals(listOf("group:g-1"), opened)
        }
    }

    /** 〔B3〕 머리 얼굴 차례: 다른 사람 먼저 · 나는 끝 · 최대 3. */
    @Test
    fun groupHeadFacesPutMeLastAndKeepThree() {
        assertEquals(listOf("a", "b", "c"), NowGroupRules.headFaces(listOf("me", "a", "b", "c")) { it == "me" })
        assertEquals(listOf("a", "me"), NowGroupRules.headFaces(listOf("me", "a")) { it == "me" })
        assertEquals(emptyList<String>(), NowGroupRules.headFaces(emptyList<String>()) { it == "me" })
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun memberHasNoPencil() {
        teams = listOf(group("g-1", "주말 스터디", role = "member"))
        load()
        show {
            onNodeWithTag(NowGroupTags.GROUP_CARD).assertExists()
            onNodeWithTag(NowTags.EDIT_GOAL).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.GROUP_INVITE).assertDoesNotExist() // 그룹원 · 코드 없음
            // 그룹이 하나여도 같은 팝업(그 그룹 체크 + '+ 그룹' — 아이폰 · 맥과 같음).
            onNodeWithTag(NowGroupTags.PICKER).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.pickerItem("g-1")).assertIsSelected()
            onNodeWithTag(NowGroupTags.PICKER_ADD).assertExists()
        }
    }

    // 없으면: 초대 허용(invite_by_members) 그룹의 그룹원이 지금 탭에서 초대를 못 꺼내거나(시트 · 상세는 꺼내는데) · 공유만 열려 코드 · 만료가 안 보인다.
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun inviteByMembersMemberOpensTheInviteSheet() {
        teams = listOf(group("g-1", "주말 스터디", role = "member", inviteCode = "ABCD2345"))
        load()
        show {
            onNodeWithTag(NowGroupTags.GROUP_INVITE).assertExists().performClick()
            onNodeWithTag(NowTags.EDIT_GOAL).assertDoesNotExist()
            waitForIdle()
            assertEquals(listOf("invite:g-1"), opened)
        }
    }

    /**
     * 부른 자리(지금 탭 뿌리 NowHomeEntry — 조립 그대로): [초대] 는 WP-08 초대 시트 목적지(`groupInviteDestination`), [대화방 n] 은 그 방(Dest.TeamChat).
     * 대화방 스토어가 `team_chat_unread`(7)를 받으면 카드 단추와 칩이 같은 수를 말한다(team_mine 의 3 이 남지 않는다).
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun homeEntryOpensTheInviteSheetAndRoomWithTheChatStoreCount() {
        teams = listOf(group("g-1", "주말 스터디", role = "owner", unread = 3, inviteCode = "ABCD2345"))
        chatUnreadBody = """{"status":"ok","items":[{"team_id":"g-1","unread":7,"last":null}]}"""
        load()
        val dests = mutableListOf<Any>()
        runComposeUiTest {
            setContent {
                AingTheme(dark = false) {
                    NowHomeEntry(store, work, characterID = null, open = { dests += it }, openRoute = {}, groups = groups, teamChat = teamChat)
                }
            }
            waitForIdle()
            onNodeWithTag(TeamChatTags.entry("g-1")).assert(hasContentDescription(TeamChatText.rowAccessibility("주말 스터디", 3, false)))
            runBlocking(dispatcher) { withTimeout(10_000) { teamChat.refreshUnread()?.join() } }
            waitForIdle()
            onNodeWithTag(TeamChatTags.entry("g-1")).assert(hasContentDescription(TeamChatText.rowAccessibility("주말 스터디", 7, false)))
            onNodeWithTag(NowGroupTags.GROUP_INVITE).performClick()
            onNodeWithTag(TeamChatTags.entry("g-1")).performClick()
            waitForIdle()
        }
        assertEquals(listOf<Any>(groupInviteDestination("g-1"), Dest.TeamChat("g-1")), dests)
        assertEquals(GroupManageDest.Invite("g-1"), dests.first())
    }

    /**
     * 없으면: 그룹에서 나오거나 · 내보내지거나 · 해산한 뒤 지금 탭이 아무 말도 안 하거나(WP-03 · WP-08 이 남긴 한 줄이 보이는 곳이 없다) ·
     * 닫아도 남거나 · 한 번 본 줄이 돌아올 때마다 다시 선다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun groupNoticeShowsDismissesAndClearsAfterShown() {
        teams = listOf(group("g-1", "주말 스터디", role = "owner"))
        load()
        val left = GroupManageText.leftNotice("점심반")
        val gone = GroupManageText.goneNotice("새벽반")
        groups.postNotice(left)
        val visible = mutableStateOf(true)
        runComposeUiTest {
            setContent { AingTheme(dark = false) { if (visible.value) nowScreen() else Text("다른 탭") } }
            waitForIdle()
            onNodeWithTag(NowGroupTags.NOTICE).assertExists()
            onNodeWithText(left).assertExists()
            onNodeWithTag(NowGroupTags.NOTICE_DISMISS).assert(hasContentDescription(NowText.groupNoticeDismiss)).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.NOTICE).assertDoesNotExist()
            assertNull("닫으면 걷힌다", groups.notice)

            // 보인 뒤 지금 탭을 떠나면 걷힌다 — 돌아와도 다시 서지 않는다.
            runOnIdle { groups.postNotice(gone) }
            waitForIdle()
            onNodeWithText(gone).assertExists()
            visible.value = false
            waitForIdle()
            assertNull("보인 줄은 떠날 때 걷힌다", groups.notice)
            visible.value = true
            waitForIdle()
            onNodeWithTag(NowGroupTags.NOTICE).assertDoesNotExist()

            // 지금 탭이 없는 동안 선 줄은 남았다가 돌아오면 보인다.
            visible.value = false
            waitForIdle()
            runOnIdle { groups.postNotice(left) }
            assertEquals(left, groups.notice)
            visible.value = true
            waitForIdle()
            onNodeWithText(left).assertExists()
        }
    }

    // 없으면: 정지된 사람에게 [+ 그룹] · [초대] · 목표 연필이 남아 눌러도 서버가 suspended 로 거절한다(WP-08 상세 · 설정은 숨기는데 지금 탭만 연다).
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun suspendedHidesGroupEntriesButKeepsReading() {
        suspended = true
        teams = listOf(group("g-1", "주말 스터디", role = "owner", unread = 2, inviteCode = "ABCD2345"))
        load()
        assertTrue(session.serverGate.isSuspended)
        assertFalse("정지면 목표 연필 없음(관리 입구)", store.canEditGoal)
        show {
            onNodeWithTag(NowGroupTags.GROUP_CARD).assertExists()
            onNodeWithText("1명 근무 중 · 다나").assertExists()
            onNodeWithTag(NowGroupTags.GROUP_INVITE).assertDoesNotExist()
            onNodeWithTag(NowTags.EDIT_GOAL).assertDoesNotExist()
            onNodeWithTag(TeamChatTags.entry("g-1")).assertExists() // 대화방 읽기는 연다 — 보내기는 방이 끈다(WP-12)
            onNodeWithTag(NowGroupTags.GROUP_RANKING).assertExists()
            onNodeWithTag(NowGroupTags.GROUP_SETTINGS).assertDoesNotExist() // 〔B3〕 톱니는 그룹 화면에만
            // 그룹 고르기 · 현황 읽기는 그대로 — 팝업에 '+ 그룹'만 없다.
            onNodeWithTag(NowGroupTags.PICKER).performClick()
            waitForIdle()
            onNodeWithTag(NowGroupTags.pickerItem("g-1")).assertIsSelected()
            onNodeWithTag(NowGroupTags.PICKER_ADD).assertDoesNotExist()
        }
    }

    // 없으면: 정지된 개인 사용자의 안내 카드에 [만들기][찾기][코드]가 남아 눌러도 거절된다.
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun suspendedPersonalCardHasNoEntryButtons() {
        suspended = true
        teams = emptyList()
        load()
        show {
            onNodeWithTag(OLD_CHIPS).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PICKER).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PERSONAL_CARD).assertExists()
            onNodeWithTag(NowGroupTags.PERSONAL_CREATE).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PERSONAL_FIND).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PERSONAL_CODE).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PERSONAL_SUSPENDED).assertExists()
            onNodeWithText(GroupListText.suspendedEntries).assertExists()
            onNodeWithTag(NowTags.WORK_START).assertIsEnabled() // 개인 기능(근무)은 그대로
        }
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun personalCardAndPairedGateAllowWorkStart() {
        teams = emptyList()
        load()
        assertTrue(store.isPersonal)
        assertTrue("짝 게이트(스토어): 개인도 근무 단추", controller.showsWorkControl)
        show {
            onNodeWithTag(OLD_CHIPS).assertDoesNotExist() // 〔다음 판〕 그룹 0 — 칩 · 팝업 없이 '혼자서도 돼요' 카드가 만들기 · 찾기 · 코드를 든다
            onNodeWithTag(NowGroupTags.PICKER).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PERSONAL_CARD).assertExists()
            onNodeWithText(NowText.personalGuideTitle).assertExists()
            onNodeWithTag(NowGroupTags.GROUP_CARD).assertDoesNotExist()
            onNodeWithTag(NowTags.TEAM_JOIN).assertDoesNotExist() // 판 9 합류 카드는 legacy 몫
            onNodeWithTag(NowTags.WORK_START).assertIsEnabled() // 짝 게이트(화면)
            onNodeWithTag(NowTags.EDIT_GOAL).assertDoesNotExist() // 목표 없는 카드
            onNodeWithTag(NowTags.WEEK_NO_GOAL).assert(hasContentDescription("이번 주 2.0시간")) // 고리 · % 없이 시간만
            onNodeWithTag(NowGroupTags.PERSONAL_CREATE).performClick()
            onNodeWithTag(NowGroupTags.PERSONAL_FIND).performClick()
            onNodeWithTag(NowGroupTags.PERSONAL_CODE).performClick()
            waitForIdle()
            assertEquals(listOf("create", "find", "join"), opened)
        }
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun legacyHasNoChipsOrGroupCards() {
        groupMode = false
        load()
        assertFalse(store.isGroupMode)
        groups.postNotice(GroupManageText.leftNotice("점심반")) // legacy 에서는 그룹이 보이지 않는다 — 한 줄도 서지 않는다
        show {
            onNodeWithTag(NowGroupTags.NOTICE).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PICKER).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.GROUP_CARD).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PERSONAL_CARD).assertDoesNotExist()
            onNodeWithTag(NowTags.EDIT_GOAL).assertExists() // 판 9 — 팀원 누구나 연필
            onNodeWithText("9월 17일 목요일 · 아잉 데모팀").assertExists() // 부제는 날짜 · 팀(판 9)
        }
    }

    /**
     * 증거(대표 #d_IfKcSmb5GTMo 전후 화면) — AINGCHECK_EVIDENCE_DIR 이 있을 때만 PNG 를 쓴다(없으면 그려 보기만 · 판정 없음).
     * 이름표 AINGCHECK_EVIDENCE_LABEL(before · after). 그룹 이름 고르기 단추가 있으면 눌러 팝업도 따로 찍고 단추 자리(dp)를 적는다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun evidenceNowGroupHeader() {
        teams = listOf(
            group("g-1", "주말 스터디", role = "owner", unread = 3, inviteCode = "ABCD2345"),
            group("g-2", "호두 연구소", role = "member", adminManaged = true, unread = 12),
        )
        load()
        val dir = System.getenv("AINGCHECK_EVIDENCE_DIR")?.let(::File)
        val label = System.getenv("AINGCHECK_EVIDENCE_LABEL") ?: "shot"
        runComposeUiTest {
            setContent { AingTheme(dark = false) { Box(Modifier.size(360.dp, 800.dp).testTag("evidence-root")) { nowScreen() } } }
            waitForIdle()
            fun save(node: SemanticsNodeInteraction, name: String) {
                val d = dir ?: return
                d.mkdirs()
                val bitmap = node.captureToImage().asAndroidBitmap()
                File(d, name).outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
            save(onNodeWithTag("evidence-root"), "now-group-$label.png")
            if (onAllNodesWithTag(NowGroupTags.PICKER).fetchSemanticsNodes().isNotEmpty()) {
                val b = onNodeWithTag(NowGroupTags.PICKER).getBoundsInRoot()
                onNodeWithTag(NowGroupTags.PICKER).performClick()
                waitForIdle()
                save(onNodeWithTag(NowGroupTags.PICKER_MENU), "now-group-$label-menu.png")
                dir?.let { File(it, "now-group-$label-anchor.txt").writeText("${b.left.value} ${b.top.value} ${b.right.value} ${b.bottom.value}") }
            }
        }
    }

    private fun hasClickLabel(label: String) =
        SemanticsMatcher("click label $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label }

    private fun hasTestTagStartingWith(prefix: String) =
        SemanticsMatcher("testTag starts with $prefix") { it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith(prefix) == true }

    private companion object {
        /** 판 10 칩 줄 표식(지운 것 — 다시 서지 않는지 잰다). */
        const val OLD_CHIPS = "now-group-chips"
        const val MISSING = ServerModeFixtures.teamMineMissingBody
        val SUSPENDED_BOOTSTRAP: String = ServerModeFixtures.appBootstrapGroup
            .replace("\"suspended\":null", "\"suspended\":{\"until\":\"2026-12-08T00:00:00+00:00\",\"reason\":\"spam\"}")
        const val MY_WORK_OFF =
            """{"status":"ok","server_now":"2026-09-17T05:05:00Z","week_start":"2026-09-14","open_session":null,"today_seconds":3600,"week_seconds":7200,"presence":"off_work","stale":false}"""
    }
}
