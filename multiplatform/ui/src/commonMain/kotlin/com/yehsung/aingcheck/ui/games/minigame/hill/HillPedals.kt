// 원본: 없음 — 설계서 SPEC-v0.1 §5.3(폰 페달 줄) · 시안 mock/phone.png. 맥은 키(→·D / ←·A)라 그림이 없다.
//
// 아잉 언덕 드라이브 폰 페달 줄: [◀ 브레이크] 12 [가속 ▶] — 테트리스 버튼 줄 자리(캔버스 바로 아래). 둥근 20 · 높이 92.
// 누르면 초록 테두리 `#59E0A1` + 바탕 진하게. 둘레가 라이트면 흰 판, 다크면 `#2C2C2E`. 안 그림은 둥근 단추 + 겹화살표(« »)이고
// 원작식 금속 페달 그림(넓은 판 · 긴 판 · 가로 홈 줄무늬)은 그리지 않는다(설계서 §4 · §6.5).
//
// ── 굳지 않게(설계서 §2.8 · §5.3) ────────────────────────────────────────────────────────────────
// 페달마다 따로 `pointerInput` 이고 눌림은 **접촉 id 하나**에 묶는다. 뗌 · 시스템 취소(Compose 가 가짜 뗌을 보낸다) · 판 얼림 · 결과 진입 ·
// 화면 닫힘 어느 쪽이든 `finally` 가 눌림을 거두고 구동기에 놓음을 넘긴다(얼림 · 결과는 입력 키가 바뀌어 코루틴이 끊긴다). 구동기 쪽도
// 얼리는 순간(`applyPauseState`) · 결과 진입(틱) · 화면 사라짐(아래 DisposableEffect)에서 엔진의 둘을 놓는다 — 화면과 엔진이 따로 막는다.
// 두 손가락 동시 누름은 중립이다(엔진 `throttle = 가속 − 브레이크`). 누르는 동안 햅틱은 없다(연속 입력이라 시끄럽다 — §5.3).
package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 페달 시험 꼬리표. */
object HillPedalTags {
    const val GAS: String = "minigame.hill.gas"
    const val BRAKE: String = "minigame.hill.brake"
}

/** 페달 줄 치수(설계서 §5.3 — 173×92 둘 + 사이 12). */
object HillPedalLayout {
    val height: Dp = 92.dp
    val spacing: Dp = 12.dp
    val corner: Dp = 20.dp
    /** 페달 글자 배율 상한(iOS `...accessibility1` 쯤 — 그보다 크면 92 높이 안에서 두 줄이 넘친다). */
    const val MAX_FONT_SCALE: Float = 1.3f
    /** 눌림 테두리(설계서 §5.3 `#59E0A1`). */
    val pressedBorder: Color = Color(0xFF59E0A1)
    /** 다크 판 바탕(설계서 §5.3 `#2C2C2E`). */
    val darkSurface: Color = Color(0xFF2C2C2E)
}

/** 페달 둘. 언덕 판은 엔진이 누름을 버리는 결과 화면과 얼어 있는 동안 페달이 죽어 있다(눌림을 받지 않는다 — 결과의 [다시]는 캔버스 탭이다). */
fun hillPedalsEnabled(controller: GamesPlayController, frozen: Boolean): Boolean =
    !frozen && controller.hill.phase != HillGame.Phase.Result

/**
 * 페달 줄(폰). 눌림은 이 줄의 두 값([gas] · [brake])이 쥐고, 바뀔 때마다 둘을 함께 구동기에 넘긴다([GamesPlayController.setHillPedals] —
 * 누름은 얼어 있으면 구동기가 버리고, 뗌은 언제나 받는다).
 */
@Composable
fun HillPedals(controller: GamesPlayController, width: Dp, frozen: Boolean, modifier: Modifier = Modifier) {
    var gas by remember(controller) { mutableStateOf(false) }
    var brake by remember(controller) { mutableStateOf(false) }
    val enabled = hillPedalsEnabled(controller, frozen)
    // 화면이 사라지면(뒤로 · 다른 게임) 엔진의 둘도 놓는다 — 손가락이 남은 채 떠나는 길.
    DisposableEffect(controller) { onDispose { controller.releaseHillPedals() } }
    val density = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(density.density, minOf(density.fontScale, HillPedalLayout.MAX_FONT_SCALE))) {
        Row(modifier.width(width).alpha(if (enabled) 1f else 0.45f), horizontalArrangement = Arrangement.spacedBy(HillPedalLayout.spacing)) {
            val pedalWidth = ((width - HillPedalLayout.spacing) / 2).coerceAtLeast(0.dp)
            HillPedal(
                title = GamesMiniGameText.hillBrakePedal, caption = GamesMiniGameText.hillBrakePedalCaption,
                accessibility = GamesMiniGameText.hillBrakePedalAccessibility, forward = false,
                pressed = brake && enabled, enabled = enabled, tag = HillPedalTags.BRAKE, width = pedalWidth,
            ) { down ->
                brake = down
                controller.setHillPedals(gas, brake)
            }
            HillPedal(
                title = GamesMiniGameText.hillGasPedal, caption = GamesMiniGameText.hillGasPedalCaption,
                accessibility = GamesMiniGameText.hillGasPedalAccessibility, forward = true,
                pressed = gas && enabled, enabled = enabled, tag = HillPedalTags.GAS, width = pedalWidth,
            ) { down ->
                gas = down
                controller.setHillPedals(gas, brake)
            }
        }
    }
}

/**
 * 페달 한 개. 누르는 순간 참 · 떼거나 취소되거나 입력이 끊기는 순간 거짓을 [onPressedChange] 로 알린다.
 * 키는 [enabled] 하나다 — 얼림 · 결과 진입에서 코루틴이 끊기며 `finally` 가 놓음을 낸다(끝(up)이 안 와도 굳지 않는다).
 */
@Composable
private fun HillPedal(
    title: String,
    caption: String,
    accessibility: String,
    forward: Boolean,
    pressed: Boolean,
    enabled: Boolean,
    tag: String,
    width: Dp,
    onPressedChange: (Boolean) -> Unit,
) {
    val colors = AingTheme.colors
    val onChange by rememberUpdatedState(onPressedChange)
    val shape = RoundedCornerShape(HillPedalLayout.corner)
    val base = if (colors.isDark) HillPedalLayout.darkSurface else Color.White
    val green = HillPedalLayout.pressedBorder
    // 눌린 글자색: 라이트 판에선 초록을 한 단계 내려 흰 바탕 대비를 지킨다.
    val pressedInk = if (colors.isDark) green else Color(0xFF1E9E68)
    val titleInk = if (pressed) pressedInk else colors.label
    val captionInk = colors.label2
    val glyphInk = if (pressed) pressedInk else colors.label2
    Row(
        Modifier
            .width(width)
            .height(HillPedalLayout.height)
            .clip(shape)
            .background(base)
            .background(if (pressed) green.copy(alpha = if (colors.isDark) 0.20f else 0.16f) else Color.Transparent)
            .border(if (pressed) 2.dp else 1.dp, if (pressed) green else colors.separator, shape)
            .testTag(tag)
            .semantics {
                contentDescription = accessibility
                role = Role.Button
                if (pressed) stateDescription = GamesMiniGameText.hillPedalPressedValue
            }
            .pointerInput(enabled) {
                if (!enabled) return@pointerInput
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    down.consume()
                    onChange(true)
                    try {
                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) break
                            change.consume()
                        }
                    } finally {
                        onChange(false)
                    }
                }
            }
            .padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // 단추와 글자를 한 덩어리로 가운데 둔다(아이폰과 같은 배치 — 브레이크는 [단추 | 글자], 가속은 [글자 | 단추]로 화살표 쪽에 단추가 온다).
        val glyph: @Composable () -> Unit = { PedalGlyph(forward, glyphInk, Modifier.size(44.dp).clearAndSetSemantics { }) }
        if (!forward) {
            glyph()
            Spacer(Modifier.width(12.dp))
        }
        Column(Modifier.weight(1f, fill = false).clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                title, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold), color = titleInk,
                maxLines = 1, overflow = TextOverflow.Clip,
            )
            Text(caption, style = MaterialTheme.typography.bodySmall, color = captionInk, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (forward) {
            Spacer(Modifier.width(12.dp))
            glyph()
        }
    }
}

/** 둥근 단추 + 겹화살표(« · ») — 페달 판 그림 대신(설계서 §4). */
@Composable
private fun PedalGlyph(forward: Boolean, ink: Color, modifier: Modifier) {
    Box(modifier.border(2.dp, ink, CircleShape), contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(22.dp)) {
            val w = size.width
            val h = size.height
            val stroke = Stroke(w * 0.11f, cap = StrokeCap.Round, join = StrokeJoin.Round)
            for (shift in floatArrayOf(-0.18f, 0.18f)) {
                val path = Path()
                val cx = w * (0.5f + shift)
                val dx = w * 0.16f * (if (forward) 1f else -1f)
                path.moveTo(cx - dx, h * 0.22f)
                path.lineTo(cx + dx, h * 0.5f)
                path.lineTo(cx - dx, h * 0.78f)
                drawPath(path, ink, style = stroke)
            }
        }
    }
}
