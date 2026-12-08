// 원본: 없음 — 〔판 14 · A45〕 설정 > '로그인한 기기' 껍데기(Android). 목록 · 빼기는 공용 화면(ui …/settingscommon SignedInDevicesScreen)이,
// 이 기기 줄의 [로그아웃]은 설정과 같은 확인 대화상자(M3 AlertDialog → store.signOut())가 맡는다.
package com.yehsung.aingcheck.android.screens.settings

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.screens.settingscommon.SignedInDevicesScreen
import kotlinx.coroutines.launch

@Composable
fun SignedInDevicesRouteScreen(store: MeStore, modifier: Modifier = Modifier) {
    val scope = rememberCoroutineScope()
    var confirmingSignOut by rememberSaveable { mutableStateOf(false) }
    SignedInDevicesScreen(store, confirmSignOut = { confirmingSignOut = true }, modifier = modifier)
    if (confirmingSignOut) {
        ModalPresenceMark()
        AlertDialog(
            onDismissRequest = { confirmingSignOut = false },
            title = { Text(MeText.signOutConfirmTitle) },
            text = { Text(MeText.signOutConfirmMessage) },
            confirmButton = {
                TextButton(onClick = {
                    confirmingSignOut = false
                    scope.launch { store.signOut() }
                }) { Text(MeText.signOut) }
            },
            dismissButton = { TextButton(onClick = { confirmingSignOut = false }) { Text(SettingsText.signOutCancel) } },
        )
    }
}
