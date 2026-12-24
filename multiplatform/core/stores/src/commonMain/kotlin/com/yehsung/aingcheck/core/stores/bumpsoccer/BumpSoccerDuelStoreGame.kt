// 원본: Sources/CheckCore/BumpSoccerDuelStoreGame.swift @ 4cec2889(ios-soccer-1206) + 맥 5dbb33d8(참을성 시계는 상대 핑을 본 뒤부터) — Android
//
// 아잉 박치기 축구 1:1 판 구동(계약 §6 '앱이 할 일' · §7 입력 채널 · NET §2) — 핑 · 준비 · 느린 연결 · 세션 프레임 · 장 · 하트비트 · 최종 보고 · 결과 폴링 · 키.
//  · 준비 전: 입력 채널에 붙어 빈 장 핑([LockstepPinger])으로 왕복 10개 → 준비 보고(`p_rtt_ms` = p90, 화면이 보일 때만). 10개가 안 모이면
//    상대 핑을 처음 받고 8초 뒤 모인 만큼(하나도 없으면 8000)으로 낸다 — 상대가 늦게 들어온 시간은 세지 않는다. 망이 통째로 막혀 상대 핑을
//    한 번도 못 받으면 준비를 내지 않는다 → 느린 연결 카드 대신 서버가 30초 뒤 준비 안 함(no_show — 판돈 돌려줌)으로 닫는다(12-08).
//    시작 시각이 생길 때까지 1초마다 state(초인종이 오면 바로). 핑은 판이 설 때까지 계속 보낸다(상대도 내 메아리로 10개를 모은다).
//  · 판 중: 루프가 [BumpSoccerDuelStore.loopStepSeconds] 마다 세션 프레임 한 번 · 나온 장을 소켓에. '골!' · 점수판 · '연장!' 은 **확정 사건**에서만.
//  · 하트비트(`beat`) 3초 · 하한 250ms · desync 는 곧바로. 마지막 채널 닫힘은 다음 beat 에 한 번(`p_rt_close`).
//  · 끝 걸음이 확정되면 곧바로 `final` · 상대가 끝 걸음까지 받았다고 할 때까지 장을 계속 보낸다 · `finished` 가 될 때까지 1.5초마다 state.
//  · 나가 있는 보고가 3초 넘게 답이 없으면 놓고 새로 낸다. 다른 기기가 두는 판은 쓰기 0 — 화면이 보이면 2초마다 state 만.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.net.bumpSoccerReport
import com.yehsung.aingcheck.core.net.realtime.RealtimeJoinRejection
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelReport
import com.yehsung.aingcheck.core.rules.lockstep.frame
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerConst
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerEvents
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerGame
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerSeat
import com.yehsung.aingcheck.core.stores.lockstep.LockstepChannelEvent
import com.yehsung.aingcheck.core.stores.lockstep.LockstepPinger
import com.yehsung.aingcheck.core.stores.tetris.DuelCall
import com.yehsung.aingcheck.core.stores.tetris.delayMillis
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelBeatFields
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRTClose
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelReportKind
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRequests
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelStatus
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.sqrt

object BumpSoccerDuelTiming {
    const val REPORT_STALL_SECONDS: Double = 3.0
    const val WATCH_POLL_SECONDS: Double = 2.0

    /** 시작 시각을 기다리는 동안 · 최종 보고 뒤 결과를 기다리는 동안의 state 간격(계약 §6-2 1초 · §6-6 1~2초). */
    const val WAIT_POLL_SECONDS: Double = 1.0
    const val FINAL_POLL_SECONDS: Double = 1.5

    /** 입력 채널이 잇달아 끊긴 수의 상한(넘으면 같은 토큰으로는 다시 열지 않는다). */
    const val FRAME_RETRY_LIMIT: Int = 10
}

// MARK: 화면 한 장(굵은 값)

/** 지금 화면 단계. */
val BumpSoccerDuelStore.screen: BumpSoccerDuelScreen get() = screen(uptime())

fun BumpSoccerDuelStore.screen(now: Double): BumpSoccerDuelScreen {
    val m = match ?: return BumpSoccerDuelScreen.lobby
    if (m.isFinished) return BumpSoccerDuelScreen.finished
    if (m.otherDevice) return BumpSoccerDuelScreen.waiting
    val clock = startClock
    if (clock == null || session == null) {
        if (m.startAtServerMs == null && m.slowLink != null) return BumpSoccerDuelScreen.slowLink
        return BumpSoccerDuelScreen.waiting
    }
    return if (clock.seconds(now) < 0) BumpSoccerDuelScreen.countdown else BumpSoccerDuelScreen.playing
}

/** 판 시작부터 지난 초(카운트다운 중 음수). 판이 안 섰으면 null. */
fun BumpSoccerDuelStore.matchSeconds(now: Double): Double? = startClock?.seconds(now)

/** 3-2-1 숫자(카운트다운 중만). */
fun BumpSoccerDuelStore.countdownDigit(now: Double): Int? {
    val t = matchSeconds(now) ?: return null
    if (t >= 0) return null
    return minOf(3, maxOf(1, ceil(-t).toInt()))
}

/** 가림막 까닭이 내 연결인가(채널이 끊겼다). */
val BumpSoccerDuelStore.curtainIsMine: Boolean get() = !framesJoined

/**
 * 가림막 숫자 N(초) — 상대(또는 내 연결이 끊긴 동안은 나)의 남은 자리 비움. 서버 `away_left_ms`(마지막 응답)와 세션 어림 중 작은 쪽.
 * 서버 값이 앞 답보다 줄었으면(지금 세어지는 중) 답 사이에도 받은 뒤 지난 만큼 줄인다. 0 이면 화면은 '판정 중…'.
 */
fun BumpSoccerDuelStore.curtainSeconds(now: Double): Int {
    val m = match ?: return 0
    val s = session ?: return 0
    val t = matchSeconds(now) ?: return 0
    val mine = curtainIsMine
    val seat = if (mine) s.side else 1 - s.side
    var left = m.awayBudgetSeconds - s.awaySeconds(seat, t)
    val server = if (mine) m.myAwayLeftMs else m.opponentAwayLeftMs
    if (server != null) {
        var serverLeft = server / 1_000.0
        val at = awayLeftUptime
        if ((if (mine) m.myAwayAccruing else m.opponentAwayAccruing) && at != null) serverLeft -= maxOf(0.0, now - at)
        left = minOf(left, serverLeft)
    }
    return maxOf(0, ceil(left).toInt())
}

// MARK: 판 루프

internal fun BumpSoccerDuelStore.ensureLoop() {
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
fun BumpSoccerDuelStore.tick() {
    val m = match ?: return
    if (m.isFinished) return
    val now = uptime()
    if (m.otherDevice) {
        if (isWindowVisible && !isWindowOccluded && now - lastPollUptime >= BumpSoccerDuelTiming.WATCH_POLL_SECONDS) pollStateFromLoop(now)
        return
    }
    if (leftMatchIDs.contains(m.id)) {
        // 〔판 20〕 떠난 판은 두지도 보고하지도 않는다. 화면을 다시 열었을 때만 결과를 묻는다.
        if (isWindowVisible && !isWindowOccluded && now - lastPollUptime >= BumpSoccerDuelTiming.FINAL_POLL_SECONDS) pollStateFromLoop(now)
        return
    }
    abandonStalledReportIfNeeded(now)
    if (session == null) {
        preStartStep(m, now)
        return
    }
    pump(now)
    reportStep(now)
}

/** 판이 서기 전 — 핑 · 준비 · 시작 시각 기다림. 참을성 시계는 상대 핑을 처음 받은 때 열린다(붙지 못한 동안은 흐르지 않는다). */
private fun BumpSoccerDuelStore.preStartStep(m: BumpSoccerDuelMatch, now: Double) {
    val p = pinger
    if (p != null && framesJoined) p.next(now)?.let { channel?.send(it) }
    if (!m.meReady) {
        // 준비 = 화면이 보일 때만(받은 사람이 화면을 열지 않고 수락만 한 판이 저 혼자 서지 않게 — 30초 뒤 no_show).
        val rtt = if (!readySent && isWindowVisible && !reportInFlight) pinger?.readyRTT(now) else null
        if (rtt != null) {
            readySent = true
            if (readyRTTMs != rtt) readyRTTMs = rtt
            sendReport(BumpSoccerDuelReportKind.ready, rtt = rtt)
            return
        }
    }
    sendSlowAnswerIfNeeded()
    if (now - lastPollUptime >= BumpSoccerDuelTiming.WAIT_POLL_SECONDS) pollStateFromLoop(now)
}

/** 세션 프레임 한 번(루프 · 화면이 부른다 — 몇 번을 불러도 시간만큼만 간다). */
fun BumpSoccerDuelStore.pump(now: Double) {
    val s = session ?: return
    val clock = startClock ?: return
    val seat = match?.seat ?: return
    val t = clock.seconds(now)
    val received = inbox
    inbox = mutableListOf()
    val out = s.frame(t, received, seat, latch)
    // 끝이 확정된 뒤에도 상대가 끝 걸음까지 받았다고 할 때까지 + 1초 더 보낸다(마지막 받은 끝이 상대에게 닿게 — 계약 §6-5).
    if (s.final != null && s.isPeerCaughtUp && caughtUpUptime == null) caughtUpUptime = now
    val stillSending = caughtUpUptime?.let { now - it < 1 } ?: true
    val outgoing = out.outgoing
    if (outgoing != null && frameTopicOpen != null && stillSending) {
        pushFrameTokenIfChanged()
        channel?.send(outgoing)
    }
    noteEffects(out.predicted, s.engine.game, seat)
    noteConfirmed(out.confirmed, seat)
    val confirmed = s.confirmedState.game
    val mine = seat.myGoals(confirmed)
    val theirs = seat.theirGoals(confirmed)
    if (mine != myGoals) myGoals = mine
    if (theirs != theirGoals) theirGoals = theirs
    val level = s.waitLevel(t)
    if (level != waitLevel) waitLevel = level
}

/** 확정 사건 → 골! · 연장! (점수판은 확정 상태에서 읽는다). */
private fun BumpSoccerDuelStore.noteConfirmed(confirmed: List<Pair<Long, Int>>, seat: BumpSoccerSeat) {
    for ((tick, events) in confirmed) {
        val mine = seat.scoredByMe(events)
        if (mine != null) goalFlash = BumpSoccerDuelGoalFlash(tick, if (mine) 0 else 1, events and BumpSoccerEvents.ownGoal != 0)
        if (events and BumpSoccerEvents.goldenStart != 0) goldenTick = tick
    }
}

/** 예측 사건 → 가벼운 연출(엔진 좌표 · 자리 번호 그대로 — 그릴 때 뒤집는다). */
private fun BumpSoccerDuelStore.noteEffects(events: Int, game: BumpSoccerGame, @Suppress("UNUSED_PARAMETER") seat: BumpSoccerSeat) {
    if (events == 0) return
    val t = game.tickNo
    val u = BumpSoccerConst.unit.toDouble()
    val ballX = game.ball.x / u
    val ballY = game.ball.y / u
    val heading = atan2(game.ball.vy.toDouble(), game.ball.vx.toDouble()) * 180 / kotlin.math.PI
    for (side in 0..1) {
        val kickBall = if (side == 0) BumpSoccerEvents.kickBallL else BumpSoccerEvents.kickBallR
        val touch = if (side == 0) BumpSoccerEvents.touchL else BumpSoccerEvents.touchR
        val knock = if (side == 0) BumpSoccerEvents.knockL else BumpSoccerEvents.knockR
        if (events and kickBall != 0) {
            effects += BumpSoccerEffect(BumpSoccerEffect.Kind.kick, side, ballX, ballY, heading, t)
        } else if (events and touch != 0 && effects.none { it.kind == BumpSoccerEffect.Kind.pong && it.side == side && t - it.tick < 12 }) {
            val body = game.body(side)
            val bx = body.x / u
            val by = body.y / u
            val dx = ballX - bx
            val dy = ballY - by
            val d = maxOf(sqrt(dx * dx + dy * dy), 0.001)
            val r = BumpSoccerConst.bodyR / u
            effects += BumpSoccerEffect(BumpSoccerEffect.Kind.pong, side, bx + dx / d * r, by + dy / d * r, heading, t)
        }
        if (events and knock != 0) {
            val hit = game.body(1 - side)
            effects += BumpSoccerEffect(BumpSoccerEffect.Kind.knock, 1 - side, hit.x / u, hit.y / u + BumpSoccerConst.bodyR / u, 90.0, t)
        }
    }
    if (effects.size > 12) repeat(effects.size - 12) { effects.removeAt(0) }
}

// MARK: 보고

private fun BumpSoccerDuelStore.reportStep(now: Double) {
    val m = match ?: return
    val s = session ?: return
    val since = now - lastBeatUptime
    val fin = s.final
    if (fin != null) {
        if (!finalSent || (!m.meFinalSent && !reportInFlight && since >= 1)) {
            // 끝 걸음 확정 → 곧바로(실패 · 멎음이면 1초 뒤 다시). 서버에 적히면 그만.
            if (!reportInFlight) BumpSoccerDuelReport.of(fin)?.let { sendReport(BumpSoccerDuelReportKind.final, finalReport = it) }
            return
        }
        // 결과 받기 — finished 가 될 때까지 1.5초마다(계약 §6-6).
        if (now - lastPollUptime >= BumpSoccerDuelTiming.FINAL_POLL_SECONDS) pollStateFromLoop(now)
        return
    }
    if (reportInFlight) return
    val desync = s.desyncTick != null && !desyncReported
    val t = matchSeconds(now)
    if (t == null || t < 0) {
        if (now - lastPollUptime >= BumpSoccerDuelTiming.WAIT_POLL_SECONDS * 2) pollStateFromLoop(now)
        return
    }
    if (desync && since >= m.reportFloorSeconds) {
        desyncReported = true
        sendReport(BumpSoccerDuelReportKind.beat)
    } else if (since >= m.heartbeatSeconds) {
        sendReport(BumpSoccerDuelReportKind.beat)
    }
}

/** 판 루프의 state 조회 — 앞 조회가 아직 나가 있으면(멎은 지 3초 전) 새로 내지 않는다. */
internal fun BumpSoccerDuelStore.pollStateFromLoop(now: Double) {
    lastPollUptime = now
    val sent = statePollSentUptime
    if (sent != null && now - sent < BumpSoccerDuelTiming.REPORT_STALL_SECONDS) return
    statePollTicket += 1
    val ticket = statePollTicket
    statePollSentUptime = now
    scope.launch {
        refreshState()
        if (ticket == statePollTicket) statePollSentUptime = null
    }
}

/** 나가 있는 보고가 3초 넘게 답이 없으면 놓는다(요청은 끊지 않는다 — 늦은 답은 표가 바뀌어 버려진다). */
internal fun BumpSoccerDuelStore.abandonStalledReportIfNeeded(now: Double) {
    val sent = reportSentUptime
    if (!reportInFlight || sent == null || now - sent < BumpSoccerDuelTiming.REPORT_STALL_SECONDS) return
    reportTicket += 1
    reportInFlight = false
    reportSentUptime = null
    when (reportInFlightKind) {
        BumpSoccerDuelReportKind.ready -> readySent = false
        BumpSoccerDuelReportKind.final -> finalSent = false
        BumpSoccerDuelReportKind.slowOK, BumpSoccerDuelReportKind.slowNo -> slowAnswerSent = false
        else -> Unit
    }
    reportInFlightKind = null
    reportFailures += 1
    if (reportFailures >= 2) connectionTrouble = true
    log("report stalled ${kotlin.math.round((now - sent) * 10) / 10}s — abandoned streak=$reportFailures")
}

/** 보고 한 건(한 번에 하나). */
internal fun BumpSoccerDuelStore.sendReport(kind: BumpSoccerDuelReportKind, rtt: Long? = null, finalReport: BumpSoccerDuelReport? = null) {
    val m = match ?: return
    if (reportInFlight || m.otherDevice || m.isFinished) return
    reportInFlight = true
    reportInFlightKind = kind
    val sentAt = uptime()
    reportSentUptime = sentAt
    if (kind == BumpSoccerDuelReportKind.beat || kind == BumpSoccerDuelReportKind.final) lastBeatUptime = sentAt
    if (kind == BumpSoccerDuelReportKind.final) finalSent = true
    reportTicket += 1
    val ticket = reportTicket
    val id = m.id
    val seq = maxOf(m.mySeq, lastSentSeq) + 1
    lastSentSeq = seq
    var beat: BumpSoccerDuelBeatFields? = null
    var close: BumpSoccerDuelRTClose? = null
    val s = session
    if ((kind == BumpSoccerDuelReportKind.beat || kind == BumpSoccerDuelReportKind.final) && s != null) {
        beat = s.beatFields()
        close = pendingRTClose
        if (kind == BumpSoccerDuelReportKind.beat) beatsSent += 1
    }
    val body = BumpSoccerDuelRequests.report(
        matchID = id, seq = seq, kind = kind, rttMs = if (kind == BumpSoccerDuelReportKind.ready) rtt else null,
        platform = if (kind == BumpSoccerDuelReportKind.ready) platformName else null, beat = beat, rtClose = close, finalBody = finalReport?.finalBody(),
    )
    scope.launch {
        val result = perform { service, token -> service.bumpSoccerReport(token, body) }
        if (ticket != reportTicket) return@launch
        reportInFlight = false
        reportSentUptime = null
        reportInFlightKind = null
        when (result) {
            null -> Unit
            is DuelCall.Failure -> {
                reportFailures += 1
                if (reportFailures >= 2) connectionTrouble = true
                when (kind) {
                    BumpSoccerDuelReportKind.ready -> readySent = false
                    BumpSoccerDuelReportKind.final -> finalSent = false
                    BumpSoccerDuelReportKind.slowOK, BumpSoccerDuelReportKind.slowNo -> slowAnswerSent = false
                    else -> Unit
                }
            }
            is DuelCall.Success -> {
                val response = result.value
                reportFailures = 0
                connectionTrouble = false
                if (close != null && pendingRTClose == close) pendingRTClose = null
                noteServerNow(response.state?.serverNowMs ?: response.serverNowMs)
                when (response.status) {
                    BumpSoccerDuelStatus.otherDevice -> {
                        notice = BumpSoccerDuelText.otherDevice
                        closeFrames()
                    }
                    BumpSoccerDuelStatus.unsupportedClient -> updateRequired = true
                    BumpSoccerDuelStatus.notFound -> if (match?.id == id) clearMatch()
                    BumpSoccerDuelStatus.invalid -> if (kind == BumpSoccerDuelReportKind.ready) readySent = false
                    else -> Unit
                }
                response.state?.let { applyState(it, sentAt) }
                noteRuby(response.state?.rubyBalance)
            }
        }
    }
}

/** 앱을 내리기 직전(백그라운드 · 끝내기) — 서버가 이 시각부터 자리 비움을 센다(계약 §4.5 `away`). 할 수 있을 때만. */
fun BumpSoccerDuelStore.reportAway() {
    val m = match ?: return
    if (m.isFinished || m.otherDevice || session == null || session?.final != null) return
    abandonStalledReportIfNeeded(uptime() + BumpSoccerDuelTiming.REPORT_STALL_SECONDS)
    sendReport(BumpSoccerDuelReportKind.away)
}

// MARK: 키 · 손 단추(화면 방향)

/** 누름을 받는 단계인가(카운트다운 · 판 — 끝 확정 전 · 이 기기 판). */
val BumpSoccerDuelStore.takesKeys: Boolean
    get() {
        val m = match ?: return false
        if (m.isFinished || m.otherDevice || session?.final != null) return false
        val sc = screen
        return sc == BumpSoccerDuelScreen.countdown || sc == BumpSoccerDuelScreen.playing
    }

/** 누르고 있기(화면 왼쪽 · 오른쪽). 같은 쪽 두 손가락(또는 두 키)은 [pointer] 로 따로 센다. */
fun BumpSoccerDuelStore.setHeld(left: Boolean, pointer: Int, down: Boolean) {
    if (down && !takesKeys) return
    val set = if (left) heldLeftKeys else heldRightKeys
    if (down) set.add(pointer) else set.remove(pointer)
    latch.heldLeft = heldLeftKeys.isNotEmpty()
    latch.heldRight = heldRightKeys.isNotEmpty()
}

fun BumpSoccerDuelStore.pressJump() {
    if (takesKeys) latch.pressJump()
}

fun BumpSoccerDuelStore.pressKick() {
    if (takesKeys) latch.pressKick()
}

/** 누르고 있던 이동만 놓는다(점프 · 차기 새 누름은 그대로 · 연습과 같은 규칙). */
fun BumpSoccerDuelStore.releaseHeldMoves() {
    if (heldLeftKeys.isEmpty() && heldRightKeys.isEmpty()) return
    heldLeftKeys = mutableSetOf()
    heldRightKeys = mutableSetOf()
    latch.heldLeft = false
    latch.heldRight = false
}

/** 모든 출구(화면 숨김 · 닫힘 · 앱 내림 · 판 끝)에서 — 눌림을 놓는다(멱등). */
fun BumpSoccerDuelStore.releaseKeys() {
    heldLeftKeys = mutableSetOf()
    heldRightKeys = mutableSetOf()
    latch.releaseAll()
}

// MARK: 입력 채널

internal fun BumpSoccerDuelStore.openFramesIfNeeded() {
    val m = match ?: return
    val topic = m.frameTopic ?: return
    if (m.isFinished || m.otherDevice || frameTopicOpen == topic || leftMatchIDs.contains(m.id)) return
    val host = host ?: return
    val sess = host.session ?: return
    val apiKey = host.service.anonKey ?: return
    val gaveUp = framesGaveUpToken
    if (gaveUp != null) {
        if (gaveUp == sess.accessToken) return
        clearFramesGiveUp()
    }
    if (channel == null) channel = makeChannel()
    val ch = channel ?: return
    frameTopicOpen = topic
    framesJoined = false
    frameAccessToken = sess.accessToken
    ch.onEvent = { event -> receiveChannelEvent(event) }
    ch.connect(host.service.projectURL, apiKey, sess.accessToken, topic)
}

internal fun BumpSoccerDuelStore.closeFrames() {
    channel?.disconnect()
    frameTopicOpen = null
    if (framesJoined) framesJoined = false
    frameAccessToken = null
    clearFramesGiveUp()
}

internal fun BumpSoccerDuelStore.clearFramesGiveUp() {
    framesGaveUpToken = null
    frameRetries = 0
}

internal fun BumpSoccerDuelStore.pushFrameTokenIfChanged() {
    if (!framesJoined || frameTopicOpen == null) return
    val token = host?.session?.accessToken ?: return
    val used = frameAccessToken ?: return
    if (token == used) return
    frameAccessToken = token
    channel?.pushAccessToken(token)
}

/** 세션 시계로 본 지금(세션이 없으면 0). */
private val BumpSoccerDuelStore.sessionNow: Double get() = startClock?.seconds(uptime()) ?: 0.0

fun BumpSoccerDuelStore.receiveChannelEvent(event: LockstepChannelEvent) {
    when (event) {
        is LockstepChannelEvent.Frame -> {
            val m = match ?: return
            if (m.isFinished || m.otherDevice) return
            val frame = event.frame
            if (LockstepPinger.isPing(frame)) {
                // 핑은 세션에 넣지 않는다(판이 선 뒤 늦게 온 핑도 버린다).
                if (session == null) pinger?.receive(frame, uptime())
                return
            }
            if (session != null) {
                inbox.add(frame)
            } else {
                pendingInbox.add(frame)
                if (pendingInbox.size > 256) repeat(pendingInbox.size - 256) { pendingInbox.removeAt(0) }
            }
        }
        is LockstepChannelEvent.Rejected -> Unit
        is LockstepChannelEvent.Transport -> when (val t = event.event) {
            RealtimeTransportEvent.Joined -> {
                framesJoined = true
                frameRetries = 0
                session?.setLink(true, sessionNow)
            }
            is RealtimeTransportEvent.JoinRejected -> if (t.rejection == RealtimeJoinRejection.Unauthorized) {
                noteClose(null, "join_unauthorized")
                val token = frameAccessToken
                channel?.disconnect()
                frameTopicOpen = null
                framesJoined = false
                session?.setLink(false, sessionNow)
                frameRetries = BumpSoccerDuelTiming.FRAME_RETRY_LIMIT
                framesGaveUpToken = token ?: host?.session?.accessToken ?: ""
            } else {
                noteClose(null, "join_rejected")
                retryFrames()
            }
            is RealtimeTransportEvent.Closed -> {
                noteClose(t.code, "closed")
                retryFrames()
            }
            RealtimeTransportEvent.HeartbeatTimedOut -> {
                noteClose(null, "heartbeat_timeout")
                retryFrames()
            }
            else -> Unit
        }
    }
}

private fun BumpSoccerDuelStore.noteClose(code: Long?, reason: String) {
    pendingRTClose = BumpSoccerDuelRTClose(code = code, atMs = estimatedServerNowMs.toLong(), reason = reason)
}

private fun BumpSoccerDuelStore.retryFrames() {
    val topic = frameTopicOpen
    channel?.disconnect()
    frameTopicOpen = null
    framesJoined = false
    session?.setLink(false, sessionNow)
    if (topic == null || match?.frameTopic != topic || match?.isFinished != false) return
    if (frameRetries >= BumpSoccerDuelTiming.FRAME_RETRY_LIMIT) {
        framesGaveUpToken = frameAccessToken ?: host?.session?.accessToken ?: ""
        return
    }
    frameRetries += 1
    val generation = resetGeneration
    val wait = frameRetryDelaySeconds
    scope.launch {
        delay(delayMillis(wait))
        if (resetGeneration != generation) return@launch
        openFramesIfNeeded()
    }
}
