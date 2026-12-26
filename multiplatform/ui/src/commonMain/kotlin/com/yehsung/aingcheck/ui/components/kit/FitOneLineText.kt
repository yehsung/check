// 〔판 14 출시 전 R34〕 한 줄 글을 칸 폭에 맞춰 조금 줄여 넣는 부품(아이폰 minimumScaleFactor 와 같은 뜻).
package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.sp

/**
 * 한 줄 글 — 칸 폭에 안 들어가면 글자를 [minScale] 배까지 0.5sp 씩 줄여 넣고, 그래도 넘치면 말줄임(아이폰 `minimumScaleFactor`).
 * 글 폭은 직접 잰다 — BasicText 의 autoSize 는 말줄임과 함께 쓰면 넘침을 못 알아채(데스크톱 렌더러) 큰 글씨 그대로 '딸기 케이크 아...'로 잘랐다.
 */
@Composable
fun FitOneLineText(text: String, style: TextStyle, modifier: Modifier = Modifier, minScale: Float = 0.8f) {
    val measurer = rememberTextMeasurer()
    BoxWithConstraints(modifier) {
        val maxWidth = constraints.maxWidth
        val fitted = remember(text, style, maxWidth, measurer) { // 재는 도구는 글자 크기 설정이 바뀌면 새것이다 — 화면을 연 채 바꿔도 다시 잰다
            val full = style.fontSize
            if (maxWidth == Constraints.Infinity || !full.isSp) return@remember style
            val min = full.value * minScale
            var size = full.value
            while (true) {
                val width = measurer.measure(text, style.copy(fontSize = size.sp), maxLines = 1, softWrap = false).size.width
                // 줄인 크기는 한 픽셀 남긴다 — 여기서 잰 폭과 그릴 때의 폭이 반올림으로 1 어긋나, 꽉 찬 크기에서 '…'이 붙었다.
                val room = if (size < full.value) maxWidth - 1 else maxWidth
                if (width <= room || size <= min) break
                size = (size - 0.5f).coerceAtLeast(min)
            }
            style.copy(fontSize = size.sp)
        }
        BasicText(text, style = fitted, maxLines = 1, overflow = TextOverflow.Ellipsis, softWrap = false)
    }
}
