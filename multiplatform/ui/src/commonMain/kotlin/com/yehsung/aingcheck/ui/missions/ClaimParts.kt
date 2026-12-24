// 원본: Sources/CheckMobileKit/Me/MeAchievementViews.swift @ 3bd04bd (MeAchievementLayout · MeClaimButton · MeClaimBurstView)
//
// [받기] 버튼 — 맨 위 '받을 보상' 칸(RewardBox.kt)의 줄이 쓴다. 햅틱은 「미션」 화면 한 곳(MissionsScreen)이다.
//
// 받기 연출의 모양은 ClaimBurst.kt 한 곳이다.
package com.yehsung.aingcheck.ui.missions

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.ui.shop.MeType
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 도전 미션 절의 크기 규약(받기 버튼 · 주간 카드가 같은 값을 쓴다). */
object MeAchievementLayout {
    /** 줄 하나의 최소 높이(아이콘 + 제목/막대/보조 세 줄). */
    val rowMinHeight: Dp = 64.dp
    val rowSpacing: Dp = AingDimens.space3

    /** [받기] 캡슐의 보이는 높이. 누름 영역은 44 로 따로 넓힌다. */
    val claimHeight: Dp = 32.dp

    /** 줄을 아직 모르는 동안 절이 미리 잡아 두는 줄 수(지금 서버가 주는 계열 수 — 어긋나면 덜 흔들리는 정도만 달라진다). */
    const val PLACEHOLDER_ROWS = 9

    /** 미리 잡아 둘 본문 높이. */
    val reservedHeight: Dp get() = rowMinHeight * PLACEHOLDER_ROWS + rowSpacing * (PLACEHOLDER_ROWS - 1)
}

/** [받기]. 틴트 캡슐 — 떠 있으면 돌림으로 바뀌고 눌리지 않는다. 누름 영역은 보이는 높이와 상관없이 늘 44 이상. */
@Composable
internal fun MeRowClaimButton(accessibility: String, inFlight: Boolean, enabled: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val c = AingTheme.colors
    val shown = if (enabled || inFlight) 1f else 0.4f
    Box(
        modifier
            .heightIn(min = AingDimens.minimumTarget)
            .clip(CircleShape)
            .clickable(enabled = enabled && !inFlight, role = Role.Button, onClick = onClick)
            .clearAndSetSemantics {
                contentDescription = accessibility
                role = Role.Button
            }
            .graphicsLayer { alpha = shown },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .defaultMinSize(minHeight = MeAchievementLayout.claimHeight)
                .background(c.accentTint, CircleShape) // 〔새 디자인 2단계 · C04〕 틴트 단추 — 채운 단추는 화면당 하나
                .padding(horizontal = AingDimens.space3),
            contentAlignment = Alignment.Center,
        ) {
            // 받는 동안에도 폭이 그대로다 — 줄면 옆의 글이 다시 접힌다.
            Text(
                MeText.claimButton, Modifier.graphicsLayer { alpha = if (inFlight) 0f else 1f },
                style = MeType.footnote.copy(fontWeight = FontWeight.Bold), color = c.accent, maxLines = 1, softWrap = false,
            )
            if (inFlight) CircularProgressIndicator(Modifier.size(14.dp), color = c.accent, strokeWidth = 2.dp)
        }
    }
}
