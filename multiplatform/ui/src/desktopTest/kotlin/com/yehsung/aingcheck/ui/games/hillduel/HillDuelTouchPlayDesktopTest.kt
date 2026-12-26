@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-21 폰 조작 훑기(탱크 1:1 '안 움직임' 고장 #d_QTeHg0KMNYRG 뒤 · 대표 상시 규칙 #r_xIFgOU2arRYq).
// 언덕 묘기 코스 **1:1** 판 화면(GamesHillDuelMatchView · 프레임 시계 켬 — 고정 시각 아님)에 **손가락을 넣어** 둔다.
// 기존 HillDuelScreenDesktopTest 는 고정 시각(fixedNow)으로 3-2-1 누름 하나만 쟀다. 여기서는 화면 시계를 흘려 판을 실제로 굴리고
// 엔진(HillDuelStore.game)의 차 자리 · 누름을 잰다.
//  ① 3-2-1 에 가속을 밟아 쥔 채 판이 열리면 달린다 → 브레이크로 늦춘다 → 두 페달 함께 → 넘어져 다시 서도(묘기 코스 리스폰) 쥔 손가락의
//     가속이 엔진에 그대로 들어간다(같은 걸음에서 엔진에 가속을 바로 넣은 쌍둥이와 같은 자리) → 다 떼면 풀린다.
//     기록(단언 없음 · HILL-DUEL TRACE/respawn 줄): 이 씨앗(20261221)의 190 m 점프대에서 착지에 넘어지면 4 m 뒤 뜀판 위에서 다시 서고,
//     가속만 · 브레이크로 물러섰다 가속 · 땅=가속 공중=브레이크 셋 다 못 넘었다(12-21 밤 실측). 손가락 입력은 쌍둥이와 같으므로 조작 고장이
//     아니라 엔진 리스폰 자리 몫이다 — 세 기기 같은 엔진이라 엔진 담당이 볼 일(android-sweep-REPORT.md).
//  ② [기권] → 가운데 상자 [기권하기] → 서버 기권 → 결과 카드 → [로비로].
//  ③ 준비 기다림 화면에서 밟은 손가락(흐린 페달) — 3-2-1 이 와도 다시 밟아야 들어간다(현재 동작 기록 · 다시 밟으면 된다).
package com.yehsung.aingcheck.ui.games.hillduel

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillTerrain
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelScreen
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.core.stores.hillduel.snapshot
import com.yehsung.aingcheck.core.wire.games.HillDuelStatePayload
import com.yehsung.aingcheck.core.wire.games.HillDuelWire
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val GAS_FINGER = 0
private const val BRAKE_FINGER = 1

class HillDuelTouchPlayDesktopTest {
    private companion object {
        const val ME = "00000000-0000-4000-8000-0000000000e1"
        const val PEER = "00000000-0000-4000-8000-0000000000e2"
        const val MATCH = "dddddddd-0000-4000-8000-000000001221"
        const val SEED = 20_261_221L
        const val W = 400
        const val H = 1100
    }

    private fun stateJson(nowMs: Double, startMs: Double?, status: String = "active", result: String? = null, winner: String? = null, reason: String? = null): String {
        fun q(v: String?) = v?.let { "\"$it\"" } ?: "null"
        val final = if (status == "finished") """{"me_m":0,"opponent_m":0}""" else "null"
        return """{"match_id":"$MATCH","status":"$status","stake":0,"seed":$SEED,"terrain_version":2,"physics_version":4,"goal_m":1000,"limit_s":180,""" +
            """"server_now_ms":${nowMs.toLong()},"start_at_ms":${startMs?.toLong()},"report_ms":1000,"checkpoint_ms":3000,"frame_ms":200,""" +
            """"me":{"id":"$ME","display_name":"나","ready":true,"seq":1,"dist_m":0,"out_at_ms":null},""" +
            """"opponent":{"id":"$PEER","display_name":"비","character":"fox","ready":true,"seq":1,"dist_m":0,"goal_at_ms":null,"out_at_ms":null},""" +
            """"result":${q(result)},"winner":${q(winner)},"end_reason":${q(reason)},"final":$final,"my_device":"this","frames":null,"ruby_balance":23}"""
    }

    private fun state(nowMs: Double, startMs: Double?): HillDuelStatePayload = SwiftJson.decode(HillDuelStatePayload.serializer(), stateJson(nowMs, startMs))

    /** 판 한 벌 — 진짜 스토어(서버 스텁) · 단조 시계 = 화면 시계. */
    private class Duel(val ui: DesktopComposeUiTest, val rig: BoardGameRig) {
        val store: HillDuelStore = assertNotNull(rig.hillDuel)
        val wallMs: Double get() = rig.clock().timeIntervalSince1970 * 1000
        val screen: HillDuelScreen get() = store.snapshot(store.uptime()).screen
        val game: HillGame get() = assertNotNull(store.game, "엔진이 없다")
        val gas: SemanticsNodeInteraction get() = ui.onNodeWithTag(HillPedalTags.GAS)
        val brake: SemanticsNodeInteraction get() = ui.onNodeWithTag(HillPedalTags.BRAKE)

        fun frame() {
            ui.mainClock.advanceTimeByFrame()
            rig.settle()
        }

        fun frames(n: Int) = repeat(n) { frame() }

        fun runUntil(limit: Int, what: String, cond: () -> Boolean) {
            repeat(limit) {
                if (cond()) return
                frame()
            }
            check(cond()) { "$what — ${limit}장 안에 안 됐다" }
        }
    }

    private fun DesktopComposeUiTest.duel(): Duel {
        val rig = BoardGameRig(me = ME, withHillDuel = true) {
            respondWith(HillDuelWire.RPC.report) { _, _ -> """{"status":"ok"}""" }
            respondWith(HillDuelWire.RPC.resign) { _, _ ->
                val now = 1_900_000_000_000.0
                """{"status":"ok","state":${stateJson(now, now - 30_000, status = "finished", result = "opponent_win", winner = PEER, reason = "resign")}}"""
            }
        }
        val d = Duel(this, rig)
        d.store.uptime = { 1_000.0 + mainClock.currentTime / 1000.0 }
        mainClock.autoAdvance = false
        setContent { BoardTestTheme(dark = true) { GamesHillDuelMatchView(d.store, 60, MiniGameArt.empty, Modifier.fillMaxSize()) } }
        return d
    }

    // MARK: ① 페달 — 3-2-1 · 달림 · 리스폰 · 브레이크 · 두 페달

    @Test
    fun pedalsDriveTheCarLiveFromCountdownThroughRespawnAndBrake() = runDesktopComposeUiTest(W, H) {
        val d = duel()
        d.store.applyState(state(d.wallMs, startMs = d.wallMs + 3_000))
        d.frames(5)
        assertEquals(HillDuelScreen.countdown, d.screen, "3-2-1 이 아니다")
        d.gas.performTouchInput { down(GAS_FINGER, center) }
        d.frames(2)
        assertTrue(d.store.gasHeld && d.game.gasHeld, "3-2-1 에 밟은 가속이 엔진에 안 들어갔다")
        assertEquals(0, d.game.tick, "출발 전에 엔진이 굴렀다")
        d.runUntil(260, "판 열림") { d.screen == HillDuelScreen.playing }
        val startX = d.game.car.cx
        d.frames(120)
        assertTrue(d.game.car.cx > startX && d.game.distanceMeters >= 1, "3-2-1 부터 쥔 가속 — 판이 열렸는데 차가 안 간다: ${d.game.distanceMeters} m")
        val a = d.game.car.cx
        d.frames(10)
        val coasting = d.game.car.cx - a
        d.gas.performTouchInput { up(GAS_FINGER) }
        d.brake.performTouchInput { down(BRAKE_FINGER, center) }
        d.frames(2)
        assertTrue(d.store.brakeHeld && d.game.brakeHeld && !d.game.gasHeld, "판 중 브레이크가 엔진에 안 들어갔다")
        d.frames(90)
        val b = d.game.car.cx
        d.frames(10)
        val braking = d.game.car.cx - b
        assertTrue(braking < coasting, "브레이크 1.5초 — 차가 늦춰지지 않았다: 10장 이동 $coasting → $braking")
        d.gas.performTouchInput { down(GAS_FINGER, center) }
        d.frames(2)
        assertTrue(d.game.gasHeld && d.game.brakeHeld, "두 페달을 함께 밟았는데 엔진엔 하나만 있다")
        d.brake.performTouchInput { up(BRAKE_FINGER) }
        d.frames(2)
        assertTrue(d.game.gasHeld && !d.game.brakeHeld, "브레이크만 뗐는데 가속도 풀렸다")
        println("HILL-DUEL brake: 10장 이동 $coasting → $braking")
        // 쥔 채 계속 — 묘기 코스에서 넘어지면 3초 뒤 다시 선다. 다시 선 뒤에도 같은 손가락으로 달려야 한다.
        var respawned = false
        var respawnNote = ""
        var frame = 0
        while (frame < 60 * 90 && !respawned) {
            if (d.game.crashCount >= 1 && d.game.respawnTicksLeft == 0) respawned = true else d.frame()
            frame += 1
        }
        if (respawned) {
            assertTrue(d.store.gasHeld && d.game.gasHeld, "넘어져 다시 선 뒤 엔진의 가속이 풀렸다(손가락은 그대로)")
            // 같은 자리 · 같은 걸음에서 엔진에 가속을 바로 넣은 쌍둥이(맥 키보드 길과 같은 입구)와 손가락 길이 같은 곳에 닿는가.
            // 다시 선 자리가 점프대 오르막이면 가속만으로는 못 오르고 뒤로 밀리기도 한다 — 그것은 물리지 입력이 아니므로 쌍둥이와 견준다.
            val twin = d.game.copy()
            twin.setControls(true, false)
            val atRespawn = d.game.car.cx
            val respawnTick = d.game.tick
            val zone = d.game.terrain.stunt?.zone(Math.floorDiv(atRespawn, HillTerrain.node))?.piece
            var furthest = atRespawn
            repeat(45) {
                d.frame()
                furthest = maxOf(furthest, d.game.car.cx)
            }
            repeat(d.game.tick - respawnTick) { twin.step() }
            assertEquals(twin.tick, d.game.tick)
            assertEquals(twin.car.cx, d.game.car.cx, "다시 선 뒤 손가락 가속이 엔진에 바로 넣은 가속과 다르게 굴렀다(손가락 길에서 누름이 빠졌다)")
            assertTrue(d.store.gasHeld && d.game.gasHeld || d.game.respawnTicksLeft > 0, "다시 선 뒤 쥔 가속이 풀렸다")
            respawnNote = "다시 선 자리 조각 $zone · 0.75초 안 가장 앞 ${(furthest - atRespawn) shr 20}/16 m · 쌍둥이와 같은 자리"
            // 기록용(단언 없음): 사람처럼 계속 해 본다 — ⓐ 가속만 20초 더 쥔다 ⓑ 떼고 브레이크로 1.5초 물러섰다가 가속 6초.
            val crashesBefore = d.game.crashCount
            val metersBefore = d.game.distanceMeters
            val log = StringBuilder()
            var seenCrash = d.game.crashCount
            var waiting = d.game.respawnTicksLeft > 0
            fun m(x: Long) = (x - d.game.car.originX) shr 24
            repeat(60 * 20) {
                if (!d.game.isPlaying) return@repeat
                d.frame()
                val g = d.game
                if (g.crashCount > seenCrash) {
                    seenCrash = g.crashCount
                    log.append(" 넘어짐@${m(g.car.cx)}m(${g.crashCause})")
                    waiting = true
                }
                if (waiting && g.respawnTicksLeft == 0) {
                    waiting = false
                    log.append(" 다시섬@${m(g.car.cx)}m")
                }
            }
            val kz = d.game.terrain.stunt?.zone(Math.floorDiv(atRespawn, HillTerrain.node))
            if (kz != null) log.append(" · 조각 ${kz.piece} 뜀판끝 ${(kz.lipN.toLong() * HillTerrain.node - d.game.car.originX) shr 24}m 받이 ${(kz.landN.toLong() * HillTerrain.node - d.game.car.originX) shr 24}m")
            println("HILL-DUEL TRACE$log")
            val holdNote = "ⓐ 가속만 20초: ${metersBefore} → ${d.game.distanceMeters} m · 넘어짐 +${d.game.crashCount - crashesBefore}"
            d.runUntil(60 * 5, "다시 섬 기다림") { d.game.respawnTicksLeft == 0 || !d.game.isPlaying }
            d.gas.performTouchInput { up(GAS_FINGER) }
            d.brake.performTouchInput { down(BRAKE_FINGER, center) }
            d.frames(90)
            d.brake.performTouchInput { up(BRAKE_FINGER) }
            d.gas.performTouchInput { down(GAS_FINGER, center) }
            val m2 = d.game.distanceMeters
            repeat(60 * 6) { if (d.game.isPlaying) d.frame() }
            respawnNote += " / $holdNote / ⓑ 물러섰다 가속 6초: $m2 → ${d.game.distanceMeters} m · 판 ${d.game.phase}"
            // ⓒ 사람처럼: 브레이크로 4초 물러서 도움닫기 자리를 만든 뒤, 땅에선 가속 · 뜨면 손을 떼고 브레이크로 앞을 숙인다(15초).
            d.gas.performTouchInput { up(GAS_FINGER) }
            d.runUntil(60 * 5, "다시 섬 기다림") { d.game.respawnTicksLeft == 0 || !d.game.isPlaying }
            d.brake.performTouchInput { down(BRAKE_FINGER, center) }
            d.frames(240)
            d.brake.performTouchInput { up(BRAKE_FINGER) }
            d.frames(2)
            val backTo = (d.game.car.cx - d.game.car.originX) shr 24
            val m3 = d.game.distanceMeters
            var onGas = false
            var onBrake = false
            repeat(60 * 15) {
                if (!d.game.isPlaying) return@repeat
                val air = d.game.car.airborne && d.game.respawnTicksLeft == 0
                if (!air && !onGas) {
                    if (onBrake) { d.brake.performTouchInput { up(BRAKE_FINGER) }; onBrake = false }
                    d.gas.performTouchInput { down(GAS_FINGER, center) }; onGas = true
                } else if (air && !onBrake) {
                    if (onGas) { d.gas.performTouchInput { up(GAS_FINGER) }; onGas = false }
                    d.brake.performTouchInput { down(BRAKE_FINGER, center) }; onBrake = true
                }
                d.frame()
            }
            if (onGas) d.gas.performTouchInput { up(GAS_FINGER) }
            if (onBrake) d.brake.performTouchInput { up(BRAKE_FINGER) }
            d.frames(2)
            respawnNote += " / ⓒ 4초 물러섬(${backTo} m 자리) · 땅=가속 · 공중=브레이크 15초: $m3 → ${d.game.distanceMeters} m · 넘어짐 ${d.game.crashCount}"
            d.gas.performTouchInput { down(GAS_FINGER, center) }
            d.frames(2)
        }
        println("HILL-DUEL respawn: ${if (respawned) "넘어짐 ${d.game.crashCount}번 · $respawnNote" else "${frame}장 안에 안 넘어짐"} · ${d.game.distanceMeters} m")
        d.gas.performTouchInput { up(GAS_FINGER) }
        d.frames(2)
        assertFalse(d.store.gasHeld || d.store.brakeHeld || d.game.gasHeld || d.game.brakeHeld, "다 뗐는데 누름이 남았다")
        d.rig.close()
    }

    // MARK: ② 기권 → 결과 카드 → 로비로

    @Test
    fun resignButtonConfirmsReachesTheServerAndTheResultCardLeadsBackToTheLobby() = runDesktopComposeUiTest(W, H) {
        val d = duel()
        d.store.applyState(state(d.wallMs, startMs = d.wallMs - 1_000))
        d.frames(5)
        assertEquals(HillDuelScreen.playing, d.screen)
        d.gas.performTouchInput { down(GAS_FINGER, center) }
        d.frames(60)
        d.gas.performTouchInput { up(GAS_FINGER) }
        assertTrue(d.game.distanceMeters >= 1, "기권 전 달리기 — 차가 안 갔다")
        onNodeWithTag(HillDuelTags.RESIGN).performScrollTo().performTouchInput { click(center) }
        d.frames(3)
        onNodeWithTag(HillDuelTags.RESIGN_CONFIRM).performTouchInput { click(center) }
        d.frames(5)
        assertEquals(1, d.rig.server.count(HillDuelWire.RPC.resign), "기권하기를 눌렀는데 서버 기권이 안 갔다")
        assertEquals(true, d.store.match?.isFinished, "기권 뒤 판이 안 끝났다")
        onNodeWithTag(HillDuelTags.RESULT).assertExists()
        onNodeWithTag(HillDuelTags.BACK_TO_LOBBY).performTouchInput { click(center) }
        d.frames(3)
        assertNull(d.store.match, "[로비로]를 눌렀는데 판이 남았다")
        d.rig.close()
    }

    // MARK: ③ 준비 기다림에 밟은 손가락

    @Test
    fun aFingerPressedOnTheWaitingScreenNeedsAFreshPressOnceTheCountdownShows() = runDesktopComposeUiTest(W, H) {
        val d = duel()
        d.store.applyState(state(d.wallMs, startMs = null))
        d.frames(5)
        assertEquals(HillDuelScreen.waiting, d.screen, "준비 기다림이 아니다")
        d.gas.performTouchInput { down(GAS_FINGER, center) }
        d.frames(3)
        assertFalse(d.store.gasHeld, "준비 기다림의 흐린 페달이 누름을 받았다")
        d.store.applyState(state(d.wallMs, startMs = d.wallMs + 3_000))
        d.frames(10)
        assertEquals(HillDuelScreen.countdown, d.screen)
        val carried = d.store.gasHeld
        println("HILL-DUEL PROBE 준비 기다림에 밟아 둔 손가락 → 3-2-1 에서 가속 ${if (carried) "들어감" else "안 들어감(다시 밟아야)"}")
        d.gas.performTouchInput { up(GAS_FINGER) }
        d.frames(2)
        d.gas.performTouchInput { down(GAS_FINGER, center) }
        d.frames(2)
        assertTrue(d.store.gasHeld && d.game.gasHeld, "3-2-1 에 다시 밟은 가속이 안 들어갔다")
        d.runUntil(260, "판 열림") { d.screen == HillDuelScreen.playing }
        val x = d.game.car.cx
        d.frames(60)
        assertTrue(d.game.car.cx > x, "다시 밟은 가속으로 차가 안 간다")
        d.gas.performTouchInput { up(GAS_FINGER) }
        d.frames(2)
        d.rig.close()
    }
}
