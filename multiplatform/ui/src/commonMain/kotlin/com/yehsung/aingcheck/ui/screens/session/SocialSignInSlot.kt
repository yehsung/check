// 계약: server-contract.md §13-5(새 가입은 구글·애플로만 — 켜는 날부터) · §13-6 M(안드로이드 = 브라우저 PKCE, 복귀 aingcheck://auth/callback) · WBS WP-04 · WP-16
//
// 〔판 10 WP-04〕 구글·애플 단추 **자리**. 실제 로그인(브라우저 PKCE → `/auth/v1/token?grant_type=pkce` → adoptSignedInSession)은 WP-16 몫이다 —
// 이 파일은 단추 모양과 켜짐 규칙만 둔다. WP-16 은 [SocialSignInActions] 에 두 동작을 채워 넘기기만 하면 된다(화면·문 판정은 그대로).
// 동작이 null 이면 단추는 **꺼진 채** 보이고 '준비하고 있어요' 한 줄이 선다(가입 길이 0 인 것처럼 보이지 않게 — 그러나 누를 수 없다).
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
 * 구글·애플 단추가 할 일(WP-16 이 채운다). null = 아직 이어지지 않음 → 단추 꺼짐.
 * [isBusy] 는 브라우저에서 돌아오기를 기다리는 동안(두 단추를 함께 끈다).
 */
data class SocialSignInActions(
    val google: (() -> Unit)? = null,
    val apple: (() -> Unit)? = null,
    val isBusy: Boolean = false,
) {
    /** 둘 다 이어지지 않았다(WP-16 전 판). */
    val isUnwired: Boolean get() = google == null && apple == null

    companion object {
        /** WP-16 전 기본값 — 단추 둘 다 꺼짐. */
        val None: SocialSignInActions = SocialSignInActions()
    }
}

/** 단추 켜짐 규칙(순수 — 시험이 잰다). */
object SocialSignInRules {
    fun googleEnabled(actions: SocialSignInActions): Boolean = actions.google != null && !actions.isBusy
    fun appleEnabled(actions: SocialSignInActions): Boolean = actions.apple != null && !actions.isBusy
}

/** 구글·애플 단추 둘(+ 이어지지 않았으면 안내 한 줄). 가입 화면이 켜는 날부터 그리고, WP-16 이 로그인 화면에도 같은 것을 단다. */
@Composable
fun SocialSignInSlot(actions: SocialSignInActions, modifier: Modifier = Modifier) {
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
}
