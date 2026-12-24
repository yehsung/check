// 원본: Sources/CheckMobileKit/Me/MeStoreSettings.swift @ 1b8260d (화면 모드 `context.appearance` 는 기기 설정이라 ui 테마 쪽 — W3-b)
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMiniGamePublic
import com.yehsung.aingcheck.core.net.fetchMyInviteCode
import com.yehsung.aingcheck.core.net.fetchTokenUsageSettings
import com.yehsung.aingcheck.core.net.updateMiniGamePublic
import com.yehsung.aingcheck.core.net.updateTokenUsagePublic
import com.yehsung.aingcheck.core.session.AccountDeletionFailure
import com.yehsung.aingcheck.core.session.AccountDeletionOutcome
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub
import com.yehsung.aingcheck.core.stores.rankings.RankSwitchesStore
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope

// 설정: 공개 설정 2개(profiles 자기 행 PATCH — token_usage_public · minigame_public) · 알림(푸시 코디네이터 — W2-f) · 팀 코드 ·
// 로그아웃(세션) · 계정 삭제(세션) · 버전. 공개 토글은 맥과 같은 **낙관 반영 → 실패 시 원복**이다. 공개 설정 GET 에 딸려 오는 focus_mode 는
// 읽고 버린다 — 〔판 10 · WP-17〕 '집중 모드' 스위치의 값 · 저장은 메시지 스토어 한 곳(`myFocusMode` · `set_focus_mode` — PATCH 는 여전히 금지 호출)이다.
//
// 〔판 10 · WP-10〕 순위 공개 스위치(계약 §1-8 · §3-1 set_rank_visibility · §13-7 · WBS WP-10 '설정 스위치'): group 이면 판마다 둘 + 대결 한 쌍.
//  · '내 그룹 순위에 보이기'(토큰 · 미니게임) = 지금 PATCH `{token_usage_public}` · `{minigame_public}` 그대로(지금 값 승계 — 같은 칸이다).
//  · '전체 순위 공개'(토큰 · 미니게임 — 처음 꺼짐) · 대결 한 쌍 = **`set_rank_visibility` 만**(PATCH 금지 · 새 칸 이름을 select 문자열에 넣지 않는다).
//  · legacy 는 판 9 그대로 두 스위치만(전체 · 대결은 legacy 순위에 효과가 없다 — §13-6 A).
//  · group 에서는 옛 `my_team_invite_code` 를 부르지 않는다(켜는 날 S7 회수 — 금지 그물). 팀 코드 칸은 고른 그룹의 `team_mine.invite.code`.

fun MeStore.settingsDidAppear() {
    if (!context.sessionStore.isSignedIn) return
    launch { loadSettings() }
    // 〔판 14 · A45〕 '로그인한 기기' 줄을 세울지(받은 적이 있고 서버에 함수가 있을 때) · 개수.
    launch { loadSignedInDevices() }
    // 〔판 10〕 전체 · 대결 스위치의 지금 값(my_account.rank). legacy 는 부르지 않는다(판 9 와 같은 호출).
    if (showsRankSwitchPairs) rankSwitches?.refreshIfStale()
}

fun MeStore.settingsDidDisappear() {
    settingsNotice = null
    context.meLinks.clearPushPrefsNotice()
}

/**
 * 공개 설정 두 칸 + 팀 코드. 셋은 독립 실패다. 공개 설정은 **떠날 때 찍은 표**가 그대로일 때만 스위치에 옮긴다. 실패는 칸마다 깃발로 남겨
 * 화면이 '불러오는 중…'·죽은 스위치에 머물지 않고 원인과 [다시 시도]를 말한다.
 */
suspend fun MeStore.loadSettings() {
    if (!context.sessionStore.isSignedIn) return
    val serial = nextSerial("settings")
    val generation = context.generation
    val service = context.service
    isLoadingSettings = true
    tokenUsagePublicLoadFailed = false
    miniGamePublicLoadFailed = false
    inviteCodeLoadFailed = false
    try {
        val tokenStamp = privacyReadStamp("token")
        val token = attempt { s -> service.fetchTokenUsageSettings(s.accessToken, s.userID) }
        if (generation != context.generation || !isCurrent("settings", serial)) return
        token.fold(
            onSuccess = { value ->
                if (canApplyPrivacyRead("token", tokenStamp)) {
                    tokenUsagePublic = value.isPublic
                    tokenUsagePublicLoaded = true
                }
            },
            onFailure = { e ->
                if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
                tokenUsagePublicLoadFailed = true
            },
        )

        val miniGameStamp = privacyReadStamp("minigame")
        val miniGame = attempt { s -> service.fetchMiniGamePublic(s.accessToken, s.userID) }
        if (generation != context.generation || !isCurrent("settings", serial)) return
        miniGame.fold(
            onSuccess = { value ->
                if (canApplyPrivacyRead("minigame", miniGameStamp)) {
                    // 칼럼·행이 없으면 null → 공개로 본다.
                    miniGamePublic = value ?: true
                    miniGamePublicLoaded = true
                }
            },
            onFailure = { e ->
                if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
                miniGamePublicLoadFailed = true
            },
        )

        // 〔다음 판 · 대표 #d_mUEj7m41SJlX〕 도는 서버 문 재확인이 있으면 끝난 뒤 길을 고른다(낡은 legacy 저장본으로 회수된 옛 함수를 부르지 않게 — 지금 탭과 같은 경합).
        context.sessionStore.pendingServerGateCheck?.join()
        if (generation != context.generation || !isCurrent("settings", serial)) return
        // 〔판 10〕 group 이면 옛 함수(my_team_invite_code — S7 회수)를 부르지 않고 고른 그룹의 초대 코드(team_mine)를 쓴다.
        if (context.serverGate.state.isGroupMode) {
            inviteCode = context.sessionStore.profile?.selectedGroup?.invite?.code
            inviteCodeLoaded = true
            return
        }
        val code = attempt { s -> service.fetchMyInviteCode(s.accessToken) }
        if (generation != context.generation || !isCurrent("settings", serial)) return
        code.fold(
            onSuccess = { value ->
                inviteCode = value
                inviteCodeLoaded = true
            },
            onFailure = { e ->
                if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
                inviteCodeLoadFailed = true
            },
        )
    } finally {
        if (isCurrent("settings", serial)) isLoadingSettings = false
    }
}

/** 공개 설정을 **아직 한 번도** 못 읽었고 마지막 조회가 실패했다. */
val MeStore.privacyLoadFailed: Boolean
    get() = (tokenUsagePublicLoadFailed && !tokenUsagePublicLoaded) || (miniGamePublicLoadFailed && !miniGamePublicLoaded)

val MeStore.inviteCodeFailed: Boolean get() = inviteCodeLoadFailed && !inviteCodeLoaded

/** [다시 시도] — 떠 있는 조회가 있으면 새로 내지 않는다. 누르는 즉시 '불러오는 중'으로 바꿔 연타가 요청을 겹치지 않게 한다. */
fun MeStore.retrySettings() {
    if (!context.sessionStore.isSignedIn || isLoadingSettings) return
    isLoadingSettings = true
    launch { loadSettings() }
}

// MARK: 공개 설정

fun MeStore.setTokenUsagePublic(isPublic: Boolean) {
    if (tokenUsagePublic == isPublic || !context.sessionStore.isSignedIn) return
    val previous = tokenUsagePublic
    tokenUsagePublic = isPublic
    tokenUsagePublicLoaded = true
    settingsNotice = null
    val generation = context.generation
    val service = context.service
    val serial = nextSerial("privacy.token")
    launch {
        try {
            context.withSessionRetry { s -> service.updateTokenUsagePublic(s.accessToken, s.userID, isPublic) }
            if (generation == context.generation) {
                context.meLinks.noteTokenUsagePublic(isPublic)
                rankSwitches?.noteSaved(RankBoardKind.token, RankScope.group, isPublic)
            }
        } catch (e: Throwable) {
            if (generation == context.generation && isCurrent("privacy.token", serial) &&
                AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled
            ) {
                tokenUsagePublic = previous
                settingsNotice = MeText.privacySaveFailed
            }
        }
        if (isCurrent("privacy.token", serial)) savingPrivacyKeys.remove("token")
    }
    savingPrivacyKeys.add("token")
}

fun MeStore.setMiniGamePublic(isPublic: Boolean) {
    if (miniGamePublic == isPublic || !context.sessionStore.isSignedIn) return
    val previous = miniGamePublic
    miniGamePublic = isPublic
    miniGamePublicLoaded = true
    settingsNotice = null
    val generation = context.generation
    val service = context.service
    val serial = nextSerial("privacy.minigame")
    launch {
        try {
            context.withSessionRetry { s -> service.updateMiniGamePublic(s.accessToken, s.userID, isPublic) }
            if (generation == context.generation) rankSwitches?.noteSaved(RankBoardKind.minigame, RankScope.group, isPublic)
        } catch (e: Throwable) {
            if (generation == context.generation && isCurrent("privacy.minigame", serial) &&
                AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled
            ) {
                miniGamePublic = previous
                settingsNotice = MeText.privacySaveFailed
            }
        }
        if (isCurrent("privacy.minigame", serial)) savingPrivacyKeys.remove("minigame")
    }
    savingPrivacyKeys.add("minigame")
}

// MARK: 〔판 10 · WP-10〕 순위 공개 스위치

/** 순위 스위치 한 벌(순위 탭 스토어 것 — 조립이 없으면 null). */
val MeStore.rankSwitches: RankSwitchesStore? get() = context.meLinks.rankSwitches

/** group 의 순위 공개 절을 그리는가(그룹 화면 문). 닫히면 판 9 두 스위치 그대로. */
val MeStore.showsRankSwitchPairs: Boolean get() = context.serverGate.groupsOpen

/** '전체 순위 공개' 스위치(토큰 · 미니게임 · 대결)를 그리는가 — 전체 순위 문 + 스위치 한 벌이 있고 서버에 함수가 있을 때. */
val MeStore.showsGlobalRankSwitches: Boolean
    get() = context.serverGate.globalRankOpen && rankSwitches?.unavailable == false

/** 대결 '내 그룹 순위에 보이기' 스위치를 그리는가(그룹 화면 문 + 스위치 한 벌). */
val MeStore.showsDuelGroupSwitch: Boolean
    get() = showsRankSwitchPairs && rankSwitches?.unavailable == false

/**
 * 스위치 하나의 지금 값(모르면 null — 화면은 끈 채 잠근다). 토큰 · 미니게임 그룹 쪽은 profiles GET(지금 값 승계), 나머지는 `my_account.rank`.
 */
fun MeStore.rankSwitchValue(board: String, scope: String): Boolean? = when {
    board == RankBoardKind.token && scope == RankScope.group -> if (tokenUsagePublicLoaded) tokenUsagePublic else null
    board == RankBoardKind.minigame && scope == RankScope.group -> if (miniGamePublicLoaded) miniGamePublic else null
    else -> rankSwitches?.value(board, scope)
}

/** 저장 중인가(그 칸 스위치를 잠근다). */
fun MeStore.isSavingRankSwitch(board: String, scope: String): Boolean = when {
    board == RankBoardKind.token && scope == RankScope.group -> isSavingPrivacy("token")
    board == RankBoardKind.minigame && scope == RankScope.group -> isSavingPrivacy("minigame")
    else -> rankSwitches?.isSaving(board, scope) == true
}

/**
 * 스위치 여섯의 저장 길 한 곳: 토큰 · 미니게임 **그룹 쪽은 지금 PATCH**(`{token_usage_public}` · `{minigame_public}`), 그 밖 넷(토큰 · 미니게임 전체 ·
 * 대결 그룹 · 대결 전체)은 **`set_rank_visibility` 만**. 값이 같으면 아무것도 보내지 않는다.
 */
fun MeStore.setRankSwitch(board: String, scope: String, on: Boolean) {
    when {
        board == RankBoardKind.token && scope == RankScope.group -> setTokenUsagePublic(on)
        board == RankBoardKind.minigame && scope == RankScope.group -> setMiniGamePublic(on)
        else -> {
            val switches = rankSwitches ?: return
            if (!context.sessionStore.isSignedIn || switches.value(board, scope) == on || switches.isSaving(board, scope)) return
            settingsNotice = null
            switches.save(board, scope, on)
        }
    }
}

// MARK: 계정

suspend fun MeStore.signOut() {
    if (!context.sessionStore.isSignedIn || isSigningOut) return
    // 〔권고안 ③〕 계정 삭제 다시 확인(구글 · 애플 창)이 떠 있으면 먼저 그만두게 한다 — 로그아웃은 늘 동작한다(그만둠 = 지우지 않음).
    cancelAccountDeletionReauth()
    isSigningOut = true
    // 〔판 20〕 부르는 작업이 거둬져도(판 나가기 답을 기다리는 동안 화면이 닫힘) 깃발은 내린다 — 남으면 '로그아웃 중'에서 앱을 껐다 켜야 풀린다.
    try {
        val generation = context.sessionStore.sessionGeneration
        context.meLinks.leaveLiveMatchBeforeSignOut()
        // 그 2초 사이 다른 길(강제 로그아웃)이 이미 세션을 바꿨으면 두 번 내리지 않는다.
        if (context.sessionStore.sessionGeneration != generation) return
        context.sessionStore.signOut()
    } finally {
        isSigningOut = false
    }
}

/**
 * [영구 삭제] 를 누를 수 있는가 — 비밀번호를 쳤고(〔판 10 WP-16〕 구글·애플로만 든 계정은 비밀번호 없이 — 누르면 재로그인) · 도는 중이 아니고 · 로그인 상태 ·
 * 〔11-27〕 다시 확인할 길을 읽는 중이 아니다([MeStore.accountDeletionMethodLoading] — 읽기 전에는 어느 길인지 모른다).
 */
val MeStore.canDeleteAccount: Boolean
    get() = (accountDeletionPassword.isNotEmpty() || accountDeletionIsSocial) && !isDeletingAccount && !accountDeletionMethodLoading &&
        context.sessionStore.isSignedIn

/**
 * 영구 삭제. 재인증 → RPC → 로컬 정리는 전부 세션 스토어가 한다 — 나 탭은 문구와 깃발만. 성공하면 true, 실패하면 로그인 상태 그대로 + 이유 한 줄.
 */
suspend fun MeStore.deleteAccount(): Boolean {
    if (!context.sessionStore.isSignedIn || isDeletingAccount) return false
    val password = accountDeletionPassword
    if (password.isEmpty()) {
        accountDeletionNotice = MeText.deleteAccountFailure(AccountDeletionFailure.PasswordRequired)
        return false
    }
    isDeletingAccount = true
    accountDeletionNotice = null
    // 아잉 큐브 판·방은 여기서 나가지 않는다 — 서버 `delete_my_account` 가 같은 트랜잭션에서 기권·방 정리를 한다(`rummy_leave` 를 먼저 보내면 삭제가 실패해도 기권이 안 되돌아간다).
    // 세션이 비기 전에 쥔다 — 지운 계정의 점수 인편·임시 항목을 기기에 남기지 않는다(Swift MobileSessionStore.swift:350 @ ios-next-score).
    val deletingUserID = context.sessionStore.session?.userID
    var deleted = false
    // 〔판 20〕 소셜 길([deleteSocialAccount])과 같다 — 부르는 작업이 거둬져도 깃발은 내린다(남으면 ✕ · 뒤로 · [영구 삭제]가 모두 잠긴 채 갇힌다).
    try {
        return when (val outcome = context.sessionStore.deleteAccount(password)) {
            AccountDeletionOutcome.Deleted -> {
                deleted = true
                deletingUserID?.let { GamesMiniGameHub.forgetPendingSubmits(it, context.sessionStore.prefs) }
                true
            }
            is AccountDeletionOutcome.Failed -> {
                accountDeletionNotice = MeText.deleteAccountFailure(outcome.reason)
                // 〔판 10 WP-16〕 소셜만 계정이었다 — 화면을 재로그인 길로 바꾼다(세션이 고른 길).
                accountDeletionMethod = context.sessionStore.accountDeletionMethod
                false
            }
        }
    } finally {
        if (!deleted) isDeletingAccount = false
    }
}

/** 시트가 닫혔다 — 비밀번호와 실패 문구를 비운다. */
fun MeStore.accountDeletionDidDisappear() {
    accountDeletionPassword = ""
    accountDeletionNotice = null
}

val MeStore.versionLine: String get() = MeText.versionLine(context.appInfo)
