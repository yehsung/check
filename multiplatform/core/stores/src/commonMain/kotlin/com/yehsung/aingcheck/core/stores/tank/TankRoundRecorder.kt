// 원본: Sources/CheckMobileKit/Games/GamesMiniGameHub.swift `beginRound` · `performStartRound` · `recordScore` · `performSubmit` · `keepRoundTokenFresh`
//   (아이폰 탱크는 허브의 한 갈래 `MiniGameKind.tank` — 토큰 재사용 2분 · 판 도중 갈아 끼우기 20분) @ ios-tank-1206 177be5b6
//   · 안드로이드 허브 [GamesMiniGameHub](같은 받기 함수 · 같은 status 표 · 같은 30분 TTL · 같은 백오프) · 판 14 GGL(CONTRACT-GGL §4-2 · §4-3 · §5)
//
// 아잉 탱크 판의 **서버 점수 올리기**. 안드로이드 탱크는 공용 미니게임 허브(MiniGameKind 다섯) 밖의 화면이라 — 순위 칸 [TankBoardModel] 과 같은 까닭으로 —
// 허브의 토큰 · 제출 길을 game 'tank' 로 따로 든다. 받기 함수(startMiniGameRound · submitMiniGameScore) · status 표 · TTL · 백오프 · 공개 여부는 허브 것을 그대로 쓴다.
//   · 판 시작 → minigame_start_round('tank') → 토큰. 판 끝(목숨 다 씀 · 다 깸 · 그만두기 · 뒤로) → minigame_submit_score('tank', 점수, 토큰)
//     → [recordedRevision] 이 올라 화면이 순위를 다시 받는다 · 일일 미션 재조회(허브 `refreshAchievementsAfterGameResult`).
//   · 서버에 'tank' 가 아직 없는 창(운영 미반영 — start_round 가 "invalid" 를 주거나 함수가 없다): 토큰이 없으니 판 끝에 아무것도 안 한다. **알림 · 오류 띠 없음**.
//   · 〔판 14 · GGL v2〕 탱크는 혼자 판이라 그룹이 막지 않는다(막는 것은 같은 그룹 사람끼리 함께 하는 판뿐 — 대표 #d_HrSigZXx2cNw).
//   · 한 토큰에 한 점수. 올리지 못한 점수(인편)는 하나 — 살아 있는 동안 새 토큰을 받지 않는다(받는 순간 인편의 토큰이 죽는다 — 허브 불변식).
//   · 〔12-08〕 토큰을 실은 인편은 **기기에 남긴다**(허브 인편과 같은 저장소 KeyValueStore · 계정별 키 · 같은 30분 TTL) — 앱을 꺼도 다음 실행
//     (앞으로 올 때 · 탱크 화면 열기 · 판 시작)이 같은 토큰으로 올린다. 로그아웃은 메모리만 비운다(같은 계정이 30분 안에 돌아오면 올린다 — 허브와 같다) ·
//     계정 삭제는 키까지 지운다([GamesMiniGameHub.forgetPendingSubmits]). 허브 키와 따로 둔다 — 허브는 모르는 게임 행을 읽을 때 버리고 다시 쓴다.
//     토큰을 기다리는 인편(왕복 한 번 사이)은 남기지 않는다.
//   · 서버가 같이 주는 진단 칸(필요 초 · 지난 초)으로 재시도 시각을 계산하지 않는다(허브 INV-GamesMiniGameHub-1b3e0aef — 그 칸을 읽지도 않는다).
package com.yehsung.aingcheck.core.stores.tank

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.startMiniGameRound
import com.yehsung.aingcheck.core.net.submitMiniGameScore
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.MiniGameStartRoundResponse
import com.yehsung.aingcheck.core.wire.models.MiniGameSubmitScoreResponse
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlin.coroutines.cancellation.CancellationException

/**
 * 탱크 점수 올리기. 받기 · 시계 · 공개 · 막힘은 전부 주입이다(시험은 가짜를 넣는다 — 앱 배선은 [of]).
 * [scope] 는 허브와 같은 곳(앱은 메인 디스패처) — 상태는 그 한 줄기에서만 바뀐다.
 */
class TankRoundRecorder(
    private val scope: CoroutineScope,
    private val now: () -> SwiftDate,
    private val sessionGeneration: () -> Int,
    private val isSignedIn: () -> Boolean,
    private val isPublic: () -> Boolean,
    private val refreshPublic: suspend () -> Unit,
    private val startRound: suspend () -> MiniGameStartRoundResponse,
    private val submitScore: suspend (score: Long, token: String) -> MiniGameSubmitScoreResponse,
    private val afterRecorded: () -> Unit = {},
    private val log: (String) -> Unit = {},
    /** 인편을 남기는 저장소(허브와 같은 것). null 이면 남기지 않는다. */
    private val store: KeyValueStore? = null,
    /** 지금 계정(소문자 userID — 허브 `myUserID`). 인편 키의 주인이다. */
    private val owner: () -> String? = { null },
) {
    /** 서버에 올라간 판 수(이 실행). 오를 때마다 화면이 순위(오늘 · 보고 있으면 역대)를 다시 받는다. */
    var recordedRevision: Long by mutableLongStateOf(0L)
        private set

    /** 〔판 15 · 게임 끄고 켜기〕 서버가 판 시작을 `game_off` 로 거절했을 때의 안내 한 줄(화면이 띄우고 [clearSwitchedOffNotice]). */
    var switchedOffNotice: String? by androidx.compose.runtime.mutableStateOf(null)
        private set

    /** 〔판 15〕 `game_off` 를 받았을 때(조립이 스위치 곧바로 다시 읽기를 꽂는다 · 기본 없음). */
    var onSwitchedOff: (() -> Unit)? = null

    fun clearSwitchedOffNotice() { switchedOffNotice = null }

    private class Pending(val score: Long, var token: String?, var issuedAt: SwiftDate?, val recordedAt: SwiftDate, val generation: Int) {
        var attempts = 0
        var recoveredFromDeadTokenOnce = false

        /** 허브 `GamesPendingSubmit.deadline` 과 같다 — 기록 시각과 토큰 시각 중 이른 것 + 30분. */
        fun deadline(): SwiftDate = minOf(recordedAt, issuedAt ?: recordedAt).addingTimeInterval(GamesMiniGameHub.pendingSubmitTtlSeconds)
    }

    private var token: String? = null
    private var tokenAt: SwiftDate? = null
    private var tokenGeneration = 0
    private var requestSerial = 0
    private var requesting = false

    /** 이번 판에서 서버가 토큰을 주지 않았다(없는 게임 · 막힘 · 모르는 status) — 판 도중 다시 묻지 않는다. 다음 판 시작이 푼다. */
    private var refusedThisRound = false
    private var pending: Pending? = null

    /** 메모리의 인편이 누구 키에서 왔나(허브 `pendingOwner`). 지금 계정과 다르면 그 계정의 키에서 다시 읽는다. */
    private var pendingOwner: String? = null

    /** 기기에서 꺼낸 인편이 공개 여부 확인을 기다린다(처음 밀기 전에 한 번 묻는다). */
    private var restoredAwaitsPublicCheck = false
    private var submitting = false
    private var retryJob: Job? = null

    /** 시험용 — 쓸 토큰을 들고 있나 · 올리지 못한 점수가 있나. */
    val holdsToken: Boolean get() = token != null
    val hasPending: Boolean get() = pending != null

    // MARK: 방아쇠

    /** 판이 시작됐다(TankPlayModel.start). 남은 인편을 먼저 밀고, 인편이 없을 때만 이 판의 토큰을 받는다(쓸 만한 토큰이 있으면 그대로). */
    fun roundStarted() {
        refusedThisRound = false
        scope.launch {
            loadPendingIfNeeded()
            pushPending()
            if (pending != null) return@launch
            if (!isSignedIn()) return@launch
            if (usableToken()) return@launch
            if (requesting) return@launch
            // 공개를 끈 사람에게는 토큰을 받아 두지 않는다(허브 refreshPublic — 재시작 직후의 옛 값을 믿지 않는다).
            refreshPublic()
            if (!isPublic() || !isSignedIn()) {
                dropToken()
                return@launch
            }
            requestToken()
        }
    }

    /** 판이 끝났다(TankPlayModel 의 결과 알림 — 판마다 한 번). 토큰이 있으면 올리고, 오는 중이면 그 토큰을 기다린다. 없으면 조용히 지나간다. */
    fun roundFinished(score: Int) {
        if (score < 0 || score > TankConst.maxScore) return
        if (!isSignedIn() || !isPublic()) {
            dropToken()
            return
        }
        loadPendingIfNeeded()
        val gen = sessionGeneration()
        val held = token
        val heldAt = tokenAt
        if (held != null && heldAt != null && tokenGeneration == gen) {
            // 한 토큰에 한 점수 — 여기서 비워 두면 같은 토큰이 두 번 나가지 않는다. 인편이 그 토큰의 유일한 주인이 된다.
            dropToken()
            val entry = Pending(score.toLong(), held, heldAt, now(), gen)
            if (now() >= entry.deadline()) {
                // 오래 얼려 둔 판 — 토큰이 이미 서버 TTL 을 넘겼다. 새 토큰으로 되살리지 않는다(그 점수가 다른 날 순위에 올라갈 수 있다 — 허브와 같은 근거).
                log("tank token expired before submit")
                return
            }
            pending = entry
            persistPending()
            scope.launch { submit(entry) }
            return
        }
        if (requesting && pending == null) {
            // 토큰이 오는 중 — 그 토큰을 이 판이 받는다(허브의 '토큰을 기다리는 인편').
            pending = Pending(score.toLong(), null, null, now(), gen)
            return
        }
        // 토큰이 없다(서버에 'tank' 가 없는 창 · 막힘 · 연결 끊김) — 조용히 지나간다.
    }

    /** 화면 열기 · 앱 복귀(앞으로 올 때 · 로그인) — 남은 인편을 민다(없으면 비용 없음). 지난 실행이 남긴 인편도 여기서 읽힌다. */
    fun flush() {
        loadPendingIfNeeded()
        if (pending == null) return
        scope.launch { pushPending() }
    }

    /**
     * 판 도중 토큰 갈아 끼우기(허브 `keepRoundTokenFresh` · 탱크 20분 — 서버 TTL 30분보다 긴 판이 점수를 잃지 않게). 화면이 판이 도는 동안(정지 포함) 30초마다 부른다.
     * 인편이 살아 있으면 그것부터 민다 · 이번 판에서 거절당했으면 다시 묻지 않는다 · 들고 있는 토큰이 아예 없으면(판 시작 왕복이 끊겼다) 받는다.
     */
    suspend fun keepFresh() {
        if (!isSignedIn() || !isPublic()) return
        loadPendingIfNeeded()
        if (pending != null) {
            pushPending()
            return
        }
        if (requesting || refusedThisRound) return
        val at = tokenAt
        if (token != null && at != null && tokenGeneration == sessionGeneration() && now().timeIntervalSince(at) < MID_RUN_REFRESH_SECONDS) return
        log("tank round token refreshed mid-run")
        requestToken()
    }

    /**
     * 로그아웃 사슬 — 앞 계정의 토큰 · 인편을 버린다(남의 계정으로 나가지 않는다). 늦게 오는 응답은 세대로 버린다.
     * 인편은 **메모리만** 비운다 — 기기의 것은 그 계정의 키에 남아 같은 계정이 30분 안에 돌아오면 올린다(허브 reset 과 같다).
     */
    fun reset() {
        requestSerial += 1
        requesting = false
        refusedThisRound = false
        dropToken()
        pending = null
        pendingOwner = null
        restoredAwaitsPublicCheck = false
        retryJob?.cancel()
        retryJob = null
    }

    // MARK: 토큰

    private fun usableToken(): Boolean {
        val at = tokenAt ?: return false
        return token != null && tokenGeneration == sessionGeneration() && now().timeIntervalSince(at) < REUSE_SECONDS
    }

    private fun dropToken() {
        token = null
        tokenAt = null
    }

    private suspend fun requestToken() {
        // 들고 있던 것은 버린다 — 서버가 (사람, 게임)당 안 쓴 토큰을 한 행만 두고 새 요청에 갈아 끼운다.
        dropToken()
        requestSerial += 1
        val serial = requestSerial
        val gen = sessionGeneration()
        requesting = true
        var adopted: Pending? = null
        try {
            val response = startRound()
            if (serial != requestSerial || gen != sessionGeneration()) return
            val t = response.token
            if (response.status == com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.status) {
                // 〔판 15 · 게임 끄고 켜기〕 꺼진 게임 — 조용히 버리지 않고 안내 한 줄 + 스위치 곧바로 다시 읽기(조립이 [onSwitchedOff] 를 꽂는다).
                log("tank round token refused status=game_off")
                refusedThisRound = true
                if (pending?.token == null) pending = null
                switchedOffNotice = com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off
                onSwitchedOff?.invoke()
                return
            }
            if (response.status != RPCStatus.ok || t == null) {
                log("tank round token refused status=${response.status}")
                refusedThisRound = true
                // 토큰을 기다리던 판 점수는 올릴 길이 없다 — 조용히 버린다.
                if (pending?.token == null) pending = null
                return
            }
            val waiting = pending
            if (waiting != null && waiting.token == null) {
                // 토큰을 기다리던 판 점수가 이 토큰을 받는다(살아 있는 판보다 앞 — 허브 adoptTokenIntoWaitingPending). 서버가 too_fast 를 주면 백오프가 통과시킨다.
                waiting.token = t
                waiting.issuedAt = now()
                persistPending()
                adopted = waiting
            } else {
                token = t
                tokenAt = now()
                tokenGeneration = gen
            }
        } catch (e: Exception) {
            if (e is CancellationException && !AuthErrorRules.isTransport(e)) throw e
            if (serial != requestSerial) return
            // 함수가 없는 서버 · 연결 끊김 — 토큰 없이 둔다(띠 없음). 판 도중이면 감시가 다시 묻는다. 토큰을 기다리던 판 점수는 버린다.
            log("tank round token request failed")
            if (pending?.token == null) pending = null
        } finally {
            if (serial == requestSerial) requesting = false
        }
        adopted?.let { submit(it) }
    }

    // MARK: 제출

    private suspend fun pushPending() {
        val entry = pending ?: return
        if (dropIfStale(entry)) return
        if (entry.token == null || submitting) return
        // 지난 실행이 남긴 인편은 공개 여부를 새로 물은 뒤에 민다(재시작 직후의 옛 값을 믿지 않는다 — 허브 pendingAwaitsPublicCheck).
        if (restoredAwaitsPublicCheck) {
            restoredAwaitsPublicCheck = false
            refreshPublic()
            if (pending !== entry) return
        }
        // 공개를 껐거나 로그인이 없으면 남겨 둔다(허브와 같다 — 켜면 다음 방아쇠가 민다 · TTL 이 끝을 낸다).
        if (!isSignedIn() || !isPublic()) return
        retryJob?.cancel()
        retryJob = null
        submit(entry)
    }

    private suspend fun submit(entry: Pending) {
        val t = entry.token ?: return
        if (submitting || pending !== entry) return
        // 계정이 바뀌었으면 보내지 않는다 · TTL 을 넘긴 인편은 토큰이 죽었다.
        if (dropIfStale(entry)) return
        submitting = true
        var recoverToken = false
        try {
            val response = submitScore(entry.score, t)
            if (pending !== entry || entry.generation != sessionGeneration()) return
            val status = response.status
            when {
                // `token_used` 는 성공이다 — 응답만 유실된 첫 제출의 재시도다(허브 INV-GamesMiniGameHub-14bb03d9).
                status == RPCStatus.ok || status == "token_used" -> {
                    pending = null
                    persistPending()
                    recordedRevision += 1
                    afterRecorded()
                }
                status in GamesMiniGameHub.retryableSubmitStatuses -> {
                    log("tank submit too early — will retry")
                    scheduleRetry(entry)
                }
                // `no_token` 은 한 번은 되살린다 — 그 판은 진짜로 있었고 죽은 것은 토큰뿐이다(허브와 같다).
                status == "no_token" && !entry.recoveredFromDeadTokenOnce -> {
                    entry.recoveredFromDeadTokenOnce = true
                    entry.token = null
                    entry.issuedAt = null
                    persistPending()
                    recoverToken = true
                }
                status in GamesMiniGameHub.terminalSubmitStatuses -> {
                    log("tank submit refused status=$status")
                    pending = null
                    persistPending()
                }
                // 모르는 status(신버전 서버) — 두드리지 않고 남겨 둔다. 다음 방아쇠(화면 열기 · 판 시작)가 다시 보낸다. TTL 이 끝을 낸다.
                else -> log("tank submit refused (unknown status) status=$status")
            }
        } catch (e: Exception) {
            if (e is CancellationException && !AuthErrorRules.isTransport(e)) throw e
            if (pending !== entry) return
            if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
            // 네트워크 실패는 인편을 남긴다 — 백오프 뒤, 그리고 다음 방아쇠에 같은 토큰으로 한 번 더.
            log("tank submit failed (network)")
            scheduleRetry(entry)
        } finally {
            submitting = false
        }
        if (recoverToken && pending === entry) requestToken()
    }

    /**
     * 세대가 바뀐 인편(로그아웃 · 치명 만료)은 메모리만 놓는다 — 기기의 것은 그 계정의 키에 남아 다음 읽기가 다시 꺼낸다.
     * TTL 을 넘긴 인편은 토큰이 죽었다 — 키까지 지운다.
     */
    private fun dropIfStale(entry: Pending): Boolean {
        if (entry.generation != sessionGeneration()) {
            pending = null
            pendingOwner = null
            return true
        }
        if (now() >= entry.deadline()) {
            log("tank pending expired")
            pending = null
            persistPending()
            return true
        }
        return false
    }

    // MARK: 기기에 남기기(허브 loadPendingIfNeeded · persistPendingSubmits 와 같은 꼴 — 한 칸)

    /** 메모리의 인편이 지금 계정 것이 아니면(처음 · 계정 전환 · 재로그인) 그 계정의 키에서 읽는다. TTL 을 넘긴 것은 여기서 버린다. 깨진 저장값은 없는 것으로 친다. */
    private fun loadPendingIfNeeded() {
        val kv = store ?: return
        val me = owner()
        if (pendingOwner == me) return
        pendingOwner = me
        restoredAwaitsPublicCheck = false
        // 앞 계정의 메모리 인편은 그 계정의 키에 이미 있다 — 여기서는 놓기만 한다(늦게 오는 답은 `pending !== entry` 로 버려진다).
        pending = null
        retryJob?.cancel()
        retryJob = null
        if (me == null) return
        val key = pendingKey(me)
        val row = kv.getString(key)?.let { runCatching { pendingJson.decodeFromString(PendingRow.serializer(), it) }.getOrNull() } ?: return
        val entry = Pending(row.score, row.token, SwiftDate(row.tokenIssuedAt), SwiftDate(row.recordedAt), sessionGeneration())
        entry.attempts = row.attempts
        entry.recoveredFromDeadTokenOnce = row.recoveredFromDeadTokenOnce
        if (now() >= entry.deadline() || row.score < 0 || row.score > TankConst.maxScore) {
            log("tank pending expired")
            kv.remove(key)
            return
        }
        pending = entry
        restoredAwaitsPublicCheck = true
        log("tank pending restored")
    }

    /** 기기의 것을 메모리와 맞춘다. 토큰을 실은 인편만 적고, 없으면(올라감 · 거절 · 만료 · 토큰 기다림) 키를 지운다. 주인이 없으면 쓰지 않는다. */
    private fun persistPending() {
        val kv = store ?: return
        val me = pendingOwner ?: return
        val entry = pending
        val t = entry?.token
        val at = entry?.issuedAt
        if (entry == null || t == null || at == null) {
            kv.remove(pendingKey(me))
            return
        }
        val row = PendingRow(entry.score, t, at.timeIntervalSince1970, entry.recordedAt.timeIntervalSince1970, entry.attempts, entry.recoveredFromDeadTokenOnce)
        kv.putString(pendingKey(me), pendingJson.encodeToString(PendingRow.serializer(), row))
    }

    private fun scheduleRetry(entry: Pending) {
        val delays = GamesMiniGameHub.pendingRetryDelaysSeconds
        val wait = delays[minOf(entry.attempts, delays.size - 1)]
        entry.attempts += 1
        persistPending()
        retryJob?.cancel()
        retryJob = scope.launch {
            delay((wait * 1000).toLong())
            retryJob = null
            pushPending()
        }
    }

    /** 인편의 기기 꼴(시각은 1970 기준 초 · 허브 `GamesPendingSubmitRow` 의 한 칸). 기다림 표식은 싣지 않는다 — 재시작은 그 자체가 방아쇠다. */
    @Serializable
    private data class PendingRow(
        val score: Long,
        val token: String,
        val tokenIssuedAt: Double,
        val recordedAt: Double,
        val attempts: Int = 0,
        val recoveredFromDeadTokenOnce: Boolean = false,
    )

    companion object {
        /** 인편의 기기 키 — **계정별**(남의 점수를 내 이름으로 올리지 않는다). 허브 키(`aing.minigame.pending.`)와 따로다. */
        fun pendingKey(userID: String): String = GamesMiniGameHub.tankPendingKey(userID)

        private val pendingJson = Json { ignoreUnknownKeys = true }

        /** 판 시작 때 들고 있던 토큰을 다시 쓰는 나이(아이폰 `MiniGameKind.tank.roundTokenReuseSeconds` 2분). */
        const val REUSE_SECONDS: Double = 2.0 * 60

        /** 판 도중 갈아 끼우는 나이(아이폰 `MiniGameKind.tank.roundTokenMidRunRefreshSeconds` 20분 — 서버 TTL 30분 안). */
        const val MID_RUN_REFRESH_SECONDS: Double = 20.0 * 60

        /** 판 도중 감시 간격(초 — 허브 `tokenKeeperIntervalSeconds` 와 같은 뜻). */
        const val KEEPER_INTERVAL_SECONDS: Double = 30.0

        /**
         * 앱 배선 — 허브와 같은 문맥 · 같은 받기 함수 · 같은 공개 여부(game 'tank').
         */
        fun of(hub: GamesMiniGameHub): TankRoundRecorder {
            val context = hub.context
            return TankRoundRecorder(
                scope = context.scope,
                now = { context.clock.now() },
                sessionGeneration = { context.generation },
                isSignedIn = { context.sessionStore.isSignedIn },
                isPublic = { hub.isPublic },
                refreshPublic = { hub.refreshPublic() },
                startRound = { context.withSessionRetry { s -> context.service.startMiniGameRound(s.accessToken, TankBoardText.GAME) } },
                submitScore = { score, token ->
                    context.withSessionRetry { s -> context.service.submitMiniGameScore(s.accessToken, TankBoardText.GAME, score, token) }
                },
                afterRecorded = { context.refreshAchievementsAfterGameResult(TankBoardText.GAME) },
                store = context.keyValueStore,
                owner = { context.sessionStore.session?.userID?.lowercase() },
            ).also { recorder ->
                // 〔판 15 · 게임 끄고 켜기〕 허브와 같은 문(조립이 허브에 꽂은 '스위치 곧바로 다시 읽기')을 쓴다.
                recorder.onSwitchedOff = { hub.onSwitchedOff?.invoke() }
            }
        }
    }
}
