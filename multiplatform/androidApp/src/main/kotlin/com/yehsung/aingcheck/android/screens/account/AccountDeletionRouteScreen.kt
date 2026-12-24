// 원본: Sources/CheckMobileKit/Me/MeAccountDeletionView.swift @ 3bd04bd (시트 — 도는 중에는 닫히지 않는다 · confirm 은 Task 하나)
//
// 계정 삭제 껍데기(Android). 공용 화면(ui …/screens/settingscommon AccountDeletionScreen)의 [영구 삭제] 를 AccountDeletionFlow(스토어 삭제 → 성공이면
// Android 정리)로 잇는다. 서버에 지우기를 보내는 동안에는 뒤로가기로도 닫히지 않는다(닫힌 뒤 성공하면 사용자는 왜 로그인 화면인지 모른다 — Swift interactiveDismissDisabled).
// 조립(K11)은 NavGraph 의 AccountDeletionPlaceholder 줄을 이 화면으로 바꾼다(assembly.md).
// 〔판 10 WP-16〕 화면이 열리면 다시 확인할 길(비밀번호 · 구글 · 애플)을 읽는다(`my_account.providers`) — 구글·애플로만 든 계정은 비밀번호 칸 대신
//   재로그인 한 줄이 서고 [영구 삭제] 가 셸이 내린 소셜 로그인 스토어로 재로그인한다.
// 〔11-27 · 권고안 ③〕 다시 확인(잠금 확인 · 로그인 창 · 교환)이 도는 동안 시스템 뒤로 = ✕ 와 같다: 다시 확인을 그만두게 하고 닫는다(그만둠 = 지우지 않음).
//   읽는 동안은 첫 그림부터 '불러오는 중'(비밀번호 칸을 먼저 세우지 않는다 — LaunchedEffect 는 첫 그림 뒤에 돈다).
package com.yehsung.aingcheck.android.screens.account

import com.yehsung.aingcheck.core.stores.me.accountDeletionIsSocial
import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.android.screens.session.LocalSocialSignIn
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.loadAccountDeletionMethod
import com.yehsung.aingcheck.ui.screens.settingscommon.AccountDeletionRules
import com.yehsung.aingcheck.ui.screens.settingscommon.AccountDeletionScreen
import kotlinx.coroutines.launch

@Composable
fun AccountDeletionRouteScreen(store: MeStore, cleanup: AndroidAccountCleanup, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val scope = rememberCoroutineScope()
    val social = LocalSocialSignIn.current
    val flow = remember(store, cleanup, social) { AccountDeletionFlow(store, cleanup, social) }
    // 읽기를 띄우기 전(첫 그림)도 '불러오는 중'이다 — 읽기가 시작되면 스토어 깃발이 이어받는다(같은 효과 안에서 둘이 바뀌어 사이 그림이 없다).
    var methodRequested by remember(store) { mutableStateOf(false) }
    LaunchedEffect(store) {
        methodRequested = true
        store.loadAccountDeletionMethod()
    }
    // 도는 중의 뒤로: 다시 확인이면 그만두고 닫는다 · 서버 단계면 먹는다(아무 일도 안 한다).
    BackHandler(enabled = store.isDeletingAccount) { AccountDeletionRules.close(store, onClose) }
    AccountDeletionScreen(
        store = store,
        // 〔판 20〕 비밀번호 길은 화면을 떠나도(다른 탭 · 알림) 끝까지 간다 — 앱이 사는 동안의 자리에서 띄운다. 구글 · 애플 길은 화면을 떠나면
        // 그만둔 것이라(다시 확인 창) 이 화면의 자리 그대로다.
        onDelete = { (if (store.accountDeletionIsSocial) scope else store.context.sessionStore.scope).launch { flow.run() } },
        onClose = onClose,
        modifier = modifier,
        methodLoading = !methodRequested || store.accountDeletionMethodLoading,
    )
}
