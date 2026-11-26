// 원본: Sources/CheckMobileKit/Me/MeAccountDeletionView.swift @ 3bd04bd (confirm → store.deleteAccount)
// 원본: Sources/CheckMobileKit/Session/MobileSessionStore.swift:304-345 @ 3bd04bd (삭제 순서 — 재인증 → 사진 → delete_my_account → 로컬 정리)
//
// 계정 삭제의 Android 경로(④ — 6차 int-h unresolved '[착수 W3-b] 계정 삭제 Android 경로'). 순서가 계약이다:
//  1~4. 세션 스토어(W2-a deleteAccount): 비밀번호 재인증(signIn) → 사진 지우기(실패 무시) → `delete_my_account`(재인증 토큰) → 로컬 정리(금고 토큰 ·
//       사용자 칸 · 세션 고리 onLocalUserDataCleared — 위젯 스냅숏 비우기는 그 고리에 붙는 W2-f 몫). 실패면 **로그인 상태 그대로** 이유 한 줄.
//  5. 성공했을 때만 이 기기의 Android 흔적을 지운다(AndroidAccountCleanup — 아래 순서):
//     ① 알림 서랍의 남은 알림 전부 내리기(지운 계정의 메시지 본문·보낸 사람이 서랍에 남지 않게)
//     ② FCM 토큰 지우기(서버 행은 cascade 로 이미 없다 — 같은 토큰이 다음 계정에 그대로 옮겨 가지 않게. W2-f 푸시 몫이 꽂는다)
//     ③ 위젯 넷 다시 그리기(스냅숏이 비었으니 로그인 안내로)
//     로그인 화면으로 가는 일은 세션 단계(SignedOut)가 한다 — 셸이 SessionNavHost 로 바꾼다.
// 실패한 삭제는 5 를 하지 않는다(로그인 상태 그대로 — 알림·토큰·위젯을 건드리면 살아 있는 계정의 알림이 끊긴다).
// 〔판 10 WP-16〕 구글·애플로만 든 계정(삭제 화면이 연 때 읽은 `my_account.providers` 에 'email' 없음)은 1 이 비밀번호 대신 그 공급자 재로그인이다
//   (소셜 로그인 스토어 reauthenticate — 브라우저) → 같은 사람 → 애플이면 `account-delete-apple` → 2~4 그대로(세션 스토어 deleteSocialAccount). 5 는 같다.
//   〔11-27 · 대표 #d_HTFKRoLs8AMI · #d_AA6lS3Yjfs7e〕 다시 확인 창은 저장된 로그인을 쓰지 않는 창(Ephemeral Custom Tab) → 안 되면 기기 잠금 한 번 뒤
//   일반 브라우저(AndroidSocialReauthWindow) · 다른 계정이면 그 세션으로 discard_reauth_account → 그 세션만 닫음 · 언제든 그만둠(cancelReauth).
package com.yehsung.aingcheck.android.screens.account

import android.content.Context
import androidx.core.app.NotificationManagerCompat
import com.yehsung.aingcheck.android.widget.AingWidgetUpdater
import com.yehsung.aingcheck.core.session.social.SocialSignInStore
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.accountDeletionIsSocial
import com.yehsung.aingcheck.core.stores.me.deleteAccount
import com.yehsung.aingcheck.core.stores.me.deleteSocialAccount

/** 삭제가 끝난 뒤 이 기기에서 할 일(순서 그대로 부른다). */
interface AndroidAccountCleanup {
    /** ① 알림 서랍 비우기. */
    fun cancelNotifications()

    /** ② FCM 토큰 지우기(W2-f 푸시 몫 — FirebaseMessaging.deleteToken). 실패는 삼킨다(다음 로그인이 토큰을 옮긴다). */
    suspend fun deletePushToken()

    /** ③ 위젯 다시 그리기. */
    suspend fun refreshWidgets()
}

/** Android 기본 구현. [deletePushToken] 은 조립이 W2-f 푸시 조정자의 토큰 지우기를 꽂는다(Firebase 를 초기화하지 않는 변형은 아무것도 안 한다). */
class DefaultAndroidAccountCleanup(
    private val context: Context,
    private val pushTokenDeleter: suspend () -> Unit = {},
) : AndroidAccountCleanup {
    override fun cancelNotifications() = NotificationManagerCompat.from(context).cancelAll()

    override suspend fun deletePushToken() {
        try {
            pushTokenDeleter()
        } catch (error: Throwable) {
            if (error is kotlinx.coroutines.CancellationException) throw error
        }
    }

    override suspend fun refreshWidgets() = AingWidgetUpdater.updateAll(context)
}

/**
 * [영구 삭제] 한 번. 화면(AccountDeletionScreen)의 onDelete 가 이것을 띄운다 — 삭제로 가는 길은 이것 하나.
 * [social] 은 앱의 소셜 로그인 스토어(구글·애플로만 든 계정의 재로그인). null 이면 소셜 갈래가 없다(비밀번호 길만 — 판 9 그대로).
 */
class AccountDeletionFlow(
    private val store: MeStore,
    private val cleanup: AndroidAccountCleanup,
    private val social: SocialSignInStore? = null,
) {
    /** 지웠으면 true(이 기기 정리까지 끝났다), 아니면 false(로그인 상태 그대로 — 이유는 store.accountDeletionNotice). */
    suspend fun run(): Boolean {
        val reauth = social
        val deleted = if (store.accountDeletionIsSocial && reauth != null) {
            // 그만두기 길(삭제 화면 ✕ · 뒤로 · 로그아웃 → MeStore.cancelAccountDeletionReauth)도 같은 스토어로 잇는다.
            store.deleteSocialAccount(reauth::reauthenticate, reauth::cancelReauth)
        } else {
            store.deleteAccount()
        }
        if (!deleted) return false
        cleanup.cancelNotifications()
        cleanup.deletePushToken()
        cleanup.refreshWidgets()
        return true
    }
}
