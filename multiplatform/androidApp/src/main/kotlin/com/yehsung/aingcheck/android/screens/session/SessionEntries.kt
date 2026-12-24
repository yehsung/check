// 원본: Sources/CheckMobileKit/Session/MobileSessionViews.swift @ 3bd04bd (MobileLoginView 의 NavigationStack — 가입·재설정이 로그인 위에 쌓인다)
// 원본: Sources/CheckMobileKit/App/MobileRootView.swift @ 3bd04bd (루트 단계 분기: 실행 중 → 업데이트 필요 → 로그인 → 탭)
// 원본: Sources/CheckMobileKit/Session/MobileAuthRoute.swift @ 3bd04bd (로그인 아래 화면의 경로 원소)
//
// 세션 단계 진입 함수. 루트 분기(SessionStore.phase → 화면)는 셸·조립(K11) 몫이고, 여기는 단계마다 그릴 것만 낸다.
// 로그인 아래 화면(가입 · 가입 인증코드 · 재설정)은 iOS 처럼 **로그인 화면이 자기 스택에 쌓는다**([SignedOutEntry]) — 지금 입력한 이메일을
// 그대로 들고 가야 해서(Dest.SignUp·PasswordReset 에는 인자가 없다) 셸 목적지 대신 이 스택을 쓴다(assembly.md). 시스템 뒤로가기는 한 칸씩 뺀다.
package com.yehsung.aingcheck.android.screens.session

import com.yehsung.aingcheck.ui.screens.session.showsSocialFirst
import com.yehsung.aingcheck.ui.screens.session.EmailSignInScreen
import com.yehsung.aingcheck.ui.components.kit.SubpageHeader
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.layout.Column
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import com.yehsung.aingcheck.android.auth.SocialLoginDebugOverride
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.session.AuthRoute
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionText
import com.yehsung.aingcheck.core.session.app.AppLinks
import com.yehsung.aingcheck.core.session.reset.PasswordResetStore
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.ui.screens.session.LaunchScreen
import com.yehsung.aingcheck.ui.screens.session.LoginScreen
import com.yehsung.aingcheck.ui.screens.session.PasswordResetScreen
import com.yehsung.aingcheck.ui.screens.session.SessionGraphemes
import com.yehsung.aingcheck.ui.screens.session.SignUpScreen
import com.yehsung.aingcheck.ui.screens.session.SocialSignInActions
import com.yehsung.aingcheck.ui.screens.session.UpdateRequiredScreen
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/**
 * 로그인 아래 화면 경로를 글자로(프로세스 죽음 뒤에도 남게 — rememberSaveable). 이메일은 경로에 들어간다(그 화면의 입력값이다).
 * `email` · `signup` · `confirm:<email>` · `reset:<email>`. 모르는 모양은 null.
 * 〔판 10 WP-04〕 팀 만들기 모드 가입(`signup:create`)은 없어졌다 — 판 9 에서 저장된 그 글자는 그냥 가입 화면으로 연다(프로세스 복원 · 업데이트 직후).
 */
object AuthRouteCodec {
    fun encode(route: AuthRoute): String = when (route) {
        AuthRoute.EmailSignIn -> "email"
        AuthRoute.SignUp -> "signup"
        is AuthRoute.SignUpConfirm -> "confirm:${route.email}"
        AuthRoute.PasswordReset -> "reset:"
    }

    fun decode(raw: String): AuthRoute? = when {
        raw == "email" -> AuthRoute.EmailSignIn
        raw == "signup" || raw == "signup:create" -> AuthRoute.SignUp
        raw.startsWith("confirm:") -> AuthRoute.SignUpConfirm(raw.removePrefix("confirm:"))
        raw.startsWith("reset:") -> AuthRoute.PasswordReset
        else -> null
    }

    /** 재설정 화면에 들고 갈 이메일(경로 글자에 실어 둔 값). */
    fun resetEmail(raw: String): String? = if (raw.startsWith("reset:")) raw.removePrefix("reset:") else null

    fun resetWith(email: String): String = "reset:$email"
}

/**
 * 〔판 10 · WP-13 검토〕 로그인 전에 받은 초대 링크의 코드를 가입 화면 초대 칸에 채울지(채울 코드 · 아니면 null).
 * 초대 칸이 **보이는** 가입 폼으로 왔을 때만 채운다. 코드 화면으로 바로 온 갈래([confirmEmail] — 로그인의 '이메일 확인 필요' 출구)는 칸을 그리지 않는데,
 * 거기 채우면 코드 확인 뒤 가입 마무리(SignUpStore.continueAfterSession)가 **보이지 않는 칸**으로 미리보기 없이 합류(join_team · team_join)해 버리고
 * 쥐고 있던 링크까지 지운다. 채우지 않으면 링크는 앱 모델이 쥔 채로 남아 로그인 뒤 들어가기 시트(group) · 판 9 합류 카드(legacy)로 열린다.
 */
object SignUpInvitePrefill {
    fun code(confirmEmail: String?, inviteCode: String?, fieldCode: String): String? =
        if (confirmEmail == null && !inviteCode.isNullOrEmpty() && fieldCode != inviteCode) inviteCode else null
}

/** 실행 중(SessionPhase.Launching). */
@Composable
fun LaunchEntry(modifier: Modifier = Modifier) = LaunchScreen(modifier)

/**
 * 업데이트 필요(SessionPhase.NeedsUpdate). 단추는 Play 상세 https 주소(iOS 의 https 교훈 — 스토어 앱이 없으면 브라우저가 연다).
 * [currentBuild] 는 이 빌드 번호(조립의 ClientIdentity.build).
 * 〔판 10〕 [message] = 세션 `updateMessage`(서버 문지기 거절이면 서버 문구 → 기본 문구, 최소 빌드 막기면 null → 지금 본문). 제목은 그대로
 * `SessionText.updateTitle`. [minBuild] 를 모르면 '필요한 빌드' 줄을 숨긴다.
 */
@Composable
fun UpdateRequiredEntry(minBuild: Long?, currentBuild: Long, modifier: Modifier = Modifier, message: String? = null) {
    val context = LocalContext.current
    val destination = AppLinks.updateDestination(ClientPlatform.ANDROID)
    UpdateRequiredScreen(
        minBuild = minBuild,
        currentBuild = currentBuild,
        body = message ?: SessionText.updateBody(ClientPlatform.ANDROID),
        buttonTitle = destination?.let { SessionText.updateButton(ClientPlatform.ANDROID) },
        onOpenStore = {
            destination?.let { url ->
                try {
                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (_: ActivityNotFoundException) {
                    // 열 앱이 없다 — 화면은 그대로(빌드 번호 두 줄이 할 일을 말한다).
                }
            }
        },
        modifier = modifier,
    )
}

/**
 * 로그아웃 단계 전체(SessionPhase.SignedOut): 로그인 + 그 위에 쌓이는 가입 · 인증코드 · 재설정. [initialRoute] 는 데모·딥링크용 시작 경로.
 * 로그인에 성공하면 세션 단계가 SignedIn 으로 바뀌어 셸이 탭을 그린다(이 함수는 사라진다).
 * 〔판 10 · WP-13〕 [inviteCode] = 로그인 전에 받은 초대 링크의 코드(앱 모델이 쥔다) — 가입 화면 초대 칸에 채운다. 가입이 그 칸으로 합류를 해 보면
 * [onInviteUsed](앱 모델이 쥔 링크를 지운다). 로그인으로 가면 앱 모델이 로그인 뒤 들어가기 시트를 연다.
 */
@Composable
fun SignedOutEntry(
    session: SessionStore,
    initialRoute: AuthRoute? = null,
    modifier: Modifier = Modifier,
    inviteCode: String? = null,
    onInviteUsed: () -> Unit = {},
) {
    var stack by rememberSaveable(stateSaver = listSaver<List<String>, String>({ it }, { it })) {
        mutableStateOf(listOfNotNull(initialRoute?.let(AuthRouteCodec::encode)))
    }
    // 〔판 20〕 친 이메일 · 비밀번호는 여기서 쥔다 — 이메일 화면 위에 재설정 · 코드 화면이 쌓였다 돌아와도 그대로다.
    val email = rememberTextFieldState(session.storedEmail ?: "")
    val password = rememberTextFieldState()
    /** 이메일 화면으로 가는 동안 맡아 둔 첫 화면의 한 줄(로그인이 끊긴 까닭). 이메일 실패 글이 같은 칸([SessionStore.notice])을 쓴다. */
    var firstNotice by rememberSaveable { mutableStateOf<String?>(null) }
    val gate by session.serverGate.stateFlow.collectAsState()
    val socialForced by SocialLoginDebugOverride.forced.collectAsState()
    val showsSocial = showsSocialFirst(gate, socialForced)
    // 구글 · 애플이 보이는 때면 새 가입은 두 단추로만 받는다 — 켠 뒤에 열렸거나, 옛 판이 저장해 둔 가입 화면으로 되살아났으면 첫 화면으로.
    LaunchedEffect(showsSocial) { if (showsSocial && stack.firstOrNull()?.let(AuthRouteCodec::decode) == AuthRoute.SignUp) stack = emptyList() }
    val top = stack.lastOrNull()
    val route = top?.let(AuthRouteCodec::decode)
    fun back() {
        if (route == AuthRoute.EmailSignIn) {
            // 이메일 실패 글과 친 비밀번호는 첫 화면으로 따라오지 않는다. 이메일은 남긴다.
            session.notice = firstNotice
            firstNotice = null
            password.clearText()
        }
        stack = stack.dropLast(1)
    }
    BackHandler(enabled = top != null) { back() }
    if (route != null) {
        // 아래 화면들의 '뒤로'(아이폰과 같은 자리). 첫 화면에는 없다.
        Column(modifier.fillMaxSize().background(AingTheme.colors.background).statusBarsPadding()) {
            SubpageHeader("", onBack = ::back)
            val below = Modifier.weight(1f)
            when (route) {
                AuthRoute.EmailSignIn -> EmailSignInScreen(
                    session, email, password,
                    onPasswordReset = { typed -> stack = stack + AuthRouteCodec.resetWith(typed) },
                    onConfirmExit = { typed -> stack = stack + AuthRouteCodec.encode(AuthRoute.SignUpConfirm(typed)) },
                    modifier = below,
                )
                AuthRoute.SignUp -> SignUpEntry(
                    session, confirmEmail = null, modifier = below, onBackToLogin = ::back, inviteCode = inviteCode, onInviteUsed = onInviteUsed,
                )
                is AuthRoute.SignUpConfirm -> SignUpEntry(
                    session, confirmEmail = route.email, modifier = below, onBackToLogin = ::back, inviteCode = inviteCode, onInviteUsed = onInviteUsed,
                )
                AuthRoute.PasswordReset -> PasswordResetEntry(session, AuthRouteCodec.resetEmail(top) ?: "", modifier = below)
            }
        }
        return
    }
    LoginEntry(
        session,
        onSignUp = { stack = stack + AuthRouteCodec.encode(AuthRoute.SignUp) },
        onPasswordReset = { typed -> stack = stack + AuthRouteCodec.resetWith(typed) },
        onConfirmExit = { typed -> stack = stack + AuthRouteCodec.encode(AuthRoute.SignUpConfirm(typed)) },
        modifier = modifier,
        socialForced = socialForced,
        email = email,
        password = password,
        onEmailSignIn = {
            firstNotice = session.notice
            session.notice = null
            stack = stack + AuthRouteCodec.encode(AuthRoute.EmailSignIn)
        },
    )
}

/**
 * 로그인(Dest.Login). 아래 화면으로 가는 길 셋은 부르는 쪽이 정한다.
 * 〔판 20〕 구글·애플 단추([social] — 셸이 내린 소셜 로그인 스토어) 둘과 [onEmailSignIn] 글 단추만 있다. 서버가 닫혔다고 답하면 옛 화면(이메일 칸). 화면이 사라지면(로그인됨) 소셜 한 줄을 지운다 — 기다리는 브라우저 로그인은 버리지 않는다(Activity 가 다시 서도 복귀를 받게).
 * [socialForced] 는 debug 변형 · QA 시험 판의 시험 스위치(SocialLoginDebugOverride — stub · 보통 release 는 늘 false): 켜는 날 전에도 단추를 그린다.
 * [qaBuild] 는 QA 시험 판(release-android.sh qa — 11-28 대표 #d_f2ORsvVLohMK)일 때만 true: 오른쪽 위에 '시험용' 표식을 단다. 그 밖은 지금 화면 그대로다.
 */
@Composable
fun LoginEntry(
    session: SessionStore,
    onSignUp: () -> Unit,
    onPasswordReset: (email: String) -> Unit,
    onConfirmExit: (email: String) -> Unit,
    modifier: Modifier = Modifier,
    social: SocialSignInActions = rememberSocialSignInActions(),
    socialNotice: String? = rememberSocialSignInNotice(),
    socialForced: Boolean = SocialLoginDebugOverride.forced.collectAsState().value,
    qaBuild: Boolean = SocialLoginDebugOverride.qaBuild(),
    email: TextFieldState = rememberTextFieldState(session.storedEmail ?: ""),
    password: TextFieldState = rememberTextFieldState(),
    onEmailSignIn: () -> Unit = {},
) {
    val store = LocalSocialSignIn.current
    DisposableEffect(store) { onDispose { store?.clearNotice() } }
    if (!qaBuild) {
        LoginScreen(session, onSignUp, onPasswordReset, onConfirmExit, modifier, email, password, social, socialNotice, socialForced, onEmailSignIn)
    } else {
        Box(modifier.fillMaxSize()) {
            LoginScreen(session, onSignUp, onPasswordReset, onConfirmExit, Modifier, email, password, social, socialNotice, socialForced, onEmailSignIn)
            QaBuildMarker(Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(top = AingDimens.space2, end = AingDimens.sideMargin))
        }
    }
}

/** QA 시험 판 표식 — 작은 '시험용' 꼬리표(로그인 화면 오른쪽 위). 운영 서버를 가리키는 판이라 Play 판과 한눈에 갈리게 한다. */
@Composable
internal fun QaBuildMarker(modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Text(
        SocialLoginDebugOverride.QA_MARKER_TEXT,
        style = MaterialTheme.typography.labelMedium,
        color = colors.danger,
        modifier = modifier
            .testTag(SocialLoginDebugOverride.QA_MARKER_TAG)
            .background(colors.dangerTint, RoundedCornerShape(percent = 50))
            .padding(horizontal = AingDimens.space2, vertical = AingDimens.space1),
    )
}

/**
 * 가입(Dest.SignUp). [confirmEmail] 이 있으면 미확인 계정의 출구 — 코드 단계로 연다. 스토어는 화면이 사는 동안 하나.
 * 〔판 10 WP-04 · WP-16〕 켜는 날부터(서버 문 `social_login`) 화면은 구글·애플 단추만 그린다 — 누르면 셸이 내린 소셜 로그인 스토어가 브라우저 로그인을 한다
 * (§13-5 — 그날부터 서버는 이메일 새 가입을 거절한다). [onBackToLogin] 은 소셜 가입 화면의 [로그인으로 돌아가기](이메일 계정은 로그인만).
 */
@Composable
fun SignUpEntry(
    session: SessionStore,
    confirmEmail: String?,
    modifier: Modifier = Modifier,
    onBackToLogin: (() -> Unit)? = null,
    social: SocialSignInActions = rememberSocialSignInActions(),
    socialNotice: String? = rememberSocialSignInNotice(),
    inviteCode: String? = null,
    onInviteUsed: () -> Unit = {},
) {
    val store = remember(session, confirmEmail) { SignUpStore(session) }
    // 〔판 10 · WP-13〕 로그인 전에 받은 초대 링크 → 초대 칸(선택)에 채운다. 화면이 떠 있는 동안 새 링크가 와도 칸이 따라온다(TeamJoinForm.prefillCode).
    // 코드 화면으로 바로 온 갈래(로그인의 '이메일 확인 필요' 출구)는 채우지 않는다 — SignUpInvitePrefill.
    LaunchedEffect(store, inviteCode) {
        SignUpInvitePrefill.code(confirmEmail, inviteCode, store.teamForm.teamCode.value)?.let(store.teamForm::prefillCode)
    }
    val usedInvite by rememberUpdatedState(onInviteUsed)
    DisposableEffect(store) {
        store.onInviteCodeUsed = { usedInvite() }
        onDispose { store.onInviteCodeUsed = null }
    }
    SignUpScreen(store, confirmEmail, modifier, social = social, onBackToLogin = onBackToLogin, socialNotice = socialNotice)
}

/** 비밀번호 재설정(Dest.PasswordReset). [email] 은 로그인 화면에 쳐 둔 값. */
@Composable
fun PasswordResetEntry(session: SessionStore, email: String, modifier: Modifier = Modifier) {
    val store = remember(session, email) { PasswordResetStore(session, email, SessionGraphemes) }
    PasswordResetScreen(store, modifier)
}
