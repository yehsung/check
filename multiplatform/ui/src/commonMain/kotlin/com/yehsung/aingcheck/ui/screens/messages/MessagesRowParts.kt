// 원본: 아이폰 MessagesThreadRow · GroupChatRow(1.0.26 새 줄) — 메시지 탭 목록의 사람 한 줄 · 그룹 대화방 줄이 함께 쓰는 값과 오른쪽 칸.
// 〔판 15 · 대표 결재 #d_O5VZQj1ukw0m "새 안으로 정하고 내일 나가는 판에 같이 넣기"〕 인계 .claude/mobile-design-1207/msglist-1217/HANDOFF-msglist-row.md.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

/** 줄 76(얼굴 52 + 위아래 12) · 얼굴 ↔ 글 14 · 이름 ↔ 마지막 대화 3 · 시각 ↔ 배지 6 · 구분선은 글 시작(16 + 52 + 14 = 82). 두 모드 같은 값. */
object MessagesRowLayout {
    val face = 52.dp
    val vertical = 12.dp
    val gap = 14.dp
    val lineGap = 3.dp
    val metaGap = 6.dp
    val dividerStart = AingDimens.cardPadding + face + gap
}

/** 이 글자 배율부터 마지막 대화를 두 줄로(아이폰 AX 크기 — 한 줄이면 몇 글자 뒤 말줄임이 된다). */
internal const val MESSAGES_PREVIEW_TWO_LINES_SCALE = 1.3f

@Composable
@ReadOnlyComposable
internal fun messagesPreviewLines(): Int = if (LocalDensity.current.fontScale >= MESSAGES_PREVIEW_TWO_LINES_SCALE) 2 else 1

/** 이름 17/600(늘 같은 굵기 — 안 읽음은 마지막 대화 색과 배지가 말한다). */
internal val messagesNameStyle: TextStyle @Composable @ReadOnlyComposable get() = AingType.type17

/** 마지막 대화 15/400. 색은 안 읽은 줄만 label2, 나머지 label3Text. */
internal val messagesPreviewStyle: TextStyle @Composable @ReadOnlyComposable get() = AingType.type15.copy(fontWeight = FontWeight.Normal)

/** 시각 13/400 label3Text(늘 — 파랑 · 굵게 안 씀) · 숫자 고른 폭. */
internal val messagesTimeStyle: TextStyle @Composable @ReadOnlyComposable get() =
    AingType.type13.copy(fontWeight = FontWeight.Normal, fontFeatureSettings = "tnum")

/** 오른쪽 칸: 위 시각 · 아래(6) 배지 — 세로 가운데. 시각이 없으면 배지만. */
@Composable
internal fun MessagesRowMeta(time: String?, timeModifier: Modifier = Modifier, badge: (@Composable () -> Unit)? = null) {
    if (time == null && badge == null) return
    Column(
        horizontalAlignment = Alignment.End,
        verticalArrangement = Arrangement.spacedBy(MessagesRowLayout.metaGap, Alignment.CenterVertically),
    ) {
        time?.let { Text(it, style = messagesTimeStyle, color = AingTheme.colors.label3Text, maxLines = 1, modifier = timeModifier) }
        badge?.invoke()
    }
}

/** 안 읽은 수 배지 20(좌우 6 · 12/700 · accentFill + onAccentFill). 알림 끈 방은 조용한 배지(fill + label2 — C07 규칙 그대로). 빈 글이면 안 그린다. */
@Composable
fun MessagesRowBadge(text: String, modifier: Modifier = Modifier, muted: Boolean = false) {
    if (text.isEmpty()) return
    val c = AingTheme.colors
    Box(
        modifier
            .heightIn(min = 20.dp)
            .widthIn(min = 20.dp)
            .background(if (muted) c.fill else c.accentFill, RoundedCornerShape(10.dp))
            .padding(horizontal = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text,
            style = AingType.type12.copy(fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum"),
            color = if (muted) c.label2 else c.onAccentFill,
            maxLines = 1,
        )
    }
}
