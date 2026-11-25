// 계약: server-contract.md §3-1(my_account.providers · delete_my_account · Edge account-delete-apple) · §13-1 #4·#5 · WBS WP-16(계정 삭제 소셜 갈래 — WP-09 이어서)
// 〔판 10 WP-16〕 나 탭 계정 삭제의 구글·애플 갈래. 삭제 화면이 열리면 다시 확인할 길을 읽고([loadAccountDeletionMethod]), 소셜만 계정이면
// 비밀번호 칸 대신 '그 공급자로 다시 로그인' 한 줄을 보이고 [영구 삭제] 하나로 재로그인 → 삭제를 한다([deleteSocialAccount]).
// 순서(재로그인 → 같은 사람 → 사진 둘 → 애플 연결 끊기(최선 노력 — 막지 않음) → delete_my_account → 로컬 정리)는 세션 스토어가 지킨다 — 나 탭은 문구와 깃발만.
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

/** 삭제 화면이 열릴 때(Android 경로만 — 데스크톱은 판 9 그대로 비밀번호). 늦은 답은 세션이 버린다(로그아웃 · 계정 바뀜 → 비밀번호). */
suspend fun MeStore.loadAccountDeletionMethod() {
    if (!context.sessionStore.isSignedIn) return
    accountDeletionMethod = context.sessionStore.loadAccountDeletionMethod()
}

/**
 * 구글·애플로만 든 계정의 영구 삭제(재로그인 → 세션 스토어 deleteSocialAccount). 성공하면 true, 아니면 로그인 상태 그대로 + 이유 한 줄
 * (브라우저를 닫음 · 다른 계정 · 서버 거절). [reauthenticate] 는 앱의 소셜 로그인 스토어(SocialSignInStore.reauthenticate).
 */
suspend fun MeStore.deleteSocialAccount(reauthenticate: suspend (SocialProvider) -> SocialReauthOutcome): Boolean {
    if (!context.sessionStore.isSignedIn || isDeletingAccount || !accountDeletionIsSocial) return false
    isDeletingAccount = true
    accountDeletionNotice = null
    val deletingUserID = context.sessionStore.session?.userID
    return when (val outcome = context.sessionStore.deleteSocialAccount(reauthenticate)) {
        AccountDeletionOutcome.Deleted -> {
            deletingUserID?.let { GamesMiniGameHub.forgetPendingSubmits(it, context.sessionStore.prefs) }
            true
        }
        is AccountDeletionOutcome.Failed -> {
            isDeletingAccount = false
            accountDeletionNotice = MeText.deleteAccountFailure(outcome.reason)
            accountDeletionMethod = context.sessionStore.accountDeletionMethod
            false
        }
    }
}
