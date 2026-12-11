// 원본: 없음 — 〔판 14〕 게임 칸 상태 딱지 '할 일'(● 내 차례 · 신청 N · 초대 N) 두 가지를 픽셀로 잰다(인계 ios-to-android-1211 §1 · 아이폰 96f4042d).
//  ① 점은 하나 — 12-11 까지 TileBadge 가 점을 하나 더 그려 '● ● 내 차례'였다(옛 길이면 점 덩어리 둘 → 빨강).
//  ② 점 · 글 = accentOnGlass(#C9B8FF) 두 모드 같음 — 딱지 바탕(glassChip)이 두 모드 같은 밤 톤이라, 밝은 accent(#6346C4)는 읽히지 않았다(옛 길이면 밝은 판 점이 #6346C4 → 빨강).
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.theme.AingColors
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class PhoneHubTileBadgeTest {
    private val lavender = 0xFFC9B8FF.toInt()
    private val lightAccent = 0xFF6346C4.toInt()

    private fun near(argb: Int, target: Int, tolerance: Int = 14): Boolean =
        (0..2).all { shift -> abs(((argb shr (shift * 8)) and 0xFF) - ((target shr (shift * 8)) and 0xFF)) <= tolerance }

    /** 강조색(라벤더든 밝은 accent 든) 픽셀 덩어리 가운데 '꽉 찬 동그라미'(점 6dp × 밀도 3 ≈ 18px) 들의 가운데 색. */
    private fun dots(map: PixelMap): List<Int> {
        val w = map.width
        val h = map.height
        val hit = Array(h) { y -> BooleanArray(w) { x -> map[x, y].toArgb().let { near(it, lavender) || near(it, lightAccent) } } }
        val seen = Array(h) { BooleanArray(w) }
        val found = mutableListOf<Int>()
        for (y0 in 0 until h) for (x0 in 0 until w) {
            if (!hit[y0][x0] || seen[y0][x0]) continue
            var minX = x0; var maxX = x0; var minY = y0; var maxY = y0; var count = 0
            val queue = ArrayDeque(listOf(x0 to y0))
            seen[y0][x0] = true
            while (queue.isNotEmpty()) {
                val (x, y) = queue.removeFirst()
                count++
                minX = minOf(minX, x); maxX = maxOf(maxX, x); minY = minOf(minY, y); maxY = maxOf(maxY, y)
                for ((nx, ny) in listOf(x + 1 to y, x - 1 to y, x to y + 1, x to y - 1)) {
                    if (nx in 0 until w && ny in 0 until h && hit[ny][nx] && !seen[ny][nx]) { seen[ny][nx] = true; queue.addLast(nx to ny) }
                }
            }
            val bw = maxX - minX + 1
            val bh = maxY - minY + 1
            val fill = count.toDouble() / (bw * bh)
            if (bw in 13..23 && bh in 13..23 && abs(bw - bh) <= 3 && fill >= 0.65) found += map[(minX + maxX) / 2, (minY + maxY) / 2].toArgb()
        }
        return found
    }

    private fun badgeDots(dark: Boolean, badge: GamesHubBadge, text: String): List<Int> {
        var result: List<Int> = emptyList()
        runDesktopComposeUiTest {
            setContent {
                CompositionLocalProvider(LocalDensity provides Density(3f)) {
                    AingTheme(dark = dark) {
                        Box(Modifier.testTag("badge").background(Color(0xFF15161C)).padding(4.dp)) { TileBadge(badge, text) }
                    }
                }
            }
            result = dots(onNodeWithTag("badge").captureToImage().toPixelMap())
        }
        return result
    }

    @Test
    fun todoBadgesDrawOneLavenderDotInBothModes() {
        for (dark in listOf(false, true)) {
            for ((badge, text) in listOf(GamesHubBadge.MyTurn to "내 차례", GamesHubBadge.Incoming(2) to "신청 2")) {
                val dots = badgeDots(dark, badge, text)
                assertEquals(1, dots.size, "점은 하나(${if (dark) "어두운" else "밝은"} · $text) — 점 색 ${dots.map { Integer.toHexString(it) }}")
                assertEquals(true, near(dots.single(), lavender, 6), "점 = #C9B8FF 두 모드 같음(${if (dark) "어두운" else "밝은"} · $text): ${Integer.toHexString(dots.single())}")
            }
        }
        assertEquals(AingColors.Light.accentOnGlass, AingColors.Dark.accentOnGlass, "두 모드 같은 값")
        assertEquals(AingColors.Dark.accent, AingColors.Dark.accentOnGlass, "어두운 판은 그대로(어두운 accent 와 같은 값)")
    }
}
