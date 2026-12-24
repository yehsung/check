// 원본: 없음 — 〔판 14 · A45〕 설정 > '로그인한 기기' 껍데기(Android). 목록 · 빼기는 공용 화면(ui …/settingscommon SignedInDevicesScreen)이,
// 이 기기 줄의 [로그아웃]은 설정과 같은 확인 시트(ConfirmSheet → store.signOut())가 맡는다.
package com.yehsung.aingcheck.android.screens.settings

import com.yehsung.aingcheck.core.wire.models.SignedInDeviceText
import com.yehsung.aingcheck.android.screens.me.MeSubpageFrame
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.signOut
import com.yehsung.aingcheck.ui.screens.settingscommon.SignedInDevicesScreen
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet
import kotlinx.coroutines.launch

@Composable
fun SignedInDevicesRouteScreen(store: MeStore, modifier: Modifier = Modifier, signOutGuard: SignOutWorkGuard? = null, onBack: (() -> Unit)? = null) {
    var confirmingSignOut by rememberSaveable { mutableStateOf(false) }
    MeSubpageFrame(SignedInDeviceText.screenTitle, onBack, modifier) { m -> SignedInDevicesScreen(store, confirmSignOut = { confirmingSignOut = true }, modifier = m) }
    // 〔새 디자인 4단계 · §10 C20〕 설정 로그아웃과 같은 확인(서버 빼기는 부르지 않는다 — 이 기기는 로그아웃). 〔판 16 · 9번〕 근무 중이면 세 갈래.
    if (confirmingSignOut) SignOutConfirm(store, signOutGuard, onClose = { confirmingSignOut = false })
}
