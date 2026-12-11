// 원본: Sources/CheckMobileKit/Now/NowTab.swift @ 3bd04bd (데모 장면 now — 새벽(나) 폰에서 근무 중 · 우리 팀 · 다른 팀 · 할 일)
// 원본: Sources/CheckMobileKit/Demo/MobileDemo.swift @ 3bd04bd (데모 픽스처 규칙 — ui 시험 ScreenHarness 와 같은 규칙의 앱 모듈 판)
//
// G §2-3 W3-a ① Roborazzi: 지금 탭 — 폰(밝음 · 어두움) · sw600dp. 지금 탭은 Android 전용 화면(androidApp …/screens/now)이라 골든도
// 이 갈래 소유 자리(이 폴더의 golden/)에 둔다. 판정은 부품·화면 스냅숏과 같다: 두 번 그려 같다 · 골든과 같다(기록 기계 픽셀 그대로, 다른
// 러너 굵은 대조) · 한 군데 다른 장면(착용 캐릭터만 다른 카드)은 다르다. 기록은 AINGCHECK_SNAPSHOT_RECORD=1(그 실행은 실패로 끝난다).
//
// 근무 중 줄 '집중' 칩(판 7 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부" — ios-1017-int 1776440d NowWorkingRow): 민트(우리 팀 — 아이폰 데모와 같은
// 사람) · 하늘(다른 팀)이 집중을 켠 명부. 근무 중 절은 화면 한 장 아래라 절만 따로 찍는다. 출처는 폰 조립과 같은 줄(NowStore.focusedPeerIDsSource =
// MessagesStore.focusedPeerIDs)이고, 음성 기준선은 게이트가 꺼진 메시지 스토어(Windows 조립 — 같은 명부인데 칩이 없다)다.
package com.yehsung.aingcheck.android.screens.now

import androidx.compose.ui.test.assertTextEquals
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheetTags
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.assertCountEquals
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.filterToOne
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import android.app.Application
import android.content.Intent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.width
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.core.foundation.identity.ClientIdentity
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.foundation.platform.InstallationIdentity
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.foundation.platform.SingleInstanceGuard
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.rules.achievements.HeaderStreakCopy
import com.yehsung.aingcheck.core.rules.text.RulesWireTextRules
import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.session.SessionPrefsKeys
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionVaultKeys
import com.yehsung.aingcheck.core.session.app.AppInfo
import com.yehsung.aingcheck.core.session.app.AppLinks
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.characters.AppUserCharacterStore
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowTodoStorage
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.core.stores.now.todo.JvmTodoFileSystem
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.TabsNavHost
import com.yehsung.aingcheck.android.screens.session.W3aScreenDeps
import com.yehsung.aingcheck.core.wire.models.AppUserCharacterDirectory
import com.yehsung.aingcheck.testkit.vault.InMemoryTokenVault
import com.yehsung.aingcheck.ui.components.CharacterArt
import com.yehsung.aingcheck.ui.components.CharacterExpression
import com.yehsung.aingcheck.ui.screens.session.kit.LocalAppUserCharacters
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.theme.AingTheme
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.MockEngineConfig
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.OutgoingContent
import io.ktor.http.headersOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import org.junit.After
import com.yehsung.aingcheck.ui.components.kit.StagePlacement
import com.yehsung.aingcheck.ui.components.kit.StageSlotGeometry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.nio.file.Files
import java.util.Base64
import java.util.concurrent.Executors

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h800dp-xhdpi")
class NowScreenSnapshotTest {
    private val mpRoot = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
    private val repoRoot = mpRoot.parentFile
    private val demoUser = "d0000000-0000-4000-8000-000000000001"
    private val clock = SessionClock.fixed(SessionClock.demoInstant)
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "now-harness").apply { isDaemon = true } }
    private val dispatcher = executor.asCoroutineDispatcher()
    private val scope = CoroutineScope(SupervisorJob() + dispatcher)
    private val todoDir: File = Files.createTempDirectory("aingcheck-now-todo").toFile()
    private val art = ScreenArt.bundledOnly()

    @Volatile
    private var frozen = false

    /** 명단 장면: 데모 팀원 하나를 쉬는 사람으로 바꾼다(근무 쪽에 있던 팀원이 쉬는 묶음으로 옮겨 가는 것을 잰다). */
    private var offWorkMate: String? = null

    /** 입구 장면: 팀 전원을 쉬는 사람으로(iOS 데모 `now/team/entry-off`). */
    private var allOffWork = false

    /** 명단 상태 장면: 팀 상태 응답을 통째로 바꾼다(iOS 데모 `now/team/empty` · `failed`). */
    private var statusOverride: Pair<Int, String>? = null

    /** 무소속 장면(iOS 데모 `now/team/noteam`). */
    private var teamless = false

    /** 명부(app_user_directory)에서 집중을 켠 사람(판 7 — 저장소 데모 픽스처에는 아직 focus_mode 칸이 없어 여기서 얹는다). */
    private var focusIDs: Set<String> = emptySet()

    private val fixtures = File(repoRoot, "Sources/CheckMobileKit/Demo/Fixtures").walkTopDown().filter { it.isFile && it.name.endsWith(".json") }.map { f ->
        val rel = f.relativeTo(File(repoRoot, "Sources/CheckMobileKit/Demo/Fixtures")).invariantSeparatorsPath
        val scenario = rel.split('/').dropLast(1).lastOrNull { it.startsWith("_") }?.drop(1)
        val parts = f.name.removeSuffix(".json").split('@', limit = 2)
        Fixture(parts[0], parts.getOrNull(1), scenario, f.readText())
    }.toList()

    private data class Fixture(val key: String, val needle: String?, val scenario: String?, val text: String)

    /** client_release 의 최신 빌드를 덮는다(새 버전 안내 장면). null = 데모 픽스처(latest_build 1 = 이 빌드 — 안내 없음). */
    @Volatile
    private var latestBuildOverride: Long? = null

    /** Swift `MobileDemoFixtures.response`(장면 `now`) — ui 시험 DemoFixtures 와 같은 규칙. */
    private fun respond(method: String, path: String, query: String, body: String): Pair<Int, String> {
        if (path.endsWith("/rpc/client_release")) {
            latestBuildOverride?.let { return 200 to """{"status":"ok","platform":"android","min_build":1,"latest_build":$it}""" }
        }
        val m = method.lowercase()
        val seg = path.split('/').filter { it.isNotEmpty() }
        val key = when {
            seg.size >= 4 && seg[0] == "rest" && seg[2] == "rpc" -> "rpc.${seg[3]}"
            seg.size >= 3 && seg[0] == "rest" -> "rest.${seg[2]}.$m"
            seg.size >= 3 && seg[0] == "auth" -> (listOf("auth") + seg.drop(2) + m).joinToString(".")
            else -> "unknown.$m"
        }
        if (key == "rest.work_statuses.get") statusOverride?.let { return it }
        if (key == "rest.memberships.get" && teamless) return 200 to "[]"
        val hay = "$body&$query"
        val hit = fixtures.filter { it.key == key && (it.scenario == null || it.scenario == "now") && (it.needle == null || hay.contains(it.needle)) }
            .sortedWith(compareByDescending<Fixture> { if (it.scenario != null) 1 else 0 }.thenByDescending { it.needle?.length ?: -1 }).firstOrNull()
            ?: return 404 to """{"code":"PGRST202","message":"Could not find the function public.$key"}"""
        val parsed = runCatching { Json.parseToJsonElement(hit.text) }.getOrNull()
        if (parsed is JsonObject && parsed["__status"] != null) return (parsed["__status"]!!.jsonPrimitive.intOrNull ?: 500) to (parsed["__body"]?.toString() ?: "{}")
        // 〔B1〕 아무도 근무하지 않는 장면: 다른 그룹 사람(사람 목록 is_working)도 끈다.
        if (key == "rpc.app_user_directory" && allOffWork) {
            val rows = requireNotNull(parsed as? JsonArray).map { row -> JsonObject(row.jsonObject + ("is_working" to JsonPrimitive(false))) }
            return 200 to JsonArray(rows).toString()
        }
        if (key == "rpc.app_user_directory" && focusIDs.isNotEmpty()) {
            val rows = requireNotNull(parsed as? JsonArray).map { row ->
                val o = row.jsonObject
                JsonObject(o + ("focus_mode" to JsonPrimitive(o["user_id"]?.jsonPrimitive?.content in focusIDs)))
            }
            return 200 to JsonArray(rows).toString()
        }
        val mate = offWorkMate
        if (key == "rest.work_statuses.get" && (mate != null || allOffWork)) {
            val rows = requireNotNull(parsed as? JsonArray).map { row ->
                val o = row.jsonObject
                if (allOffWork || o["user_id"]?.jsonPrimitive?.content == mate) JsonObject(o + ("status" to JsonPrimitive("off_work"))) else row
            }
            return 200 to JsonArray(rows).toString()
        }
        return 200 to hit.text
    }

    private val engine = MockEngine(
        MockEngineConfig().apply {
            dispatcher = this@NowScreenSnapshotTest.dispatcher
            addHandler { request ->
                if (frozen) awaitCancellation()
                val body = (request.body as? OutgoingContent.ByteArrayContent)?.bytes()?.decodeToString() ?: ""
                val (status, text) = respond(request.method.value, request.url.encodedPath, request.url.encodedQuery, body)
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
    private lateinit var characters: AppUserCharacterStore

    /** 폰이 연 근무(데모 새벽) — 폰 근무 문(W2-f)의 값만 흉내 낸다. */
    private val phoneWork = object : NowWorkActions {
        override val showsWorkControl = true
        override val showsDisabledWorkControlForNoTeam = false
        override val isMyWorkOpen = true
        override val myWorkOrigin = NowWorkOrigin.phone
        override val isPushDenied = false
        override suspend fun clockIn() {}
        override suspend fun clockOut() {}
    }

    private fun <T> onStore(block: suspend CoroutineScope.() -> T): T = runBlocking(dispatcher) { block() }

    private fun load() {
        onStore {
            val exp = (clock.now().timeIntervalSince1970 + 3_600).toLong()
            val b64 = Base64.getUrlEncoder().withoutPadding()
            vault.write("hdr." + b64.encodeToString("""{"sub":"$demoUser","exp":$exp}""".toByteArray()) + ".sig", SessionVaultKeys.accessToken)
            vault.write("r0", SessionVaultKeys.refreshToken)
            prefs.putString(SessionPrefsKeys.userID, demoUser)
            session.launch()
            check(session.phase == SessionPhase.SignedIn)
            store = NowStore(context, scope, NowTodoStorage(todoDir.absolutePath, JvmTodoFileSystem()))
            characters = AppUserCharacterStore(context, scope, CharacterArt.portraitIds)
            store.appDidBecomeActive()
            characters.refresh()
            characters.inflight?.join()
            withTimeout(10_000) { while (!(store.hasFinishedRefreshAttempt && !store.isRefreshing && store.todos.items.isNotEmpty())) delay(10) }
        }
        frozen = true
    }

    @After
    fun close() {
        scope.cancel()
        executor.shutdownNow()
        todoDir.deleteRecursively()
    }

    @Composable
    private fun Frame(dark: Boolean, content: @Composable () -> Unit) {
        AingTheme(dark = dark) {
            CompositionLocalProvider(LocalScreenTicking provides false, LocalScreenArt provides art, LocalAppUserCharacters provides characters.directory, content = content)
        }
    }

    @OptIn(ExperimentalTestApi::class)
    private fun render(width: Dp, height: Dp, content: @Composable () -> Unit): IntArrayImage {
        var out: IntArrayImage? = null
        runComposeUiTest {
            runBlocking {
                for (id in CharacterArt.portraitIds) for (e in CharacterExpression.entries) art.bundled.get(CharacterArt.portraitPath(id, e))
            }
            setContent { Box(Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).testTag(TAG)) { Box(Modifier.size(width, height)) { content() } } }
            waitForIdle()
            val bitmap = onNodeWithTag(TAG).captureToImage().asAndroidBitmap().copy(Bitmap.Config.ARGB_8888, false)
            val px = IntArray(bitmap.width * bitmap.height)
            bitmap.getPixels(px, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
            out = IntArrayImage(bitmap.width, bitmap.height, px)
        }
        return requireNotNull(out)
    }

    private class IntArrayImage(val width: Int, val height: Int, val argb: IntArray) {
        fun differing(other: IntArrayImage): Int = if (width != other.width || height != other.height) -1 else argb.indices.count { argb[it] != other.argb[it] }

        /** 8px 칸 평균 RGB 차의 최댓값(굵은 대조 — 비기록 러너). */
        fun maxBlockDelta(other: IntArrayImage, block: Int = 8): Int {
            var max = 0
            for (by in 0 until (height + block - 1) / block) for (bx in 0 until (width + block - 1) / block) {
                val a = LongArray(3)
                val b = LongArray(3)
                var n = 0
                for (y in by * block until minOf(height, (by + 1) * block)) for (x in bx * block until minOf(width, (bx + 1) * block)) {
                    for (c in 0 until 3) {
                        a[c] += ((argb[y * width + x] ushr (16 - 8 * c)) and 0xFF).toLong()
                        b[c] += ((other.argb[y * width + x] ushr (16 - 8 * c)) and 0xFF).toLong()
                    }
                    n++
                }
                for (c in 0 until 3) max = maxOf(max, kotlin.math.abs(((a[c] - b[c]) / n).toInt()))
            }
            return max
        }

        fun writePng(file: File) {
            file.parentFile.mkdirs()
            val bitmap = Bitmap.createBitmap(argb, width, height, Bitmap.Config.ARGB_8888)
            file.outputStream().use { require(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        }

        companion object {
            fun readPng(file: File): IntArrayImage {
                val options = BitmapFactory.Options().apply { inScaled = false; inPreferredConfig = Bitmap.Config.ARGB_8888; inPremultiplied = false }
                val bitmap = requireNotNull(BitmapFactory.decodeFile(file.path, options)) { "PNG 디코드 실패: $file" }
                val px = IntArray(bitmap.width * bitmap.height)
                bitmap.getPixels(px, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
                return IntArrayImage(bitmap.width, bitmap.height, px)
            }
        }
    }

    private fun check(name: String, width: Dp, height: Dp, dark: Boolean, streakDays: Long? = null) {
        load()
        store.streakDaysSource = { streakDays }
        assertTrue("데모 장면: 새벽(나)이 근무 중이고 할 일이 서야 한다", store.myCard(clock.now())?.isWorking == true && store.todoRows().main.isNotEmpty())
        val scene: @Composable () -> Unit = { Frame(dark) { NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {}) } }
        val other: @Composable () -> Unit = { Frame(dark) { NowScreen(store, phoneWork, characterID = "fox", onTalk = {}, onEditGoal = {}, onOpenUpdate = {}) } }
        val first = render(width, height, scene)
        val second = render(width, height, scene)
        assertEquals("$name: 두 번 그린 장면이 다르다 — 렌더가 굳지 않았다", 0, first.differing(second))
        assertTrue("$name: 장면이 그려지지 않았다", first.argb.toHashSet().size >= 64)
        System.getenv("AINGCHECK_EVIDENCE_DIR")?.let { runCatching { first.writePng(File(it, "android-$name.png")) } }
        val golden = File(mpRoot, "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/$name.png")
        if (System.getenv("AINGCHECK_SNAPSHOT_RECORD") == "1") {
            first.writePng(golden)
            fail("$name: 골든을 기록했다(${golden.path}) — 기록 실행은 실패로 끝난다")
        }
        assertTrue("$name: 골든이 없다(${golden.path})", golden.isFile)
        val expected = IntArrayImage.readPng(golden)
        val exact = System.getProperty("os.name")?.startsWith("Mac") == true && System.getProperty("os.arch") == "aarch64"
        val diff = expected.differing(first)
        val block = expected.maxBlockDelta(first)
        println("AINGCHECK-SNAPSHOT android now/$name mode=${if (exact) "exact" else "coarse"} ${first.width}x${first.height} diff=$diff block=$block")
        if (if (exact) diff != 0 else (diff < 0 || block > 64)) {
            first.writePng(File(mpRoot, "androidApp/build/aingcheck-snapshots/$name-actual.png"))
            fail("$name: 골든과 다르다(diff=$diff block=$block)")
        }
        val baseline = render(width, height, other)
        val negative = first.differing(baseline)
        println("AINGCHECK-SNAPSHOT-NEGATIVE android now/$name diff=$negative block=${first.maxBlockDelta(baseline)}")
        assertFalse("$name: 캐릭터만 다른 카드인데 같은 픽셀 — 비교가 내용을 못 본다", negative == 0)
        assertTrue("$name: 기준선 차이 ${negative}px — 한 군데만 달라야 한다", negative in 1 until first.argb.size / 10)
        assertTrue("$name: 굵은 대조가 한 군데 다른 장면을 못 잡는다", first.maxBlockDelta(baseline) > 64)
    }

    /**
     * 명단 골든(밝음 · 어두움): 쉬는 사람 줄까지 그려져야 한다. 음성 기준선은 착용 캐릭터 표를 뺀 판 — 얼굴을 안 보는 비교면 같은 픽셀이 된다.
     */
    private fun checkRoster(name: String, dark: Boolean) {
        offWorkMate = ROSTER_OFF_MATE
        load()
        val roster = requireNotNull(store.teamRoster(clock.now()))
        assertTrue("쉬는 사람도 명단에 선다", roster.resting.any { it.id == ROSTER_OFF_MATE })
        assertFalse("지금 근무 중 절은 쉬는 사람을 뺀다", store.workingPeople(clock.now()).any { it.id == ROSTER_OFF_MATE })
        val scene: @Composable () -> Unit = { Frame(dark) { TeamRosterScreen(store, onBack = {}) } }
        val noFaces: @Composable () -> Unit = {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false, LocalScreenArt provides art, LocalAppUserCharacters provides AppUserCharacterDirectory(CharacterArt.portraitIds)) {
                    TeamRosterScreen(store, onBack = {})
                }
            }
        }
        val first = render(360.dp, 760.dp, scene)
        assertEquals("$name: 두 번 그린 장면이 다르다", 0, first.differing(render(360.dp, 760.dp, scene)))
        System.getenv("AINGCHECK_EVIDENCE_DIR")?.let { runCatching { first.writePng(File(it, "android-$name.png")) } }
        val golden = File(mpRoot, "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/$name.png")
        if (System.getenv("AINGCHECK_SNAPSHOT_RECORD") == "1") {
            first.writePng(golden)
            fail("$name: 골든을 기록했다(${golden.path}) — 기록 실행은 실패로 끝난다")
        }
        assertTrue("$name: 골든이 없다(${golden.path})", golden.isFile)
        val expected = IntArrayImage.readPng(golden)
        val exact = System.getProperty("os.name")?.startsWith("Mac") == true && System.getProperty("os.arch") == "aarch64"
        val diff = expected.differing(first)
        val block = expected.maxBlockDelta(first)
        println("AINGCHECK-SNAPSHOT android now/$name mode=${if (exact) "exact" else "coarse"} ${first.width}x${first.height} diff=$diff block=$block")
        if (if (exact) diff != 0 else (diff < 0 || block > 64)) {
            first.writePng(File(mpRoot, "androidApp/build/aingcheck-snapshots/$name-actual.png"))
            fail("$name: 골든과 다르다(diff=$diff block=$block)")
        }
        val baseline = render(360.dp, 760.dp, noFaces)
        val negative = first.differing(baseline)
        println("AINGCHECK-SNAPSHOT-NEGATIVE android now/$name diff=$negative block=${first.maxBlockDelta(baseline)}")
        assertTrue("$name: 얼굴을 뺀 판과 같은 픽셀 — 비교가 얼굴을 못 본다", negative > 0)
    }

    @Test fun teamRosterPhoneLight() = checkRoster("team-roster-phone-light", dark = false)

    @Test fun teamRosterPhoneDark() = checkRoster("team-roster-phone-dark", dark = true)

    /** 부르는 자리: 지금 탭 [전체 보기] → NavGraph 목적지 → 명단 줄 · 뒤로. 스토어만 있고 화면에 안 붙는 일을 막는다. 빠르게 두 번 눌러도 한 장만 쌓여 뒤로 한 번에 돌아온다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun teamRosterOpensFromNowTabThroughNavGraph() {
        offWorkMate = ROSTER_OFF_MATE
        load()
        val messages = MessagesStore(context, scope, NaturalKoNameCollation)
        val deps = W3aScreenDeps(session, messages, store, phoneWork, characterID = { null }, rubyBalance = { null }, currentBuild = 1)
        runComposeUiTest {
            lateinit var nav: NavHostController
            setContent { Frame(false) { nav = rememberNavController(); TabsNavHost(nav, screens = deps) } }
            waitForIdle()
            onAllNodes(hasScrollAction()).filterToOne(hasAnyDescendant(hasTestTag(NowTags.TEAM_ROSTER_ENTRY))).performScrollToNode(hasTestTag(NowTags.TEAM_ROSTER_ENTRY))
            onNodeWithTag(NowTags.TEAM_ROSTER_ENTRY).assertIsDisplayed()
            // 〔B1〕 입구 = 머리 오른쪽 'n명 ›'.
            onNodeWithText(NowText.peopleCount(store.workingPeople(clock.now()).size), useUnmergedTree = true).assertIsDisplayed()
            onNodeWithTag(TeamRosterTags.SCREEN).assertDoesNotExist()
            onNodeWithTag(NowTags.TEAM_ROSTER_ENTRY).performTouchInput {
                click()
                advanceEventTime(50)
                click()
            }
            waitForIdle()
            onNodeWithTag(TeamRosterTags.SCREEN).assertExists()
            // 줄은 톡백에 한 덩이다 — 글자 노드가 없어 문장으로 잰다(막대 · 글자 모양은 골든이 본다).
            onNodeWithTag(TeamRosterTags.row(ROSTER_OFF_MATE)).assert(hasContentDescription("쉬는 중", substring = true))
            assertEquals(true, nav.currentDestination?.hasRoute(Dest.TeamRoster::class))
            onNodeWithTag(TeamRosterTags.BACK).performClick()
            waitForIdle()
            onNodeWithTag(TeamRosterTags.SCREEN).assertDoesNotExist()
            assertEquals(true, nav.currentDestination?.hasRoute(Dest.NowHome::class))
        }
    }

    /**
     * 〔B5 · 대표 #d_UZXsEuAZkARC〕 [근무 종료] → 가운데 창이 아니라 아래 확인 시트(C20, 아이폰과 같은 한 벌). 문구 그대로:
     * 제목 · 설명(어디서 연 근무인지) · [근무 종료](위험 빨강) · [닫기]. 닫기 = 근무 그대로.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun workStopAsksInABottomSheetAndCloseKeepsWorking() {
        load()
        val work = phoneWork
        runComposeUiTest {
            setContent { Frame(false) { NowScreen(store, work, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {}) } }
            waitForIdle()
            onNodeWithTag(NowTags.WORK_STOP).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
            onNodeWithTag(ConfirmSheetTags.TITLE).assertTextEquals(NowText.workStopConfirmTitle)
            onNodeWithTag(ConfirmSheetTags.MESSAGE).assertTextEquals(NowText.workStopConfirmMessage(work.myWorkOrigin))
            onNodeWithTag(ConfirmSheetTags.CONFIRM).assertTextEquals(NowText.workStop)
            onNodeWithTag(ConfirmSheetTags.CANCEL).assertTextEquals(NowText.close).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
            onNodeWithTag(NowTags.WORK_STOP).assertExists()
        }
    }

    /** 〔B1〕 받았고 근무 중인 사람이 0명이면 '지금 근무 중' 절이 없다(머리 · 카드 · 명단 입구 모두). 옛 '근무 중인 사람이 없어요' 카드면 실패. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun workingSectionHiddenWhenNobodyWorks() {
        allOffWork = true
        load()
        assertTrue("장면: 근무 중인 사람이 없다", store.workingPeople(clock.now()).isEmpty())
        assertTrue("장면: 명단은 받았다", store.showsTeamRosterEntry)
        runComposeUiTest {
            setContent { Frame(false) { NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {}, onOpenTeamRoster = {}) } }
            waitForIdle()
            onNodeWithTag(NowTags.WORKING_FACES).assertDoesNotExist()
            onNodeWithTag(NowTags.TEAM_ROSTER_ENTRY).assertDoesNotExist()
            onAllNodes(hasText(NowText.workingTitle(null)), useUnmergedTree = true).assertCountEquals(0)
            onAllNodes(hasText(NowText.workingEmpty), useUnmergedTree = true).assertCountEquals(0)
        }
    }

    /** 〔B1〕 'n명 ›' 입구는 TalkBack 에 "n명, 우리 팀 전체 보기"로 읽히고 누르면 명단을 연다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun workingCountOpensTheRoster() {
        loadFocus()
        val n = store.workingPeople(clock.now()).size
        var opened = 0
        runComposeUiTest {
            setContent {
                Frame(false) {
                    Column(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
                        WorkingSection(store, now = clock.now(), onTalk = {}, onOpenTeamRoster = { opened += 1 })
                    }
                }
            }
            waitForIdle()
            onNodeWithTag(NowTags.TEAM_ROSTER_ENTRY).assert(hasContentDescription("${NowText.peopleCount(n)}, ${NowText.rosterSeeAllInHeader(store.groupsOpen)}"))
            onNodeWithTag(NowTags.TEAM_ROSTER_ENTRY).performClick()
            waitForIdle()
            assertEquals(1, opened)
        }
    }

    /** 입구는 명단을 받았을 때만 — 무소속이면 지금 탭에 입구가 없고, 명단 화면은 무소속 안내를 말한다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun teamRosterNoTeamState() {
        teamless = true
        load()
        assertTrue("장면: 무소속", store.hasNoTeam)
        runComposeUiTest {
            var showsRoster by mutableStateOf(false)
            setContent {
                Frame(false) {
                    if (showsRoster) TeamRosterScreen(store, onBack = {})
                    else NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {})
                }
            }
            waitForIdle()
            onNodeWithTag(NowTags.TEAM_ROSTER_ENTRY).assertDoesNotExist()
            showsRoster = true
            waitForIdle()
            onNodeWithText("팀에 속해 있지 않아요").assertIsDisplayed()
            onNodeWithText("지금 탭에서 팀 코드로 합류하거나 새 팀을 만들 수 있어요").assertIsDisplayed()
        }
    }

    /** 팀원이 한 명도 없는 응답: 요약은 서고 빈 줄이 그 아래. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun teamRosterEmptyState() {
        statusOverride = 200 to "[]"
        load()
        runComposeUiTest {
            setContent { Frame(false) { TeamRosterScreen(store, onBack = {}) } }
            waitForIdle()
            onNodeWithText("아잉 데모팀 · 1인당 주 40시간").assertIsDisplayed()
            onNodeWithText("아직 명단에 보일 팀원이 없어요").assertIsDisplayed()
            onNodeWithText("근무 중").assertDoesNotExist()
            onNodeWithText("쉬는 중").assertDoesNotExist()
        }
    }

    /** 팀 상태를 한 번도 못 받았다: 빈 명단이라 말하지 않고 실패 줄과 [다시 시도] · 지금 탭에 입구가 없다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun teamRosterFailedState() {
        statusOverride = 503 to """{"message":"upstream"}"""
        load()
        assertEquals(false, store.showsTeamRosterEntry)
        runComposeUiTest {
            setContent { Frame(false) { TeamRosterScreen(store, onBack = {}) } }
            waitForIdle()
            onNodeWithText("팀 명단을 불러오지 못했어요").assertIsDisplayed()
            onNodeWithText("다시 시도").assertIsDisplayed()
            onNodeWithText("아직 명단에 보일 팀원이 없어요").assertDoesNotExist()
        }
    }

    /** 절 머리 · 사람 수 · 내 줄이 "나"를 말한다. 차단은 조립 시험(feature/phone)과 스토어 시험이 잰다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun teamRosterGroupsAndSpokenRows() {
        offWorkMate = ROSTER_OFF_MATE
        load()
        val roster = requireNotNull(store.teamRoster(clock.now()))
        runComposeUiTest {
            setContent { Frame(false) { TeamRosterScreen(store, onBack = {}) } }
            waitForIdle()
            onNodeWithText("근무 중").assertIsDisplayed()
            onNodeWithText("${roster.working.size}명").assertExists()
            val mine = roster.working.first { it.isMe }
            onNodeWithTag(TeamRosterTags.row(mine.id)).assert(hasContentDescription("${mine.name}, 나, 근무 중", substring = true))
        }
    }

    /** 팀 만든 직후 코드 카드: 지금 탭 맨 위에 서고 코드 · 복사가 보이며 [확인]으로 사라진다. 스토어 값 없이는 안 선다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun createdTeamCardShowsTheCodeUntilConfirmed() {
        load()
        runComposeUiTest {
            setContent { Frame(false) { NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {}) } }
            waitForIdle()
            onNodeWithTag(NowTags.CREATED_TEAM_CARD).assertDoesNotExist()
            runBlocking(dispatcher) { store.teamJoin.onTeamCreated!!.invoke("X7K2M9Q4") }
            waitForIdle()
            onNodeWithTag(NowTags.CREATED_TEAM_CARD).assertIsDisplayed()
            onNodeWithText("팀이 만들어졌어요").assertIsDisplayed()
            onNodeWithText("X7K2M9Q4").assertIsDisplayed()
            onNodeWithText("팀원에게 이 코드를 전달하세요").assertIsDisplayed()
            onNodeWithText("복사").assertIsDisplayed().performClick()
            waitForIdle()
            onNodeWithText("복사됨").assertIsDisplayed()
            onNodeWithTag(NowTags.CREATED_TEAM_CONFIRM).performClick()
            waitForIdle()
            onNodeWithTag(NowTags.CREATED_TEAM_CARD).assertDoesNotExist()
            assertEquals(null, store.createdTeamCode)
        }
    }

    // ---------------------------------------------------------------- 새 버전 안내(원본: Tests/CheckMobileKitTests/V1016UpdateNoticeTests.swift 소스 계약의 뜻 — 여기선 진짜 화면으로 잰다)

    private fun checkNotice(name: String, dark: Boolean) {
        latestBuildOverride = 2
        check(name, 360.dp, 760.dp, dark)
    }

    /** 맨 위 한 줄 · 틴트 단추 · X. 기준선(캐릭터만 다른 장면)은 check 가 잰다. */
    @Test fun nowUpdateNoticeLight() = checkNotice("now-update-notice-light", dark = false)

    @Test fun nowUpdateNoticeDark() = checkNotice("now-update-notice-dark", dark = true)

    /** 데모 픽스처(latest_build 1 = 이 빌드)는 안내를 띄우지 않는다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun demoFixtureShowsNoNotice() {
        load()
        assertFalse("데모 빌드에 안내가 떴다", store.showsUpdateNotice)
        runComposeUiTest {
            setContent { Frame(false) { NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {}) } }
            waitForIdle()
            onNodeWithTag(NowTags.UPDATE_NOTICE).assertDoesNotExist()
        }
    }

    @OptIn(ExperimentalTestApi::class)
    private fun loadNewer() {
        latestBuildOverride = 2
        load()
        assertTrue("전제: 더 높은 최신 빌드면 안내가 보인다", store.showsUpdateNotice)
    }

    /** [업데이트] 는 부른 자리의 목적지를 열고 줄은 남는다 · X 는 줄을 내리고 그 빌드를 앱 단위로 적는다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun updateOpensAndDismissHides() {
        loadNewer()
        var opened = 0
        runComposeUiTest {
            setContent { Frame(false) { NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = { opened += 1 }) } }
            waitForIdle()
            onNodeWithTag(NowTags.UPDATE_NOTICE).assertExists()
            onNodeWithText(NowText.updateNoticeTitle).assertExists()
            val noticeTop = onNodeWithTag(NowTags.UPDATE_NOTICE).getBoundsInRoot().top
            val statusTop = onNodeWithTag(NowTags.STATUS_CARD).getBoundsInRoot().top
            assertTrue("안내 줄이 상태 카드 뒤로 갔다", noticeTop < statusTop)
            onNodeWithContentDescription(NowText.updateNoticeDismiss).assertExists()
            onNodeWithTag(NowTags.UPDATE_OPEN).performClick()
            waitForIdle()
            assertEquals(1, opened)
            onNodeWithTag(NowTags.UPDATE_NOTICE).assertExists()
            onNodeWithTag(NowTags.UPDATE_DISMISS).performClick()
            waitForIdle()
            onNodeWithTag(NowTags.UPDATE_NOTICE).assertDoesNotExist()
        }
        assertEquals(2L, store.dismissedUpdateBuild)
        assertEquals(2L, prefs.getLong(NowStore.dismissedUpdateBuildKey))
    }

    /** 부른 자리(지금 탭 뿌리 NowHomeEntry): [업데이트] 가 AppLinks 의 Play 주소를 ACTION_VIEW 로 연다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun homeEntryOpensThePlayStoreAddress() {
        loadNewer()
        runComposeUiTest {
            setContent { Frame(false) { NowHomeEntry(store, phoneWork, characterID = null, open = {}, openRoute = {}) } }
            waitForIdle()
            onNodeWithTag(NowTags.UPDATE_OPEN).performClick()
            waitForIdle()
        }
        val started = Shadows.shadowOf(ApplicationProvider.getApplicationContext<Application>()).nextStartedActivity
        assertEquals(Intent.ACTION_VIEW, started.action)
        assertEquals(AppLinks.playStore, started.dataString)
    }

    /** 큰 글자: [업데이트] 가 제목 아래로 내려가 제목이 잘리지 않는다 · 작은 글자: 한 줄(대조군 — 같은 재기로 갈려야 한다). */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun largeTypeStacksTheButtonUnderTheTitle() {
        loadNewer()
        fun layout(fontScale: Float): Pair<Boolean, Boolean> {
            var result = false to false
            runComposeUiTest {
                setContent {
                    val base = LocalDensity.current
                    CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale)) {
                        Frame(false) { NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {}) }
                    }
                }
                waitForIdle()
                val title = onNodeWithText(NowText.updateNoticeTitle).getBoundsInRoot()
                val button = onNodeWithTag(NowTags.UPDATE_OPEN).getBoundsInRoot()
                val dismiss = onNodeWithTag(NowTags.UPDATE_DISMISS).getBoundsInRoot()
                result = (button.top >= title.bottom) to (dismiss.width >= 44.dp && dismiss.height >= 44.dp)
            }
            return result
        }
        assertEquals("글꼴 배율 1 은 한 줄이다", false to true, layout(1f))
        assertEquals("큰 글자에서 [업데이트] 가 제목 옆에 남았다 · 닫기 누름 영역은 44dp", true to true, layout(NowUpdateNoticeLayout.STACK_FONT_SCALE))
    }

    @Test fun nowPhoneLight() = check("now-phone-light", 360.dp, 760.dp, dark = false)

    @Test fun nowPhoneDark() = check("now-phone-dark", 360.dp, 760.dp, dark = true)

    // 〔B2〕 서버가 연속 12일을 알려 줘도 지금 탭 카드에는 칩이 없다(나 탭 '이번 주 근무' 알약으로 옮김) — 이 두 그림은 칩 없는 장면과 같은 꼴이어야 한다.
    @Test fun nowStreakPhoneLight() = check("now-streak-phone-light", 360.dp, 760.dp, dark = false, streakDays = 12)

    @Test fun nowStreakPhoneDark() = check("now-streak-phone-dark", 360.dp, 760.dp, dark = true, streakDays = 12)

    /**
     * 〔B2 · 동작 바뀜 — 대표 #d_4ipI2nzxoLHP〕 연속 근무 칩은 지금 탭에서 뺐다(나 탭 '이번 주 근무' 카드 알약 하나). 서버가 값을 알려 줘도,
     * 나중에 바뀌어도 칩 · 문장이 서지 않고 카드 높이 · 타이머 크기는 값 없을 때와 같다. 옛 동작(타이머 옆 칩)이면 실패한다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test @Config(qualifiers = "w412dp-h800dp-xhdpi")
    fun nowTabHasNoStreakChipEvenWhenTheServerSendsDays() {
        load()
        var days by mutableStateOf<Long?>(null)
        store.streakDaysSource = { days }
        runComposeUiTest {
            setContent { Frame(false) { Box(Modifier.size(412.dp, 1400.dp)) { NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {}) } } }
            waitForIdle()
            val cardWithout = onNodeWithTag(NowTags.STATUS_CARD).getBoundsInRoot().height
            val timerWithout = onNodeWithTag(NowTags.TIMER).getBoundsInRoot().width
            for (value in listOf(0L, 12L)) {
                days = value
                waitForIdle()
                onNodeWithTag(NowTags.STREAK_CHIP, useUnmergedTree = true).assertDoesNotExist()
                onNodeWithText(HeaderStreakCopy.text(value), useUnmergedTree = true).assertDoesNotExist()
                onNodeWithContentDescription(HeaderStreakCopy.accessibilityLabel(value)).assertDoesNotExist()
                assertEquals("칩 자리가 카드 높이를 바꿨다", cardWithout, onNodeWithTag(NowTags.STATUS_CARD).getBoundsInRoot().height)
                assertEquals("칩 자리가 타이머를 줄였다", timerWithout, onNodeWithTag(NowTags.TIMER).getBoundsInRoot().width)
            }
        }
    }

    @Test @Config(qualifiers = "w600dp-h960dp-xhdpi")
    fun nowTabletLight() = check("now-sw600dp-light", 600.dp, 900.dp, dark = false)

    // ---------------------------------------------------------------- 근무 중 줄 '집중' 칩(판 7 · 대표 답 #d_6A32rmcoJZZd)

    /** 메시지 스토어 둘(게이트 켬 = 폰 · 끔 = Windows)을 지금 탭에 잇고, 지금 탭은 [focusSource] 의 집합을 읽는다(폰 조립과 같은 줄). */
    private lateinit var focusOn: MessagesStore
    private lateinit var focusOff: MessagesStore
    private var focusSource: MessagesStore? = null

    private fun loadFocus() {
        focusIDs = setOf(FOCUS_TEAMMATE, FOCUS_OTHER)
        load()
        focusOn = MessagesStore(context, scope, NaturalKoNameCollation, focusSendGate = true).also { it.nowStore = store }
        focusOff = MessagesStore(context, scope, NaturalKoNameCollation).also { it.nowStore = store }
        focusSource = focusOn
        store.focusedPeerIDsSource = { focusSource?.focusedPeerIDs ?: emptySet() }
        val people = store.workingPeople(clock.now())
        assertEquals("장면: 집중 둘이 우리 팀 · 다른 팀 줄에 하나씩", setOf(true, false), people.filter { it.id in focusOn.focusedPeerIDs }.map { it.isTeammate }.toSet())
        assertEquals(setOf(FOCUS_TEAMMATE, FOCUS_OTHER), focusOn.focusedPeerIDs)
        assertEquals("게이트 끈 스토어(Windows)가 집중 집합을 냈다", emptySet<String>(), focusOff.focusedPeerIDs)
    }

    @Composable
    private fun WorkingOnly(dark: Boolean, source: MessagesStore, fontScale: Float?, bareCharacters: Boolean = false) {
        // 지금 탭이 읽을 메시지 스토어를 고른다 — 그리기 전에 정한다(같은 지금 탭 스토어 · 같은 명부, 집합의 출처만 다르다).
        focusSource = source
        val body: @Composable () -> Unit = {
            Frame(dark) {
                // 음성 기준선용: 사람들이 고른 캐릭터를 모르는 목록(받기 전) — 얼굴만 기본 모습으로 바뀐다.
                val directory = if (bareCharacters) AppUserCharacterDirectory(CharacterArt.knownCharacterIds) else LocalAppUserCharacters.current
                CompositionLocalProvider(LocalAppUserCharacters provides directory) {
                    Column(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
                        WorkingSection(store, now = clock.now(), onTalk = {}, onOpenTeamRoster = {})
                    }
                }
            }
        }
        if (fontScale == null) {
            body()
        } else {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale), content = body)
        }
    }

    /**
     * 〔B1〕 지금 근무 중 얼굴 줄 골든. 이름은 옛 집중 장면 그대로(판 9 확인 표가 이 이름을 쥔다) — 얼굴 줄에는 집중 칩이 없다.
     * 음성 기준선: 같은 명부 · 같은 자리인데 사람들이 고른 캐릭터를 모르는 목록 — 얼굴 그림만 기본 모습으로 바뀐다.
     */
    private fun checkWorkingFocus(name: String, dark: Boolean, fontScale: Float? = null) {
        loadFocus()
        val scene: @Composable () -> Unit = { WorkingOnly(dark, focusOn, fontScale) }
        val other: @Composable () -> Unit = { WorkingOnly(dark, focusOn, fontScale, bareCharacters = true) }
        val first = render(360.dp, 760.dp, scene)
        assertEquals("$name: 두 번 그린 장면이 다르다", 0, first.differing(render(360.dp, 760.dp, scene)))
        assertTrue("$name: 장면이 그려지지 않았다", first.argb.toHashSet().size >= 64)
        System.getenv("AINGCHECK_EVIDENCE_DIR")?.let { runCatching { first.writePng(File(it, "android-$name.png")) } }
        val golden = File(mpRoot, "androidApp/src/test/kotlin/com/yehsung/aingcheck/android/screens/now/golden/$name.png")
        if (System.getenv("AINGCHECK_SNAPSHOT_RECORD") == "1") {
            first.writePng(golden)
            fail("$name: 골든을 기록했다(${golden.path}) — 기록 실행은 실패로 끝난다")
        }
        assertTrue("$name: 골든이 없다(${golden.path})", golden.isFile)
        val expected = IntArrayImage.readPng(golden)
        val exact = System.getProperty("os.name")?.startsWith("Mac") == true && System.getProperty("os.arch") == "aarch64"
        val diff = expected.differing(first)
        val block = expected.maxBlockDelta(first)
        println("AINGCHECK-SNAPSHOT android now/$name mode=${if (exact) "exact" else "coarse"} ${first.width}x${first.height} diff=$diff block=$block")
        if (if (exact) diff != 0 else (diff < 0 || block > 64)) {
            first.writePng(File(mpRoot, "androidApp/build/aingcheck-snapshots/$name-actual.png"))
            fail("$name: 골든과 다르다(diff=$diff block=$block)")
        }
        val baseline = render(360.dp, 760.dp, other)
        val negative = first.differing(baseline)
        println("AINGCHECK-SNAPSHOT-NEGATIVE android now/$name diff=$negative block=${first.maxBlockDelta(baseline)}")
        assertFalse("$name: 얼굴 그림만 다른 장면인데 같은 픽셀 — 비교가 얼굴을 못 본다", negative == 0)
        assertTrue("$name: 기준선 차이 ${negative}px — 얼굴 자리만 달라야 한다", negative in 1 until first.argb.size / 10)
        assertTrue("$name: 굵은 대조가 얼굴만 다른 장면을 못 잡는다", first.maxBlockDelta(baseline) > 64)
    }

    @Test fun workingFocusPhoneLight() = checkWorkingFocus("now-working-focus-phone-light", dark = false)

    @Test fun workingFocusPhoneDark() = checkWorkingFocus("now-working-focus-phone-dark", dark = true)

    @Test fun workingFocusPhoneLargeFont() = checkWorkingFocus("now-working-focus-phone-large-font", dark = false, fontScale = 1.6f)

    /** 글꼴 '크게'(1.3): 얼굴 줄은 한 줄 그대로 · 이름은 한 줄 말줄임(사람이 PNG 를 연다). */
    @Test fun workingFocusPhoneFont130() = checkWorkingFocus("now-working-focus-phone-font-130", dark = false, fontScale = 1.3f)

    /** 〔B1〕 얼굴 줄은 글자 크기와 상관없이 한 줄(모든 얼굴 윗변이 같다) · 같은 그룹 사람이 먼저. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun workingFacesStayOneRowTeammatesFirst() {
        loadFocus()
        val people = store.workingPeople(clock.now())
        val expectedOrder = people.filter { it.isTeammate }.map { it.id } + people.filter { !it.isTeammate }.map { it.id }
        for (scale in listOf(1.0f, 1.6f)) {
            runComposeUiTest {
                setContent { WorkingOnly(false, focusOn, scale) }
                waitForIdle()
                // 옆으로 넘기는 줄이라 화면 밖 얼굴은 보이는 상자가 0 으로 잘린다 — 잘리지 않은 자리(positionInRoot)로 잰다.
                val spots = expectedOrder.map { onNodeWithTag(NowTags.workingRow(it)).fetchSemanticsNode().positionInRoot }
                assertEquals("글자 $scale: 얼굴이 한 줄이 아니다(${spots.map { it.y }})", 1, spots.map { kotlin.math.round(it.y) }.toSet().size)
                assertEquals("글자 $scale: 같은 그룹 사람이 먼저가 아니다", spots.sortedBy { it.x }, spots)
            }
        }
    }

    /**
     * 〔B1 · 동작 바뀜〕 첫 화면 얼굴 줄에는 상태메시지 · 집중 칩 · 경과 · 따로 선 [말 걸기] 단추가 없다(명단 화면 줄에 있다).
     * 얼굴은 "이름, 근무 중"으로 읽힌다(집중 중이면 ", 집중 중"). 옛 줄이면 실패한다.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun workingFacesCarryNoStatusFocusElapsedOrTalkButton() {
        loadFocus()
        val people = store.workingPeople(clock.now())
        runComposeUiTest {
            setContent { WorkingOnly(false, focusOn, null) }
            waitForIdle()
            onNodeWithTag(NowTags.WORKING_FACES).assertExists()
            onAllNodes(hasContentDescription(MessagesFocusText.accessibility)).assertCountEquals(0)
            onAllNodes(hasContentDescription("근무 ", substring = true) and hasContentDescription("째", substring = true)).assertCountEquals(0)
            for (p in people) {
                onNodeWithTag(NowTags.talk(p.id)).assertDoesNotExist()
                p.statusMessage?.let { onAllNodes(hasText(it), useUnmergedTree = true).assertCountEquals(0) }
                // 집중 중이면 칩 없이 읽는 말에만 ", 집중 중"(아이폰 c690a6f0 · 인계 ios-to-android-1211 B1) — 옛 길이면 집중 둘이 "이름, 근무 중"에서 멈춰 빨강.
                val base = if (p.isStale) "${p.name}, 연결 끊김" else "${p.name}, 근무 중"
                onNodeWithTag(NowTags.workingRow(p.id)).assert(hasContentDescription(if (p.id in focusOn.focusedPeerIDs) "$base, 집중 중" else base))
            }
            onNodeWithText(NowText.workingFooter).assertDoesNotExist()
        }
    }

    /**
     * 〔B1 · 프로필 12-05〕 얼굴을 누르면: 같은 그룹 사람(라임 · 민트) = 프로필(재료가 있을 때만) · 다른 그룹 사람(하늘 · 코랄) = 대화(옛 줄의 [말 걸기]).
     * 기준선: 재료 없음(Windows · 그룹 문 닫힘)은 같은 그룹 얼굴에 누름이 없다 · 다른 그룹 얼굴은 그대로 대화.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun teammateWorkingRowsOpenProfileOthersDoNot() {
        loadFocus()
        val click = SemanticsMatcher.keyIsDefined(SemanticsActions.OnClick)
        val noClick = SemanticsMatcher.keyNotDefined(SemanticsActions.OnClick)
        val opened = mutableListOf<String>()
        val talked = mutableListOf<String>()
        for (withProfile in listOf(true, false)) {
            runComposeUiTest {
                setContent {
                    focusSource = focusOn
                    Frame(false) {
                        Column(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
                            WorkingSection(
                                store, now = clock.now(), onTalk = { talked += it }, onOpenTeamRoster = {},
                                onOpenProfile = if (withProfile) ({ p -> opened += p.id }) else null, canOpen = { true },
                            )
                        }
                    }
                }
                waitForIdle()
                for (id in listOf(PLAIN_TEAMMATE, FOCUS_TEAMMATE)) {
                    onNode(hasTestTag(NowTags.workingRow(id))).assert(if (withProfile) click else noClick)
                }
                for (id in listOf(PLAIN_OTHER, FOCUS_OTHER)) {
                    onNode(hasTestTag(NowTags.workingRow(id))).assert(click)
                }
                if (withProfile) onNode(hasTestTag(NowTags.workingRow(PLAIN_TEAMMATE))).performClick()
                onNode(hasTestTag(NowTags.workingRow(PLAIN_OTHER))).performClick()
                waitForIdle()
            }
        }
        assertEquals(listOf(PLAIN_TEAMMATE), opened)
        assertEquals(listOf(PLAIN_OTHER, PLAIN_OTHER), talked)
    }

    /**
     * 〔검토 C-5 · B-7〕 재료(프로필 deps)는 그대로 두고 서버 문(app_bootstrap mode)만 group ↔ legacy 로 바꾼다 — 명단 줄 · 근무 중 우리 그룹 줄의
     * 누름 의미가 문을 따라 다시 그려져야 한다(값으로만 읽으면 문이 바뀌어도 줄이 그대로 남는다). 기준선 = 같은 장면의 다른 문.
     */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun profileEntriesFollowTheServerGate() {
        loadFocus()
        val deps = PersonProfileDeps(focusOn, GroupsStore(context, scope), openConversation = {}, openMyProfile = {})
        val click = SemanticsMatcher.keyIsDefined(SemanticsActions.OnClick)
        val noClick = SemanticsMatcher.keyNotDefined(SemanticsActions.OnClick)
        fun gate(group: Boolean) = context.serverGate.applyBootstrap(
            demoUser, SwiftJson.decode(AppBootstrap.serializer(), if (group) ServerModeFixtures.appBootstrapGroup else ServerModeFixtures.appBootstrapLegacy),
        )
        val mate = requireNotNull(store.teamRoster(clock.now())).working.first { !it.isMe }.id
        gate(false)
        runComposeUiTest {
            setContent { Frame(false) { TeamRosterScreen(store, onBack = {}, profile = deps) } }
            waitForIdle()
            onNodeWithTag(TeamRosterTags.row(mate)).assert(noClick)
            gate(true)
            waitForIdle()
            onNodeWithTag(TeamRosterTags.row(mate)).assert(click)
            gate(false)
            waitForIdle()
            onNodeWithTag(TeamRosterTags.row(mate)).assert(noClick)
        }
        gate(false)
        runComposeUiTest {
            setContent {
                focusSource = focusOn
                Frame(false) { NowScreen(store, phoneWork, characterID = null, onTalk = {}, onEditGoal = {}, onOpenUpdate = {}, focus = focusOn, personProfile = deps) }
            }
            waitForIdle()
            onNode(hasTestTag(NowTags.workingRow(PLAIN_TEAMMATE))).assert(noClick)
            gate(true)
            waitForIdle()
            onNode(hasTestTag(NowTags.workingRow(PLAIN_TEAMMATE))).assert(click)
            gate(false)
            waitForIdle()
            onNode(hasTestTag(NowTags.workingRow(PLAIN_TEAMMATE))).assert(noClick)
        }
    }

    private companion object {
        const val TAG = "aingcheck-now"
        const val ROSTER_OFF_MATE = "d0000000-0000-4000-8000-000000000103"

        /** 집중 장면: 민트(우리 팀) · 하늘(다른 팀)이 켰다. 라임(우리 팀) · 코랄(다른 팀)은 기준선. */
        const val FOCUS_TEAMMATE = "d0000000-0000-4000-8000-000000000102"
        const val FOCUS_OTHER = "d0000000-0000-4000-8000-000000000202"
        const val PLAIN_TEAMMATE = "d0000000-0000-4000-8000-000000000103"
        const val PLAIN_OTHER = "d0000000-0000-4000-8000-000000000201"
    }
}
