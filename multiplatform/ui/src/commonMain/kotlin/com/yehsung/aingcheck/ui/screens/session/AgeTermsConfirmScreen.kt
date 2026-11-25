// 계약: server-contract.md §3-1 confirm_age · §13-7(약관 판 글자 — release.terms_version ≠ me.terms_version 이면 띄움) · WBS WP-04 · A-22
//
// 〔판 10 WP-04〕 기존 사용자 **한 번 확인** 화면(만 14세 + 새 약관 판). 셸의 온보딩 문이 탭 대신 그린다(group 모드에서만 — A-22).
// 체크 두 칸 · 두 링크는 가입 화면과 같은 부품(ConsentGroup)이다. 머리는 글자만 둔다(아잉 초상은 비동기로 읽혀 스냅숏이 굳지 않는다).
// 빠져나갈 길은 [로그아웃] 하나 — 만 14세가 안 된 사람이 확인 없이 탭으로 들어가는 길을 두지 않는다.
package com.yehsung.aingcheck.ui.screens.session

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsText
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.CenteredScreen
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 스토어를 잇는 화면. [termsVersion] 은 셸이 고른 띄울 판(AgeTermsConfirmStore.pendingTermsVersion). */
@Composable
fun AgeTermsConfirmScreen(store: AgeTermsConfirmStore, termsVersion: String, onSignOut: () -> Unit, modifier: Modifier = Modifier) {
    val age by store.ageConfirmed.collectAsState()
    val terms by store.termsAgreed.collectAsState()
    val notice by store.noticeFlow.collectAsState()
    val submitting by store.isSubmittingFlow.collectAsState()
    AgeTermsConfirmContent(
        age = age,
        terms = terms,
        notice = notice,
        submitting = submitting,
        termsVersion = termsVersion,
        onAge = { store.ageConfirmed.value = it },
        onTerms = { store.termsAgreed.value = it },
        onConfirm = { store.submit() },
        onSignOut = onSignOut,
        modifier = modifier,
    )
}

/** 상태 없는 몸통(스냅숏이 직접 그린다). 단추 켜짐은 두 체크 + 도는 중 아님. */
@Composable
fun AgeTermsConfirmContent(
    age: Boolean,
    terms: Boolean,
    notice: String?,
    submitting: Boolean,
    termsVersion: String,
    onAge: (Boolean) -> Unit,
    onTerms: (Boolean) -> Unit,
    onConfirm: () -> Unit,
    onSignOut: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    CenteredScreen(modifier.testTag(AgeTermsTags.SCREEN)) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            Text(AgeTermsText.title, style = MaterialTheme.typography.headlineMedium, color = colors.label, textAlign = TextAlign.Center,
                modifier = Modifier.semantics { heading() })
            Text(AgeTermsText.body, style = MaterialTheme.typography.bodyMedium, color = colors.label2, textAlign = TextAlign.Center)
            Text(AgeTermsText.versionLine(termsVersion), style = MaterialTheme.typography.bodySmall, color = colors.label3Text, textAlign = TextAlign.Center,
                modifier = Modifier.testTag(AgeTermsTags.VERSION))
        }
        ConsentGroup(age, onAge, terms, onTerms, Modifier.padding(top = AingDimens.space6), ageText = AgeTermsText.ageCheck, termsText = AgeTermsText.termsCheck)
        notice?.let { InlineNotice(it, NoticeKind.Error, Modifier.padding(top = AingDimens.space3)) }
        AingButton(AgeTermsText.confirm, onConfirm, Modifier.padding(top = AingDimens.space4).testTag(AgeTermsTags.CONFIRM),
            size = AingButtonSize.Lg, fillsWidth = true, isBusy = submitting, enabled = age && terms && !submitting)
        AingButton(AgeTermsText.signOut, onSignOut, Modifier.padding(top = AingDimens.space2).testTag(AgeTermsTags.SIGN_OUT),
            kind = AingButtonKind.Plain, size = AingButtonSize.Sm, enabled = !submitting)
    }
}

object AgeTermsTags {
    const val SCREEN = "age-terms-screen"
    const val VERSION = "age-terms-version"
    const val CONFIRM = "age-terms-confirm"
    const val SIGN_OUT = "age-terms-sign-out"
}
