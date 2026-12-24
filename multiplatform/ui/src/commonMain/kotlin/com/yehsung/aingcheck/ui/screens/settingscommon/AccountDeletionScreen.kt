// 원본: Sources/CheckMobileKit/Me/MeAccountDeletionView.swift @ 3bd04bd (계정 삭제 시트)
//
// 계정 삭제(Play 계정 삭제 정책 · iOS 5.1.1(v) 와 같은 자리 — 앱 안에서 지울 수 있어야 한다).
// 위에서 아래로: 머리(✕ · 제목) → 무엇이 지워지는지 한 줄 + 목록 → 되돌릴 수 없음(경고) → (group 모드면 그룹 안내) → 제보는 익명으로 남는다 → 비밀번호 재입력
// (〔판 10 WP-16〕 구글·애플로만 든 계정은 '그 공급자로 다시 로그인' 한 줄) →
// 실패 문구 → [영구 삭제](위험 색). **삭제를 부르는 곳은 이 파일뿐이고, 이 파일 안에서도 단추 하나뿐이다**(소스 계약 — 키보드 완료 키는
// 키보드만 내린다: 로그인 폼처럼 제출에 묶으면 키보드를 닫으려는 습관 한 번에 계정이 영구 삭제된다). 도는 중에는 ✕ 를 잠근다 — 단 구글·애플 다시 확인이
// 도는 동안(서버에 아직 아무것도 안 보냄)은 ✕ 를 풀어 두고, 누르면 다시 확인을 그만두고 닫는다(권고안 ③ · 아이폰 31765aef — 그만둠 = 지우지 않음).
// 〔11-27〕 다시 확인할 길을 읽는 동안([methodLoading])은 비밀번호 칸도 소셜 줄도 없이 '불러오는 중' 한 줄 · [영구 삭제] 꺼짐.
// 순서(재인증 → 사진 → delete_my_account → 로컬 정리)는 세션 스토어(W2-a deleteAccount)가 지킨다 — 이 화면은 [onDelete] 하나만 부른다.
// Android 경로(성공 뒤 이 기기 정리 · 로그인 화면)는 androidApp …/screens/account(AccountDeletionFlow)가 [onDelete] 로 넘긴다.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.accountDeletionDidDisappear
import com.yehsung.aingcheck.core.stores.me.accountDeletionLocksClose
import com.yehsung.aingcheck.core.stores.me.cancelAccountDeletionReauth
import com.yehsung.aingcheck.core.stores.me.accountDeletionSocialHelp
import com.yehsung.aingcheck.core.stores.me.canDeleteAccount
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

object AccountDeletionTags {
    const val CLOSE = "account-deletion-close"
    const val PASSWORD = "account-deletion-password"
    const val CONFIRM = "account-deletion-confirm"
    const val NOTICE = "account-deletion-notice"
    const val SOCIAL_HELP = "account-deletion-social-help"
    const val METHOD_LOADING = "account-deletion-method-loading"
}

/**
 * @param onDelete [영구 삭제] — 껍데기가 `AccountDeletionFlow.run`(스토어 deleteAccount → 성공이면 Android 정리)을 띄운다. 이 화면에서 삭제로 가는 길은 이것 하나.
 * @param onClose ✕(서버에 지우기를 보내는 중이면 무시한다 — 닫힌 뒤 성공하면 사용자는 왜 로그인 화면인지 모른다). 다시 확인이 도는 중이면 그만두게 한 뒤 닫는다.
 * @param methodLoading 다시 확인할 길(비밀번호 · 구글 · 애플)을 아직 읽는 중 — 껍데기(Android)가 첫 그림부터 넘긴다. 데스크톱(판 9 — 읽지 않음)은 false.
 */
@Composable
fun AccountDeletionScreen(
    store: MeStore,
    onDelete: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    methodLoading: Boolean = false,
) {
    val colors = AingTheme.colors
    val focus = LocalFocusManager.current
    // 〔판 10 · WP-09〕 안내 줄은 서버 모드로 고른다 — group 이면 그룹장 승계 · 해산 · 메시지 한 달 안내를 먼저(legacy 는 판 9 그대로).
    val gate by store.context.serverGate.stateFlow.collectAsState()
    // 시트가 닫히면 비밀번호와 실패 문구를 비운다(Swift onDisappear → accountDeletionDidDisappear).
    DisposableEffect(store) { onDispose { store.accountDeletionDidDisappear() } }
    Column(modifier.background(colors.background).imePadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(
                onClick = { AccountDeletionRules.close(store, onClose) },
                enabled = !store.accountDeletionLocksClose,
                modifier = Modifier.testTag(AccountDeletionTags.CLOSE),
            ) { AingIcon(AppIcon.Close, contentDescription = AccountDeletionText.close, tint = colors.label) }
            Text(MeText.deleteAccountTitle, style = MaterialTheme.typography.titleMedium, color = colors.label)
        }
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space2, bottom = AingDimens.space6),
            verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
        ) {
            Text(MeText.deleteAccountLede, style = MaterialTheme.typography.bodyMedium, color = colors.label, modifier = Modifier.padding(horizontal = 4.dp))
            InsetGroup(Modifier.semantics(mergeDescendants = true) { contentDescription = "지워지는 것: ${MeText.deleteAccountItems.joinToString(", ")}" }) {
                MeText.deleteAccountItems.forEachIndexed { index, item ->
                    GroupRow(divider = if (index == MeText.deleteAccountItems.lastIndex) RowDivider.None else RowDivider.Inset(AingDimens.cardPadding + 24.dp + AingDimens.space3)) {
                        AingIcon(AppIcon.Delete, contentDescription = null, tint = colors.danger)
                        Text(item, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
                    }
                }
            }
            InlineNotice(MeText.deleteAccountIrreversible, NoticeKind.Warning)
            MeText.deleteAccountNotes(gate.isGroupMode).forEach { note ->
                Text(note, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.padding(horizontal = 4.dp))
            }
            // 〔판 10 WP-16〕 구글·애플로만 든 계정은 비밀번호가 없다 — 칸 대신 '[영구 삭제]를 누르면 그 공급자 로그인 창이 열려요' 한 줄(같은 단추 하나).
            val socialHelp = store.accountDeletionSocialHelp
            if (methodLoading) {
                // 어느 길인지 모르는 동안: 비밀번호 칸을 먼저 세웠다가 구글 줄로 바꾸지 않는다(11-27 실기기 — 2초쯤 비밀번호 칸이 보였다).
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = AingDimens.space2).testTag(AccountDeletionTags.METHOD_LOADING),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    CircularProgressIndicator(Modifier.padding(end = 8.dp).heightIn(max = 18.dp), strokeWidth = 2.dp, color = colors.label2)
                    Text(MeText.loading, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                }
            } else if (socialHelp != null) {
                InlineNotice(socialHelp, NoticeKind.Info, Modifier.testTag(AccountDeletionTags.SOCIAL_HELP))
            } else {
            OutlinedTextField(
                value = store.accountDeletionPassword,
                onValueChange = { store.accountDeletionPassword = it },
                label = { Text(MeText.deleteAccountPasswordPrompt) },
                leadingIcon = { AingIcon(AppIcon.Lock, contentDescription = null, tint = colors.label2) },
                singleLine = true,
                enabled = !store.isDeletingAccount,
                visualTransformation = PasswordVisualTransformation(),
                // 완료 키는 키보드만 내린다 — 삭제는 [영구 삭제] 단추 하나로만 나간다(소스 계약).
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { focus.clearFocus() }),
                modifier = Modifier.fillMaxWidth().testTag(AccountDeletionTags.PASSWORD),
            )
            Text(MeText.deleteAccountPasswordHelp, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.padding(horizontal = 4.dp))
            }
            store.accountDeletionNotice?.let { InlineNotice(it, NoticeKind.Error, Modifier.testTag(AccountDeletionTags.NOTICE)) }
            Button(
                onClick = {
                    if (methodLoading) return@Button
                    if (!store.canDeleteAccount) return@Button
                    focus.clearFocus()
                    onDelete()
                },
                enabled = store.canDeleteAccount && !methodLoading,
                colors = ButtonDefaults.buttonColors(containerColor = colors.danger, contentColor = colors.onDanger),
                modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp).padding(top = AingDimens.space1).testTag(AccountDeletionTags.CONFIRM),
            ) {
                if (store.isDeletingAccount) {
                    CircularProgressIndicator(Modifier.padding(end = 8.dp).heightIn(max = 18.dp), strokeWidth = 2.dp, color = colors.onDanger)
                }
                Text(if (store.isDeletingAccount) MeText.deletingAccount else MeText.deleteAccountConfirm)
            }
        }
    }
}

object AccountDeletionText {
    const val close = "닫기"
}

/** 삭제 화면 판정(순수 — 껍데기의 시스템 뒤로도 같은 것을 쓴다). */
object AccountDeletionRules {
    /**
     * ✕ · 시스템 뒤로 한 번: 다시 확인이 도는 중이면 그만두게 하고 닫는다 · 서버에 지우기를 보내는 중이면 무시 · 아니면 닫는다. 닫았으면 true.
     */
    fun close(store: MeStore, onClose: () -> Unit): Boolean {
        if (store.isReauthenticatingForDeletion) {
            store.cancelAccountDeletionReauth()
            onClose()
            return true
        }
        if (store.isDeletingAccount) return false
        onClose()
        return true
    }
}
