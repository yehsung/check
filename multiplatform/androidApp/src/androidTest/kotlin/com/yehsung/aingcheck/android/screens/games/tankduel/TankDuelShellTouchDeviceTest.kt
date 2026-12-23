// 원본 없음 — 〔12-22 입력 연결 검토 안드로이드 2번〕 탱크 1:1 을 **앱 셸을 거쳐** 시스템 터치로 — 창 없는 에뮬레이터.
//
// TankDuelTouchDeviceTest(시험판 rig 화면)와 달리 여기서는 조립 셸(AingShell — 진짜 NavGraph · 게임 탭 · 허브 · TankDuelRoute · TankDuelPhoneScreen)을
// 기기 스텁 서버(망 0)로 띄우고 로그인을 손가락 + 키 이벤트로 한 뒤 탱크 1:1 화면으로 간다. '나' 스토어는 조립 앱의 진짜 GamesStore.tankDuel 이고,
// 그 서버 부름(tank_duel_lobby · report · state · resign)은 기기 스텁 서버가 시험판(TankDuelTouchRig.reply)으로 넘긴다. 상대는 화면 없는 기기 안 봇.
// 손가락(UiAutomation.injectInputEvent · SOURCE_TOUCHSCREEN)이 지나는 길: 시스템 입력 → MainActivity 대신 시험 Activity 의 셸 → TankDuelRoute
// (BackHandler · ON_PAUSE 놓기 · 탭 막대 숨김) → TankStick → TankDuelFacts.setMoves → 코어 걸쇠 → 엔진.
//  ① 준비 기다림(흐린 막대)에 이동 막대를 엄지로 오른쪽으로 쥐고 떼지 않는다 → 서버가 시작 시각을 준다 → 판이 열리면 그대로 오른쪽으로 간다
//     (12-22 입력 연결 검토 F1 — 전에는 흐린 띠 덮개가 엄지를 먹어 떼고 다시 눌러야 갔다).
//  ② 떼면 선다 → 겨눔 막대 끌었다 떼면 쏜다 → 지뢰 단추.
//  ③ 시스템 뒤로 키 → 판을 나가지 않고 기권 확인(TankDuelRoute BackHandler) → [취소] → 판 그대로.
//  ④ [기권] → [기권] 확인 → 기권 부름이 서버(스텁)까지 간다.
// 결과 줄(AINGCHECK-TOUCH)과 사진은 evidence/tank-shell-touch/ 에(공용 틀 SystemTouchKit).
package com.yehsung.aingcheck.android.screens.games.tankduel

import android.os.SystemClock
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.games.ShellTouchLauncher
import com.yehsung.aingcheck.android.screens.games.SystemTouchKit
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScreen
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.ui.games.tankduel.TankDuelTags
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.hypot

@RunWith(AndroidJUnit4::class)
class TankDuelShellTouchDeviceTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var scenario: ActivityScenario<ComponentActivity>? = null
    private var app: AssembledStubApp? = null
    @Volatile private var rig: TankDuelTouchRig? = null
    @Volatile private var activity: ComponentActivity? = null
    private val kit by lazy { SystemTouchKit(instrumentation, { activity }, "tank-shell-touch") }

    @After
    fun tearDown() {
        kit.fingers.liftAll()
        Thread.sleep(1_500)
        instrumentation.runOnMainSync {
            rig?.close()
            app?.close()
        }
        scenario?.close()
    }

    /** '나'(셸 스토어)의 탱크 1:1 부름 → 시험판 스텁 답(판이 서기 전 로비는 빈 답이 아니라 시험판 로비). */
    private fun routes(call: StubCall): Pair<Int, String>? {
        val rpc = call.rpc ?: return null
        if (!rpc.startsWith("tank_duel_")) return null
        val r = rig ?: return 200 to """{"status":"ok"}"""
        val body = if (call.body.isBlank()) JsonObject(emptyMap()) else runCatching { Json.parseToJsonElement(call.body).jsonObject }.getOrDefault(JsonObject(emptyMap()))
        return r.reply(r.meID, rpc, body)?.let { 200 to it }
    }

    private fun store(): TankDuelStore = requireNotNull(app!!.phone.games.tankDuel) { "탱크 1:1 스토어가 없다(떼어 내기 깃발 꺼짐?)" }

    private fun look(): TankDuelTouchRig.Look = kit.onMain { rig!!.look() }

    private fun waitFor(timeoutMs: Long, ok: (TankDuelTouchRig.Look) -> Boolean): Boolean {
        val until = SystemClock.uptimeMillis() + timeoutMs
        while (SystemClock.uptimeMillis() < until) {
            if (ok(look())) return true
            Thread.sleep(50)
        }
        return ok(look())
    }

    private fun at(c: Pair<Float, Float>, bits: Int, radius: Float): Pair<Float, Float> {
        var dx = 0f
        var dy = 0f
        if (bits and TankInput.up != 0) dy -= 1f
        if (bits and TankInput.down != 0) dy += 1f
        if (bits and TankInput.left != 0) dx -= 1f
        if (bits and TankInput.right != 0) dx += 1f
        val len = hypot(dx, dy).takeIf { it > 0f } ?: 1f
        return c.first + dx / len * radius * 0.8f to c.second + dy / len * radius * 0.8f
    }

    @Test
    fun aMatchThroughTheAppShellWithSystemTouches() {
        // 〔판 19 · 대표 #r_A0I5 — 확인 화면은 실제 빌드에서〕 인자(기본은 전과 같음 · 어두움 · 그림 없음):
        //  -e dark false → 밝은 모드 · -e tankArtDir <앱 외부 파일 폴더 안 경로> → 진짜 AndroidTankArtSource 가 그 그림을 캐시로 읽는다
        //  (운영 Storage 에 올린 뒤 모습 — 받기는 끊김으로 두어 캐시를 지우지 않는다).
        val args = InstrumentationRegistry.getArguments()
        val dark = args.getString("dark") != "false"
        val artSource = args.getString("tankArtDir")?.let { dir ->
            val cache = java.io.File(instrumentation.targetContext.cacheDir, "tank-art-shots").also { it.mkdirs() }
            val copied = java.io.File(dir).listFiles { f -> f.name.endsWith("@3x.png") }.orEmpty().onEach { it.copyTo(java.io.File(cache, it.name), overwrite = true) }.size
            kit.report("art", "탱크 그림 $copied 장을 진짜 그림 자리(AndroidTankArtSource 캐시)에 넣음 · ${if (dark) "dark" else "light"}")
            assertTrue("탱크 그림이 $copied 장뿐이다($dir)", copied >= 20)
            com.yehsung.aingcheck.android.screens.games.tank.AndroidTankArtSource(
                { io.ktor.client.HttpClient(io.ktor.client.engine.mock.MockEngine { throw java.io.IOException("sealed — 받기 없음") }) },
                "https://stub.invalid", cache,
            )
        }
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = ::routes, tankArtSource = artSource)
        app = a
        scenario = ShellTouchLauncher.launch(a, dark = dark) { activity = it }
        ShellTouchLauncher.signInByTouch(kit)
        val me = requireNotNull(kit.onMain { a.phone.session.userID }) { "로그인했는데 사용자 id 가 없다" }.lowercase()
        kit.onMain { rig = TankDuelTouchRig(meSide = 0, meID = me, existingMe = store()) }

        // 게임 탭 → 탱크 1:1 칸 손가락(칸이 안 보이면 허브 칸이 부르는 같은 길로 — 결과 줄에 적는다).
        a.requests.trySend(RouteRequest(AingRoute.Games, accept = false))
        val tile = "games.hub.tile.tank.duel"
        Thread.sleep(2_000)
        kit.shot("1-hub")
        val byTile = kit.exists(tile) && kit.bounds(tile).let { it.bottom < kit.onMain { activity!!.window.decorView.height } - 150 }
        if (byTile) kit.tapTag(tile) else kit.onMain { a.phone.games.context.router.present(GamesDestination.TankDuel) }
        kit.waitTag(TankDuelTags.LOBBY, 20_000)
        Thread.sleep(800)
        kit.shot("2-lobby")
        kit.report("enter", (if (byTile) "게임 탭 → 탱크 1:1 칸 손가락" else "칸이 화면 밖 → GamesRouter.present(TankDuel)") + " → 셸 TankDuelRoute 로비")

        // ① 서버가 판을 건넨다 — 준비 기다림(시작 시각 없음).
        kit.onMain { rig!!.offer() }
        kit.waitTag(TankDuelTags.MOVE_STICK, 20_000)
        assertTrue("준비 기다림 화면이 아니다: ${look()}", waitFor(5_000) { it.screen == TankDuelScreen.waiting && !it.takesKeys })
        Thread.sleep(600)
        val move = kit.center(TankDuelTags.MOVE_STICK)
        val aim = kit.center(TankDuelTags.AIM_STICK)
        val mine = kit.center(TankDuelTags.MINE)
        val radius = kit.bounds(TankDuelTags.MOVE_STICK).width / 2f
        kit.fingers.press(MOVE, move)
        kit.fingers.slide(MOVE, move, at(move, TankInput.right, radius), durationMs = 300)
        Thread.sleep(500)
        kit.shot("3-waiting-thumb")
        val waitingLook = look()
        assertTrue("준비 기다림 누름이 코어 걸쇠에 들어갔다: ${waitingLook.held}", waitingLook.held.isEmpty())
        kit.onMain { rig!!.begin(startInMs = 4_000.0) }
        assertTrue("3-2-1 이 안 섰다: ${look()}", waitFor(10_000) { it.screen == TankDuelScreen.countdown })
        assertTrue("판이 안 열렸다: ${look()}", waitFor(15_000) { it.phase == TankDuelPhase.playing })
        val start = look()
        Thread.sleep(1_000)
        val afterRight = look()
        kit.shot("4-moved-right")
        kit.report("waiting-thumb", "준비 기다림에 엄지(오른쪽) 쥔 채 판 열림 → 내 탱크 ${start.mine} → ${afterRight.mine} · 걸쇠 ${afterRight.held}")
        assertEquals("준비 중 쥔 엄지(오른쪽)가 판이 열린 뒤 코어 걸쇠에 없다", listOf(TankInput.right), afterRight.held)
        assertTrue("준비 중 쥔 엄지 — 판이 열렸는데 탱크가 안 갔다: ${start.mine} → ${afterRight.mine}", afterRight.mine!!.x > start.mine!!.x + 500)

        // ② 뗀다 → 선다 · 겨눔 끌었다 떼기 → 쏜다 · 지뢰.
        kit.fingers.lift(MOVE)
        Thread.sleep(400)
        val stopA = look()
        Thread.sleep(700)
        val stopB = look()
        assertTrue("떼면 걸쇠가 빈다: ${stopB.held}", stopB.held.isEmpty())
        assertEquals("손가락을 뗐는데 탱크가 계속 간다", stopA.mine, stopB.mine)
        val shots0 = look().myShellIds
        kit.fingers.press(AIM, aim)
        kit.fingers.slide(AIM, aim, at(aim, TankInput.left, radius), durationMs = 180)
        Thread.sleep(150)
        kit.fingers.lift(AIM)
        assertTrue("겨눔 막대를 끌었다 뗐는데 안 쏘았다", waitFor(2_000) { (it.myShellIds - shots0).isNotEmpty() })
        val mines0 = look().nextMineId ?: 0
        kit.tap(mine)
        assertTrue("지뢰 단추를 눌렀는데 지뢰가 안 놓였다", waitFor(2_000) { (it.nextMineId ?: 0) > mines0 })
        kit.shot("5-aim-mine")
        kit.report("stop-aim-mine", "뗌 → 선다 ${stopB.mine} · 겨눔 끌었다 뗌 → 탄 · 지뢰 $mines0 → ${look().nextMineId}")

        // ③ 시스템 뒤로 키 → 기권 확인(판은 그대로) → [취소].
        instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        kit.waitTag(TankDuelTags.RESIGN_SHEET, 5_000)
        kit.shot("6-back-resign-sheet")
        assertTrue("뒤로 키에 판 화면을 나갔다", kit.exists(TankDuelTags.MOVE_STICK) || kit.exists(TankDuelTags.MATCH))
        kit.tapTag(TankDuelTags.RESIGN_CANCEL)
        assertTrue("[취소]를 눌렀는데 기권 확인이 남았다", kit.waitFor(3_000) { !kit.exists(TankDuelTags.RESIGN_SHEET) })
        assertFalse("[취소]인데 기권이 갔다", kit.onMain { rig!!.resigns.isNotEmpty() })
        kit.report("system-back", "판 중 시스템 뒤로 키 → 나가지 않고 기권 확인 → [취소] → 판 그대로(기권 부름 0)")

        // ④ [기권] → [기권] → 서버 기권 부름.
        kit.tapTag(TankDuelTags.RESIGN)
        kit.waitTag(TankDuelTags.RESIGN_CONFIRM, 5_000)
        kit.tapTag(TankDuelTags.RESIGN_CONFIRM)
        assertTrue("[기권] 확인을 눌렀는데 서버 기권 부름이 없다", kit.waitFor(5_000) { kit.onMain { rig!!.resigns.isNotEmpty() } })
        Thread.sleep(600)
        kit.shot("7-resigned")
        kit.report("resign", "[기권] → [기권] 손가락 → 기권 부름 ${kit.onMain { rig!!.resigns.toList() }}")
    }

    private companion object {
        const val MOVE = 0
        const val AIM = 1
    }
}
