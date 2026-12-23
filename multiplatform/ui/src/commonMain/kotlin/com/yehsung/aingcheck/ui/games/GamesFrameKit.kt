// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 c52724b9 GamesResultOverlay.swift · GamesComponents.swift) · stage3-4-1211.md §2-3 · §2-4
// 〔새 디자인 4단계 · B14〕 게임 안쪽 공용 부품 — 선수 띠 · 차례 시계 글자 · 결과 덮개(접기 · 알약) · 순위 줄 · 루비 증감 · 아래 단추 줄 · 대국 머리 글.
// 글 · 루비 값 · 다시 하기 흐름은 게임마다 지금 그대로 넘겨받는다(이 파일은 모양만 정한다). 두 모드 구성 하나(#r_HxsSbcUerv2o — 색만 다르다).
package com.yehsung.aingcheck.ui.games

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.games.gomoku.BoardRuby
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

/**
 * 새 게임 화면 모양(새 디자인 4단계)을 쓰는가 — **폰 앱 셸만 true** 를 준다. Windows 게임 창(v1 동결)은 같은 화면을 옛 모양 그대로 그린다
 * (메시지 isPhone 과 같은 가름 — 옛 기준 그림이 그대로 돌아 Windows 길을 지킨다).
 */
val LocalGamesPhoneDesign = staticCompositionLocalOf { false }

/**
 * 〔판 15 · 게임 끄고 켜기 — 상시 규칙 #r_YBPkONiO6CrC〕 이 화면의 게임이 서버에서 쉬는 중이면 참 — 끝난 판의 [다시] · 새 판 단추를 숨긴다
 * (돌던 판은 끝까지 · [로비로]는 그대로). 게임 화면 입구([GamesNewRoundsGate])가 준다. 아이폰 환경값 `gamesNewRoundsOff` 와 같은 뜻.
 */
val LocalGamesNewRoundsOff = compositionLocalOf { false }

/** 〔판 15 · 게임 스위치〕 게임 화면 입구: [off] 면 안쪽의 [다시] 단추가 숨는다. */
@Composable
fun GamesNewRoundsGate(off: Boolean, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalGamesNewRoundsOff provides off, content = content)
}

/** 결과 덮개 · 단추 줄 공통 글(아이폰 `GamesResultText`). 게임마다 다른 제목 · 까닭 · [다시] 글은 각 게임 문구 그대로. */
object GamesResultText {
    const val fold = "결과 접기"
    const val foldHint = "판을 볼 수 있게 결과를 아래로 접어요"
    const val expandHint = "결과를 다시 펼쳐요"
    const val backToLobby = "로비로"
    fun rubyAccessibility(text: String): String = "루비 $text"
}

/** 결과 갈래 — 제목 색(이김 accent)과 표정(짐 = 시무룩)을 가른다. */
enum class GamesResultTone { Won, Lost, Draw }

/** 시험 꼬리표. */
object GamesFrameTags {
    const val PLAYER_BAND = "games-player-band"
    const val TURN_CLOCK = "games-turn-clock"
    const val RESULT_CARD = "games-result-card"
    const val RESULT_PILL = "games-result-pill"
    const val RESULT_FOLD = "games-result-fold"
    const val RESULT_RUBY = "games-result-ruby"
    const val BOTTOM_BAR = "games-bottom-bar"
    const val LOBBY = "games-result-lobby"
    const val AGAIN = "games-result-again"
}

/** 결과 덮개 치수(아이폰 `GamesResultOverlayMetrics`). */
object GamesResultMetrics {
    val portrait = 56.dp
    val maxWidth = 320.dp
    val wideMaxWidth = 560.dp
    val wideHeaderWidth = 190.dp
    val foldCircle = 30.dp
    val inset = 12.dp
}

/** 선수 띠 치수 — Band 52 · 얼굴 32 · 차례 테 1.5. */
object GamesPlayerBandMetrics {
    val face = 32.dp
    val minHeight = 52.dp
    val turnLine = 1.5.dp
}

// MARK: - 선수 띠

/**
 * 〔새 디자인 4단계 · SCREENS §8 선수 카드〕 Band 52 · 모서리 18 · surface: 얼굴 32(판 위라 캐릭터) · 이름(type15 600) + 상태 한 줄 type12 ·
 * 오른쪽 꼬리(차례 시계 · 상대가 방금 한 말 · AI 생각 중). 차례인 쪽만 1.5 accentLine 테 — 옛 초록 2 테(초록은 '근무 중' 뜻만 — U-04).
 * 상태 글은 label2 면 보통 굵기(type12 500), 그 밖(차례 · 경고)은 600.
 */
@Composable
fun GamesPlayerBand(
    isTurn: Boolean,
    status: Pair<String, Color>?,
    modifier: Modifier = Modifier,
    face: @Composable () -> Unit,
    name: @Composable () -> Unit,
    trailing: @Composable RowScope.() -> Unit = {},
) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.radiusBand)
    Row(
        modifier.testTag(GamesFrameTags.PLAYER_BAND).fillMaxWidth().heightIn(min = GamesPlayerBandMetrics.minHeight)
            .background(colors.surface, shape)
            .border(if (isTurn) GamesPlayerBandMetrics.turnLine else AingDimens.hairline, if (isTurn) colors.accentLine else colors.stroke, shape)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(GamesPlayerBandMetrics.face), contentAlignment = Alignment.Center) { face() }
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            name()
            status?.let { (text, tint) ->
                // 상태 줄 숫자는 고정폭(돌 수 · 자동 n/3 이 바뀌어도 글이 흔들리지 않는다).
                Text(text, style = (if (tint == colors.label2) AingType.type12Regular else AingType.type12).copy(fontFeatureSettings = "tnum"), color = tint)
            }
        }
        trailing()
    }
}

/**
 * 차례 시계 글자(type17 500 고정폭 — SCREENS §8): 내 차례 accent · 10초 이하 danger · 남의 차례 label.
 * [expired] 색이 있으면 0초에 그 색(관전 — 마감이 지난 남의 판은 자동 착수 **대기**지 패배가 아니다).
 */
@Composable
fun GamesTurnClockText(seconds: Double, text: String, accessibility: String, isMine: Boolean, modifier: Modifier = Modifier, expired: Color? = null) {
    val colors = AingTheme.colors
    val tint = when {
        seconds <= 0 && expired != null -> expired
        seconds <= 10 -> colors.danger
        isMine -> colors.accent
        else -> colors.label
    }
    Text(
        text, style = AingType.type17Num.copy(fontFeatureSettings = "tnum"), color = tint, maxLines = 1,
        modifier = modifier.testTag(GamesFrameTags.TURN_CLOCK).clearAndSetSemantics { contentDescription = accessibility },
    )
}

// MARK: - 대국 머리 글

/** 대국 머리 가운데(아이폰 `GamesNavTitle`): 이름 type15 600 + 부제 type12 label2(판돈 · 관전 n — 부르는 쪽이 넣는다). */
@Composable
fun GamesNavTitle(title: String, modifier: Modifier = Modifier, subtitle: (@Composable RowScope.() -> Unit)? = null) {
    val colors = AingTheme.colors
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, style = AingType.type15Strong, color = colors.label, maxLines = 1, modifier = Modifier.semantics { heading() })
        if (subtitle != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically, content = subtitle)
        }
    }
}

/**
 * 〔새 디자인 4단계 · §8 대국 머리〕 판 화면 머리줄 — 하위 화면 머리(C12)와 같은 자리(최소 52 · 왼쪽 뒤로 원 단추 44)에
 * 가운데 [GamesNavTitle](이름 type15 600 + 부제 type12 label2 — 판돈 · 관전 n) · 오른쪽 [trailing](책 → 규칙 시트 · ⋯ 신고 · 차단).
 */
@Composable
fun GamesMatchHeaderBar(
    title: String,
    onBack: (() -> Unit)?,
    modifier: Modifier = Modifier,
    subtitle: (@Composable RowScope.() -> Unit)? = null,
    trailing: (@Composable RowScope.() -> Unit)? = null,
) {
    Box(modifier.fillMaxWidth().heightIn(min = 52.dp).padding(top = 4.dp).padding(horizontal = 8.dp)) {
        if (onBack != null) {
            com.yehsung.aingcheck.ui.components.kit.GlassIconButton(AppIcon.ChevronLeft, "뒤로", onBack, modifier = Modifier.align(Alignment.CenterStart))
        }
        GamesNavTitle(title, Modifier.align(Alignment.Center).padding(horizontal = AingDimens.minimumTarget * 2 + AingDimens.space2), subtitle)
        if (trailing != null) Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically, content = trailing)
    }
}

// MARK: - 결과 덮개

/**
 * 판 위 결과 덮개(아이폰 `GamesResultOverlay`). 판 칸 위에 `Box(Modifier.matchParentSize())` 로 얹는다 — 판이 뒤로 비친다(떠 있는 유리).
 * 접으면 판 아래쪽에 작은 알약(제목 · 루비 · ⌃ — 누름 44)만 남아 마지막 수가 보인다. 알약을 누르면 다시 펼친다.
 * [ruby] = (증감 값 · 화면 글자) — null 이면 루비 칸 없음(AI 판 · 판돈 0 — DU-04). [foldable] 이 거짓이면 접기 없이 카드만(큐브 — 판이 가로뿐).
 * [wide] = 가로 판(마작) — 머리 열 190 + 오른쪽 [extra](순위 줄 넷) · 최대 폭 560.
 */
@Composable
fun GamesResultOverlay(
    title: String,
    tone: GamesResultTone,
    reason: String?,
    ruby: Pair<Long, String>?,
    folded: Boolean,
    onFoldedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    highlight: String? = null,
    note: String? = null,
    foldable: Boolean = true,
    wide: Boolean = false,
    portrait: @Composable () -> Unit,
    extra: (@Composable () -> Unit)? = null,
) {
    if (!foldable) {
        ResultCard(title, tone, reason, ruby, highlight, note, foldable = false, wide = wide, onFold = {}, portrait = portrait, extra = extra, modifier = modifier)
        return
    }
    Box(modifier.fillMaxSize().padding(GamesResultMetrics.inset), contentAlignment = if (folded) Alignment.BottomCenter else Alignment.Center) {
        if (folded) {
            ResultPill(title, tone, ruby) { onFoldedChange(false) }
        } else {
            ResultCard(title, tone, reason, ruby, highlight, note, foldable = true, wide = wide, onFold = { onFoldedChange(true) }, portrait = portrait, extra = extra)
        }
    }
}

@Composable
private fun titleTint(tone: GamesResultTone): Color = if (tone == GamesResultTone.Won) AingTheme.colors.accent else AingTheme.colors.label

@Composable
private fun ResultCard(
    title: String,
    tone: GamesResultTone,
    reason: String?,
    ruby: Pair<Long, String>?,
    highlight: String?,
    note: String?,
    foldable: Boolean,
    wide: Boolean,
    onFold: () -> Unit,
    portrait: @Composable () -> Unit,
    extra: (@Composable () -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.radiusCard)
    Box(
        modifier.testTag(GamesFrameTags.RESULT_CARD).widthIn(max = if (wide) GamesResultMetrics.wideMaxWidth else GamesResultMetrics.maxWidth)
            .background(colors.surface, shape).glassEdge(shape),
    ) {
        val header: @Composable () -> Unit = { ResultHeader(title, tone, reason, ruby, highlight, note, portrait) }
        if (wide) {
            Row(Modifier.padding(horizontal = 20.dp, vertical = 18.dp), horizontalArrangement = Arrangement.spacedBy(20.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(GamesResultMetrics.wideHeaderWidth)) { header() }
                // 오른쪽 위 접기(⌄ 30 + 여백)가 첫 줄 루비를 덮지 않게 뒤 30 을 비운다.
                Box(Modifier.weight(1f).padding(end = if (foldable) 30.dp else 0.dp)) { extra?.invoke() }
            }
        } else {
            Column(Modifier.padding(horizontal = 20.dp, vertical = 18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                header()
                extra?.invoke()
            }
        }
        if (foldable) {
            Box(Modifier.align(Alignment.TopEnd).padding(10.dp)) {
                GlassCircleButton(AppIcon.ExpandMore, GamesResultText.fold, GamesFrameTags.RESULT_FOLD, onFold, hint = GamesResultText.foldHint)
            }
        }
    }
}

@Composable
private fun ResultHeader(
    title: String,
    tone: GamesResultTone,
    reason: String?,
    ruby: Pair<Long, String>?,
    highlight: String?,
    note: String?,
    portrait: @Composable () -> Unit,
) {
    val colors = AingTheme.colors
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.size(GamesResultMetrics.portrait), contentAlignment = Alignment.Center) { portrait() }
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = AingType.type26, color = titleTint(tone), textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
            reason?.let { Text(it, style = AingType.type13, color = colors.label2, textAlign = TextAlign.Center) }
            highlight?.let { Text(it, style = AingType.type15Strong.copy(fontFeatureSettings = "tnum"), color = colors.label, textAlign = TextAlign.Center) }
        }
        ruby?.let { (delta, text) -> GamesResultRubyDelta(delta, text, iconSize = 20.dp, big = true) }
        note?.let { Text(it, style = AingType.type12Regular, color = colors.label2, textAlign = TextAlign.Center) }
    }
}

@Composable
private fun ResultPill(title: String, tone: GamesResultTone, ruby: Pair<Long, String>?, onExpand: () -> Unit) {
    val colors = AingTheme.colors
    Row(
        Modifier.testTag(GamesFrameTags.RESULT_PILL).heightIn(min = AingDimens.minimumTarget)
            .background(colors.surface, CircleShape).glassEdge(CircleShape)
            .clickable(role = Role.Button, onClickLabel = GamesResultText.expandHint, onClick = onExpand)
            .clearAndSetSemantics {
                contentDescription = title
                role = Role.Button
                onClick(GamesResultText.expandHint) { onExpand(); true }
            }
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = AingType.type15Strong, color = titleTint(tone), maxLines = 1, overflow = TextOverflow.Ellipsis)
        ruby?.let { (delta, text) -> GamesResultRubyDelta(delta, text, iconSize = 16.dp, big = false) }
        AingIcon(AppIcon.ExpandLess, contentDescription = null, size = 18.dp, tint = colors.label2)
    }
}

/**
 * 보이는 원 30(fill · 기호 13 label2) · 누르는 자리 44 — 배치는 30 으로 잡아 둘레 줄 높이를 늘리지 않고, 누르는 자리만 바깥으로 7씩 넓힌다
 * (확성기 띠의 ✕ 원과 같은 꼴).
 */
@Composable
fun GlassCircleButton(icon: AppIcon, label: String, tag: String, onClick: () -> Unit, hint: String? = null, visible: Dp = GamesResultMetrics.foldCircle) {
    val colors = AingTheme.colors
    Box(
        Modifier
            .size(visible)
            .layout { measurable, constraints ->
                val touch = AingDimens.minimumTarget.roundToPx()
                val placeable = measurable.measure(Constraints.fixed(touch, touch))
                val shown = visible.roundToPx()
                layout(shown, shown) { placeable.place((shown - touch) / 2, (shown - touch) / 2) }
            }
            .testTag(tag)
            .clickable(role = Role.Button, onClickLabel = hint, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(visible).background(colors.fill, CircleShape), contentAlignment = Alignment.Center) {
            AingIcon(icon, contentDescription = null, size = 18.dp, tint = colors.label2)
        }
    }
}

/** 루비 증감 — 얻으면 accent · 잃으면 label2(빨강 없음 — 진 것은 제목이 말한다) · 비기면 label. 보석은 잃으면 50%. */
@Composable
fun GamesResultRubyDelta(delta: Long, text: String, modifier: Modifier = Modifier, iconSize: Dp = 20.dp, big: Boolean = true) {
    val colors = AingTheme.colors
    Row(
        modifier.testTag(GamesFrameTags.RESULT_RUBY).clearAndSetSemantics { contentDescription = GamesResultText.rubyAccessibility(text) },
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BoardRuby(iconSize, Modifier.alpha(if (delta < 0) 0.5f else 1f))
        Text(
            text,
            style = (if (big) AingType.type17 else AingType.type15Strong).copy(fontFeatureSettings = "tnum"),
            color = when {
                delta > 0 -> colors.accent
                delta < 0 -> colors.label2
                else -> colors.label
            },
            maxLines = 1,
        )
    }
}

/**
 * 여럿 게임 결과 덮개의 순위 줄 하나(아이폰 `GamesResultRankLine` — 등수 type15 600(1등 accent) · 얼굴 28 · 이름 type15 600 · 점수 type12 ·
 * 루비 증감 · 이름 옆 위험 딱지). 키 44 · 내 줄은 mineHighlight(모서리 18).
 */
@Composable
fun GamesResultRankLine(
    rank: String,
    isTop: Boolean,
    name: String,
    detail: String?,
    isMine: Boolean,
    ruby: Pair<Long, String>?,
    modifier: Modifier = Modifier,
    chip: String? = null,
    face: @Composable () -> Unit,
) {
    val colors = AingTheme.colors
    Row(
        modifier.fillMaxWidth().heightIn(min = 44.dp)
            .background(if (isMine) colors.mineHighlight else Color.Transparent, RoundedCornerShape(AingDimens.radiusBand))
            .padding(horizontal = 10.dp)
            .semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(rank, style = AingType.type15Strong.copy(fontFeatureSettings = "tnum"), color = if (isTop) colors.accent else colors.label3Text, modifier = Modifier.widthIn(min = 28.dp))
        Box(Modifier.size(28.dp), contentAlignment = Alignment.Center) { face() }
        Column(Modifier.weight(1f)) {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(name, style = AingType.type15Strong, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                chip?.let {
                    Text(it, style = AingType.type12, color = colors.danger, maxLines = 1,
                        modifier = Modifier.background(colors.dangerTint, CircleShape).padding(horizontal = 6.dp, vertical = 1.dp))
                }
            }
            detail?.let { Text(it, style = AingType.type12Regular.copy(fontFeatureSettings = "tnum"), color = colors.label2, maxLines = 1) }
        }
        Spacer(Modifier.width(4.dp))
        ruby?.let { (delta, text) -> GamesResultRubyDelta(delta, text, iconSize = 14.dp, big = false) }
    }
}

// MARK: - 아래 단추 줄

/**
 * 게임 화면 아래 고정 막대(대국 중 [기권] 줄 · 끝나면 [로비로][다시] 줄 — SCREENS §8 아래 단추 줄은 **같은 자리**).
 * 화면 바탕을 깔아 스크롤한 판이 단추 밑으로 비치지 않게 한다. 안쪽 = 옆 여백 · 위 10 · 아래 8. 테 없음.
 */
@Composable
fun GamesBottomBar(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Box(
        modifier.testTag(GamesFrameTags.BOTTOM_BAR).fillMaxWidth().background(AingTheme.colors.background)
            .padding(horizontal = AingDimens.sideMargin).padding(top = 10.dp, bottom = 8.dp),
    ) { content() }
}

/**
 * 끝난 판 단추 줄 — [로비로 회색 50][다시 주 50]. 긴 [다시] 글은 제 폭을 갖고 [로비로]가 남은 폭을 채운다(반반이면 두 줄로 꺾였다 — 비평 26).
 * 한 줄에 안 들어가면 위아래로([다시]가 위). [againTitle] 이 null 이면(다시 하기가 없는 판) [로비로]만.
 */
@Composable
fun GamesResultActions(
    againTitle: String?,
    onLobby: () -> Unit,
    modifier: Modifier = Modifier,
    againIcon: AppIcon? = AppIcon.Refresh,
    againEnabled: Boolean = true,
    lobbyTitle: String = GamesResultText.backToLobby,
    lobbyTag: String = GamesFrameTags.LOBBY,
    againTag: String = GamesFrameTags.AGAIN,
    onAgain: () -> Unit = {},
) {
    val lobby: @Composable (Modifier) -> Unit = { m ->
        AingButton(lobbyTitle, onLobby, m.testTag(lobbyTag), kind = ButtonKind.Secondary, size = ButtonSize.Lg, fillsWidth = true, maxLines = 1)
    }
    // 〔판 15 · 게임 스위치〕 쉬는 중인 게임은 [다시] 없이 [로비로]만.
    if (againTitle == null || LocalGamesNewRoundsOff.current) {
        lobby(modifier.fillMaxWidth())
        return
    }
    val again: @Composable (Modifier, Boolean) -> Unit = { m, fills ->
        AingButton(againTitle, onAgain, m, kind = ButtonKind.Primary, size = ButtonSize.Lg, fillsWidth = fills, enabled = againEnabled, icon = againIcon, maxLines = 1)
    }
    SubcomposeLayout(modifier.fillMaxWidth()) { constraints ->
        val gap = 10.dp.roundToPx()
        val width = constraints.maxWidth
        val probe = subcompose("probe") { again(Modifier.clearAndSetSemantics { }, false) }.first().measure(Constraints())
        if (probe.width + gap + MIN_LOBBY.roundToPx() <= width) {
            val shown = subcompose("again") { again(Modifier.testTag(againTag), false) }.first().measure(Constraints())
            val left = subcompose("lobby") { lobby(Modifier) }.first().measure(Constraints.fixedWidth(width - shown.width - gap))
            val height = maxOf(left.height, shown.height)
            layout(width, height) {
                left.place(0, (height - left.height) / 2)
                shown.place(left.width + gap, (height - shown.height) / 2)
            }
        } else {
            val top = subcompose("again") { again(Modifier.testTag(againTag), true) }.first().measure(Constraints.fixedWidth(width))
            val bottom = subcompose("lobby") { lobby(Modifier) }.first().measure(Constraints.fixedWidth(width))
            layout(width, top.height + gap + bottom.height) {
                top.place(0, 0)
                bottom.place(0, top.height + gap)
            }
        }
    }
}

/** 한 줄에 둘 때 [로비로]가 가질 최소 폭(이보다 좁으면 위아래로). */
private val MIN_LOBBY = 112.dp
