// 원본: 없음 — 〔판 14 · A48 · #d_cE8xEARbAKGx · 운영 #d_cT61l3wPIo3I(스위치 꺼짐)〕 내 주간 목표(지금 탭 고리 · 설정 줄이 함께 쓰는 한 벌).
// 계약: A48-personal-weekly-goal-contract.md(12-08) 7절. 안드로이드가 먼저 — 아이폰 · 맥이 같은 갈래를 옮긴다(android-v14-a48-done.md).
package com.yehsung.aingcheck.core.stores.now

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMyWeeklyGoal
import com.yehsung.aingcheck.core.net.setMyWeeklyGoal
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.session.outlivingTheScreen
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.MyWeeklyGoal
import com.yehsung.aingcheck.core.wire.models.MyWeeklyGoalOutcome
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalPick
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalRules
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalSetOutcome
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalSource
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalText
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalWire
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 설정 화면 한 줄 알림(저장함 · 비움 · 실패). */
data class WeeklyGoalNotice(val text: String, val isError: Boolean)

/**
 * 내 주간 목표 한 벌 — '지금' 탭이 갖고([NowStore.weeklyGoal]) 설정 화면이 같은 것을 쓴다(폰 조립이 `MeStore.weeklyGoal` 로 잇는다).
 *
 * - **읽는 때**(계약 7절): 처음 group 새로고침 · 앞으로 올 때 · 고른 그룹이 바뀔 때 · 소속이 바뀔 때(team 신호 → team_mine) · 설정을 열 때 · 저장 뒤.
 *   60초 새로고침 틱마다는 부르지 않는다([markStale] 로 '다음 새로고침에 한 번'을 세운다 — 서버 셈 함수가 하루씩 일곱 번 돈다).
 * - 받기 전 · 함수 없음(404 · PGRST202 — 되돌린 서버) · 실패면 [ringPick] 이 null → 지금 탭은 **지금 규칙**(고른 그룹 목표)으로 그린다.
 * - 스위치가 꺼져 있으면(`enabled` false) 출시 빌드는 설정 줄을 숨기고 고리는 `effective`(서버가 내 목표를 건너뛴다 — 지금과 같은 그림).
 *   [preview](디버그 빌드)만 꺼져 있어도 설정 줄을 보이고 고리를 `effective_when_on` 으로 미리 그린다.
 */
class WeeklyGoalStore(
    private val context: SessionContext,
    private val scope: CoroutineScope,
    /** 디버그 빌드 '켠 뒤 미리 보기'. 출시 빌드 · 시험 기본은 false. */
    val preview: Boolean = false,
) {
    var goal: MyWeeklyGoal? by mutableStateOf(null)
        private set

    /** 함수가 없는 서버(되돌림) — 설정 줄 숨김 · 고리는 지금 규칙. 다음 읽기가 성공하면 풀린다. */
    var isMissing: Boolean by mutableStateOf(false)
        private set

    var isSaving: Boolean by mutableStateOf(false)
        private set

    var notice: WeeklyGoalNotice? by mutableStateOf(null)
        private set

    /** 저장 성공 뒤(다시 읽기까지 끝난 뒤) — 지금 탭이 위젯을 다시 쓴다. */
    var onChanged: () -> Unit = {}

    private var loadSerial = 0
    private var loadedTeamID: String? = null
    private var hasLoaded = false
    private var stale = true

    /** 고리에 쓸 목표. 받은 적 없거나 함수가 없으면 null(부르는 쪽이 지금 규칙으로). */
    val ringPick: WeeklyGoalPick? get() = goal?.let { WeeklyGoalRules.ringPick(it, preview) }

    /** 고리가 내 목표인가(연필은 그룹 목표 몫이라 이때 숨긴다). */
    val ringIsPersonal: Boolean get() = ringPick?.source == WeeklyGoalSource.Personal

    val showsSettingsRow: Boolean get() = !isMissing && WeeklyGoalRules.showsSettingsRow(goal, preview)

    val rowValue: String get() = goal?.let(WeeklyGoalRules::rowValue) ?: WeeklyGoalText.none

    /** 다음 새로고침에서 한 번 다시 읽게 한다(앞으로 올 때 · 소속이 바뀔 때). */
    fun markStale() {
        stale = true
    }

    /** 이 새로고침에서 읽어야 하나 — 처음 · 표시가 섰을 때 · 고른 그룹이 바뀌었을 때만. */
    fun needsLoad(teamID: String?): Boolean = !hasLoaded || stale || !sameTeam(loadedTeamID, teamID)

    fun loadInBackground(teamID: String?) {
        scope.launch { load(teamID) }
    }

    /** 설정 화면이 떴다 — 아직 못 받았으면 한 번(group 모드만 · 고른 그룹으로). 받아 둔 값이 있으면 부르지 않는다. */
    fun settingsDidAppear() {
        if (!context.serverGate.state.isGroupMode || goal != null || isMissing || isSaving) return
        loadInBackground(context.sessionStore.profile?.selectedGroupID)
    }

    /** `my_weekly_goal(p_team_id)` 한 번. 늦게 온 옛 응답은 새 응답 · 저장을 덮지 않는다(차례 번호). */
    suspend fun load(teamID: String?) {
        if (!context.sessionStore.isSignedIn) return
        val generation = context.generation
        val serial = ++loadSerial
        stale = false
        hasLoaded = true
        loadedTeamID = teamID
        val outcome = try {
            context.withSessionRetry { s -> context.service.fetchMyWeeklyGoal(s.accessToken, teamID) }
        } catch (e: Throwable) {
            if (generation != context.generation || serial != loadSerial) return
            if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
            // 망 실패 · 모르는 답은 받아 둔 값을 둔다(처음이면 지금 규칙). 다시 묻는 것은 다음 '읽는 때'(앞으로 올 때 · 그룹을 바꿀 때) —
            // 60초 새로고침마다 되풀이하지 않는다(서버 셈 함수가 하루씩 일곱 번 돈다).
            if (isMissingFunction(e)) {
                isMissing = true
                goal = null
            }
            return
        }
        if (generation != context.generation || serial != loadSerial) return
        when (outcome) {
            is MyWeeklyGoalOutcome.Ok -> {
                isMissing = false
                goal = outcome.goal
            }
            MyWeeklyGoalOutcome.Unauthorized, is MyWeeklyGoalOutcome.Unknown -> Unit
        }
    }

    /** 내 목표 정하기(1~168) · 비우기(null). 성공하면 그 값으로 바로 그리고 한 번 다시 읽는다. */
    suspend fun save(hours: Int?): Boolean = outlivingTheScreen { saveToEnd(hours) }

    private suspend fun saveToEnd(hours: Int?): Boolean {
        if (isSaving || !context.sessionStore.isSignedIn) return false
        if (hours != null && hours !in WeeklyGoalWire.hoursRange) {
            notice = WeeklyGoalNotice(WeeklyGoalText.invalid, isError = true)
            return false
        }
        val generation = context.generation
        isSaving = true
        notice = null
        try {
            val outcome = try {
                context.withSessionRetry { s -> context.service.setMyWeeklyGoal(s.accessToken, hours) }
            } catch (e: Throwable) {
                if (generation != context.generation) return false
                if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return false
                if (isMissingFunction(e)) {
                    isMissing = true
                    goal = null
                    return false
                }
                notice = WeeklyGoalNotice(if (AuthErrorRules.isTransport(e)) SessionText.network else WeeklyGoalText.failed, isError = true)
                return false
            }
            if (generation != context.generation) return false
            when (outcome) {
                is WeeklyGoalSetOutcome.Ok -> {
                    // 앞서 떠난 읽기는 버린다(저장 전 값으로 덮지 않게).
                    loadSerial += 1
                    goal = goal?.let { applySaved(it, outcome.goalHours) }
                    notice = WeeklyGoalNotice(if (outcome.goalHours == null) WeeklyGoalText.cleared else WeeklyGoalText.saved, isError = false)
                }
                WeeklyGoalSetOutcome.Invalid -> {
                    notice = WeeklyGoalNotice(WeeklyGoalText.invalid, isError = true)
                    return false
                }
                WeeklyGoalSetOutcome.Unauthorized, is WeeklyGoalSetOutcome.Unknown -> {
                    notice = WeeklyGoalNotice(WeeklyGoalText.failed, isError = true)
                    return false
                }
            }
        } finally {
            if (generation == context.generation) isSaving = false
        }
        load(loadedTeamID)
        if (generation == context.generation) onChanged()
        return true
    }

    fun clearNotice() {
        notice = null
    }

    fun reset() {
        loadSerial += 1
        goal = null
        isMissing = false
        isSaving = false
        notice = null
        loadedTeamID = null
        hasLoaded = false
        stale = true
    }

    /** 저장 직후 다시 읽기 전 모습 — 내 목표를 정했으면 켠 뒤 고르기는 내 목표(스위치가 켜졌으면 고리도). 비웠으면 다시 읽기가 맞춘다. */
    private fun applySaved(current: MyWeeklyGoal, hours: Int?): MyWeeklyGoal {
        if (hours == null) return current.copy(goalHours = null)
        val personal = WeeklyGoalPick(WeeklyGoalSource.Personal, hours, null, null, false)
        return current.copy(goalHours = hours, effectiveWhenOn = personal, effective = if (current.enabled) personal else current.effective)
    }

    private fun sameTeam(a: String?, b: String?): Boolean = a?.lowercase() == b?.lowercase()

    private fun isMissingFunction(e: Throwable): Boolean = when (e) {
        SupabaseWorkServiceError.DatabaseSchemaMissing -> true
        is SupabaseWorkServiceError.InvalidResponse -> e.statusCode == 404
        else -> false
    }
}
