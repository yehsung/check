// 원본: Sources/CheckMobileKit/Now/NowStorePhoneWork.swift · Sources/CheckMobileKit/Now/NowStore.swift:60-68·179·216·265-276(생존 신호 칸 · 부르는 자리) @ 3bd04bd
package com.yehsung.aingcheck.feature.phone.work

import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.isMissingDeviceFunction
import com.yehsung.aingcheck.core.net.startPhoneWork
import com.yehsung.aingcheck.core.net.stopPhoneWork
import com.yehsung.aingcheck.core.net.touchPhoneWork
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.session.outlivingTheScreen
import com.yehsung.aingcheck.core.stores.me.RubyBalanceMirror
import com.yehsung.aingcheck.core.stores.now.NowFormat
import com.yehsung.aingcheck.core.stores.now.NowPhoneSession
import com.yehsung.aingcheck.core.stores.now.NowPhoneWorkLink
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.models.PhoneWorkOutcome
import com.yehsung.aingcheck.core.wire.models.PhoneWorkResponse
import com.yehsung.aingcheck.core.wire.models.PhoneWorkSessionInfo
import com.yehsung.aingcheck.core.wire.models.PhoneWorkWallet
import com.yehsung.aingcheck.feature.phone.app.rethrowIfOwnCancellation
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * 지금 탭의 근무 시작 · 종료 · 생존 신호(0.3.51 / iOS 1.0.7 — 서버 `20261014130000_phone_work.sql`). W2-b [NowStore] 의 값 칸(버튼 표시 ·
 * 출처 · 안내)에 붙는 **왕복** 몫이다(Swift 는 같은 클래스의 확장 — 여기서는 [NowPhoneWorkLink] 문으로 잇는다).
 *
 * 사장님 결정(2026-10-14): 지금 탭 맨 위 버튼으로 폰이 근무를 시작·종료한다(위젯 버튼 없음). 폰을 잠가도 근무는 이어지고, 마지막 앱 활동에서
 * 2시간 30분이 지나면 확인 알림 한 번 → 10분 유예 → 안 열면 마지막 신호 시각으로 서버가 끝낸다. **판정은 전부 서버가 한다** — 폰은 버튼 둘과
 * '앱을 열었다'는 신호 하나만 보낸다.
 *
 * 규칙
 * - **본문에 시각을 싣지 않는다**(서버 now() — C§4 #12, G §2-3 W2-f ①). 시작·생존 신호는 `{}`, 종료는 보던 세션 id 하나(없으면 `{}`).
 *   실패하면 큐에 넣지 않고 안내만 한다 — 클라 시각으로 재시도하면 근무 시간 위조(P0)가 열린다.
 * - 함수가 없는 서버(404 PGRST202)는 이 세대 동안 [NowStore.phoneWorkAvailable] = false — 버튼을 숨긴다(앱이 db push 보다 먼저 나간 창, E§5.3).
 * - 세대 가드: 왕복 중 로그아웃·계정 전환이 있었으면 응답을 버린다.
 * - 시작·종료 뒤에는 팀 상태를 다시 읽고 위젯을 스로틀 없이 바로 새로고침한다([reloadWidgets]).
 * - 〔판 14 · 아이폰 1.0.25 fc97437a · 대표 12-11 #82D48453〕 **누르는 즉시** 카드 · 단추 · 표정이 바뀐다([NowStore.pendingWork] — 화면만의 기록).
 *   서버가 실패 · 거절(그룹 없음 · 모르는 답 · 종료 mismatch)하면 되돌리고 지금 안내 한 줄. 받으면 뒤에 떠나는 새로고침이 내 상태를 새로 받을 때 걷힌다.
 *
 * 〔판 10 · WP-06〕 group 모드(서버 문 — [NowStore.isGroupMode]): **그룹이 없는 개인도 근무를 연다**(GR-02 — 짝 게이트: 이 클래스의
 * [showsWorkControl] · [clockIn] 과 지금 탭 화면의 무소속 갈래 · 단추 enabled 가 같은 문을 연다). 내 근무 값은 `my_work_state`(그룹과 무관)에서 읽고,
 * 종료의 세션 id 도 거기서(`open_session.id`). 서버가 5분 안의 같은 세션을 되열면(`resumed:true` — 계약 §8 #3) '방금 끝낸 근무에 이어서 기록해요' 한 줄 — 경과는
 * 옛 started_at 부터 흐른다(카드가 서버 값을 다시 읽는다). `no_team` 디코드는 남긴다(Phase A 전 서버). legacy 는 판 9 그대로(팀 없으면 단추 끔 — A-14).
 *
 * @param ruby 루비 미러(지갑 정산 결과 — 3시간 랩이 방금 지급됐을 수 있다. 오목·체스·테트리스·상점과 **한 칸**).
 * @param weeklyWorkDidChange 근무가 막 닫혔다 — 나 탭 주간 보상을 스로틀 없이 다시 읽는다(Swift `context.links.me?.weeklyWorkDidChange()`).
 * @param reloadWidgets 위젯 타임라인 즉시 새로고침(Swift `context.session.reloadWidgetTimelines()`).
 */
class PhoneWorkController(
    private val now: NowStore,
    private val ruby: RubyBalanceMirror,
    private val weeklyWorkDidChange: () -> Unit = {},
    private val reloadWidgets: () -> Unit = {},
) : NowPhoneWorkLink {
    private val context get() = now.context
    private val prefs: KeyValueStore get() = context.keyValueStore

    /** 마지막 생존 신호를 보낸 시각(스로틀). */
    var lastPhoneTouchAt: SwiftDate? = null
        private set

    // 〔판 16 · 12-18 2번 · #d_xFMCxcpAnMct〕 '아직 근무 중이에요?' 알림에 답하는 신호를 아직 서버에 못 보냈다 — 5 · 15 · 30초 뒤에 다시 보내고,
    //   연결이 돌아오거나 앱이 다시 앞에 와도 보낸다. 셋 다 실패하면 [checkUnsent](근무 단추 아래 경고 한 줄). 성공하거나 로그아웃하면 걷는다(서버 그대로).
    private var checkPending = false
    private var checkRetries = 0
    private var checkRetryJob: Job? = null

    /** 〔판 16 · 4번〕 생존 신호가 마지막으로 서버에 닿은 시각(안드로이드가 그보다 먼저 뜬 '아직 근무 중이에요?' 알림을 지운다). */
    var lastTouchOkAt: SwiftDate? by mutableStateOf(null)
        private set

    /** 확인 알림에 답하는 신호를 끝내 못 보냈다(다시 보내기는 계속 — 연결 회복 · 앱 앞으로). */
    var checkUnsent: Boolean by mutableStateOf(false)
        private set

    /** 도는 생존 신호(시험이 기다린다). */
    var phoneTouchTask: Job? = null
        private set

    /** 신호가 도는 중에 '반드시 한 번 더'(근무 확인 알림)가 왔다 — 끝나면 바로 다시 보낸다. */
    private var phoneTouchRerun = false

    /** 생존 신호 횟수(시험). */
    var phoneTouchCount: Int = 0
        private set

    // ---------------------------------------------------------------- 화면 값

    /**
     * 버튼을 누를 수 있는지(자리는 화면이 `NowStore.workLook` 으로 늘 잡는다 — 소속이 있고 팀 상태를 받았고 서버에 함수가 있다). 〔판 10〕 group: 내 근무(`my_work_state`)를 받았고 서버에 함수가 있으면 —
     * 소속과 무관(개인도 근무를 연다).
     */
    val showsWorkControl: Boolean
        get() = now.phoneWorkAvailable && now.hasMyWorkAnswer

    /** 무소속이라 버튼이 꺼진 자리를 그릴지(서버에 함수가 있을 때만 — 없으면 아예 안 보인다). 〔판 10〕 legacy 만 — group 개인은 근무를 연다. */
    val showsDisabledWorkControlForNoTeam: Boolean
        get() = now.phoneWorkAvailable && now.blocksWorkForNoTeam

    /** 지금 근무 중인가(카드와 같은 값 — legacy: 내 팀 상태 행 · group: `my_work_state`). */
    val isMyWorkOpen: Boolean
        get() = now.isMyWorkOpen

    /** 지금 근무의 출처(버튼 아래 안내 · 종료 확인 문구). */
    val myWorkOrigin: NowWorkOrigin
        get() = now.myWorkOrigin

    fun clearWorkNotice() {
        now.workNotice = null
    }

    // ---------------------------------------------------------------- 시작 · 종료

    /** [근무 시작]. 서버가 세션을 연다(시각 = 서버 now). 이미 열린 근무가 있으면(맥 포함) 새로 열지 않는다.
     * 〔판 20 · 전체 점검 12-23〕 시작 · 종료는 부른 화면이 사라져도 끝까지 간다. 지금 탭의 화면 범위에서 부르므로, 느린 망에서 누르고 바로 다른 탭으로
     * 가면 왕복이 끊기고 누른 기록([NowStore.pendingWork])만 남았다 — 화면은 '근무 중'인데 서버에는 근무가 없었다(판 14부터). */
    suspend fun clockIn() = outlivingTheScreen { startWork() }

    private suspend fun startWork() {
        if (!context.sessionStore.isSignedIn || now.isWorkBusy || !now.phoneWorkAvailable) return
        // 〔판 10〕 group 은 개인도 연다(팀 없이 시작 — 계약 §3-3 `work_phone_start` 〔유지+〕). legacy 만 판 9 처럼 막는다.
        if (now.blocksWorkForNoTeam) {
            now.workNotice = NowText.workNeedsTeam
            return
        }
        // 〔판 22 · 대표 #d_k4xs0wi71Lmo〕 이번 실행에서 서버가 내 근무를 답하기 전에는 시작하지 않는다 — 다른 기기에서 시작한 근무를 또 시작하지 않게.
        if (!now.hasMyWorkAnswer) return
        now.isWorkBusy = true
        now.workNotice = null
        now.beginPendingWork(working = true)
        val generation = context.generation
        try {
            val service = context.service
            val response: PhoneWorkResponse = try {
                context.withSessionRetry { session -> service.startPhoneWork(session.accessToken) }
            } catch (error: Throwable) {
                rethrowIfOwnCancellation(error)
                if (generation != context.generation) return
                now.dropPendingWork()
                now.setWorkNotice(failureNotice(error, NowText.startFailed), whileWorking = false)
                rereadAfterFailure()
                return
            }
            if (generation != context.generation) return
            applyPhoneWallet(response.wallet)
            when (val outcome = PhoneWorkOutcome.from(response)) {
                is PhoneWorkOutcome.Working -> {
                    phoneSession(outcome.session, response)?.let { now.phoneSession = it }
                    now.confirmPendingWork(originOf(outcome.session.origin))
                    lastPhoneTouchAt = context.clock.now()
                    now.workNotice = when {
                        outcome.alreadyWorking ->
                            if (outcome.session.origin == NowWorkOrigin.mac.rawValue) NowText.alreadyWorkingOnMac else NowText.alreadyWorking
                        // 〔판 10〕 서버가 5분 안의 같은 세션을 되열었다 — 시간은 처음 시작부터 이어진다.
                        outcome.resumed -> NowText.workResumed
                        else -> NowText.workStarted
                    }
                }
                // 〔WP-19〕 그룹 화면 문이 열렸으면 '그룹' 낱말(DV-09 — group 인데 서버가 person_work 를 아직 안 켠 창).
                PhoneWorkOutcome.NoTeam -> {
                    now.dropPendingWork()
                    now.workNotice = NowText.workNeeds(now.groupsOpen)
                }
                else -> {
                    now.dropPendingWork()
                    now.workNotice = NowText.startFailed
                }
            }
            // Swift `defer { isWorkBusy = false }` 는 함수 끝에서 돈다 — 새로고침이 끝날 때까지 버튼이 잠겨 있다.
            refreshAfterWorkChange()
        } finally {
            if (generation == context.generation) now.isWorkBusy = false // 그사이 로그인이 바뀌었으면 다음 사람의 자리다
        }
    }

    /**
     * [근무 종료](확인 뒤). **내 열린 근무**를 서버가 닫는다 — 맥이 연 근무도(사람당 하나). 보던 세션 id 를 실어 그 사이 바뀐 세션(맥이 닫고
     * 새로 열었다)은 닫지 않는다(mismatch).
     */
    suspend fun clockOut() = outlivingTheScreen { stopWork() }

    /**
     * [근무도 끝내고 로그아웃] — 근무를 끝내고, **이어서 로그아웃해도 되는지**를 돌려준다. 답을 기다리는 사이 로그인이 바뀌었으면 false 다:
     * 다음 사람의 근무 상태를 앞 사람의 것으로 읽지 않고, 이어지는 로그아웃이 다음 사람을 내보내지 않는다.
     */
    suspend fun clockOutBeforeSignOut(): Boolean {
        val generation = context.generation
        clockOut()
        return generation == context.generation && !isMyWorkOpen
    }

    private suspend fun stopWork() {
        if (!context.sessionStore.isSignedIn || now.isWorkBusy || !now.phoneWorkAvailable || !now.hasMyWorkAnswer) return
        now.isWorkBusy = true
        now.workNotice = null
        // 보던 세션은 누른 기록을 얹기 전에 읽는다(얹은 뒤엔 '근무 안 함'이라 세션 id 가 없다).
        val sessionID = (now.myOpenSessionID ?: now.phoneSession?.id)?.lowercase()
        now.beginPendingWork(working = false)
        val generation = context.generation
        try {
            val service = context.service
            // 보던 세션: legacy = 팀 상태의 열린 행 · 〔판 10〕 group = `my_work_state.open_session.id`. 모르면 폰 RPC 가 알려 준 세션.
            val response: PhoneWorkResponse = try {
                context.withSessionRetry { session -> service.stopPhoneWork(session.accessToken, sessionID) }
            } catch (error: Throwable) {
                rethrowIfOwnCancellation(error)
                if (generation != context.generation) return
                now.dropPendingWork()
                now.setWorkNotice(failureNotice(error, NowText.stopFailed), whileWorking = true)
                rereadAfterFailure()
                return
            }
            if (generation != context.generation) return
            applyPhoneWallet(response.wallet)
            when (PhoneWorkOutcome.from(response)) {
                is PhoneWorkOutcome.Stopped -> {
                    now.phoneSession = null
                    now.confirmPendingWork()
                    now.workNotice = NowText.workStopped
                    // 근무가 막 닫혔다 — 이번 주 누적이 확정됐으니 주간 보상을 스로틀 없이 다시 읽는다(나 탭 카드 · 루비 미러).
                    weeklyWorkDidChange()
                }
                is PhoneWorkOutcome.NotWorking -> {
                    now.phoneSession = null
                    now.confirmPendingWork()
                    now.workNotice = NowText.alreadyStopped
                    weeklyWorkDidChange()
                }
                // 그 사이 다른 기기가 근무를 바꿨다 — 누른 것은 걷는다(아래 새로고침이 서버 값을 읽는다).
                PhoneWorkOutcome.Mismatch -> {
                    now.dropPendingWork()
                    now.workNotice = NowText.workChanged
                }
                else -> {
                    now.dropPendingWork()
                    now.workNotice = NowText.stopFailed
                }
            }
            refreshAfterWorkChange()
        } finally {
            if (generation == context.generation) now.isWorkBusy = false // 그사이 로그인이 바뀌었으면 다음 사람의 자리다
        }
    }

    // ---------------------------------------------------------------- 생존 신호(NowPhoneWorkLink)

    /** 앱이 앞으로 왔다 — 1분 스로틀(앱 전환이 잦아도 1분에 한 번이면 2시간 30분 판정에 충분하다). */
    override fun appDidBecomeActive() {
        touchPhoneWorkIfNeeded(PHONE_TOUCH_ON_ACTIVE_SECONDS)
    }

    /** active 동안 60초 주기 — 폰이 연 근무일 때만 지금 탭이 부른다. 5분 스로틀. */
    override fun periodicTick() {
        touchPhoneWorkIfNeeded(PHONE_TOUCH_WHILE_ACTIVE_SECONDS)
    }

    /** 로그아웃 — 왕복 몫만 비운다(값 칸은 지금 탭이 비운다). */
    override fun reset() {
        phoneTouchTask?.cancel()
        phoneTouchTask = null
        phoneTouchRerun = false
        lastPhoneTouchAt = null
        clearCheckPending()
    }

    /** 〔판 16 · 2번〕 망이 돌아왔다 — 못 보낸 확인 답이 있으면 바로 다시 보낸다. */
    fun networkDidReturn() {
        if (!checkPending) return
        lastPhoneTouchAt = null
        touchPhoneWorkIfNeeded(0.0, force = true)
    }

    private fun clearCheckPending() {
        checkPending = false
        checkRetries = 0
        checkRetryJob?.cancel()
        checkRetryJob = null
        if (checkUnsent) checkUnsent = false
    }

    /** 실패한 확인 답 — 5 · 15 · 30초 뒤 다시. 셋을 다 쓰면 경고를 세우고 방아쇠(연결 회복 · 앱 앞으로)만 남긴다. */
    private fun scheduleCheckRetry(generation: Int) {
        if (!checkPending || checkRetryJob?.isActive == true) return
        val wait = CHECK_RETRY_SECONDS.getOrNull(checkRetries)
        if (wait == null) {
            checkUnsent = true
            return
        }
        checkRetries += 1
        checkRetryJob = now.scope.launch {
            delay((wait * 1000).toLong())
            checkRetryJob = null
            if (generation != context.generation || !checkPending) return@launch
            lastPhoneTouchAt = null
            touchPhoneWorkIfNeeded(0.0, force = true)
        }
    }

    /**
     * 앱 활동 신호를 보낸다(스로틀). 도는 중이면 겹쳐 보내지 않는다([force] 면 끝난 뒤 한 번 더). 함수가 없는 서버면 아무것도 안 한다.
     */
    fun touchPhoneWorkIfNeeded(minimumInterval: Double, force: Boolean = false) {
        if (!now.phoneWorkAvailable || !context.sessionStore.isSignedIn) return
        if (phoneTouchTask != null) {
            if (force) phoneTouchRerun = true
            return
        }
        val at = context.clock.now()
        val last = lastPhoneTouchAt
        if (last != null) {
            val age = at.timeIntervalSince(last)
            if (age >= 0 && age < minimumInterval) return
        }
        lastPhoneTouchAt = at
        val generation = context.generation
        val job = now.scope.launch(start = CoroutineStart.LAZY) {
            performPhoneTouch(generation)
            phoneTouchTask = null
            if (phoneTouchRerun && generation == context.generation) {
                phoneTouchRerun = false
                lastPhoneTouchAt = null
                touchPhoneWorkIfNeeded(0.0)
            }
        }
        phoneTouchTask = job
        job.start()
    }

    /**
     * 근무 확인 알림을 받았다(앱이 앞에 있거나 알림을 눌러 열었다) — 스로틀 없이 바로 신호를 보내고 카드를 새로 읽는다
     * (Swift `PushWorkCheckRefreshing.didReceiveWorkCheckPush` — 앱을 연 것 자체가 '아직 근무 중'이라는 답이다).
     */
    fun didReceiveWorkCheckPush() {
        if (!context.sessionStore.isSignedIn) return
        checkPending = true
        checkRetries = 0
        lastPhoneTouchAt = null
        touchPhoneWorkIfNeeded(0.0, force = true)
        now.refresh()
    }

    private suspend fun performPhoneTouch(generation: Int) {
        val service = context.service
        phoneTouchCount += 1
        val response: PhoneWorkResponse = try {
            context.withSessionRetry { session -> service.touchPhoneWork(session.accessToken) }
        } catch (error: Throwable) {
            rethrowIfOwnCancellation(error)
            if (generation != context.generation) return
            if (isMissingDeviceFunction(error)) {
                now.phoneWorkAvailable = false
                now.phoneSession = null
            } else {
                // 닿지 못했다 — 다음 활성화가 바로 다시 보내게 스로틀을 푼다(서버 판정은 마지막으로 닿은 신호 기준).
                lastPhoneTouchAt = null
                scheduleCheckRetry(generation)
            }
            return
        }
        if (generation != context.generation) return
        clearCheckPending()
        lastTouchOkAt = context.clock.now()
        applyPhoneWallet(response.wallet)
        when (val outcome = PhoneWorkOutcome.from(response)) {
            is PhoneWorkOutcome.Working -> {
                val next = phoneSession(outcome.session, response) ?: return
                val known = now.myOpenSessionID
                now.phoneSession = next
                // 카드가 모르는 근무다(다른 기기가 방금 열었다) — 다시 읽는다.
                if (known != next.id) now.refresh()
            }
            is PhoneWorkOutcome.NotWorking -> {
                val cardSaysWorking = isMyWorkOpen
                now.phoneSession = null
                val last = outcome.last
                val id = last?.id?.lowercase()
                if (last != null && last.reason == "idle" && id != null && !hasAcknowledgedIdleClose(id)) {
                    acknowledgeIdleClose(id)
                    val ended = last.endedAt?.let(::parseServerDate)?.let(NowFormat::clockTime)
                    now.workNotice = NowText.idleClosed(ended)
                }
                if (cardSaysWorking) now.refresh()
            }
            else -> Unit
        }
    }

    // ---------------------------------------------------------------- 내부

    /**
     * 시작·종료 뒤: 카드·위젯 스냅숏을 서버 값으로 다시 쓰고, 위젯은 스로틀 없이 바로 새로고침한다(위젯 버튼은 없다 — 앱에서 누른 결과가
     * 홈 화면에 30초 늦게 뜨지 않게).
     */
    private suspend fun refreshAfterWorkChange() {
        if (!context.sessionStore.isSignedIn) return
        now.refresh()
        now.refreshTask?.join()
        if (!context.sessionStore.isSignedIn) return
        reloadWidgets()
    }

    /**
     * 〔판 20〕 답을 못 받았다 — 서버는 받았을 수도 있다(답만 잃은 경우). 카드를 서버의 실제 상태로 다시 읽는다. 단추는 잠가 두지 않는다(끝까지 기다리지 않음).
     * 서버가 받아 둔 것이면 카드가 그 상태로 바뀌고, 상태를 붙여 둔 실패 안내는 저절로 숨는다([NowStore.setWorkNotice]).
     */
    private fun rereadAfterFailure() {
        if (now.phoneWorkAvailable) now.refresh()
    }

    private fun failureNotice(error: Throwable, fallback: String): String? {
        if (isMissingDeviceFunction(error)) {
            now.phoneWorkAvailable = false
            now.phoneSession = null
            return NowText.workUnavailable
        }
        if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return null
        return if (AuthErrorRules.isTransport(error)) SessionText.network else AuthErrorRules.message(error, fallback)
    }

    /** 지갑 정산 결과의 루비 잔액을 미러에 싣는다(3시간 랩이 방금 지급됐을 수 있다 — 상점·게임 탭이 같은 값을 본다). */
    private fun applyPhoneWallet(wallet: PhoneWorkWallet?) {
        val balance = wallet?.rubyBalance ?: return
        ruby.rubyBalance = balance
    }

    /** "자리비움으로 끝났어요" 안내는 세션마다 한 번(계정별 키 — 같은 폰에서 계정을 바꿔도 앞 사람 것을 물려받지 않게). */
    private val idleCloseAckKey: String?
        get() = context.sessionStore.userID?.let { "$IDLE_ACK_PREFIX$it" }

    private fun hasAcknowledgedIdleClose(id: String): Boolean {
        val key = idleCloseAckKey ?: return true
        return prefs.getString(key) == id
    }

    private fun acknowledgeIdleClose(id: String) {
        val key = idleCloseAckKey ?: return
        prefs.putString(key, id)
    }

    companion object {
        /** 앱이 active 가 될 때 생존 신호 최소 간격(초). */
        const val PHONE_TOUCH_ON_ACTIVE_SECONDS: Double = 60.0
        /** 〔판 16 · 2번〕 확인 답 다시 보내기 간격(초) — 아이폰과 같다. */
        val CHECK_RETRY_SECONDS: List<Double> = listOf(5.0, 15.0, 30.0)

        /** 앱을 켜 둔 채(active 유지) 보내는 생존 신호 간격(초). */
        const val PHONE_TOUCH_WHILE_ACTIVE_SECONDS: Double = 300.0

        /** 계정별 '자리비움 마감 안내를 이미 보였다' 키 머리(Swift `aing.now.phoneWorkIdleAck.<uid>`). */
        const val IDLE_ACK_PREFIX: String = "aing.now.phoneWorkIdleAck."

        /** 응답 세션 → 내 열린 세션 값. id 가 없으면 null. 출처는 [originOf](아는 값은 그대로 · 모르는 값은 **mac** — §8-1, §8-7 W2-f). */
        fun phoneSession(info: PhoneWorkSessionInfo, response: PhoneWorkResponse): NowPhoneSession? {
            val id = info.id?.lowercase()?.takeIf { it.isNotEmpty() } ?: return null
            return NowPhoneSession(
                id = id,
                origin = originOf(info.origin),
                checkAt = response.checkAt?.let(::parseServerDate),
                checkAfterSeconds = response.checkAfterSeconds?.let { it.coerceIn(Int.MIN_VALUE.toLong(), Int.MAX_VALUE.toLong()).toInt() },
            )
        }

        /**
         * 서버 origin 글자 → 출처(Swift `NowWorkOrigin(rawValue:) ?? .unknown` → `.unknown` 이면 `.mac` 과 같은 판정). **이 빌드가 아는 출처**
         * ([NowWorkOrigin] 의 값 — 우리 센티넬 `unknown` 은 빼고)는 그 출처로, 그 밖(모르는 값 · 없음 · 대소문자가 다른 글자 · 우리 센티넬
         * 글자 `"unknown"`)은 전부 **mac** 으로 접는다 — 이 폰이 연 근무가 아니라는 뜻이다.
         *
         * §8-1 D:675 · §8-7 W2-f: 서버(M3)는 Windows 가 연 근무에 `'windows'` 를 싣는다. Android `NowWorkOrigin` 에 windows 갈래를 더하면(코어 W2-b
         * 몫 — 조정자 패치 0003) 이 함수는 손대지 않고 그 갈래로 읽는다. 갈래가 없는 빌드(옛 iOS 와 같다)는 mac 으로 접는다.
         */
        fun originOf(raw: String?): NowWorkOrigin = NowWorkOrigin.fromServer(raw)

        /** 서버 timestamptz 글자(소수초 있음·없음 둘 다 — Swift `parseServerDate`). */
        fun parseServerDate(value: String): SwiftDate? = SwiftISO8601.parse(value)
    }
}
