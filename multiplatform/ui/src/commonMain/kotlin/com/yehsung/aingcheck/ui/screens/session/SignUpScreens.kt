// 원본: Sources/CheckMobileKit/Session/MobileSignUpView.swift @ 3bd04bd
// 원본: Sources/CheckMobileKit/Session/MobilePasswordResetView.swift @ 3bd04bd
//
// 가입과 비밀번호 재설정(메일 → 코드 → 새 비밀번호). 판정·문구·왕복은 세션 층 스토어(SignUpStore · PasswordResetStore)에 있다. 이 화면은 그리기와 제출만 한다.
//
// 〔판 10 WP-04〕 가입은 계정만(MV-03): 별명 · 이메일 · 비밀번호 + [만 14세 이상이에요] · [이용약관과 개인정보 처리방침에 동의해요](두 링크) + 초대 코드(선택).
//   센터 칸 · 팀 만들기↔코드 전환 · 무소속 단계 · 팀 만들어짐 단계는 없앴다. 별명은 입력이 멈춘 뒤 미리 검사해 이유를 단추 **위에** 보인다.
//   켜는 날부터(서버 문 `social_login`) 가입 화면은 **구글·애플 단추 자리만** 그리고 이메일은 '기존 계정 로그인'으로 돌려보낸다(계약 §13-5).
//   '이메일로 가입한 계정은 그룹을 못 만들어요 · 그룹을 만들려면 구글·애플로 가입하세요' 줄은 §13-5 로 쓸 일이 없어져 넣지 않는다.
//
// INV-MobileSignUpView-eca5c461 이식: 한글 조합(별명)의 마지막 음절 — iOS 는 조합 중 음절이 바인딩에 없어 포커스를 내려 확정했다.
//   Compose 칸은 조합 글을 글 안에 들고(rememberFlowField 가 바뀔 때마다 스토어 흐름에 싣는다), 제출 직전에 칸 글을 한 번 더 싣는다(syncFields) —
//   스토어는 늘 마지막 음절까지 본다.
// INV-MobileSignUpView-83527ccd 이식: 제출은 칸 글을 스토어에 실은 다음 부른다. 막는 일은 스토어 가드가 한다 — 여기서 먼저 끊지 않는다.
// INV-MobileSignUpView-918b91cd 이식: 계정이 만들어졌는데 세션이 없으면(인증을 켠 서버) 이 화면이 코드 단계로 바뀐다(store.stage = ConfirmCode) —
//   코드 칸 · 다시 받기 · "이미 인증을 마친 계정이면 메일이 오지 않아요" 도움말. 동의 체크는 계정이 실제로 만들어지는 단계에만 선다.
package com.yehsung.aingcheck.ui.screens.session

import com.yehsung.aingcheck.ui.screens.session.kit.centeredPrimary
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.session.reset.PasswordResetStore
import com.yehsung.aingcheck.core.session.reset.PasswordResetText
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.BrandHeader
import com.yehsung.aingcheck.ui.screens.session.kit.CenteredScreen
import com.yehsung.aingcheck.ui.screens.session.kit.GroupRow
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.InsetGroup
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

/** 가입 화면 규칙(순수 — 시험이 잰다). */
object SignUpFieldRules {
    /** 별명 미리 검사 디바운스(입력이 멈춘 뒤 — 서버는 0.2초를 쉬고 답한다 ◇). 초대 코드 미리보기와 같은 0.5초. */
    const val NAME_CHECK_DEBOUNCE_MILLIS: Long = TeamFieldRules.PREVIEW_DEBOUNCE_MILLIS
}

/**
 * 가입 화면. [confirmEmail] 이 있으면(미확인 계정의 출구) 들어가면서 코드를 다시 보내고 코드 단계에 선다 — 한 번만.
 * 화면을 떠나면 날아가 있는 왕복과 카운트다운만 끊는다(store.cancelPendingWork).
 *
 * @param social 구글·애플 단추가 할 일(Android 셸이 SocialSignInStore 로 채운다 — 기본은 꺼진 단추: 소셜 로그인이 없는 조립).
 * @param onBackToLogin 소셜 가입 화면의 [로그인으로 돌아가기](이메일 계정은 로그인만). null 이면 단추를 달지 않는다(시스템 뒤로가기만).
 * @param socialNotice 〔판 10 WP-16〕 소셜 로그인 한 줄(브라우저 없음 · 공급자 거절 · 교환 실패 — 단추 아래).
 */
@Composable
fun SignUpScreen(
    store: SignUpStore,
    confirmEmail: String? = null,
    modifier: Modifier = Modifier,
    social: SocialSignInActions = SocialSignInActions.None,
    onBackToLogin: (() -> Unit)? = null,
    socialNotice: String? = null,
) {
    val stage by store.stageFlow.collectAsState()
    val notice by store.noticeFlow.collectAsState()
    val submitting by store.isSubmittingFlow.collectAsState()
    val resending by store.isResendingFlow.collectAsState()
    val resendSeconds by store.resendSecondsFlow.collectAsState()
    val gate by store.serverGateFlow.collectAsState()
    val nameCheck by store.nameCheckFlow.collectAsState()
    val age by store.ageConfirmed.collectAsState()
    val terms by store.termsAgreed.collectAsState()
    val displayName = rememberFlowField(store.displayName)
    val email = rememberFlowField(store.email)
    val password = rememberFlowField(store.password)
    val code = rememberTextFieldState()
    val scope = rememberCoroutineScope()
    var beganConfirmation by remember { mutableStateOf(false) }
    val path = SignUpStore.pathFor(gate)

    LaunchedEffect(confirmEmail) {
        if (confirmEmail != null && !beganConfirmation) {
            beganConfirmation = true
            store.beginConfirmation(confirmEmail)
        }
    }
    DisposableEffect(store) { onDispose { store.cancelPendingWork() } }
    // 별명 미리 검사: 입력이 멈춘 뒤 한 번(새 글자가 오면 기다리던 검사는 버린다 — collectLatest). 빈 칸은 스토어가 줄을 지운다.
    LaunchedEffect(store) {
        var last: String? = null
        snapshotFlow { displayName.text.toString().trim() }.collectLatest { name ->
            if (name == last) return@collectLatest
            last = name
            delay(SignUpFieldRules.NAME_CHECK_DEBOUNCE_MILLIS)
            store.displayName.value = displayName.text.toString()
            store.checkDisplayName()
        }
    }

    fun syncFields() {
        store.displayName.value = displayName.text.toString()
        store.email.value = email.text.toString()
        store.password.value = password.text.toString()
    }

    fun submit() {
        syncFields()
        if (stage == SignUpStore.Stage.ConfirmCode) {
            val typed = code.text.toString()
            scope.launch { store.verifyCode(typed) }
        } else {
            store.submit()
        }
    }

    CenteredScreen(modifier.testTag(SessionTags.SIGN_UP_SCREEN)) {
        BrandHeader(if (stage == SignUpStore.Stage.ConfirmCode) CharacterMood.Plain else CharacterMood.Working, store.title, store.headline)
        when {
            stage == SignUpStore.Stage.ConfirmCode -> CodeEntryGroup(store.confirmSentEmail, code, ::submit, Modifier.padding(top = AingDimens.space6))
            path == SignUpStore.Path.social -> {
                SocialSignInSlot(social, Modifier.padding(top = AingDimens.space6).testTag(SocialTags.SLOT))
                socialNotice?.let { InlineNotice(it, NoticeKind.Error, Modifier.padding(top = AingDimens.space3).testTag(SocialTags.NOTICE)) }
                HelpText(SignUpText.existingEmailHelp, Modifier.padding(top = AingDimens.space4))
                if (onBackToLogin != null) {
                    AingButton(SignUpText.backToLogin, onBackToLogin, Modifier.padding(top = AingDimens.space1).testTag(SignUpTags.BACK_TO_LOGIN),
                        kind = AingButtonKind.Plain, size = AingButtonSize.Sm)
                }
            }
            else -> {
                InsetGroup(Modifier.padding(top = AingDimens.space6)) {
                    FieldRow("person.text.rectangle", AppIcon.Badge, divider = true) {
                        AingTextInput(displayName, SignUpText.displayName, Modifier.weight(1f),
                            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false, imeAction = ImeAction.Next),
                            tag = SignUpTags.DISPLAY_NAME)
                    }
                    FieldRow("envelope", AppIcon.Mail, divider = true) {
                        AingTextInput(email, SignUpText.email, Modifier.weight(1f),
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, autoCorrectEnabled = false, imeAction = ImeAction.Next),
                            tag = SignUpTags.EMAIL)
                    }
                    FieldRow("lock", AppIcon.Lock, divider = false) {
                        AingTextInput(password, SignUpText.password, Modifier.weight(1f),
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Next),
                            secure = true, tag = SignUpTags.PASSWORD)
                    }
                }
                // 별명 이유는 단추 **위**에(SF-13 — 누르기 전에 안다). 칸 글자와 검사한 글자가 같을 때만(스토어 판정).
                key(nameCheck, displayName.text) {
                    store.nameLine?.let { line ->
                        InlineNotice(line.text, if (line.isError) NoticeKind.Error else NoticeKind.Info,
                            Modifier.padding(top = AingDimens.space2).testTag(SignUpTags.NAME_LINE))
                    }
                }
                ConsentGroup(age, { store.ageConfirmed.value = it }, terms, { store.termsAgreed.value = it }, Modifier.padding(top = AingDimens.space3))
                TeamJoinFields(store.teamForm, ::submit, Modifier.padding(top = AingDimens.space3), codeLabel = SignUpText.inviteCodeLabel(gate.groupWording))
                HelpText(SignUpText.inviteCodeHelpText(gate.groupWording), Modifier.padding(top = AingDimens.space2))
            }
        }
        notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.padding(top = AingDimens.space3)) }
        if (store.offersConfirmationExit) {
            AingButton(SignUpText.confirmExit, {
                syncFields()
                code.clearText()
                scope.launch { store.beginConfirmation(store.email.value) }
            }, Modifier.padding(top = AingDimens.space2), kind = AingButtonKind.Plain, size = AingButtonSize.Sm, enabled = !submitting && !resending)
        }
        if (stage == SignUpStore.Stage.ConfirmCode || path == SignUpStore.Path.email) {
            // 켜짐은 스토어 판정 그대로(체크 둘 · 별명 이유 · 도는 중). 두 체크·이유 흐름을 위에서 읽어 바뀌면 다시 그린다.
            key(age, terms, nameCheck, submitting, resending) {
                AingButton(store.primaryTitle, ::submit, Modifier.padding(top = AingDimens.space4).centeredPrimary().testTag(SessionTags.PRIMARY),
                    size = AingButtonSize.Lg, fillsWidth = true, isBusy = submitting, enabled = store.isPrimaryEnabled(code.text.toString()))
            }
        }
        if (stage == SignUpStore.Stage.ConfirmCode) {
            // 남은 초가 바뀔 때마다 다시 그린다(글자·켜짐은 스토어 판정 그대로).
            key(resendSeconds, submitting, resending) {
                ResendRow(store.resendTitle, store.isResendEnabled) { scope.launch { store.resendCode() } }
            }
            HelpText(SignUpText.confirmHelp, Modifier.padding(top = AingDimens.space2))
        }
    }
}

/**
 * 동의 체크 두 칸(만 14세 · 약관·처리방침) + 두 링크. 가입 화면과 한 번 확인 화면이 같이 쓴다(같은 문장 — SignUpText).
 * 링크는 체크 줄과 따로 눌린다(줄을 누르면 체크, 낱말을 누르면 문서).
 */
@Composable
fun ConsentGroup(
    age: Boolean,
    onAge: (Boolean) -> Unit,
    terms: Boolean,
    onTerms: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    ageText: String = SignUpText.ageCheck,
    termsText: String = SignUpText.termsCheck,
) {
    Column(modifier.fillMaxWidth()) {
        InsetGroup {
            ConsentCheckRow(ageText, age, onAge, SignUpTags.AGE_CHECK, divider = true)
            ConsentCheckRow(termsText, terms, onTerms, SignUpTags.TERMS_CHECK, divider = false)
        }
        TermsLinksRow()
    }
}

/** 체크 한 줄(동그라미 체크 — 지난 판 센터 고르기와 같은 기호). 줄 전체가 누르는 칸이다(Role.Checkbox). */
@Composable
fun ConsentCheckRow(text: String, checked: Boolean, onChange: (Boolean) -> Unit, tag: String, divider: Boolean) {
    val colors = AingTheme.colors
    GroupRow(
        // 끝 람다로 넘긴다 — 입력칸 구조 시험(NoTruncationWhileComposingStructureTest T2)이 값·콜백 입력칸 낱말을 글자로 찾는다(이 줄은 체크 칸이다).
        Modifier.toggleable(value = checked, role = Role.Checkbox) { onChange(it) }.testTag(tag),
        dividerInset = if (divider) AingDimens.cardPadding else null,
    ) {
        AingIcon(if (checked) sf("checkmark.circle.fill", AppIcon.CheckCircleFill) else sf("circle", AppIcon.Circle), null,
            size = 22.dp, tint = if (checked) colors.accent else colors.label3)
        Text(text, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
    }
}

/** 이용약관 · 개인정보 처리방침 두 링크(Play UGC 정책 — 동의 체크 바로 아래). */
@Composable
fun TermsLinksRow(modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val uri = LocalUriHandler.current
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
        Text(SignUpText.termsLink, style = MaterialTheme.typography.bodySmall, color = colors.accent,
            modifier = Modifier.clickable(role = Role.Button) { uri.openUri(SignUpText.termsURL) }.padding(vertical = 8.dp, horizontal = 6.dp)
                .testTag(SignUpTags.TERMS_LINK))
        Text(SignUpText.privacyLink, style = MaterialTheme.typography.bodySmall, color = colors.accent,
            modifier = Modifier.clickable(role = Role.Button) { uri.openUri(SignUpText.privacyURL) }.padding(vertical = 8.dp, horizontal = 6.dp)
                .testTag(SignUpTags.PRIVACY_LINK))
    }
}

/** 팀 생성 완료 카드(참여코드 + 복사). 〔판 10〕 가입 화면에는 이 단계가 없다 — '지금' 탭 무소속 카드(legacy)가 팀을 만들었을 때만 쓴다. */
@Composable
fun CreatedTeamCard(code: String, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val clipboard = LocalClipboardManager.current
    var copied by remember(code) { mutableStateOf(false) }
    InsetGroup(modifier) {
        GroupRow(minHeight = AingDimens.rowHeightTwoLine) {
            Text(
                code, style = MaterialTheme.typography.headlineMedium.copy(letterSpacing = 3.sp), color = colors.label, textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f).semantics { contentDescription = "참여코드 " + code.toList().joinToString(" ") },
            )
        }
        GroupRow(dividerInset = null) {
            Text(SignUpText.createdBody, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.weight(1f))
            AingButton(if (copied) SignUpText.copied else SignUpText.copy, {
                clipboard.setText(AnnotatedString(code))
                copied = true
            }, kind = AingButtonKind.Tinted, size = AingButtonSize.Sm, icon = if (copied) sf("checkmark", AppIcon.Check) else sf("doc.on.doc", AppIcon.ContentCopy))
        }
    }
}

object SignUpTags {
    const val DISPLAY_NAME = "signup-display-name"
    const val EMAIL = "signup-email"
    const val PASSWORD = "signup-password"
    const val NAME_LINE = "signup-name-line"
    const val AGE_CHECK = "signup-age-check"
    const val TERMS_CHECK = "signup-terms-check"
    const val TERMS_LINK = "signup-terms-link"
    const val PRIVACY_LINK = "signup-privacy-link"
    const val BACK_TO_LOGIN = "signup-back-to-login"
}

/**
 * 비밀번호 재설정(메일 → 코드 → 새 비밀번호). 성공하면 그대로 로그인 상태로 이어 붙는다(스토어). 화면을 떠나면 store.cancel().
 * 재발송은 **코드 화면에만**(3단계에선 코드가 이미 소모됐다).
 */
@Composable
fun PasswordResetScreen(store: PasswordResetStore, modifier: Modifier = Modifier) {
    val phase by store.phaseFlow.collectAsState()
    val message by store.messageFlow.collectAsState()
    val resendSeconds by store.resendSecondsFlow.collectAsState()
    val email = rememberFlowField(store.email)
    val code = rememberTextFieldState()
    val newPassword = rememberTextFieldState()
    val scope = rememberCoroutineScope()
    DisposableEffect(store) { onDispose { store.cancel() } }

    fun perform() {
        store.email.value = email.text.toString()
        val typedCode = code.text.toString()
        val typedPassword = newPassword.text.toString()
        scope.launch {
            when (store.step) {
                PasswordResetStore.Step.email -> store.requestCode()
                PasswordResetStore.Step.code -> store.verifyCode(typedCode)
                PasswordResetStore.Step.newPassword -> store.submitNewPassword(typedPassword)
            }
        }
    }

    // 단계·문구·남은 초가 바뀔 때마다 다시 그린다(값은 스토어 판정 그대로 — step · noticeText · resendTitle).
    key(phase, message, resendSeconds) {
    val step = store.step
    CenteredScreen(modifier.testTag(SessionTags.RESET_SCREEN)) {
        BrandHeader(
            CharacterMood.Plain,
            if (step == PasswordResetStore.Step.newPassword) PasswordResetText.verifiedTitle else PasswordResetText.title,
            when (step) {
                PasswordResetStore.Step.email -> PasswordResetText.emailHelp
                PasswordResetStore.Step.code -> PasswordResetText.codeLabel
                PasswordResetStore.Step.newPassword -> PasswordResetText.newPasswordHelp
            },
        )
        when (step) {
            PasswordResetStore.Step.email -> InsetGroup(Modifier.padding(top = AingDimens.space6)) {
                FieldRow("envelope", AppIcon.Mail, divider = false) {
                    AingTextInput(email, SignUpText.email, Modifier.weight(1f),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, autoCorrectEnabled = false, imeAction = ImeAction.Send),
                        onSubmit = ::perform, tag = SignUpTags.EMAIL)
                }
            }
            PasswordResetStore.Step.code -> CodeEntryGroup(store.email.value, code, ::perform, Modifier.padding(top = AingDimens.space6))
            PasswordResetStore.Step.newPassword -> InsetGroup(Modifier.padding(top = AingDimens.space6)) {
                FieldRow("lock.rotation", AppIcon.LockReset, divider = false) {
                    AingTextInput(newPassword, PasswordResetText.newPasswordLabel, Modifier.weight(1f),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Go),
                        onSubmit = ::perform, secure = true, tag = SignUpTags.PASSWORD)
                }
            }
        }
        store.noticeText?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.padding(top = AingDimens.space3)) }
        AingButton(store.primaryTitle, ::perform, Modifier.padding(top = AingDimens.space4).centeredPrimary().testTag(SessionTags.PRIMARY),
            size = AingButtonSize.Lg, fillsWidth = true, isBusy = store.isBusy,
            enabled = store.isPrimaryEnabled(code.text.toString(), newPassword.text.toString()))
        if (step == PasswordResetStore.Step.code) {
            ResendRow(store.resendTitle, store.isResendEnabled) { scope.launch { store.requestCode() } }
        }
    }
    }
}
