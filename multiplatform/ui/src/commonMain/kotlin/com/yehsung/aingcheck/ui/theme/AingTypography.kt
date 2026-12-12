// 새 디자인 0단계(12-08 · 정본 .claude/mobile-design-1207/spec/TOKENS.md §3-1 · §3-3): 글 단은 크기 숫자 이름(type32 … type10 · timer54)이고
// M3 15칸은 그 단에 앉힌다. 굵기는 500 · 600 · 700 셋(+ 옛 화면 자리 titleLarge). 자간은 Pretendard 에 기준표 em 그대로.
// 굵기 갈래(17/700 · 16/600 …)는 M3 에 자리가 없어 [AingType] 하나에 둔다. 시험 AingTypographyTest 가 TOKENS §3-3 표와 대조한다.
//
//   M3 역할        새 값(크기/행간 굵기 자간)      기준표 단
//   displayLarge   54/60 Medium −0.035em          timer54
//   displayMedium  40/48 Bold                     (게임 판 숫자용 남김)
//   displaySmall   36/43 Bold                     〃
//   headlineLarge  32/40 Bold −0.02em             type32
//   headlineMedium 26/32 Bold −0.02em             type26
//   headlineSmall  22/28 Bold −0.02em             type22
//   titleLarge     20/25 Bold                     계단 밖(옛 자리 · M3 TopAppBar)
//   titleMedium    17/22 SemiBold −0.01em         type17 600
//   titleSmall     16/21 Medium −0.01em           type16 500
//   bodyLarge      16/21 Medium −0.01em           type16 500
//   bodyMedium     15/20 Medium −0.01em           type15 500
//   bodySmall      13/18 Medium                   type13 500
//   labelLarge     15/20 SemiBold −0.01em         type15 600(M3 단추 글)
//   labelMedium    12/16 SemiBold                 type12 600
//   labelSmall     11/13 Bold +0.02em             type11 700
package com.yehsung.aingcheck.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.ui.fonts.pretendardFontFamily

object AingTypeScale {
    /** (M3 역할, 크기 sp, 행간 sp, 굵기, 자간 em). 시험이 TOKENS §3-3 표와 대조한다(desktopTest AingTypographyTest). */
    data class Step(val role: String, val size: Float, val lineHeight: Float, val weight: FontWeight, val trackingEm: Float = 0f)

    val steps: List<Step> = listOf(
        Step("displayLarge", 54f, 60f, FontWeight.Medium, -0.035f),
        Step("displayMedium", 40f, 48f, FontWeight.Bold),
        Step("displaySmall", 36f, 43f, FontWeight.Bold),
        Step("headlineLarge", 32f, 40f, FontWeight.Bold, -0.02f),
        Step("headlineMedium", 26f, 32f, FontWeight.Bold, -0.02f),
        Step("headlineSmall", 22f, 28f, FontWeight.Bold, -0.02f),
        Step("titleLarge", 20f, 25f, FontWeight.Bold),
        Step("titleMedium", 17f, 22f, FontWeight.SemiBold, -0.01f),
        Step("titleSmall", 16f, 21f, FontWeight.Medium, -0.01f),
        Step("bodyLarge", 16f, 21f, FontWeight.Medium, -0.01f),
        Step("bodyMedium", 15f, 20f, FontWeight.Medium, -0.01f),
        Step("bodySmall", 13f, 18f, FontWeight.Medium),
        Step("labelLarge", 15f, 20f, FontWeight.SemiBold, -0.01f),
        Step("labelMedium", 12f, 16f, FontWeight.SemiBold),
        Step("labelSmall", 11f, 13f, FontWeight.Bold, 0.02f),
    )

    fun typography(family: FontFamily): Typography {
        val byRole = steps.associateBy { it.role }
        fun style(role: String): TextStyle {
            val s = byRole.getValue(role)
            return TextStyle(
                fontFamily = family,
                fontWeight = s.weight,
                fontSize = s.size.sp,
                lineHeight = s.lineHeight.sp,
                letterSpacing = s.trackingEm.em,
                // 〔판 14 출시 전 R17〕 한글 어절 단위 줄바꿈(Android) — 글 단에서 나온 모든 글(AingType · M3 역할 · 그 copy)이 물려받는다.
                lineBreak = AingLineBreak,
                localeList = AingTextLocale, // 〔R17〕 어구 줄바꿈은 글 언어가 한국어여야 일한다(영어 기기에서도)
            )
        }
        return Typography(
            displayLarge = style("displayLarge"), displayMedium = style("displayMedium"), displaySmall = style("displaySmall"),
            headlineLarge = style("headlineLarge"), headlineMedium = style("headlineMedium"), headlineSmall = style("headlineSmall"),
            titleLarge = style("titleLarge"), titleMedium = style("titleMedium"), titleSmall = style("titleSmall"),
            bodyLarge = style("bodyLarge"), bodyMedium = style("bodyMedium"), bodySmall = style("bodySmall"),
            labelLarge = style("labelLarge"), labelMedium = style("labelMedium"), labelSmall = style("labelSmall"),
        )
    }
}

/** 앱 글꼴 체계(Pretendard). */
@Composable
fun aingTypography(): Typography = AingTypeScale.typography(pretendardFontFamily())

/**
 * 기준표 글 단 이름(TOKENS §3-1) — 새 부품은 M3 역할 이름 대신 이것을 쓴다. 단의 기본 굵기는 M3 칸과 같고, M3 에 자리가 없는
 * 굵기 갈래(17/700 · 16/600 · 13/600 · 12/500 · 11/600 · 탭 이름 10)는 여기서만 만든다.
 */
object AingType {
    val type32: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.headlineLarge
    val type26: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.headlineMedium
    val type22: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.headlineSmall
    /** 17 600(하위 머리줄 제목 · 시트 제목). */
    val type17: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.titleMedium
    /** 17 700(게임 무리 머리). */
    val type17Bold: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold)
    /** 17 500(숫자 값). */
    val type17Num: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Medium)
    /** 16 500(목록 줄 · 사람 이름). */
    val type16: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.bodyLarge
    /** 16 600(큰 단추 · 카드 머리). */
    val type16Strong: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold)
    /** 15 500. */
    val type15: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.bodyMedium
    /** 15 600(작은 단추 · 순위 번호). */
    val type15Strong: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.labelLarge
    /** 13 500(보조 줄). */
    val type13: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.bodySmall
    /** 13 600(섹션 머리). */
    val type13Strong: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold)
    /** 12 600(그림 딱지). */
    val type12: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.labelMedium
    /** 12 500(꼬리표). */
    val type12Regular: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Medium)
    /** 11 700(숫자 배지 · '1:1'). */
    val type11: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.labelSmall
    /** 11 600('나' 칩). */
    val type11Semi: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.em)
    /** 10/12 500 — 탭 이름(안드로이드만). */
    val type10: TextStyle @Composable @ReadOnlyComposable get() =
        MaterialTheme.typography.labelSmall.copy(fontSize = 10.sp, lineHeight = 12.sp, fontWeight = FontWeight.Medium, letterSpacing = 0.em)
    /** 10/12 600 — 고른 탭 이름. */
    val type10Selected: TextStyle @Composable @ReadOnlyComposable get() =
        MaterialTheme.typography.labelSmall.copy(fontSize = 10.sp, lineHeight = 12.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.em)
    /** 54 500 — 지금 타이머. */
    val timer54: TextStyle @Composable @ReadOnlyComposable get() = MaterialTheme.typography.displayLarge
}
