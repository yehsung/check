// 원본: Sources/CheckCore/HillDuelStoreGame.swift @ bb540cd4 · 24449481 · 42bf9774 · 9c0a5c82(feat/hill-drive-1206 — 맥 1:1 검토 고침 · 상대 끝 뒤 멎음은 끊김 아님 · 12-07 결정 G1 · G2 포함) — Android
//       + 12-07 결정 H3(남은 시간 = 판 시계 · [matchClockSeconds]) · H4(3분 뒤 다시 켠 앱은 3분 끝 글 · [HillDuelStore.resumedAfterTimeUp]) — 세 기기 같은 뜻.
//
// 아잉 언덕 드라이브 1:1 판 구동(계약 §6 '앱이 할 일' · §7 방송) — 엔진 시계 · 페달 · 화면 한 장 · 보고 · 방송 · 유령.
//  · 엔진(규칙 10): 서버 `start_at_ms` 를 단조 시각으로 굳힌 순간([HillDuelStore.startUptime])에 **`action()` 으로만** 출발하고, 그 뒤로는
//    벽시계만큼 단위를 먹인다(`advance` 는 한 번에 1/30초까지만 받으므로 쪼개 먹인다). 출발 전 누름은 페달 값만 바꾼다(엔진이 1:1 에선
//    Ready 에서 누름으로 출발하지 않는다). 화면이 매 프레임 [catchUpEngine] 을 부르고, 화면이 닫혀 있어도 판 루프가 부른다.
//  · 보고: 준비(첫 보고 seq 1 · 0 m, 화면이 보일 때만) → 달리는 동안 **방송이 붙어 있을 때만 3초, 아니면 1초**(규칙 3 — 15초 침묵 = 패,
//    거리가 안 늘어도 보낸다) → 결승 · 커피 끝은 곧바로(커피 끝은 `p_out`) · 3분이 되면 마지막 거리를 곧바로. 결승 · 커피 끝이 서버에 굳거나
//    3분 유예(grace_end)가 지나면 **판이 finished 가 될 때까지 1초마다 state**(규칙 1 — 계약 §6-5: 두 보고가 같은 순간이면 서버가 판을 못 닫는다).
//    나가 있는 보고가 3초 넘게 답이 없으면 놓고 새로 낸다 — 늦게 온 옛 답은 번호표로 버린다(규칙 2). 판 상태 묻기는 한 번에 하나(규칙 6).
//    다른 기기가 두는 판은 쓰기 0 — 화면이 보이면 2초마다 state 만.
//  · 방송: 200ms마다 한 장(표시 전용). 끊기면 1초 뒤 다시 · 잇달아 세 번까지, 정책 거절이면 곧바로 접는다 — 접은 채널은 같은 토큰으로
//    다시 열지 않는다(보고 응답마다 다시 붙던 길 · 12-07 검토). 서버가 frames 를 null 로 주면 닫고 다시 켜지면 연다(규칙 4).
//    로그인 토큰이 바뀌면 열린 채널에 새 토큰을 민다(규칙 8).
//  · 안드로이드 더함: 앱이 뒤로 갈 때(ON_STOP) 곧바로 보고 한 번([flushReportNow]).
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.net.hillDuelReport
import com.yehsung.aingcheck.core.net.realtime.RealtimeJoinRejection
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.tetris.DuelCall
import com.yehsung.aingcheck.core.stores.tetris.delayMillis
import com.yehsung.aingcheck.core.wire.games.HillDuelRPCStatus
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

object HillDuelTiming {
    /** 방송이 끊기면 다시 여는 횟수. */
    const val FRAME_RETRY_LIMIT: Int = 3

    /** 한 번 부를 때 따라잡는 시간의 상한(단위 — 2초). 잠자기에서 깨어난 큰 틈은 여러 걸음에 나눠 메운다. */
    const val MAX_CATCH_UP_UNITS_PER_CALL: Int = 2 * HillGame.stepsPerSecond * HillGame.unitsPerStep

    /** 보고 하한(서버 250ms) — 끝 보고를 이보다 촘촘히 보내지 않는다. */
    const val REPORT_FLOOR_SECONDS: Double = 0.25

    /** 나가 있는 보고 · 조회가 이만큼(단조 초) 답이 없으면 놓고 새로 낸다(규칙 2 · 6). */
    const val REPORT_STALL_SECONDS: Double = 3.0

    /** 다른 기기가 두는 판을 보는 화면의 state 조회 간격(초). */
    const val WATCH_POLL_SECONDS: Double = 2.0

    /** 판이 끝나기를 기다리는 동안 state 조회 간격(초 — 규칙 1 '1~2초마다'). */
    const val FINAL_POLL_SECONDS: Double = 1.0
}

// MARK: 화면 한 장

fun HillDuelStore.snapshot(now: Double): HillDuelSnapshot {
    val ghostNow = ghost
    var shot = HillDuelSnapshot(
        screen = HillDuelScreen.lobby, opponentCrashes = ghostNow.crashCount, hasGhost = ghostNow.latest != null,
        ghostStale = ghostNow.isStale(now), stoppedByRestart = stoppedByRestart, resumedAfterTimeUp = resumedAfterTimeUp,
    )
    val m = match ?: return shot
    // H3: 남은 시간은 판 시계(엔진 시각이 아니다 — 엔진이 먼저 끝나도 · 엔진이 없어도 흐른다).
    shot = shot.copy(remainingSeconds = matchClockSeconds(m, now))
    val latest = ghostNow.latest
    // 서버에 굳은 상대 끝(결승 · 커피 끝)이 먼저 — 끝난 뒤 1초 방송을 놓쳐 마지막 장이 '달림'이어도 끝은 끝이다(맥 24449481).
    val serverEnd = if (m.opponentGoal) HillGame.DuelStatus.finished else if (m.opponentOut) HillGame.DuelStatus.outOfCoffee else null
    val opponentStatus = serverEnd ?: latest?.status
    var stale = shot.ghostStale
    // 상대 판이 끝났으면(결승 · 커피 끝) 방송은 끝난 뒤 1초만 오고 **멎는 것이 정상**이다 — 끊김이 아니다. 흐리게 · '연결 확인 중'을
    // 띄우지 않고 유령은 마지막 자리에 선다(재생 머리는 최신 장을 넘지 않는다). 상태는 화면이 유령 이름표 칩으로 말한다(12-07 검토 F1).
    if (opponentStatus == HillGame.DuelStatus.finished || opponentStatus == HillGame.DuelStatus.outOfCoffee) stale = false
    // 3분이 다 됐으면(출발 + limit_s — 두 엔진이 같은 서버 출발 시각으로 돈다) 상대 판도 끝났다. 끝난 뒤 1초 방송하고 멎는 것이 정상이라
    // 판정이 닫힐 때까지(끝 + 3초 유예 + 정산) 유령을 흐리지 않는다 — 내가 먼저 끝나 기다리는 판도 같다(판 끝 · 맥 42bf9774).
    // 칩은 없다(위 시계 0:00 · '판정 중' 알약이 말한다). 진짜 끊김(내 보고가 두 번 연달아 실패)은 [HillDuelStore.connectionTrouble] 이 따로 낸다.
    val startAt = startUptime
    if (startAt != null && now >= startAt + m.limitS) stale = false
    shot = shot.copy(
        goal = m.goalM,
        opponentDistance = min(m.goalM, max(m.opponentServerDist, latest?.distance ?: 0)),
        opponentStatus = opponentStatus,
        ghostStale = stale,
    )
    val g = game
    if (g != null) {
        shot = shot.copy(
            myDistance = max(g.score, m.myServerDist), myStatus = g.duelStatus, myCrashes = g.crashCount,
            respawnSeconds = if (g.respawnTicksLeft > 0) ceil(g.respawnTicksLeft.toDouble() / HillGame.stepsPerSecond).toInt() else null,
        )
    } else {
        shot = shot.copy(myDistance = m.myServerDist)
    }
    if (m.isFinished) {
        // G1: 끝난 판의 방송은 이 앱이 닫았다([closeFrames]) — 멎음은 끊김이 아니다. 결과 카드 뒤 유령은 흐리지 않는다: 끝나고 1초 뒤 흐려지지 않고,
        // 끝나기 전에 멎어 흐렸던 유령(상대 연결 끊김 판)도 결과 카드 뒤에선 제 색이다(맥 9c0a5c82 · 아이폰 Swift 코어 `shot.ghostStale = false` 와 같은 뜻 —
        // 12-07 안드로이드 검토: 끝난 순간의 흐림을 굳히던 것은 아이폰 화면과 달랐다).
        return shot.copy(
            screen = HillDuelScreen.finished, ghostStale = false,
            myDistance = m.finalMe ?: shot.myDistance, opponentDistance = m.finalOpponent ?: shot.opponentDistance,
        )
    }
    val start = startUptime
    if (start == null || g == null) return shot.copy(screen = HillDuelScreen.waiting)
    if (now < start) return shot.copy(screen = HillDuelScreen.countdown, countdown = start - now)
    // 내 엔진이 끝났거나(결승 · 커피 끝 · 3분) 판 시계가 3분을 넘었다 — 엔진이 아직 따라잡는 중이어도(3분 뒤 다시 켠 앱 · 뒤에 있다 돌아온 앱) 내 판은
    // 끝났다. 시계가 0:00 인데 판정 알약이 없던 틈을 없앤다(H3 · H4 — 맥 · 아이폰 Swift 코어 `clockEnded` 와 같은 뜻).
    val clockEnded = now >= start + m.limitS
    return shot.copy(screen = HillDuelScreen.playing, waitingForResult = g.endReason != null || clockEnded)
}

/**
 * 판 시계(H3 — 12-07 결정 · 세 기기 같은 뜻): 남은 시간 = 서버 출발 시각 + 제한 시간 − 지금. 출발 시각은 서버 시계 보정을 거쳐 단조 시각으로
 * 굳혔다([HillDuelStore.startUptime] — 엔진 출발과 같은 순간). 엔진의 남은 걸음을 읽지 않는다 — 엔진은 내 판이 끝나면(결승 · 커피 끝 · 다시 켠 자리)
 * 서고, 다른 기기 판엔 없다. 상대가 달리는 동안 실제 남은 시간이 흘러야 한다.
 * 끝난 판은 판이 끝난 시각(서버 `finished_at_ms`)의 판 시계에 멈춘다(G1 — 결과 카드가 뜨면 안 움직인다 · 3분 끝이면 0). 출발 전(3-2-1) · 출발 모름
 * (준비 기다림 · 서지 않은 판)은 제한 시간 그대로. 0 … 제한 시간 안으로 자른다.
 */
internal fun HillDuelStore.matchClockSeconds(m: HillDuelMatch, now: Double): Int {
    val limit = m.limitS
    val left: Double = if (m.isFinished) {
        val end = m.endAtServerMs ?: m.startAtServerMs?.let { it + limit * 1000.0 } ?: return limit
        val endedAt = m.finishedAtServerMs ?: return 0
        (end - endedAt) / 1000
    } else {
        val start = startUptime ?: return limit
        start + limit - now
    }
    // 1µs 덜어 올림 — 딱 떨어지는 초(출발 + 2초 = 178)가 부동소수 찌꺼기로 한 칸 올라가지 않게(엔진 걸음 셈과 같은 칸).
    return ceil(left - 1e-6).toInt().coerceIn(0, limit)
}

// MARK: 엔진 시계(규칙 10)

/**
 * 엔진을 지금(단조 시각)까지 먹인다 — 출발 전이면 아무것도 안 하고, 출발 순간 `action()`. 화면 프레임 · 판 루프가 둘 다 부른다
 * (먹인 양을 들고 있어 몇 번을 불러도 벽시계만큼만 간다).
 * 끝난 판은 더 먹이지 않는다(G1 — 결과 카드가 뜨면 뒤의 판 그림 · 남은 시간이 멈춘다. 결과 카드 · 받은 신청 초읽기로 화면이 다시 그려져도 차가 안 간다).
 * 다시 켠 판(G2)은 처음 따라잡는 목표를 다시 켠 자리로 적고, 그 자리까지 따라잡는 사이 커피가 떨어졌는지 한 번 가른다([HillDuelStore.stoppedByRestart]).
 */
fun HillDuelStore.catchUpEngine(now: Double) {
    if (match?.isFinished == true) return
    val start = startUptime ?: return
    val g = game ?: return
    if (now < start) return
    if (g.phase == HillGame.Phase.Ready) g.action()
    val unitsPerSecond = (HillGame.stepsPerSecond * HillGame.unitsPerStep).toDouble()
    val target = floor((now - start) * unitsPerSecond).toLong()
    if (resumedRun && resumeUnits == null) resumeUnits = target
    var budget = HillDuelTiming.MAX_CATCH_UP_UNITS_PER_CALL.toLong()
    while (fedUnits < target && budget > 0 && g.isPlaying) {
        val chunk = min(HillGame.maxStepUnits.toLong(), min(target - fedUnits, budget))
        g.advance(chunk.toInt())
        fedUnits += chunk
        budget -= chunk
    }
    if (!g.isPlaying) fedUnits = max(fedUnits, target)
    judgeRestartStop(g)
}

/**
 * 다시 켠 판(G2)을 한 번 가른다 — 다시 켠 자리까지 따라잡았거나 그 전에 엔진이 끝났을 때. 그때 엔진이 커피 끝이면 내 판은 다시 켠 자리에서 끝난 것이다
 * (손 뗀 엔진은 출발 30초에 커피가 떨어진다 — 출발 30초 뒤에 다시 켠 판). 보고는 그대로 서버 거리 · `p_out`(규칙은 그대로).
 * 다시 켠 자리가 3분 끝(출발 + 제한 시간) 뒤면 다시 켬이 아니다(H4) — 판은 이미 3분으로 끝나 판정을 기다리던 중이다([HillDuelStore.resumedAfterTimeUp]).
 */
private fun HillDuelStore.judgeRestartStop(g: HillGame) {
    val resumeAt = resumeUnits ?: return
    if (resumeJudged || (fedUnits < resumeAt && g.endReason == null)) return
    resumeJudged = true
    val limitUnits = match?.let { it.limitTicks.toLong() * HillGame.unitsPerStep } ?: Long.MAX_VALUE
    resumedAfterTimeUp = resumeAt >= limitUnits
    stoppedByRestart = !resumedAfterTimeUp && g.endReason == HillGame.EndReason.outOfCoffee
    if (resumedAfterTimeUp) log("restarted after the 3 minutes — waiting for the judgement (server ${match?.myServerDist} m)")
    if (stoppedByRestart) log("restarted after the coffee ran out — the run ends where it restarted (server ${match?.myServerDist} m)")
}

/** 유령 머리를 민다(화면 프레임마다). 끝난 판은 멈춘 그림이라 밀지 않는다(G1). */
fun HillDuelStore.advanceGhost(now: Double) {
    if (match?.isFinished == true) return
    ghost.advance(now)
}

// MARK: 페달

/** 페달이 지금 듣는가 — 내 판이 카운트다운 · 달리는 중이고 이 기기 판일 때. */
val HillDuelStore.acceptsPedals: Boolean
    get() {
        val m = match ?: return false
        if (m.isFinished || m.otherDevice || game == null || startUptime == null) return false
        val screen = snapshot(uptime()).screen
        return screen == HillDuelScreen.countdown || screen == HillDuelScreen.playing
    }

/** 페달 누름 · 뗌. 뗌은 언제나 받는다. 누름은 [acceptsPedals] 일 때만. 출발 전 누름은 페달 값만 바뀐다(규칙 10). */
fun HillDuelStore.pedal(gas: Boolean, down: Boolean) {
    if (down && !acceptsPedals) return
    catchUpEngine(uptime())
    if (gas) gasHeld = down else brakeHeld = down
    game?.setControls(gasHeld, brakeHeld)
}

/** 모든 출구(화면 숨김 · 닫힘 · ON_PAUSE · 판 끝 · 새 판)에서 — 누르고 있던 둘을 놓는다(멱등, 페달 굳음 막기). */
fun HillDuelStore.releasePedals() {
    gasHeld = false
    brakeHeld = false
    game?.releaseControls()
}

// MARK: 판 루프

internal fun HillDuelStore.ensureLoop() {
    if (loopJob != null) return
    val m = match ?: return
    if (m.isFinished) return
    val generation = resetGeneration
    loopJob = scope.launch {
        while (isActive) {
            if (resetGeneration != generation) return@launch
            val current = match
            if (current == null || current.isFinished) {
                loopJob = null
                return@launch
            }
            tick()
            delay(delayMillis(loopStepSeconds))
        }
    }
}

/** 판 루프 한 걸음(시험이 직접 부른다). */
fun HillDuelStore.tick() {
    val m = match ?: return
    if (m.isFinished) return
    val now = uptime()
    if (m.otherDevice) {
        // 구경만(쓰기 0). 화면이 보이면 2초마다 state — 이 기기는 보고 응답이 없어서, 초인종이 끊기면 판 끝을 못 본다.
        if (isWindowVisible && !isWindowOccluded && now - lastFinalPollUptime >= HillDuelTiming.WATCH_POLL_SECONDS) pollStateFromLoop(now)
        return
    }
    abandonStalledReportIfNeeded(now)
    if (!m.meReady) {
        // 준비 = 화면이 보일 때 첫 보고(seq 1 · 0 m) — 수락만 하고 화면을 안 연 판이 저 혼자 시작되지 않게.
        if (!readySent && isWindowVisible && !reportInFlight) {
            readySent = true
            sendReport(0, false)
        } else if (now - lastFinalPollUptime >= 2) {
            pollStateFromLoop(now)
        }
        return
    }
    val start = startUptime
    if (start == null || game == null) {
        // 상대 준비 · 시작 시각을 기다린다 — 초인종이 끊긴 기기도 시작을 놓치지 않게 1초마다 조회.
        if (now - lastFinalPollUptime >= 1) pollStateFromLoop(now)
        return
    }
    catchUpEngine(now)
    ghost.advance(now)
    val g = game ?: return
    if (now < start) return
    if (g.endReason != null && endedUptime == null) {
        endedUptime = now
        releasePedals()
    }
    // 방송 — 달리는 동안 + 끝난 뒤 1초(상대가 결승 · 커피 끝 상태를 보게).
    val frameInterval = max(m.frameMs, 50L).toDouble() / 1000
    val ended = endedUptime
    if (framesJoined && now - lastFrameUptime >= frameInterval && (ended == null || now - ended < 1)) {
        lastFrameUptime = now
        sendFrame(g)
    }
    reportStep(g, m, now, start)
}

private fun HillDuelStore.reportStep(g: HillGame, m: HillDuelMatch, now: Double, start: Double) {
    if (reportInFlight) return
    val since = now - lastReportUptime
    val dist = reportDistance(g, m)
    val pollDue = now - lastFinalPollUptime >= HillDuelTiming.FINAL_POLL_SECONDS
    when (g.endReason) {
        HillGame.EndReason.goal, HillGame.EndReason.outOfCoffee -> {
            // 결승 · 커피 끝 — 서버에 굳을 때까지 곧바로(첫 번은 하한 250ms, 다시 보내기는 report_ms) · 굳으면 끝날 때까지 1초마다 state(규칙 1).
            // H9(12-07 — 서버 초안 · 계약을 읽고 그대로 둠): 판 시계가 3분을 넘은 뒤(3분 뒤 다시 켠 앱 · 돌아온 앱)의 커피 끝(`p_out`)은 결과 까닭을
            // '커피 끝'으로 못 바꾼다 — 서버 `out_at` 은 그 보고를 적은 서버 시각이고 fuel 판정은 둘 다 `out_at ≤ 끝`일 때만(`hill_duel__due` ③ ·
            // 계약 §2-3), 끝 + 3초 뒤 보고는 적지도 않는다. 이 앱이 3분을 넘었다고 볼 때 서버는 이미 넘었다(시계 보정은 받은 응답에 적힌
            // 서버 지금으로 재므로 응답이 오는 길만큼 뒤처지고, 보고는 그 뒤에 닿는다).
            val frozen = m.myServerGoal || m.myServerOut
            val floorSeconds = if (endReportSent) m.reportMs.toDouble() / 1000 else HillDuelTiming.REPORT_FLOOR_SECONDS
            if (!frozen && since >= floorSeconds) {
                endReportSent = true
                sendReport(dist, g.endReason == HillGame.EndReason.outOfCoffee)
            } else if (frozen && pollDue) {
                pollStateFromLoop(now)
            }
        }
        HillGame.EndReason.timeUp, HillGame.EndReason.crashed, HillGame.EndReason.courseEnd, HillGame.EndReason.quit,
        HillGame.EndReason.pit -> {
            // 3분 — 마지막 거리를 곧바로 한 번, 서버가 덜 적었으면 유예 안에서 다시. 그 뒤로는 1초마다 state(계약 §6-5 grace_end 뒤).
            val graceEnd = start + m.limitS + 3
            if (!endReportSent && since >= HillDuelTiming.REPORT_FLOOR_SECONDS) {
                endReportSent = true
                sendReport(dist, false)
            } else if (endReportSent && dist > m.myServerDist && now < graceEnd && since >= m.reportMs.toDouble() / 1000) {
                sendReport(dist, false)
            } else if (pollDue) {
                pollStateFromLoop(now)
            }
        }
        null -> {
            // 달리는 중 — 거리가 안 늘어도 보낸다(15초 침묵 = 패). 방송이 **살아 있으면** 3초, 아니면 1초(규칙 3 · 계약 §7 끝 줄).
            val interval = (if (broadcastHealthy(now)) m.checkpointMs else m.reportMs).toDouble() / 1000
            if (since >= interval) {
                sendReport(dist, false)
            } else if (now > start + m.limitS + 1 && pollDue) {
                // 엔진은 아직인데 서버 끝이 지났다(시계 어긋남) — 결과를 묻는다.
                pollStateFromLoop(now)
            }
        }
    }
}

/**
 * 판 루프의 state 조회(규칙 6) — 박자([HillDuelStore.lastFinalPollUptime])를 찍고, 앞 조회가 아직 나가 있으면(멎은 지 3초 전) 새로 내지 않는다
 * (망이 멎으면 1초마다 조회가 쌓여 수십 개가 한꺼번에 돌아오던 길). 판정은 응답의 state 만 따른다.
 */
internal fun HillDuelStore.pollStateFromLoop(now: Double) {
    lastFinalPollUptime = now
    val sent = statePollSentUptime
    if (sent != null && now - sent < HillDuelTiming.REPORT_STALL_SECONDS) return
    statePollTicket += 1
    val ticket = statePollTicket
    statePollSentUptime = now
    scope.launch {
        refreshState()
        if (ticket == statePollTicket) statePollSentUptime = null
    }
}

/** 나가 있는 보고가 3초 넘게 답이 없으면 놓는다(규칙 2 — 요청은 끊지 않는다, 그 늦은 답은 번호표가 바뀌어 버려진다). 실패 한 번으로 센다. */
internal fun HillDuelStore.abandonStalledReportIfNeeded(now: Double) {
    val sent = reportSentUptime ?: return
    if (!reportInFlight || now - sent < HillDuelTiming.REPORT_STALL_SECONDS) return
    reportTicket += 1
    reportInFlight = false
    reportSentUptime = null
    if (reportInFlightIsReady) readySent = false
    reportInFlightIsReady = false
    reportFailures += 1
    if (reportFailures >= 2) connectionTrouble = true
    log("report stalled ${((now - sent) * 10).toInt() / 10.0}s — abandoned streak=$reportFailures")
}

/** 방송이 살아 있는가 — 채널이 붙었고 상대 프레임을 받았고 마지막 장이 1초 안에 왔다. */
fun HillDuelStore.broadcastHealthy(now: Double): Boolean = framesJoined && ghost.latest != null && !ghost.isStale(now)

internal fun HillDuelStore.sendReport(dist: Int, out: Boolean) {
    if (reportInFlight) return
    val m = match ?: return
    if (m.otherDevice) return
    reportInFlight = true
    val sentAt = uptime()
    lastReportUptime = sentAt
    reportSentUptime = sentAt
    reportTicket += 1
    val ticket = reportTicket
    val id = m.id
    val seq = max(m.mySeq, lastSentSeq) + 1
    lastSentSeq = seq
    val isReady = !m.meReady
    reportInFlightIsReady = isReady
    val distance = max(0, dist).toLong()
    scope.launch {
        val result = perform { service, token -> service.hillDuelReport(token, id, seq, distance, out) }
        // 멎어 버린 보고 · 접은 판 보고의 늦은 답 — 자리는 그 뒤에 낸 보고가 쥐고 있다(규칙 2).
        if (ticket != reportTicket) return@launch
        reportInFlight = false
        reportSentUptime = null
        reportInFlightIsReady = false
        when (result) {
            null -> Unit
            is DuelCall.Failure -> {
                reportFailures += 1
                if (reportFailures >= 2) connectionTrouble = true
                if (isReady) readySent = false
            }
            is DuelCall.Success -> {
                val response = result.value
                reportFailures = 0
                connectionTrouble = false
                noteServerNow(response.state?.serverNowMs ?: response.serverNowMs)
                when (response.status) {
                    HillDuelRPCStatus.otherDevice -> notice = HillDuelNoticeText.otherDevice
                    HillDuelRPCStatus.unsupportedClient -> updateRequired = true
                    HillDuelRPCStatus.notFound -> if (match?.id == id) {
                        clearMatch()
                        return@launch
                    }
                    else -> Unit
                }
                response.state?.let { applyState(it) }
                noteRuby(response.state?.rubyBalance)
            }
        }
    }
}

/**
 * 앱이 뒤로 갈 때(ON_STOP) 지금 거리를 곧바로 한 번 보낸다 — OS 가 판 루프를 재우기 전에 서버가 마지막 자리를 안다.
 * 준비 전 · 출발 전 · 다른 기기 판 · 이미 굳은 끝(결승 · 커피 끝)은 보내지 않는다. 나가 있는 보고가 있으면 그것이 같은 일을 한다.
 */
fun HillDuelStore.flushReportNow() {
    val m = match ?: return
    if (m.isFinished || m.otherDevice || !m.meReady || reportInFlight) return
    val start = startUptime ?: return
    val g = game ?: return
    val now = uptime()
    if (now < start) return
    if (m.myServerGoal || m.myServerOut) return
    catchUpEngine(now)
    if (g.endReason != null) endReportSent = true
    sendReport(reportDistance(g, m), g.endReason == HillGame.EndReason.outOfCoffee)
}

/**
 * 보고할 거리 — 엔진 거리와 서버에 이미 적힌 내 거리 중 큰 쪽(계약 §4.5 '`p_dist_m` … 줄지 않는다').
 * 앱이 죽었다 다시 켜지면 엔진은 출발선부터 손 뗀 채 다시 굴러 서버 거리보다 짧다. 그 값을 그대로 보내면 서버 단조 가드(seq 는 앞섰는데
 * 거리가 줄었다 · 같은 기기)가 `stale` 로 돌려 **적지도 않고 last_seen 도 안 늘린다** — 보고를 1초마다 내도 15초 뒤 침묵 패가 된다
 * (12-07 안드로이드 1:1 검토 · 맥 · 아이폰도 같은 자리). 평소엔 서버 거리 ≤ 엔진 거리라(시간 하한이 깎을 뿐) 엔진 거리 그대로다.
 */
internal fun reportDistance(g: HillGame, m: HillDuelMatch): Int = max(g.score, m.myServerDist)

// MARK: 방송

internal fun HillDuelStore.openFramesIfNeeded() {
    val m = match ?: return
    if (m.isFinished || m.otherDevice) return
    val topic = m.frameTopic ?: return
    if (frameTopicOpen == topic) return
    val host = host ?: return
    val session = host.session ?: return
    val apiKey = host.service.anonKey ?: return
    val gaveUp = framesGaveUpToken
    if (gaveUp != null) {
        // 접은 채널은 같은 토큰으로 다시 열지 않는다(다시 열어도 또 거절 — 보고 응답마다 붙었다 끊기던 길). 토큰이 바뀌었으면 한 번 더 열어 본다.
        if (gaveUp == session.accessToken) return
        clearFramesGiveUp()
    }
    if (frameChannel == null) frameChannel = makeFrameChannel()
    val channel = frameChannel ?: return
    frameTopicOpen = topic
    framesJoined = false
    frameAccessToken = session.accessToken
    channel.onEvent = { event -> receiveFrameEvent(event) }
    channel.connect(host.service.projectURL, apiKey, session.accessToken, topic)
}

internal fun HillDuelStore.closeFrames() {
    frameChannel?.disconnect()
    frameTopicOpen = null
    framesJoined = false
    frameAccessToken = null
    clearFramesGiveUp()
}

/** 방송 포기를 푼다 — 잇단 실패 수도 0 으로(서버가 방송을 껐다 켬 · 새 판 · 새 토큰). */
internal fun HillDuelStore.clearFramesGiveUp() {
    framesGaveUpToken = null
    frameRetries = 0
}

/** 이 판에서 방송을 접는다(같은 토큰으로는 다시 열지 않는다) — 보고는 1초 박자로 끝까지 간다(규칙 3). */
private fun HillDuelStore.giveUpFrames(token: String?) {
    framesGaveUpToken = token ?: host?.session?.accessToken ?: ""
    log("frames given up retries=$frameRetries")
}

/** 판 중 세션 토큰이 바뀌었으면 열린 채널에 밀어 넣는다(규칙 8 — 안 보내면 옛 토큰이 만료될 때 채널이 닫혀 유령이 끊긴다). 붙은 뒤 · 바뀐 때만. */
internal fun HillDuelStore.pushFrameTokenIfChanged() {
    if (!framesJoined || frameTopicOpen == null) return
    val token = host?.session?.accessToken ?: return
    val used = frameAccessToken ?: return
    if (token == used) return
    frameAccessToken = token
    frameChannel?.pushAccessToken(token)
}

internal fun HillDuelStore.sendFrame(g: HillGame) {
    if (frameTopicOpen == null) return
    val channel = frameChannel ?: return
    pushFrameTokenIfChanged()
    frameSeq += 1
    channel.send(HillDuelFrame.EVENT, HillDuelFrame.of(g, frameSeq).payload)
}

fun HillDuelStore.receiveFrameEvent(event: HillDuelFrameChannelEvent) {
    when (event) {
        is HillDuelFrameChannelEvent.Frame -> applyFrame(event.frame)
        is HillDuelFrameChannelEvent.Rejected -> Unit
        is HillDuelFrameChannelEvent.Transport -> when (val t = event.event) {
            RealtimeTransportEvent.Joined -> {
                framesJoined = true
                frameRetries = 0 // '세 번까지'는 잇단 실패 — 붙으면 다시 센다(한 판 3분에 세 번 끊겼다고 남은 판 내내 유령을 잃지 않게).
            }
            is RealtimeTransportEvent.JoinRejected -> if (t.rejection == RealtimeJoinRejection.Unauthorized) {
                // 정책이 토픽을 거절했다(서버 스위치 꺼짐 · 판 밖) — 같은 토큰으로 다시 열어도 안 낫는다(보고 1초 간격으로 끝까지 간다).
                val token = frameAccessToken
                frameChannel?.disconnect()
                frameTopicOpen = null
                framesJoined = false
                frameRetries = HillDuelTiming.FRAME_RETRY_LIMIT
                giveUpFrames(token)
            } else {
                retryFrames()
            }
            is RealtimeTransportEvent.Closed, RealtimeTransportEvent.HeartbeatTimedOut -> retryFrames()
            else -> Unit
        }
    }
}

private fun HillDuelStore.retryFrames() {
    val topic = frameTopicOpen
    frameChannel?.disconnect()
    frameTopicOpen = null
    framesJoined = false
    val m = match ?: return
    if (topic == null || m.frameTopic != topic || m.isFinished) return
    if (frameRetries >= HillDuelTiming.FRAME_RETRY_LIMIT) {
        giveUpFrames(frameAccessToken)
        return
    }
    frameRetries += 1
    val generation = resetGeneration
    scope.launch {
        delay(1_000)
        if (resetGeneration != generation) return@launch
        openFramesIfNeeded()
    }
}

/** 상대 방송 한 장(표시 전용) — 진행 중 판에서만 유령에 넣는다. */
fun HillDuelStore.applyFrame(frame: HillDuelFrame) {
    val m = match ?: return
    if (m.isFinished || m.otherDevice) return
    ghost.receive(frame, uptime())
}
