// 계약: server-contract.md §13-5(새 가입은 구글·애플로만 — 켜는 날부터) · §13-6 M(안드로이드 = 브라우저 PKCE, 복귀 aingcheck://auth/callback) · WBS WP-04 · WP-16
//
// 〔판 10 WP-04 · WP-16〕 구글·애플 단추 둘(가입 화면 · 로그인 화면 공용). 이 파일은 단추 모양과 켜짐 규칙만 둔다 — 로그인 한 번
// (브라우저 PKCE → `/auth/v1/token?grant_type=pkce` → adoptSignedInSession)은 세션 층 SocialSignInStore 가 하고, Android 셸이 그 두 동작을
// [SocialSignInActions] 로 넘긴다. 동작이 null 인 조립(Windows 데스크톱 — 소셜 로그인이 없다)에서는 단추가 꺼진 채 보이고 '준비하고 있어요' 한 줄이 선다.
package com.yehsung.aingcheck.ui.screens.session

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens

/**
 * 구글·애플 단추가 할 일(Android 셸이 SocialSignInStore 로 채운다). null = 이 조립에는 소셜 로그인이 없다 → 단추 꺼짐.
 * [isBusy] 는 돌아온 코드를 세션으로 바꾸는 동안(두 단추를 함께 끈다 — 브라우저를 기다리는 동안은 켜 둔다).
 */
data class SocialSignInActions(
    val google: (() -> Unit)? = null,
    val apple: (() -> Unit)? = null,
    val isBusy: Boolean = false,
) {
    /** 둘 다 이어지지 않았다(소셜 로그인이 없는 조립). */
    val isUnwired: Boolean get() = google == null && apple == null

    companion object {
        /** 소셜 로그인이 없는 조립의 기본값 — 단추 둘 다 꺼짐. */
        val None: SocialSignInActions = SocialSignInActions()
    }
}

/** 단추 켜짐 규칙(순수 — 시험이 잰다). */
object SocialSignInRules {
    fun googleEnabled(actions: SocialSignInActions): Boolean = actions.google != null && !actions.isBusy
    fun appleEnabled(actions: SocialSignInActions): Boolean = actions.apple != null && !actions.isBusy
}

/** 구글·애플 단추 둘(+ 이어지지 않았으면 안내 한 줄). 가입 화면 · 로그인 화면이 켜는 날부터(서버 문 social_login) 그린다. */
@Composable
fun SocialSignInSlot(actions: SocialSignInActions, modifier: Modifier = Modifier) {
    if (com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign.current) {
        // 〔판 14 출시 전 R07 · SCREENS §9〕 폰: 각 회사 공식 단추(구글 'G' 로고 단추 · 애플 로고 단추 — SocialBrandButtons). 차례는 안드로이드 관례대로
        // 구글 먼저. 켜짐 규칙 · 시험 꼬리표 · 하는 일은 그대로.
        Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            GoogleBrandButton(SocialSignInRules.googleEnabled(actions), { actions.google?.invoke() }, Modifier.testTag(SocialTags.GOOGLE))
            AppleBrandButton(SocialSignInRules.appleEnabled(actions), { actions.apple?.invoke() }, Modifier.testTag(SocialTags.APPLE))
            if (actions.isUnwired) InlineNotice(SignUpText.socialPreparing, NoticeKind.Info, Modifier.testTag(SocialTags.PREPARING))
        }
        return
    }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
        AingButton(
            SignUpText.continueWithGoogle, { actions.google?.invoke() },
            Modifier.testTag(SocialTags.GOOGLE), kind = AingButtonKind.Gray, size = AingButtonSize.Lg, fillsWidth = true,
            enabled = SocialSignInRules.googleEnabled(actions),
        )
        AingButton(
            SignUpText.continueWithApple, { actions.apple?.invoke() },
            Modifier.testTag(SocialTags.APPLE), kind = AingButtonKind.Gray, size = AingButtonSize.Lg, fillsWidth = true,
            enabled = SocialSignInRules.appleEnabled(actions),
        )
        if (actions.isUnwired) InlineNotice(SignUpText.socialPreparing, NoticeKind.Info, Modifier.testTag(SocialTags.PREPARING))
    }
}

object SocialTags {
    const val SLOT = "social-sign-in"
    const val GOOGLE = "social-google"
    const val APPLE = "social-apple"
    const val PREPARING = "social-preparing"
    const val NOTICE = "social-notice"
}
