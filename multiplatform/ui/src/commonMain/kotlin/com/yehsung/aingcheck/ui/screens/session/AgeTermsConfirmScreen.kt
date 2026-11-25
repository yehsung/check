// 계약: server-contract.md §3-1 confirm_age · §13-7(약관 판 글자 — release.terms_version ≠ me.terms_version 이면 띄움) · WBS WP-04 · A-22
// 원본: Sources/CheckMobileKit/Groups/GroupConsentViews.swift `GroupConsentScreen` @ f31542cf(ios-1020-restructure) — 단계 ask ↔ under14 · 글자 GroupConsentText
//
// 〔판 10 WP-04〕 기존 사용자 **한 번 확인** 화면(만 14세 + 새 약관 판). 셸의 온보딩 문이 탭 대신 그린다(group 모드에서만 — A-22). 닫을 수 없다.
// 두 단계(아이폰과 같다):
//  ask     — 제목 · 체크 두 칸(+ 두 링크 — 가입 화면 부품 ConsentGroup) · 작은 글 · 실패 한 줄 · [확인] · [만 14세가 안 됐어요]
//  under14 — 쓸 수 없다는 안내 + [로그아웃] [계정 삭제] [돌아가기](대표 #d_OmMkwSxy2YaR). 이 길은 confirm_age 를 부르지 않는다.
// 빠져나갈 길은 under14 단계의 [로그아웃] · [계정 삭제]뿐 — 만 14세가 안 된 사람이 확인 없이 탭으로 들어가는 길을 두지 않는다.
// [계정 삭제]는 껍데기(Android 셸)가 **지금 있는 계정 삭제 화면**을 연다([onDeleteAccount]) — 이 화면은 삭제를 부르지 않는다.
// 머리는 글자만 둔다(아잉 초상은 비동기로 읽혀 스냅숏이 굳지 않는다).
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
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsText
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.CenteredScreen
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/**
 * 스토어를 잇는 화면. [termsVersion] 은 셸이 고른 띄울 판(AgeTermsConfirmStore.pendingTermsVersion).
 * @param onSignOut under14 단계 [로그아웃](보통 로그아웃 — 계정은 남고 다시 로그인하면 이 화면이 다시 선다).
 * @param onDeleteAccount under14 단계 [계정 삭제] — 껍데기가 지금 있는 계정 삭제 화면을 연다.
 */
@Composable
fun AgeTermsConfirmScreen(
    store: AgeTermsConfirmStore,
    termsVersion: String,
    onSignOut: () -> Unit,
    onDeleteAccount: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val choice by store.under14Flow.collectAsState()
    when (store.stage(termsVersion, choice)) {
        AgeTermsConfirmStore.Stage.ask -> {
            val age by store.ageConfirmed.collectAsState()
            val terms by store.termsAgreed.collectAsState()
            val notice by store.noticeFlow.collectAsState()
            val submitting by store.isSubmittingFlow.collectAsState()
            AgeTermsConfirmContent(
                age = age,
                terms = terms,
                notice = notice,
                submitting = submitting,
                onAge = { store.ageConfirmed.value = it },
                onTerms = { store.termsAgreed.value = it },
                onConfirm = { store.submit() },
                onUnder14 = { store.chooseUnder14(termsVersion) },
                modifier = modifier,
            )
        }
        AgeTermsConfirmStore.Stage.under14 -> AgeTermsUnder14Content(
            onSignOut = onSignOut,
            onDeleteAccount = onDeleteAccount,
            onBack = store::backFromUnder14,
            modifier = modifier,
        )
    }
}

/** ask 단계의 상태 없는 몸통(스냅숏이 직접 그린다). [확인] 켜짐은 두 체크 + 도는 중 아님. [note] 는 서버 글이 없으면 기본 글. */
@Composable
fun AgeTermsConfirmContent(
    age: Boolean,
    terms: Boolean,
    notice: String?,
    submitting: Boolean,
    onAge: (Boolean) -> Unit,
    onTerms: (Boolean) -> Unit,
    onConfirm: () -> Unit,
    onUnder14: () -> Unit,
    modifier: Modifier = Modifier,
    note: String = AgeTermsText.defaultNote,
) {
    val colors = AingTheme.colors
    CenteredScreen(modifier.testTag(AgeTermsTags.SCREEN)) {
        Text(AgeTermsText.title, style = MaterialTheme.typography.headlineMedium, color = colors.label, textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().semantics { heading() })
        ConsentGroup(age, onAge, terms, onTerms, Modifier.padding(top = AingDimens.space6), ageText = AgeTermsText.ageCheck, termsText = AgeTermsText.termsCheck)
        Text(note, style = MaterialTheme.typography.bodySmall, color = colors.label2, textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = AingDimens.space2).testTag(AgeTermsTags.NOTE))
        notice?.let { InlineNotice(it, NoticeKind.Error, Modifier.padding(top = AingDimens.space3)) }
        AingButton(AgeTermsText.confirm, onConfirm, Modifier.padding(top = AingDimens.space4).testTag(AgeTermsTags.CONFIRM),
            size = AingButtonSize.Lg, fillsWidth = true, isBusy = submitting, enabled = age && terms && !submitting)
        AingButton(AgeTermsText.under14, onUnder14, Modifier.padding(top = AingDimens.space2).testTag(AgeTermsTags.UNDER14),
            kind = AingButtonKind.Plain, size = AingButtonSize.Md, fillsWidth = true, enabled = !submitting)
    }
}

/** under14 단계의 상태 없는 몸통 — 쓸 수 없다는 안내 + [로그아웃](채움) [계정 삭제](회색) [돌아가기](글자). 닫을 수 없다. */
@Composable
fun AgeTermsUnder14Content(onSignOut: () -> Unit, onDeleteAccount: () -> Unit, onBack: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    CenteredScreen(modifier.testTag(AgeTermsTags.SCREEN)) {
        Column(Modifier.fillMaxWidth().testTag(AgeTermsTags.UNDER14_STAGE), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            AingIcon(sf("person.crop.circle.badge.exclamationmark", AppIcon.PersonOffFill), null, size = 44.dp, tint = colors.label2)
            Text(AgeTermsText.under14Title, style = MaterialTheme.typography.headlineSmall, color = colors.label, textAlign = TextAlign.Center,
                modifier = Modifier.semantics { heading() })
            Text(AgeTermsText.under14Body, style = MaterialTheme.typography.bodyMedium, color = colors.label2, textAlign = TextAlign.Center)
        }
        AingButton(AgeTermsText.signOut, onSignOut, Modifier.padding(top = AingDimens.space6).testTag(AgeTermsTags.SIGN_OUT),
            size = AingButtonSize.Lg, fillsWidth = true)
        AingButton(AgeTermsText.deleteAccount, onDeleteAccount, Modifier.padding(top = AingDimens.space2).testTag(AgeTermsTags.DELETE_ACCOUNT),
            kind = AingButtonKind.Gray, size = AingButtonSize.Lg, fillsWidth = true)
        AingButton(AgeTermsText.back, onBack, Modifier.padding(top = AingDimens.space2).testTag(AgeTermsTags.BACK),
            kind = AingButtonKind.Plain, size = AingButtonSize.Md, fillsWidth = true)
    }
}

object AgeTermsTags {
    const val SCREEN = "age-terms-screen"
    const val NOTE = "age-terms-note"
    const val CONFIRM = "age-terms-confirm"
    const val UNDER14 = "age-terms-under14"
    const val UNDER14_STAGE = "age-terms-under14-stage"
    const val SIGN_OUT = "age-terms-sign-out"
    const val DELETE_ACCOUNT = "age-terms-delete-account"
    const val BACK = "age-terms-back"
}
