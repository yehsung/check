// 화면 자리: layout-B.md(B안) ① 지금 탭 · 계약 server-contract.md §3-2 team_mine · §3-3 team_status_board · my_work_state (g1) · WBS WP-06 시험 줄(UI 스냅숏 · 짝 게이트)
// 〔판 10 · WP-06〕 지금 탭 group 모드 화면 — 의미 트리로 잰다(픽셀 골든은 켜는 날 전 화면이 그대로라 기존 골든이 판 9 모습을 지킨다):
//  · 그룹 카드: 칩 줄(그룹이 있으면 그룹 칩 · '개인' 칩 없음 · [+ 그룹]) · 이름 · 배지 · [대화방 n][초대][순위] · 톱니 · 카드/단추가 등록된 목적지를 연다.
//  · 개인 카드: [개인][+ 그룹] · 안내 카드 [만들기][찾기][코드] · 목표 없는 내 카드(연필 · % 없음) · 근무 단추가 켜져 있다(짝 게이트 — 실제 PhoneWorkController).
//  · 그룹장 연필 있음 / 그룹원 · 운영자 관리 그룹 연필 없음 · 운영자 관리 그룹은 [초대] 없음.
//  · legacy(문 닫힘): 칩 · 카드가 없다(판 9 모습).
package com.yehsung.aingcheck.android.screens.now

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
import com.yehsung.aingcheck.core.foundation.identity.ClientIdentity
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.foundation.platform.InstallationIdentity
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.foundation.platform.SingleInstanceGuard
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.rules.text.RulesWireTextRules
import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.session.SessionPrefsKeys
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionVaultKeys
import com.yehsung.aingcheck.core.session.app.AppInfo
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.stores.me.RubyBalanceCell
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowTodoStorage
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.core.stores.now.todo.JvmTodoFileSystem
import com.yehsung.aingcheck.feature.phone.work.PhoneWorkController
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.vault.InMemoryTokenVault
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
                200 to if (groupMode) ServerModeFixtures.appBootstrapGroup else ServerModeFixtures.appBootstrapLegacy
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
    private val session = SessionStore(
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
            store = NowStore(context, scope, NowTodoStorage(todoDir.absolutePath, JvmTodoFileSystem()))
            controller = PhoneWorkController(store, RubyBalanceCell())
            store.phoneWork = controller
            store.appDidBecomeActive()
            withTimeout(10_000) { while (!(store.hasFinishedRefreshAttempt && !store.isRefreshing)) delay(10) }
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
        shareInvite = { opened += "share:$it" },
        openRankings = { opened += "rankings" },
        openSettings = { opened += "settings:$it" },
    )

    @OptIn(ExperimentalTestApi::class)
    private fun show(block: androidx.compose.ui.test.ComposeUiTest.() -> Unit) = runComposeUiTest {
        setContent { AingTheme(dark = false) { NowScreen(store, work, characterID = null, onTalk = {}, onEditGoal = { opened += "goal" }, onOpenUpdate = {}, groupNav = nav) } }
        waitForIdle()
        block()
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun groupCardChipsAndOwnerPencil() {
        teams = listOf(
            group("g-1", "주말 스터디", role = "owner", unread = 3, inviteCode = "ABCD2345"),
            // 운영자 관리 그룹은 코드가 실려 와도 [초대]가 없다(B안).
            group("g-2", "소마 15기", role = "member", adminManaged = true, unread = 12, inviteCode = "SOMA0015"),
        )
        load()
        assertTrue(store.groupsOpen)
        show {
            onNodeWithTag(NowGroupTags.CHIPS).assertExists()
            onNodeWithTag(NowGroupTags.PERSONAL_CHIP).assertDoesNotExist() // 그룹이 있으면 '개인' 칩 뺌
            onNodeWithTag(NowGroupTags.chip("g-1")).assertIsSelected()
            onNodeWithTag(NowGroupTags.chip("g-2")).assertIsNotSelected()
            onNodeWithTag(NowGroupTags.ADD_CHIP).assertExists()
            onNodeWithTag(NowGroupTags.GROUP_CARD).assertExists()
            onNodeWithText("그룹장").assertExists()
            onNodeWithText("1명 근무 중 · 다나").assertExists() // 보이는 근무 중 그룹원
            onNodeWithTag(NowGroupTags.GROUP_CHAT).assertExists()
            onNodeWithText("대화방 3").assertExists()
            onNodeWithTag(NowGroupTags.GROUP_INVITE).assertExists()
            onNodeWithTag(NowGroupTags.GROUP_RANKING).assertExists()
            onNodeWithTag(NowGroupTags.GROUP_SETTINGS).assertExists()
            onNodeWithTag(NowGroupTags.PERSONAL_CARD).assertDoesNotExist()
            onNodeWithTag(NowTags.EDIT_GOAL).assertExists() // 그룹장 연필
            onNodeWithTag(NowTags.TEAM_JOIN).assertDoesNotExist()
            onNodeWithContentDescription("주말 스터디 목표 · 1인당 주 20시간", substring = true).assertExists()

            onNodeWithTag(NowGroupTags.GROUP_CHAT).performClick()
            onNodeWithTag(NowGroupTags.GROUP_INVITE).performClick()
            onNodeWithTag(NowGroupTags.GROUP_RANKING).performClick()
            onNodeWithTag(NowGroupTags.GROUP_SETTINGS).performClick()
            onNodeWithTag(NowGroupTags.ADD_CHIP).performClick()
            waitForIdle()
            // [초대] = 서버 링크 그대로 시스템 공유(◇38 — 주소를 짓지 않는다).
            val share = "share:" + NowText.groupInviteShare("주말 스터디", "https://aing-check.vercel.app/g/ABCD2345", "ABCD2345")
            assertEquals(listOf("chat:g-1", share, "rankings", "settings:g-1", "groups"), opened)

            // 칩으로 소마 15기(운영자 관리 · 그룹원)를 고른다 → 연필 없음 · [초대] 없음 · 배지 '운영자 관리'.
            onNodeWithTag(NowGroupTags.chip("g-2")).performClick()
            waitForIdle()
            runBlocking(dispatcher) { withTimeout(10_000) { while (store.membership?.teamID != "g-2" || store.isRefreshing) delay(10) } }
            waitForIdle()
            onNodeWithTag(NowGroupTags.chip("g-2")).assertIsSelected()
            onNodeWithText("운영자 관리").assertExists()
            onNodeWithTag(NowGroupTags.GROUP_INVITE).assertDoesNotExist()
            onNodeWithTag(NowTags.EDIT_GOAL).assertDoesNotExist()
        }
        assertEquals("g-2", session.profile?.selectedGroupID)
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun memberHasNoPencil() {
        teams = listOf(group("g-1", "주말 스터디", role = "member"))
        load()
        show {
            onNodeWithTag(NowGroupTags.GROUP_CARD).assertExists()
            onNodeWithTag(NowGroupTags.chip("g-1")).assertIsSelected() // 그룹 하나도 칩으로 선다(B안 '[그룹A n] [+ 그룹]')
            onNodeWithTag(NowGroupTags.PERSONAL_CHIP).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.ADD_CHIP).assertExists()
            onNodeWithTag(NowTags.EDIT_GOAL).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.GROUP_INVITE).assertDoesNotExist() // 그룹원 · 코드 없음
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
            onNodeWithTag(NowGroupTags.PERSONAL_CHIP).assertIsSelected()
            onNodeWithTag(NowGroupTags.ADD_CHIP).assertExists()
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
        show {
            onNodeWithTag(NowGroupTags.CHIPS).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.GROUP_CARD).assertDoesNotExist()
            onNodeWithTag(NowGroupTags.PERSONAL_CARD).assertDoesNotExist()
            onNodeWithTag(NowTags.EDIT_GOAL).assertExists() // 판 9 — 팀원 누구나 연필
            onNodeWithText("9월 17일 목요일 · 아잉 데모팀").assertExists() // 부제는 날짜 · 팀(판 9)
        }
    }

    private companion object {
        const val MISSING = ServerModeFixtures.teamMineMissingBody
        const val MY_WORK_OFF =
            """{"status":"ok","server_now":"2026-09-17T05:05:00Z","week_start":"2026-09-14","open_session":null,"today_seconds":3600,"week_seconds":7200,"presence":"off_work","stale":false}"""
    }
}
