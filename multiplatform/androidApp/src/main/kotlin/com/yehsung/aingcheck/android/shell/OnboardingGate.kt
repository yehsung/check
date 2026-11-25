// 계약: server-contract.md §1-8 · §3-1(app_bootstrap.me — display_name_pending · age_confirmed · terms_version · suspended) · §13-7(약관 판 글자)
//       WBS WP-04(OnboardingGate 자리 · 정지 띠) · WP-16(별명 정하기 단계) · A-22 · 판 10 배치 B안(layout-B.md — 정지 띠는 지금 · 나 탭 위)
//
// 〔판 10 WP-04〕 로그인 뒤 탭 **앞**의 문. 차례: ① 별명 정하기(구글·애플 첫 로그인 — WP-16 이 화면을 단다, 지금은 자리만) → ② 만 14세 · 새 약관 판
// 한 번 확인(group 모드에서만) → ③ 탭. 정지 띠의 자리 판정도 여기 둔다(셸이 위 막대 자리에 그린다).
package com.yehsung.aingcheck.android.shell

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import com.yehsung.aingcheck.android.nav.AppScreens
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore
import com.yehsung.aingcheck.core.stores.me.signOut
import com.yehsung.aingcheck.ui.screens.session.AgeTermsConfirmScreen
import kotlinx.coroutines.launch

/** 온보딩 문의 단계. */
@Suppress("EnumEntryName")
enum class OnboardingStep {
    /** 별명 정하기(`me.display_name_pending` — 구글·애플 첫 로그인의 임시 별명). WP-16 이 화면을 줄 때만 선다. */
    displayName,

    /** 만 14세 · 새 약관 판 한 번 확인(`confirm_age`). */
    ageTerms,

    /** 탭. */
    tabs,
}

/** 온보딩 문 · 정지 띠 자리 판정(순수 — 시험이 잰다). */
object OnboardingGateRules {
    /** 별명을 아직 안 정한 계정인가(모드와 무관 — 소셜 가입이 생기는 판부터 참이 된다). */
    fun displayNamePending(state: ServerGateState): Boolean = state.me?.displayNamePending == true

    /**
     * 지금 그릴 단계. [pendingTermsVersion] 은 한 번 확인 스토어의 판정(null = 안 띄움). [hasDisplayNameStep] 은 별명 화면이 붙었는지(WP-16 전 false —
     * 화면이 없는 단계로 사람을 가두지 않는다).
     */
    fun step(state: ServerGateState, pendingTermsVersion: String?, hasDisplayNameStep: Boolean): OnboardingStep = when {
        hasDisplayNameStep && displayNamePending(state) -> OnboardingStep.displayName
        pendingTermsVersion != null -> OnboardingStep.ageTerms
        else -> OnboardingStep.tabs
    }

    /** 정지 띠를 이 화면 위에 달까 — 정지 중이고 지금 탭 · 나 탭 **뿌리**일 때만(B안). [current] 는 `CurrentDest.of(entry)`. */
    fun showsSuspendedBanner(current: Any?, suspended: Boolean): Boolean = suspended && (current == Dest.NowHome || current == Dest.MeHome)
}

/**
 * 탭 앞의 문. [displayNameStep] 은 WP-16 이 넘길 별명 정하기 화면(그 전엔 null — 단계를 건너뛴다). 탭이 아닌 단계를 그리는 동안은 보이는 라우트를
 * null 로 알린다(푸시 숨김 판정이 탭 화면을 보고 있다고 여기지 않게).
 */
@Composable
internal fun OnboardingGate(
    app: AppScreens,
    onVisibleRoute: (AingRoute?) -> Unit,
    displayNameStep: (@Composable () -> Unit)? = null,
    tabs: @Composable () -> Unit,
) {
    val session = app.phone.session
    val gate by session.serverGate.stateFlow.collectAsState()
    // 계정마다 한 벌(체크 칸 · '마침' 기록이 다음 계정에 새지 않게).
    val confirm = remember(session, gate.accountID) { AgeTermsConfirmStore(session) }
    val settled by confirm.settledFlow.collectAsState()
    val pending = confirm.pendingTermsVersion(gate, settled)
    val scope = rememberCoroutineScope()
    when (OnboardingGateRules.step(gate, pending, hasDisplayNameStep = displayNameStep != null)) {
        OnboardingStep.displayName -> {
            LaunchedEffect(Unit) { onVisibleRoute(null) }
            displayNameStep?.invoke()
        }
        OnboardingStep.ageTerms -> {
            LaunchedEffect(Unit) { onVisibleRoute(null) }
            AgeTermsConfirmScreen(confirm, pending ?: "", onSignOut = { scope.launch { app.phone.me.signOut() } })
        }
        OnboardingStep.tabs -> tabs()
    }
}
