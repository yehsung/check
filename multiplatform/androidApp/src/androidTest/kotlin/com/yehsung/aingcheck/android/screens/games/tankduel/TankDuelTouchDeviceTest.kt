// 원본 없음 — 〔12-22 · 대표 상시 규칙 #r_xUCeHcKLSfgO〕 탱크 1:1 을 사람처럼 손가락으로 한 판 끝까지 — 창 없는 에뮬레이터에서 화면 좌표에 **시스템 터치**를 넣는다.
//
// 터치는 UiAutomation.injectInputEvent(터치스크린 MotionEvent · 여러 손가락) — `adb shell input` 과 같은 입력 길(시스템 입력 → 맨 위 창 → AndroidComposeView →
// TankStick pointerInput)이다. Compose performTouchInput(앱 안 주입)이 아니다. 화면은 시험 틀(Compose test rule) 없이 띄운다 — 진짜 Choreographer 프레임 ·
// 진짜 메인 디스패처라 판이 실제 시간으로 돈다(영상이 실제 판 그대로다). 단추 자리는 화면의 의미 나무(꼬리표)에서 읽는다.
// 판은 TankDuelTouchRig(시험 APK 전용) — 진짜 TankDuelStore 둘 + 메모리 입력 채널 + 기기 안 스텁 서버. 엔진 · 스토어는 '눈'으로만 읽는다.
//
// 한 판(손가락만):
//  ① 3-2-1 동안 이동 막대를 오른쪽으로 끌어 쥔다 → 판이 열리면 내 탱크가 오른쪽으로 간다(12-21 고장: 여기서 그대로 멈춰 있었다)
//  ② 떼지 않고 위로 → 위로 간다 · 코어 걸쇠는 위만(씨앗 20261222 판 — 처음 자리 오른쪽 · 위가 트여 있다)
//  ③ 떼지 않고 왼쪽 아래 대각선 → 걸쇠에 아래+왼쪽 · 자리가 바뀐다
//  ④ 이동을 쥔 채 둘째 손가락으로 겨눔 막대를 상대 쪽으로 끌었다 뗀다 → 쏜다 · 이동은 이어진다
//  ⑤ 이동 손가락을 뗀다 → 선다
//  ⑥ 겨눔 막대를 톡(끌지 않음) → 지금 포탑으로 쏜다
//  ⑦ 지뢰 단추를 누른다 → 지뢰가 놓인다
//  ⑧ 남은 판: 상대 봇이 움직이고 쏘는 동안 이동 막대(여러 방향 · 쥠 · 뗌) · 겨눔 끌었다 떼기 · 판마다 지뢰 — 결과 카드가 뜰 때까지
//  ⑨ 결과 카드 · 두 단추 → [로비로]를 손가락으로 → 로비
// 둘째 시험(12-22 입력 연결 검토 — 아이폰 1번 '판 끝 남은 쥔 값'의 안드로이드 짝): 이동 막대를 쥔 채 판이 끝난다 → 결과 카드 뒤 화면 쥔 값 0 ·
//  걸쇠 빔 → 손가락을 뗀다 → [다시 하기] 손가락 → 다시 신청 → 상대가 받아 새 판 → 3-2-1 · 판 2초 동안 손을 안 댄다 → 내 탱크 제자리 · 걸쇠 빔
//  (상대 기기에서도) → ★ 기준선: 새 판에서 막대를 쥐면 간다.
// 결과 줄(AINGCHECK-TOUCH …)과 사진은 evidence/tank-touch/ 에(공용 틀 SystemTouchKit). 화면 영상은 호스트가 screenrecord 로 찍는다.
package com.yehsung.aingcheck.android.screens.games.tankduel

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.SystemClock
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.ui.Modifier
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.screens.games.SystemTouchKit
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScreen
import com.yehsung.aingcheck.ui.games.tankduel.TankDuelPhoneScreen
import com.yehsung.aingcheck.ui.games.tankduel.TankDuelTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs
import kotlin.math.hypot

@RunWith(AndroidJUnit4::class)
class TankDuelTouchDeviceTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var scenario: ActivityScenario<ComponentActivity>? = null
    private var rig: TankDuelTouchRig? = null
    @Volatile private var activity: ComponentActivity? = null

    @After
    fun tearDown() {
        // 단언이 손가락을 든 채 실패해도 뗀다(남은 누름이 다음 시험의 첫 누름을 막지 않게 — SystemTouchKit.clearStale 머리말).
        kit.fingers.liftAll()
        instrumentation.runOnMainSync { rig?.close() }
        Thread.sleep(1_500) // 영상 끝에 마지막 화면이 남게
        scenario?.close()
    }

    @Test
    fun aWholeMatchPlayedWithSystemTouches() {
        val r = enter()
        val move = center(TankDuelTags.MOVE_STICK)
        val aim = center(TankDuelTags.AIM_STICK)
        val mineButton = center(TankDuelTags.MINE)
        val radius = bounds(TankDuelTags.MOVE_STICK).width / 2f
        report("geometry", "이동 막대 (${move.first.toInt()},${move.second.toInt()}) · 겨눔 막대 (${aim.first.toInt()},${aim.second.toInt()}) · 지뢰 (${mineButton.first.toInt()},${mineButton.second.toInt()}) · 막대 반지름 ${radius.toInt()}px")

        // ① 3-2-1 동안 이동 막대를 오른쪽으로 끌어 쥔다.
        waitUntil(20_000, "3-2-1") { it.screen == TankDuelScreen.countdown }
        Thread.sleep(600)
        fingers.press(MOVE, move)
        fingers.slide(MOVE, move, at(move, TankInput.right, radius), durationMs = 300)
        Thread.sleep(200)
        val held0 = look()
        report("countdown-hold", "3-2-1 에 이동 막대 오른쪽으로 쥠 → 화면 쥔 비트 ${held0.heldMoves} · 코어 걸쇠 ${held0.held}")
        waitUntil(20_000, "판 열림(엔진 놀이)") { it.phase == TankDuelPhase.playing }
        val start = look()
        Thread.sleep(1_000)
        val afterRight = look()
        shot("1-move-right")
        report("move-right", "오른쪽으로 쥔 채 판 열림 → 내 탱크 ${start.mine} → ${afterRight.mine} · 걸쇠 ${afterRight.held}")
        assertTrue(
            "오른쪽으로 끈 이동 막대 — 탱크가 오른쪽으로 안 갔다: ${start.mine} → ${afterRight.mine} (코어 걸쇠 ${afterRight.held} · 화면 쥔 비트 ${afterRight.heldMoves})",
            afterRight.mine!!.x > start.mine!!.x + 500,
        )
        assertEquals("걸쇠는 오른쪽 하나", listOf(TankInput.right), afterRight.held)

        // ② 떼지 않고 위로.
        fingers.slide(MOVE, at(move, TankInput.right, radius), at(move, TankInput.up, radius), durationMs = 250)
        Thread.sleep(1_000)
        val afterUp = look()
        shot("2-move-up")
        report("move-up", "떼지 않고 위로 → ${afterRight.mine} → ${afterUp.mine} · 걸쇠 ${afterUp.held}")
        assertEquals("방향을 바꾸면 오른쪽은 놓이고 위만 쥔다", listOf(TankInput.up), afterUp.held)
        assertTrue("위로 옮긴 막대 — 탱크가 위로 안 갔다: ${afterRight.mine} → ${afterUp.mine}", afterUp.mine!!.y < afterRight.mine.y - 500)

        // ③ 왼쪽 아래 대각선.
        val downLeft = TankInput.down or TankInput.left
        fingers.slide(MOVE, at(move, TankInput.up, radius), at(move, downLeft, radius), durationMs = 300)
        Thread.sleep(1_000)
        val afterDiag = look()
        shot("3-move-diagonal")
        report("move-diagonal", "떼지 않고 왼쪽 아래 → ${afterUp.mine} → ${afterDiag.mine} · 걸쇠 ${afterDiag.held}")
        assertEquals("대각선은 걸쇠에 아래 + 왼쪽", setOf(TankInput.down, TankInput.left), afterDiag.held.toSet())
        assertTrue("대각선 막대 — 탱크가 안 움직였다: ${afterUp.mine} → ${afterDiag.mine}", dist(afterUp.mine, afterDiag.mine!!) > 300)

        // ④ 이동을 쥔 채 둘째 손가락: 겨눔 막대를 상대 쪽으로 끌었다 뗀다 → 쏜다.
        val shots0 = look().myShellIds
        val toThem = toward(look())
        fingers.press(AIM, aim)
        fingers.slide(AIM, aim, aim.first + toThem.first * radius * 0.8f to aim.second + toThem.second * radius * 0.8f, durationMs = 180)
        Thread.sleep(150)
        fingers.lift(AIM)
        val fired = waitFor(2_000) { (it.myShellIds - shots0).isNotEmpty() }
        val afterAim = look()
        report("aim-drag-fire", "이동 쥔 채 겨눔 끌었다 뗌 → 새 탄 ${(afterAim.myShellIds - shots0).size}개 · 이동 걸쇠 ${afterAim.held}")
        assertTrue("겨눔 막대를 끌었다 뗐는데 안 쏘았다", fired)
        assertEquals("겨눔을 쳐도 이동은 쥔 그대로", setOf(TankInput.down, TankInput.left), afterAim.held.toSet())

        // ⑤ 이동 손가락을 뗀다 → 선다.
        fingers.lift(MOVE)
        Thread.sleep(400)
        val stopA = look()
        Thread.sleep(800)
        val stopB = look()
        report("release", "이동 손가락 뗌 → 걸쇠 ${stopB.held} · 0.8초 동안 ${stopA.mine} → ${stopB.mine}")
        assertTrue("떼면 코어 걸쇠가 빈다: ${stopB.held}", stopB.held.isEmpty())
        assertEquals("손가락을 뗐는데 탱크가 계속 간다", stopA.mine, stopB.mine)

        // ⑥ 겨눔 막대를 톡 → 쏜다(쏘기 쉼 1초를 지난 뒤).
        Thread.sleep(700)
        val shots1 = look().myShellIds
        tap(aim)
        val tapped = waitFor(2_000) { (it.myShellIds - shots1).isNotEmpty() }
        report("aim-tap-fire", "겨눔 막대 톡 → 새 탄 ${(look().myShellIds - shots1).size}개")
        assertTrue("겨눔 막대를 톡 눌렀는데 안 쏘았다", tapped)

        // ⑦ 지뢰 단추.
        val mines0 = look().nextMineId ?: 0
        tap(mineButton)
        val laid = waitFor(2_000) { (it.nextMineId ?: 0) > mines0 }
        shot("4-mine")
        report("mine", "지뢰 단추 → 놓인 지뢰 번호 $mines0 → ${look().nextMineId} · 판 위 내 지뢰 ${look().myMines}")
        assertTrue("지뢰 단추를 눌렀는데 지뢰가 안 놓였다", laid)

        // ⑧ 남은 판 — 상대가 움직이고 쏜다. 손가락: 0.9초마다 이동 방향 바꿈(쥔 채 · 점수 뒤 멈춤에선 뗐다 다시 쥠) · 1.2초마다 겨눔 끌었다 뗌 · 판(라운드)마다 지뢰.
        onMain { r.peerMode = TankDuelTouchRig.PeerMode.Play }
        val begin = SystemClock.uptimeMillis()
        val shotsSeen = HashSet<Long>(look().myShellIds)
        var minesTapped = 1
        var moveTaps = 3
        var aimDrags = 1
        var moved = 0L
        var last = look().mine!!
        var moveDown = false
        var lastTurn = 0L
        var turn = 0
        var aimDownAt: Long? = null
        var lastAim = 0L
        var mineRound = look().round
        var roundSeenAt = SystemClock.uptimeMillis()
        var nextShot = SystemClock.uptimeMillis() + 15_000
        var frameShot = 1
        while (SystemClock.uptimeMillis() - begin < 200_000) {
            val l = look()
            if (l.hasFinal || l.finished) break
            val now = SystemClock.uptimeMillis()
            val playing = l.phase == TankDuelPhase.playing && l.takesKeys && l.mine != null && l.theirs != null
            if (l.round != mineRound) {
                mineRound = l.round
                roundSeenAt = now
            }
            if (playing) {
                if (!moveDown || now - lastTurn > 900) {
                    val dx = l.theirs!!.x - l.mine!!.x
                    val dy = l.theirs.y - l.mine.y
                    val bits = when (turn % 6) {
                        0 -> if (dx > 0) TankInput.right else TankInput.left
                        1 -> if (dy > 0) TankInput.down else TankInput.up
                        2 -> (if (dx > 0) TankInput.left else TankInput.right) or (if (dy > 0) TankInput.down else TankInput.up)
                        3 -> if (dy > 0) TankInput.up else TankInput.down
                        4 -> if (dx > 0) TankInput.left else TankInput.right
                        else -> (if (dx > 0) TankInput.right else TankInput.left) or (if (dy > 0) TankInput.up else TankInput.down)
                    }
                    turn += 1
                    val to = at(move, bits, radius)
                    if (!moveDown) {
                        fingers.press(MOVE, move)
                        fingers.slide(MOVE, move, to, durationMs = 120)
                        moveDown = true
                    } else {
                        fingers.slide(MOVE, fingers.at(MOVE)!!, to, durationMs = 120)
                    }
                    moveTaps += 1
                    lastTurn = now
                }
                if (aimDownAt == null && now - lastAim > 1_200) {
                    val d = toward(l)
                    fingers.press(AIM, aim)
                    fingers.slide(AIM, aim, aim.first + d.first * radius * 0.8f to aim.second + d.second * radius * 0.8f, durationMs = 90)
                    aimDownAt = SystemClock.uptimeMillis()
                }
                if (mineRound != null && mineRound == l.round && now - roundSeenAt > 2_500 && minesTappedRound != mineRound) {
                    fingers.press(MINE, mineButton)
                    Thread.sleep(60)
                    fingers.lift(MINE)
                    minesTappedRound = mineRound
                    minesTapped += 1
                }
            } else if (moveDown) {
                fingers.lift(MOVE)
                moveDown = false
            }
            val downAt = aimDownAt
            if (downAt != null && SystemClock.uptimeMillis() - downAt >= 150) {
                fingers.lift(AIM)
                aimDownAt = null
                lastAim = SystemClock.uptimeMillis()
                aimDrags += 1
            }
            val l2 = look()
            l2.mine?.let {
                moved += abs(it.x - last.x) + abs(it.y - last.y)
                last = it
            }
            shotsSeen += l2.myShellIds
            if (SystemClock.uptimeMillis() > nextShot) {
                shot("5-play-${"%02d".format(frameShot)}")
                frameShot += 1
                nextShot = SystemClock.uptimeMillis() + 15_000
            }
            Thread.sleep(50)
        }
        fingers.liftAll()
        assertTrue("한 판이 200초 안에 안 끝났다", look().let { it.hasFinal || it.finished })
        val finishedBoth = waitFor(30_000) { it.finished && it.peerFinished }
        Thread.sleep(400)
        val resultLine = onMain { r.resultLine() }
        report("match", "$resultLine · 손가락: 이동 방향 바꿈 $moveTaps · 겨눔 쏘기 $aimDrags · 지뢰 $minesTapped · 내 탄 ${shotsSeen.size} · 내 탱크 움직인 거리 $moved · ${(SystemClock.uptimeMillis() - begin) / 1000}초")
        assertTrue("두 기기가 결과(끝난 판)를 받지 못했다", finishedBoth)
        assertNull("두 최종 보고가 다르다", onMain { r.finalMismatch })
        assertTrue("두 기기가 다른 판을 두었다", onMain { r.sameFinal() })
        assertTrue("손가락으로 움직인 거리가 너무 적다: $moved", moved > 2_000)
        assertTrue("손가락으로 쏜 탄이 너무 적다: ${shotsSeen.size}", shotsSeen.size >= 3)
        assertTrue("지뢰를 한 번도 안 눌렀다", minesTapped >= 1)

        // ⑨ 결과 카드 · 두 단추 → [로비로].
        waitTag(TankDuelTags.RESULT_CARD)
        waitTag(TankDuelTags.REMATCH)
        waitTag(TankDuelTags.TO_LOBBY)
        shot("6-result")
        waitFor(5_000) { it.resultUnlocked }
        Thread.sleep(500)
        tap(center(TankDuelTags.TO_LOBBY))
        val gone = waitFor(5_000) { it.matchGone }
        waitTag(TankDuelTags.LOBBY)
        Thread.sleep(800)
        shot("7-lobby")
        report("to-lobby", "결과 카드 [로비로] 손가락 → 판 접힘 $gone · 로비")
        assertTrue("[로비로]를 눌렀는데 판이 안 접혔다", gone)
    }

    private var minesTappedRound: Long? = null

    @Test
    fun stickHeldWhenTheMatchEndsDoesNotDriveTheRematch() {
        val r = enter()
        val move = center(TankDuelTags.MOVE_STICK)
        val radius = bounds(TankDuelTags.MOVE_STICK).width / 2f
        waitUntil(20_000, "판 열림(엔진 놀이)") { it.phase == TankDuelPhase.playing }
        onMain { r.peerMode = TankDuelTouchRig.PeerMode.Play }
        // 이동 막대를 위로 쥐고 판이 끝날 때까지 떼지 않는다(상대가 움직이며 쏜다 — 나는 쏘지 않는다).
        fingers.press(MOVE, move)
        fingers.slide(MOVE, move, at(move, TankInput.up, radius), durationMs = 200)
        val begin = SystemClock.uptimeMillis()
        var heldSeen = false
        while (SystemClock.uptimeMillis() - begin < 200_000) {
            val l = look()
            if (l.held == listOf(TankInput.up)) heldSeen = true
            if (l.hasFinal || l.finished) break
            Thread.sleep(100)
        }
        val atEnd = look()
        assertTrue("판이 200초 안에 안 끝났다", atEnd.hasFinal || atEnd.finished)
        assertTrue("쥔 막대가 한 번도 코어에 안 들어갔다", heldSeen)
        assertTrue("두 기기가 결과를 받지 못했다", waitFor(30_000) { it.finished && it.peerFinished })
        waitTag(TankDuelTags.RESULT_CARD)
        Thread.sleep(500)
        val afterResult = look()
        shot("r1-result-thumb-still-down")
        report("held-at-end", "막대 쥔 채 판 끝 → 결과 카드 뒤 화면 쥔 값 ${afterResult.heldMoves} · 걸쇠 ${afterResult.held} · ${onMain { r.resultLine() }}")
        assertEquals("막대를 쥔 채 판이 끝나 조작 띠가 빠졌는데 화면이 쥔 이동을 기억한다", 0, afterResult.heldMoves)
        assertTrue("판이 끝났는데 코어 걸쇠가 이동을 쥐고 있다: ${afterResult.held}", afterResult.held.isEmpty())
        fingers.liftAll()
        // [다시 하기] 손가락 → 같은 상대에게 다시 신청.
        waitFor(5_000) { it.resultUnlocked }
        Thread.sleep(500)
        tap(center(TankDuelTags.REMATCH))
        assertTrue("[다시 하기]를 눌렀는데 다시 신청이 안 갔다", waitFor(5_000) { onMain { r.challenges.isNotEmpty() } })
        // 상대가 받았다 — 새 판. 상대는 이번 판에 가만히 있는다(맞아 자리가 바뀌지 않게).
        onMain {
            r.peerMode = TankDuelTouchRig.PeerMode.Calm
            r.rematchAccepted(REMATCH_ID, startInMs = 5_000.0)
        }
        waitUntil(20_000, "새 판 3-2-1") { it.screen == TankDuelScreen.countdown }
        val countdown = look()
        waitUntil(20_000, "새 판 열림") { it.phase == TankDuelPhase.playing }
        val start = look()
        Thread.sleep(2_000)
        val still = look()
        shot("r2-rematch-no-touch")
        report(
            "rematch-no-touch",
            "[다시 하기] 새 판 — 3-2-1 쥔 값 ${countdown.heldMoves} · 걸쇠 ${countdown.held} · 손 안 대고 2초: ${start.mine} → ${still.mine} · 상대 기기 ${start.mineOnPeer} → ${still.mineOnPeer}",
        )
        assertTrue("새 판 3-2-1 — 손을 안 댔는데 걸쇠가 이동을 쥐었다: ${countdown.held}", countdown.held.isEmpty() && countdown.heldMoves == 0)
        assertEquals("손을 안 댔는데 [다시 하기] 판에서 내 탱크가 움직였다", start.mine, still.mine)
        assertEquals("상대 기기에서 본 내 탱크가 움직였다", start.mineOnPeer, still.mineOnPeer)
        assertTrue("새 판에서 걸쇠가 이동을 쥐었다: ${still.held}", still.held.isEmpty())
        // ★ 기준선: 새 판에서 막대를 쥐면 간다.
        val move2 = center(TankDuelTags.MOVE_STICK)
        fingers.press(MOVE, move2)
        fingers.slide(MOVE, move2, at(move2, TankInput.right, radius), durationMs = 250)
        Thread.sleep(1_000)
        val base = look()
        fingers.lift(MOVE)
        shot("r3-rematch-baseline")
        report("rematch-baseline", "새 판에서 오른쪽으로 쥠 → ${still.mine} → ${base.mine} · 걸쇠(뗄 때) ${base.held}")
        assertTrue("★ 기준선: 새 판에서 막대를 쥐었는데 안 갔다: ${still.mine} → ${base.mine}", base.mine!!.x > still.mine!!.x + 300)
    }

    // ------------------------------------------------------------------ 들어가기

    private fun enter(): TankDuelTouchRig {
        val s = ActivityScenario.launch(ComponentActivity::class.java)
        scenario = s
        s.onActivity { it.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT }
        repeat(100) {
            var o = 0
            s.onActivity { o = it.resources.configuration.orientation }
            if (o == Configuration.ORIENTATION_PORTRAIT) return@repeat
            Thread.sleep(100)
        }
        var made: TankDuelTouchRig? = null
        s.onActivity { a ->
            activity = a
            val r = TankDuelTouchRig(meSide = 0)
            made = r
            a.setContent {
                AingTheme(dark = InstrumentationRegistry.getArguments().getString("dark") != "false") { // -e dark false → 밝은 모드(기본 어두움)
                    // 앱 셸처럼 상태 표시줄 · 내비 막대 자리를 비운다(시험 Activity 는 끝에서 끝까지 그린다 — API 35+).
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        TankDuelPhoneScreen(r.facts, r.art, onBack = {}, frameLoop = true)
                    }
                }
            }
            r.start(startInMs = 5_000.0)
        }
        val r = made!!
        rig = r
        waitTag(TankDuelTags.MOVE_STICK)
        report("enter", "기기 안 판(진짜 TankDuelStore 둘 · 메모리 입력 채널 · 스텁 서버) · 진짜 판 화면 TankDuelPhoneScreen(프레임 시계 켬) · 나 = 왼쪽(L) · ${if (InstrumentationRegistry.getArguments().getString("dark") != "false") "어두운" else "밝은"} 모드")
        return r
    }

    // ------------------------------------------------------------------ 손가락 · 자리 · 기록(공용 틀 SystemTouchKit — 시스템 입력 길 · 여러 손가락)

    private val kit by lazy { SystemTouchKit(instrumentation, { activity }, "tank-touch") }
    private val fingers get() = kit.fingers

    private fun tap(p: Pair<Float, Float>) = kit.tap(p)

    /** 화면 방향 비트 → 막대 끌 자리(반지름의 0.8 — 죽은 띠 30% 밖). */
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

    /** 내 탱크 → 상대 탱크 방향(화면 좌표 · 단위 벡터). */
    private fun toward(l: TankDuelTouchRig.Look): Pair<Float, Float> {
        val m = l.mine ?: return 0f to -1f
        val t = l.theirs ?: return 0f to -1f
        val dx = (t.x - m.x).toFloat()
        val dy = (t.y - m.y).toFloat()
        val len = hypot(dx, dy).takeIf { it > 0f } ?: return 0f to -1f
        return dx / len to dy / len
    }

    private fun dist(a: TankDuelTouchRig.Spot, b: TankDuelTouchRig.Spot): Int = abs(a.x - b.x) + abs(a.y - b.y)

    private fun bounds(tag: String) = kit.bounds(tag)
    private fun center(tag: String) = kit.center(tag)
    private fun waitTag(tag: String) = kit.waitTag(tag)

    // ------------------------------------------------------------------ 판 읽기('눈')

    private fun <T> onMain(block: () -> T): T = kit.onMain(block)

    private fun look(): TankDuelTouchRig.Look = onMain { rig!!.look() }

    private fun waitFor(timeoutMs: Long, ok: (TankDuelTouchRig.Look) -> Boolean): Boolean {
        val until = SystemClock.uptimeMillis() + timeoutMs
        while (SystemClock.uptimeMillis() < until) {
            if (ok(look())) return true
            Thread.sleep(50)
        }
        return ok(look())
    }

    private fun waitUntil(timeoutMs: Long, what: String, ok: (TankDuelTouchRig.Look) -> Boolean) {
        if (!waitFor(timeoutMs, ok)) throw AssertionError("$what — ${timeoutMs}ms 안에 안 됐다: ${look()}")
    }

    // ------------------------------------------------------------------ 기록

    private fun report(key: String, line: String) = kit.report(key, line)

    private fun shot(name: String) = kit.shot(name)

    private companion object {
        const val MOVE = 0
        const val AIM = 1
        const val MINE = 2
        const val REMATCH_ID = "7a7c0000-0000-4000-8000-000000001223"
    }
}
