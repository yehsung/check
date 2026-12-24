package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.screens.session.LocalDesktopWording
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

// ---------------------------------------------------------------- C20 아래 시트 · 확인 시트 (〔B5〕 대표 #d_UZXsEuAZkARC — 가운데 확인 창을 아래 시트로)

object AingSheetTags {
    /** 시트 안 내용 묶음(키 입력을 받는 자리). */
    const val SHEET = "kit.sheet"
    const val CANCEL = "kit.sheet.cancel"
}

object ConfirmSheetTags {
    const val SHEET = "kit.confirm-sheet"
    const val TITLE = "kit.confirm-sheet.title"
    const val MESSAGE = "kit.confirm-sheet.message"
    const val CONFIRM = "kit.confirm-sheet.confirm"
    const val CANCEL = "kit.confirm-sheet.cancel"
}

object AingSheetText {
    const val cancel = "취소"
}

/** 시트 자리 값(C20 — 시안 없음, COMPONENTS §C20 이 정본). */
object AingSheetLayout {
    val CORNER = AingDimens.radiusCard
    val TOP = 12.dp
    val SIDE = 20.dp
    val BOTTOM = 20.dp
    /** 제목 · 설명 · 단추 사이. */
    val GAP = 8.dp
    /** 설명과 첫 단추 사이(단추 묶음을 글과 띄운다). */
    val BUTTONS_TOP = 12.dp
    /**
     * 〔판 14 · 대표 고칠 점 ② — 확인 시트 간격〕 확인 시트만: 끌개 아래 → 제목 위 = 끌개 자체 아래 여백 22 + [CONFIRM_TOP] 8 = 30,
     * 설명 → 첫 단추 [CONFIRM_BUTTONS_TOP] 24, 단추 사이 [CONFIRM_BUTTONS_GAP] 10, 마지막 단추 → 아래 [BOTTOM] 20(+ 내비 막대).
     * 전엔 위 34 · 단추 앞 12 · 단추 사이 8 이라 글이 위로 떠 보이고 단추에 붙었다.
     */
    val CONFIRM_TOP = 8.dp
    val CONFIRM_BUTTONS_TOP = 24.dp
    val CONFIRM_BUTTONS_GAP = 10.dp
}

/**
 * 아래 시트 바탕 한 벌(C20 `AingSheet`): 불투명 `surface`(유리 안 씀) · 위 반지름 24 · 늘 다 펼침 · 안쪽 위 12 좌우 20 아래 20 + 안전 영역(M3 기본).
 * 뒤로 · 바깥 누름 · 아래로 끌기 = [onDismiss]. [dismissible] 이 거짓이면(보내는 중) 셋 다 막는다.
 * Windows(데스크톱 낱말)에서는 esc = [onDismiss] · 엔터 = [onEnter](있을 때) — 열리면 시트가 키 초점을 가져간다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AingSheet(
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    dismissible: Boolean = true,
    onEnter: (() -> Unit)? = null,
    tag: String = AingSheetTags.SHEET,
    top: Dp = AingSheetLayout.TOP,
    content: @Composable ColumnScope.() -> Unit,
) {
    val canDismiss by rememberUpdatedState(dismissible)
    val dismiss by rememberUpdatedState(onDismiss)
    val enter by rememberUpdatedState(onEnter)
    val desktop = LocalDesktopWording.current
    val focus = remember { FocusRequester() }
    ModalPresenceMark()
    ModalBottomSheet(
        onDismissRequest = { if (canDismiss) dismiss() },
        sheetState = rememberModalBottomSheetState(
            skipPartiallyExpanded = true,
            confirmValueChange = { canDismiss || it != SheetValue.Hidden },
        ),
        containerColor = AingTheme.colors.surface,
        shape = RoundedCornerShape(topStart = AingSheetLayout.CORNER, topEnd = AingSheetLayout.CORNER),
    ) {
        val keys = if (!desktop) Modifier else Modifier
            .onPreviewKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                when (e.key) {
                    Key.Escape -> { if (canDismiss) dismiss(); true }
                    Key.Enter, Key.NumPadEnter -> enter?.let { it(); true } ?: false
                    else -> false
                }
            }
            .focusRequester(focus)
            .focusable()
        Column(
            modifier.fillMaxWidth().testTag(tag).then(keys)
                .padding(start = AingSheetLayout.SIDE, end = AingSheetLayout.SIDE, top = top, bottom = AingSheetLayout.BOTTOM),
            content = content,
        )
    }
    if (desktop) LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
}

/**
 * 확인 시트(C20 `ConfirmSheet`, 아이폰 `AingConfirmSheet` 와 같은 모양): 제목 17/600 가운데 → 설명 13/500 label2 가운데(있을 때) →
 * 확인 단추(위험하면 [ButtonKind.Destructive], 아니면 [ButtonKind.Primary] · lg · 꽉 참) → 사이 10 → '취소'([ButtonKind.Secondary]).
 * 간격은 [AingSheetLayout.CONFIRM_TOP] · [AingSheetLayout.CONFIRM_BUTTONS_TOP] · [AingSheetLayout.CONFIRM_BUTTONS_GAP].
 * 읽는 차례도 이 차례(제목은 머리). [busy] = 확인 단추 도는 원 + 두 단추 · 닫기 다 막음.
 * 고르는 것 · 결과 · 문구는 옛 가운데 창 그대로 — 창만 바뀐다(〔B5〕).
 */
@Composable
fun ConfirmSheet(
    title: String,
    confirmText: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
    message: String? = null,
    destructive: Boolean = true,
    cancelText: String = AingSheetText.cancel,
    busy: Boolean = false,
    confirmEnabled: Boolean = true,
    confirmTag: String = ConfirmSheetTags.CONFIRM,
    cancelTag: String = ConfirmSheetTags.CANCEL,
    /** 둘째 단추가 '그냥 닫기'가 아닐 때(예: [저장 안 함]) — 시트 밖을 누르거나 쓸어 내린 것([onDismiss])과 가른다. */
    onCancel: () -> Unit = onDismiss,
    extra: (@Composable ColumnScope.() -> Unit)? = null,
) {
    val colors = AingTheme.colors
    val canConfirm = confirmEnabled && !busy
    AingSheet(
        onDismiss = onDismiss,
        dismissible = !busy,
        onEnter = if (canConfirm) onConfirm else null,
        tag = ConfirmSheetTags.SHEET,
        top = AingSheetLayout.CONFIRM_TOP,
    ) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(AingSheetLayout.GAP), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                title,
                style = AingType.type17.copy(fontWeight = FontWeight.SemiBold),
                color = colors.label,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().testTag(ConfirmSheetTags.TITLE).semantics { heading() },
            )
            if (message != null) {
                Text(
                    message,
                    style = AingType.type13.copy(fontWeight = FontWeight.Medium),
                    color = colors.label2,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().testTag(ConfirmSheetTags.MESSAGE),
                )
            }
            extra?.invoke(this)
        }
        Spacer(Modifier.height(AingSheetLayout.CONFIRM_BUTTONS_TOP))
        AingButton(
            confirmText, onConfirm,
            Modifier.testTag(confirmTag),
            kind = if (destructive) ButtonKind.Destructive else ButtonKind.Primary,
            size = ButtonSize.Lg, fillsWidth = true, enabled = canConfirm, isBusy = busy,
        )
        Spacer(Modifier.height(AingSheetLayout.CONFIRM_BUTTONS_GAP))
        AingButton(
            cancelText, onCancel,
            Modifier.testTag(cancelTag),
            kind = ButtonKind.Secondary, size = ButtonSize.Lg, fillsWidth = true, enabled = !busy,
        )
    }
}

/** 시트 머리 글(확인 시트와 같은 꼴): 제목 17/600 가운데(머리) + 부제 13/500 label2 가운데(있을 때). 고르기 · 메뉴 시트가 쓴다. */
@Composable
fun AingSheetTitle(title: String, subtitle: String? = null) {
    val colors = AingTheme.colors
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(AingSheetLayout.GAP), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(
            title, style = AingType.type17.copy(fontWeight = FontWeight.SemiBold), color = colors.label, textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().semantics { heading() },
        )
        if (subtitle != null) {
            Text(subtitle, style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        }
    }
}

/** 시트 맨 아래 '취소'(C03 secondary lg · 꽉 참). */
@Composable
fun AingSheetCancel(text: String = AingSheetText.cancel, onClick: () -> Unit, tag: String = AingSheetTags.CANCEL) {
    AingButton(text, onClick, Modifier.testTag(tag), kind = ButtonKind.Secondary, size = ButtonSize.Lg, fillsWidth = true)
}
