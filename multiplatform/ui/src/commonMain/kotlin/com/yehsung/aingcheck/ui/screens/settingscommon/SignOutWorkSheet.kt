// 〔판 16 · 12-18 9번 · 대표 #d_io31pa62n43h〕 근무 중에 로그아웃하면 한 번 묻는다 — 세 갈래(아이폰과 같은 글):
//   [근무도 끝내고 로그아웃](빨강 — 지금 쓰는 근무 종료로 서버 근무를 먼저 닫고, 닫혔을 때만 로그아웃) · [근무는 두고 로그아웃] · [취소].
// 근무 종료가 실패하면 로그아웃하지 않고 시트에 까닭 한 줄을 남긴다. 근무 중이 아니면 이 시트가 아니라 예전 확인 시트다.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.AingSheet
import com.yehsung.aingcheck.ui.components.kit.AingSheetLayout
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

object SignOutWorkTags {
    const val SHEET = "sign-out-work-sheet"
    const val END_WORK = "sign-out-work-end"
    const val KEEP_WORK = "sign-out-work-keep"
    const val CANCEL = "sign-out-work-cancel"
    const val FAILURE = "sign-out-work-failure"
}

@Composable
fun SignOutWorkSheet(
    onEndWork: () -> Unit,
    onKeepWork: () -> Unit,
    onDismiss: () -> Unit,
    busy: Boolean = false,
    failure: String? = null,
    cancelText: String = "취소",
) {
    val colors = AingTheme.colors
    AingSheet(onDismiss = onDismiss, dismissible = !busy, tag = SignOutWorkTags.SHEET, top = AingSheetLayout.CONFIRM_TOP) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(AingSheetLayout.GAP), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                MeText.signOutConfirmTitle,
                style = AingType.type17.copy(fontWeight = FontWeight.SemiBold), color = colors.label, textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().semantics { heading() },
            )
            Text(
                MeText.signOutWorkingMessage,
                style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2, textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth(),
            )
            if (failure != null) {
                Text(
                    failure, style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.danger, textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().testTag(SignOutWorkTags.FAILURE),
                )
            }
        }
        Spacer(Modifier.height(AingSheetLayout.CONFIRM_BUTTONS_TOP))
        AingButton(
            MeText.signOutEndWork, onEndWork, Modifier.testTag(SignOutWorkTags.END_WORK),
            kind = ButtonKind.Destructive, size = ButtonSize.Lg, fillsWidth = true, enabled = !busy, isBusy = busy,
        )
        Spacer(Modifier.height(AingSheetLayout.CONFIRM_BUTTONS_GAP))
        AingButton(
            MeText.signOutKeepWork, onKeepWork, Modifier.testTag(SignOutWorkTags.KEEP_WORK),
            kind = ButtonKind.Secondary, size = ButtonSize.Lg, fillsWidth = true, enabled = !busy,
        )
        Spacer(Modifier.height(AingSheetLayout.CONFIRM_BUTTONS_GAP))
        AingButton(
            cancelText, onDismiss, Modifier.testTag(SignOutWorkTags.CANCEL),
            kind = ButtonKind.Secondary, size = ButtonSize.Lg, fillsWidth = true, enabled = !busy,
        )
    }
}
