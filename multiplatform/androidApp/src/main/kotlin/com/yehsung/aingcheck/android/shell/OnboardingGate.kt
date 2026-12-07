// 계약: server-contract.md §1-8 · §3-1(app_bootstrap.me — display_name_pending · age_confirmed · terms_version · suspended · complete_profile) · §13-7(약관 판 글자)
//       WBS WP-04(OnboardingGate 자리 · 정지 띠) · WP-16(별명 정하기 단계 · 대결 중 미루기 — 덧붙임 6 ②) · A-22 · 판 10 배치 B안(layout-B.md — 정지 띠는 지금 · 나 탭 위)
//       인계 android-social-login-handoff.md §5(대결 중이면 판이 끝난 뒤로 미룬다 — 판 화면 위에 덮지 않음)
//
// 〔판 10 WP-04 · WP-16〕 로그인 뒤 탭 **앞**의 문. 차례: ① 별명 정하기(구글·애플 첫 로그인 — `me.display_name_pending`, ok 까지 탭을 막는다) →
// ② 만 14세 · 새 약관 판 한 번 확인(group 모드에서만 — **대결이 흐르거나 대결 화면이 떠 있으면 탭을 그대로 두고 판이 끝난 뒤로 미룬다**) → ③ 탭.
// 별명 단계에서 동의한 판은 ②가 다시 묻지 않는다(서버 문 다시 읽기가 오기 전에도). 정지 띠의 자리 판정도 여기 둔다(셸이 위 막대 자리에 그린다).
// 〔판 10 · 대표 #d_OmMkwSxy2YaR〕 ②의 '만 14세가 안 됐어요' 단계(아이폰 GroupConsentScreen 과 같다): [로그아웃] = 보통 로그아웃 ·
// [계정 삭제] = **지금 있는 계정 삭제 화면**(AccountDeletionRouteScreen — 비밀번호 · 구글·애플 재로그인 갈래 그대로)을 이 문 안에 띄운다
// (탭 · NavHost 가 아직 없다 — 아이폰도 확인 덮개 위 시트) · [돌아가기] · 시스템 뒤로 = 체크 단계로. 삭제 화면의 ✕ · 뒤로는 under14 단계로 돌아온다.
// 〔판 14 · A04 · 대표 #d_L1GVZpIsbMRG〕 ③ 처음 쓰는 사람 첫 안내(넘기는 네 장 — 이 기기에서 새로 가입한 계정에게 한 번, FirstRunGuideStore) → ④ 탭.
// 마지막 장 [알림 켜기] = 알림 설명 시트와 같은 권한 창(PhonePushCoordinator.guideAllow) · [나중에] · [건너뛰기] = 시트 "나중에"(7일 쉼 — guideLater).
// 안내가 떠 있는 동안 조정자가 띄운 설명 시트는 그 고름으로 거둔다(탭이 서자마자 같은 것을 또 묻지 않게). 별명 단계처럼 대결 중 미루기는 없다 —
// 안내는 탭이 처음 서기 전에만 서므로 이 기기에 판이 있을 수 없다.
package com.yehsung.aingcheck.android.shell

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.android.nav.AppScreens
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.screens.account.AccountDeletionRouteScreen
import com.yehsung.aingcheck.android.screens.account.AndroidAccountCleanup
import com.yehsung.aingcheck.android.screens.session.LaunchEntry
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore
import com.yehsung.aingcheck.core.session.onboarding.FirstRunGuideRules
import com.yehsung.aingcheck.core.session.onboarding.ProfileCompletionStore
import com.yehsung.aingcheck.core.stores.games.defersOnboardingPrompt
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.signOut
import com.yehsung.aingcheck.ui.screens.session.AgeTermsConfirmScreen
import com.yehsung.aingcheck.ui.screens.session.FirstRunGuidePages
import com.yehsung.aingcheck.ui.screens.session.rememberFirstRunGuideState
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** 온보딩 문의 단계. */
@Suppress("EnumEntryName")
enum class OnboardingStep {
    /** 방금 구글·애플로 들인 계정의 첫 `app_bootstrap` 을 기다린다(잠깐 — [OnboardingGateRules.BOOTSTRAP_WAIT_MILLIS] 뒤에는 넘어간다). */
    loading,

    /** 별명 정하기(`me.display_name_pending` — 구글·애플 첫 로그인의 임시 별명). 화면이 붙었을 때만 선다(셸 시험 · 데스크톱은 없음). */
    displayName,

    /** 만 14세 · 새 약관 판 한 번 확인(`confirm_age`). */
    ageTerms,

    /** 〔판 14 · A04〕 처음 쓰는 사람 첫 안내(넘기는 네 장). */
    firstRunGuide,

    /** 탭. */
    tabs,
}

/** 온보딩 문 · 정지 띠 자리 판정(순수 — 시험이 잰다). */
object OnboardingGateRules {
    /** 별명을 아직 안 정한 계정인가(모드와 무관 — 소셜 가입이 생기는 판부터 참이 된다). */
    fun displayNamePending(state: ServerGateState): Boolean = state.me?.displayNamePending == true

    /**
     * 지금 그릴 단계. [pendingTermsVersion] 은 한 번 확인 스토어의 판정(null = 안 띄움). [hasDisplayNameStep] 은 별명 화면이 붙었는지(없으면 false —
     * 화면이 없는 단계로 사람을 가두지 않는다). [needsProfile] 은 별명 스토어 판정(기본 = 서버 문 그대로 — 마친 뒤 다시 읽기 전에는 스토어가 내린다).
     * [defersConfirm] 은 대결이 흐르거나 대결 화면이 떠 있는가 — 그동안 한 번 확인을 세우지 않는다(탭 · 판 화면 그대로). 단 확인 화면이 **이미 서 있으면**
     * ([confirmShowing]) 그대로 둔다 — 다른 기기 판 id 가 늦게 와도 체크하던 화면이 탭으로 튀지 않게(탭이 막혀 있어 이 기기는 판을 열 수 없다).
     * 별명 단계는 미루지 않는다 — 별명을 정하기 전에는 탭에 들어갈 수 없어 이 기기에 판이 없다.
     */
    fun step(
        state: ServerGateState,
        pendingTermsVersion: String?,
        hasDisplayNameStep: Boolean,
        needsProfile: Boolean = displayNamePending(state),
        defersConfirm: Boolean = false,
        confirmShowing: Boolean = false,
        awaitingBootstrap: Boolean = false,
        firstRunGuidePending: Boolean = false,
    ): OnboardingStep = when {
        hasDisplayNameStep && awaitingBootstrap -> OnboardingStep.loading
        hasDisplayNameStep && needsProfile -> OnboardingStep.displayName
        pendingTermsVersion != null && (confirmShowing || !defersConfirm) -> OnboardingStep.ageTerms
        firstRunGuidePending -> OnboardingStep.firstRunGuide
        else -> OnboardingStep.tabs
    }

    /** 미루는 동안 다시 볼 간격(서버가 말한 진행 판 id 처럼 Compose 상태가 아닌 값이 섞여 있다). */
    const val DEFER_POLL_MILLIS: Long = 1_000

    /** 방금 소셜로 들인 계정의 첫 서버 문을 기다리는 상한(못 받으면 — 망 · 옛 서버 — 탭으로 넘어간다. 다음 다시 읽기가 별명 단계를 세운다). */
    const val BOOTSTRAP_WAIT_MILLIS: Long = 5_000

    /** 방금 구글·애플로 들인 계정인데 그 계정의 `app_bootstrap` 을 아직 못 받았다(별명 단계를 알 수 없다). */
    fun awaitingSocialBootstrap(state: ServerGateState, socialAccount: String?): Boolean =
        state.accountID != null && state.accountID == socialAccount && state.bootstrap == null

    /** 별명 단계에서 마친 판을 한 번 확인의 '마침'으로 옮긴다(같은 판을 두 번 묻지 않게). 한 번 확인 쪽이 따로 마쳤으면 그것이 먼저다. */
    fun confirmSettled(confirm: AgeTermsConfirmStore.Settled?, profile: ProfileCompletionStore.Settled?): AgeTermsConfirmStore.Settled? =
        confirm ?: profile?.let { AgeTermsConfirmStore.Settled(it.userID, it.termsVersion) }

    /** 정지 띠를 이 화면 위에 달까 — 정지 중이고 지금 탭 · 나 탭 **뿌리**일 때만(B안). [current] 는 `CurrentDest.of(entry)`. */
    fun showsSuspendedBanner(current: Any?, suspended: Boolean): Boolean = suspended && (current == Dest.NowHome || current == Dest.MeHome)
}

/**
 * 탭 앞의 문. [displayNameStep] 은 별명 정하기 화면(계정마다 한 벌인 [ProfileCompletionStore] 를 받는다 — 셸 시험은 null 이라 단계를 건너뛴다).
 * 탭이 아닌 단계를 그리는 동안은 보이는 라우트를 null 로 알린다(푸시 숨김 판정이 탭 화면을 보고 있다고 여기지 않게).
 */
@Composable
internal fun OnboardingGate(
    app: AppScreens,
    onVisibleRoute: (AingRoute?) -> Unit,
    displayNameStep: (@Composable (ProfileCompletionStore) -> Unit)? = null,
    tabs: @Composable () -> Unit,
) {
    val session = app.phone.session
    val gate by session.serverGate.stateFlow.collectAsState()
    // 계정마다 한 벌(체크 칸 · 별명 칸 · '마침' 기록이 다음 계정에 새지 않게).
    val confirm = remember(session, gate.accountID) { AgeTermsConfirmStore(session) }
    val profile = remember(session, gate.accountID) { ProfileCompletionStore(session) }
    val confirmSettled by confirm.settledFlow.collectAsState()
    val profileSettled by profile.settledFlow.collectAsState()
    val pending = confirm.pendingTermsVersion(gate, OnboardingGateRules.confirmSettled(confirmSettled, profileSettled))
    // 판이 내려가거나 바뀌면 '만 14세가 안 됐어요' 단계를 지운다(아이폰 applyConsent — 새 판은 체크 단계부터).
    LaunchedEffect(confirm, pending) { confirm.syncPending(pending) }
    // 대결 중 미루기: 판 · 대결 화면을 1초마다 다시 본다(미루는 동안만). 확인 화면이 한 번 서면 그대로 둔다.
    var pollTick by remember(gate.accountID) { mutableIntStateOf(0) }
    var confirmShowing by remember(gate.accountID) { mutableStateOf(false) }
    val defers = key(pollTick) { pending != null && app.phone.games.defersOnboardingPrompt }
    LaunchedEffect(defers) {
        while (defers) {
            delay(OnboardingGateRules.DEFER_POLL_MILLIS)
            pollTick += 1
        }
    }
    // 방금 구글·애플로 들인 계정: 첫 서버 문(별명 단계 여부)을 잠깐 기다린다 — 새 가입자가 별명 화면 전에 탭을 보지 않게.
    val socialAccount by (app.social?.signedInAccountFlow ?: noSocialAccount).collectAsState()
    var bootstrapWaitOver by remember(gate.accountID) { mutableStateOf(false) }
    val awaitingBootstrap = !bootstrapWaitOver && OnboardingGateRules.awaitingSocialBootstrap(gate, socialAccount)
    LaunchedEffect(awaitingBootstrap) {
        if (awaitingBootstrap) {
            delay(OnboardingGateRules.BOOTSTRAP_WAIT_MILLIS)
            bootstrapWaitOver = true
        }
    }
    val scope = rememberCoroutineScope()
    val guide = session.firstRunGuide
    val guidePendingUser by guide.pendingUserFlow.collectAsState()
    val step = OnboardingGateRules.step(
        gate, pending, hasDisplayNameStep = displayNameStep != null,
        needsProfile = profile.needsProfile(gate, profileSettled), defersConfirm = defers, confirmShowing = confirmShowing,
        awaitingBootstrap = awaitingBootstrap,
        firstRunGuidePending = FirstRunGuideRules.pending(guidePendingUser, gate.accountID),
    )
    SideEffect { confirmShowing = step == OnboardingStep.ageTerms }
    when (step) {
        OnboardingStep.loading -> {
            LaunchedEffect(Unit) { onVisibleRoute(null) }
            LaunchEntry()
        }
        OnboardingStep.displayName -> {
            LaunchedEffect(Unit) { onVisibleRoute(null) }
            displayNameStep?.invoke(profile)
        }
        OnboardingStep.ageTerms -> {
            LaunchedEffect(Unit) { onVisibleRoute(null) }
            AgeTermsStep(confirm, pending ?: "", app.phone.me, app.accountCleanup, onSignOut = { scope.launch { app.phone.me.signOut() } })
        }
        OnboardingStep.firstRunGuide -> {
            LaunchedEffect(Unit) { onVisibleRoute(null) }
            val account = gate.accountID
            FirstRunGuideStep(
                // 시트 거두기가 첫 멈춤 전에 끝나게(UNDISPATCHED) — 안내가 닫혀 탭이 서는 순간 설명 시트가 남아 있지 않다.
                onAllow = {
                    scope.launch(start = CoroutineStart.UNDISPATCHED) { app.phone.push.guideAllow() }
                    guide.finish(account)
                },
                onLater = {
                    app.phone.push.guideLater()
                    guide.finish(account)
                },
            )
        }
        OnboardingStep.tabs -> tabs()
    }
}

/** 첫 안내 단계. 시스템 뒤로 = 앞 장(첫 장이면 시스템에 맡긴다 — 앱이 닫혀도 안내는 다음에 다시 선다). [건너뛰기]는 [나중에]와 같다. */
@Composable
internal fun FirstRunGuideStep(onAllow: () -> Unit, onLater: () -> Unit) {
    val state = rememberFirstRunGuideState()
    val scope = rememberCoroutineScope()
    BackHandler(enabled = state.currentPage > 0) { scope.launch { state.animateScrollToPage(state.currentPage - 1) } }
    Box(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
        FirstRunGuidePages(
            state,
            onSkip = onLater,
            onAllow = onAllow,
            onLater = onLater,
            modifier = Modifier.windowInsetsPadding(WindowInsets.safeDrawing),
        )
    }
}

/**
 * 한 번 확인 단계(ask ↔ under14)와 그 위의 계정 삭제 화면. [onSignOut] 은 보통 로그아웃(셸이 `MeStore.signOut` 을 띄운다 — confirm_age 는 부르지 않는다).
 * [계정 삭제]는 설정의 그 목적지와 **같은 화면**(AccountDeletionRouteScreen)을 연다 — 탭 막대 · 셸 여백이 없는 자리라 시스템 막대 · 키보드 몫 여백만 입힌다.
 * 삭제가 끝나면 세션이 로그아웃 단계로 바뀌어 셸이 로그인 화면으로 간다(이 문은 내려간다). 도는 중에는 ✕ · 뒤로가 닫지 않는다(그 화면의 규칙 그대로).
 */
@Composable
internal fun AgeTermsStep(
    confirm: AgeTermsConfirmStore,
    termsVersion: String,
    me: MeStore,
    cleanup: AndroidAccountCleanup,
    onSignOut: () -> Unit,
) {
    var deleting by remember(confirm) { mutableStateOf(false) }
    if (deleting) {
        val close = { deleting = false }
        Box(Modifier.fillMaxSize().background(AingTheme.colors.background).windowInsetsPadding(WindowInsets.safeDrawing)) {
            AccountDeletionRouteScreen(me, cleanup, onClose = close)
        }
        // 설정에서 연 삭제 화면은 뒤로가 목적지를 내린다 — 여기서는 under14 단계로 돌아온다(도는 중이면 그 화면의 BackHandler 가 먹는다).
        BackHandler(enabled = !me.isDeletingAccount, onBack = close)
    } else {
        val choice by confirm.under14Flow.collectAsState()
        // under14 단계의 시스템 뒤로 = [돌아가기](앱을 닫지 않는다). 체크 단계는 지금처럼 시스템에 맡긴다.
        BackHandler(enabled = confirm.stage(termsVersion, choice) == AgeTermsConfirmStore.Stage.under14) { confirm.backFromUnder14() }
        AgeTermsConfirmScreen(confirm, termsVersion, onSignOut = onSignOut, onDeleteAccount = { deleting = true })
    }
}

/** 소셜 로그인 스토어가 없는 조립(셸 시험 · 계측 스텁)의 빈 값. */
private val noSocialAccount: StateFlow<String?> = MutableStateFlow(null)
