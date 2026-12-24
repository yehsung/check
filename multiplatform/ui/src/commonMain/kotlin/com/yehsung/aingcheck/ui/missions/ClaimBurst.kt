// 원본: Sources/CheckMobileKit/Me/MeClaimBurstCurve.swift · MeClaimBurstViews.swift @ e54f615d6(폰 1.0.31)
//
// 받기 연출 — 모양은 [MeClaimBurstCurve] 한 곳이고 두 폰이 같은 값을 쓴다(HANDOFF-ios-1030.md '미션 루비').
//  맨 위 칸의 루비 줄에서 떠올랐다가 흐려지고, 그 뒤에 새 글이 나온다. 도는 동안 그 자리의 단추는 비워 둔다.
// 언제 서고 걷히는가는 스토어다(startClaimBurst · claimBurstDidEnd). 동작 줄이기면 부르는 줄이 연출을 아예 안 세운다.
// 시계는 **그릴 때만** 읽는다 — 밖에서 읽으면 프레임마다 줄을 새로 짜서 덜컥거린다. 불투명도는 곧은 선이다(이징으로 깎지 않는다).
package com.yehsung.aingcheck.ui.missions

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.shop.MeType
import com.yehsung.aingcheck.ui.shop.MeType.digits
import com.yehsung.aingcheck.ui.shop.rememberRuby
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 받기 연출의 모양 — [t] 는 0…1 의 곧은 시간이고 이징은 여기서만 건다. */
object MeClaimBurstCurve {
    const val PILL_MS = 900
    const val PILL_RISE = 16f
    /** 알약이 간 뒤 새 글이 나오는 시간. */
    const val FOLLOW_IN_MS = 200
    private const val PILL_RISE_END = 0.6f
    private const val PILL_FADE_START = 0.62f

    data class Pill(val y: Float, val opacity: Float)

    /** 다 오른 뒤에만 흐려진다. */
    fun pill(t: Float): Pill = Pill(-PILL_RISE * smooth(t / PILL_RISE_END), 1 - clamp((t - PILL_FADE_START) / (1 - PILL_FADE_START)))

    private fun clamp(v: Float): Float = v.coerceIn(0f, 1f)

    /** 멈춘 데서 출발해 멈추며 닿는다(양 끝 속도 0). */
    private fun smooth(v: Float): Float = clamp(v).let { it * it * (3 - 2 * it) }
}

/** 곧은 시간 0 → 1 을 한 번 흘리고 끝나면 알린다. [frozen] 이 있으면 그 시각에 멈춘 그림(스냅숏). 돌려주는 값은 그릴 때 읽는다. */
@Composable
private fun rememberClaimClock(serial: Int, millis: Int, frozen: Float?, onPlayed: () -> Unit): () -> Float {
    val played by rememberUpdatedState(onPlayed)
    val clock = remember(serial) { Animatable(0f) }
    LaunchedEffect(serial, frozen) {
        if (frozen == null) {
            clock.animateTo(1f, tween(millis, easing = LinearEasing))
            played()
        }
    }
    return remember(clock, frozen) { { frozen ?: clock.value } }
}

/** "💎 +N" 한 덩어리 — 줄의 보상 글과 연출이 **같은 글자**라 연출이 끝나도 튀지 않는다. [tint] 는 그릴 때 읽는다. */
@Composable
internal fun MeRewardAmount(text: String, modifier: Modifier = Modifier, tint: () -> Color) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        RubyIcon(rememberRuby(14f), 14.dp)
        BasicText(text, style = MeType.footnote.copy(fontWeight = FontWeight.Bold).digits(), color = { tint() }, softWrap = false, maxLines = 1)
    }
}

/** 받은 "+N" 이 떠올랐다 사라진다. 부르는 줄이 오른쪽 끝에 세우고, 도는 동안 그 자리의 글 · 단추를 비워 둔다([hiddenWhile]). */
@Composable
fun MeClaimBurstView(amount: Long, serial: Int, modifier: Modifier = Modifier, frozenProgress: Float? = null, onEnd: () -> Unit = {}) {
    val c = AingTheme.colors
    val clock = rememberClaimClock(serial, MeClaimBurstCurve.PILL_MS, frozenProgress, onEnd)
    MeRewardAmount(
        MeText.claimAmount(amount),
        modifier
            .clearAndSetSemantics { testTag = MissionTags.BURST }
            .padding(end = AingDimens.space3 - CAPSULE_X)
            .graphicsLayer {
                val f = MeClaimBurstCurve.pill(clock())
                translationY = f.y.dp.toPx()
                alpha = f.opacity
            }
            .background(c.surface, CircleShape)
            .background(c.accentTint, CircleShape)
            .padding(horizontal = CAPSULE_X, vertical = CAPSULE_Y),
    ) { c.accent }
}

/** 알약([pill])이 도는 동안 비워 두고, 간 뒤 0.2초에 곧은 선으로 나온다. */
@Composable
internal fun Modifier.hiddenWhile(pill: Pair<Int, Long>?): Modifier {
    val shown = remember { Animatable(1f) }
    LaunchedEffect(pill?.first) {
        if (pill != null) shown.snapTo(0f) else if (shown.value < 1f) shown.animateTo(1f, tween(MeClaimBurstCurve.FOLLOW_IN_MS, easing = LinearEasing))
    }
    return graphicsLayer { alpha = if (pill != null) 0f else shown.value }
}

private val CAPSULE_X = AingDimens.space2
private val CAPSULE_Y = 5.dp
