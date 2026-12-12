// 원본: Sources/CheckMobileKit/Theme/MobileThemePalette.swift @ 판 14 새 디자인(밤 유리 · 라벤더 — 이 커밋에서 두 파일을 함께 바꿨다)
// 원본: Sources/check/CheckGachaWindow.swift @ 862be0f (GachaWindowPalette — 브랜드 보라 판·글자)
// 원본: Sources/CheckCore/CheckTheme.swift @ 862be0f (맥 다크 남색 바탕 #1A1C26 — 세 기기 공용, 바꾸지 않음)
//
// 색 토큰의 **숫자**. 화면은 이 값을 직접 쓰지 않고 AingTheme.colors(뜻 이름) 또는 MaterialTheme.colorScheme(M3 부품)을 쓴다.
// 값은 Swift `MobileThemePalette` 와 같다 — `AingPaletteSwiftContractTest` 가 Swift 원문을 읽어 토큰마다 대조한다(한쪽만 바뀌면 빨강).
// 12-08 새 디자인(대표 #d_YPZvkdjdFjHE "A 밤 유리로, 강조색은 라벤더" · #d_4ipI2nzxoLHP "이번 판에 새 디자인 전체를 넣기")이
// 10-22 '주요색 = iOS 파랑'(G §8-15)을 뒤집었다: 강조 = 라벤더 #C9B8FF 한 색, 그 위 글자 = 잉크 #17122B, 민트는 '근무 중'에만.
// 값의 정본 `.claude/mobile-design-1207/spec/TOKENS.md` §1 · §7, 기준표에 없던 밝은 값 메움은 `.claude/mobile-design-1207/android/stage0-tokens.md`.
// 브랜드 보라(brand*)는 그림 · 뽑기 자리 전용이다 — 값이 라벤더와 가까워도 M3 뼈대 · 뜻 색 토큰에는 쓰지 않는다.
package com.yehsung.aingcheck.ui.theme

import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt

/** 한 색(채널 0…1) + 불투명도. Swift `MobileThemePalette.RGB` 와 같은 뜻 — 불투명도가 1 이 아니면 아래 면에 겹쳐 그린다(CSS rgba). */
@Immutable
data class AingRgb(val r: Double, val g: Double, val b: Double, val alpha: Double = 1.0) {
    /** 불투명한 [backdrop] 위에 겹친 결과(불투명). */
    fun compositedOver(backdrop: AingRgb): AingRgb {
        val a = alpha
        return AingRgb(r * a + backdrop.r * (1 - a), g * a + backdrop.g * (1 - a), b * a + backdrop.b * (1 - a))
    }

    /** 같은 색, 다른 불투명도. */
    fun opacity(value: Double): AingRgb = copy(alpha = value)

    /** WCAG 상대 휘도(불투명 기준 — 반투명이면 먼저 [compositedOver]). */
    val relativeLuminance: Double
        get() {
            fun channel(c: Double) = if (c <= 0.03928) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4)
            return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
        }

    /** WCAG 대비(1…21). 반투명 색은 상대 면 위에 겹친 뒤 잰다. */
    fun contrast(against: AingRgb): Double {
        val fg = if (alpha < 1) compositedOver(against) else this
        val a = fg.relativeLuminance
        val b = against.relativeLuminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /** 0xRRGGBB(반올림) — 대조용. */
    val hex: Int
        get() {
            fun byte(v: Double) = (v * 255).roundToInt().coerceIn(0, 255)
            return (byte(r) shl 16) or (byte(g) shl 8) or byte(b)
        }

    /** Compose 색(sRGB). */
    fun toColor(): Color = Color(r.toFloat(), g.toFloat(), b.toFloat(), alpha.toFloat())

    /** 두 색이 채널마다 [tolerance] 안에서 같은가(시험·대조용). */
    fun approximatelyEquals(other: AingRgb, tolerance: Double = 1e-9): Boolean =
        abs(r - other.r) <= tolerance && abs(g - other.g) <= tolerance && abs(b - other.b) <= tolerance &&
            abs(alpha - other.alpha) <= tolerance

    companion object {
        fun hex(hex: Int, alpha: Double = 1.0) =
            AingRgb(((hex shr 16) and 0xFF) / 255.0, ((hex shr 8) and 0xFF) / 255.0, (hex and 0xFF) / 255.0, alpha)

        /** 0…255 정수 채널(시안 rgba(60,60,67,.74) 를 그대로 옮기는 모양). */
        fun rgb255(r: Int, g: Int, b: Int, alpha: Double = 1.0) = AingRgb(r / 255.0, g / 255.0, b / 255.0, alpha)
    }
}

/** 한 토큰의 라이트·다크 값. */
@Immutable
data class AingPair(val light: AingRgb, val dark: AingRgb) {
    fun pick(dark: Boolean): AingRgb = if (dark) this.dark else light

    companion object {
        /** 라이트·다크 구분 없는 값(메달·재질). */
        fun both(value: AingRgb) = AingPair(value, value)
    }
}

/**
 * 토큰 표. **한 줄 = 토큰 하나(라이트/다크 쌍)** — 이름과 순서는 Swift `MobileThemePalette` 와 같다.
 * `brand*`(brandNavy·brandLavender 말고)는 이식에서 더한 자리다: 브랜드 자리를 칠할 보라(맥 뽑기 창 판·글자 색). M3 primary 가 아니다(§8-15).
 */
object AingPalette {
    // MARK: 바탕 · 면 · 유리 · 선
    val background = AingPair(AingRgb.hex(0xEEEAF7), AingRgb.hex(0x1A1C26))
    /** 카드 · 목록 묶음 · 보조 단추 · 시트 바탕 · 유리 대체(불투명 — M3 겹치기 계산의 바탕). */
    val surface = AingPair(AingRgb.hex(0xF8F6FC), AingRgb.hex(0x282A33))
    /** 얼굴 받침 · 시트 안 묶음 · 받은 말풍선(어두운). */
    val surface2 = AingPair(AingRgb.hex(0xF3F0F9), AingRgb.hex(0x31333C))
    /** 트랙 · 꼬리표 · 칩 바탕(2차 면 위에는 꼬리표 금지). */
    val fill = AingPair(AingRgb.rgb255(36, 31, 48, 0.08), AingRgb.hex(0xFFFFFF, 0.08))
    val fill2 = AingPair(AingRgb.rgb255(36, 31, 48, 0.06), AingRgb.hex(0xFFFFFF, 0.06))
    val separator = AingPair(AingRgb.rgb255(36, 31, 48, 0.08), AingRgb.hex(0xFFFFFF, 0.08))
    /** 무대 유리 판만(흐림 7 — 뒤로 캐릭터가 지나가는 곳). */
    val glass = AingPair(AingRgb.rgb255(248, 246, 252, 0.7), AingRgb.rgb255(40, 42, 52, 0.74))
    /** 테 1pt(면 · 유리 · 단추 · 칩). 옛 이름 glassLine. */
    val stroke = AingPair(AingRgb.rgb255(36, 31, 48, 0.07), AingRgb.hex(0xFFFFFF, 0.1))
    /** 안쪽 위 1pt 하이라이트. */
    val highlight = AingPair(AingRgb.hex(0xFFFFFF, 0.9), AingRgb.hex(0xFFFFFF, 0.18))
    /** 게임 그림 위 딱지(흐림 없음 · 두 모드 같은 값). */
    val glassChip = AingPair.both(AingRgb.rgb255(30, 32, 42, 0.72))
    /** 게임 그림 위 딱지의 강조 글 · 점('● 내 차례' · '신청 N' · '초대 N'). 바탕 [glassChip] 이 두 모드 같은 밤 톤이라 두 모드 같은 라벤더(어두운 [accent] 값) —
     *  밝은 accent(#6346C4)는 이 바탕 위에서 읽히지 않았다(아이폰 96f4042d · 인계 ios-to-android-1211 §1). */
    val accentOnGlass = AingPair.both(AingRgb.hex(0xC9B8FF))
    val bubbleIn = AingPair(AingRgb.hex(0xF8F6FC), AingRgb.hex(0x31333C))
    /** 〔3단계 · 인계 stage3-4-1211 §4〕 떠 있는 메뉴 · 길게 눌러 떠오른 줄의 면(어두운 = 2차 면 · 밝은 = 면). */
    val menuSurface = AingPair(AingRgb.hex(0xF8F6FC), AingRgb.hex(0x31333C))
    /** 메뉴 그림자(0 12 34 — 어두운 검 50% · 밝은 잉크 18%)와 둘레 테(어두운 흰 10% · 밝은 잉크 8%). */
    val menuShadow = AingPair(AingRgb.rgb255(36, 31, 48, 0.18), AingRgb.hex(0x000000, 0.5))
    val menuRing = AingPair(AingRgb.rgb255(36, 31, 48, 0.08), AingRgb.hex(0xFFFFFF, 0.10))
    /** 길게 누르기 덮개(+ 흐림 4). */
    val scrim = AingPair(AingRgb.rgb255(36, 31, 48, 0.30), AingRgb.rgb255(10, 11, 16, 0.52))
    /** 순위 리그 줄 남의 그룹 막대(어두운 = label3 · 밝은 = 잉크 34%). */
    val barOther = AingPair(AingRgb.rgb255(36, 31, 48, 0.34), AingRgb.hex(0xFFFFFF, 0.46))

    // MARK: 글자 — '흰'은 #FFFFFF 에 알파(남색 면 · 꼬리표 위 4.5:1)
    val label = AingPair(AingRgb.hex(0x241F30), AingRgb.hex(0xF4F4F7))
    val label2 = AingPair(AingRgb.rgb255(36, 31, 48, 0.68), AingRgb.hex(0xFFFFFF, 0.58))
    /** 3단 기호(꺾쇠 · 빈 원) 전용 — 글자 금지. */
    val label3 = AingPair(AingRgb.rgb255(36, 31, 48, 0.4), AingRgb.hex(0xFFFFFF, 0.46))
    /** 3단 글자(개수 · 순위 번호 · 자리표시). */
    val label3Text = AingPair(AingRgb.rgb255(36, 31, 48, 0.65), AingRgb.hex(0xFFFFFF, 0.54))

    // MARK: 브랜드 보라(이식에서 더함 — 맥 GachaWindowPalette 의 판·글자 색) — 브랜드 자리 전용(G §8-15)
    // 뽑기·아잉이·이모티콘·앱 아이콘 같은 브랜드 자리에서만 쓴다. M3 뼈대(단추·스위치·탭·대화상자)와 선택 표시는 아래 accent 가족(iOS 파랑).
    /** 보라 글자·채움(라이트 진한 라벤더 · 다크 옅은 라벤더). */
    val brandInk = AingPair(AingRgb.hex(0x6A4FC8), AingRgb.hex(0xCDBDFF))
    /** 보라 판 위 제목 글자(라이트 짙은 가지색 · 다크 거의 흰 라벤더). */
    val brandTitle = AingPair(AingRgb.hex(0x2D2150), AingRgb.hex(0xF4EFFF))
    /** 보라 판(라이트 흰 판 97% · 다크 보라 판). */
    val brandCard = AingPair(AingRgb.hex(0xFFFFFF, 0.97), AingRgb.hex(0x2B2148))
    /** brandInk 채움 위 글자(브랜드 자리의 보라 채움 단추): 라이트 흰색 · 다크는 옅은 보라 위라 짙은 가지색(맥 라이트 제목색). */
    val brandOnInk = AingPair(AingRgb.hex(0xFFFFFF), brandTitle.light)

    // MARK: 뜻 색 — 이 뜻으로만 쓴다(라벤더 = 선택 · 진행 · 링크 · 주요 동작 · 민트 = 근무 중만 · 앰버 = 끊김 · 빨강 = 위험)
    // M3 primary · secondary 가족도 라벤더(AingColorScheme). 채움(주 단추 · 보낸 말풍선 · 체크 원) 위 글자는 onAccentFill(잉크) — 흰 글자 금지(1.78:1).
    /** 선택 · 진행 · 링크 · 주요 동작의 글자와 기호(= M3 primary). */
    val accent = AingPair(AingRgb.hex(0x6346C4), AingRgb.hex(0xC9B8FF))
    /** 주 단추 · 보낸 말풍선 · 체크 원 바탕 — 두 모드 같은 라벤더. */
    val accentFill = AingPair.both(AingRgb.hex(0xC9B8FF))
    /** 그룹 표지 · '나' 칩 · 틴트 단추 · 내 반응(면 위에 겹친 값 = M3 primaryContainer · secondaryContainer). */
    val accentTint = AingPair(AingRgb.hex(0x6346C4, 0.1), AingRgb.hex(0xC9B8FF, 0.14))
    /** 틴트 테 · 입력 중 테. */
    val accentLine = AingPair(AingRgb.hex(0x6346C4, 0.3), AingRgb.hex(0xC9B8FF, 0.22))
    /** accentFill 위 글자(잉크). */
    val onAccentFill = AingPair(AingRgb.hex(0x33257A), AingRgb.hex(0x17122B))
    /** 선택 탭 글자 · 기호 — 이름만 남긴 accent 별칭. */
    val tabSelected = AingPair(AingRgb.hex(0x6346C4), AingRgb.hex(0xC9B8FF))
    /** 내 줄 바탕. */
    val mineHighlight = AingPair(AingRgb.hex(0x6346C4, 0.06), AingRgb.hex(0xC9B8FF, 0.07))

    // MARK: 〔판 14 · 대표 고칠 점 ③〕 대화방 강조색 — 어두운 모드만 판 13 파랑(대표 원문 "채팅창 같은곳은 화이트모드면 몰라도 블랙 모드일땐 지금 배포버전
    // 앱 처럼 파란게 디자인적으로 더 나아보이네"). 밝은 값 = 위 라벤더 accent 가족 그대로. 어두운 값 = 판 13(eb6cd7fb — 그때 Swift
    // MobileThemePalette @ 1b8260d 와 대조된 값) accent 가족 숫자 그대로. 대화방(1:1 · 그룹) 안에서만 AingChatColors 가 accent 가족 자리에 넣는다.
    val chatAccent = AingPair(accent.light, AingRgb(0.33, 0.67, 1.0))
    val chatAccentFill = AingPair(accentFill.light, AingRgb.hex(0x2A74DE))
    val chatAccentTint = AingPair(accentTint.light, AingRgb(0.33, 0.67, 1.0, 0.11))
    val chatAccentLine = AingPair(accentLine.light, AingRgb(0.33, 0.67, 1.0, 0.38))
    val onChatAccentFill = AingPair(onAccentFill.light, AingRgb.hex(0xFFFFFF))

    val working = AingPair(AingRgb.hex(0x107449), AingRgb.hex(0x7BE0B5))
    val workingDot = AingPair(AingRgb.hex(0x2FC47E), AingRgb.hex(0x7BE0B5))
    val workingTint = AingPair(AingRgb.hex(0x2FC47E, 0.14), AingRgb.hex(0x7BE0B5, 0.14))
    /** 쉬는 중 · 근무 안 함 글자 = 글 2 값(색 없음). */
    val offWork = AingPair(AingRgb.rgb255(36, 31, 48, 0.68), AingRgb.hex(0xFFFFFF, 0.58))
    /** = 글 3 기호 값(점은 부품이 그리지 않는다). */
    val offWorkDot = AingPair(AingRgb.rgb255(36, 31, 48, 0.4), AingRgb.hex(0xFFFFFF, 0.46))
    val pending = AingPair(AingRgb.hex(0x935700), AingRgb(1.0, 0.72, 0.33))
    val pendingDot = AingPair(AingRgb.hex(0xFFA826), AingRgb(1.0, 0.72, 0.33))
    val pendingTint = AingPair(AingRgb.hex(0xFFA826, 0.16), AingRgb(1.0, 0.72, 0.33, 0.16))
    /** 위험 · 기권 · 삭제 · 나가기 확인 · 오류 한 줄에만. */
    val danger = AingPair(AingRgb.hex(0xBC2D33), AingRgb(1.0, 0.45, 0.46))
    val dangerTint = AingPair(AingRgb.hex(0xBC2D33, 0.1), AingRgb(1.0, 0.45, 0.46, 0.1))
    /** 빨강 채움 · 사진 위 흰 글자 · 기호(두 모드 흰색). */
    val onDanger = AingPair.both(AingRgb.hex(0xFFFFFF))
    /** AI 토큰 잔디 · 막대 = 강조. */
    val aiToken = AingPair(AingRgb.hex(0x6346C4), AingRgb.hex(0xC9B8FF))
    /** 숫자 배지 칠(= 강조). */
    val badge = AingPair(AingRgb.hex(0x6346C4), AingRgb.hex(0xC9B8FF))
    /** 배지 위 숫자(밝은 흰 · 어두운 잉크). */
    val onBadge = AingPair(AingRgb.hex(0xFFFFFF), AingRgb.hex(0x17122B))
    /** 줄 · 카드 · 탭 알약 눌림(위에 더함). 단추 · 알약은 불투명도 75%. */
    val pressedOverlay = AingPair(AingRgb.hex(0x000000, 0.04), AingRgb.hex(0xFFFFFF, 0.06))
    /** 막대 · 세그먼트 칠(글 아님). */
    val barFill = AingPair(AingRgb.hex(0x8C74E4), AingRgb.hex(0xC9B8FF))
    /** 밝은 판만 그림자 색(lift 두 겹) · 어두운 판 알파 0. */
    val liftShadow = AingPair(AingRgb.rgb255(36, 31, 48, 0.05), AingRgb.hex(0x000000, 0.0))
    /** 고른 탭 알약 · 세그먼트 고른 칸. */
    val tabPill = AingPair(AingRgb.hex(0xE4DCF6), AingRgb.hex(0xFFFFFF, 0.12))
    /** 안 고른 탭 글자 · 기호. */
    val tabInkOff = AingPair(AingRgb.rgb255(36, 31, 48, 0.62), AingRgb.hex(0xFFFFFF, 0.66))

    // MARK: 순위 메달
    val gold = AingPair(AingRgb.hex(0xF5B700), AingRgb.hex(0xFFD24A))
    val silver = AingPair(AingRgb.hex(0xAAB3C0), AingRgb.hex(0xD6DCE6))
    val bronze = AingPair(AingRgb.hex(0xD38445), AingRgb.hex(0xE0955A))
    val goldInk = AingPair.both(AingRgb.hex(0x4A3500))
    val silverInk = AingPair.both(AingRgb.hex(0x2B313A))
    val bronzeInk = AingPair.both(AingRgb.hex(0x3F1E05))
    val crownInk = AingPair.both(AingRgb.hex(0x5A4100))

    // MARK: 그라디언트 — 두 곳(+ 나무판 재질)만
    /** '우리 팀' 게이지 전용. */
    val gaugeStops = listOf(AingRgb.hex(0x59E0A1), AingRgb.hex(0x54ABFF))
    /** 로그인 버튼 전용. */
    val startStops = listOf(AingRgb.hex(0x52D994), AingRgb.hex(0x2EAD9E))
    /** 오목 나무판. */
    val woodStops = listOf(AingRgb.hex(0xE0BA7D), AingRgb.hex(0xC99E61))
    val brandNavy = AingRgb.hex(0x1A1A2E)
    /** 아잉이 몸 색(라벤더). */
    val brandLavender = AingRgb.hex(0x9979E6)

    // MARK: 희귀 강조 — 뽑기 전용 내장 둘(황금 · 무지개). 칠 판정은 마감 한 곳(케이크는 희귀가 아니다 — 칠 없음).
    /** 금빛 **글자·기호**(메달 [gold] 는 원 바탕 전용 — 글자로 쓰면 라이트 1.8:1). 라이트는 같은 색상에 밝기만 내려 4.5:1, 다크는 메달 금과 같다. */
    val goldText = AingPair(AingRgb(0.53, 0.40, 0.00), AingRgb.hex(0xFFD24A))
    /** 무지개 일곱 빛(빨 → 보). 다크 = 맥 `GachaPalette.rainbowColors` 숫자 그대로(정본), 라이트 = 색상·채도비 그대로 밝기만 4.5:1 선까지 내린 값(12-08 라벤더 안개 바탕에 맞춰 한 걸음 더). */
    val rainbowStops = listOf(
        AingPair(AingRgb(0.61, 0.34, 0.39), AingRgb(1.00, 0.56, 0.64)),
        AingPair(AingRgb(0.54, 0.38, 0.24), AingRgb(1.00, 0.72, 0.44)),
        AingPair(AingRgb(0.46, 0.42, 0.20), AingRgb(1.00, 0.90, 0.43)),
        AingPair(AingRgb(0.28, 0.46, 0.30), AingRgb(0.56, 0.90, 0.61)),
        AingPair(AingRgb(0.28, 0.43, 0.57), AingRgb(0.49, 0.76, 1.00)),
        AingPair(AingRgb(0.41, 0.39, 0.64), AingRgb(0.65, 0.61, 1.00)),
        AingPair(AingRgb(0.53, 0.35, 0.58), AingRgb(0.91, 0.61, 1.00)),
    )
    /** 희귀 받침(결과 줄 바탕)의 세기 — 금 14% 와 같다. */
    const val RARE_TINT_OPACITY = 0.14

    // MARK: 이니셜 원(맥 해시 팔레트 6색의 틴트형 — 순서는 파랑·청록·주황·분홍·보라·초록)
    val avatarInks = listOf(
        AingPair(AingRgb.hex(0x365AC0), AingRgb.hex(0xA0BAFF)),
        AingPair(AingRgb.hex(0x176C67), AingRgb.hex(0x5DD3CB)),
        AingPair(AingRgb.hex(0x8E510C), AingRgb.hex(0xF5B36A)),
        AingPair(AingRgb.hex(0xA73658), AingRgb.hex(0xF6A0B5)),
        AingPair(AingRgb.hex(0x6F46C1), AingRgb.hex(0xC5ABF4)),
        AingPair(AingRgb.hex(0x206D41), AingRgb.hex(0x7ED9A2)),
    )
    const val AVATAR_TINT_OPACITY_LIGHT = 0.15
    const val AVATAR_TINT_OPACITY_DARK = 0.16

    /** 이름 → 팔레트 칸(맥 `CheckTheme.avatarColor(for:)` 와 같은 해시: 유니코드 스칼라 합 mod 6). */
    fun avatarIndex(seed: String): Int {
        var sum = 0L // Swift Int(64비트) `&+` 와 같은 폭
        var i = 0
        while (i < seed.length) {
            val cp = seed.codePointAtCompat(i)
            sum += cp
            i += if (cp >= 0x10000) 2 else 1
        }
        return (abs(sum) % avatarInks.size).toInt()
    }

    // MARK: 위젯
    val widgetBackground = AingPair(AingRgb.hex(0xFFFFFF), AingRgb.hex(0x232633))

    // MARK: 대비 검사 대상(BaseThemeTests 와 같은 묶음)
    val textTokens: List<Pair<String, AingPair>> = listOf(
        "label" to label, "label2" to label2, "label3Text" to label3Text,
        "accent" to accent, "working" to working, "offWork" to offWork, "pending" to pending,
        "danger" to danger, "aiToken" to aiToken,
    )

    val tintedTextPairs: List<Triple<String, AingPair, AingPair>> = listOf(
        Triple("accent/accentTint", accent, accentTint),
        Triple("working/workingTint", working, workingTint),
        Triple("pending/pendingTint", pending, pendingTint),
        Triple("danger/dangerTint", danger, dangerTint),
    )
}

/** 공용 코드에서 쓰는 코드 포인트(대리 쌍 합치기). */
internal fun String.codePointAtCompat(index: Int): Int {
    val high = this[index]
    if (high.isHighSurrogate() && index + 1 < length) {
        val low = this[index + 1]
        if (low.isLowSurrogate()) return ((high.code - 0xD800) shl 10) + (low.code - 0xDC00) + 0x10000
    }
    return high.code
}
