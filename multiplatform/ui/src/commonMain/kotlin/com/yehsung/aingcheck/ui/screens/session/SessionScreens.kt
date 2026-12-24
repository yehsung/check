// 원본: Sources/CheckMobileKit/Session/MobileSessionViews.swift @ 3bd04bd (MobileLoginView · MobileUpdateRequiredView · MobileLaunchingView · MobileCodeEntryGroup · MobileResendRow)
//
// 세션 단계 화면(E§3.1): 실행 중 → 업데이트 필요 → 로그인(→ 가입 · 비밀번호 재설정). 루트 분기는 셸이 SessionStore.phase 로 가른다.
// 로그인 아래 화면(가입 · 재설정 · 가입 인증코드)은 Android 진입 함수(androidApp …/screens/session)가 쌓는다 — 여기는 화면만 그린다.
package com.yehsung.aingcheck.ui.screens.session

import com.yehsung.aingcheck.ui.screens.session.kit.centeredPrimary
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.foundation.platform.GraphemeCounter
import com.yehsung.aingcheck.core.rules.text.Graphemes
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.SessionText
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
import com.yehsung.aingcheck.ui.screens.session.kit.StartGradientButton
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch
import com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign
import com.yehsung.aingcheck.core.session.reset.PasswordResetStore
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.ui.draw.alpha
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.screens.session.kit.isComposing
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.LaunchedEffect

/** 앱 표시 이름(iOS `CheckMobileIdentifiers.appDisplayName`). */
const val APP_DISPLAY_NAME = "아잉체크"

/** 로그인 화면 글자(Swift 화면 리터럴). */
object LoginText {
    const val lede = "맥·PC의 aing-check 와 같은 계정으로 로그인해요"
    /** Windows 판([LocalDesktopWording]) — 사용자 답 "Windows 전용 문구 두기". */
    const val ledeDesktop = "아잉체크 계정으로 로그인해요"
    const val email = "이메일"
    const val password = "비밀번호"
    const val signIn = "로그인"
    const val signingIn = "로그인 중"
    const val currentBuild = "지금 빌드"
    const val requiredBuild = "필요한 빌드"
    fun requiredBuildValue(minBuild: Long): String = "$minBuild 이상"
    const val loading = "불러오는 중"

    /**
     * 〔판 20 · 대표 #d_zBotGWyurUNK〕 첫 화면 제목 아래 한 줄 · 이메일 화면으로 가는 글 단추 · 그 화면의 제목(두 폰 같은 글자).
     * '쓰던 계정은 이어져요'는 적지 않는다 — 메일 주소가 같을 때만 이어진다.
     */
    const val firstTime = "처음이면 바로 가입돼요"
    const val emailSignIn = "이메일 계정으로 로그인"
    const val emailSignInTitle = "이메일로 로그인"
}

/** 세션 화면 시험 표식. */
object SessionTags {
    const val LOGIN_SCREEN = "login-screen"
    const val EMAIL = "login-email"
    const val PASSWORD = "login-password"
    const val SIGN_IN = "login-submit"
    const val SIGN_UP = "login-signup"
    const val FORGOT = "login-forgot"
    const val CONFIRM_EXIT = "login-confirm-exit"
    const val EMAIL_SIGN_IN = "login-email-sign-in"
    const val EMAIL_SCREEN = "login-email-screen"
    const val LAUNCH = "launch-screen"
    const val UPDATE = "update-screen"
    const val UPDATE_BUTTON = "update-open-store"
    const val SIGN_UP_SCREEN = "signup-screen"
    const val RESET_SCREEN = "reset-screen"
    const val PRIMARY = "session-primary"
    const val CODE = "session-code"
}

/** 비밀번호 길이 세기(Swift `String.count` = 확장 그래핌 — 재설정 스토어가 받는 K3 구현). */
object SessionGraphemes : GraphemeCounter {
    override fun count(text: String): Int = Graphemes.count(text)
}

/** 실행 직후(client_release · 복원) 잠깐 보이는 화면. */
@Composable
fun LaunchScreen(modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Column(
        modifier.fillMaxSize().background(colors.background).testTag(SessionTags.LAUNCH),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
    ) {
        Text(APP_DISPLAY_NAME, style = MaterialTheme.typography.headlineLarge, color = colors.label)
        CircularProgressIndicator(Modifier.size(28.dp).semantics { contentDescription = LoginText.loading }, color = colors.label2, strokeWidth = 2.5.dp)
    }
}

/**
 * 업데이트 필요 화면: 이 빌드 < 서버 최소 빌드 → 스토어 열기(목적지가 없으면 단추 없음 — Windows 보류). 로그인과 같은 가운데 정렬(시무룩한 아잉).
 * `client_release('android')` 가 status=ok 이고 build < min 일 때만 온다(unknown_platform 은 통과 — SessionStore).
 * 〔판 10〕 서버 문지기가 거절해도(426) 온다 — 그때 [minBuild] 를 모르면 null 이고 '필요한 빌드' 줄을 숨긴다. 본문([body])은 부르는 쪽이 고른다
 * (거절이면 서버 문구 → 기본 문구, 최소 빌드 막기면 지금 문구).
 */
@Composable
fun UpdateRequiredScreen(
    minBuild: Long?,
    currentBuild: Long,
    body: String,
    buttonTitle: String?,
    onOpenStore: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    CenteredScreen(modifier.testTag(SessionTags.UPDATE)) {
        BrandHeader(CharacterMood.Off, SessionText.updateTitle, body)
        InsetGroup(Modifier.padding(top = AingDimens.space6)) {
            GroupRow(dividerInset = if (minBuild != null) AingDimens.cardPadding else null) {
                Text(LoginText.currentBuild, style = MaterialTheme.typography.bodyLarge, color = colors.label2, modifier = Modifier.weight(1f))
                Text("$currentBuild", style = MaterialTheme.typography.bodyLarge, color = colors.label)
            }
            if (minBuild != null) {
                GroupRow(dividerInset = null) {
                    Text(LoginText.requiredBuild, style = MaterialTheme.typography.bodyLarge, color = colors.label2, modifier = Modifier.weight(1f))
                    Text(LoginText.requiredBuildValue(minBuild), style = MaterialTheme.typography.bodyLarge, color = colors.label)
                }
            }
        }
        if (buttonTitle != null) {
            AingButton(buttonTitle, onOpenStore, Modifier.padding(top = AingDimens.space4).testTag(SessionTags.UPDATE_BUTTON),
                size = AingButtonSize.Lg, fillsWidth = true)
        }
    }
}

/**
 * 로그인 화면(재디자인 B): 아잉 + 워드마크 · 입력 그룹 · 로그인 단추(시작 그라디언트 — 로그인 전용) · 맨 아래 두 길(가입하기 · 비밀번호를 잊었어요).
 * [onPasswordReset] 은 지금 입력해 둔 이메일을 그대로 들고 넘어간다(재설정 화면에서 다시 치지 않게).
 * [onConfirmExit] 은 미확인 계정의 출구(가입 화면을 코드 단계로 연다).
 * 〔판 20 · 대표 #d_zBotGWyurUNK "두 단추만 크게 보이기"〕 [social] 을 넘기면(폰) 첫 화면은 구글·애플 두 단추와 글 단추 하나([onEmailSignIn])뿐이고,
 * 이메일 칸은 그다음 화면([EmailSignInScreen])에 있다. 서버가 구글·애플을 **닫혔다고 답했을 때만** 옛 첫 화면(이메일 칸 + 가입하기)이다.
 * 넘기지 않으면(Windows) 옛 화면 그대로다. [socialNotice] 는 방금 누른 단추의 실패 한 줄 — 있으면 끊긴 까닭(세션 한 줄) 대신 이것만 보인다.
 * [socialForced] 는 서버 문이 닫혀 있어도 단추를 그린다 — **Android debug 변형의 시험 스위치만** 넘긴다(SocialLoginDebugOverride, release 는 늘 false).
 */
@Composable
fun LoginScreen(
    session: SessionStore,
    onSignUp: () -> Unit,
    onPasswordReset: (email: String) -> Unit,
    onConfirmExit: (email: String) -> Unit,
    modifier: Modifier = Modifier,
    email: TextFieldState = rememberTextFieldState(session.storedEmail ?: ""),
    password: TextFieldState = rememberTextFieldState(),
    social: SocialSignInActions? = null,
    socialNotice: String? = null,
    socialForced: Boolean = false,
    onEmailSignIn: () -> Unit = {},
) {
    val colors = AingTheme.colors
    val gate by session.serverGate.stateFlow.collectAsState()
    if (social != null && showsSocialFirst(gate, socialForced)) {
        SocialFirstScreen(session, social, socialNotice, onEmailSignIn, modifier)
        return
    }
    CenteredScreen(
        modifier.testTag(SessionTags.LOGIN_SCREEN),
        footer = {
            // 두 길은 글자 단추(채운 단추는 로그인 하나).
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center, modifier = Modifier.fillMaxWidth()) {
                Text(SessionText.signUpPrompt, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                AingButton(SessionText.signUpAction, onSignUp, Modifier.testTag(SessionTags.SIGN_UP), kind = AingButtonKind.Plain, size = AingButtonSize.Sm)
            }
            AingButton(SessionText.forgotPassword, { onPasswordReset(email.text.toString()) }, Modifier.testTag(SessionTags.FORGOT),
                kind = AingButtonKind.Plain, size = AingButtonSize.Sm)
        },
    ) {
        BrandHeader(CharacterMood.Working, APP_DISPLAY_NAME, if (LocalDesktopWording.current) LoginText.ledeDesktop else LoginText.lede)
        EmailSignInForm(session, email, password, onConfirmExit)
    }
}

/** 구글·애플 두 단추만 보이는 첫 화면인가(폰). 서버가 '닫힘'이라고 답했을 때만 아니다 — 답을 모르면 보인다. */
fun showsSocialFirst(gate: ServerGateState, forced: Boolean): Boolean = !gate.socialLoginClosed || forced

/** 〔판 20〕 폰 첫 화면: 아잉이 · 아잉체크 · 한 줄 · 두 단추 · (끊긴 까닭 한 줄) · 글 단추 '이메일 계정으로 로그인'. */
@Composable
private fun SocialFirstScreen(session: SessionStore, social: SocialSignInActions, socialNotice: String?, onEmailSignIn: () -> Unit, modifier: Modifier) {
    val notice by session.noticeFlow.collectAsState()
    CenteredScreen(modifier.testTag(SessionTags.LOGIN_SCREEN)) {
        BrandHeader(CharacterMood.Working, APP_DISPLAY_NAME, LoginText.firstTime)
        SocialSignInSlot(social, Modifier.padding(top = AingDimens.space6).testTag(SocialTags.SLOT))
        (socialNotice ?: notice)?.let { InlineNotice(it, NoticeKind.Error, Modifier.padding(top = AingDimens.space3).testTag(SocialTags.NOTICE)) }
        AingButton(LoginText.emailSignIn, onEmailSignIn, Modifier.padding(top = AingDimens.space4).testTag(SessionTags.EMAIL_SIGN_IN),
            kind = AingButtonKind.Plain, size = AingButtonSize.Md)
    }
}

/** 〔판 20〕 이메일로 만든 계정의 로그인(첫 화면의 글 단추 다음). 뒤로는 부르는 쪽 머리줄 · 시스템 뒤로. */
@Composable
fun EmailSignInScreen(
    session: SessionStore,
    email: TextFieldState,
    password: TextFieldState,
    onPasswordReset: (email: String) -> Unit,
    onConfirmExit: (email: String) -> Unit,
    modifier: Modifier = Modifier,
) {
    CenteredScreen(modifier.testTag(SessionTags.EMAIL_SCREEN)) {
        BrandHeader(CharacterMood.Working, LoginText.emailSignInTitle, null)
        EmailSignInForm(session, email, password, onConfirmExit)
        AingButton(SessionText.forgotPassword, { onPasswordReset(email.text.toString()) }, Modifier.padding(top = AingDimens.space4).testTag(SessionTags.FORGOT),
            kind = AingButtonKind.Plain, size = AingButtonSize.Md)
    }
}

/** 이메일 · 비밀번호 칸 + 실패 한 줄(+ 미확인 계정의 출구) + [로그인]. 이메일 화면과 옛 첫 화면(서버 '닫힘' · Windows)이 함께 쓴다. */
@Composable
private fun EmailSignInForm(session: SessionStore, email: TextFieldState, password: TextFieldState, onConfirmExit: (email: String) -> Unit) {
    val notice by session.noticeFlow.collectAsState()
    val signingIn by session.isSigningInFlow.collectAsState()
    val scope = rememberCoroutineScope()
    fun signIn() {
        val e = email.text.toString()
        val p = password.text.toString()
        scope.launch { session.signIn(e, p) }
    }
    InsetGroup(Modifier.padding(top = AingDimens.space6)) {
        FieldRow("envelope", AppIcon.Mail, divider = true) {
            AingTextInput(email, LoginText.email, Modifier.weight(1f),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false,
                    keyboardType = KeyboardType.Email, imeAction = ImeAction.Next),
                tag = SessionTags.EMAIL)
        }
        FieldRow("lock", AppIcon.Lock, divider = false) {
            AingTextInput(password, LoginText.password, Modifier.weight(1f),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Go),
                onSubmit = ::signIn, secure = true, tag = SessionTags.PASSWORD)
        }
    }
    notice?.let { text ->
        InlineNotice(text, NoticeKind.Error, Modifier.padding(top = AingDimens.space3))
        // INV-MobileSessionViews-1398207e 이식: 미확인 계정의 출구 — 가입 도중 앱을 닫은 사람은 계정만 만들어진 채 미확인이라 로그인하면
        //   "이메일 확인 필요"만 본다. 여기서 코드 화면으로 갈 길이 없으면 그 계정은 운영자가 풀어 주기 전까지 영영 못 쓴다. 판정은 스토어(코어 문장).
        if (SignUpStore.offersConfirmationExit(text)) {
            AingButton(SignUpText.confirmExit, { onConfirmExit(email.text.toString()) }, Modifier.padding(top = AingDimens.space2).testTag(SessionTags.CONFIRM_EXIT),
                kind = AingButtonKind.Plain, size = AingButtonSize.Sm)
        }
    }
    if (LocalPhoneDesign.current) {
        // 〔새 디자인 4단계 · §9〕 [로그인] = 주 단추(채움 lg · 꽉 찬 폭 · 도는 표시) — 옛 초록→청록 그라데이션 캡슐 + 남색 글 없앰(폰만).
        // 글 · 막힘 · 도는 표시 · 꼬리표 그대로. Windows 는 옛 그라데이션 그대로.
        com.yehsung.aingcheck.ui.components.kit.AingButton(
            if (signingIn) LoginText.signingIn else LoginText.signIn, ::signIn, Modifier.padding(top = AingDimens.space4).centeredPrimary().testTag(SessionTags.SIGN_IN),
            kind = com.yehsung.aingcheck.ui.components.kit.ButtonKind.Primary, size = com.yehsung.aingcheck.ui.components.kit.ButtonSize.Lg,
            fillsWidth = true, enabled = !signingIn, isBusy = signingIn,
        )
    } else {
        StartGradientButton(if (signingIn) LoginText.signingIn else LoginText.signIn, ::signIn, enabled = !signingIn, isBusy = signingIn,
            modifier = Modifier.padding(top = AingDimens.space4).testTag(SessionTags.SIGN_IN))
    }
}

/** 입력 줄(기호 칸 24 — 폰 새 모양 22 + 칸). 구분선은 글자 시작점부터. */
@Composable
internal fun FieldRow(sfName: String, fallback: AppIcon, divider: Boolean, content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    val icon = fieldIconWidth()
    GroupRow(dividerInset = if (divider) AingDimens.cardPadding + icon + AingDimens.space3 else null, minHeight = FIELD_ROW_HEIGHT) {
        AingIcon(sf(sfName, fallback), null, size = 20.dp, tint = AingTheme.colors.label2, modifier = Modifier.width(icon))
        content()
    }
}

internal val FIELD_ICON = 24.dp

/** 〔새 디자인 4단계 · §9〕 폰 입력 줄 기호 칸 22(아이폰 iconWidth 24 → 22). Windows 는 옛 24. */
@Composable
internal fun fieldIconWidth(): androidx.compose.ui.unit.Dp = if (LocalPhoneDesign.current) 22.dp else FIELD_ICON
internal val FIELD_ROW_HEIGHT = 52.dp

/**
 * 6자리 코드 입력 그룹(비밀번호 재설정 · 가입 이메일 인증 **공용**): 어디로 보냈는지 두 줄 + 숫자 칸 하나.
 * 보낸 주소는 주소를 잘못 적었을 때 스스로 알아챌 **유일한 단서**라 코드 칸보다 위에 둔다.
 */
@Composable
fun CodeEntryGroup(sentToEmail: String, code: TextFieldState, onSubmit: () -> Unit, modifier: Modifier = Modifier) {
    if (LocalPhoneDesign.current) {
        // 〔새 디자인 4단계 · §9〕 폰: 보낸 주소 칸 + 그 아래 코드 칸 여섯(옛 한 줄 입력칸).
        Column(modifier) {
            InsetGroup { SentToRow(sentToEmail) }
            CodeCells(code, onSubmit, Modifier.padding(top = AingDimens.space3))
        }
        return
    }
    InsetGroup(modifier) {
        SentToRow(sentToEmail)
        FieldRow("number", AppIcon.Tag, divider = false) {
            AingTextInput(code, PasswordResetText.codeLabel, Modifier.weight(1f),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword, imeAction = ImeAction.Go),
                onSubmit = onSubmit, tag = SessionTags.CODE)
        }
    }
}

/** 어디로 보냈는지 두 줄(주소를 잘못 적었을 때 스스로 알아챌 유일한 단서). */
@Composable
private fun SentToRow(sentToEmail: String) {
    val colors = AingTheme.colors
    GroupRow(minHeight = AingDimens.rowHeightTwoLine) {
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
            Text(PasswordResetText.sentTo, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            Text(sentToEmail, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.label,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** 코드 칸 하나(〔새 디자인 4단계 · §9〕 surface · 모서리 14 · 48 × 56 · 간격 8 · 여섯). */
internal object CodeCellMetrics {
    val width = 48.dp
    val height = 56.dp
    val radius = 14.dp
    val gap = 8.dp
}

/**
 * 코드 칸 여섯. 입력은 **보이지 않는 입력칸 하나**가 받는다 — 붙여넣기 · 숫자 자판 · [이동] 제출 · 꼬리표([SessionTags.CODE]) ·
 * 화면 읽기 이름(코드 라벨)이 옛 입력칸과 같다. 칸 여섯은 그 글을 그리기만 한다(누르면 그 입력칸이 받는다).
 * 지금 칸(입력칸에 초점이 있을 때 다음에 채울 칸 — 다 차면 마지막 칸)만 강조색 테 2, 나머지는 머리카락 테.
 */
@Composable
internal fun CodeCells(code: TextFieldState, onSubmit: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    val length = PasswordResetStore.CODE_LENGTH
    // 숫자만 · 여섯 자까지(칸 밖 일곱째 글이 보이지 않게 숨는 일을 막는다 — 검사 · 보내는 값은 옛처럼 스토어가 정규화). 붙여넣은 "123 456" 도 숫자만 남긴다.
    // 입력 변환(InputTransformation)은 쓰지 않는다(조합 중에도 고친다 — 화면 규칙 T1) — 바뀐 뒤 조합이 아닐 때만 고쳐 쓴다(T3).
    LaunchedEffect(code) {
        snapshotFlow { code.text.toString() }.collect { now ->
            val cleaned = PasswordResetStore.normalizedCode(now).take(length)
            if (cleaned != now && !code.isComposing) code.setTextAndPlaceCursorAtEnd(cleaned)
        }
    }
    BasicTextField(
        state = code,
        modifier = modifier.fillMaxWidth().semantics { contentDescription = PasswordResetText.codeLabel }.testTag(SessionTags.CODE),
        textStyle = MaterialTheme.typography.bodyLarge.copy(color = Color.Transparent),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword, imeAction = ImeAction.Go),
        onKeyboardAction = { onSubmit() },
        lineLimits = TextFieldLineLimits.SingleLine,
        interactionSource = interaction,
        cursorBrush = SolidColor(Color.Transparent),
        decorator = { inner ->
            val digits = PasswordResetStore.normalizedCode(code.text.toString())
            Box(Modifier.fillMaxWidth().heightIn(min = CodeCellMetrics.height), contentAlignment = Alignment.Center) {
                // 진짜 입력칸은 보이지 않게 깔아 둔다(자판 · 붙여넣기 · 자동 채우기가 받는 자리). 자리표시는 두지 않는다 — 칸 뒤에 비친다.
                Box(Modifier.matchParentSize().alpha(0f)) { inner() }
                Row(horizontalArrangement = Arrangement.spacedBy(CodeCellMetrics.gap, Alignment.CenterHorizontally), modifier = Modifier.fillMaxWidth()) {
                    for (index in 0 until length) {
                        val isCurrent = focused && index == minOf(digits.length, length - 1)
                        val shape = RoundedCornerShape(CodeCellMetrics.radius)
                        Box(
                            Modifier.weight(1f, fill = false).widthIn(max = CodeCellMetrics.width).fillMaxWidth().heightIn(min = CodeCellMetrics.height)
                                .background(colors.surface, shape)
                                .border(if (isCurrent) 2.dp else AingDimens.hairline, if (isCurrent) colors.accent else colors.stroke, shape),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(digits.getOrNull(index)?.toString() ?: "", style = AingType.type22.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
                                color = colors.label)
                        }
                    }
                }
            }
        },
    )
}

/** "코드가 안 왔나요? [다시 받기 (N초)]" 줄(재설정 · 가입 인증 공용). */
@Composable
fun ResendRow(title: String, enabled: Boolean, onResend: () -> Unit) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        Text(PasswordResetText.resendPrompt, style = MaterialTheme.typography.bodySmall, color = AingTheme.colors.label2)
        AingButton(title, onResend, kind = AingButtonKind.Plain, size = AingButtonSize.Sm, enabled = enabled)
    }
}

/** 가운데 작은 도움말. */
@Composable
internal fun HelpText(text: String, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(text, style = MaterialTheme.typography.bodySmall, color = AingTheme.colors.label2, textAlign = TextAlign.Center)
    }
}
