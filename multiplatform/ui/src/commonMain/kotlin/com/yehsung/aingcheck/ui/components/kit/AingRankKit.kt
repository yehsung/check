// 정본: .claude/mobile-design-1207/spec/COMPONENTS.md C16 순위 줄 · 시안 mock/a/row.html css:180-191(.rk · .no · .who · .st · .hr · .mt)
//
// 〔새 디자인 2단계 · 그룹 화면〕 순위 줄 한 벌. 그룹 화면 '이번 주 순위'가 처음 쓰고, 3단계 순위 탭이 같은 줄로 옮겨 온다(C16 '합칠 한 벌' —
// 메달 원 없이 1~3위 = accent 숫자, 대표-06).
package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

object RankRowDefaults {
    /** 얼굴(C17 크기 계단 40 — 목록 · 순위). */
    val faceSize: Dp = 40.dp
    /** 줄 높이(두 줄 56). */
    val minHeight: Dp = 56.dp
    /** 구분선 시작 = 좌 16 + 숫자 16 + 12 + 얼굴 40 + 12(css:152 `.rk+.rk::before{left:96px}`). */
    val dividerInset: Dp = 96.dp
}

/**
 * 순위 줄(C16): 최소 56 · 좌우 16 · 사이 12 · 순위 숫자 폭 16 가운데 `type15` 600(1~3위 `accent`, 나머지 `label3Text`) · 얼굴 40 ·
 * 이름 `type16` 500 + '나' 딱지(C06 작은 꼴) · 아래 상태([status]) · 오른쪽 값 `type17` 500 고정폭 · 내 줄 바탕 `mineHighlight`.
 * [rank] 가 null 이면 숫자 칸을 비운다(근무를 숨긴 내 줄 등). 줄은 한 문장([description])으로 읽힌다. 구분선은 부르는 쪽이 [dividerInset] 으로 고른다
 * (내 줄 위아래는 숨김 — css:191).
 */
@Composable
fun RankRow(
    rank: Int?,
    name: String,
    description: String,
    face: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    value: String? = null,
    isMine: Boolean = false,
    mineLabel: String? = null,
    status: (@Composable () -> Unit)? = null,
    dividerInset: Dp? = RankRowDefaults.dividerInset,
    onClick: (() -> Unit)? = null,
    onClickLabel: String? = null,
    /** 〔3단계 · 순위 탭〕 줄 높이(토큰 줄 64 · 리그는 따로). */
    minHeight: Dp = RankRowDefaults.minHeight,
    /** 이름 뒤 꼬리표(지역 · '비공개' 등 — '나' 딱지 [mineLabel] 앞). */
    nameExtras: (@Composable () -> Unit)? = null,
    /** 오른쪽 값 자리를 통째로(토큰 줄의 값 + '오늘 +x' 두 줄 · 미니게임 '968점'). 있으면 [value] 대신. */
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = AingTheme.colors
    val tap = onClick
    GroupRow(
        modifier.clearAndSetSemantics {
            contentDescription = description
            if (tap != null) {
                role = Role.Button
                onClick(label = onClickLabel) { tap(); true }
            }
        },
        dividerInset = dividerInset,
        minHeight = minHeight,
        padding = PaddingValues(horizontal = AingDimens.cardPadding, vertical = 8.dp),
        highlighted = isMine,
        onClick = tap,
        onClickLabel = onClickLabel,
    ) {
        Text(
            rank?.toString().orEmpty(),
            Modifier.width(16.dp),
            style = AingType.type15.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
            color = if (rank != null && rank in 1..3) c.accent else c.label3Text,
            textAlign = TextAlign.Center,
            maxLines = 1,
        )
        face()
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    name, Modifier.weight(1f, fill = false), style = AingType.type16.copy(fontWeight = FontWeight.Medium), color = c.label,
                    maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                nameExtras?.invoke()
                if (mineLabel != null) AingChip(mineLabel, small = true, tone = ChipTone.Accent)
            }
            status?.invoke()
        }
        if (trailing != null) trailing() else if (value != null) {
            Text(value, style = AingType.type17.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"), color = c.label, maxLines = 1)
        }
    }
}

/** 순위 줄 아래 상태 한 줄(C16 css:186-188): `type13` 500 · 근무 중이면 [dot] 6 + 같은 색. */
@Composable
fun RankStatus(text: String, color: Color, dot: Boolean = false) {
    Row(Modifier.heightIn(min = 17.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        if (dot) Box(Modifier.size(6.dp).background(color, CircleShape))
        Text(text, style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
