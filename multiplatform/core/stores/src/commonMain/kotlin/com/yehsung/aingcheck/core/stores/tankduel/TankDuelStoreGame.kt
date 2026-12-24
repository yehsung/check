// 원본: Sources/CheckCore/TankDuelStoreGame.swift @ games/tank-duel-3dev-1218(축구 1:1 Kotlin 판 구동 틀 그대로 — 연출 · 입력만 탱크) — Android
//
// 아잉 탱크 1:1 판 구동(계약 §6 '앱이 할 일' · §7 입력 채널 · NET §2) — 핑 · 준비 · 느린 연결 · 세션 프레임 · 장 · 하트비트 · 최종 보고 · 결과 폴링 · 키.
//  · 준비 전: 입력 채널에 붙어 빈 장 핑([LockstepPinger])으로 왕복 10개 → 준비 보고(`p_rtt_ms` = p90, 화면이 보일 때만). 10개가 안 모이면
//    상대 핑을 처음 받고 8초 뒤 모인 만큼(하나도 없으면 8000)으로 낸다 — 상대가 늦게 들어온 시간은 세지 않는다. 망이 통째로 막혀 상대 핑을
//    한 번도 못 받으면 준비를 내지 않는다 → 느린 연결 카드 대신 서버가 30초 뒤 준비 안 함(no_show — 판돈 돌려줌)으로 닫는다(12-08).
//    시작 시각이 생길 때까지 1초마다 state(초인종이 오면 바로). 핑은 판이 설 때까지 계속 보낸다(상대도 내 메아리로 10개를 모은다).
//  · 판 중: 루프가 [TankDuelStore.loopStepSeconds] 마다 세션 프레임 한 번 · 나온 장을 소켓에. '맞힘!' · 점수판 · '연장!' 은 **확정 사건**에서만.
//  · 하트비트(`beat`) 3초 · 하한 250ms · desync 는 곧바로. 마지막 채널 닫힘은 다음 beat 에 한 번(`p_rt_close`).
//  · 끝 걸음이 확정되면 곧바로 `final` · 상대가 끝 걸음까지 받았다고 할 때까지 장을 계속 보낸다 · `finished` 가 될 때까지 1.5초마다 state.
//  · 나가 있는 보고가 3초 넘게 답이 없으면 놓고 새로 낸다. 다른 기기가 두는 판은 쓰기 0 — 화면이 보이면 2초마다 state 만.
package com.yehsung.aingcheck.core.stores.tankduel

import com.yehsung.aingcheck.core.net.tankDuelReport
import com.yehsung.aingcheck.core.net.realtime.RealtimeJoinRejection
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelReport
import com.yehsung.aingcheck.core.rules.lockstep.frame
import com.yehsung.aingcheck.core.rules.lockstep.myScore
import com.yehsung.aingcheck.core.rules.lockstep.scoredByMe
import com.yehsung.aingcheck.core.rules.lockstep.theirScore
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEffect
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEvents
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.stores.lockstep.LockstepChannelEvent
import com.yehsung.aingcheck.core.stores.lockstep.LockstepPinger
import com.yehsung.aingcheck.core.stores.tetris.DuelCall
import com.yehsung.aingcheck.core.stores.tetris.delayMillis
import com.yehsung.aingcheck.core.wire.games.TankDuelBeatFields
import com.yehsung.aingcheck.core.wire.games.TankDuelRTClose
import com.yehsung.aingcheck.core.wire.games.TankDuelReportKind
import com.yehsung.aingcheck.core.wire.games.TankDuelRequests
import com.yehsung.aingcheck.core.wire.games.TankDuelStatus
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.ceil

object TankDuelTiming {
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
val TankDuelStore.screen: TankDuelScreen get() = screen(uptime())

fun TankDuelStore.screen(now: Double): TankDuelScreen {
    val m = match ?: return TankDuelScreen.lobby
    if (m.isFinished) return TankDuelScreen.finished
    if (m.otherDevice) return TankDuelScreen.waiting
    val clock = startClock
    if (clock == null || session == null) {
        if (m.startAtServerMs == null && m.slowLink != null) return TankDuelScreen.slowLink
        return TankDuelScreen.waiting
    }
    return if (clock.seconds(now) < 0) TankDuelScreen.countdown else TankDuelScreen.playing
}

/** 판 시작부터 지난 초(카운트다운 중 음수). 판이 안 섰으면 null. */
fun TankDuelStore.matchSeconds(now: Double): Double? = startClock?.seconds(now)

/** 3-2-1 숫자(카운트다운 중만). */
fun TankDuelStore.countdownDigit(now: Double): Int? {
    val t = matchSeconds(now) ?: return null
    if (t >= 0) return null
    return minOf(3, maxOf(1, ceil(-t).toInt()))
}

/** 가림막 까닭이 내 연결인가(채널이 끊겼다). */
val TankDuelStore.curtainIsMine: Boolean get() = !framesJoined

/**
 * 가림막 숫자 N(초) — 상대(또는 내 연결이 끊긴 동안은 나)의 남은 자리 비움. 서버 `away_left_ms`(마지막 응답)와 세션 어림 중 작은 쪽.
 * 서버 값이 앞 답보다 줄었으면(지금 세어지는 중) 답 사이에도 받은 뒤 지난 만큼 줄인다. 0 이면 화면은 '판정 중…'.
 */
fun TankDuelStore.curtainSeconds(now: Double): Int {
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

internal fun TankDuelStore.ensureLoop() {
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
fun TankDuelStore.tick() {
    val m = match ?: return
    if (m.isFinished) return
    val now = uptime()
    if (m.otherDevice) {
        if (isWindowVisible && !isWindowOccluded && now - lastPollUptime >= TankDuelTiming.WATCH_POLL_SECONDS) pollStateFromLoop(now)
        return
    }
    if (leftMatchIDs.contains(m.id)) {
        // 〔판 20〕 떠난 판은 두지도 보고하지도 않는다. 화면을 다시 열었을 때만 결과를 묻는다.
        if (isWindowVisible && !isWindowOccluded && now - lastPollUptime >= TankDuelTiming.FINAL_POLL_SECONDS) pollStateFromLoop(now)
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
private fun TankDuelStore.preStartStep(m: TankDuelMatch, now: Double) {
    val p = pinger
    if (p != null && framesJoined) p.next(now)?.let { channel?.send(it) }
    if (!m.meReady) {
        // 준비 = 화면이 보일 때만(받은 사람이 화면을 열지 않고 수락만 한 판이 저 혼자 서지 않게 — 30초 뒤 no_show).
        val rtt = if (!readySent && isWindowVisible && !reportInFlight) pinger?.readyRTT(now) else null
        if (rtt != null) {
            readySent = true
            if (readyRTTMs != rtt) readyRTTMs = rtt
            sendReport(TankDuelReportKind.ready, rtt = rtt)
            return
        }
    }
    sendSlowAnswerIfNeeded()
    if (now - lastPollUptime >= TankDuelTiming.WAIT_POLL_SECONDS) pollStateFromLoop(now)
}

/** 세션 프레임 한 번(루프 · 화면이 부른다 — 몇 번을 불러도 시간만큼만 간다). */
fun TankDuelStore.pump(now: Double) {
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
    if (out.advanced > 0) noteEffects(s.engine.engine)
    noteConfirmed(out.confirmed, seat)
    val confirmed = s.confirmedState.engine
    val mine = seat.myScore(confirmed)
    val theirs = seat.theirScore(confirmed)
    if (mine != myScore) myScore = mine
    if (theirs != theirScore) theirScore = theirs
    val level = s.waitLevel(t)
    if (level != waitLevel) waitLevel = level
}

/** 확정 사건 → 맞힘! · 연장! (점수판은 확정 상태에서 읽는다). */
private fun TankDuelStore.noteConfirmed(confirmed: List<Pair<Long, Int>>, seat: TankDuelSeat) {
    for ((tick, events) in confirmed) {
        val mine = seat.scoredByMe(events)
        if (mine != null) pointFlash = TankDuelPointFlash(tick, if (mine) 0 else 1, false)
        if (events and TankDuelEvents.overtime != 0) goldenTick = tick
    }
}

/** 예측 걸음의 연출(엔진 `fx` — 마지막 걸음 것만. 되감기로 다시 돈 걸음의 연출은 겹쳐 쌓지 않는다). */
private fun TankDuelStore.noteEffects(engine: TankDuelEngine) {
    if (engine.fx.isEmpty()) return
    val t = engine.tickNo.toLong()
    if (effects.any { it.tick == t }) return
    effects += engine.fx.map { TankDuelEffect(it, t) }
    if (effects.size > 16) repeat(effects.size - 16) { effects.removeAt(0) }
}

// MARK: 보고

private fun TankDuelStore.reportStep(now: Double) {
    val m = match ?: return
    val s = session ?: return
    val since = now - lastBeatUptime
    val fin = s.final
    if (fin != null) {
        if (!finalSent || (!m.meFinalSent && !reportInFlight && since >= 1)) {
            // 끝 걸음 확정 → 곧바로(실패 · 멎음이면 1초 뒤 다시). 서버에 적히면 그만.
            if (!reportInFlight) TankDuelReport.of(fin)?.let { sendReport(TankDuelReportKind.final, finalReport = it) }
            return
        }
        // 결과 받기 — finished 가 될 때까지 1.5초마다(계약 §6-6).
        if (now - lastPollUptime >= TankDuelTiming.FINAL_POLL_SECONDS) pollStateFromLoop(now)
        return
    }
    if (reportInFlight) return
    val desync = s.desyncTick != null && !desyncReported
    val t = matchSeconds(now)
    if (t == null || t < 0) {
        if (now - lastPollUptime >= TankDuelTiming.WAIT_POLL_SECONDS * 2) pollStateFromLoop(now)
        return
    }
    if (desync && since >= m.reportFloorSeconds) {
        desyncReported = true
        sendReport(TankDuelReportKind.beat)
    } else if (since >= m.heartbeatSeconds) {
        sendReport(TankDuelReportKind.beat)
    }
}

/** 판 루프의 state 조회 — 앞 조회가 아직 나가 있으면(멎은 지 3초 전) 새로 내지 않는다. */
internal fun TankDuelStore.pollStateFromLoop(now: Double) {
    lastPollUptime = now
    val sent = statePollSentUptime
    if (sent != null && now - sent < TankDuelTiming.REPORT_STALL_SECONDS) return
    statePollTicket += 1
    val ticket = statePollTicket
    statePollSentUptime = now
    scope.launch {
        refreshState()
        if (ticket == statePollTicket) statePollSentUptime = null
    }
}

/** 나가 있는 보고가 3초 넘게 답이 없으면 놓는다(요청은 끊지 않는다 — 늦은 답은 표가 바뀌어 버려진다). */
internal fun TankDuelStore.abandonStalledReportIfNeeded(now: Double) {
    val sent = reportSentUptime
    if (!reportInFlight || sent == null || now - sent < TankDuelTiming.REPORT_STALL_SECONDS) return
    reportTicket += 1
    reportInFlight = false
    reportSentUptime = null
    when (reportInFlightKind) {
        TankDuelReportKind.ready -> readySent = false
        TankDuelReportKind.final -> finalSent = false
        TankDuelReportKind.slowOK, TankDuelReportKind.slowNo -> slowAnswerSent = false
        else -> Unit
    }
    reportInFlightKind = null
    reportFailures += 1
    if (reportFailures >= 2) connectionTrouble = true
    log("report stalled ${kotlin.math.round((now - sent) * 10) / 10}s — abandoned streak=$reportFailures")
}

/** 보고 한 건(한 번에 하나). */
internal fun TankDuelStore.sendReport(kind: TankDuelReportKind, rtt: Long? = null, finalReport: TankDuelReport? = null) {
    val m = match ?: return
    if (reportInFlight || m.otherDevice || m.isFinished) return
    reportInFlight = true
    reportInFlightKind = kind
    val sentAt = uptime()
    reportSentUptime = sentAt
    if (kind == TankDuelReportKind.beat || kind == TankDuelReportKind.final) lastBeatUptime = sentAt
    if (kind == TankDuelReportKind.final) finalSent = true
    reportTicket += 1
    val ticket = reportTicket
    val id = m.id
    val seq = maxOf(m.mySeq, lastSentSeq) + 1
    lastSentSeq = seq
    var beat: TankDuelBeatFields? = null
    var close: TankDuelRTClose? = null
    val s = session
    if ((kind == TankDuelReportKind.beat || kind == TankDuelReportKind.final) && s != null) {
        beat = s.beatFields()
        close = pendingRTClose
        if (kind == TankDuelReportKind.beat) beatsSent += 1
    }
    val body = TankDuelRequests.report(
        matchID = id, seq = seq, kind = kind, rttMs = if (kind == TankDuelReportKind.ready) rtt else null,
        platform = if (kind == TankDuelReportKind.ready) platformName else null, beat = beat, rtClose = close, finalBody = finalReport?.finalBody(),
    )
    scope.launch {
        val result = perform { service, token -> service.tankDuelReport(token, body) }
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
                    TankDuelReportKind.ready -> readySent = false
                    TankDuelReportKind.final -> finalSent = false
                    TankDuelReportKind.slowOK, TankDuelReportKind.slowNo -> slowAnswerSent = false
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
                    TankDuelStatus.otherDevice -> {
                        notice = TankDuelText.otherDevice
                        closeFrames()
                    }
                    TankDuelStatus.unsupportedClient -> updateRequired = true
                    TankDuelStatus.notFound -> if (match?.id == id) clearMatch()
                    TankDuelStatus.invalid -> if (kind == TankDuelReportKind.ready) readySent = false
                    else -> Unit
                }
                response.state?.let { applyState(it, sentAt) }
                noteRuby(response.state?.rubyBalance)
            }
        }
    }
}

/** 앱을 내리기 직전(백그라운드 · 끝내기) — 서버가 이 시각부터 자리 비움을 센다(계약 §4.5 `away`). 할 수 있을 때만. */
fun TankDuelStore.reportAway() {
    val m = match ?: return
    if (m.isFinished || m.otherDevice || session == null || session?.final != null) return
    abandonStalledReportIfNeeded(uptime() + TankDuelTiming.REPORT_STALL_SECONDS)
    sendReport(TankDuelReportKind.away)
}

// MARK: 키 · 손 단추(화면 방향)

/** 누름을 받는 단계인가(카운트다운 · 판 — 끝 확정 전 · 이 기기 판). */
val TankDuelStore.takesKeys: Boolean
    get() {
        val m = match ?: return false
        if (m.isFinished || m.otherDevice || session?.final != null) return false
        val sc = screen
        return sc == TankDuelScreen.countdown || sc == TankDuelScreen.playing
    }

/** 이동(화면 방향 비트 — `TankInput.up/down/left/right`). 같은 방향 두 손가락은 화면이 비트로 합쳐 보낸다. */
fun TankDuelStore.setMove(bit: Int, down: Boolean) {
    if (down && !takesKeys) return
    latch.key(bit, down)
}

/** 안전망 — 실제로 눌린 이동 비트와 맞춘다(떼기를 놓친 손가락 · 맥 `TankMoveLatch.sync`). */
fun TankDuelStore.syncMoves(physicallyDown: Int) = latch.syncKeys(physicallyDown)

/** 막대 겨눔(화면 방향 번호 0…255 · null = 그대로). */
fun TankDuelStore.aim(screenDirection: Int?) = latch.aim(screenDirection)

fun TankDuelStore.pressFire() {
    if (takesKeys) latch.pressFire()
}

fun TankDuelStore.pressMine() {
    if (takesKeys) latch.pressMine()
}

/** 누르고 있던 이동만 놓는다(발사 · 지뢰 새 누름은 그대로). */
fun TankDuelStore.releaseHeldMoves() = latch.syncKeys(0)

/** 모든 출구(화면 숨김 · 닫힘 · 앱 내림 · 판 끝)에서 — 눌림을 놓는다(멱등). */
fun TankDuelStore.releaseKeys() = latch.releaseAll()

// MARK: 입력 채널

internal fun TankDuelStore.openFramesIfNeeded() {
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

internal fun TankDuelStore.closeFrames() {
    channel?.disconnect()
    frameTopicOpen = null
    if (framesJoined) framesJoined = false
    frameAccessToken = null
    clearFramesGiveUp()
}

internal fun TankDuelStore.clearFramesGiveUp() {
    framesGaveUpToken = null
    frameRetries = 0
}

internal fun TankDuelStore.pushFrameTokenIfChanged() {
    if (!framesJoined || frameTopicOpen == null) return
    val token = host?.session?.accessToken ?: return
    val used = frameAccessToken ?: return
    if (token == used) return
    frameAccessToken = token
    channel?.pushAccessToken(token)
}

/** 세션 시계로 본 지금(세션이 없으면 0). */
private val TankDuelStore.sessionNow: Double get() = startClock?.seconds(uptime()) ?: 0.0

fun TankDuelStore.receiveChannelEvent(event: LockstepChannelEvent) {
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
                frameRetries = TankDuelTiming.FRAME_RETRY_LIMIT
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

private fun TankDuelStore.noteClose(code: Long?, reason: String) {
    pendingRTClose = TankDuelRTClose(code = code, atMs = estimatedServerNowMs.toLong(), reason = reason)
}

private fun TankDuelStore.retryFrames() {
    val topic = frameTopicOpen
    channel?.disconnect()
    frameTopicOpen = null
    framesJoined = false
    session?.setLink(false, sessionNow)
    if (topic == null || match?.frameTopic != topic || match?.isFinished != false) return
    if (frameRetries >= TankDuelTiming.FRAME_RETRY_LIMIT) {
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
