// 원본: Sources/CheckMobileKit/Components/CharacterPortrait.swift @ 862be0f
// 원본: Sources/CheckMobileKit/Components/CharacterTabIcon.swift @ 862be0f
//
// 캐릭터 초상 — **크게 보이는 무대에만** 쓴다(지금 탭 내 카드 · 탭 막대 나 · 나 탭 · 프로필 위 · 게임 판·탁자 위 선수(나·남) · 결과 큰 초상).
// 목록·순위·대화·로비의 작은 얼굴은 나도 PersonAvatar(사진 먼저) — 대표 12-06 #d_ZyQZSTg31DEm.
// 표정 = 근무 상태: 근무 중 웃음 + 초록 링·발광 · 끊김 웃음 + 앰버 링 · 근무 안 함 시무룩 + 청회색 링 · Plain 은 링 없이 받침만.
//
// 기하(iOS 그대로): 받침 원 → 그림은 원 안 88%, 아래로 5% 내려 원으로 자른다 → 틈 링(2, 놓인 면 색) → 상태 링(max(2, 지름×0.04)).
// 링은 원 **바깥**으로 그린다(프레임은 size 그대로 — iOS overlay padding 음수와 같다).
// 발광: iOS 는 blur 를 쓴다. Compose blur 는 Android 12 미만에서 꺼져 화면이 기기마다 갈리므로 **방사형 그라데이션으로 근사**한다
// (판단: 같은 색·같은 반경, 가장자리 모양만 다르다 — 모든 플랫폼에서 같은 픽셀).
//
// 그림은 부르는 쪽이 넘긴다(ImageBitmap). 불러오기는 CharacterArt(Res — Gradle Sync 로 Sources/check/Characters 를 읽는다).
// 그림이 없으면(null) 받침·링만 그린다 — SF 기호나 다른 그림으로 대신하지 않는다(iOS ArtImage 와 같다).
package com.yehsung.aingcheck.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingColors
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** 초상 오른쪽 아래 배지. */
sealed interface PortraitBadge {
    data object None : PortraitBadge
    /** accentFill 원 + 기호(예: 캐릭터 바꾸기 붓). */
    data class Symbol(val icon: AppIcon) : PortraitBadge
    /** 오목 돌. */
    data class Stone(val isBlack: Boolean) : PortraitBadge
}

/**
 * - [size]: 원 지름. 탭 막대 25 · 행 32~40 · 카드 52 · 나 머리 68 · 무대 120~140.
 * - [ringGap]: 링과 그림 사이 틈 색 = 초상이 놓인 면(카드 위면 surface, 바탕 위면 background). null 이면 surface.
 * - [framed]: false 면 원·받침·링 없이 그림만(무대의 큰 전신).
 * - [subject]: 읽는 말의 주어. 내 자리는 기본 '내 캐릭터', 남 자리는 '상대 캐릭터' · '선수 캐릭터'(남을 '내 캐릭터'로 읽지 않는다).
 *   null 이면 읽지 않는 꾸밈 그림이다(Swift `.accessibilityHidden(true)` — 줄 제목이 이미 무엇인지 말하는 로봇 입구 등).
 */
@Composable
fun CharacterPortrait(
    art: ImageBitmap?,
    mood: CharacterMood,
    size: Dp,
    modifier: Modifier = Modifier,
    badge: PortraitBadge = PortraitBadge.None,
    ringGap: Color? = null,
    framed: Boolean = true,
    subject: String? = PortraitSubject.MINE,
) {
    val colors = AingTheme.colors
    val gapColor = ringGap ?: colors.surface
    Box(modifier.size(size).then(if (subject != null) Modifier.semantics { contentDescription = portraitDescription(mood, subject) } else Modifier)) {
        Canvas(Modifier.size(size)) {
            if (framed) drawFramedPortrait(art, mood, colors, gapColor) else drawArt(art, Offset.Zero, this.size)
        }
        PortraitBadgeView(badge, size, gapColor, Modifier.align(Alignment.BottomEnd))
    }
}

/** 초상이 읽어 주는 말의 주어. */
object PortraitSubject {
    const val MINE = "내 캐릭터"
    /** 대국 · 탁자에서 나와 겨루는 사람. */
    const val OPPONENT = "상대 캐릭터"
    /** 관전 판의 두 선수(둘 다 남). */
    const val PLAYER = "선수 캐릭터"
}

internal fun portraitDescription(mood: CharacterMood, subject: String = PortraitSubject.MINE): String = when (mood) {
    CharacterMood.Working -> "$subject, 근무 중"
    CharacterMood.Lost -> "$subject, 연결 끊김"
    CharacterMood.Off -> "$subject, 근무 안 함"
    CharacterMood.Plain -> subject
}

private fun DrawScope.drawFramedPortrait(art: ImageBitmap?, mood: CharacterMood, colors: AingColors, gapColor: Color) {
    val d = size.minDimension
    val r = d / 2f
    val center = Offset(size.width / 2f, size.height / 2f)
    val dpPx = density
    if (mood == CharacterMood.Working) {
        // 바깥 발광(iOS: workingDot 35% 원 · blur s×0.15 · 바깥으로 s×0.04) → 반지름 r×1.04 + 번짐까지 옅어지는 방사형.
        val outer = r * 1.04f + d * 0.15f
        drawCircle(
            brush = Brush.radialGradient(
                0f to colors.workingDot.copy(alpha = 0.35f),
                (r * 0.85f / outer) to colors.workingDot.copy(alpha = 0.35f),
                1f to Color.Transparent,
                center = center, radius = outer,
            ),
            radius = outer, center = center,
        )
    }
    drawCircle(mood.backing(colors), radius = r, center = center)
    if (mood == CharacterMood.Working) {
        // 안쪽 발광(iOS: 두께 s×0.18 테두리 25% · blur s×0.1 · 원으로 자름) → 가장자리에서 안으로 옅어지는 방사형.
        val inner = (r - d * 0.18f - d * 0.1f).coerceAtLeast(0f)
        drawCircle(
            brush = Brush.radialGradient(
                0f to Color.Transparent,
                (inner / r) to Color.Transparent,
                1f to colors.workingDot.copy(alpha = 0.25f),
                center = center, radius = r,
            ),
            radius = r, center = center,
        )
    }
    val artSide = d * 0.88f
    val clip = Path().apply { addOval(androidx.compose.ui.geometry.Rect(center, r)) }
    clipPath(clip) {
        drawArt(art, Offset(center.x - artSide / 2f, center.y - artSide / 2f + d * 0.05f), Size(artSide, artSide))
    }
    val ring = mood.ring ?: return
    val gap = CharacterMood.RING_GAP * dpPx
    val ringW = CharacterMood.ringWidth(d / dpPx) * dpPx
    drawCircle(gapColor, radius = r + gap / 2f, center = center, style = Stroke(width = gap))
    drawCircle(ring.dotColor(colors), radius = r + gap + ringW / 2f, center = center, style = Stroke(width = ringW))
}

/** 그림을 [dstOffset]·[dstSize] 에 맞춰 부드럽게. 없으면 아무것도 안 그린다. */
internal fun DrawScope.drawArt(art: ImageBitmap?, dstOffset: Offset, dstSize: Size, alpha: Float = 1f) {
    art ?: return
    drawImage(
        image = art,
        srcOffset = IntOffset.Zero,
        srcSize = IntSize(art.width, art.height),
        dstOffset = IntOffset(dstOffset.x.roundToInt(), dstOffset.y.roundToInt()),
        dstSize = IntSize(dstSize.width.roundToInt(), dstSize.height.roundToInt()),
        alpha = alpha,
        filterQuality = FilterQuality.High,
    )
}

@Composable
private fun PortraitBadgeView(badge: PortraitBadge, portraitSize: Dp, gapColor: Color, modifier: Modifier) {
    val colors = AingTheme.colors
    when (badge) {
        PortraitBadge.None -> Unit
        is PortraitBadge.Symbol -> {
            val side = max(18f, min(26f, portraitSize.value * 0.32f)).dp
            Box(
                modifier
                    .offset(3.dp, 3.dp)
                    .size(side + 5.dp)
                    .background(gapColor, CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                Box(Modifier.size(side).background(colors.accentFill, CircleShape), contentAlignment = Alignment.Center) {
                    AingIcon(badge.icon, contentDescription = null, size = side * 0.6f, tint = colors.onAccentFill)
                }
            }
        }
        is PortraitBadge.Stone -> {
            val side = max(12f, min(20f, portraitSize.value * 0.3f)).dp
            val stops = if (badge.isBlack) listOf(Color(0.42f, 0.42f, 0.42f), Color(0.05f, 0.05f, 0.05f))
            else listOf(Color.White, Color(0.85f, 0.85f, 0.85f))
            // iOS: RadialGradient(center 0.35·0.3, endRadius side×0.7) + 바깥 틈 2.
            Canvas(modifier.offset(2.dp, 2.dp).size(side)) {
                val r = size.minDimension / 2f
                val c = Offset(size.width / 2f, size.height / 2f)
                val gap = 2f * density
                drawCircle(gapColor, radius = r + gap / 2f, center = c, style = Stroke(width = gap))
                drawCircle(
                    brush = Brush.radialGradient(stops, center = Offset(size.width * 0.35f, size.height * 0.3f), radius = size.width * 0.7f),
                    radius = r, center = c,
                )
            }
        }
    }
}

/**
 * 탭 막대 '나' 아이콘 = 착용 캐릭터 초상 + 근무 상태 링(26dp). M3 NavigationBarItem 의 icon 자리에 넣으면 막대 색으로 칠해지므로
 * 이 부품은 Icon 이 아니라 직접 그린다(틴트 없음 — iOS `.alwaysOriginal`). 링 2 · 틈 1.5 · 그림 88% 아래로 5%.
 */
@Composable
fun CharacterTabIcon(
    art: ImageBitmap?,
    mood: CharacterMood,
    modifier: Modifier = Modifier,
    framing: AvatarFraming = AvatarFraming.Identity,
    tabRing: TabFaceRing? = null,
) {
    val colors = AingTheme.colors
    // 탭 막대 '나' 칸(대표-12 ① #d_UZXsEuAZkARC): 고르면 라벤더 링 · 아니면 근무 중일 때만 민트 링 · 늘 얇은 테(stroke). null = 기분 링 그대로(갤러리 등).
    val ringColor = if (tabRing == null) mood.ring?.dotColor(colors) else tabRing.color(mood, colors)
    val edge = if (tabRing == null) null else colors.stroke
    Canvas(modifier.size(TAB_ICON_SIDE.dp).semantics { contentDescription = portraitDescription(mood) }) {
        val side = size.minDimension
        val ringW = 2f * density
        val gap = 1.5f * density
        val inset = ringW + gap
        val innerR = side / 2f - inset
        val center = Offset(size.width / 2f, size.height / 2f)
        drawCircle(mood.backing(colors), radius = innerR, center = center)
        // 케이크 아잉이는 아바타 틀로 얼굴 크기를 다른 아잉 변형과 맞춘다(iOS CharacterTabIcon — 장식은 원 위로 잘린다).
        val base = innerR * 2f * 0.88f
        val artSide = base * framing.scale
        clipPath(Path().apply { addOval(androidx.compose.ui.geometry.Rect(center, innerR)) }) {
            drawArt(art, Offset(center.x - artSide / 2f, center.y - artSide / 2f + innerR * 2f * 0.05f + base * framing.offsetY), Size(artSide, artSide))
        }
        if (edge != null) drawCircle(edge, radius = innerR, center = center, style = Stroke(width = 1f * density))
        val ring = ringColor ?: return@Canvas
        drawCircle(ring, radius = side / 2f - ringW / 2f, center = center, style = Stroke(width = ringW))
    }
}

/** 탭 막대 '나' 칸 링 규칙(대표-12 ① — 근무 중일 때만 민트 링 + 고르면 라벤더 링). */
data class TabFaceRing(val selected: Boolean) {
    fun color(mood: CharacterMood, colors: AingColors): Color? = when {
        selected -> colors.accent
        mood.ring == PresenceStatus.Working -> colors.workingDot
        else -> null
    }
}

/** 탭 아이콘 한 변(dp). */
const val TAB_ICON_SIDE = 26f

/**
 * 원형 아바타 안에서 초상을 얼마나 키우고(가운데 기준 [scale]) 어디로 옮길지([offsetY] — 그림 한 변(88% 기준)에 대한 비율, 음수 = 위로).
 * 원본: Sources/CheckMobileShared/AingCharacterArt.swift (AvatarFraming · avatarFraming(id:)).
 * **케이크 둘 · 이슬만** identity 가 아니다: 머리 위 장식(케이크 장식 · 이슬 병뚜껑)이 캔버스에 들어가게 아잉 몸을 0.88 배로 줄여 그렸으므로
 * 그 줄임을 되돌려 몸을 아잉 자리로 올린다(맥은 `cakeBodyFramed` 자르기 — CheckAvatarView `finish.isCake || finish == .isul`).
 * 모르는 id · null · 공백은 아잉으로 접히므로 identity(iOS resolvedID 와 같은 접기 — 앞뒤 공백은 걷는다).
 */
data class AvatarFraming(val scale: Float, val offsetY: Float) {
    companion object {
        val Identity = AvatarFraming(1f, 0f)

        /** 케이크 초상의 몸 배치(192px 캔버스) — iOS cakePortraitBodyScale · cakePortraitBodyTop · portraitPixelSize. */
        const val CAKE_BODY_SCALE = 0.88
        const val CAKE_BODY_TOP = 28.0
        const val PORTRAIT_PIXEL_SIZE = 192.0
        private val CAKE_IDS = setOf("aing_cake_strawberry", "aing_cake_choco")

        /**
         * 이슬 초상의 몸 배치(192px 캔버스): 몸 배율 0.88(scripts/make-isul-aing.swift `portraitBodyScale` 상한 — 생성기 실측 0.880) ·
         * 몸 위끝 18.1px. 위끝은 생성기가 몸 + 병뚜껑 합친 상자를 가운데 놓아 정해지므로 상수로 박혀 있지 않다 — 이 판에서 맥 초상
         * `aing_isul-{neutral,negative}.png` 의 줄별 알파 질량을 `aing-*.png` 의 0.88 배 사본과 맞대 잰 값이다(두 표정 모두 18.1 · 같은 방법으로
         * 케이크를 재면 28.1/27.9 — iOS 상수 28 과 맞는다). 아이폰 1.0.17 이 iOS 상수를 정하면 그 값과 맞춘다.
         */
        const val ISUL_BODY_SCALE = 0.88
        const val ISUL_BODY_TOP = 18.1
        private const val ISUL_ID = "aing_isul"

        fun of(id: String?): AvatarFraming {
            val resolved = id?.trim()
            val top = when (resolved) {
                in CAKE_IDS -> CAKE_BODY_TOP
                ISUL_ID -> ISUL_BODY_TOP
                else -> return Identity
            }
            val s = if (resolved == ISUL_ID) ISUL_BODY_SCALE else CAKE_BODY_SCALE
            val side = PORTRAIT_PIXEL_SIZE
            // 가운데 기준으로 1/s 배 키우면 장식 초상의 Y 는 side/2 + (Y − side/2)/s 에 선다. 아잉 자리 (Y − top)/s 와의 차가 이동량이다.
            val shift = (side / 2 - top) / s - side / 2
            return AvatarFraming((1 / s).toFloat(), (shift / side).toFloat())
        }
    }
}
