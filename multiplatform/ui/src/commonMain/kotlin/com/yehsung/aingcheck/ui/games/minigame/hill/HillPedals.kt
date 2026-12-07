// 원본: 없음 — 설계서 SPEC-v0.1 §5.3(폰 페달 줄) · 시안 mock/phone.png · hill-mock.html `.pedal`. 맥은 키(→·D / ←·A)라 그림이 없다.
//       짝: 아이폰 Sources/CheckMobileKit/Games/GamesHillCanvas.swift `GamesHillPedalButton` @ ios-hill-1206 8ccdf0f7(시안대로 고친 배치 · 색).
//
// 아잉 언덕 드라이브 폰 페달 줄: [◀ 브레이크] 12 [가속 ▶] — 테트리스 버튼 줄 자리(캔버스 바로 아래). 둥근 20 · 높이 92.
// 배치는 시안 그대로 **두 페달 모두 단추가 왼쪽**이고 글자는 그 오른쪽에 왼쪽 맞춤(간격 8 · 안쪽 여백 14). 가속 단추를 오른쪽 바깥으로
// 뒤집지 않는다(아이폰 검토 8ccdf0f7 이 같은 자리를 고쳤다). 단추는 38(원 r17/40 · 선 2.2/40 · 겹화살표 « » 선 3.4/40 — 시안 SVG 좌표).
// 밟히면 초록 테두리 `#59E0A1` 2.5 + 바탕 진하게, 단추는 0.94배 · 2 아래로. 둘레가 라이트면 흰 판, 다크면 `#2C2C2E`.
// 원작식 금속 페달 그림(넓은 판 · 긴 판 · 가로 홈 줄무늬)은 그리지 않는다(설계서 §4 · §6.5).
//
// ── 굳지 않게(설계서 §2.8 · §5.3) ────────────────────────────────────────────────────────────────
// 페달마다 따로 `pointerInput` 이고 눌림은 **접촉 id 하나**에 묶는다. 뗌 · 시스템 취소(Compose 가 가짜 뗌을 보낸다) · 판 얼림 · 결과 진입 ·
// 화면 닫힘 어느 쪽이든 `finally` 가 눌림을 거두고 구동기에 놓음을 넘긴다(얼림 · 결과는 입력 키가 바뀌어 코루틴이 끊긴다). 구동기 쪽도
// 얼리는 순간(`applyPauseState`) · 결과 진입(틱) · 화면 사라짐(아래 DisposableEffect)에서 엔진의 둘을 놓는다 — 화면과 엔진이 따로 막는다.
// 두 손가락 동시 누름은 중립이다(엔진 `throttle = 가속 − 브레이크`). 누르는 동안 햅틱은 없다(연속 입력이라 시끄럽다 — §5.3).
// **밝힘은 엔진의 눌림을 따른다**(아이폰과 같다): 끝 연출처럼 엔진이 누름을 버리는 동안 손가락이 있어도 켜지지 않는다 — 보이는 것 = 차가 받는 것.
package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 페달 시험 꼬리표. */
object HillPedalTags {
    const val GAS: String = "minigame.hill.gas"
    const val BRAKE: String = "minigame.hill.brake"
}

/** 페달 줄 치수 · 색(설계서 §5.3 — 173×92 둘 + 사이 12 · 시안 `hill-mock.html` `.pedal`). */
object HillPedalLayout {
    val height: Dp = 92.dp
    val spacing: Dp = 12.dp
    val corner: Dp = 20.dp
    /** 단추 · 글자 사이(시안 `gap:8px`)와 안쪽 좌우 여백(`padding:0 14px`). */
    val gap: Dp = 8.dp
    val inset: Dp = 14.dp
    /** 단추 한 변(시안 `.pic svg` 38). 안 그림은 40 칸 좌표를 이 크기로 줄여 그린다. */
    val knob: Dp = 38.dp
    /** 밟힌 단추: 0.94배 · 2 아래로(시안 `.pedal.on .pic`). */
    const val PRESSED_KNOB_SCALE: Float = 0.94f
    val pressedKnobDrop: Dp = 2.dp
    /** 밟힌 테두리 두께(시안 `.pedal.on` 2.5px) · 쉴 때 1. */
    val pressedBorderWidth: Dp = 2.5.dp
    /** 페달 글자 배율 상한(iOS `...accessibility1` 쯤 — 그보다 크면 92 높이 안에서 두 줄이 넘친다). */
    const val MAX_FONT_SCALE: Float = 1.3f
    /** 제목이 페달 폭을 넘으면 이 배율까지 줄인다(아이폰 `minimumScaleFactor(0.7)`). */
    const val MIN_TITLE_SCALE: Float = 0.7f
    /** 눌림 테두리(설계서 §5.3 `#59E0A1` — 근무 초록). */
    val pressedBorder: Color = Color(0xFF59E0A1)
    /** 다크 판 바탕(설계서 §5.3 `#2C2C2E`). */
    val darkSurface: Color = Color(0xFF2C2C2E)
    /** 라이트 밟힌 글자 — 시안 `.pedal.on .plab b` `#147A4A`(흰 판 위 대비). 다크는 근무 초록 그대로. */
    val pressedTitleLight: Color = Color(0xFF147A4A)

    /** 단추 선 · 화살표 색(시안: 라이트 눌림 `#2FA870` · 쉼 `#8E8E98`, 다크 눌림 근무 초록 · 쉼 흰 45% — 아이폰과 한 벌). */
    fun knobStroke(pressed: Boolean, dark: Boolean): Color = when {
        pressed && dark -> pressedBorder
        pressed -> Color(0xFF2FA870)
        dark -> Color.White.copy(alpha = 0.45f)
        else -> Color(0xFF8E8E98)
    }

    /** 단추 안 바탕(시안: 라이트 눌림 `#D9F7E9` · 쉼 `#F2F2F7`, 다크 눌림 근무 초록 18% · 쉼 흰 6%). */
    fun knobFill(pressed: Boolean, dark: Boolean): Color = when {
        pressed && dark -> pressedBorder.copy(alpha = 0.18f)
        pressed -> Color(0xFFD9F7E9)
        dark -> Color.White.copy(alpha = 0.06f)
        else -> Color(0xFFF2F2F7)
    }
}

/**
 * 페달 줄(폰). 결과 화면과 얼어 있는 동안 페달은 죽어 있다(엔진이 누름을 버린다 — 결과의 [다시]는 캔버스 탭이다). 손가락 눌림은 이 줄의 두 값([gas] · [brake])이 쥐고, 바뀔 때마다 둘을 함께 구동기에 넘긴다([GamesPlayController.setHillPedals] —
 * 누름은 얼어 있으면 구동기가 버리고, 뗌은 언제나 받는다). 밝힘 · '밟는 중' 은 엔진의 눌림(`hill.gasHeld` · `brakeHeld`)에서 읽는다.
 * 판은 프레임마다 새 값이라 쓰는 셋(결과인가 · 두 눌림)만 [derivedStateOf] 로 걸러 이 줄이 프레임마다 다시 그려지지 않게 한다.
 */
@Composable
fun HillPedals(controller: GamesPlayController, width: Dp, frozen: Boolean, modifier: Modifier = Modifier) {
    var gas by remember(controller) { mutableStateOf(false) }
    var brake by remember(controller) { mutableStateOf(false) }
    val resultShown by remember(controller) { derivedStateOf { controller.hill.phase == HillGame.Phase.Result } }
    val gasLit by remember(controller) { derivedStateOf { controller.hill.gasHeld } }
    val brakeLit by remember(controller) { derivedStateOf { controller.hill.brakeHeld } }
    val enabled = !frozen && !resultShown
    // 화면이 사라지면(뒤로 · 다른 게임) 엔진의 둘도 놓는다 — 손가락이 남은 채 떠나는 길.
    DisposableEffect(controller) { onDispose { controller.releaseHillPedals() } }
    val density = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(density.density, minOf(density.fontScale, HillPedalLayout.MAX_FONT_SCALE))) {
        Row(modifier.width(width).alpha(if (enabled) 1f else 0.45f), horizontalArrangement = Arrangement.spacedBy(HillPedalLayout.spacing)) {
            val pedalWidth = ((width - HillPedalLayout.spacing) / 2).coerceAtLeast(0.dp)
            HillPedal(
                title = GamesMiniGameText.hillBrakePedal, caption = GamesMiniGameText.hillBrakePedalCaption,
                accessibility = GamesMiniGameText.hillBrakePedalAccessibility, forward = false,
                pressed = brakeLit && enabled, enabled = enabled, tag = HillPedalTags.BRAKE, width = pedalWidth,
            ) { down ->
                brake = down
                controller.setHillPedals(gas, brake)
            }
            HillPedal(
                title = GamesMiniGameText.hillGasPedal, caption = GamesMiniGameText.hillGasPedalCaption,
                accessibility = GamesMiniGameText.hillGasPedalAccessibility, forward = true,
                pressed = gasLit && enabled, enabled = enabled, tag = HillPedalTags.GAS, width = pedalWidth,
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
 * 죽어 있으면(얼림 · 결과) 보조 기술에도 '사용 중지'라고 알린다 — 단추 역할만 남기면 눌러 볼 수 있는 단추로 읽힌다.
 */
@Composable
internal fun HillPedal(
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
    val dark = colors.isDark
    val onChange by rememberUpdatedState(onPressedChange)
    val shape = RoundedCornerShape(HillPedalLayout.corner)
    val base = if (dark) HillPedalLayout.darkSurface else Color.White
    val green = HillPedalLayout.pressedBorder
    val titleInk = if (pressed) (if (dark) green else HillPedalLayout.pressedTitleLight) else colors.label
    val titleStyle = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = titleInk)
    val titleSize = titleStyle.fontSize.takeIf { it.isSp } ?: 17.sp
    Row(
        Modifier
            .width(width)
            .height(HillPedalLayout.height)
            .clip(shape)
            .background(base)
            .background(if (pressed) green.copy(alpha = if (dark) 0.20f else 0.16f) else Color.Transparent)
            .border(if (pressed) HillPedalLayout.pressedBorderWidth else 1.dp, if (pressed) green else colors.separator, shape)
            .testTag(tag)
            .semantics {
                contentDescription = accessibility
                role = Role.Button
                if (pressed) stateDescription = GamesMiniGameText.hillPedalPressedValue
                if (!enabled) disabled()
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
            .padding(horizontal = HillPedalLayout.inset),
        horizontalArrangement = Arrangement.spacedBy(HillPedalLayout.gap),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // 두 페달 모두 [단추 | 글자](시안 · 아이폰 8ccdf0f7). 화살표 방향만 다르다(« 브레이크 · » 가속).
        PedalKnob(
            forward, pressed, dark,
            Modifier.size(HillPedalLayout.knob).clearAndSetSemantics { }.graphicsLayer {
                val k = if (pressed) HillPedalLayout.PRESSED_KNOB_SCALE else 1f
                scaleX = k
                scaleY = k
                translationY = if (pressed) HillPedalLayout.pressedKnobDrop.toPx() else 0f
            },
        )
        Column(Modifier.weight(1f, fill = false).clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(
                title, style = titleStyle, maxLines = 1, overflow = TextOverflow.Clip,
                autoSize = TextAutoSize.StepBased(minFontSize = titleSize * HillPedalLayout.MIN_TITLE_SCALE, maxFontSize = titleSize, stepSize = 0.5.sp),
            )
            BasicText(
                caption, style = MaterialTheme.typography.bodySmall.copy(color = colors.label2), maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/**
 * 둥근 단추 + 겹화살표(« · ») — 페달 판 그림 대신(설계서 §4). 시안 SVG(`viewBox 0 0 40 40` · 원 r17 선 2.2 · 화살표 선 3.4)를 그대로 줄여 그린다:
 * 브레이크 `M19.5 12.5 L12.5 20 L19.5 27.5 M27.5 12.5 L20.5 20 L27.5 27.5`, 가속은 좌우 거울.
 */
@Composable
private fun PedalKnob(forward: Boolean, pressed: Boolean, dark: Boolean, modifier: Modifier) {
    val stroke = HillPedalLayout.knobStroke(pressed, dark)
    val fill = HillPedalLayout.knobFill(pressed, dark)
    Canvas(modifier) {
        val s = size.minDimension / 40f
        val center = Offset(size.width / 2, size.height / 2)
        drawCircle(fill, 17f * s, center)
        drawCircle(stroke, 17f * s, center, style = Stroke(2.2f * s))
        fun x(v: Float): Float = center.x + ((if (forward) 40f - v else v) - 20f) * s
        fun y(v: Float): Float = center.y + (v - 20f) * s
        val path = Path().apply {
            moveTo(x(19.5f), y(12.5f)); lineTo(x(12.5f), y(20f)); lineTo(x(19.5f), y(27.5f))
            moveTo(x(27.5f), y(12.5f)); lineTo(x(20.5f), y(20f)); lineTo(x(27.5f), y(27.5f))
        }
        drawPath(path, stroke, style = Stroke(3.4f * s, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}
