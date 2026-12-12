// 원본: Sources/CheckMobileKit/Theme/MobileTheme.swift @ 862be0f
//
// 뜻 이름 색(라이트·다크 중 하나로 굳힌 Compose 색). 화면은 `AingTheme.colors.working` 처럼 쓴다 — 색 리터럴을 화면에 적지 않는다.
package com.yehsung.aingcheck.ui.theme

import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color

@Immutable
class AingColors private constructor(val isDark: Boolean, private val chatBlue: Boolean = false) {
    private fun c(pair: AingPair): Color = pair.pick(isDark).toColor()

    // 바탕·표면
    val background = c(AingPalette.background)
    val surface = c(AingPalette.surface)
    val surface2 = c(AingPalette.surface2)
    val fill = c(AingPalette.fill)
    val fill2 = c(AingPalette.fill2)
    val separator = c(AingPalette.separator)
    /** 무대 유리 판만(카드 · 단추 · 시트는 불투명 [surface]). */
    val glass = c(AingPalette.glass)
    /** 테 1pt(옛 이름 glassLine). */
    val stroke = c(AingPalette.stroke)
    /** 안쪽 위 1pt 하이라이트. */
    val highlight = c(AingPalette.highlight)
    /** 게임 그림 위 딱지. */
    val glassChip = c(AingPalette.glassChip)
    /** 게임 그림 위 딱지의 강조 글 · 점(두 모드 같은 라벤더). */
    val accentOnGlass = c(AingPalette.accentOnGlass)
    val bubbleIn = c(AingPalette.bubbleIn)
    /** 떠 있는 메뉴 · 떠오른 줄 면 · 그림자 · 둘레 테 · 길게 누르기 덮개 · 남의 막대(3단계). */
    val menuSurface = c(AingPalette.menuSurface)
    val menuShadow = c(AingPalette.menuShadow)
    val menuRing = c(AingPalette.menuRing)
    val scrim = c(AingPalette.scrim)
    val barOther = c(AingPalette.barOther)

    // 글자
    val label = c(AingPalette.label)
    val label2 = c(AingPalette.label2)
    /** 선·기호 전용(글자 금지 — 글자는 [label3Text]). */
    val label3 = c(AingPalette.label3)
    val label3Text = c(AingPalette.label3Text)

    // 뜻 색
    // 〔판 14 · 대표 고칠 점 ③〕 대화방 판([forChat] — 어두운 모드만)은 이 다섯 자리를 판 13 파랑(AingPalette.chat*)으로 채운다.
    val accent = c(if (chatBlue) AingPalette.chatAccent else AingPalette.accent)
    val accentFill = c(if (chatBlue) AingPalette.chatAccentFill else AingPalette.accentFill)
    val accentTint = c(if (chatBlue) AingPalette.chatAccentTint else AingPalette.accentTint)
    val accentLine = c(if (chatBlue) AingPalette.chatAccentLine else AingPalette.accentLine)
    val onAccentFill = c(if (chatBlue) AingPalette.onChatAccentFill else AingPalette.onAccentFill)
    /** 대화방 판(어두운 모드 파랑)인가. */
    val isChatBlue: Boolean get() = chatBlue

    /** 〔판 14 · 대표 고칠 점 ③〕 대화방 안에서 쓸 판: 어두운 모드면 강조색 가족이 판 13 파랑인 판, 밝은 모드면 그대로. */
    fun forChat(): AingColors = if (isDark) ChatDark else this
    val tabSelected = c(AingPalette.tabSelected)
    /** 내 줄 바탕. */
    val mineHighlight = c(AingPalette.mineHighlight)
    val working = c(AingPalette.working)
    val workingDot = c(AingPalette.workingDot)
    val workingTint = c(AingPalette.workingTint)
    val offWork = c(AingPalette.offWork)
    val offWorkDot = c(AingPalette.offWorkDot)
    val pending = c(AingPalette.pending)
    val pendingDot = c(AingPalette.pendingDot)
    val pendingTint = c(AingPalette.pendingTint)
    val danger = c(AingPalette.danger)
    val dangerTint = c(AingPalette.dangerTint)
    /** 빨강 채움 · 사진 위 흰 글자 · 기호. */
    val onDanger = c(AingPalette.onDanger)
    val aiToken = c(AingPalette.aiToken)
    val badge = c(AingPalette.badge)
    /** 배지 위 숫자. */
    val onBadge = c(AingPalette.onBadge)
    /** 줄 · 카드 · 탭 알약 눌림(위에 더함). */
    val pressedOverlay = c(AingPalette.pressedOverlay)
    /** 막대 · 세그먼트 칠. */
    val barFill = c(AingPalette.barFill)
    /** 밝은 판만 그림자 색(어두운 판 투명). */
    val liftShadow = c(AingPalette.liftShadow)
    /** 고른 탭 알약 · 세그먼트 고른 칸. */
    val tabPill = c(AingPalette.tabPill)
    /** 안 고른 탭 글자 · 기호. */
    val tabInkOff = c(AingPalette.tabInkOff)
    /** 안드로이드 떠 있는 탭 막대 면(C13 — 1차 흐림 없이 불투명 surface). 팔레트에 넣지 않고 기존 토큰으로 계산(TOKENS §6-3). */
    val tabBar get() = surface
    /** 탭 막대 테. */
    val tabBarStroke get() = stroke
    /** 탭 배지 링(놓인 면의 불투명 값 = 막대 면). */
    val badgeRing get() = tabBar

    // 메달
    val gold = c(AingPalette.gold)
    val silver = c(AingPalette.silver)
    val bronze = c(AingPalette.bronze)
    val goldInk = c(AingPalette.goldInk)
    val silverInk = c(AingPalette.silverInk)
    val bronzeInk = c(AingPalette.bronzeInk)
    val crownInk = c(AingPalette.crownInk)

    // 희귀 강조(뽑기 전용 내장 둘 — 황금 · 무지개). 브랜드 자리처럼 뽑기 화면에서만 쓴다.
    /** 금빛 글자·기호(메달 [gold] 는 원 바탕 전용). */
    val goldText = c(AingPalette.goldText)
    /** 무지개 일곱 빛(빨 → 보) — 이름·테두리 칠. */
    val rainbowStops: List<Color> = AingPalette.rainbowStops.map { c(it) }

    // 그라디언트 정지점(뜻으로만 — '우리 팀' 게이지 · 로그인 단추 · 나무판)
    val gaugeStops: List<Color> = AingPalette.gaugeStops.map { it.toColor() }
    val startStops: List<Color> = AingPalette.startStops.map { it.toColor() }
    val woodStops: List<Color> = AingPalette.woodStops.map { it.toColor() }

    // 위젯
    val widgetBackground = c(AingPalette.widgetBackground)

    // 브랜드 보라 — 브랜드 자리 전용(뽑기·아잉이·이모티콘·앱 아이콘). M3 뼈대·선택 표시는 위 accent 가족(라벤더 — 12-08 새 디자인).
    val brandInk = c(AingPalette.brandInk)
    val brandTitle = c(AingPalette.brandTitle)
    val brandCard = c(AingPalette.brandCard)
    val brandLavender = AingPalette.brandLavender.toColor()
    val brandNavy = AingPalette.brandNavy.toColor()

    // 데스크톱 오버레이 말풍선(인사 · 메시지 도착 · 대결 신청 — 맥 CheckGreetingBubble/CheckMessageArrivalBubble, 공용 패치 6).
    // 맥 말풍선은 어둠 모드에서도 흰 캡슐이라 **라이트 · 다크가 같은 값**이다(라이트 표면 · 글자에 불투명도 — W5-b2 BubbleStyle 이 임시로 쓴 값 그대로).
    // 폰 새 디자인(밝은 판 라벤더 안개)을 따르지 않는다 — 맥 말풍선 값 그대로 굳혀 둔다(옛 라이트 면 #FFFFFF · 글 #0B0B10).
    /** 말풍선 바탕(흰 0.92). */
    val overlayBubbleFill = OVERLAY_WHITE.toColor().copy(alpha = 0.92f)

    /** 말풍선 테두리(0.5 획, 검정 0.10). */
    val overlayBubbleStroke = OVERLAY_INK.toColor().copy(alpha = 0.10f)

    /** 말풍선 글자(검정 0.85). */
    val overlayBubbleText = OVERLAY_INK.toColor().copy(alpha = 0.85f)

    /** 도착 강조 — 누를 수 있는 말풍선(메시지 도착 · 대결 신청)의 ›(검정 0.45). */
    val overlayBubbleArrival = OVERLAY_INK.toColor().copy(alpha = 0.45f)

    // 데스크톱 할 일 보드(공용 패치 6). 틴트 = 보드 바탕(W5-b3 이 쓴 표면색 그대로 — 진하기 · 블러는 W-3 #9 외양 갈래).
    /** 보드 바탕 틴트. */
    val boardTint = c(BOARD_TINT)

    /** 보드 글자 후광(맥 todoBoardTextHalo 의 검정 — 세기 · 겹수는 쓰는 쪽이 정한다). */
    val boardTextHalo = AingRgb.hex(0x000000).toColor()

    /** 〔판 13 · 그룹 사진〕 사진 표지 1px 안쪽 선(검정 10% — 라이트·다크 같은 값, 아이폰·맥 같은 선). */
    val groupPhotoStroke = AingRgb.hex(0x000000).toColor().copy(alpha = 0.10f)

    /** 이니셜 원: (글자 색, 원 바탕 색). */
    fun avatar(seed: String): Pair<Color, Color> {
        val ink = AingPalette.avatarInks[AingPalette.avatarIndex(seed)].pick(isDark)
        val tint = ink.opacity(if (isDark) AingPalette.AVATAR_TINT_OPACITY_DARK else AingPalette.AVATAR_TINT_OPACITY_LIGHT)
        return ink.toColor() to tint.toColor()
    }

    companion object {
        private val OVERLAY_WHITE = AingRgb.hex(0xFFFFFF)
        private val OVERLAY_INK = AingRgb.hex(0x0B0B10)

        /** 데스크톱 할 일 보드 = 맥 `CheckTheme.panel`(#2B2E3D) — 폰 새 면 #282A33 을 따르지 않는다(맥 오버레이와 같은 값). */
        private val BOARD_TINT = AingPair(AingRgb.hex(0xFFFFFF), AingRgb.hex(0x2B2E3D))

        val Light = AingColors(isDark = false)
        val Dark = AingColors(isDark = true)
        private val ChatDark = AingColors(isDark = true, chatBlue = true)

        fun of(dark: Boolean): AingColors = if (dark) Dark else Light
    }
}
