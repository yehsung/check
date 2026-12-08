// 원본: Sources/CheckMobileKit/Theme/MobileThemePalette.swift @ 862be0f (대비 규칙 — iOS BaseThemeTests 와 같은 묶음)
// 원본: Sources/CheckMobileKit/Theme/MobileAppearance.swift @ 862be0f (화면 모드 저장값)
//
// 테마 규칙(플랫폼 무관 — 데스크톱·Android 호스트 둘 다에서 돈다).
//  - 글자·부품 대비(WCAG) · M3 역할 48개 전부 손으로 채움(반사 열거, 기준값 누수 0) · 고정 역할은 두 모드 같은 값
//  - 주요색은 라벤더(12-08 새 디자인 '밤 유리 · 라벤더' — TOKENS §1 · §6-5 · §7. 10-22 G §8-15 '주요색 = iOS 파랑'을 뒤집었다): accent 가족 = 새 값 ·
//    M3 primary · secondary 가 그 가족에서 나온다(어두운 판은 글자 · 칠 · 탭 선택이 한 라벤더, 밝은 판은 글자 #6346C4 · 주 단추 칠 #C9B8FF 가 갈린다) ·
//    48역할 값 표 · AI 토큰 = 강조 · 민트(근무 중) · 빨강(위험)은 라벤더와 나란히 구분된다(CIEDE2000)
package com.yehsung.aingcheck.ui.theme

import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

class AingThemeRulesTest {
    private fun Color.rgb() = AingRgb(red.toDouble(), green.toDouble(), blue.toDouble(), alpha.toDouble())

    /** iOS BaseThemeTests 와 같은 규칙: 글자 토큰은 라이트·다크 모두 카드와 바탕 위 4.5:1. */
    @Test
    fun textTokensReachFourPointFiveOnCardAndBackground() {
        val failures = mutableListOf<String>()
        for (dark in listOf(false, true)) for ((name, pair) in AingPalette.textTokens) {
            for ((surfaceName, surface) in listOf("surface" to AingPalette.surface, "background" to AingPalette.background)) {
                val c = pair.pick(dark).contrast(surface.pick(dark))
                if (c < 4.5) failures += "${if (dark) "다크" else "라이트"} $name on $surfaceName = ${r2(c)}"
            }
        }
        for (dark in listOf(false, true)) for ((name, text, tint) in AingPalette.tintedTextPairs) {
            val surface = AingPalette.surface.pick(dark)
            val c = text.pick(dark).contrast(tint.pick(dark).compositedOver(surface))
            if (c < 4.5) failures += "${if (dark) "다크" else "라이트"} $name = ${r2(c)}"
        }
        assertTrue(failures.isEmpty(), failures.joinToString("\n"))
    }

    /**
     * M3 뼈대 글자·부품 대비(G §8-15 — 라이트·다크 각각): 글자로 쓰는 주요색·채움 위 글자·받침 위 글자 4.5:1, 스위치 트랙·테두리는 면 위 3:1(WCAG 1.4.11).
     * M3 가 primary 를 글자로 쓰는 부품(글자 단추·대화상자 단추)과 secondary 를 글자로 쓰는 탭 막대 선택 글자를 그 부품이 놓이는 면 위에서 잰다.
     * 잰 값은 AINGCHECK-CONTRAST 줄로 남긴다(보고서 근거).
     */
    @Test
    fun materialRolesKeepContrast() {
        val failures = mutableListOf<String>()
        for (dark in listOf(false, true)) {
            val s = AingColorScheme.of(dark)
            val c = AingColors.of(dark)
            val mode = if (dark) "다크" else "라이트"
            val card = AingPalette.surface.pick(dark).toColor()
            fun need(name: String, fg: Color, bg: Color, min: Double) {
                val r = fg.rgb().contrast(bg.rgb())
                println("AINGCHECK-CONTRAST $mode $name = ${r2(r)} (≥ $min)")
                if (r < min) failures += "$mode $name = ${r2(r)} < $min"
            }
            // 글자로 쓰는 주요색(글자 단추·링크·대화상자 단추): 바탕·카드·대화상자 면 위.
            need("primary on surface(M3)", s.primary, s.surface, 4.5)
            need("primary on background", s.primary, s.background, 4.5)
            need("primary on card", s.primary, card, 4.5)
            need("primary on dialog(surfaceContainerHigh)", s.primary, s.surfaceContainerHigh, 4.5)
            // 채움 위 글자: M3 채운 단추(primary) · 손으로 칠한 채움(accentFill — 보낸 말풍선·체크된 원·초상 붓 원).
            need("onPrimary on primary", s.onPrimary, s.primary, 4.5)
            need("onSecondary on secondary", s.onSecondary, s.secondary, 4.5)
            need("onAccentFill on accentFill", c.onAccentFill, c.accentFill, 4.5)
            // 숫자 배지(탭 · 대화 목록 안 읽음): 강조 칠 위 onBadge(밝은 흰 · 어두운 잉크 — 12-08 새 디자인, 옛 빨강 + 흰 숫자 자리).
            need("onBadge on badge", c.onBadge, c.badge, 4.5)
            // 받침 위 글자: 탭 선택 알약(secondaryContainer) 위 선택 글자·기호, 토널 단추.
            need("tabSelected on 선택 알약(secondaryContainer)", c.tabSelected, s.secondaryContainer, 4.5)
            need("onSecondaryContainer on secondaryContainer", s.onSecondaryContainer, s.secondaryContainer, 4.5)
            need("onPrimaryContainer on primaryContainer", s.onPrimaryContainer, s.primaryContainer, 4.5)
            // 탭 막대 선택 글자(M3 NavigationBar 는 secondary 를 막대 면 위에 쓴다).
            need("secondary(탭 선택 글자) on 탭 막대(surfaceContainer)", s.secondary, s.surfaceContainer, 4.5)
            need("onSurface on surface", s.onSurface, s.surface, 4.5)
            need("onSurfaceVariant on sheet(surfaceContainerLow)", s.onSurfaceVariant, s.surfaceContainerLow, 4.5)
            need("onError on error", s.onError, s.error, 4.5)
            // 반대 면(스낵바): 글자와 동작 글자(M3 SnackbarTokens — 동작은 inversePrimary).
            need("inverseOnSurface(스낵바 글자) on inverseSurface", s.inverseOnSurface, s.inverseSurface, 4.5)
            need("inversePrimary(스낵바 동작) on inverseSurface", s.inversePrimary, s.inverseSurface, 4.5)
            // 부품(글자 아님): 스위치 켠 트랙·켠 체크 칸·고른 라디오·슬라이더 채운 트랙(primary) · 테두리 · 빈 체크·라디오 테두리(onSurfaceVariant).
            // 빈 트랙(슬라이더·진행 표시 = secondaryContainer)은 재지 않는다: §8-15 받침 정의(accentTint 겹침)를 따르면 카드 위 1.15:1 · 다크 1.21:1 로
            // M3 기준 팔레트(1.23:1)·iOS 슬라이더 빈 트랙과 같은 결이다 — 값은 채운 트랙·손잡이가 알린다(xplat/int-c 마무리 결정).
            need("primary(스위치 트랙·체크·라디오·슬라이더) on card", s.primary, card, 3.0)
            need("outline on card", s.outline, card, 3.0)
            need("onSurfaceVariant(빈 체크·라디오 테두리) on card", s.onSurfaceVariant, card, 3.0)
            // 고정 역할: on…Fixed 는 …Fixed·…FixedDim 위, on…FixedVariant 는 …Fixed 위 4.5:1.
            for ((name, fixed, dim, on, onVariant) in listOf(
                FixedSet("primary", s.primaryFixed, s.primaryFixedDim, s.onPrimaryFixed, s.onPrimaryFixedVariant),
                FixedSet("secondary", s.secondaryFixed, s.secondaryFixedDim, s.onSecondaryFixed, s.onSecondaryFixedVariant),
                FixedSet("tertiary", s.tertiaryFixed, s.tertiaryFixedDim, s.onTertiaryFixed, s.onTertiaryFixedVariant),
            )) {
                need("on${name}Fixed/${name}Fixed", on, fixed, 4.5)
                need("on${name}Fixed/${name}FixedDim", on, dim, 4.5)
                need("on${name}FixedVariant/${name}Fixed", onVariant, fixed, 4.5)
            }
        }
        assertTrue(failures.isEmpty(), "대비 부족:\n" + failures.joinToString("\n"))
    }

    private data class FixedSet(val name: String, val fixed: Color, val dim: Color, val on: Color, val onVariant: Color)

    /**
     * 동적 색 없음 + 기본 보라(baseline) 새어 듦 없음: M3 역할을 **반사로 전부 열거해**(손 목록이 아니다) 기준값과 대조한다.
     * material3 1.9.0(데스크톱)·androidx 1.4.0(Android) 의 ColorScheme 은 48역할 — 판이 올라 역할이 늘면 수가 달라져 빨강이다.
     * 기준값과 같을 수 있는 자리는 설계상 같은 값인 곳뿐이다: 스크림(검정)과 라이트의 흰 자리(짙은 칠 위 흰 글자).
     */
    @Test
    fun everyMaterialRoleIsFilledByAingNotBaseline() {
        val roles = materialColorRoles()
        assertEquals(EXPECTED_ROLE_COUNT, roles.size, "ColorScheme 색 역할 수가 바뀌었다(M3 판 변경?) — AingColorScheme 에 새 역할을 채운다: ${roles.map { it.name }}")
        assertEquals(roles.size, roles.map { it.name }.toSet().size, "역할 이름이 겹친다")
        for (fixedRole in FIXED_ROLES) assertTrue(roles.any { it.name == fixedRole }, "열거에 $fixedRole 가 없다 — 열거기가 고정 역할을 못 본다")
        val whiteByDesign = setOf("onPrimary", "onSecondary", "onTertiary", "onError")
        val leaked = mutableListOf<String>()
        for ((dark, baseline) in listOf(false to lightColorScheme(), true to darkColorScheme())) {
            val ours = AingColorScheme.of(dark)
            for (role in roles) {
                val v = role.read(ours)
                if (v != role.read(baseline)) continue
                if (role.name == "scrim" && v == Color.Black) continue
                if (!dark && role.name in whiteByDesign && v == Color.White) continue
                leaked += "${if (dark) "다크" else "라이트"} ${role.name} = 기준값 $v"
            }
            assertEquals(Color.Transparent, ours.surfaceTint, "표면 틴트는 투명(iOS 처럼 평평한 면 — 올림 그림자에 색이 끼지 않게)")
        }
        assertTrue(leaked.isEmpty(), "M3 기준 색이 새어 들었다:\n" + leaked.joinToString("\n"))
        // 라벤더가 실제로 뼈대를 칠한다(기대값은 Swift MobileThemePalette.accent 의 숫자).
        assertEquals(AingRgb.hex(0x6346C4).toColor(), AingColorScheme.Light.primary)
        assertEquals(AingRgb.hex(0xC9B8FF).toColor(), AingColorScheme.Dark.primary)
        assertEquals(AingPalette.background.dark.toColor(), AingColorScheme.Dark.background)
        assertEquals(AingPalette.danger.light.toColor(), AingColorScheme.Light.error)
    }

    /**
     * M3 역할 48개 × 두 모드의 값 표(TOKENS §6-5 · §7). 기대값은 손으로 적은 ARGB 다 — Swift MobileThemePalette 숫자를 §6-5 매핑대로 겹쳐
     * 구현과 따로 계산해 적었다(반투명 토큰은 면 위에 겹친 값). 기준표가 적어 둔 두 값(다크 받침 #3F3E50 · 다크 outlineVariant #393B43)과 맞는다:
     * 라벤더 = 6346C4 · C9B8FF · E9E4F6 · 3F3E50 · 잉크 17122B · 남색 1A1A2E · 민트 107449 · 7BE0B5 · DCEFEA · 344345 ·
     * 빨강 BC2D33 · FF7375 · F2E2E8 · 3E313A · 나머지는 라벤더 안개(EEEAF7 · F8F6FC · F3F0F9)와 남색 면(1A1C26 · 282A33 · 31333C).
     * 표의 이름 집합은 반사 열거와 같아야 한다(역할이 늘면 표도 빨강).
     */
    @Test
    fun everyMaterialRoleMatchesTheTable() {
        val roles = materialColorRoles()
        assertEquals(ROLE_TABLE.keys.sorted(), roles.map { it.name }.sorted(), "역할 표와 반사 열거의 이름 집합이 다르다")
        val wrong = mutableListOf<String>()
        for (role in roles) {
            val (light, dark) = ROLE_TABLE.getValue(role.name)
            for ((mode, scheme, want) in listOf(Triple("라이트", AingColorScheme.Light, light), Triple("다크", AingColorScheme.Dark, dark))) {
                val got = role.read(scheme).toArgb()
                if (got != want) wrong += "$mode ${role.name}: 표 #${argbHex(want)} · 실제 #${argbHex(got)}"
            }
        }
        assertTrue(wrong.isEmpty(), "M3 역할 값이 표와 다르다:\n" + wrong.joinToString("\n"))
    }

    /** M3 정의: 고정 역할은 밝음·어두움에서 같은 값이다(두 모드 사이를 오가도 고정 받침이 그대로). */
    @Test
    fun fixedRolesAreTheSameInBothModes() {
        val roles = materialColorRoles().filter { it.name in FIXED_ROLES }
        assertEquals(FIXED_ROLES.size, roles.size)
        val differ = roles.filter { it.read(AingColorScheme.Light) != it.read(AingColorScheme.Dark) }.map { it.name }
        assertTrue(differ.isEmpty(), "라이트·다크가 다른 고정 역할: $differ")
        // 고정 primary 가족은 라벤더 가족이다(TOKENS §6-5): 고정 받침 = 다크 primary(라벤더) · 그 위 글자 = 잉크 · 변형 글자 = 라이트 primary.
        assertEquals(AingRgb.hex(0xC9B8FF).toColor(), AingColorScheme.Light.primaryFixedDim)
        assertEquals(AingRgb.hex(0x17122B).toColor(), AingColorScheme.Dark.onPrimaryFixed)
        assertEquals(AingRgb.hex(0x6346C4).toColor(), AingColorScheme.Dark.onSecondaryFixedVariant)
    }

    /**
     * 주요색은 라벤더(TOKENS §1 · §7): accent 가족 여섯 토큰이 새 값이고, M3 primary · secondary 가 그 가족에서 나온다.
     * 어두운 판은 글자 · 칠 · 탭 선택이 한 값(#C9B8FF)이고 그 위 글자는 잉크(#17122B — 흰 글자는 1.78:1),
     * 밝은 판은 글자 · 탭 선택 #6346C4(흰 글자 위) · 주 단추 칠은 두 모드 같은 #C9B8FF + 글 #33257A 로 갈린다.
     * 기대값은 Swift MobileThemePalette 의 숫자를 손으로 옮긴 것이다(구현 식을 다시 쓰지 않는다).
     */
    @Test
    fun primaryFamilyIsLavender() {
        val white = AingRgb.hex(0xFFFFFF).toColor()
        val lavender = AingRgb.hex(0xC9B8FF).toColor()
        val l = AingColors.Light
        val ls = AingColorScheme.Light
        val deep = AingRgb.hex(0x6346C4).toColor()
        assertEquals(deep, l.accent, "라이트 accent")
        assertEquals(deep, l.tabSelected, "라이트 tabSelected")
        assertEquals(deep, ls.primary, "라이트 primary")
        assertEquals(deep, ls.secondary, "라이트 secondary(탭 선택 글자)")
        assertEquals(lavender, l.accentFill, "라이트 accentFill = 어두운 판 주 단추와 같은 라벤더")
        assertNotEquals(ls.primary, l.accentFill, "라이트: 주 단추 칠(#C9B8FF)은 글자 대비가 모자라 primary 가 아니다")
        assertEquals(AingRgb.hex(0x33257A).toColor(), l.onAccentFill, "라이트 onAccentFill")
        assertEquals(white, ls.onPrimary, "라이트 onPrimary 흰색(짙은 라벤더 위)")
        assertEquals(white, l.onBadge, "라이트 배지 숫자 흰색")

        val d = AingColors.Dark
        val ds = AingColorScheme.Dark
        val ink = AingRgb.hex(0x17122B).toColor()
        for ((name, c) in listOf("accent" to d.accent, "accentFill" to d.accentFill, "tabSelected" to d.tabSelected, "primary" to ds.primary,
            "secondary" to ds.secondary, "onSecondaryContainer" to ds.onSecondaryContainer)) assertEquals(lavender, c, "다크 $name = 라벤더")
        assertEquals(ink, d.onAccentFill, "다크 onAccentFill 잉크")
        assertEquals(ink, ds.onPrimary, "다크 onPrimary 잉크(라벤더 위 흰 글자 금지)")
        assertEquals(ink, d.onBadge, "다크 배지 숫자 잉크")

        // 틴트 · 테 불투명도(라이트 10% · 30% · 다크 14% · 22%), 색은 accent.
        assertEquals(AingRgb.hex(0x6346C4, 0.10).toColor(), l.accentTint)
        assertEquals(AingRgb.hex(0x6346C4, 0.30).toColor(), l.accentLine)
        assertEquals(AingRgb.hex(0xC9B8FF, 0.14).toColor(), d.accentTint)
        assertEquals(AingRgb.hex(0xC9B8FF, 0.22).toColor(), d.accentLine)
        // 받침(탭 선택 알약 · 토널 단추) = accentTint 를 면 위에 겹친 값: 라이트 #E9E4F6 · 다크 #3F3E50(기준표 §6-5 값 — 손으로 겹쳐 적은 값).
        assertEquals(0xFFE9E4F6.toInt(), ls.secondaryContainer.toArgb())
        assertEquals(0xFF3F3E50.toInt(), ds.secondaryContainer.toArgb())
    }

    /**
     * 새 디자인은 AI 토큰을 강조(라벤더)로 칠한다(TOKENS §1 — 따로 보라 없음). 대신 뜻 색끼리는 나란히 구분돼야 한다:
     * 근무 중 민트 · 위험 빨강이 라벤더와 CIEDE2000 ≥ [ColorDifference.SIDE_BY_SIDE_DISTINCT](진열장 "뜻 색" 줄 · 지금 탭 상태 점이 나란히 선다).
     */
    @Test
    fun aiTokenIsTheAccentAndMeaningColorsStayDistinct() {
        for (dark in listOf(false, true)) {
            val mode = if (dark) "다크" else "라이트"
            val accent = AingPalette.accent.pick(dark)
            assertEquals(accent.hex, AingPalette.aiToken.pick(dark).hex, "$mode AI 토큰 = 강조")
            assertEquals(accent.toColor(), AingColors.of(dark).aiToken)
            assertEquals(accent.toColor(), AingColorScheme.of(dark).primary)
            for ((name, other) in listOf("working" to AingPalette.working.pick(dark), "danger" to AingPalette.danger.pick(dark))) {
                val de = ColorDifference.ciede2000(other, accent)
                println("AINGCHECK-MEANING-VS-ACCENT $mode $name ΔE00=${r2(de)}")
                assertTrue(de >= ColorDifference.SIDE_BY_SIDE_DISTINCT, "$mode $name 와 강조가 나란히 구분되지 않는다(ΔE00 ${r2(de)})")
            }
        }
    }

    /** 색 차 식 검산: Sharma·Wu·Dalal(2005) 표 1 의 기준 쌍 + sRGB 빨강·흰색의 L*a*b*. 식이 틀리면 위 단언은 뜻이 없다. */
    @Test
    fun ciede2000MatchesPublishedReferencePairs() {
        val ref = listOf(
            Triple(ColorDifference.Lab(50.0, 2.6772, -79.7751), ColorDifference.Lab(50.0, 0.0, -82.7485), 2.0425),
            Triple(ColorDifference.Lab(50.0, 3.1571, -77.2803), ColorDifference.Lab(50.0, 0.0, -82.7485), 2.8615),
            Triple(ColorDifference.Lab(50.0, 0.0, 0.0), ColorDifference.Lab(50.0, -1.0, 2.0), 2.3669),
            Triple(ColorDifference.Lab(50.0, 2.49, -0.001), ColorDifference.Lab(50.0, -2.49, 0.0011), 7.2195),
            Triple(ColorDifference.Lab(50.0, 2.5, 0.0), ColorDifference.Lab(73.0, 25.0, -18.0), 27.1492),
            Triple(ColorDifference.Lab(60.2574, -34.0099, 36.2677), ColorDifference.Lab(60.4626, -34.1751, 39.4387), 1.2644),
            Triple(ColorDifference.Lab(2.0776, 0.0795, -1.1350), ColorDifference.Lab(0.9033, -0.0636, -0.5514), 0.9082),
        )
        for ((a, b, expected) in ref) {
            val got = ColorDifference.ciede2000(a, b)
            assertTrue(abs(got - expected) < 1e-4, "ΔE00($a, $b) = $got ≠ $expected")
            assertTrue(abs(ColorDifference.ciede2000(b, a) - expected) < 1e-4, "대칭")
        }
        val red = ColorDifference.lab(AingRgb.hex(0xFF0000))
        assertTrue(abs(red.l - 53.2408) < 1e-3 && abs(red.a - 80.0925) < 1e-3 && abs(red.b - 67.2032) < 1e-3, "sRGB 빨강 L*a*b* = $red")
        val white = ColorDifference.lab(AingRgb.hex(0xFFFFFF))
        assertTrue(abs(white.l - 100) < 1e-3 && abs(white.a) < 1e-3 && abs(white.b) < 1e-3, "흰색 L*a*b* = $white")
    }

    @Test
    fun appearanceModeDefaultsToDarkAndFoldsUnknownToDark() {
        assertEquals(AingAppearanceMode.Dark, AingAppearanceMode.fromStored(null))
        assertEquals(AingAppearanceMode.Dark, AingAppearanceMode.fromStored("dark"))
        assertEquals(AingAppearanceMode.Light, AingAppearanceMode.fromStored("light"))
        assertEquals(AingAppearanceMode.System, AingAppearanceMode.fromStored("system"))
        assertEquals(AingAppearanceMode.Dark, AingAppearanceMode.fromStored("sepia"))
        assertEquals(AingAppearanceMode.Dark, AingAppearanceMode.fromStored(1))
        assertEquals(listOf("dark", "light", "system"), AingAppearanceMode.entries.map { it.storedValue }, "목록 순서 = iOS allCases(기본이 맨 위)")
        assertEquals("aingcheck.appearance.mode", AingAppearanceMode.STORAGE_KEY)
        assertTrue(AingAppearanceMode.System.isDark(systemIsDark = true))
        assertTrue(!AingAppearanceMode.System.isDark(systemIsDark = false))
        assertTrue(AingAppearanceMode.Dark.isDark(systemIsDark = false))
        assertTrue(!AingAppearanceMode.Light.isDark(systemIsDark = true))
    }

    @Test
    fun avatarIndexMatchesMacHash() {
        // 맥 CheckTheme.avatarColor: 유니코드 스칼라 합 mod 6. "아잉" = 0xC544 + 0xC789 = 101,581 → 101581 % 6 = 1.
        assertEquals(1, AingPalette.avatarIndex("아잉"))
        assertEquals(('A'.code + 'B'.code) % 6, AingPalette.avatarIndex("AB"))
        // 보조 평면 문자는 스칼라 하나(UTF-16 대리 쌍 둘이 아니다): U+1F600 = 128,512 → 128512 % 6 = 4.
        assertEquals(128512 % 6, AingPalette.avatarIndex("😀"))
        assertNotEquals(AingPalette.avatarIndex("😀"), (0xD83D + 0xDE00) % 6, "대리 쌍을 따로 더하면 다른 칸이 나와야 이 단언이 뜻이 있다")
    }

    private fun r2(v: Double): String = ((v * 100).toLong() / 100.0).toString()

    private fun argbHex(v: Int): String = (v.toLong() and 0xFFFFFFFFL).toString(16).uppercase().padStart(8, '0')

    private companion object {
        const val EXPECTED_ROLE_COUNT = 48

        /** 역할 → (라이트 ARGB, 다크 ARGB). TOKENS §6-5 매핑을 Swift 숫자로 따로 계산해 손으로 적은 값(위 everyMaterialRoleMatchesTheTable). */
        val ROLE_TABLE: Map<String, Pair<Int, Int>> = mapOf(
            "background" to (0xFFEEEAF7 to 0xFF1A1C26),
            "error" to (0xFFBC2D33 to 0xFFFF7375),
            "errorContainer" to (0xFFF2E2E8 to 0xFF3E313A),
            "inverseOnSurface" to (0xFFFFFFFF to 0xFF241F30),
            "inversePrimary" to (0xFFC9B8FF to 0xFF6346C4),
            "inverseSurface" to (0xFF282A33 to 0xFFEEEAF7),
            "onBackground" to (0xFF241F30 to 0xFFF4F4F7),
            "onError" to (0xFFFFFFFF to 0xFF1A1A2E),
            "onErrorContainer" to (0xFFBC2D33 to 0xFFFF7375),
            "onPrimary" to (0xFFFFFFFF to 0xFF17122B),
            "onPrimaryContainer" to (0xFF6346C4 to 0xFFC9B8FF),
            "onPrimaryFixed" to (0xFF17122B to 0xFF17122B),
            "onPrimaryFixedVariant" to (0xFF6346C4 to 0xFF6346C4),
            "onSecondary" to (0xFFFFFFFF to 0xFF17122B),
            "onSecondaryContainer" to (0xFF6346C4 to 0xFFC9B8FF),
            "onSecondaryFixed" to (0xFF17122B to 0xFF17122B),
            "onSecondaryFixedVariant" to (0xFF6346C4 to 0xFF6346C4),
            "onSurface" to (0xFF241F30 to 0xFFF4F4F7),
            "onSurfaceVariant" to (0xFF686471 to 0xFFA5A6A9),
            "onTertiary" to (0xFFFFFFFF to 0xFF1A1A2E),
            "onTertiaryContainer" to (0xFF107449 to 0xFF7BE0B5),
            "onTertiaryFixed" to (0xFF1A1A2E to 0xFF1A1A2E),
            "onTertiaryFixedVariant" to (0xFF107449 to 0xFF107449),
            "outline" to (0xFF686471 to 0xFFA5A6A9),
            "outlineVariant" to (0xFFE7E5EC to 0xFF393B43),
            "primary" to (0xFF6346C4 to 0xFFC9B8FF),
            "primaryContainer" to (0xFFE9E4F6 to 0xFF3F3E50),
            "primaryFixed" to (0xFFE9E4F6 to 0xFFE9E4F6),
            "primaryFixedDim" to (0xFFC9B8FF to 0xFFC9B8FF),
            "scrim" to (0xFF000000 to 0xFF000000),
            "secondary" to (0xFF6346C4 to 0xFFC9B8FF),
            "secondaryContainer" to (0xFFE9E4F6 to 0xFF3F3E50),
            "secondaryFixed" to (0xFFE9E4F6 to 0xFFE9E4F6),
            "secondaryFixedDim" to (0xFFC9B8FF to 0xFFC9B8FF),
            "surface" to (0xFFEEEAF7 to 0xFF1A1C26),
            "surfaceBright" to (0xFFF3F0F9 to 0xFF31333C),
            "surfaceContainer" to (0xFFF8F6FC to 0xFF282A33),
            "surfaceContainerHigh" to (0xFFF3F0F9 to 0xFF31333C),
            "surfaceContainerHighest" to (0xFFF3F0F9 to 0xFF31333C),
            "surfaceContainerLow" to (0xFFF8F6FC to 0xFF282A33),
            "surfaceContainerLowest" to (0xFFEEEAF7 to 0xFF1A1C26),
            "surfaceDim" to (0xFFEEEAF7 to 0xFF1A1C26),
            "surfaceTint" to (0x00000000L to 0x00000000L),
            "surfaceVariant" to (0xFFF3F0F9 to 0xFF31333C),
            "tertiary" to (0xFF107449 to 0xFF7BE0B5),
            "tertiaryContainer" to (0xFFDCEFEA to 0xFF344345),
            "tertiaryFixed" to (0xFFDCEFEA to 0xFFDCEFEA),
            "tertiaryFixedDim" to (0xFF7BE0B5 to 0xFF7BE0B5),
        ).mapValues { (_, v) -> v.first.toInt() to v.second.toInt() }
        val FIXED_ROLES = listOf("primary", "secondary", "tertiary").flatMap { r ->
            val cap = r.replaceFirstChar { it.uppercaseChar() }
            listOf("${r}Fixed", "${r}FixedDim", "on${cap}Fixed", "on${cap}FixedVariant")
        }
    }
}
