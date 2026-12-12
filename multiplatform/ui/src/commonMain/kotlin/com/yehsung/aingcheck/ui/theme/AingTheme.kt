// 원본: Sources/CheckMobileKit/Theme/MobileTheme.swift @ 862be0f (테마 입구 — 색·글꼴·치수를 한 곳에서 내준다)
//
// 아잉체크 테마 = Material 3 뼈대 + 아잉체크 색·글꼴(사용자 결정 2026-10-21, G §8-12).
//  - 탭 막대·시트·대화상자·스위치·단추는 M3 부품을 그대로 쓰고, 색은 AingColorScheme(iOS 파랑 주요색 · iOS 바탕, G §8-15) 이 칠한다.
//  - **동적 색(Material You)은 쓰지 않는다** — dynamic*ColorScheme 를 부르는 자리가 ui main 에 0 이어야 한다(구조 시험).
//  - 캐릭터 무대·루비·잔디·초상 같은 브랜드 부품은 AingTheme.colors(iOS 토큰 그대로)로 그린다.
//  - 글꼴은 번들 Pretendard 하나.
package com.yehsung.aingcheck.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.shape.RoundedCornerShape

val LocalAingColors = staticCompositionLocalOf { AingColors.Dark }

/** 모양: M3 다섯 단 = 새 디자인 반지름 14 · 18 · 22 · 24 · 24(TOKENS §4-2 — 시트 · 대화상자 위 24 는 C20 과 맞춤). */
val AingShapes = Shapes(
    extraSmall = RoundedCornerShape(AingDimens.radiusSmall),
    small = RoundedCornerShape(AingDimens.radiusBand),
    medium = RoundedCornerShape(AingDimens.radiusTile),
    large = RoundedCornerShape(AingDimens.radiusCard),
    extraLarge = RoundedCornerShape(AingDimens.radiusCard),
)

object AingTheme {
    val colors: AingColors
        @Composable @ReadOnlyComposable
        get() = LocalAingColors.current

    val dimens: AingDimens get() = AingDimens
}

/** 화면 모드로 고르는 입구(앱 셸이 쓴다). System 이면 OS 다크 설정을 따른다. */
@Composable
fun AingTheme(mode: AingAppearanceMode, content: @Composable () -> Unit) {
    AingTheme(dark = mode.isDark(isSystemInDarkTheme()), content = content)
}

/**
 * 이 자리만 어두운 색으로(글꼴 · 모양은 바깥 테마 그대로 물려받는다). 판 그림이 어두워 늘 어둡게 두는 화면(마작 판 — 아이폰
 * `.environment(\.colorScheme, .dark)`)이 밝은 모드에서 카드 · 단추만 하얗게 섞이지 않게 쓴다.
 */
@Composable
fun AingDarkColors(content: @Composable () -> Unit) {
    val colors = AingColors.of(true)
    MaterialTheme(colorScheme = AingColorScheme.of(true), typography = MaterialTheme.typography, shapes = MaterialTheme.shapes) {
        CompositionLocalProvider(LocalAingColors provides colors, LocalContentColor provides colors.label, content = content)
    }
}

/** 다크 여부로 직접 고르는 입구(스냅숏·미리보기). [typography] 는 시험이 글꼴을 갈아 끼울 때만 준다. */
@Composable
fun AingTheme(dark: Boolean, typography: Typography? = null, content: @Composable () -> Unit) {
    val colors = AingColors.of(dark)
    MaterialTheme(
        colorScheme = AingColorScheme.of(dark),
        typography = typography ?: aingTypography(),
        shapes = AingShapes,
    ) {
        CompositionLocalProvider(
            LocalAingColors provides colors,
            LocalContentColor provides colors.label,
            content = content,
        )
    }
}
