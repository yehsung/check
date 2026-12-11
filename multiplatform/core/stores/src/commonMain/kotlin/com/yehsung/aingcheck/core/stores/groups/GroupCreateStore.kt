// 계약: server-contract.md §3-2 team_create(p_name, p_weekly_goal_hours=60, p_visibility='public', p_join_policy='open', p_request_id) · §1-1 상한 ·
//       §1-2 이름(앞뒤 공백 자르기 · 1~20자 · 제어 문자 금지) · §13-5(can_create_team — 중립 문구) · §13-6 A(legacy = not_enabled) · ◇38 ·
//       checkcore-group-layer.md §3-3 · §4-2 (g1) · WBS WP-07 '만들기' · 가정 A-27
// 〔판 10 · WP-07〕 새 그룹 만들기 양식 · 왕복 · 만든 뒤(공유 카드 · 소속 다시 읽기 · 그 그룹 고르기 · 내 근무 보이기 한 줄).
// 〔판 14 · 그룹 만들 때 사진 필수〕 .claude/group-photo-required-1211/HANDOFF-common.md §1 · §2 · §6(결재 #d_m5z8s2VhxRtW) — 사진 문이 열렸고 앱이 사진
//   고르기 길을 넘겼을 때만 사진이 필수다. 만든 뒤 새 그룹에 begin → 올리기 → set(설정 [사진 바꾸기]와 같은 길). 서버는 그대로.
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.ServiceErrorClassifier
import com.yehsung.aingcheck.core.net.createGroup
import com.yehsung.aingcheck.core.rules.text.TextScalars
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.codePointCountCompat
import com.yehsung.aingcheck.core.wire.models.GroupJoinPolicy
import com.yehsung.aingcheck.core.wire.models.GroupVisibility
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException
import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid

/**
 * 그룹 이름 규칙(계약 §1-2 · 서버 `team__name_clean` 과 같은 뜻). 앞뒤 공백 · 줄바꿈과 서버가 함께 자르는 투명 글자(U+200B · U+FEFF)를 자르고,
 * **스칼라 수**(서버 `char_length` 와 같은 눈금)로 1~20자, 제어 문자(Cc) 금지. 금칙어 검사는 없다(GR-09 · GR-12). 공백 판정은 번들 표(TextScalars).
 */
object GroupNameRules {
    const val MAX_LENGTH: Int = 20

    private const val ZERO_WIDTH_SPACE = 0x200B
    private const val BYTE_ORDER_MARK = 0xFEFF

    fun trimmed(raw: String): String =
        TextScalars.trimScalars(raw) { cp -> TextScalars.inWhitespacesAndNewlines(cp) || cp == ZERO_WIDTH_SPACE || cp == BYTE_ORDER_MARK }

    /** 자른 이름의 글자 수(화면 '3/20'). */
    fun length(raw: String): Int = trimmed(raw).codePointCountCompat()

    /** 막는 까닭 한 줄(통과면 null). */
    fun problem(raw: String): String? {
        val name = trimmed(raw)
        val count = name.codePointCountCompat()
        return when {
            count == 0 -> GroupListText.nameRequired
            count > MAX_LENGTH -> GroupListText.nameTooLong
            hasControl(name) -> GroupListText.nameHasControl
            else -> null
        }
    }

    /** 보낼 이름(자른 값) — 규칙에 걸리면 null. */
    fun cleaned(raw: String): String? = if (problem(raw) == null) trimmed(raw) else null

    private fun hasControl(text: String): Boolean {
        var i = 0
        while (i < text.length) {
            val c = text[i]
            val cp = if (c.isHighSurrogate() && i + 1 < text.length && text[i + 1].isLowSurrogate()) {
                0x10000 + ((c.code - 0xD800) shl 10) + (text[i + 1].code - 0xDC00)
            } else {
                c.code
            }
            if (TextScalars.generalCategory(cp) == "Cc") return true
            i += if (cp >= 0x10000) 2 else 1
        }
        return false
    }
}

/**
 * 만든 그룹(공유 카드 재료). 코드는 `team_create.invite_code`, 링크는 `team_create.link`(서버 초안 G04) → 없으면 다시 읽은 `team_mine.invite.link`
 * (◇38 — 짓지 않는다). 이름은 다시 읽은 소속의 이름이 있으면 그것(같은 요청 id 로 이어 만든 그룹은 처음 보낸 이름일 수 있다).
 */
/**
 * 만든 그룹(공유 카드 재료). [photoPath] — 〔판 14 · 사진 필수〕 만든 뒤 올린 사진이 바뀌었으면 그 경로(카드 표지가 그 사진),
 * 올리기에 실패했거나 사진 없이 만들었으면 null(표지 = 기본 아잉이). 아이폰 1.0.25 · 맥 0.4.5 와 같은 규칙.
 */
data class GroupCreated(val teamID: String, val name: String, val inviteCode: String?, val link: String? = null, val photoPath: String? = null)

/**
 * 새 그룹 만들기(WP-07). 칸은 화면이 쓰고([name] · [goalHours] · [isPublic] · [requiresApproval]) 이 스토어가 왕복을 띄운다. 앱에 하나가 아니라 **화면마다 하나**
 * (양식이 짧게 산다) — 왕복은 그룹 스토어의 자리([GroupsStore.scope])에서 돌아 화면을 떠나도 끝까지 간다(만든 그룹은 소속에 들어오고 골라진다).
 *
 * - 문: 그룹 화면 문(`groupsOpen`)이 닫혀 있으면(legacy) **부르지 않는다**. 정지면 입구가 꺼져 부르지 않는다. `can_create_team=false` 면 양식 대신 중립 한 줄.
 * - 두 번 눌림 막기 · 이어 만들기: 시도마다 uuid `p_request_id` 를 쥐고, **결과를 모르는 실패**(연결 · 5xx · 응답 해석 실패)는 그 id 를 그대로 쥔 채
 *   다시 보낸다 — 서버가 같은 요청이면 만든 그룹을 그대로 돌려준다(두 개 생기지 않는다). 서버가 답을 줬으면(어떤 status 든 · 4xx 거절 — PostgREST 는
 *   함수 트랜잭션을 되돌린다) · 함수가 없으면 id 를 버린다(다음은 새 시도 = 새 id). 쥔 동안 칸을 고쳐도 id 는 그대로다(앞 시도가 이미 만들었을 수 있다 —
 *   그때 카드는 다시 읽은 소속의 이름을 보인다).
 * - ok: [created] 공유 카드 · 소속 다시 읽기 · 그 그룹 고르기 · '이 그룹에 내 근무가 보여요 [끄기]'([showWork]).
 * - 〔판 14〕 사진: [photoPicking](앱이 사진 고르기 길을 넘김 — 안드로이드만, Windows · 시험 기본은 거짓) ∧ 사진 문(`features.team_photo`)이면 [photoRequired].
 *   자르기 [완료]가 만든 384 JPEG 을 [setPhoto] 로 **들고만 있다**(그룹 id 가 없어 begin 을 부를 수 없다). 사진 없이 [submit] 하면 부르지 않고
 *   [photoNudge] 를 올린다(칸이 흔들리고 빨간 글). 만든 뒤 새 그룹에 올리고, 2~4 가 실패해도 만들기를 되돌리지 않는다 — 문이 열려 있으면 JPEG 을
 *   그 그룹 id 로 들고 있어 그룹 화면 띠 [다시 올리기]가 고르기 없이 올린다(`not_enabled` 등으로 문이 닫혔으면 들지 않는다 — 띠도 없다).
 *   [created] 는 올리기가 끝난 뒤에 선다(그동안 [isSubmitting] — 단추 자리 진행 표시).
 */
@OptIn(ExperimentalUuidApi::class)
class GroupCreateStore(
    val groups: GroupsStore,
    private val newRequestID: () -> String = { Uuid.random().toString().lowercase() },
    /** 〔판 14〕 앱이 사진 고르기 길을 넘겼다(안드로이드 조립). 거짓이면 사진 칸 · 필수 없이 지금 그대로. */
    val photoPicking: Boolean = false,
) {
    var name: String by mutableStateOf("")
    var goalHours: Long by mutableStateOf(DEFAULT_GOAL_HOURS)
        private set
    var isPublic: Boolean by mutableStateOf(true)
    var requiresApproval: Boolean by mutableStateOf(false)

    var isSubmitting: Boolean by mutableStateOf(false)
        private set

    /** 실패 한 줄(서버 상태 · 연결). 칸을 고치면 지운다(화면 몫). */
    var notice: String? by mutableStateOf(null)
        private set

    /** 만들었다(공유 카드). */
    var created: GroupCreated? by mutableStateOf(null)
        private set

    /** 만든 그룹의 '내 근무 보이기' 한 줄. */
    var showWork: GroupShowWorkLine? by mutableStateOf(null)
        private set

    /** 〔판 14〕 고른 사진(자르기 [완료]가 만든 384 JPEG). 화면을 떠나면 스토어와 함께 버려진다. */
    var photoJpeg: ByteArray? by mutableStateOf(null)
        private set

    /** 〔판 14〕 사진 없이 [만들기]를 누른 횟수 — 바뀔 때마다 칸이 한 번 흔들린다. */
    var photoNudge: Int by mutableStateOf(0)
        private set

    /** 〔판 14〕 사진 없이 눌렀다 — 칸 테 · 아래 글이 빨갛다. 사진을 고르면 걷힌다. */
    var photoMissingShown: Boolean by mutableStateOf(false)
        private set

    /** 결과를 모르는 채 쥐고 있는 요청 id(다음 [submit] 이 그대로 보낸다). */
    var pendingRequestID: String? = null
        private set

    private val context get() = groups.context

    /** 서버가 만들 자격이 없다고 했다(`me.can_create_team == false`). 모르면(null) 열어 두고 서버 `not_allowed` 를 따른다. */
    val canCreate: Boolean get() = context.serverGate.state.me?.canCreateTeam != false

    /** 양식이 보일 문(그룹 화면 문 · 정지 아님 · 자격). */
    val formOpen: Boolean get() = groups.entriesOpen && canCreate

    /** 이름 칸 아래 까닭(빈 칸은 처음엔 말하지 않는다 — 화면이 [name] 이 비어 있으면 숨긴다). */
    val nameProblem: String? get() = GroupNameRules.problem(name)

    val nameLength: Int get() = GroupNameRules.length(name)

    /** 〔판 14 · 공통 §1〕 사진 칸이 서고 사진이 필수인가 — 앱이 고르기 길을 넘겼고 사진 문이 열렸다. 문이 닫히면 지금 그대로 만든다. */
    val photoRequired: Boolean get() = photoPicking && context.serverGate.state.teamPhotoOpen

    /** 사진이 필요한데 아직 없다. */
    val photoMissing: Boolean get() = photoRequired && photoJpeg == null

    val canSubmit: Boolean get() = formOpen && !isSubmitting && nameProblem == null && created == null && !photoMissing

    /** 〔판 14〕 자르기 [완료]가 만든 JPEG 을 든다(올리지 않는다). */
    fun setPhoto(jpeg: ByteArray) {
        if (jpeg.isEmpty() || isSubmitting || created != null) return
        photoJpeg = jpeg
        photoMissingShown = false
        if (notice == GroupPhotoText.unusable || notice == GroupPhotoText.uploadFailed) notice = null
    }

    /** 〔판 14〕 고른 파일을 못 읽거나 못 풀었다 · 굽지 못했다(칸은 앞 상태 그대로). */
    fun sayPhotoUnusable() {
        notice = GroupPhotoText.unusable
    }

    /** 〔판 14〕 꺼진 [만들기]를 눌렀는데 사진이 없다 — 요청 없이 칸을 흔든다. */
    fun nudgePhoto() {
        if (!photoMissing) return
        photoMissingShown = true
        photoNudge += 1
    }

    fun stepGoal(delta: Long) {
        goalHours = (goalHours + delta).coerceIn(GOAL_RANGE)
    }

    fun clearNotice() {
        notice = null
    }

    /** [만들기]. 반환: 왕복을 띄웠는가(띄운 작업 — 시험이 기다린다). */
    fun submit(): Job? {
        if (isSubmitting || created != null) return null
        if (!context.serverGate.groupsOpen) {
            notice = GroupListText.createNotEnabled
            return null
        }
        if (context.serverGate.isSuspended) {
            notice = GroupListText.createSuspended
            return null
        }
        if (!canCreate) {
            notice = GroupListText.createUnavailable
            return null
        }
        if (photoMissing) {
            nudgePhoto()
            return null
        }
        val cleaned = GroupNameRules.cleaned(name) ?: run {
            notice = nameProblem
            return null
        }
        val requestID = pendingRequestID ?: newRequestID().also { pendingRequestID = it }
        val goal = goalHours
        val visibility = if (isPublic) GroupVisibility.public else GroupVisibility.private
        val policy = if (requiresApproval) GroupJoinPolicy.approval else GroupJoinPolicy.open
        val generation = context.generation
        val service = context.service
        // 〔판 14〕 보낼 때의 사진(문이 열려 있을 때만 — 닫혔으면 사진 없이 지금 그대로).
        val photo = photoJpeg?.takeIf { photoRequired }
        isSubmitting = true
        notice = null
        return groups.scope.launch {
            try {
                val response = context.withSessionRetry { s ->
                    service.createGroup(s.accessToken, cleaned, goal, visibility, policy, requestID)
                }
                if (generation != context.generation) return@launch
                if (response == null) {
                    // 함수 없는 서버 — 만들 수 없었다(재시도로 이어 갈 것이 없다).
                    if (pendingRequestID == requestID) pendingRequestID = null
                    isSubmitting = false
                    notice = GroupListText.createNotEnabled
                    return@launch
                }
                val teamID = response.teamId
                if (RPCStatus.isOK(response.status) && teamID == null) {
                    // ok 인데 그룹 id 가 없다 — 응답이 깨졌다. 결과를 모르는 실패로 보고 id 를 쥔다(같은 id 로 다시 보내면 만든 그룹이 돌아온다).
                    isSubmitting = false
                    notice = GroupListText.createAmbiguous
                    return@launch
                }
                if (pendingRequestID == requestID) pendingRequestID = null
                val failure = GroupListText.createFailure(response.status, groups.teamsLimit)
                if (failure != null || teamID == null) {
                    isSubmitting = false
                    notice = failure ?: GroupListText.createFailed
                    return@launch
                }
                var made = GroupCreated(teamID, cleaned, response.inviteCode, response.link?.takeIf { it.isNotEmpty() })
                if (photo == null) created = made
                groups.adoptGroup(teamID)
                if (generation != context.generation) return@launch
                // 같은 요청 id 로 이어 만든 그룹(서버 replay)은 앞 시도의 이름일 수 있다 — 서버가 아는 이름으로 맞춘다(공유 글이 틀린 이름으로 나가지 않게).
                groups.groups.firstOrNull { it.teamId == teamID }?.name?.takeIf { it.isNotEmpty() && it != cleaned }?.let { serverName ->
                    made = made.copy(name = serverName)
                    if (created != null) created = made
                }
                if (photo != null) {
                    val shown = uploadCreatedPhoto(teamID, photo, generation)
                    if (generation != context.generation) return@launch
                    created = made.copy(photoPath = shown)
                }
                showWork = GroupShowWorkLine.of(groups, teamID)
                isSubmitting = false
            } catch (error: Throwable) {
                if (error is CancellationException) currentCoroutineContext().ensureActive()
                if (generation != context.generation) return@launch
                isSubmitting = false
                // 함수 없음으로 던진 판(서비스 분류)은 id 를 버린다. 그 밖은 결과를 모른다 — id 를 쥔 채 [다시] 를 기다린다.
                if (error is SupabaseWorkServiceError && ServiceErrorClassifier.isMissingFunction(error)) {
                    if (pendingRequestID == requestID) pendingRequestID = null
                    notice = GroupListText.createNotEnabled
                    return@launch
                }
                // 서버가 거절했다(4xx · 인증 끊김 — 함수 트랜잭션이 되돌려져 만든 것이 없다): 결과를 안다 — id 를 버린다(다음은 새 시도).
                if (error is SupabaseWorkServiceError && AuthErrorRules.classify(error) == AuthErrorDisposition.fatal) {
                    if (pendingRequestID == requestID) pendingRequestID = null
                    notice = GroupListText.createFailed
                    return@launch
                }
                // 연결 · 5xx · 응답 해석 실패는 결과를 모른다 — id 를 쥔 채 '이어서 만들어요'(같은 id 재전송은 만든 그룹을 돌려준다). 취소는 말없이.
                notice = when (groupFailureMessage(error, GroupListText.createFailed)) {
                    null -> null
                    GroupListText.network -> GroupListText.createAmbiguous
                    else -> GroupListText.createFailed
                }
            }
        }
    }

    /**
     * 〔판 14 · 공통 §2 ②~④〕 새 그룹에 사진을 올린다(설정 [사진 바꾸기]와 같은 길 — 새 그룹의 설정 스토어를 잠깐 세운다). 바뀌었으면 끝.
     * 아니면 그룹은 그대로 두고, 사진 문이 아직 열려 있을 때만 JPEG 을 그 그룹 id 로 든다(`not_enabled` · 함수 없음 · `unauthorized` 는 문을 닫는다 — 띠 없음).
     * 돌려주는 값 = 바뀐 사진의 경로(서버가 돌려준 경로 · 소속 다시 읽기 값 순) — 실패면 null(만든 카드 표지는 아잉이).
     */
    private suspend fun uploadCreatedPhoto(teamID: String, jpeg: ByteArray, generation: Int): String? {
        val photoStore = GroupSettingsStore(groups, teamID)
        var shown: String? = null
        val end = try {
            photoStore.uploadPhotoNow(jpeg).also { end ->
                if (end == GroupPhotoUploadEnd.Changed) {
                    shown = photoStore.displayPhotoPath ?: groups.groups.firstOrNull { it.teamId == teamID }?.photoPath
                }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            // 그룹은 이미 있다 — 던져도 만들기를 실패로 돌리지 않는다(다시 누르면 새 요청 id 로 둘째 그룹이 생긴다).
            GroupPhotoUploadEnd.Retry
        } finally {
            photoStore.close()
        }
        if (end == GroupPhotoUploadEnd.Changed) return shown
        if (generation != context.generation) return null
        if (!context.serverGate.state.teamPhotoOpen) return null
        groups.holdPhoto(teamID, jpeg)
        return null
    }

    /** 만든 그룹의 초대 코드(만들기 응답 → 없으면 다시 읽은 소속의 invite). */
    val inviteCode: String?
        get() {
            val made = created ?: return null
            return made.inviteCode?.takeIf { it.isNotEmpty() } ?: groups.groups.firstOrNull { it.teamId == made.teamID }?.invite?.code
        }

    /** 만든 그룹의 초대 링크 — **서버가 준 값만**(◇38): `team_create.link` → 다시 읽은 `team_mine.invite.link`. 둘 다 없으면 null(코드만 공유). */
    val inviteLink: String?
        get() {
            val made = created ?: return null
            return made.link ?: groups.groups.firstOrNull { it.teamId == made.teamID }?.invite?.link?.takeIf { it.isNotEmpty() }
        }

    /** 공유 글(링크는 서버 값 그대로 — 없으면 코드만). 코드도 없으면 null. */
    val shareText: String?
        get() {
            val made = created ?: return null
            val code = inviteCode ?: return null
            return GroupListText.shareText(made.name, code, inviteLink)
        }

    companion object {
        /** 계약 기본값(§3-2 `p_weekly_goal_hours default 60`) · 범위 1~168(teams.weekly_goal_hours). */
        const val DEFAULT_GOAL_HOURS: Long = 60
        val GOAL_RANGE: LongRange = 1L..168L
    }
}
