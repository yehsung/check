// 원본: 없음 — Android 13+ 테마 아이콘(iOS 에 없는 자리). res/mipmap-anydpi/ic_launcher*.xml 의 세 층 · res/mipmap-*/ic_launcher_{background,foreground,monochrome}.webp
// 12-11 새 아이콘 '그라데이션 · 굵게'(대표 #d_bSI4rWEOs10n · 넣기 승인 #d_hVxIhdvt1967 · 인계 .claude/app-icon-1208/deliver-1211/HANDOFF.md).
//
// 단색 층이 없으면 테마 아이콘을 켠 홈 화면에서 이 앱만 원색으로 남는다. 잰다: ① 네모 · 둥근 아이콘 둘 다 세 층이 붙었다 ② 세 층 모두 108dp 판이고 배경은 판 전체를 덮는다
// ③ 그림(아잉이 몸 · 체크)은 지름 66dp 안전 원 안이다(마스크에 안 잘린다 — 전경은 부드러운 바닥 그림자만 밖으로 번진다)
// ④ 단색 층이 캐릭터 + 체크로 읽힌다 — 몸은 반투명, 눈 · 입 · 체크는 꽉 칠해졌고, 눈 반짝임은 뚫렸고, 체크 둘레는 비어 몸과 떨어져 보인다.
// 좌표는 xxxhdpi 432px 판(1dp = 4px). 옛 고리 아이콘이면 ④가 빨강이 된다.
package com.yehsung.aingcheck.android.shell

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.AdaptiveIconDrawable
import android.graphics.drawable.Drawable
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "xxxhdpi")
class LauncherMonochromeIconTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    private fun layer(id: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
        val drawable = requireNotNull(context.getDrawable(id))
        drawable.setBounds(0, 0, SIZE, SIZE)
        drawable.draw(Canvas(bitmap))
        return bitmap
    }

    private fun Bitmap.alphaAt(x: Int, y: Int): Int = android.graphics.Color.alpha(getPixel(x, y))

    /** 안전 원(지름 66dp) 밖에 [minAlpha] 이상인 점이 없는지 · 칠한 점 수. */
    private fun Bitmap.paintedInsideSafeCircle(name: String, minAlpha: Int): Int {
        val safe = 33.0 * PX_PER_DP
        var painted = 0
        for (y in 0 until SIZE) for (x in 0 until SIZE) {
            if (alphaAt(x, y) < minAlpha) continue
            painted += 1
            val dx = x + 0.5 - SIZE / 2.0
            val dy = y + 0.5 - SIZE / 2.0
            assertTrue("$name ($x,$y) 가 지름 66dp 안전 원 밖이다 — 마스크에 잘린다", dx * dx + dy * dy <= safe * safe)
        }
        return painted
    }

    @Test
    fun bothLauncherIconsCarryAllThreeLayers() {
        for ((name, id) in listOf("ic_launcher" to R.mipmap.ic_launcher, "ic_launcher_round" to R.mipmap.ic_launcher_round)) {
            val icon = context.getDrawable(id) as AdaptiveIconDrawable
            assertNotNull("$name 에 배경 층이 없다", icon.background)
            assertNotNull("$name 에 전경 층이 없다", icon.foreground)
            assertNotNull("$name 에 단색 층이 없다 — 테마 아이콘에서 이 앱만 원색으로 남는다", icon.monochrome)
        }
    }

    @Test
    fun everyLayerIs108dpAndTheBackgroundFillsIt() {
        val density = context.resources.displayMetrics.density
        for ((name, id) in listOf("배경" to R.mipmap.ic_launcher_background, "전경" to R.mipmap.ic_launcher_foreground, "단색" to R.mipmap.ic_launcher_monochrome)) {
            val d: Drawable = requireNotNull(context.getDrawable(id))
            assertEquals("$name 층 너비", 108f, d.intrinsicWidth / density, 0.5f)
            assertEquals("$name 층 높이", 108f, d.intrinsicHeight / density, 0.5f)
        }
        val bg = layer(R.mipmap.ic_launcher_background)
        for ((x, y) in listOf(0 to 0, SIZE - 1 to 0, 0 to SIZE - 1, SIZE - 1 to SIZE - 1, SIZE / 2 to SIZE / 2)) {
            assertEquals("배경 ($x,$y) 가 비었다 — 마스크 모서리에 빈 곳이 보인다", 255, bg.alphaAt(x, y))
        }
    }

    @Test
    fun artStaysInsideTheSafeCircle() {
        val glyph = layer(R.mipmap.ic_launcher_monochrome).paintedInsideSafeCircle("단색", minAlpha = 1)
        assertTrue("단색 층 칠한 면이 너무 적다($glyph) — 실루엣이 비었다", glyph > SIZE * SIZE / 8)
        // 전경: 몸 · 체크(반 이상 불투명)는 안전 원 안. 그보다 옅은 바닥 그림자만 밖으로 번진다(잘려도 되는 그림자).
        val art = layer(R.mipmap.ic_launcher_foreground).paintedInsideSafeCircle("전경", minAlpha = 128)
        assertTrue("전경 그림이 너무 적다($art)", art > SIZE * SIZE / 8)
    }

    @Test
    fun monochromeReadsAsTheCharacterWithTheCheck() {
        val bitmap = layer(R.mipmap.ic_launcher_monochrome)
        fun solid(what: String, x: Int, y: Int) = assertTrue("$what($x,$y)이 꽉 칠해져 있어야 한다: ${bitmap.alphaAt(x, y)}", bitmap.alphaAt(x, y) >= 230)
        fun body(what: String, x: Int, y: Int) = assertTrue("$what($x,$y)이 반투명 몸이어야 한다: ${bitmap.alphaAt(x, y)}", bitmap.alphaAt(x, y) in 80..160)
        fun clear(what: String, x: Int, y: Int) = assertTrue("$what($x,$y)이 뚫려 있어야 한다: ${bitmap.alphaAt(x, y)}", bitmap.alphaAt(x, y) <= 40)
        body("머리", 216, 130)
        body("왼쪽 몸", 140, 220)
        body("오른볼", 250, 220)
        solid("왼눈", 179, 175)
        solid("오른눈", 254, 171)
        solid("입", 215, 196)
        solid("체크 가운데", 242, 259)
        clear("왼눈 반짝임", 177, 165)
        clear("오른눈 반짝임", 243, 166)
        clear("체크 둘레 틈(위)", 266, 231)
        clear("체크 둘레 틈(왼쪽 아래)", 231, 259)
        clear("몸 아래 바깥", 216, 350)
        clear("판 모서리", 30, 30)
    }

    private companion object {
        const val PX_PER_DP = 4
        const val SIZE = 108 * PX_PER_DP
    }
}
