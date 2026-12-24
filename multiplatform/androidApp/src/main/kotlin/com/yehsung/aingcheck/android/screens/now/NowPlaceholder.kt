package com.yehsung.aingcheck.android.screens.now

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import com.yehsung.aingcheck.ui.theme.AingTheme

// 〔판 22 · 대표 #d_k4xs0wi71Lmo〕 서버가 답하기 전의 두 모양: 모르는 글의 자리만 · 보이지만 안 눌리는 칸.

/** 모르는 글: 같은 크기의 자리만 둥근 막대로 그린다(글은 그리지 않고 읽지도 않는다 — 글자 크기를 키워도 자리가 같다). */
@Composable
internal fun Modifier.nowPlaceholder(active: Boolean): Modifier {
    if (!active) return this
    val color = AingTheme.colors.fill
    return clearAndSetSemantics {}.drawWithContent {
        val height = size.height * BAR
        drawRoundRect(color, Offset(0f, (size.height - height) / 2), Size(size.width, height), CornerRadius(height / 2))
    }
}

/** 서버가 답하기 전이라 안 눌린다: 모양은 같고, 누름을 먼저 삼키고, 읽기 도구에는 [spoken] 한 문장만 준다(누를 것이 없다). */
internal fun Modifier.nowNotYet(active: Boolean, spoken: String): Modifier = if (!active) this else nowSwallowTouches().clearAndSetSemantics { contentDescription = spoken }

/** 떼는 손만 먼저 삼킨다 — 안의 단추는 안 눌리고, 그 위에서 화면을 밀어 넘기는 것은 된다(못 받아 마지막 값이 오래 서 있을 때도). */
internal fun Modifier.nowSwallowTouches(): Modifier = pointerInput(Unit) {
    awaitPointerEventScope {
        while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { if (it.changedToUpIgnoreConsumed()) it.consume() }
    }
}

private const val BAR = 0.62f
