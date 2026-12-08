// 새 디자인 0단계(12-08): 글자 크기 표(AingTypeScale)를 기준표 .claude/mobile-design-1207/spec/TOKENS.md §3-3 의 숫자와 대조한다.
// 기대값은 구현을 베끼지 않고 기준표 표를 그대로 옮긴 [TOKENS] 상수에서 온다(옛 판은 애플 HIG 표 + Swift 원문 굵기와 대조했다 —
// 새 디자인이 그 대응을 일부러 버렸다: 큰 제목 34 → 32, 본문 17 → 16 Medium 등).
// 그리고 컴포지션 안에서 aingTypography() 를 꺼내 Typography 의 TextStyle 게터를 **반사로 전부** 열거(15개)해, 역할마다
// 크기·행간·굵기·자간이 표와 같고 글꼴이 번들 Pretendard 다섯 굵기 묶음인지 잰다(기본 글꼴로 새면 빨강).
package com.yehsung.aingcheck.ui.theme

import androidx.compose.material3.Typography
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontListFontFamily
import androidx.compose.ui.text.font.FontWeight
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.fonts.Pretendard
import com.yehsung.aingcheck.ui.fonts.pretendardFontFamily
import java.lang.reflect.Modifier
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class AingTypographyTest {
    /** 기준표 TOKENS §3-3(크기/행간 · 굵기 · 자간 em) — 표를 손으로 옮긴 값. */
    private data class Row(val size: Float, val leading: Float, val weight: FontWeight, val trackingEm: Float = 0f)

    private val tokens: Map<String, Row> = mapOf(
        "displayLarge" to Row(54f, 60f, FontWeight.Medium, -0.035f),
        "displayMedium" to Row(40f, 48f, FontWeight.Bold),
        "displaySmall" to Row(36f, 43f, FontWeight.Bold),
        "headlineLarge" to Row(32f, 40f, FontWeight.Bold, -0.02f),
        "headlineMedium" to Row(26f, 32f, FontWeight.Bold, -0.02f),
        "headlineSmall" to Row(22f, 28f, FontWeight.Bold, -0.02f),
        "titleLarge" to Row(20f, 25f, FontWeight.Bold),
        "titleMedium" to Row(17f, 22f, FontWeight.SemiBold, -0.01f),
        "titleSmall" to Row(16f, 21f, FontWeight.Medium, -0.01f),
        "bodyLarge" to Row(16f, 21f, FontWeight.Medium, -0.01f),
        "bodyMedium" to Row(15f, 20f, FontWeight.Medium, -0.01f),
        "bodySmall" to Row(13f, 18f, FontWeight.Medium),
        "labelLarge" to Row(15f, 20f, FontWeight.SemiBold, -0.01f),
        "labelMedium" to Row(12f, 16f, FontWeight.SemiBold),
        "labelSmall" to Row(11f, 13f, FontWeight.Bold, 0.02f),
    )

    @Test
    fun weightsAreOnlyFiveHundredSixHundredSevenHundred() {
        // 기준표: 굵기는 500 · 600 · 700 셋뿐(옛 자리 titleLarge 도 700).
        val bad = AingTypeScale.steps.filter { it.weight !in setOf(FontWeight.Medium, FontWeight.SemiBold, FontWeight.Bold) }
        assertTrue(bad.isEmpty(), "500 · 600 · 700 밖 굵기: $bad")
    }

    @Test
    fun typeScaleMatchesTheTokensTable() {
        val expected = tokens
        assertEquals(15, expected.size, "기대 표가 15역할이 아니다")
        val actual = AingTypeScale.steps.associateBy { it.role }
        assertEquals(expected.keys, actual.keys, "역할 집합")
        val wrong = expected.mapNotNull { (role, e) ->
            val s = actual.getValue(role)
            if (s.size == e.size && s.lineHeight == e.leading && s.weight == e.weight && s.trackingEm == e.trackingEm) null
            else "$role: 표 ${s.size}/${s.lineHeight} ${s.weight.weight} ${s.trackingEm} ≠ 기대 ${e.size}/${e.leading} ${e.weight.weight} ${e.trackingEm}"
        }
        assertTrue(wrong.isEmpty(), "글자 크기 표가 TOKENS §3-3 와 다르다:\n" + wrong.joinToString("\n"))
    }

    /** 앱이 실제로 쓰는 Typography(컴포지션 안 aingTypography())의 15역할 전부: 표 값 그대로 + 글꼴 = Pretendard. */
    @Test
    fun everyRoleOfTheComposedTypographyUsesPretendardAndTheTable() {
        var typography: Typography? = null
        var pretendard: FontFamily? = null
        DesktopSnapshots.render(4, 4, frames = 3) {
            typography = aingTypography()
            pretendard = pretendardFontFamily()
        }
        val typo = assertNotNull(typography, "컴포지션이 돌지 않았다")
        val family = assertNotNull(pretendard)
        val roles = Typography::class.java.methods.filter { m ->
            Modifier.isPublic(m.modifiers) && !Modifier.isStatic(m.modifiers) && m.parameterCount == 0 &&
                m.returnType == TextStyle::class.java && m.name.startsWith("get") && '$' !in m.name
        }.associate { m -> m.name.removePrefix("get").replaceFirstChar { it.lowercaseChar() } to (m.invoke(typo) as TextStyle) }
        assertEquals(15, roles.size, "Typography 공개 역할 수가 바뀌었다(M3 판 변경?): ${roles.keys.sorted()}")
        val table = tokens
        assertEquals(table.keys, roles.keys, "Typography 역할 ↔ 기대 표")
        val faces = Pretendard.faces.map { it.weight }
        val wrong = mutableListOf<String>()
        for ((role, style) in roles.toSortedMap()) {
            val row = table.getValue(role)
            if (style.fontSize.value != row.size || style.lineHeight.value != row.leading || style.fontWeight != row.weight ||
                style.letterSpacing.value != row.trackingEm || !style.letterSpacing.isEm
            ) {
                wrong += "$role: ${style.fontSize}/${style.lineHeight} ${style.fontWeight} ${style.letterSpacing} ≠ ${row.size}/${row.leading} ${row.weight.weight} ${row.trackingEm}em"
            }
            val f = style.fontFamily
            if (f !is FontListFontFamily || f.fonts.map { it.weight } != faces || f != family) {
                wrong += "$role: 글꼴이 Pretendard 묶음이 아니다($f)"
            }
        }
        assertTrue(wrong.isEmpty(), "aingTypography():\n" + wrong.joinToString("\n"))
        // 비교 대상이 정말 Pretendard 다: 묶음의 글꼴 다섯이 번들 리소스(pretendard_*.otf)를 가리킨다.
        val fonts = (family as FontListFontFamily).fonts.map { it.toString() }
        assertTrue(fonts.size == 5 && fonts.all { "pretendard_" in it }, "Pretendard 묶음이 번들 글꼴을 가리키지 않는다: $fonts")
    }
}
