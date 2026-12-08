// 원본: .claude/mobile-design-1207/spec/COMPONENTS.md C11(HeaderPill) · C17(WorkingLabel · GroupCover · 겹친 얼굴) · C18(무대) (새 디자인 2단계, 12-08)
// 원본: .claude/mobile-design-1207/mock/a/a.css:115-123(.hero · .char) · :127-135(.mine · .timer · .wk) · :136-139(.cov) · :143-144(.stk)
//
// 무대(C18): 캐릭터가 카드 **뒤**에 선다 — 머리는 카드 위로 나오고 몸 아래쪽은 카드가 가린다. 받침 · 그림자 · 발밑 빛 없음.
// 안드로이드 1차는 무대 판도 불투명 `surface` 하나(TOKENS §5 '유리 대체 — 안드로이드 1차': 무대 판 · 탭 막대 · 떠 있는 작은 유리 모두 #282A33)라
// 판 안쪽에 비치는 흐린 몸(시안의 흐림 7)은 없다. 진짜 흐림은 탭 막대와 함께 나중(의존 추가 결재).
//
// 자리 값은 시안의 **보이는 몸**에 맞춘다. 시안 그림(654×790 · 180×218 칸)은 몸 위로 빈자리가 37.6% 라 보이는 몸이 136 높이다
// (머리 끝 = 카드 위 끝 − 88 · 몸 아래 끝 = 카드 위 끝 + 48 — 카드가 가린다). 앱 그림은 정사각 칸에 몸이 10%~90% 를 채우므로
// (초상 aing-neutral 192px 알파 상자 y 19–173 · 살아 있는 아잉도 같은 몸 상자에 맞춰 선다 — StageFraming.ART_BODY_BOTTOM)
// 칸 170 = 보이는 몸 136. 가로는 칸 가운데를 시안 그림 칸 가운데(카드 오른쪽 끝에서 90 + 오른쪽)에 맞춘다.
//  - 지금: 오른쪽 0 · 카드 위 여백 30.  나: 오른쪽 46 · 카드 위 여백 32.
// 캐릭터 칸은 무대 자리 계약([com.yehsung.aingcheck.ui.screens.me.MeStageSpec] — 칸 = 그림 + 6 × 그림 + 12, 그림 아래 여백 10)을 그대로 받는다.
package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

// ---------------------------------------------------------------- C18 무대

/**
 * 무대 자리(C18 · a.css:119-123). [artSize] = 앱 그림 칸 한 변(정사각) · [centerFromEnd] = 그림 칸 가운데가 카드 오른쪽 끝에서 들어온 거리
 * (시안 그림 폭 180 의 반 + 오른쪽) · [top] = 카드 위 여백.
 */
enum class StagePlacement(val artSize: Dp, val centerFromEnd: Dp, val top: Dp) {
    Now(170.dp, 90.dp, 30.dp),
    Me(170.dp, 136.dp, 32.dp),
}

/** 무대 칸 계약(MeStageSpec 과 같은 값): 칸 = 그림 + 6 × 그림 + 12 · 그림 아래 여백 10. 몸 자리는 시안의 보이는 몸. */
object StageSlotGeometry {
    val widthExtra = 6.dp
    val heightExtra = 12.dp
    val artBottomPadding = 10.dp

    /** 그림 칸 대비 몸 아래 끝(초상 알파 상자 바닥 173/192 — 안드로이드 StageFraming.ART_BODY_BOTTOM 과 같은 값). */
    const val BODY_BOTTOM_FRACTION = 173f / 192f

    /** 그림 칸 대비 몸 위 끝(초상 알파 상자 위 19/192). */
    const val BODY_TOP_FRACTION = 19f / 192f

    /** 몸 아래 끝이 카드 위 끝에서 내려온 거리(카드가 가리는 몸 — 시안 218 − 170). */
    val bodyBottomInCard = 48.dp

    /** 그림 칸 위 끝 → 카드 위 끝(아래로 +). */
    fun artTopInCard(placement: StagePlacement): Dp = bodyBottomInCard - placement.artSize * BODY_BOTTOM_FRACTION

    /** 보이는 머리 끝이 카드 위 끝에서 올라간 거리(시안 88 — 위 칸이 이만큼은 비켜 있어야 머리가 잘리지 않는다). */
    fun headAboveCard(placement: StagePlacement): Dp = -(artTopInCard(placement) + placement.artSize * BODY_TOP_FRACTION)

    /** 칸 왼쪽 위가 카드 오른쪽 위에서 얼마나 떨어지는지(x 는 오른쪽으로 +, y 는 아래로 +). */
    fun slotOffset(placement: StagePlacement): Pair<Dp, Dp> {
        val width = placement.artSize + widthExtra
        val x = width / 2 - placement.centerFromEnd
        val y = artTopInCard(placement) - (heightExtra - artBottomPadding)
        return x to y
    }

    /** 카드 오른쪽 끝에서 보이는 몸 왼쪽 끝까지(초상 알파 상자 x 14–178 → 몸 폭 = 칸 × 164/192). 머리 줄 글이 여기서 멈춘다. */
    fun bodyLeftFromEnd(placement: StagePlacement): Dp = placement.centerFromEnd + placement.artSize * (82f / 192f)
}

/**
 * 무대 카드(C18): [character] 는 칸 크기의 Modifier 를 받아 캐릭터를 그린다(정지 초상 · 살아 있는 아잉 — 화면 조립이 고른다).
 * 캐릭터 → 카드 순서로 쌓아 카드가 몸 아래쪽을 가린다. 그림은 장식이라 말을 숨기는 일은 [character] 몫.
 * 카드 안쪽 = 무대 판 `stagePadding` 20(위 18 — a.css:127 `.mine`). 위 여백은 [StagePlacement.top].
 */
@Composable
fun CharacterStageCard(
    placement: StagePlacement,
    character: @Composable (Modifier) -> Unit,
    modifier: Modifier = Modifier,
    cardModifier: Modifier = Modifier,
    padding: PaddingValues = PaddingValues(start = AingDimens.stagePadding, end = AingDimens.stagePadding, top = 18.dp, bottom = AingDimens.stagePadding),
    content: @Composable ColumnScope.() -> Unit,
) {
    val c = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.radiusCard)
    val (x, y) = StageSlotGeometry.slotOffset(placement)
    Box(modifier.fillMaxWidth().padding(top = placement.top)) {
        character(
            Modifier.align(Alignment.TopEnd).offset(x = x, y = y)
                .size(placement.artSize + StageSlotGeometry.widthExtra, placement.artSize + StageSlotGeometry.heightExtra),
        )
        Column(
            cardModifier.fillMaxWidth().clip(shape).background(c.surface, shape).glassEdge(shape).padding(padding),
            content = content,
        )
    }
}

// ---------------------------------------------------------------- C17 근무 글 · 그룹 표지 · 겹친 얼굴

/** 근무 글(C17 `WorkingLabel` · a.css:107-109): 점 8 · 사이 6 · `type13` 500. [color] = 상태 색(근무 중 `working` · 끊김 `pending` · 쉼 `label2`). 점은 [dot] 일 때만. */
@Composable
fun WorkingLabel(text: String, color: Color, modifier: Modifier = Modifier, dot: Boolean = true) {
    Row(modifier.heightIn(min = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        if (dot) Box(Modifier.size(8.dp).background(color, CircleShape))
        Text(text, style = AingType.type13.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** 겹친 얼굴 줄(a.css:143-144): 앞에서부터 −8 씩 겹치고 둘레 2 = 놓인 면 색([ring]). [faces] 는 얼굴 하나씩 그리는 칸(크기 [size]). */
@Composable
fun StackedFaces(count: Int, size: Dp, ring: Color, modifier: Modifier = Modifier, face: @Composable BoxScope.(index: Int) -> Unit) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy((-8).dp)) {
        for (i in 0 until count) {
            Box(Modifier.size(size + 4.dp).background(ring, CircleShape).padding(2.dp).clip(CircleShape), contentAlignment = Alignment.Center) { face(i) }
        }
    }
}

// ---------------------------------------------------------------- C11 머리 알약

/** 머리 알약(C11 `HeaderPill`): 보통 44(좌 12 우 16 · 사이 6 · `type15` 600) · 작은 꼴 30(좌 8 우 12 · 사이 5 · `type13`). 바탕 surface + 테 + 위 빛. */
enum class HeaderPillSize(val height: Dp, val start: Dp, val end: Dp, val gap: Dp) { Regular(44.dp, 12.dp, 16.dp, 6.dp), Small(30.dp, 8.dp, 12.dp, 5.dp) }

@Composable
fun HeaderPill(modifier: Modifier = Modifier, size: HeaderPillSize = HeaderPillSize.Small, content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    val c = AingTheme.colors
    Row(
        modifier.heightIn(min = size.height).clip(CircleShape).background(c.surface, CircleShape).glassEdge(CircleShape).padding(start = size.start, end = size.end),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(size.gap),
        content = content,
    )
}
