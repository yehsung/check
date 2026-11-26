// 계약: server-contract.md §3-1(my_account.providers · delete_my_account · Edge account-delete-apple) · §13-1 #4·#5 · WBS WP-16(계정 삭제 소셜 갈래 — WP-09 이어서)
// 〔판 10 WP-16〕 나 탭 계정 삭제의 구글·애플 갈래. 삭제 화면이 열리면 다시 확인할 길을 읽고([loadAccountDeletionMethod]), 소셜만 계정이면
// 비밀번호 칸 대신 '그 공급자로 다시 로그인' 한 줄을 보이고 [영구 삭제] 하나로 재로그인 → 삭제를 한다([deleteSocialAccount]).
// 순서(재로그인 → 같은 사람 → 사진 둘 → 애플 연결 끊기(최선 노력 — 막지 않음) → delete_my_account → 로컬 정리)는 세션 스토어가 지킨다 — 나 탭은 문구와 깃발만.
// 〔권고안 social-reauth-delete-limits.md ③ · 아이폰 31765aef〕 다시 확인은 언제든 그만둘 수 있다: 도는 동안([isReauthenticatingForDeletion]) 화면 ✕ · 뒤로는
// 잠기지 않고 [cancelAccountDeletionReauth] 로 그만둔다(그만둠 = 지우지 않음). 서버에 지우기를 보내는 몇 초만 잠근다([accountDeletionLocksClose]).
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.session.AccountDeletionMethod
import com.yehsung.aingcheck.core.session.AccountDeletionOutcome
import com.yehsung.aingcheck.core.session.social.SocialReauthOutcome
import com.yehsung.aingcheck.core.session.social.SocialText
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub

/** 소셜만 계정이라 비밀번호 없이 재로그인으로 지우는가. */
val MeStore.accountDeletionIsSocial: Boolean get() = accountDeletionMethod is AccountDeletionMethod.Social

/** 소셜 갈래의 본인 확인 줄(비밀번호 칸 자리). 비밀번호 길이면 null. */
val MeStore.accountDeletionSocialHelp: String?
    get() = (accountDeletionMethod as? AccountDeletionMethod.Social)?.let { MeText.deleteAccountSocialHelp(SocialText.providerName(it.provider)) }

/**
 * 삭제 화면이 열릴 때(Android 경로만 — 데스크톱은 판 9 그대로 비밀번호). 늦은 답은 세션이 버린다(로그아웃 · 계정 바뀜 → 비밀번호).
 * 읽는 동안 [MeStore.accountDeletionMethodLoading] 이 서 있다(화면은 비밀번호 칸 대신 '불러오는 중' · [영구 삭제] 꺼짐). 실패면 세션이 지금처럼 JWT → 비밀번호로 고른다.
 */
suspend fun MeStore.loadAccountDeletionMethod() {
    if (!context.sessionStore.isSignedIn) return
    accountDeletionMethodLoading = true
    try {
        accountDeletionMethod = context.sessionStore.loadAccountDeletionMethod()
    } finally {
        accountDeletionMethodLoading = false
    }
}

/** 화면 ✕ · 뒤로를 잠글까 — 서버에 지우기를 보내는 몇 초만. 다시 확인이 도는 동안은 풀어 둔다(누르면 [cancelAccountDeletionReauth] 뒤 닫기). */
val MeStore.accountDeletionLocksClose: Boolean get() = isDeletingAccount && !isReauthenticatingForDeletion

/**
 * 〔권고안 ③ · 아이폰 `cancelAccountDeletionReauth`〕 도는 다시 확인을 그만두게 한다 — 흐름은 '다시 로그인을 마치지 않아 계정을 지우지 않았어요'로 끝난다
 * (화면을 닫으며 부르면 그 한 줄은 닫힘이 비운다). 다시 확인이 아니면(비밀번호 길 · 서버 단계 · 아무것도 없음) 아무 일도 없다.
 */
fun MeStore.cancelAccountDeletionReauth() {
    if (!isReauthenticatingForDeletion) return
    accountDeletionReauthCancel?.invoke()
}

/**
 * 구글·애플로만 든 계정의 영구 삭제(재로그인 → 세션 스토어 deleteSocialAccount). 성공하면 true, 아니면 로그인 상태 그대로 + 이유 한 줄
 * (브라우저를 닫음 · 다른 계정 · 서버 거절). [reauthenticate] 는 앱의 소셜 로그인 스토어(SocialSignInStore.reauthenticate), [cancelReauth] 는 그 스토어의
 * `cancelReauth`(화면 ✕ · 뒤로 · 로그아웃이 [cancelAccountDeletionReauth] 로 부른다).
 * 부르는 작업이 취소돼도(화면이 닫혀 그 범위가 거둬짐) 깃발은 내린다 — 남으면 다음에 연 삭제 화면의 [영구 삭제] 가 영영 꺼진다.
 */
suspend fun MeStore.deleteSocialAccount(
    reauthenticate: suspend (SocialProvider) -> SocialReauthOutcome,
    cancelReauth: () -> Unit = {},
): Boolean {
    if (!context.sessionStore.isSignedIn || isDeletingAccount || !accountDeletionIsSocial) return false
    isDeletingAccount = true
    accountDeletionNotice = null
    val deletingUserID = context.sessionStore.session?.userID
    var deleted = false
    try {
        val outcome = context.sessionStore.deleteSocialAccount { provider ->
            // 창이 떠 있는(잠금 확인 · 교환 포함) 동안만 ✕ · 뒤로를 풀어 둔다. 다시 확인이 끝나면 서버 단계(몇 초)는 지금처럼 잠근다.
            accountDeletionReauthCancel = cancelReauth
            isReauthenticatingForDeletion = true
            try {
                reauthenticate(provider)
            } finally {
                isReauthenticatingForDeletion = false
                if (accountDeletionReauthCancel === cancelReauth) accountDeletionReauthCancel = null
            }
        }
        return when (outcome) {
            AccountDeletionOutcome.Deleted -> {
                deleted = true
                deletingUserID?.let { GamesMiniGameHub.forgetPendingSubmits(it, context.sessionStore.prefs) }
                true
            }
            is AccountDeletionOutcome.Failed -> {
                accountDeletionNotice = MeText.deleteAccountFailure(outcome.reason)
                accountDeletionMethod = context.sessionStore.accountDeletionMethod
                false
            }
        }
    } finally {
        if (!deleted) isDeletingAccount = false
    }
}
