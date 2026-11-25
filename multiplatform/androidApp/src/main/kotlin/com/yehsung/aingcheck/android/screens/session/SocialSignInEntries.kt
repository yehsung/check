// 계약: server-contract.md §13-5 · §13-6 M · 인계 android-social-login-handoff.md §2 · WBS WP-16
// 〔판 10 WP-16〕 구글·애플 로그인 스토어(앱에 하나 — AppContainer)를 화면 진입 함수로 잇는 자리. 조립 셸(AingShell)이 [LocalSocialSignIn] 으로 내려
// 로그인 · 가입 · 계정 삭제 진입 함수가 NavGraph 를 고치지 않고 같은 스토어를 받는다. 셸 시험(자리표시 셸)은 null → 단추 꺼짐(지금 그대로).
package com.yehsung.aingcheck.android.screens.session

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.session.social.SocialSignInStore
import com.yehsung.aingcheck.ui.screens.session.SocialSignInActions

/** 앱의 소셜 로그인 스토어(없으면 소셜 로그인을 잇지 않은 조립). */
val LocalSocialSignIn = staticCompositionLocalOf<SocialSignInStore?> { null }

/** 단추 둘이 할 일: 누르면 그 공급자로 브라우저 로그인. 코드를 세션으로 바꾸는 동안만 끈다(스토어 판정). */
@Composable
fun rememberSocialSignInActions(store: SocialSignInStore? = LocalSocialSignIn.current): SocialSignInActions {
    if (store == null) return SocialSignInActions.None
    val phase by store.phaseFlow.collectAsState()
    return SocialSignInActions(
        google = { store.start(SocialProvider.GOOGLE) },
        apple = { store.start(SocialProvider.APPLE) },
        isBusy = phase == SocialSignInStore.Phase.exchanging,
    )
}

/** 소셜 로그인 한 줄(브라우저 없음 · 공급자 거절 · 교환 실패). */
@Composable
fun rememberSocialSignInNotice(store: SocialSignInStore? = LocalSocialSignIn.current): String? {
    if (store == null) return null
    val notice by store.noticeFlow.collectAsState()
    return notice
}
