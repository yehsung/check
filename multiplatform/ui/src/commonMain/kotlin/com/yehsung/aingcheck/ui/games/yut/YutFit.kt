// 원본 없음 — 작은 화면에서 윷놀이 판이 밀지 않아도 다 보이게 하는 자리 나눔(12-23 · 아이폰과 같은 규칙).
//
// 다 들어가는 화면은 지금 자리 그대로다. 안 들어가면 순서대로: ① 빈 곳을 줄이고 ② 남은 높이만큼 말판을 줄인다(폭의 85%까지)
// ③ 1:1 에서 그보다 작아져야 하면 [나가기]를 이모지 줄 오른쪽 끝에 올리고 그만큼 말판을 다시 키운다 ④ 말판은 250 보다 작아지지 않는다(칸 사이가 좁아 누르기 어렵다 — 그래도 넘치면 민다).
// 아주 낮은 화면([YutFitRule.SLIM_BELOW])은 겹치는 글 두 줄(말 수 · '던진 결과')을 빼서 자리를 만든다. 두 모드가 같다.
package com.yehsung.aingcheck.ui.games.yut

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.math.min

/** 자리 나눔 계산(px 이든 dp 이든 한 단위로). */
internal object YutFitRule {
    /** [gap] 요소 사이 · [boardPad] 말판 위아래 · [top] · [bottom] 화면 끝 · [boardFloor] 말판 가장 작은 변. */
    data class Spaces(val gap: Int, val boardPad: Int, val top: Int, val bottom: Int)
    data class Plan(val spaces: Spaces, val board: Int, val leaveBeside: Boolean)

    const val SEPARATE_LEAST = 0.85
    /** 판이 쓸 높이가 이보다 낮으면(dp) 글 두 줄을 뺀다. */
    const val SLIM_BELOW = 560
    const val BOARD_LEAST = 250
    const val BOARD_LEAST_SLIM = 230

    /**
     * [heights] = 말판과 이모지 줄 · [나가기]를 뺀 요소들의 높이 · [online] · [leave] = 이모지 줄 · [나가기] 높이(없으면 null) ·
     * [canShare] = 이모지 줄과 [나가기]가 한 줄에 들어가는가.
     */
    fun plan(
        available: Int, boardMax: Int, boardFloor: Int, roomy: Spaces, tight: Spaces,
        heights: List<Int>, online: Int?, leave: Int?, canShare: Boolean,
    ): Plan {
        fun room(s: Spaces, tail: List<Int>): Int {
            val all = heights + tail
            return available - s.top - s.bottom - s.boardPad * 2 - s.gap * all.size - all.sum()
        }
        val apart = listOfNotNull(online, leave)
        // 맨 아래 빈 곳은 넘쳐도 가려지는 것이 없으니 다 들어간 것으로 친다.
        if (room(roomy, apart) + roomy.bottom >= boardMax) return Plan(roomy, boardMax, leaveBeside = false)
        val board = room(tight, apart)
        val beside = canShare && online != null && leave != null && board < boardMax * SEPARATE_LEAST
        val fitted = if (beside) room(tight, listOf(max(online!!, leave!!))) else board
        return Plan(tight, fitted.coerceIn(min(boardFloor, boardMax), boardMax), beside)
    }
}

/**
 * 이모지 줄의 자리: [돌아왔어요]([hasLead])는 왼쪽 끝, 이모지는 남은 칸 가운데. 사이는 12 — 모자라면 4 까지만 좁힌다(이모지 크기는 그대로).
 * [spacing] 은 가장 좁을 때 값이라 줄의 고유 폭이 '꼭 필요한 폭'이 된다.
 */
internal class YutEmojiArrangement(private val hasLead: Boolean) : Arrangement.Horizontal {
    override val spacing: Dp get() = 4.dp

    override fun Density.arrange(totalSize: Int, sizes: IntArray, layoutDirection: LayoutDirection, outPositions: IntArray) {
        val first = if (hasLead) 1 else 0
        val lead = if (hasLead) sizes[0] else 0
        val faces = sizes.sum() - lead
        val gaps = sizes.size - 1
        val gap = if (gaps == 0) 0 else ((totalSize - lead - faces) / gaps).coerceIn(4.dp.roundToPx(), 12.dp.roundToPx())
        val start = lead + if (hasLead) gap else 0
        val width = faces + gap * (sizes.size - first - 1)
        if (hasLead) outPositions[0] = 0
        var x = start + max(0, (totalSize - start - width) / 2)
        for (i in first until sizes.size) {
            outPositions[i] = x
            x += sizes[i] + gap
        }
    }
}

/** 한 판 동안 말판 크기가 오르내리지 않게 붙드는 값(그리기 상태가 아니다 — 재는 자리에서만 읽고 쓴다). */
private class YutFitMemory {
    var key: Any? = null
    var line = Int.MAX_VALUE
    var playing: YutFitRule.Plan? = null
}

private enum class YutFitSlot { Seats, Line, Actions, Online, Leave, Board }

/**
 * 판 화면의 세로 자리. 말판은 다른 요소보다 **앞에** 그린다 — 아래에서 날아오는 윷가락이 결과 줄 뒤로 가려지지 않게.
 * [finished] 면 두던 때의 말판 크기를 그대로 쓴다(끝나는 순간 판이 커지지 않게).
 */
@Composable
internal fun YutFitColumn(
    available: Dp,
    boardMax: Dp,
    finished: Boolean,
    seats: @Composable () -> Unit,
    board: @Composable (Dp) -> Unit,
    line: @Composable () -> Unit,
    actions: @Composable () -> Unit,
    online: (@Composable () -> Unit)?,
    leave: (@Composable () -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val memory = remember { YutFitMemory() }
    SubcomposeLayout(modifier.fillMaxWidth()) { constraints ->
        val width = constraints.maxWidth
        val loose = Constraints(maxWidth = width)
        val height = available.roundToPx()
        val most = boardMax.roundToPx()
        val key = listOf(width, height, density, fontScale)
        if (memory.key != key) {
            memory.key = key
            memory.line = Int.MAX_VALUE
            memory.playing = null
        }
        fun measure(slot: YutFitSlot, content: @Composable () -> Unit): Placeable = subcompose(slot) { Box { content() } }.single().measure(loose)

        val seatsBox = measure(YutFitSlot.Seats, seats)
        val lineBox = measure(YutFitSlot.Line, line)
        val actionsBox = measure(YutFitSlot.Actions, actions)
        val leaveBox = leave?.let { measure(YutFitSlot.Leave, it) }
        val onlineRow = online?.let { content -> subcompose(YutFitSlot.Online) { Box { content() } }.single() }
        // 알림이 두 줄로 길어져도 말판은 그대로 둔다.
        memory.line = min(memory.line, lineBox.height)

        // 이모지를 누르려다 [나가기]를 누르지 않게 띄운다.
        val sideGap = 24.dp.roundToPx()
        val fresh = YutFitRule.plan(
            available = height, boardMax = most, boardFloor = (if (available < YutFitRule.SLIM_BELOW.dp) YutFitRule.BOARD_LEAST_SLIM else YutFitRule.BOARD_LEAST).dp.roundToPx(),
            roomy = YutFitRule.Spaces(14.dp.roundToPx(), 4.dp.roundToPx(), 6.dp.roundToPx(), 16.dp.roundToPx()),
            tight = YutFitRule.Spaces(8.dp.roundToPx(), 0, 4.dp.roundToPx(), 8.dp.roundToPx()),
            heights = listOf(seatsBox.height, memory.line, actionsBox.height),
            online = onlineRow?.maxIntrinsicHeight(width), leave = leaveBox?.height,
            canShare = onlineRow != null && leaveBox != null && onlineRow.maxIntrinsicWidth(Constraints.Infinity) + sideGap + leaveBox.width <= width,
        )
        val plan = if (finished) memory.playing ?: fresh else fresh.also { memory.playing = it }
        val boardBox = subcompose(YutFitSlot.Board) { Box { board(plan.board.toDp()) } }.single().measure(loose)
        val onlineBox = onlineRow?.measure(if (plan.leaveBeside && leaveBox != null) Constraints(maxWidth = width - sideGap - leaveBox.width) else loose)

        // 위에서부터 놓을 자리를 먼저 셈한다.
        val s = plan.spaces
        val spots = ArrayList<Triple<Placeable, Int, Int>>()
        var y = s.top
        fun put(box: Placeable, pad: Int = 0) {
            y += pad
            spots += Triple(box, (width - box.width) / 2, y)
            y += box.height + pad + s.gap
        }
        put(seatsBox)
        put(boardBox, s.boardPad)
        put(lineBox)
        put(actionsBox)
        if (plan.leaveBeside && onlineBox != null && leaveBox != null) {
            val row = max(onlineBox.height, leaveBox.height)
            spots += Triple(onlineBox, 0, y + (row - onlineBox.height) / 2)
            spots += Triple(leaveBox, width - leaveBox.width, y + (row - leaveBox.height) / 2)
            y += row + s.gap
        } else {
            onlineBox?.let { put(it) }
            leaveBox?.let { put(it) }
        }
        layout(width, y - s.gap + s.bottom) {
            for ((box, x, top) in spots) box.placeRelative(x, top, zIndex = if (box === boardBox) 1f else 0f)
        }
    }
}
