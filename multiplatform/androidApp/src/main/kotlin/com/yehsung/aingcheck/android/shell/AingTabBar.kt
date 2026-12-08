// 원본: Sources/CheckMobileKit/App/MobileRootView.swift @ 39199b0 (MobileTabsView — 탭 다섯 · .badge · meLabel)
// 원본: Sources/CheckMobileShared/AingRoute.swift @ 39199b0 (AingTab.systemImage) · Sources/CheckMobileKit/Components/CharacterTabIcon.swift
// 원본: Sources/CheckMobileKit/Now/NowStore.swift @ 39199b0 (displayedCharacterID · displayedMood — 나 탭 얼굴)
//
// 셸 탭 막대 — 12-08 새 디자인 C13(떠 있는 캡슐). M3 NavigationBar 를 쓰지 않는다(받침 알약 · 80dp 높이가 시안과 다르고, 배지 자리를 직접 잡는다).
//  · 모양: 좌우 16 · 바닥 max(26, 내비 인셋 + 8) · 높이 64 · 안쪽 4 · 캡슐 · 1차 흐림 없이 불투명 tabBar(= surface) + 테 · 위 빛. 그림자 없음.
//  · 기호: SF Symbols 이름 → Material Symbols(SfSymbols 표). 안 고름 = 선꼴(clock · trophy · gamecontroller …), 고름 = 채움꼴(.fill).
//    '나' 탭은 착용 캐릭터 초상(CharacterTabIcon — 대표-12 ①: 근무 중만 민트 링 · 고르면 라벤더 링), 그림이 없으면 사람 기호로 접는다.
//  · 색: 고른 칸 = tabPill 알약 + 위 빛 · 기호 · 이름 accent(이름 type10Selected). 안 고른 칸 = tabInkOff 를 막대 면에 겹친 불투명 값(type10).
//    라벤더는 '선택'만 뜻한다(ShellTabColorsTest).
//  · 배지: C07 강조 칠 숫자를 기호 **오른쪽 위**에 얹는다(둘레 2 링 = 막대 면 색) — 기호를 대신하지 않는다. 0 이면 없다.
//  · 셸(AingShell)이 막대를 화면 위에 얹고(Scaffold bottomBar 아님) 아래 가장자리 페이드(ShellTabBarFade)를 깐다. 키보드가 뜨면 숨긴다.
package com.yehsung.aingcheck.android.shell

import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.core.stores.now.NowMyCard
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.AvatarFraming
import com.yehsung.aingcheck.ui.components.CharacterTabIcon
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.icons.SfSymbols
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.components.TabFaceRing
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.draw.clip
import androidx.compose.runtime.getValue
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.border
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.PaddingValues

/** 탭 기호(iOS AingTab.systemImage 그대로 — SF 이름 → Material Symbols 채움 짝). */
object ShellTabIcons {
    /** iOS AingTab.systemImage(고른 탭 = 채움꼴). [selected] 가 거짓이면 선꼴(C13 — 선(기본) · 채움(고름) 한 규칙). */
    fun systemImage(tab: AingTab, selected: Boolean = true): String = when (tab) {
        AingTab.NOW -> "clock"
        AingTab.MESSAGES -> "bubble.left.and.bubble.right"
        AingTab.RANKINGS -> "trophy"
        AingTab.GAMES -> "gamecontroller"
        AingTab.ME -> "person.crop.circle"
    } + if (selected) ".fill" else ""

    /** 대응표(SfSymbols)에 없으면 시험이 빨개진다 — 여기서 대신 그리지 않는다. */
    fun icon(tab: AingTab, selected: Boolean = true): AppIcon =
        requireNotNull(SfSymbols.toAppIcon[systemImage(tab, selected)]) { "SF ${systemImage(tab, selected)} 대응 없음" }
}

/**
 * '나' 탭 얼굴(착용 캐릭터 초상 + 표정). [art] 가 null 이면 사람 기호로 접는다(iOS meLabel).
 * [characterID] 는 아바타 틀([AvatarFraming.of] — 케이크 둘만 몸을 아잉 크기로 되돌린다, iOS CharacterTabIcon)을 고르는 데만 쓴다. null = 아잉.
 */
data class MeTabFace(val art: ImageBitmap?, val mood: CharacterMood, val characterID: String? = null)

/**
 * '나' 탭 얼굴 규칙(iOS NowStore.displayedCharacterID · displayedMood). **새 서버 호출 없음**.
 *  - 캐릭터: 나 탭이 알아 온 착용값 → 위젯 스냅숏의 지난 값 → 둘 다 없으면 null(= 기본 아잉).
 *  - 표정: 지금 탭 내 카드(근무 중 · 끊김 · 안 함) → 스냅숏 상태 → 모르면 링 없는 기본 얼굴(Plain).
 */
object ShellTabFace {
    data class Face(val characterID: String?, val mood: CharacterMood)

    fun of(
        equippedLoaded: Boolean,
        equippedCharacterID: String?,
        snapshotCharacterID: String?,
        nowCard: NowMyCard?,
        snapshotMood: CharacterMood?,
    ): Face {
        val id = (if (equippedLoaded) equippedCharacterID else null) ?: snapshotCharacterID
        val mood = when {
            nowCard != null -> if (nowCard.isWorking) (if (nowCard.isStale) CharacterMood.Lost else CharacterMood.Working) else CharacterMood.Off
            snapshotMood != null -> snapshotMood
            else -> CharacterMood.Plain
        }
        return Face(id, mood)
    }
}

/** 시험 태그(기기 시험 · 셸 시험이 쓰는 이름 — 바꾸지 않는다). */
object ShellTabTags {
    const val BAR = "tab-bar"
    fun tab(tab: AingTab) = "tab:${tab.name.lowercase()}"
    fun badge(tab: AingTab) = "tab-badge:${tab.name.lowercase()}"
    fun icon(tab: AingTab) = "tab-icon:${tab.name.lowercase()}"
}

/**
 * 탭 막대 치수(C13 — 새 디자인 떠 있는 캡슐). 막대는 화면 아래에 떠 있고 내용은 그 뒤로 지나간다(아래 페이드 96).
 * 막대 아래 끝 = max(26, 내비 인셋 + 8)(3버튼 내비 약 48dp 와 안 겹치게). 탭 첫 화면 목록 끝 여백 = 64 + 막대 바닥 거리 + 24.
 */
object ShellTabMetrics {
    val barHeight = 64.dp
    val barSide = 16.dp
    val barInner = 4.dp
    val iconBox = 28.dp
    val symbolSize = 25.dp
    val labelGap = 3.dp
    val badgeHeight = 18.dp
    /** 배지 링(막대 면 색) 두께. */
    val badgeRing = 2.dp
    /** 배지 왼쪽 끝 = 기호 칸 왼쪽에서 16dp(가운데보다 2dp 오른쪽) — 숫자가 늘면 오른쪽으로 자란다. 위로 5dp 올린다. */
    val badgeX = 16.dp
    val badgeY = (-5).dp
    val fadeHeight = 96.dp
    private val bottomMin = 26.dp
    private val navGap = 8.dp
    private val listTail = 24.dp

    /** 막대 아래 끝과 화면 아래 끝 사이. */
    fun bottomGap(navInset: Dp): Dp = maxOf(bottomMin, navInset + navGap)

    /** 화면 아래에서 막대 위 끝까지(막대가 차지하는 자리). 아직 목록 여백으로 옮기지 않은 화면은 이만큼 비우고 그린다. */
    fun reserved(navInset: Dp): Dp = barHeight + bottomGap(navInset)

    /** 탭 첫 화면 목록이 contentPadding 으로 받는 끝 여백(막대 자리 + 24). */
    fun contentBottom(navInset: Dp): Dp = reserved(navInset) + listTail
}

/**
 * 셸 여백 규칙(C13 떠 있는 막대). [padding] = Scaffold 가 준 여백(위 막대 · 상태 바 · 내비 인셋 — bottomBar 없음).
 *  - [bars]: 화면이 입는 여백. 막대가 보이면 아래 = 막대 자리(64 + 바닥 거리) — 아직 목록을 막대 뒤로 옮기지 않은 화면이 막대에 가리지 않게.
 *  - [contentBottom]: 막대 뒤로 지나가는 목록(ShellTabBarRules.scrollsBehindTabBar)의 contentPadding 끝 여백(막대 자리 + 24 · 숨으면 인셋 + 24).
 */
object ShellTabBarLayout {
    fun bars(padding: PaddingValues, direction: LayoutDirection, navInset: Dp, showTabBar: Boolean): PaddingValues = PaddingValues(
        start = padding.calculateStartPadding(direction),
        top = padding.calculateTopPadding(),
        end = padding.calculateEndPadding(direction),
        bottom = if (showTabBar) ShellTabMetrics.reserved(navInset) else padding.calculateBottomPadding(),
    )

    fun contentBottom(padding: PaddingValues, navInset: Dp, showTabBar: Boolean): Dp =
        if (showTabBar) ShellTabMetrics.contentBottom(navInset) else padding.calculateBottomPadding() + 24.dp
}

/** 아래 가장자리 페이드(C13): 높이 96 · 바탕색 0 → 55%(40%) → 94%(74%) → 100%. 손은 받지 않는다. */
@Composable
fun ShellTabBarFade(modifier: Modifier = Modifier) {
    val bg = AingTheme.colors.background
    Box(
        modifier.fillMaxWidth().height(ShellTabMetrics.fadeHeight).background(
            Brush.verticalGradient(
                0f to bg.copy(alpha = 0f),
                0.40f to bg.copy(alpha = 0.55f),
                0.74f to bg.copy(alpha = 0.94f),
                1f to bg,
            ),
        ),
    )
}

/**
 * @param selected 고른 탭인지(셸이 내비게이션 계층으로 판정).
 * @param badge 탭 배지 수(0 이면 없음).
 * @param meFace '나' 탭 얼굴. null 이면 사람 기호.
 */
@Composable
fun AingTabBar(
    selected: (AingTab) -> Boolean,
    badge: (AingTab) -> Int,
    meFace: MeTabFace?,
    onSelect: (AingTab) -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = AingTheme.colors
    val navInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val shape = CircleShape
    Row(
        modifier
            .fillMaxWidth()
            .padding(start = ShellTabMetrics.barSide, end = ShellTabMetrics.barSide, bottom = ShellTabMetrics.bottomGap(navInset))
            .testTag(ShellTabTags.BAR)
            .height(ShellTabMetrics.barHeight)
            .clip(shape)
            .background(c.tabBar, shape)
            .glassEdge(shape)
            .padding(ShellTabMetrics.barInner)
            .selectableGroup(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingTab.entries.forEach { tab ->
            val isSelected = selected(tab)
            AingTabItem(
                tab = tab,
                selected = isSelected,
                badge = badge(tab),
                face = if (tab == AingTab.ME) meFace?.takeIf { it.art != null } else null,
                onClick = { onSelect(tab) },
                modifier = Modifier.weight(1f),
            )
        }
    }
}

/** 안 고른 탭 잉크(불투명 — tabInkOff 를 막대 면에 겹친 값). 막대는 1차 불투명이라 보이는 색이 같고, 픽셀 시험이 한 값으로 잰다. */
@Composable
@ReadOnlyComposable
fun shellTabInkOff(): Color = AingTheme.colors.let { it.tabInkOff.compositeOver(it.tabBar) }

@Composable
private fun AingTabItem(
    tab: AingTab,
    selected: Boolean,
    badge: Int,
    face: MeTabFace?,
    onClick: () -> Unit,
    modifier: Modifier,
) {
    val c = AingTheme.colors
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val ink = if (selected) c.accent else shellTabInkOff()
    val pill = CircleShape
    Column(
        modifier
            .fillMaxHeight()
            .clip(pill)
            .then(
                if (selected) {
                    Modifier.background(c.tabPill, pill).border(AingDimens.hairline, Brush.verticalGradient(0f to c.highlight, 0.22f to Color.Transparent), pill)
                } else {
                    Modifier
                },
            )
            .then(if (pressed) Modifier.background(c.pressedOverlay, pill) else Modifier)
            .selectable(selected = selected, onClick = onClick, role = Role.Tab, interactionSource = interaction, indication = null)
            .testTag(ShellTabTags.tab(tab)),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Box(Modifier.size(ShellTabMetrics.iconBox).testTag(ShellTabTags.icon(tab)), contentAlignment = Alignment.Center) {
            // 기호는 읽지 않는다 — 탭 이름(아래 글자)이 이 칸의 이름이다(얼굴 초상의 "내 캐릭터, 근무 중"도 탭 이름을 덮지 않게).
            if (face != null) {
                CharacterTabIcon(
                    face.art, face.mood, Modifier.clearAndSetSemantics {},
                    framing = AvatarFraming.of(face.characterID),
                    tabRing = TabFaceRing(selected),
                )
            } else {
                AingIcon(ShellTabIcons.icon(tab, selected), contentDescription = null, size = ShellTabMetrics.symbolSize, tint = ink)
            }
            if (badge > 0) TabBadge(badge, Modifier.align(Alignment.TopStart).offset(ShellTabMetrics.badgeX, ShellTabMetrics.badgeY).testTag(ShellTabTags.badge(tab)))
        }
        Spacer(Modifier.height(ShellTabMetrics.labelGap))
        Text(
            tab.title,
            color = ink,
            style = (if (selected) AingType.type10Selected else AingType.type10).copy(textAlign = TextAlign.Center),
            maxLines = 1,
        )
    }
}

/** 탭 배지(C07 — 강조 칠 + onBadge 숫자 · 최소 18 · 둘레 2 링 = 막대 면 색). 링 바깥 왼쪽 위가 [ShellTabMetrics.badgeX] 자리 · 숫자가 늘면 오른쪽으로 자란다. */
@Composable
private fun TabBadge(count: Int, modifier: Modifier) {
    val c = AingTheme.colors
    val shape = RoundedCornerShape(50)
    Box(
        modifier
            .background(c.badgeRing, shape)
            .padding(ShellTabMetrics.badgeRing)
            .defaultMinSize(minWidth = ShellTabMetrics.badgeHeight, minHeight = ShellTabMetrics.badgeHeight)
            .background(c.badge, shape)
            .padding(horizontal = 5.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            "$count",
            color = c.onBadge, // 배지(강조 칠) 위 숫자 — 밝은 흰 · 어두운 잉크. 셸은 색을 손으로 만들지 않는다(D5)
            style = AingType.type11.copy(textAlign = TextAlign.Center, fontFeatureSettings = "tnum"),
            maxLines = 1,
        )
    }
}
