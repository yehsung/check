// 원본: .claude/mobile-design-1207/spec/COMPONENTS.md C03~C14 · C19 · C21 (새 디자인 0단계, 12-08) — 아이폰 `Components/*` 와 같은 값.
//
// 두 폰이 같이 쓰는 새 디자인 부품 한 벌. 옛 키트 다섯(세션 · 설정 · 게임 · 나 · 판 게임)은 이 파일의 부품을 부르는 얇은 대리로 접혔다
// (`@Deprecated(ReplaceWith)` — 화면을 옮기는 일은 단계마다 나눠 한다, COMPONENTS §5).
//
// 지킬 것
//  - 색은 AingTheme.colors 에서만(리터럴 금지). 두 모드 구성 하나 — isDark 로 요소 · 자리 · 크기를 가르지 않는다(대표 #r_HxsSbcUerv2o).
//  - 눌림 = 불투명도 75%(단추 · 알약 · 원 단추), 줄 · 카드 전체 = pressedOverlay. 불투명도에 이징을 쓰지 않는다(D2 — 바로 바뀐다).
//  - 꽉 찬 빨강 단추 없음(위험 = dangerTint + danger 글). 그림자 없음. 누르는 칸은 언제나 44 이상.
package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.stores.me.SuspensionAppeal
import androidx.compose.ui.platform.testTag
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

// ---------------------------------------------------------------- 공통 결(테 · 위 빛 · 눌림)

/** 눌림 불투명도(단추 · 알약 · 원 단추 — TOKENS pressedOverlay 칸). */
const val PRESSED_ALPHA: Float = 0.75f

/**
 * 테 1pt `stroke` + 안쪽 위 1pt `highlight`(TOKENS §5 — CSS `inset 0 1px 0`). 위 빛은 위 가장자리에서 아래로 곧 사라지는 결 테로 낸다
 * (모서리 곡선을 따라 휘는 것까지 CSS 와 같다). 그림자는 없다.
 */
@Composable
fun Modifier.glassEdge(shape: Shape): Modifier {
    val c = AingTheme.colors
    return this
        .border(AingDimens.hairline, c.stroke, shape)
        .border(AingDimens.hairline, Brush.verticalGradient(0f to c.highlight, 0.22f to Color.Transparent), shape)
}

// ---------------------------------------------------------------- 'A 맑은 유리'(판 18)

/**
 * 투명도 줄이기(판 18 · 'A 맑은 유리' — 아이폰 '투명도 줄이기'와 같은 뜻). 켜지면 [liquidGlass] 가 지금의 불투명 surface + 테로 돌아간다.
 * 안드로이드 껍데기가 '고대비 글자'(Settings.Secure high_text_contrast_enabled)로 넣는다 · 그 밖(시험 · Windows)은 꺼짐.
 */
val LocalReduceTransparency = androidx.compose.runtime.staticCompositionLocalOf { false }

/**
 * 〔판 18 · 'A 맑은 유리' #d_RpQeZ6JCynLY〕 화면 위에 **떠서 내용이 밑으로 지나가는 것만** 유리 — 목록 줄 · 카드 · 말풍선 · 게임 칸은 불투명 그대로.
 * 바탕 [AingColors.glass](밝음 70% · 어두움 74% surface) + 1dp 밝은 테(위 빛이 위에서 아래로 테 색으로 잦아든다). 그림자 없음.
 * 안드로이드는 뒤 내용 흐림을 쓰지 않는다(Compose 에 배경 흐림이 없고 바깥 라이브러리를 들이지 않는다) — 모든 판 · 두 모드가 같은 반투명.
 * [dense] 면 바탕만 불투명 surface(글이 있거나 밑으로 말풍선이 지나가는 떠 있는 판 — 아래 까닭) · 테 · 모양 · 자리는 같다.
 * [LocalReduceTransparency] 면 불투명 surface + [glassEdge].
 */
@Composable
fun Modifier.liquidGlass(shape: Shape, edge: Color? = null, dense: Boolean = false): Modifier {
    val c = AingTheme.colors
    if (LocalReduceTransparency.current) {
        return this.background(c.surface, shape).then(if (edge != null) Modifier.border(1.dp, edge, shape) else Modifier.glassEdge(shape))
    }
    return this
        .background(if (dense) c.surface else c.glass, shape)
        .border(1.dp, edge?.let { Brush.verticalGradient(listOf(it, it)) } ?: Brush.verticalGradient(0f to c.highlight, 0.55f to c.stroke, 1f to c.stroke), shape)
}

/*
 * 〔판 18 · 맑은 유리 · 모바일 디자인 확인 12-20〕 안드로이드는 흐림이 없어 바탕은 불투명이고, 떠 있는 모양과 자리만 아이폰과 같다.
 * 아이폰 유리는 밑을 흐려 글이 섞이지 않지만 안드로이드는 90% 로도 밑 말풍선 글이 비쳐(G2 · G8 그림) 아래 여섯은 `liquidGlass(dense = true)`(surface + 1dp 테):
 * 글이 있는 판 넷(확성기 띠 · 메시지 알림 띠 · 부르기 목록 · 이모티콘 시트) + 밑으로 말풍선이 지나가는 둘(대화 입력 알약 · 떠 있는 '새 글' 단추).
 * 밑으로 지나가는 게 없는 머리 알약 · 루비 · 설정 원만 [AingColors.glass] 반투명.
 */

/** 〔판 18 · 맑은 유리 3번〕 이모티콘 시트의 바탕 — 불투명 바탕색(위 까닭: 흐림 없는 안드로이드에서 글 있는 판은 불투명). 칸 모양은 그대로. */
@Composable
fun liquidSheetColor(): Color = AingTheme.colors.background

/** 누름을 받는 자리의 눌림 상태(불투명도 75% 를 바로 — 이징 없음). */
@Composable
private fun rememberPress(): Pair<MutableInteractionSource, Boolean> {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    return source to pressed
}

// ---------------------------------------------------------------- C03 · C04 단추

/** 단추 종류(C03 · C04). 주 단추는 화면당 하나. */
enum class ButtonKind { Primary, Secondary, Tinted, Plain, Destructive }

/** 보이는 높이 · 좌우 안쪽(C03: lg 50 · md 44 · sm 30). 누르는 칸은 언제나 44 이상. */
enum class ButtonSize(val height: Dp, val horizontal: Dp) { Lg(50.dp, 22.dp), Md(44.dp, 18.dp), Sm(30.dp, 13.dp) }

/**
 * 단추 하나(아이폰 `AingButton(kind:size:)`).
 * - primary: accentFill + onAccentFill · secondary: surface + 테 · 위 빛 + label · tinted: accentTint + accentLine + accent
 * - plain: 바탕 없이 accent · destructive: dangerTint + danger(꽉 찬 빨강 없음)
 * - 꺼짐: 채운 단추는 fill2 + label3Text, 나머지는 바탕 그대로 글만 label3Text · 불러오는 중: 글 앞 도는 원 + 누름 막음
 */
@Composable
fun AingButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    kind: ButtonKind = ButtonKind.Primary,
    size: ButtonSize = ButtonSize.Lg,
    fillsWidth: Boolean = false,
    enabled: Boolean = true,
    isBusy: Boolean = false,
    icon: AppIcon? = null,
    contentDescription: String? = null,
    descriptionReplacesText: Boolean = true,
    maxLines: Int = 2,
    /** 좌우 안쪽 여백(없으면 크기 값). 좁은 3열 줄(지금 탭 그룹 카드)처럼 칸 폭이 정해진 자리만 줄인다. */
    horizontalPadding: Dp? = null,
    trailing: (@Composable RowScope.(ink: Color) -> Unit)? = null,
) {
    AingButtonFrame(
        modifier, kind, size, fillsWidth, enabled = enabled && !isBusy, showsDisabled = !enabled,
        contentDescription = contentDescription, descriptionReplacesText = descriptionReplacesText, horizontalPadding = horizontalPadding, onClick = onClick,
    ) { ink ->
        if (isBusy) {
            CircularProgressIndicator(Modifier.size(if (size == ButtonSize.Sm) 14.dp else 18.dp), color = if (kind == ButtonKind.Secondary) AingTheme.colors.label2 else ink, strokeWidth = 2.dp)
        } else if (icon != null) {
            AingIcon(icon, contentDescription = null, size = buttonIconSize(kind, size), tint = if (kind == ButtonKind.Secondary && enabled) AingTheme.colors.label2 else ink)
        }
        Text(text, style = buttonTextStyle(kind, size), color = ink, maxLines = maxLines, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
        trailing?.invoke(this, ink)
    }
}

/** 단추 글 단(C03 · C04): lg 16/600 · md 15/600(보조 md 는 15/500) · sm 13/600. */
@Composable
fun buttonTextStyle(kind: ButtonKind, size: ButtonSize): TextStyle = when (size) {
    ButtonSize.Lg -> AingType.type16Strong
    ButtonSize.Md -> if (kind == ButtonKind.Secondary) AingType.type15 else AingType.type15Strong
    ButtonSize.Sm -> AingType.type13Strong
}

private fun buttonIconSize(kind: ButtonKind, size: ButtonSize): Dp = when {
    size == ButtonSize.Sm -> 14.dp
    kind == ButtonKind.Secondary && size == ButtonSize.Md -> 17.dp
    else -> 18.dp
}

/** 단추 바탕 · 글 색(C03 · C04 상태 칸). [disabled] 는 보이는 꺼짐(불러오는 중은 꺼짐 모양이 아니다). */
@Composable
fun buttonColors(kind: ButtonKind, disabled: Boolean): Pair<Color, Color> {
    val c = AingTheme.colors
    if (disabled) {
        return when (kind) {
            ButtonKind.Primary, ButtonKind.Destructive -> c.fill2 to c.label3Text
            ButtonKind.Secondary -> c.surface to c.label3Text
            ButtonKind.Tinted -> c.accentTint to c.label3Text
            ButtonKind.Plain -> Color.Transparent to c.label3Text
        }
    }
    return when (kind) {
        ButtonKind.Primary -> c.accentFill to c.onAccentFill
        ButtonKind.Secondary -> c.surface to c.label
        ButtonKind.Tinted -> c.accentTint to c.accent
        ButtonKind.Plain -> Color.Transparent to c.accent
        ButtonKind.Destructive -> c.dangerTint to c.danger
    }
}

/**
 * 단추 골격(바탕 · 테 · 높이 · 누르는 칸 44 · 눌림 75%). [content] 는 글 색을 받는다.
 * [contentDescription] 은 [descriptionReplacesText] 면 글을 지우고 그 말만 읽힌다(옛 '나' 단추), 거짓이면 글 위에 더한다(옛 게임 알약).
 */
@Composable
fun AingButtonFrame(
    modifier: Modifier,
    kind: ButtonKind,
    size: ButtonSize,
    fillsWidth: Boolean,
    enabled: Boolean,
    showsDisabled: Boolean = !enabled,
    contentDescription: String? = null,
    descriptionReplacesText: Boolean = true,
    horizontalPadding: Dp? = null,
    onClick: () -> Unit,
    content: @Composable RowScope.(ink: Color) -> Unit,
) {
    val c = AingTheme.colors
    val (fill, ink) = buttonColors(kind, showsDisabled)
    val (source, pressed) = rememberPress()
    val shape = CircleShape
    Box(
        modifier
            .then(if (fillsWidth) Modifier.fillMaxWidth() else Modifier)
            .sizeIn(minWidth = AingDimens.minimumTarget, minHeight = AingDimens.minimumTarget)
            .clickable(interactionSource = source, indication = null, enabled = enabled, role = Role.Button, onClick = onClick)
            .then(
                when {
                    contentDescription == null -> Modifier
                    descriptionReplacesText -> Modifier.clearAndSetSemantics { this.contentDescription = contentDescription }
                    else -> Modifier.semantics { this.contentDescription = contentDescription }
                },
            ),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier
                .then(if (fillsWidth) Modifier.fillMaxWidth() else Modifier)
                .alpha(if (pressed && enabled) PRESSED_ALPHA else 1f)
                .defaultMinSize(minHeight = size.height)
                .clip(shape)
                .background(fill, shape)
                .then(
                    when (kind) {
                        ButtonKind.Secondary -> Modifier.glassEdge(shape)
                        ButtonKind.Tinted -> Modifier.border(AingDimens.hairline, if (showsDisabled) c.stroke else c.accentLine, shape)
                        else -> Modifier
                    },
                )
                .padding(horizontal = horizontalPadding ?: if (kind == ButtonKind.Plain) 8.dp else size.horizontal, vertical = 4.dp),
            horizontalArrangement = Arrangement.spacedBy(if (kind == ButtonKind.Primary) 7.dp else 6.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) { content(ink) }
    }
}

// ---------------------------------------------------------------- C05 원 단추

/**
 * 원 단추 44(C05): surface + 테 · 위 빛 · 기호 22 label. 꺼짐 = 기호 label3 · 켜짐형 = 기호 accent.
 * [dimmed] = 눌리기는 하되 기호만 label3(메시지 탭 📢 — 보낼 수 없어도 지난 확성기는 본다 · 까닭은 [contentDescription]).
 */
@Composable
fun GlassIconButton(
    icon: AppIcon,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    active: Boolean = false,
    iconSize: Dp = 22.dp,
    size: Dp = AingDimens.minimumTarget,
    isBusy: Boolean = false,
    dimmed: Boolean = false,
    /** 〔판 18 · 맑은 유리〕 떠 있는 자리(나 탭 설정)만 유리 원 — 게임 판 · 시트 머리는 거짓(불투명 그대로). */
    liquid: Boolean = false,
) {
    val c = AingTheme.colors
    val (source, pressed) = rememberPress()
    Box(
        modifier
            .size(maxOf(size, AingDimens.minimumTarget))
            .clickable(interactionSource = source, indication = null, enabled = enabled && !isBusy, role = Role.Button, onClick = onClick)
            .semantics { this.contentDescription = contentDescription },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.size(size).alpha(if (pressed && enabled) PRESSED_ALPHA else 1f).clip(CircleShape)
                .then(if (liquid) Modifier.liquidGlass(CircleShape) else Modifier.background(c.surface, CircleShape).glassEdge(CircleShape)),
            contentAlignment = Alignment.Center,
        ) {
            if (isBusy) {
                CircularProgressIndicator(Modifier.size(18.dp), color = c.label2, strokeWidth = 2.dp)
            } else {
                AingIcon(icon, contentDescription = null, size = iconSize, tint = if (!enabled || dimmed) c.label3 else if (active) c.accent else c.label)
            }
        }
    }
}

// ---------------------------------------------------------------- C06 딱지 · C07 숫자 배지

/** 딱지 모양(C06): overlay = 그림 위 어두운 유리 · flat = 줄 · 카드 안. */
enum class ChipStyle { Overlay, Flat }

/** 딱지 뜻: neutral = 회색 · accent = 라벤더. 그 밖의 뜻 색(근무 · 대기 · 위험)은 [AingChip] 의 ink 로. */
enum class ChipTone { Neutral, Accent }

/**
 * 표시용 딱지(C06).
 * - overlay: 24 · glassChip + 흰 14% 테 · 12/600 흰(accent 면 글 · 점 6 = accentOnGlass — 바탕이 두 모드 같은 밤 톤이라 강조도 두 모드 같은 라벤더)
 * - flat 보통: 22 · fill · 12/500 label2 / flat 작음: 18 · 11/600('나' · 역할 = accent 뜻 → accentTint + accent, 센터 같은 회색 = fill + label2)
 * 뜻 색이 따로 있는 자리(근무 중 · 대기 · 위험)는 [ink] 를 넘기면 바탕이 그 색의 옅은 칠이 된다.
 */
@Composable
fun AingChip(
    text: String,
    modifier: Modifier = Modifier,
    style: ChipStyle = ChipStyle.Flat,
    small: Boolean = false,
    tone: ChipTone = ChipTone.Neutral,
    ink: Color? = null,
    fill: Color? = null,
    icon: AppIcon? = null,
    leading: (@Composable () -> Unit)? = null,
) {
    val c = AingTheme.colors
    val height = when {
        style == ChipStyle.Overlay -> 24.dp
        small -> 18.dp
        else -> 22.dp
    }
    val textColor = when {
        ink != null -> ink
        style == ChipStyle.Overlay -> if (tone == ChipTone.Accent) c.accentOnGlass else Color.White
        tone == ChipTone.Accent -> c.accent
        else -> c.label2
    }
    val background = when {
        fill != null -> fill
        style == ChipStyle.Overlay -> c.glassChip
        ink != null -> ink.copy(alpha = 0.14f)
        tone == ChipTone.Accent -> c.accentTint
        else -> c.fill
    }
    val textStyle = when {
        style == ChipStyle.Overlay -> AingType.type12
        small -> AingType.type11Semi
        else -> AingType.type12Regular
    }
    Row(
        modifier
            .heightIn(min = height)
            .clip(CircleShape)
            .background(background, CircleShape)
            .then(if (style == ChipStyle.Overlay) Modifier.border(AingDimens.hairline, Color.White.copy(alpha = 0.14f), CircleShape) else Modifier)
            .padding(start = if (leading != null) 3.dp else if (small) 6.dp else 8.dp, end = if (small) 6.dp else 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        leading?.invoke()
        if (style == ChipStyle.Overlay && tone == ChipTone.Accent && icon == null) {
            Box(Modifier.size(6.dp).background(c.accentOnGlass, CircleShape))
        }
        if (icon != null) AingIcon(icon, contentDescription = null, size = 13.dp, tint = textColor)
        Text(text, style = textStyle, color = textColor, maxLines = 1, overflow = TextOverflow.Clip)
    }
}

/** 숫자 배지(C07): 18 · 최소 폭 18 · accentFill + onAccentFill 11/700 · 조용 = fill + label2 · 0 = 그리지 않음 · 100 이상 '99+'. */
@Composable
fun CountBadge(count: Int, modifier: Modifier = Modifier, muted: Boolean = false) {
    if (count <= 0) return
    CountBadge(countBadgeText(count), modifier, muted)
}

/** 숫자 배지(C07) — 글을 줄 값이 미리 정한 자리(메시지 목록 `countBadge` — '99+' 등). 빈 글이면 그리지 않는다. */
@Composable
fun CountBadge(text: String, modifier: Modifier = Modifier, muted: Boolean = false) {
    if (text.isEmpty()) return
    val c = AingTheme.colors
    Box(
        modifier
            .heightIn(min = 18.dp)
            .widthIn(min = 18.dp)
            .background(if (muted) c.fill else c.accentFill, RoundedCornerShape(9.dp))
            .padding(horizontal = 5.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = AingType.type11.copy(fontFeatureSettings = "tnum"), color = if (muted) c.label2 else c.onAccentFill, maxLines = 1)
    }
}

/** 배지 글(0 이하는 빈 글 — 그리지 않는다). */
fun countBadgeText(count: Int): String = when {
    count <= 0 -> ""
    count > 99 -> "99+"
    else -> count.toString()
}

// ---------------------------------------------------------------- C08 카드 · C09 묶음 목록

/** 카드 면(C08): solid = surface · glass = 뒤로 무엇이 지나갈 때만(안드로이드는 불투명 surface — TOKENS §5). */
enum class CardSurface { Solid, Glass }

/** 카드 한 장(C08): 반지름 24 · 테 · 위 빛 · 그림자 없음 · 안쪽 16(무대는 stagePadding 20) · 줄 사이 12. */
@Composable
fun AingCard(
    modifier: Modifier = Modifier,
    surface: CardSurface = CardSurface.Solid,
    padding: Dp = AingDimens.cardPadding,
    spacing: Dp = AingDimens.rowSpacing,
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = RoundedCornerShape(AingDimens.radiusCard)
    val c = AingTheme.colors
    Column(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(if (surface == CardSurface.Glass) c.glass else c.surface, shape)
            .glassEdge(shape)
            .padding(padding),
        verticalArrangement = Arrangement.spacedBy(spacing),
        content = content,
    )
}

/** 묶음 목록(C09): 카드(안쪽 0) 안에 줄을 쌓고 넘치는 것(내 줄 바탕 등)은 둥글게 자른다. */
@Composable
fun InsetGroup(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val shape = RoundedCornerShape(AingDimens.radiusCard)
    Column(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(AingTheme.colors.surface, shape)
            .glassEdge(shape),
        content = content,
    )
}

/**
 * 목록 줄 한 칸(C09): 최소 50(두 줄 56) · 좌우 16 · 사이 12. [dividerInset] 이 null 이 아니면 아래에 1pt 구분선(글자 시작 50).
 * [onClick] 이 있으면 줄 전체가 누르는 칸 — 눌림 = pressedOverlay. [highlighted] = 내 줄 바탕(mineHighlight).
 */
@Composable
fun GroupRow(
    modifier: Modifier = Modifier,
    dividerInset: Dp? = AingDimens.dividerInset,
    minHeight: Dp = AingDimens.rowHeight,
    padding: PaddingValues = PaddingValues(horizontal = AingDimens.cardPadding, vertical = 8.dp),
    highlighted: Boolean = false,
    onClick: (() -> Unit)? = null,
    onClickLabel: String? = null,
    content: @Composable RowScope.() -> Unit,
) {
    val c = AingTheme.colors
    val (source, pressed) = rememberPress()
    Column(
        modifier
            .fillMaxWidth()
            .background(if (highlighted) c.mineHighlight else Color.Transparent),
    ) {
        val click = if (onClick != null) Modifier.clickable(interactionSource = source, indication = null, role = Role.Button, onClickLabel = onClickLabel, onClick = onClick) else Modifier
        Row(
            Modifier
                .fillMaxWidth()
                .then(click)
                .background(if (pressed && onClick != null) c.pressedOverlay else Color.Transparent)
                .heightIn(min = minHeight)
                .padding(padding),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(AingDimens.space3),
            content = content,
        )
        if (dividerInset != null) {
            Box(Modifier.padding(start = dividerInset).fillMaxWidth().height(AingDimens.hairline).background(c.separator))
        }
    }
}

/** 줄 끝 꺾쇠(C09: 16 · label3). */
@Composable
fun RowChevron(modifier: Modifier = Modifier) {
    AingIcon(AppIcon.ChevronRight, contentDescription = null, size = 16.dp, tint = AingTheme.colors.label3, modifier = modifier)
}

// ---------------------------------------------------------------- C10 섹션 머리

/**
 * 섹션 머리(C10): 13/600 label2 · 바깥 좌우 4(글 시작 = 화면 20) · 위 24 아래 8. 오른쪽 글 13/500 label3Text,
 * 오른쪽 동작은 plain 13/600 accent(누르는 높이 44). [padded] 가 거짓이면 바깥 여백 없이(카드 안 머리).
 */
@Composable
fun SectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    trailingText: String? = null,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
    actionClickLabel: String? = null,
    actionModifier: Modifier = Modifier,
    padded: Boolean = true,
    trailing: (@Composable RowScope.() -> Unit)? = null,
) {
    val c = AingTheme.colors
    Row(
        modifier
            .fillMaxWidth()
            .padding(
                start = if (padded) AingDimens.titleMargin - AingDimens.sideMargin else 0.dp,
                end = if (padded) AingDimens.titleMargin - AingDimens.sideMargin else 0.dp,
                top = if (padded) SECTION_TOP else 0.dp,
                bottom = if (padded) SECTION_BOTTOM else 0.dp,
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(title, style = AingType.type13Strong, color = c.label2, modifier = Modifier.weight(1f).semantics { heading() })
        if (trailingText != null) Text(trailingText, style = AingType.type13.copy(fontFeatureSettings = "tnum"), color = c.label3Text, maxLines = 1)
        if (actionLabel != null && onAction != null) {
            val (source, pressed) = rememberPress()
            Box(
                actionModifier.heightIn(min = AingDimens.minimumTarget)
                    .clickable(interactionSource = source, indication = null, role = Role.Button, onClickLabel = actionClickLabel, onClick = onAction),
                contentAlignment = Alignment.Center,
            ) { Text(actionLabel, style = AingType.type13Strong, color = c.accent, modifier = Modifier.alpha(if (pressed) PRESSED_ALPHA else 1f)) }
        }
        trailing?.invoke(this)
    }
}

private val SECTION_TOP = 24.dp
private val SECTION_BOTTOM = 8.dp

// ---------------------------------------------------------------- C12 머리줄

/**
 * 시트 머리(C12): 최소 52 · 왼쪽 ✕(원 단추 — 기호 17) · 가운데 제목 17/600(+ 부제 13 label2) · 오른쪽 한 자리.
 * [closeTag] 는 시험 표식(옛 키트가 쓰던 것을 그대로 넘긴다).
 */
@Composable
fun SheetHeader(
    title: String,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    closeLabel: String = "닫기",
    closeEnabled: Boolean = true,
    closeModifier: Modifier = Modifier,
    trailing: (@Composable () -> Unit)? = null,
    /** 〔판 18 · 맑은 유리〕 유리 시트(이모티콘 고르기) 안에서만 ✕ 도 유리 원 — 불투명 시트 안에서는 그대로. */
    liquid: Boolean = false,
) {
    val c = AingTheme.colors
    Box(modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 8.dp)) {
        GlassIconButton(
            AppIcon.Close, closeLabel, onClose,
            modifier = Modifier.align(Alignment.CenterStart).then(closeModifier),
            enabled = closeEnabled, iconSize = 17.dp, size = 36.dp, liquid = liquid,
        )
        if (title.isNotEmpty() || subtitle != null) {
            Column(
                Modifier.align(Alignment.Center).padding(horizontal = AingDimens.minimumTarget + AingDimens.space3).semantics(mergeDescendants = true) { heading() },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(1.dp),
            ) {
                Text(title, style = AingType.type17, color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                if (subtitle != null) Text(subtitle, style = AingType.type13, color = c.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        if (trailing != null) Box(Modifier.align(Alignment.CenterEnd)) { trailing() }
    }
}

/**
 * 탭 첫 화면 머리(C11): 최소 줄 56 · 바깥 위 4 · 아래 6 · 큰 제목 32/700 왼쪽(x = 20) · 오른쪽 한 자리(알약 · 원 단추, 오른쪽 끝 16).
 * 머리는 내용과 함께 올라간다(접힌 가운데 작은 제목 없음). 제목은 머리 특성으로 읽는다.
 */
@Composable
fun ScreenHeader(
    title: String,
    modifier: Modifier = Modifier,
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = AingTheme.colors
    Row(
        modifier.fillMaxWidth().heightIn(min = 56.dp).padding(top = 4.dp, bottom = 6.dp).padding(start = 20.dp, end = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = AingType.type32, color = c.label, modifier = Modifier.weight(1f).semantics { heading() })
        if (trailing != null) trailing()
    }
}

/**
 * 하위 화면 머리줄(C12): 최소 52 · 바깥 위 4 · 왼쪽 뒤로(원 단추 44) · 가운데 제목 17/600 · 오른쪽 한 자리(44).
 * 제목은 [title] 이 비면 없다(내용 큰 머리가 말한다).
 */
@Composable
fun SubpageHeader(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    onBack: (() -> Unit)? = null,
    backIcon: AppIcon = AppIcon.ChevronLeft,
    backLabel: String = "뒤로",
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = AingTheme.colors
    Box(modifier.fillMaxWidth().heightIn(min = 52.dp).padding(top = 4.dp).padding(horizontal = 8.dp)) {
        if (onBack != null) {
            GlassIconButton(backIcon, backLabel, onBack, modifier = Modifier.align(Alignment.CenterStart))
        }
        if (title.isNotEmpty() || subtitle != null) {
            Column(
                Modifier.align(Alignment.Center).padding(horizontal = AingDimens.minimumTarget + AingDimens.space3).semantics(mergeDescendants = true) { heading() },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(title, style = AingType.type17, color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                if (subtitle != null) Text(subtitle, style = AingType.type13, color = c.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        if (trailing != null) Box(Modifier.align(Alignment.CenterEnd)) { trailing() }
    }
}

// ---------------------------------------------------------------- C14 진행 막대

/** 진행 막대 칠(C14): accent(기본) · ai(AI 리밋 = aiToken) · done(다 참 — 근무 초록 점). */
enum class BarStyle { Accent, Ai, Done }

/** 진행 막대(C14): 높이 6(가는 막대 4) · 반지름 3 · 길 fill · 채움 accent. 채움은 높이보다 짧아지지 않는다. */
@Composable
fun ProgressBar(fraction: Double, modifier: Modifier = Modifier, style: BarStyle = BarStyle.Accent, thin: Boolean = false) {
    val c = AingTheme.colors
    val clamped = if (fraction.isNaN()) 0.0 else fraction.coerceIn(0.0, 1.0)
    val height = if (thin) 4.dp else 6.dp
    Box(modifier.fillMaxWidth().height(height).clip(CircleShape).background(c.fill)) {
        if (clamped > 0) {
            Box(
                Modifier
                    .fillMaxWidth(clamped.toFloat())
                    .defaultMinSize(minWidth = height)
                    .height(height)
                    .background(
                        when (style) {
                            BarStyle.Accent -> c.accent
                            BarStyle.Ai -> c.aiToken
                            BarStyle.Done -> c.workingDot
                        },
                        CircleShape,
                    ),
            )
        }
    }
}

/** 칸 막대(C14 — 주간 6단계): [count] 칸 · 사이 4 · 높이 6 · 빈 칸 fill · 찬 칸 accent. */
@Composable
fun StepBar(count: Int, filled: Int, modifier: Modifier = Modifier) {
    val c = AingTheme.colors
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        repeat(count.coerceAtLeast(0)) { i ->
            Box(Modifier.weight(1f).height(6.dp).background(if (i < filled) c.accent else c.fill, RoundedCornerShape(3.dp)))
        }
    }
}

// ---------------------------------------------------------------- C19 빈 화면 · 불러오는 중 · 실패 줄

/** 불러오는 중(C19): 줄 높이 50 · 도는 원 18 label2 + 15/500 label2. [mergesText] 는 읽는 말을 한 덩이로 묶을지(옛 키트마다 달랐다 — 그대로 옮긴다). */
@Composable
fun LoadingRow(text: String = MobileLoadText.retrying, modifier: Modifier = Modifier, mergesText: Boolean = true) {
    val c = AingTheme.colors
    Row(
        modifier.fillMaxWidth().heightIn(min = AingDimens.rowHeight).then(if (mergesText) Modifier.semantics(mergeDescendants = true) {} else Modifier),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CircularProgressIndicator(Modifier.size(18.dp), color = c.label2, strokeWidth = 2.dp)
        Text(text, style = AingType.type15, color = c.label2)
    }
}

/**
 * 실패 줄(C19): 줄 높이 50 · 경고 18 pending + 15/500 label2 + 보조 단추 md [다시 시도](도는 중 = 도는 원).
 * [retry] 가 null 이면 단추 없이. [retryLabel] 은 화면마다 다른 말이 있으면 넘긴다.
 */
@Composable
fun LoadFailureRow(
    text: String,
    retry: (() -> Unit)?,
    modifier: Modifier = Modifier,
    isRetrying: Boolean = false,
    retryLabel: String = MobileLoadText.retry,
) {
    val c = AingTheme.colors
    Row(
        modifier.fillMaxWidth().heightIn(min = AingDimens.rowHeight),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        AingIcon(AppIcon.WarningFill, contentDescription = null, size = 18.dp, tint = c.pending)
        Text(text, style = AingType.type15, color = c.label2, modifier = Modifier.weight(1f))
        if (retry != null) {
            AingButton(retryLabel, retry, kind = ButtonKind.Secondary, size = ButtonSize.Md, isBusy = isRetrying, maxLines = 1)
        }
    }
}

/**
 * 빈 화면(C19): 가운데 · 위아래 32 · 그림(아잉이 96 — [art]) 또는 기호 · 사이 12 · 한 줄 15/500 label2(최대 두 줄)
 * · 사이 16 · 보조 단추 md 하나. [title] 은 옛 화면이 쓰던 제목 줄(새 디자인은 제목 줄 없음 — 넘기면 15/600 label 로 한 줄).
 */
@Composable
fun EmptyState(
    message: String,
    modifier: Modifier = Modifier,
    icon: AppIcon? = null,
    title: String? = null,
    actionLabel: String? = null,
    action: (() -> Unit)? = null,
    art: (@Composable () -> Unit)? = null,
) {
    val c = AingTheme.colors
    Column(
        modifier.fillMaxWidth().padding(vertical = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (art != null) {
            art()
            Spacer(Modifier.height(12.dp))
        } else if (icon != null) {
            AingIcon(icon, contentDescription = null, size = 34.dp, tint = c.label3)
            Spacer(Modifier.height(12.dp))
        }
        if (title != null) {
            Text(title, style = AingType.type15Strong, color = c.label, textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
            if (message.isNotEmpty()) Spacer(Modifier.height(4.dp))
        }
        if (message.isNotEmpty()) {
            Text(message, style = AingType.type15, color = c.label2, textAlign = TextAlign.Center, maxLines = 3, overflow = TextOverflow.Ellipsis)
        }
        if (actionLabel != null && action != null) {
            Spacer(Modifier.height(16.dp))
            AingButton(actionLabel, action, kind = ButtonKind.Secondary, size = ButtonSize.Md)
        }
    }
}

// ---------------------------------------------------------------- C21 줄 안 안내 · 띠 · 토스트

/** 안내 뜻(C21): info 는 회색 · warning 앰버 · error 빨강 — 기호만 뜻 색, 글은 label2(정보색 파랑 없앰). */
enum class NoticeTone { Info, Warning, Error }

/**
 * 줄 안 안내(C21): 바탕 없는 한 줄 · 기호 16 · 13/500 label2. [mergesText] 는 읽는 말을 한 덩이로 묶을지(옛 키트마다 달랐다 — 그대로 옮긴다).
 * 〔판 16 다음 · A15〕 끝에 작은 단추 하나([action] · [onAction]). 따로 주지 않아도, 정지 중([LocalSuspensionAppeal])이고 글이 '정지로 막혔다' 한 줄
 * ([SuspensionAppeal.blockedLines])이면 [이의 신청]이 저절로 선다 — 메시지 · 대결 · 그룹 화면을 하나하나 고치지 않는다.
 */
@Composable
fun InlineNotice(
    text: String,
    modifier: Modifier = Modifier,
    tone: NoticeTone = NoticeTone.Info,
    textStyle: TextStyle = AingType.type13,
    mergesText: Boolean = true,
    action: String? = null,
    onAction: (() -> Unit)? = null,
) {
    val c = AingTheme.colors
    val (icon, tint) = when (tone) {
        NoticeTone.Info -> AppIcon.InfoFill to c.label3
        NoticeTone.Warning -> AppIcon.WarningFill to c.pending
        NoticeTone.Error -> AppIcon.ErrorFill to c.danger
    }
    val appeal = LocalSuspensionAppeal.current
    val button: Pair<String, () -> Unit>? = when {
        action != null && onAction != null -> action to onAction
        appeal != null && text in SuspensionAppeal.blockedLines -> SuspensionAppeal.action to appeal
        else -> null
    }
    Row(
        modifier.fillMaxWidth().padding(vertical = 4.dp).then(if (mergesText && button == null) Modifier.semantics(mergeDescendants = true) {} else Modifier),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = if (button == null) Alignment.Top else Alignment.CenterVertically,
    ) {
        AingIcon(icon, contentDescription = null, size = 16.dp, tint = tint, modifier = Modifier.padding(top = 1.dp))
        Text(text, style = textStyle, color = c.label2, modifier = Modifier.weight(1f))
        if (button != null) {
            AingButton(
                button.first, button.second, Modifier.testTag(SuspensionAppealTags.ACTION),
                kind = ButtonKind.Tinted, size = ButtonSize.Sm, maxLines = 1,
            )
        }
    }
}

/**
 * 띠 한 줄(C21): 최소 52 · 반지름 18 · 좌우 12 · 사이 10 · surface + 테 · 위 빛. 앞(얼굴 32 등) · 글(앞 15/600 + 뒤 15/500 label2)
 * · 끝(13/600 accent) · 꺾쇠 16. [onClick] 이 있으면 띠 전체가 누르는 칸(눌림 75%).
 */
@Composable
fun InfoBand(
    title: String,
    modifier: Modifier = Modifier,
    detail: String? = null,
    trailingText: String? = null,
    onClick: (() -> Unit)? = null,
    leading: (@Composable () -> Unit)? = null,
    /** 끝 글 앞 점 7(사이 6 · `accent`) — 할 일(예: 게임 띠 '● 내 차례'). */
    trailingDot: Boolean = false,
) {
    val c = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.radiusBand)
    val (source, pressed) = rememberPress()
    Row(
        modifier
            .fillMaxWidth()
            .alpha(if (pressed && onClick != null) PRESSED_ALPHA else 1f)
            .heightIn(min = 52.dp)
            .clip(shape)
            .background(c.surface, shape)
            .glassEdge(shape)
            .then(if (onClick != null) Modifier.clickable(interactionSource = source, indication = null, role = Role.Button, onClick = onClick) else Modifier)
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        leading?.invoke()
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = AingType.type15Strong, color = c.label, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (detail != null) Text(detail, style = AingType.type15, color = c.label2, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        if (trailingText != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                if (trailingDot) Box(Modifier.size(7.dp).clip(CircleShape).background(c.accent))
                Text(trailingText, style = AingType.type13Strong, color = c.accent, maxLines = 1)
            }
        }
        if (onClick != null) RowChevron()
    }
}

/**
 * 토스트(C21): 떠 있는 작은 유리(안드로이드 = 불투명 surface + 테 · 위 빛) 알약 · 최소 44 · 좌우 16 · 기호 17 · 15/500 label
 * · 동작 15/600 accent · 그림자 없음 · 두 줄까지(두 줄이면 반지름 18). 자리 · 보이는 시간은 부르는 화면이 정한다(아래 · 탭 막대 위 12 · 3초).
 */
@Composable
fun Toast(
    text: String,
    modifier: Modifier = Modifier,
    icon: AppIcon? = null,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
    /** 기호 색(아이폰 AingToast symbolTint) — 오류 줄은 danger. 기본 label2. */
    iconTint: Color? = null,
    /** 동작 단추에 거는 수식자(시험 꼬리표 자리). */
    actionModifier: Modifier = Modifier,
    /** 그려진 글 배치(줄 수로 보이는 시간을 정하는 화면 — 확성기 배너 결과 한 줄 · SPEC §2-3 '두 줄이면 4초'). */
    onTextLayout: ((androidx.compose.ui.text.TextLayoutResult) -> Unit)? = null,
) {
    val c = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.radiusBand)
    Row(
        modifier
            .heightIn(min = AingDimens.minimumTarget)
            .clip(shape)
            .background(c.surface, shape)
            .glassEdge(shape)
            .padding(start = 16.dp, end = if (actionLabel != null) 6.dp else 16.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (icon != null) AingIcon(icon, contentDescription = null, size = 17.dp, tint = iconTint ?: c.label2)
        Text(text, style = AingType.type15, color = c.label, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false), onTextLayout = onTextLayout)
        if (actionLabel != null && onAction != null) {
            AingButton(actionLabel, onAction, actionModifier, kind = ButtonKind.Plain, size = ButtonSize.Md, maxLines = 1)
        }
    }
}

// ---------------------------------------------------------------- C23 세그먼트

/**
 * 세그먼트(C23 `SegmentedPicker`): 최소 높이 36 · 길 알약 `surface` + `stroke` · 안쪽 2 · 고른 칸 = `tabPill` 알약 + 위 빛(탭 막대 고름과 같은 결) ·
 * 글 고름 `type13` 600 `accent` / 안 고름 `type13` 500 `label2` · 칸 같은 폭. 칸마다 `Role.Tab` + selected.
 * [optionModifier] 는 칸마다 시험 꼬리표를 거는 자리.
 */
@Composable
fun <T> SegmentedPicker(
    options: List<Pair<T, String>>,
    selection: T,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    optionModifier: (T) -> Modifier = { Modifier },
    /** 〔3단계 · 인계 stage3-4-1211 §1-2〕 큰 꼴: 높이 40 · 안쪽 3 · 칸 사이 2 · 글 14(고름 600 accent / 안 고름 500 label2). 순위 판 고르기. */
    large: Boolean = false,
) {
    val c = AingTheme.colors
    val pill = CircleShape
    val textStyle = if (large) AingType.type15.copy(fontSize = 14.sp, lineHeight = 18.sp) else AingType.type13
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = if (large) 40.dp else 36.dp)
            .clip(pill)
            .background(c.surface, pill)
            .border(AingDimens.hairline, c.stroke, pill)
            .padding(if (large) 3.dp else 2.dp)
            .alpha(if (enabled) 1f else 0.5f),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (large) 2.dp else 0.dp),
    ) {
        for ((value, title) in options) {
            val selected = value == selection
            val (source, pressed) = rememberPress()
            Box(
                optionModifier(value)
                    .weight(1f)
                    .heightIn(min = if (large) 34.dp else 32.dp)
                    .clip(pill)
                    .then(
                        if (selected) Modifier.background(c.tabPill, pill)
                            .border(AingDimens.hairline, Brush.verticalGradient(0f to c.highlight, 0.22f to Color.Transparent), pill)
                        else Modifier,
                    )
                    .clickable(interactionSource = source, indication = null, enabled = enabled, role = Role.Tab) { if (!selected) onSelect(value) }
                    .semantics { this.selected = selected }
                    .alpha(if (pressed) 0.75f else 1f)
                    .padding(horizontal = 10.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    title,
                    style = textStyle.copy(fontWeight = if (selected) androidx.compose.ui.text.font.FontWeight.SemiBold else androidx.compose.ui.text.font.FontWeight.Medium),
                    color = if (selected) c.accent else c.label2,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}
