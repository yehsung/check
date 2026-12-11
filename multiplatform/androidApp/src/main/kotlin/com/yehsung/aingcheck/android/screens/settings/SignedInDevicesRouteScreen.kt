// 원본: 없음 — 〔판 14 · A45〕 설정 > '로그인한 기기' 껍데기(Android). 목록 · 빼기는 공용 화면(ui …/settingscommon SignedInDevicesScreen)이,
// 이 기기 줄의 [로그아웃]은 설정과 같은 확인 시트(ConfirmSheet → store.signOut())가 맡는다.
package com.yehsung.aingcheck.android.screens.settings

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
fun SignedInDevicesRouteScreen(store: MeStore, modifier: Modifier = Modifier) {
    val scope = rememberCoroutineScope()
    var confirmingSignOut by rememberSaveable { mutableStateOf(false) }
    SignedInDevicesScreen(store, confirmSignOut = { confirmingSignOut = true }, modifier = modifier)
    if (confirmingSignOut) {
        // 〔새 디자인 4단계 · §10 C20〕 설정 로그아웃과 같은 아래 확인 시트(서버 빼기는 부르지 않는다 — 이 기기는 로그아웃).
        ConfirmSheet(
            title = MeText.signOutConfirmTitle,
            message = MeText.signOutConfirmMessage,
            confirmText = MeText.signOut,
            cancelText = SettingsText.signOutCancel,
            onConfirm = {
                confirmingSignOut = false
                scope.launch { store.signOut() }
            },
            onDismiss = { confirmingSignOut = false },
        )
    }
}
