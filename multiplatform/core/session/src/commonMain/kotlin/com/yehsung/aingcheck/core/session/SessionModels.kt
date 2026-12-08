// 원본: Sources/CheckMobileKit/Session/MobileSessionStore.swift:1-40·428-439·748-812(단계 · 프로필 · 등록 이유 · 삭제 결과 · 문구) @ 1b8260d
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.wire.models.GroupBlockedGame
import com.yehsung.aingcheck.core.wire.models.GroupOutgoingRequest
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal

/** 세션 단계(Swift `MobileSessionPhase`). 셸은 이 값 하나로 로그인·업데이트 필요·탭을 가른다. */
sealed interface SessionPhase {
    /** 실행 직후(client_release · 금고 복원 · 만료 토큰 갱신 중). */
    data object Launching : SessionPhase

    /**
     * 이 빌드가 서버 최소 빌드보다 낮다 — 스토어로 보낸다([com.yehsung.aingcheck.core.session.app.AppLinks.updateDestination]).
     * 〔판 10〕 서버 문지기가 거절해도(426 · `AING_UPDATE_REQUIRED`) 여기로 온다 — **로그아웃이 아니다**(금고 · 푸시 토큰 · 세션은 그대로).
     * [minBuild] 를 모르면(거절만 받음) null — 화면은 '필요한 빌드' 줄을 숨긴다. 재확인이 통과하면 스스로 풀린다(`SessionStore.recheckServerGate`).
     */
    data class NeedsUpdate(val minBuild: Long?) : SessionPhase

    data object SignedOut : SessionPhase

    data object SignedIn : SessionPhase

    /**
     * 단일 실행 가드를 다른 실행이 쥐고 있다 — **세션을 시작하지 않는다**(G §2-3 W2-a ⑦ · C§9-10: 두 실행이면 갱신 주체가 둘이 되어
     * refresh token 회전 경합 → 강제 로그아웃). Windows 몫이다. Android 는 프로세스가 하나라 가드가 늘 잡혀 이 단계가 오지 않는다.
     */
    data object AnotherInstanceRunning : SessionPhase
}

/**
 * 로그인한 사람의 최소 정보(Swift `MobileProfile`). 탭이 더 필요한 것은 각자 읽는다.
 *
 * 〔판 10 · WP-03〕 팀 칸 넷을 **내 그룹 목록 + 고른 그룹**으로 바꿨다(계약 §3-2 `team_mine` · checkcore-group-layer.md §4-2 `loadMyGroups`).
 * legacy 서버의 옛 길(memberships 끼워 읽기)도 같은 모양 한 줄로 접혀 들어온다. 고른 그룹은 지금 탭 · 순위 탭이 함께 쓴다(B안 — 칩 고르기 공유).
 * 옛 칸([teamID] · [teamName] · [teamGoalHours] · [teamRole])은 옮기는 동안 **고른 그룹에서 끌어낸 읽기 전용 값**이다(WP-06 · WP-10 이 걷어낸다).
 */
data class SessionProfile(
    val userID: String,
    val email: String?,
    /** 내 그룹(처음 든 그룹 먼저 — 서버 순서). 개인이면 빈 목록. */
    val groups: List<GroupSummary> = emptyList(),
    /** 고른 그룹(null = 개인 — 그룹이 없을 때만). 계정별로 기기에 남는다(A-10). */
    val selectedGroupID: String? = null,
    /** 내가 낸 대기 중 가입 요청(`team_mine.requests_out` — §13-7). legacy · 옛 길이면 빈 목록. */
    val requestsOut: List<GroupOutgoingRequest> = emptyList(),
    /** 〔판 14 · CONTRACT-GGL §3-3〕 내게 걸린 게임 막힘 합계(`team_mine.blocked_games`). 스위치 꺼짐 · legacy · 옛 길이면 빈 목록. */
    val blockedGames: List<GroupBlockedGame> = emptyList(),
    /** 이 세션에서 소속을 한 번이라도 읽었다(빈 목록이 '개인'인지 '아직 모름'인지 가른다). */
    val groupsLoaded: Boolean = false,
    /**
     * 마지막으로 적은 목록의 모드(`team_mine.mode` — 늘 app_bootstrap.mode 와 같다, §13-6 B. 옛 길 · 모름 = legacy).
     * 켜는 날 · 되돌리는 날의 모드 바뀜(옛 팀이 보관되고 새 그룹이 선다 — §6-3 S1)을 '그룹에서 나가게 됐어요'로 읽지 않으려고 쥔다.
     */
    val groupsMode: String? = null,
) {
    /**
     * 옮기는 동안의 옛 꼴(팀 하나) — 윈도우 동결 코드와 그 시험이 이 이름으로 만든다(DV-13 "컴파일만 지킨다"). 새 코드는 쓰지 않는다.
     * [teamID] 가 null 이면 '소속 없음을 확인함'(빈 목록 · 읽음)이다.
     */
    constructor(
        userID: String,
        email: String?,
        teamID: String?,
        teamName: String? = null,
        teamGoalHours: Long? = null,
        teamRole: String? = null,
    ) : this(
        userID = userID,
        email = email,
        groups = listOfNotNull(teamID?.let { GroupSummary(teamId = it, name = teamName, role = teamRole, weeklyGoalHours = teamGoalHours) }),
        selectedGroupID = teamID,
        groupsLoaded = true,
    )

    /** 고른 그룹 한 줄(개인 · 아직 모름이면 null). */
    val selectedGroup: GroupSummary? get() = selectedGroupID?.let { id -> groups.firstOrNull { it.teamId == id } }

    // ---- 옛 칸(읽기 전용 — 고른 그룹에서 끌어낸다. WP-06 · WP-10 이 걷어낸다) ----
    // 빈 칸은 판 9 옛 길(`membership(row)` — RpcCore)과 같은 기본값으로 채운다: 팀이 있는데 이름 · 목표 · 역할이 null 로 오면(legacy team_mine 의
    // 열 값이 비었을 때) 나 탭 팀 줄이 '팀 없음'으로 · 기록 목표 줄이 빠지는 식으로 판 9 와 달라지지 않게.

    val teamID: String? get() = selectedGroup?.teamId
    val teamName: String? get() = selectedGroup?.let { it.name ?: LEGACY_TEAM_NAME }
    val teamGoalHours: Long? get() = selectedGroup?.let { it.weeklyGoalHours ?: TeamWeeklyGoal.defaultGoalHours }
    val teamRole: String? get() = selectedGroup?.let { it.role ?: LEGACY_TEAM_ROLE }

    private companion object {
        /** 판 9 옛 길의 이름 기본값(`RpcCore.membership`). */
        const val LEGACY_TEAM_NAME = "팀"

        /** 판 9 옛 길의 역할 기본값(`RpcCore.membership`). */
        const val LEGACY_TEAM_ROLE = "member"
    }
}

/**
 * 고른 그룹이 새 목록에서 사라졌다(내보내짐 · 해산 · 나감 — 한 줄 알림 재료). 이름은 앞 목록에서 찾고, 모르면(실행 직후 — 기기 저장본은 id 만) null.
 * [replacementID] = 대신 고른 그룹(첫 그룹), null 이면 개인으로 돌아왔다.
 */
data class VanishedSelection(
    val teamID: String,
    val name: String?,
    val replacementID: String?,
    val replacementName: String?,
)

/** 소속 읽기([SessionStore.refreshProfile]) 한 번의 결과. */
sealed interface ProfileRefreshResult {
    /** 새 목록을 적었다. [vanished] 는 고른 그룹이 사라져 바꿨을 때만. */
    data class Applied(val vanished: VanishedSelection?) : ProfileRefreshResult

    /** 이번엔 모른다(일시 실패 · group 모드인데 함수 없음 · 모르는 status) — 앞 값을 그대로 둔다(깜박임 없음). */
    data object Failed : ProfileRefreshResult

    /** 적지 않았다(로그아웃 · 계정 바뀜 · 더 늦게 떠난 읽기가 먼저 적었다). */
    data object Skipped : ProfileRefreshResult
}

/**
 * 〔판 10〕 서버 문 재확인(`client_release` + `app_bootstrap`)을 부르는 이유(계약 §7-2 · checkcore-group-layer.md §2-3 "부르는 때").
 * 실행은 [SessionStore.launch] 가 직접 한다. [signedIn] 은 실행·로그인이 방금 client_release 를 거쳤으므로 app_bootstrap 만 묻는다.
 */
@Suppress("EnumEntryName")
enum class ServerGateRecheckReason { signedIn, foreground, periodic, appConfig, updateRequired }

/** 기기 등록을 부르는 이유(Swift `DeviceRegistrationReason`). 로그인 직후는 스로틀 무시, 포그라운드는 1시간 스로틀, 토큰이 바뀌면 즉시. */
@Suppress("EnumEntryName")
enum class DeviceRegistrationReason { signIn, foreground, pushTokenChanged }

/** 계정 삭제 한 번의 결과(Swift `MobileAccountDeletionOutcome`). 문장은 여기 없다(나 탭 문구가 고른다 — W2-c). */
sealed interface AccountDeletionOutcome {
    /** 서버가 지웠고 이 기기도 비웠다(로그인 화면). */
    data object Deleted : AccountDeletionOutcome

    /** 지우지 않았다 — 로그인 상태 그대로. */
    data class Failed(val reason: AccountDeletionFailure) : AccountDeletionOutcome
}

/** 계정 삭제가 멈춘 이유(Swift `MobileAccountDeletionFailure`). 원문 서버 예외는 싣지 않는다. */
sealed interface AccountDeletionFailure {
    /** 로그인 상태가 아니다(그 사이 로그아웃·치명 만료). */
    data object NotSignedIn : AccountDeletionFailure

    /** 이미 한 번 도는 중(재탭). */
    data object AlreadyRunning : AccountDeletionFailure

    data object PasswordRequired : AccountDeletionFailure

    /** 재인증에 쓸 이메일이 없다(없으면 지어내지 않는다). */
    data object EmailUnknown : AccountDeletionFailure

    /** 재인증 거절 — 비밀번호가 틀렸다. RPC 는 나가지 않았다. */
    data object WrongPassword : AccountDeletionFailure

    /** 재인증이 다른 이유로 거절됐다(맥과 같은 문장 — `AuthErrorRules.message`). RPC 는 나가지 않았다. */
    data class ReauthRejected(val message: String) : AccountDeletionFailure

    /** 네트워크 · 5xx · 429 · 취소. */
    data object Network : AccountDeletionFailure

    /** 서버에 `delete_my_account` 가 아직 없다(앱이 db push 보다 먼저 나간 창). */
    data object ServerNotReady : AccountDeletionFailure

    /** 서버가 거절했다(그 밖의 4xx). */
    data object Rejected : AccountDeletionFailure

    /**
     * 〔판 10 · WP-09 · WP-16〕 구글·애플로만 든 계정(`my_account.providers` 에 'email' 없음) — 비밀번호 재인증 대신 그 공급자로 다시 로그인해야 지울 수
     * 있다(애플은 삭제 직전 `account-delete-apple` 이 연결을 끊는다 — 계약 §3-1 ◇ · §13-1 #4·5). [SessionStore.deleteAccount] 가 요청 없이 돌려주고,
     * 화면은 [SessionStore.deleteSocialAccount] 로 간다.
     */
    data object SocialReauthRequired : AccountDeletionFailure

    /** 〔판 10 WP-16〕 재로그인 브라우저를 닫았다(아무것도 나가지 않았다). */
    data object SocialReauthCancelled : AccountDeletionFailure

    /** 〔판 10 WP-16〕 재로그인이 지금 계정과 다른 사람이었다 — 그 세션만 닫았다(어느 계정도 지우지 않았다). */
    data object SocialAccountMismatch : AccountDeletionFailure

    /**
     * 〔WP-20 다시 뽑기 3 · 안전〕 비밀번호 재인증이 지금 계정과 다른 계정을 가리켰다(저장된 메일이 다른 계정 것) — 재인증 세션만 닫았다(어느 계정도
     * 지우지 않았다). 맥 `AccountDeletionText.accountMismatch` 와 같은 자리.
     */
    data object AccountMismatch : AccountDeletionFailure
}

/** 〔판 10 WP-16〕 삭제 전 다시 확인할 길. */
sealed interface AccountDeletionMethod {
    /** 저장된 메일 + 비밀번호(판 9 그대로 — 로그인 수단을 모를 때도). */
    data object Password : AccountDeletionMethod

    /** 그 공급자로 브라우저에서 다시 로그인. [revokesApple] 이면 지우기 직전 애플 연결을 끊는다. */
    data class Social(val provider: SocialProvider, val revokesApple: Boolean) : AccountDeletionMethod
}

/** 실시간 선제·강제 갱신의 결과(Swift `Result<String, RealtimeRefreshFailure>`). */
sealed interface RealtimeRefreshResult {
    data class Refreshed(val accessToken: String) : RealtimeRefreshResult

    /**
     * 실패. [fatal] 이면 세션도 이미 만료시켰다. [stale] 이면 갱신을 띄운 세대가 끝났다 — 결과를 어디에도 반영하지 않는다(fatal 도 아니다).
     * 예전 iOS 는 stale 을 fatal 로 돌려줘 새 세션의 소켓을 내렸다(dbase-fix · 검증 V3).
     */
    data class Failed(val fatal: Boolean, val stale: Boolean = false) : RealtimeRefreshResult {
        companion object {
            val Stale: Failed = Failed(fatal = false, stale = true)
        }
    }
}

/**
 * 세션 화면 문구(Swift `MobileSessionText`). 맥·iOS 와 뜻이 같은 것은 같은 글자다. 업데이트 화면만 플랫폼마다 다르다(Android 새 문구).
 */
object SessionText {
    const val missingCredentials: String = "이메일과 비밀번호를 입력해 주세요"
    const val signInFailed: String = "로그인 실패"
    const val signInAgain: String = "다시 로그인 필요"

    /** 〔판 14 · A45〕 다른 기기의 '로그인한 기기'에서 이 기기를 뺐다(등록 응답 `reason: device_removed`). */
    const val deviceRemovedElsewhere: String = "다른 기기에서 이 기기를 뺐어요"

    /** 〔판 14 · A45〕 서버가 이 로그인이 이미 끝났다고 했다(`session_ended` — 비밀번호 바꿈 · 다른 곳에서 끊김 등). */
    const val sessionEnded: String = "로그인이 끝났어요. 다시 로그인해 주세요."

    /** 탭 공용 연결 안내(Swift `MobileLoadText.checkConnection` 과 같은 글자 — 로그인·가입·재설정·팀 칸이 이 한 곳을 쓴다). */
    const val network: String = "연결을 확인하고 다시 시도해 주세요"

    /** 로그인 화면 맨 아래 두 길. */
    const val signUpPrompt: String = "계정이 없나요?"
    const val signUpAction: String = "가입하기"
    const val forgotPassword: String = "비밀번호를 잊었어요"

    const val updateTitle: String = "새 버전이 필요해요"

    /** Windows: 다른 실행이 이미 있다(단일 실행 가드). */
    const val anotherInstanceRunning: String = "아잉체크가 이미 실행 중이에요"

    /** 업데이트 화면 본문 — iOS "App Store 에서 …" 자리를 플랫폼 스토어로. */
    fun updateBody(platform: ClientPlatform): String = when (platform) {
        ClientPlatform.ANDROID -> "이 버전은 더 이상 서버와 맞지 않아요. Play 스토어에서 최신 버전으로 업데이트해 주세요."
        ClientPlatform.WINDOWS -> "이 버전은 더 이상 서버와 맞지 않아요. 최신 버전을 설치해 주세요."
    }

    /** 업데이트 버튼 글자. 목적지가 없으면(Windows 보류) 버튼도 없다. */
    fun updateButton(platform: ClientPlatform): String? = when (platform) {
        ClientPlatform.ANDROID -> "Play 스토어 열기"
        ClientPlatform.WINDOWS -> null
    }
}

/**
 * 〔판 14 · B49〕 제보 진단 '알림 기기' 재료 — 토큰 **값**은 담지 않는다(있음 · 없음만). [registeredAt] 은 지금 계정 · 판 · 토큰으로
 * 서버에 등록된 시각(서명이 지금과 다르면 null — 토큰이 바뀐 뒤 아직 못 보냈다 등).
 */
data class DeviceRegistrationStatus(val hasToken: Boolean, val registeredAt: SwiftDate?)
