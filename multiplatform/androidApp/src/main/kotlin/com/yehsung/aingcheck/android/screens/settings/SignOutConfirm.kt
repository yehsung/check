// 〔판 16 · 12-18 9번 · 대표 #d_io31pa62n43h〕 로그아웃 확인 한 곳(설정 · 로그인한 기기 두 화면이 같이 쓴다).
// 근무 중이면(어느 기기가 연 근무든 — 아이폰과 같다) 세 갈래 시트([SignOutWorkSheet]), 아니면 예전 확인 시트.
package com.yehsung.aingcheck.android.screens.settings

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.signOut
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet
import com.yehsung.aingcheck.ui.screens.settingscommon.SignOutWorkSheet
import kotlinx.coroutines.launch

/**
 * 근무를 묻는 재료. [isWorkOpen] = 내 근무가 열려 있다. [endWork] = 지금 쓰는 근무 종료를 부르고, 닫혔으면 null · 못 닫았으면 까닭 한 줄.
 */
class SignOutWorkGuard(val isWorkOpen: () -> Boolean, val endWork: suspend () -> String?)

@Composable
fun SignOutConfirm(store: MeStore, guard: SignOutWorkGuard?, onClose: () -> Unit) {
    val scope = rememberCoroutineScope()
    // 〔판 20〕 로그아웃은 이 시트가 닫힌 뒤에도 이어져야 한다(1:1 판에서 나가기 답을 최대 2초 기다린다) — 시트가 아니라 앱이 사는 동안의 자리에서 띄운다.
    val signOut: () -> Unit = { store.context.sessionStore.scope.launch { store.signOut() } }
    val asksWork = remember { guard?.isWorkOpen() == true }
    var busy by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) { failure = null }
    if (asksWork && guard != null) {
        SignOutWorkSheet(
            onEndWork = {
                if (!busy) scope.launch {
                    busy = true
                    failure = null
                    val why = guard.endWork()
                    busy = false
                    if (why == null) {
                        onClose()
                        signOut()
                    } else {
                        failure = why
                    }
                }
            },
            onKeepWork = {
                onClose()
                signOut()
            },
            onDismiss = onClose,
            busy = busy,
            failure = failure,
            cancelText = SettingsText.signOutCancel,
        )
    } else {
        // 〔새 디자인 4단계 · §10 C20〕 로그아웃 확인 = 아래 확인 시트(빨강 [로그아웃] · 회색 [취소]). 문구 · 결과 그대로.
        ConfirmSheet(
            title = MeText.signOutConfirmTitle,
            message = MeText.signOutConfirmMessage,
            confirmText = MeText.signOut,
            cancelText = SettingsText.signOutCancel,
            onConfirm = {
                onClose()
                signOut()
            },
            onDismiss = onClose,
        )
    }
}
