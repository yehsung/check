// 계약: server-contract.md §3-1 complete_profile · check_display_name · §13-5 · 인계 android-social-login-handoff.md §2-5 · §2-7 · WBS WP-16
//
// 〔판 10 WP-16〕 구글·애플 **첫 로그인** 별명 정하기 + 만 14세 + 약관(한 화면). 셸의 온보딩 문이 탭 대신 그린다(`me.display_name_pending`).
// 별명은 입력이 멈춘 뒤 미리 검사해 이유를 단추 **위에** 보인다(가입 화면과 같은 0.5초 · 같은 문장). 체크 두 칸 · 두 링크는 가입 화면 부품(ConsentGroup).
// 빠져나갈 길은 [로그아웃] 하나 — 별명 · 나이 · 약관 없이 탭으로 들어가는 길을 두지 않는다. 머리는 글자만(아잉 초상은 비동기라 스냅숏이 굳지 않는다).
package com.yehsung.aingcheck.ui.screens.session

import com.yehsung.aingcheck.ui.screens.session.kit.centeredPrimary
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import com.yehsung.aingcheck.core.session.onboarding.ProfileCompletionStore
import com.yehsung.aingcheck.core.session.onboarding.ProfileCompletionText
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.CenteredScreen
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.InsetGroup
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest

/** 스토어를 잇는 화면. */
@Composable
fun ProfileCompletionScreen(store: ProfileCompletionStore, onSignOut: () -> Unit, modifier: Modifier = Modifier) {
    val age by store.ageConfirmed.collectAsState()
    val terms by store.termsAgreed.collectAsState()
    val notice by store.noticeFlow.collectAsState()
    val submitting by store.isSubmittingFlow.collectAsState()
    val nameCheck by store.nameCheckFlow.collectAsState()
    val name = rememberFlowField(store.displayName)
    // 별명 미리 검사: 입력이 멈춘 뒤 한 번(새 글자가 오면 기다리던 검사는 버린다 — 가입 화면과 같은 규칙).
    LaunchedEffect(store) {
        var last: String? = null
        snapshotFlow { name.text.toString().trim() }.collectLatest { typed ->
            if (typed == last) return@collectLatest
            last = typed
            delay(SignUpFieldRules.NAME_CHECK_DEBOUNCE_MILLIS)
            store.displayName.value = name.text.toString()
            store.checkDisplayName()
        }
    }
    // 칸 글자(스토어에 실린 값) · 검사 결과 · 체크가 바뀔 때마다 이 함수가 다시 돌아 켜짐 · 이유 줄을 다시 읽는다(판정은 스토어 그대로).
    // 입력칸을 key 로 감싸지 않는다 — 글자마다 칸이 새로 서면 포커스 · 조합이 끊긴다.
    val storedName by store.displayName.collectAsState()
    val nameLine = if (nameCheck == null) null else store.nameLine
    val canSubmit = storedName.isNotBlank() && age && terms && !submitting && store.canSubmit
    ProfileCompletionContent(
        name = name,
        nameLine = nameLine,
        age = age,
        terms = terms,
        notice = notice,
        submitting = submitting,
        canSubmit = canSubmit,
        onAge = { store.ageConfirmed.value = it },
        onTerms = { store.termsAgreed.value = it },
        onSubmit = {
            // 조합 중 마지막 음절까지 싣고 부른다(가입 화면 INV-MobileSignUpView-eca5c461 과 같다).
            store.displayName.value = name.text.toString()
            store.submit()
        },
        onSignOut = onSignOut,
        modifier = modifier,
    )
}

/** 상태 없는 몸통(스냅숏이 직접 그린다). */
@Composable
fun ProfileCompletionContent(
    name: TextFieldState,
    nameLine: SignUpStore.NameLine?,
    age: Boolean,
    terms: Boolean,
    notice: String?,
    submitting: Boolean,
    canSubmit: Boolean,
    onAge: (Boolean) -> Unit,
    onTerms: (Boolean) -> Unit,
    onSubmit: () -> Unit,
    onSignOut: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    CenteredScreen(modifier.testTag(ProfileCompletionTags.SCREEN)) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            Text(ProfileCompletionText.title, style = MaterialTheme.typography.headlineMedium, color = colors.label, textAlign = TextAlign.Center,
                modifier = Modifier.semantics { heading() })
            Text(ProfileCompletionText.body, style = MaterialTheme.typography.bodyMedium, color = colors.label2, textAlign = TextAlign.Center)
        }
        InsetGroup(Modifier.padding(top = AingDimens.space6)) {
            FieldRow("person.text.rectangle", AppIcon.Badge, divider = false) {
                AingTextInput(name, ProfileCompletionText.displayName, Modifier.weight(1f),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false, imeAction = ImeAction.Done),
                    tag = ProfileCompletionTags.NAME)
            }
        }
        // 별명 이유는 단추 **위**에(SF-13 — 누르기 전에 안다).
        nameLine?.let { line ->
            InlineNotice(line.text, if (line.isError) NoticeKind.Error else NoticeKind.Info,
                Modifier.padding(top = AingDimens.space2).testTag(ProfileCompletionTags.NAME_LINE))
        }
        ConsentGroup(age, onAge, terms, onTerms, Modifier.padding(top = AingDimens.space3))
        notice?.let { InlineNotice(it, NoticeKind.Error, Modifier.padding(top = AingDimens.space3).testTag(ProfileCompletionTags.NOTICE)) }
        AingButton(ProfileCompletionText.start, onSubmit, Modifier.padding(top = AingDimens.space4).centeredPrimary().testTag(ProfileCompletionTags.START),
            size = AingButtonSize.Lg, fillsWidth = true, isBusy = submitting, enabled = canSubmit)
        AingButton(ProfileCompletionText.signOut, onSignOut, Modifier.padding(top = AingDimens.space2).testTag(ProfileCompletionTags.SIGN_OUT),
            kind = AingButtonKind.Plain, size = AingButtonSize.Sm, enabled = !submitting)
    }
}

object ProfileCompletionTags {
    const val SCREEN = "profile-completion-screen"
    const val NAME = "profile-completion-name"
    const val NAME_LINE = "profile-completion-name-line"
    const val NOTICE = "profile-completion-notice"
    const val START = "profile-completion-start"
    const val SIGN_OUT = "profile-completion-sign-out"
}
