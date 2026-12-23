// 원본: 없음 — 언덕 드라이브 1:1 안드로이드 화면 증거(에뮬레이터 · 창 없음). 계약 CONTRACT-hill-duel.md §4 · §6 · §7(유령) · 맥 1:1 판 @ bb540cd4.
//
// 조립 셸(AingShell — 진짜 라우트 · 탭 · 허브 · 화면)을 기기 스텁 서버(망 0)로 띄운다. 스텁 위에 **계약을 계산하는 작은 가짜 서버**를 얹는다:
// 문(hill_duel_android_min_build = 1 ≤ 이 앱 build 1) · 로비(받은 신청 하나) · 수락 → active(start_at = 수락 + 3.5초) · 보고 · 상태(seq · 거리를
// 그대로 되돌려 줌) · 끝내기 깃발이 서면 finished(상대 기권 · 내가 이김). 상대 유령은 같은 씨앗의 두 번째 엔진을 시험이 밟아 프레임으로 먹인다.
// 장면: 허브 카드 → 로비 → 3-2-1(가속을 미리 누름 — 값만) → 달리는 중(유령) → 유령 끊김('연결 확인 중') → 상대 커피 끝(멎어도 '연결 확인 중' 아님 ·
// 유령 이름표 옆 '커피 끝' 칩 — 밝은 모드 opdone · 어두운 모드 dark-opdone) → 결과(밝은 result · 어두운 dark-result) → 결과 뒤 판이 멈춤(G1 —
// 엔진 걸음 · 남은 시간 · 유령 머리 그대로) → 결과를 보는 동안 온 다시 하기 신청(G3 · 아이폰 7cc8be12 — dark-rematch · rematch). 장면마다 로그 표식
// (HillDuelEvidence: SHOT <이름>)을 찍고 잠시 멈춘다 — 호스트가 그 표식을 보고 `adb exec-out screencap -p` 로 찍는다.
// 판 중(판 · 끊김 · 결과)엔 탭 막대가 없다(iOS 판 화면 `.hidesTabBar(for: .miniGamePlay)` — 12-07 다시 찍기에서 밝은 탭 막대가 판 밑에 남던 것).
// 둘째 시험: 판 중에 앱이 죽었다 다시 켜진다(새 조립 앱 · 같은 가짜 서버) → 로비 active_match_id 로 판을 되찾고 이어 달린다(장면 resume).
//   가짜 서버는 계약 §4.5 단조 가드(seq 는 앞섰는데 거리가 줄면 stale — 안 적힘)를 한다 — 다시 켠 앱이 엔진 거리(출발부터 다시)를 그대로 보내면
//   보고가 모두 stale 로 버려져 15초 뒤 침묵 패다(013c9f3e 결함 A). 다시 켠 뒤 stale 0 · 첫 보고 = seq+1 · 거리 ≥ 서버 거리를 잰다.
// 셋째 시험(G2 · 12-07 결정): 출발 30초가 지난 판에서 다시 켠 앱 — 다시 켠 자리(서버 거리 그대로)에서 끝나고 끝 · 결과 글이 '앱을 다시 켜서 이 판은
//   여기서 멈췄어요'(restart-end · dark-restart-end · restart-result · dark-restart-result).
// 막대 자리(12-07 결정 — 판 화면에서는 상태 표시줄 · 내비 막대 자리도 판처럼 어둡게): 사진의 상태 바 · 내비 막대 자리 밝기를 잰다 — 로비(밝은 모드)는 밝고
//   (기준선) 판 · 결과 · 다시 켠 판은 어둡다. 다시 켠 판의 큰 거리 숫자(서버 거리)는 데스크톱 시험이 그림으로 잰다(HillDuelScreenDesktopTest).
// 운영 서버 · 운영 DB 를 건드리지 않는다(스텁 서버 · 지어낸 이름).
package com.yehsung.aingcheck.android.screens.games.hillduel

import android.graphics.Bitmap
import android.os.SystemClock
import android.util.Log
import android.view.View
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.compose.ui.semantics.getOrNull
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.messages.StubPeople
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.android.shell.ShellTabTags
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelFrame
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelOutcome
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.core.stores.hillduel.acceptsPedals
import com.yehsung.aingcheck.core.stores.hillduel.applyFrame
import com.yehsung.aingcheck.core.stores.hillduel.snapshot
import com.yehsung.aingcheck.core.wire.games.HillDuelEndReason
import com.yehsung.aingcheck.ui.games.hillduel.HillDuelTags
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubText
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHubTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class HillDuelEvidenceDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    /** 셸을 그린 창의 뷰(막대 inset 을 읽는다 — 판 화면의 프레임 고리가 도는 동안 compose.activity 로 묻지 않게 합성에서 쥔다). */
    @Volatile private var hostView: View? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    /** 계약을 계산하는 작은 가짜 서버(한 판). 시각은 기기 단조 시계 기준 서버 ms. 요청은 스텁 서버의 작업 스레드에서 온다 — 칸은 @Volatile/잠금. */
    private class Book {
        val base = 1_789_621_500_000L
        val t0 = SystemClock.elapsedRealtime()
        /** 서버 시계만 앞으로 민다(앱이 꺼진 사이 판 시계가 흐른 것 — 기기 단조 시계는 그대로). */
        @Volatile var skewMs: Long = 0
        fun nowMs(): Long = base + (SystemClock.elapsedRealtime() - t0) + skewMs

        @Volatile var acceptedAt: Long? = null
        @Volatile var meSeq: Long = 0
        @Volatile var meDist: Long = 0
        @Volatile var opDist: Long = 0
        @Volatile var opOutAt: Long? = null
        @Volatile var meOutAt: Long? = null
        @Volatile var finish = false
        @Volatile var finishReason = "resign"
        @Volatile var winnerID = StubPeople.ME

        /** 결과를 보는 동안 온 다시 하기 신청(G3) — 서면 로비의 받은 신청에 [MATCH2] 한 장. */
        @Volatile var rematchOffer = false
        @Volatile var reports = 0
        @Volatile var staleReports = 0
        @Volatile var states = 0

        /** 받은 보고(번호 · 거리 · stale 로 버렸나) — 차례대로. */
        data class Report(val seq: Long, val dist: Long, val stale: Boolean, val out: Boolean = false)
        val reportLog: MutableList<Report> = java.util.Collections.synchronizedList(ArrayList())
        val startAt: Long? get() = acceptedAt?.plus(3_500)

        fun lobby(): String {
            val now = nowMs()
            val offered = if (acceptedAt == null) MATCH else if (rematchOffer) MATCH2 else null
            val incoming = if (offered != null) {
                """[{"match_id":"$offered","stake":3,"expires_at_ms":${now + 600_000},"terrain_version":2,"physics_version":2,""" +
                    """"from":{"id":"$PEER","display_name":"한결","character":"fox"}}]"""
            } else "[]"
            val active = if (acceptedAt != null && !finish) "\"$MATCH\"" else "null"
            return """{"status":"ok","server_now_ms":$now,"stakes":[3,5,10],"goal_m":1000,"limit_s":180,"terrain_version":2,"physics_version":2,""" +
                """"me":{"ruby_balance":20,"wins":4,"losses":2,"draws":0,"active_match_id":$active,"incoming":$incoming,"outgoing":null},""" +
                """"users":[{"id":"$PEER","display_name":"한결","character":"fox","is_working":true,"in_match":${acceptedAt != null},"capable":true,"focus_mode":false},""" +
                """{"id":"${StubPeople.SORA}","display_name":"소라","character":"aing","is_working":false,"in_match":false,"capable":true,"focus_mode":false}]}"""
        }

        fun state(status: String = "ok"): String {
            val now = nowMs()
            val start = startAt
            val end = start?.plus(180_000)
            val done = finish
            val result = if (done) "\"opponent_win\"" else "null"
            val winner = if (done) "\"$winnerID\"" else "null"
            val reason = if (done) "\"$finishReason\"" else "null"
            val final = if (done) """{"me_m":$meDist,"opponent_m":$opDist}""" else "null"
            return """{"status":"$status","state":{"match_id":"$MATCH","status":"${if (done) "finished" else "active"}","stake":3,"seed":$SEED,""" +
                """"terrain_version":2,"physics_version":2,"goal_m":1000,"limit_s":180,"server_now_ms":$now,"accepted_at_ms":$acceptedAt,""" +
                """"ready_deadline_ms":${acceptedAt?.plus(25_000)},"start_at_ms":$start,"end_at_ms":$end,"grace_end_ms":${end?.plus(3_000)},""" +
                """"finished_at_ms":${if (done) now else null},"report_ms":1000,"checkpoint_ms":3000,"silence_ms":15000,"countdown_ms":3000,"frame_ms":200,""" +
                """"me":{"id":"${StubPeople.ME}","display_name":"나","character":"aing","ready":true,"seq":$meSeq,"dist_m":$meDist,"goal_at_ms":null,"out_at_ms":$meOutAt},""" +
                """"opponent":{"id":"$PEER","display_name":"한결","character":"fox","ready":true,"seq":3,"dist_m":$opDist,"goal_at_ms":null,"out_at_ms":$opOutAt},""" +
                """"result":$result,"winner":$winner,"end_reason":$reason,"final":$final,"my_device":"this","frames":null,"ruby_balance":${if (done) 23 else 17}}}"""
        }
    }

    private val book = Book()

    /** 셸을 감싼 테마의 어두운 모드 — 장면 중에 바꿔 두 모드를 같은 장면으로 찍는다(구성이 같아야 한다 · 대표 상시 규칙). */
    private val dark = mutableStateOf(false)

    private fun routes(call: StubCall): Pair<Int, String>? = when (call.rpc) {
        "hill_duel_android_min_build" -> 200 to "1"
        "hill_duel_lobby" -> 200 to book.lobby()
        "hill_duel_ranking" -> 200 to """{"status":"ok","server_now_ms":${book.nowMs()},"rows":[]}"""
        "hill_duel_respond" -> {
            if (call.field("p_accept") == "true" && book.acceptedAt == null) book.acceptedAt = book.nowMs()
            200 to book.state()
        }
        "hill_duel_report" -> synchronized(book) {
            book.reports += 1
            val seq = call.field("p_seq")?.toLongOrNull() ?: 0
            val dist = call.field("p_dist_m")?.toLongOrNull() ?: book.meDist
            // 계약 §4.5 단조: 늦은 seq · seq 는 앞섰는데 거리가 줄었다(같은 기기) → stale — 안 적는다(서버 hill_duel_report ⑧).
            val stale = seq <= book.meSeq || dist < book.meDist
            val out = call.field("p_out") == "true"
            book.reportLog += Book.Report(seq, dist, stale, out)
            if (stale) {
                book.staleReports += 1
                200 to book.state("stale")
            } else {
                book.meSeq = seq
                book.meDist = dist
                if (out && book.meOutAt == null) book.meOutAt = book.nowMs() // 커피 끝 — 내 거리가 굳는다(서버 out_at)
                200 to book.state()
            }
        }
        "hill_duel_state" -> {
            book.states += 1
            200 to book.state()
        }
        else -> null
    }

    @Test
    fun hubLobbyCountdownGhostResultThroughTheShell() {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true, extra = ::routes)
        app = a
        compose.setContent {
            hostView = LocalView.current
            AingTheme(dark = dark.value) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    val phase by a.phone.session.phaseFlow.collectAsState()
                    val flow = remember { a.requests.receiveAsFlow() }
                    AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                }
            }
        }
        instrumentation.runOnMainSync { a.phone.start() }
        compose.waitUntil(20_000) { exists(SessionTags.LOGIN_SCREEN) }
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        compose.waitUntil(20_000) { exists(NowTags.SCREEN) }
        val hill = requireNotNull(a.phone.hillDuel) { "조립이 언덕 1:1 스토어를 안 만들었다" }
        assertEquals("문은 이 앱의 판 머리글 build 로 잰다", 1L, hill.appBuild())

        // 게임 탭 → 새 게임 고르기: 문이 열리면(min 1 ≤ build 1) 1:1 언덕 칸 + 받은 신청 1 딱지(할 일 먼저 — 무리 맨 앞). 칸은 의미를 한 줄로 읽는다.
        // 새 탭 막대는 키보드가 떠 있으면 숨는다(로그인 칸이 닫히며 키보드가 내려간 뒤에 선다) — 막대가 선 뒤 누른다.
        compose.waitUntil(20_000) { exists("tab:games") }
        compose.onNodeWithTag("tab:games").performClick()
        compose.waitUntil(20_000) { exists(PhoneGamesHubTags.tile("hill.duel")) }
        compose.onNodeWithTag(PhoneGamesHubTags.tile("hill.duel")).performScrollTo()
        compose.waitUntil(20_000) { spoken(PhoneGamesHubTags.tile("hill.duel")).contains(GamesHubText.incomingSpoken(1)) }
        compose.waitForIdle()
        shot("hub")

        compose.onNodeWithTag(PhoneGamesHubTags.tile("hill.duel")).performClick()
        compose.waitUntil(20_000) { exists(HillDuelTags.LOBBY) && exists(HillDuelTags.accept(MATCH)) }
        compose.waitForIdle()
        SystemClock.sleep(800)
        compose.waitForIdle()
        assertTrue("로비(판 없음)인데 탭 막대가 없다", exists(ShellTabTags.BAR))
        val (lobbyTop, _) = barBands(shot("lobby"))
        assertTrue("기준선: 밝은 모드 로비의 상태 바 자리는 밝다 — $lobbyTop", lobbyTop > 0.7)

        // 수락 → 3-2-1. 판 화면은 프레임 고리가 돌아 쉬지 않는다 — 시험 시계를 손으로 민다.
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag(HillDuelTags.accept(MATCH)).performSemanticsAction(SemanticsActions.OnClick)
        frames(until = 10_000) { exists(HillPedalTags.GAS) && onMain { hill.game != null } }
        val game = requireNotNull(hill.game)
        frames(ms = 900)
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
        frames(ms = 200)
        instrumentation.runOnMainSync {
            assertTrue("3-2-1 동안 누른 가속이 페달 값에 없다", hill.gasHeld && game.gasHeld)
            assertEquals("출발 전에 엔진이 굴렀다(규칙 10)", 0, game.tick)
            assertEquals(HillGame.Phase.Ready, game.phase)
        }
        shot("countdown")

        // 출발 — 상대 엔진(같은 씨앗 · 가속 그대로)을 판 시계(start_at 기준)보다 [lead] 걸음 앞에 두고 프레임(seq 오름)으로 먹인다.
        // 유령은 250ms 늦게 그리므로 0.5초 앞이면 내 차 바로 앞(화면 안)에 선다.
        frames(until = 8_000) { onMain { game.phase == HillGame.Phase.Running } }
        val startUptime = requireNotNull(onMain { hill.startUptime })
        val opponent = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        opponent.setControls(gas = true, brake = false)
        opponent.action()
        var seq = 1
        fun feed(lead: Int, status: HillGame.DuelStatus? = null) {
            val target = ((hill.uptime() - startUptime) * 120).toInt() + lead
            while (opponent.tick < target) opponent.step()
            book.opDist = opponent.score.toLong()
            val frame = HillDuelFrame.of(opponent, seq++).let { if (status == null) it else it.copy(status = status) }
            instrumentation.runOnMainSync { hill.applyFrame(frame) }
        }
        repeat(20) {
            feed(lead = 60)
            frames(ms = 200)
        }
        instrumentation.runOnMainSync {
            assertTrue("밟아 둔 가속으로 달리지 않았다", game.score > 0)
            assertTrue("유령 프레임이 안 들어왔다", hill.snapshot(hill.uptime()).hasGhost)
            assertFalse("프레임이 0.2초마다 오는데 끊김으로 본다", hill.snapshot(hill.uptime()).ghostStale)
        }
        assertTrue("보고가 안 나갔다", book.reports >= 2)
        assertEquals("평소 보고가 stale 로 버려졌다", 0, book.staleReports)
        assertFalse("판 중인데 탭 막대가 보인다(iOS 판 화면은 숨긴다)", exists(ShellTabTags.BAR))
        assertDarkBars("판", shot("playing"))

        // 유령 끊김: 다시 2초 먹이며 상대를 0.5초 → 1.5초 앞으로 벌린 뒤(멈춘 유령이 내 차 앞에 남게) 프레임을 끊는다 → 1초 넘으면 흐린 유령 + '연결 확인 중'.
        repeat(10) {
            feed(lead = 60 + it * 12)
            frames(ms = 200)
        }
        frames(ms = 1_100)
        frames(until = 3_000) { hasText(HillDuelNoticeText.connectionTrouble) }
        instrumentation.runOnMainSync { assertTrue(hill.snapshot(hill.uptime()).ghostStale) }
        shot("stale")

        // 상대 커피 끝(12-07 검토 F1 · 맥 24449481 · 42bf9774 · 아이폰 6e61f22a · 243f4edb 와 같은 뜻): 마지막 장면이 '커피 끝'이고 서버도 out_at 을 싣는다 →
        // 방송이 1.5초 멎어도 '연결 확인 중' · 흐린 유령이 아니다 — 유령 이름표 옆 '커피 끝' 칩이 까닭을 말한다. 내 보고는 계속 잘 간다(진짜 끊김 아님).
        // 밝은 모드 한 장 → 같은 장면을 어두운 모드로 한 장(유령이 내 차 앞에 남게 2초 앞에서 다시 멎는다 — 구성이 같아야 한다).
        fun opponentOutScene(name: String) {
            book.opOutAt = book.opOutAt ?: book.nowMs()
            feed(lead = 240, status = HillGame.DuelStatus.outOfCoffee)
            frames(ms = 1_600)
            instrumentation.runOnMainSync {
                val s = hill.snapshot(hill.uptime())
                assertEquals("서버 out_at · 마지막 장면이 커피 끝인데 상대 상태가 아니다", HillGame.DuelStatus.outOfCoffee, s.opponentStatus)
                assertFalse("상대가 커피 끝으로 멎었을 뿐인데 흐린 유령(끊김)으로 본다", s.ghostStale)
                assertFalse("상대 커피 끝 뒤 내 보고는 잘 가는데 끊김으로 본다", hill.connectionTrouble)
            }
            assertFalse("상대 커피 끝 뒤 멎음에 '연결 확인 중'이 떴다", hasText(HillDuelNoticeText.connectionTrouble))
            assertDarkBars(name, shot(name))
        }
        opponentOutScene("opdone")
        instrumentation.runOnMainSync { dark.value = true }
        opponentOutScene("dark-opdone")
        instrumentation.runOnMainSync { dark.value = false }
        frames(ms = 300)

        // 결과: 손을 떼고 서버가 판을 닫는다(상대 기권) — 다음 보고 응답이 finished 를 싣는다.
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
        feed(lead = 0)
        book.finish = true
        frames(until = 8_000) { exists(HillDuelTags.RESULT) }
        frames(ms = 600)
        instrumentation.runOnMainSync {
            assertEquals(HillDuelOutcome.win, hill.match?.outcome)
            assertFalse("결과에 페달이 밟힌 채 남았다", hill.gasHeld || hill.brakeHeld || game.gasHeld)
        }
        assertTrue(hasText(HillDuelNoticeText.won))
        assertFalse("결과 카드 밑에 탭 막대가 보인다", exists(ShellTabTags.BAR))
        assertDarkBars("결과", shot("result"))
        // 같은 결과 카드를 어두운 모드로(구성이 같아야 한다).
        instrumentation.runOnMainSync { dark.value = true }
        frames(ms = 400)
        assertTrue(exists(HillDuelTags.RESULT) && exists(HillDuelTags.BACK_TO_LOBBY) && hasText(HillDuelNoticeText.won))
        assertDarkBars("결과(어두운 모드)", shot("dark-result"))

        // G1(12-07 결정): 결과 카드가 뜨면 뒤의 판 그림 · 남은 시간이 멈춘다 — 프레임을 더 밀어도 엔진 걸음 · 남은 시간 · 유령 머리가 그대로.
        val (tickAtResult, clockAtResult, headAtResult) = onMain { Triple(game.tick, hill.snapshot(hill.uptime()).remainingSeconds, hill.ghost.playhead) }
        frames(ms = 1_500)
        instrumentation.runOnMainSync {
            assertEquals("결과 카드 뒤에서 엔진이 더 굴렀다", tickAtResult, game.tick)
            assertEquals("결과 카드 뒤 남은 시간이 줄었다", clockAtResult, hill.snapshot(hill.uptime()).remainingSeconds)
            assertEquals("결과 카드 뒤 유령이 더 갔다", headAtResult, hill.ghost.playhead)
        }

        // G3(12-07 결정 · 아이폰 7cc8be12): 결과를 보는 동안 다시 하기 신청이 온다(초인종 → 로비) — 결과 카드 밑에 받은 신청 한 장([거절] [수락]).
        // 어두운 모드 한 장 → 같은 장면을 밝은 모드로 한 장(구성이 같아야 한다).
        assertFalse("기준선: 신청이 오기 전엔 다시 하기 자리가 없다", exists(HillDuelTags.REMATCH))
        book.rematchOffer = true
        instrumentation.runOnMainSync { hill.handleSignal() }
        frames(until = 8_000) { exists(HillDuelTags.REMATCH) && exists(HillDuelTags.accept(MATCH2)) }
        frames(ms = 400)
        fun rematchScene(name: String) {
            assertTrue("$name: 결과 카드가 사라졌다", exists(HillDuelTags.RESULT) && exists(HillDuelTags.BACK_TO_LOBBY) && hasText(HillDuelNoticeText.won))
            assertTrue("$name: 다시 하기 카드 제목이 없다", hasText(HillDuelNoticeText.incomingFrom("한결")))
            compose.onNodeWithTag(HillDuelTags.accept(MATCH2), useUnmergedTree = true).assertIsEnabled()
            compose.onNodeWithTag(HillDuelTags.decline(MATCH2), useUnmergedTree = true).assertIsEnabled()
            assertDarkBars(name, shot(name))
        }
        rematchScene("dark-rematch")
        instrumentation.runOnMainSync { dark.value = false }
        frames(ms = 400)
        rematchScene("rematch")
    }

    /**
     * 판 중에 앱이 죽었다 다시 켜진다(013c9f3e 결함 A · 계약 §4.5 '`p_dist_m` 줄지 않는다 · 다시 켜면 `me.seq + 1` 부터').
     * 새 조립 앱이 같은 가짜 서버에 로그인해 로비 `active_match_id` 로 판을 되찾는다 — 새 엔진은 출발선부터 손 뗀 채 다시 구르므로 서버 거리보다 짧다.
     * 보고 거리는 서버 거리 아래로 내려가지 않아야 한다(아니면 가짜 서버가 stale 로 버리고 — 실서버면 15초 뒤 침묵 패).
     */
    @Test
    fun restartedAppResumesTheRaceWithoutShrinkingItsDistance() {
        val first = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true, extra = ::routes)
        app = first
        val current = mutableStateOf(first)
        compose.setContent {
            hostView = LocalView.current
            val a = current.value
            key(a) {
                AingTheme(dark = false) {
                    CompositionLocalProvider(LocalScreenTicking provides false) {
                        val phase by a.phone.session.phaseFlow.collectAsState()
                        val flow = remember { a.requests.receiveAsFlow() }
                        AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                    }
                }
            }
        }
        val hill = signInAndOpenHillDuel(first)
        compose.waitUntil(20_000) { exists(HillDuelTags.LOBBY) && exists(HillDuelTags.accept(MATCH)) }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag(HillDuelTags.accept(MATCH)).performSemanticsAction(SemanticsActions.OnClick)
        frames(until = 10_000) { exists(HillPedalTags.GAS) && onMain { hill.game != null } }
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
        frames(until = 8_000) { onMain { hill.game?.phase == HillGame.Phase.Running } }
        val opponent = HillGame(SEED.toULong(), HillGame.Mode.duelStandard)
        opponent.setControls(gas = true, brake = false)
        opponent.action()
        var seq = 1
        fun feed(store: HillDuelStore, lead: Int) {
            val start = requireNotNull(onMain { store.startUptime })
            val target = ((store.uptime() - start) * 120).toInt() + lead
            while (opponent.tick < target) opponent.step()
            book.opDist = opponent.score.toLong()
            val frame = HillDuelFrame.of(opponent, seq++)
            instrumentation.runOnMainSync { store.applyFrame(frame) }
        }
        repeat(20) {
            feed(hill, lead = 60)
            frames(ms = 200)
        }
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
        frames(ms = 1_200) // 마지막 보고가 서버에 닿게(방송 없음 — 1초 박자)

        // 앱이 죽는다(판 루프 · 보고가 멈춘다 — 손가락도 없다) → 다시 켠 앱: 새 조립(새 스토어 · 새 엔진)이 같은 가짜 서버에 붙는다.
        instrumentation.runOnMainSync { first.close() }
        SystemClock.sleep(300) // 죽기 직전 나간 보고가 있으면 먼저 닿게 — 아래 기준값은 죽은 뒤 서버 값이다.
        val (before, seqBefore, logFrom) = synchronized(book) { Triple(book.meDist, book.meSeq, book.reportLog.size) }
        assertTrue("다시 켜기 전 서버 거리가 너무 짧다 — $before m", before >= 20)
        assertEquals("다시 켜기 전 보고가 stale 로 버려졌다", 0, book.staleReports)
        val revived = relaunch(current)
        frames(until = 8_000) { onMain { revived.game?.phase == HillGame.Phase.Running && revived.acceptsPedals } }
        val engineAtRevive = onMain { requireNotNull(revived.game).score }
        // ★ 기준선: 다시 켠 엔진은 서버 거리보다 짧다 — 엔진 거리를 그대로 보냈다면 서버가 stale 로 버렸을 값이다.
        assertTrue("다시 켠 엔진($engineAtRevive m)이 서버 거리($before m)보다 짧지 않다 — 이 장면이 결함을 재지 못한다", engineAtRevive < before)
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
        repeat(15) {
            feed(revived, lead = 60)
            frames(ms = 200)
        }
        val after = synchronized(book) { book.reportLog.toList() }.drop(logFrom)
        assertTrue("다시 켠 앱이 보고하지 않았다", after.size >= 2)
        assertEquals("다시 켜면 state.me.seq + 1 부터(계약 §4.5)", seqBefore + 1, after.first().seq)
        assertTrue("다시 켠 앱이 서버 거리보다 짧게 보냈다 — ${after.first().dist} < $before", after.first().dist >= before)
        assertEquals("다시 켠 앱의 보고가 stale 로 버려졌다 — $after", 0, after.count { it.stale })
        assertTrue("서버 거리가 줄었다", book.meDist >= before)
        instrumentation.runOnMainSync {
            val shotNow = revived.snapshot(revived.uptime())
            assertTrue("진행 막대가 서버 거리 아래로 내려갔다", shotNow.myDistance >= before.toInt())
            assertTrue("다시 켠 판이 달리지 않는다", revived.gasHeld && requireNotNull(revived.game).score > engineAtRevive)
        }
        assertFalse("다시 켠 판에 탭 막대가 보인다", exists(ShellTabTags.BAR))
        assertDarkBars("다시 켠 판", shot("resume"))
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
    }

    /**
     * 출발 30초가 지난 판에서 앱을 다시 켠다(12-07 결정 G2). 새 엔진은 이어 붙일 수 없어(출발선부터 손 뗀 채) 따라잡는 사이 30초에 커피가 떨어진다 —
     * 판은 다시 켠 자리(서버 거리 그대로)에서 끝나고(규칙 그대로: 보고 = 서버 거리 · `p_out`), 끝 · 결과 글은 '커피가 떨어졌어요' 대신
     * '앱을 다시 켜서 이 판은 여기서 멈췄어요'(세 기기 같은 글). 앱이 꺼진 사이 흐른 40초는 가짜 서버 시계만 민다.
     * 장면: 판정 기다림(restart-end · dark-restart-end) → 결과(restart-result · dark-restart-result) — 두 모드 구성이 같다.
     */
    @Test
    fun restartAfterThirtySecondsEndsTheRunWhereTheAppRestarted() {
        val first = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true, extra = ::routes)
        app = first
        val current = mutableStateOf(first)
        compose.setContent {
            hostView = LocalView.current
            val a = current.value
            key(a) {
                AingTheme(dark = dark.value) {
                    CompositionLocalProvider(LocalScreenTicking provides false) {
                        val phase by a.phone.session.phaseFlow.collectAsState()
                        val flow = remember { a.requests.receiveAsFlow() }
                        AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                    }
                }
            }
        }
        val hill = signInAndOpenHillDuel(first)
        compose.waitUntil(20_000) { exists(HillDuelTags.LOBBY) && exists(HillDuelTags.accept(MATCH)) }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag(HillDuelTags.accept(MATCH)).performSemanticsAction(SemanticsActions.OnClick)
        frames(until = 10_000) { exists(HillPedalTags.GAS) && onMain { hill.game != null } }
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
        frames(until = 8_000) { onMain { hill.game?.phase == HillGame.Phase.Running } }
        frames(ms = 4_000)
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
        frames(ms = 1_200) // 마지막 보고가 서버에 닿게

        instrumentation.runOnMainSync { first.close() }
        SystemClock.sleep(300)
        val (before, seqBefore, logFrom) = synchronized(book) { Triple(book.meDist, book.meSeq, book.reportLog.size) }
        assertTrue("다시 켜기 전 서버 거리가 너무 짧다 — $before m", before >= 20)
        assertTrue("다시 켜기 전 보고가 없다(다시 켬 표시는 서버 seq 로 가른다)", seqBefore > 0)
        // 앱이 꺼진 사이 판 시계가 40초 흐른다 — 다시 켜면 출발 45초쯤 지난 판이다(상대는 그동안 서버에 220 m 더 적었다 · 방송은 없다).
        book.skewMs = 40_000
        book.opDist = before + 220
        val revived = relaunch(current)
        frames(until = 12_000) { onMain { revived.stoppedByRestart && revived.match?.myServerOut == true } }
        frames(until = 5_000) { hasText(HillDuelNoticeText.restartStopped) }
        // 따라잡기는 몇 장 만에 끝난다 — 허브 → 판 화면 넘김(흐려지며 겹침)이 다 끝나게 시험 시계를 더 민다(12-07 첫 찍기: 허브가 반쯤 비친 채 찍혔다).
        frames(ms = 1_500)
        val after = synchronized(book) { book.reportLog.toList() }.drop(logFrom)
        assertTrue("다시 켠 앱이 보고하지 않았다", after.isNotEmpty())
        assertEquals("다시 켜면 state.me.seq + 1 부터(계약 §4.5)", seqBefore + 1, after.first().seq)
        assertEquals("커피 끝 보고(p_out)는 한 번 — $after", 1, after.count { it.out && !it.stale })
        assertEquals("다시 켠 자리(서버 거리 그대로)에서 굳어야 한다 — $after", before, after.first { it.out }.dist)
        assertEquals("다시 켠 앱의 보고가 stale 로 버려졌다 — $after", 0, after.count { it.stale })
        instrumentation.runOnMainSync {
            val s = revived.snapshot(revived.uptime())
            assertTrue("다시 켠 판이 판정 기다림이 아니다 — $s", s.waitingForResult && s.stoppedByRestart)
            assertEquals("다시 켠 판의 거리는 서버 거리 그대로", before.toInt(), s.myDistance)
        }
        fun endScene(name: String) {
            assertTrue("$name: 다시 켬 글이 없다", hasText(HillDuelNoticeText.restartStopped) && hasText(HillDuelNoticeText.judging))
            assertFalse("$name: 다시 켠 판에 '커피가 떨어졌어요'가 남았다", hasText(HillDuelNoticeText.outOfCoffee))
            assertFalse("$name: 다시 켠 판에 탭 막대가 보인다", exists(ShellTabTags.BAR))
            assertDarkBars(name, shot(name))
        }
        endScene("restart-end")
        instrumentation.runOnMainSync { dark.value = true }
        frames(ms = 400)
        endScene("dark-restart-end")
        instrumentation.runOnMainSync { dark.value = false }
        frames(ms = 300)

        // 판이 닫힌다(상대도 커피 끝 · 더 멀리 — 둘 다 커피 끝 판정): 결과 까닭 한 줄도 다시 켬.
        book.opDist = before + 260
        book.opOutAt = book.nowMs()
        book.winnerID = PEER
        book.finishReason = "fuel"
        book.finish = true
        frames(until = 8_000) { exists(HillDuelTags.RESULT) }
        frames(ms = 600)
        fun resultScene(name: String) {
            assertTrue("$name: 결과가 아니다", exists(HillDuelTags.RESULT) && hasText(HillDuelNoticeText.lost))
            assertTrue("$name: 결과 까닭이 다시 켬이 아니다", hasText(HillDuelNoticeText.restartStopped))
            assertFalse("$name: 결과에 커피 까닭이 남았다", hasText(HillDuelNoticeText.reasonText(HillDuelEndReason.fuel, won = false)))
            assertTrue("$name: 내 거리가 서버 거리가 아니다", hasText(HillDuelNoticeText.meters(before.toInt())))
            assertDarkBars(name, shot(name))
        }
        resultScene("restart-result")
        instrumentation.runOnMainSync { dark.value = true }
        frames(ms = 400)
        resultScene("dark-restart-result")
    }

    /** 죽은 앱 대신 새 조립 앱을 켠다(같은 가짜 서버) — 로그인 → 게임 탭 → 로비 `active_match_id` 로 판을 되찾아 판 화면이 선다. */
    private fun relaunch(current: MutableState<AssembledStubApp>): HillDuelStore {
        val second = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true, extra = ::routes)
        app = second
        instrumentation.runOnMainSync { current.value = second }
        frames(ms = 300) // 죽은 앱의 판 화면(프레임 고리)이 내려간다 — 시험 시계는 손으로 민다
        compose.mainClock.autoAdvance = true
        instrumentation.runOnMainSync { second.phone.start() }
        compose.waitUntil(20_000) { exists(SessionTags.LOGIN_SCREEN) }
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        compose.waitUntil(20_000) { exists(NowTags.SCREEN) }
        // 새 탭 막대는 키보드가 떠 있으면 숨는다(로그인 칸이 닫히며 키보드가 내려간 뒤에 선다) — 시계를 멈추기 전에 막대가 서기를 기다린다.
        compose.waitUntil(20_000) { exists("tab:games") }
        // 여기부터 판 화면이 설 수 있다(쉬지 않는 프레임 고리) — 시험 시계를 손으로 민다(자동으로 두면 '한가해질 때까지' 기다림이 끝나지 않는다).
        compose.mainClock.autoAdvance = false
        val revived = requireNotNull(second.phone.hillDuel) { "다시 켠 조립이 언덕 1:1 스토어를 안 만들었다" }
        compose.onNodeWithTag("tab:games").performClick()
        // 새 게임 고르기는 하던 판을 맨 위 '진행 중' 띠로 보인다(칸은 1:1 줄 뒤쪽이라 옆으로 밀어야 그려진다).
        frames(until = 20_000) { exists(PhoneGamesHubTags.BAND) || exists(HillDuelTags.MATCH) }
        // 허브가 로비를 읽어 active_match_id 로 판을 되찾으면 앱이 판 화면을 스스로 연다(GamesStore.presentHillDuelScreen). 안 열리면 진행 중 띠로 연다.
        val autoOpened = framesWait(8_000) { exists(HillDuelTags.MATCH) }
        Log.i(TAG, "revived autoOpened=$autoOpened")
        if (!autoOpened) {
            // 시험 시계를 멈춘 채로는 performScrollTo(스크롤 애니메이션 — 프레임을 기다린다)가 끝나지 않는다(12-07 기기에서 8분 멈춤).
            // 띠는 이미 그려져 있다(위 exists) — 누름 동작을 바로 부른다(첫 시험의 수락 단추와 같은 방식).
            compose.onNodeWithTag(PhoneGamesHubTags.BAND).performSemanticsAction(SemanticsActions.OnClick)
        }
        frames(until = 20_000) { exists(HillDuelTags.MATCH) && onMain { revived.match?.id == MATCH && revived.game != null } }
        return revived
    }

    /** 로그인 → 게임 탭 → 허브의 언덕 카드('받은 신청 1' 이 선 뒤) → 1:1 언덕 로비. */
    private fun signInAndOpenHillDuel(a: AssembledStubApp): HillDuelStore {
        instrumentation.runOnMainSync { a.phone.start() }
        compose.waitUntil(20_000) { exists(SessionTags.LOGIN_SCREEN) }
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        compose.waitUntil(20_000) { exists(NowTags.SCREEN) }
        val hill = requireNotNull(a.phone.hillDuel) { "조립이 언덕 1:1 스토어를 안 만들었다" }
        // 새 탭 막대는 키보드가 떠 있으면 숨는다(로그인 칸이 닫히며 키보드가 내려간 뒤에 선다) — 막대가 선 뒤 누른다.
        compose.waitUntil(20_000) { exists("tab:games") }
        compose.onNodeWithTag("tab:games").performClick()
        compose.waitUntil(20_000) { exists(PhoneGamesHubTags.tile("hill.duel")) }
        compose.onNodeWithTag(PhoneGamesHubTags.tile("hill.duel")).performScrollTo()
        compose.waitUntil(20_000) { spoken(PhoneGamesHubTags.tile("hill.duel")).contains(GamesHubText.incomingSpoken(1)) }
        compose.onNodeWithTag(PhoneGamesHubTags.tile("hill.duel")).performClick()
        return hill
    }

    /** 메인 스레드에서 값 하나를 읽는다(스토어 칸 — 노드 조회는 시험 스레드에서만). */
    private fun <T> onMain(read: () -> T): T {
        var value: T? = null
        instrumentation.runOnMainSync { value = read() }
        @Suppress("UNCHECKED_CAST")
        return value as T
    }

    /** 시험 시계를 프레임 단위로 민다(실시간도 같이 흐르게 16ms 씩 잔다). [condition](시험 스레드)이 서면 멈춘다 — [until] 을 넘기면 실패. */
    private fun frames(ms: Long = 0, until: Long = 0, condition: (() -> Boolean)? = null) {
        if (condition == null) {
            framesWait(ms) { false }
            return
        }
        if (!framesWait(until, condition)) throw AssertionError("${until}ms 안에 장면이 서지 않았다")
    }

    /** [frames] 와 같되 시한을 넘기면 실패 대신 false. */
    private fun framesWait(limit: Long, condition: () -> Boolean): Boolean {
        val end = SystemClock.elapsedRealtime() + limit
        while (SystemClock.elapsedRealtime() < end) {
            compose.mainClock.advanceTimeByFrame()
            SystemClock.sleep(16)
            if (condition()) return true
        }
        return false
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    private fun hasText(text: String) = compose.onAllNodesWithText(text, substring = false, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    private fun spoken(tag: String): String =
        compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().firstOrNull()
            ?.config?.getOrNull(androidx.compose.ui.semantics.SemanticsProperties.ContentDescription)?.joinToString().orEmpty()

    /** 기기 안 사진을 남기고, 호스트 screencap 용 표식을 찍은 뒤 잠시 멈춘다(그동안 시험 시계를 안 민다 — 화면이 그대로다). 픽셀을 읽을 수 있는 사본을 돌려준다. */
    private fun shot(name: String): Bitmap {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "hillduel-$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        Log.i(TAG, "SHOT $name")
        SystemClock.sleep(HOLD_MS)
        return bitmap.copy(Bitmap.Config.ARGB_8888, false)
    }

    /**
     * 화면 사진의 상태 바 자리 · 내비 막대 자리 평균 밝기(0~1). 위는 가로 가운데 40%(왼쪽 시계 · 오른쪽 아이콘 밖), 아래는 양 끝 25%씩(가운데 손잡이 밖).
     * 막대 높이는 창의 시스템 막대 inset(픽셀 — 사진과 같은 자)으로 잰다.
     */
    private fun barBands(bitmap: Bitmap): Pair<Double, Double> {
        val bars = onMain { requireNotNull(ViewCompat.getRootWindowInsets(requireNotNull(hostView))).getInsets(WindowInsetsCompat.Type.systemBars()) }
        assertTrue("상태 바 · 내비 막대 높이를 못 읽었다 — $bars", bars.top > 0 && bars.bottom > 0)
        val w = bitmap.width
        val h = bitmap.height
        fun mean(xs: List<Int>, ys: List<Int>): Double {
            var sum = 0.0
            for (y in ys) for (x in xs) {
                val c = bitmap.getPixel(x, y)
                sum += (0.2126 * ((c shr 16) and 0xFF) + 0.7152 * ((c shr 8) and 0xFF) + 0.0722 * (c and 0xFF)) / 255.0
            }
            return sum / (xs.size * ys.size)
        }
        val topYs = listOf(bars.top / 4, bars.top / 2, bars.top * 3 / 4)
        val bottomYs = listOf(h - bars.bottom * 3 / 4, h - bars.bottom / 2, h - bars.bottom / 4)
        val top = mean((w * 3 / 10 until w * 7 / 10 step 3).toList(), topYs)
        val bottom = mean((w / 20 until w * 3 / 10 step 3).toList() + (w * 7 / 10 until w * 19 / 20 step 3).toList(), bottomYs)
        Log.i(TAG, "bars top=${bars.top}px bottom=${bars.bottom}px luma top=$top bottom=$bottom")
        return top to bottom
    }

    /** 판 화면이면 상태 바 · 내비 막대 자리도 판 창처럼 어둡다(밝은 모드에서 밝은 띠가 남던 것 — 12-07 결정). */
    private fun assertDarkBars(scene: String, bitmap: Bitmap) {
        val (top, bottom) = barBands(bitmap)
        assertTrue("$scene: 상태 바 자리가 밝은 띠다 — 밝기 $top", top < 0.3)
        assertTrue("$scene: 내비 막대 자리가 밝은 띠다 — 밝기 $bottom", bottom < 0.3)
    }

    private companion object {
        const val TAG = "HillDuelEvidence"
        const val HOLD_MS = 5_000L
        const val MATCH = "dddddddd-0000-4000-8000-0000000000d9"
        const val MATCH2 = "dddddddd-0000-4000-8000-0000000000da"
        const val PEER = StubPeople.HANGYEOL
        const val SEED = 20_261_207L
    }
}
