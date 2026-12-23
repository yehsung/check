// 원본: Sources/CheckMobileKit/Games/GamesLobbyFrame.swift @ 4ec2b4415(아이폰 B11f 로비 틀 1) — 안드로이드 판 14 · 새 디자인 4단계
// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-2
//
// 게임 로비 틀 하나: 머리(뒤로 · 게임 이름 가운데 · 오른쪽 책 = 규칙 시트) → **게임 그림 띠** → 받은 신청 → 보낸 신청 → 대기방 → 연습 상대 → 상대 → 지금 대결 → 순위.
// 옛 로비는 게임마다 '전적 · 내 루비' 두 칸 요약 카드를 따로 두었다. 이제 그 자리는 모두 그림 띠다(같은 두 값을 그림 위 유리 딱지로).
// Windows 앱이 같이 쓰는 오목 · 체스 · 1:1 테트리스 로비는 [LocalGamesPhoneDesign] 이 참일 때만 이 틀을 쓴다(v1 동결).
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
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.format.TokenNumberFormatter
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.components.kit.AingChip
import com.yehsung.aingcheck.ui.components.kit.ChipStyle
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.components.rememberRubyArt
import com.yehsung.aingcheck.ui.games.gomoku.BoardPortrait
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubCatalog
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubEntryArt
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesSheet
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.components.kit.GroupRow
import com.yehsung.aingcheck.ui.components.kit.InsetGroup
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType
import androidx.compose.foundation.layout.offset
import androidx.compose.ui.draw.drawBehind
import com.yehsung.aingcheck.ui.games.gomoku.BoardAvatar
import com.yehsung.aingcheck.ui.games.minigame.kit.RankBadge
import com.yehsung.aingcheck.ui.games.minigame.kit.PersonAvatar
import com.yehsung.aingcheck.ui.games.minigame.kit.PersonName
import com.yehsung.aingcheck.ui.games.minigame.kit.rowSubtitleStyle
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.selected

/** 게임 그림 띠 치수. */
object GamesLobbyHeroMetrics {
    val height = 132.dp
    val chipInset = 12.dp
}

object GamesLobbyTags {
    const val HERO = "games-lobby-hero"
    const val HERO_RECORD = "games-lobby-hero-record"
    const val HERO_RUBY = "games-lobby-hero-ruby"
    const val LIVE_FACES = "games-lobby-live-faces"
    const val RANK_ROW = "games-rank-row"
    const val PRACTICE = "games-lobby-practice"
    const val INVITE_ROW = "games-lobby-invite-row"
    const val RULES_BOOK = "games-lobby-rules-book"
    const val RULES_SHEET = "games-lobby-rules-sheet"
}

object GamesLobbyText {
    fun rubyAccessibility(balance: Long): String = "내 루비 $balance"
}

/**
 * 로비 맨 위 게임 그림 띠: 모서리 24 · 높이 132 · 바탕 = 그 게임 칸 그림의 단색 바탕(backdrop) · 그림(정사각)은 오른쪽 끝에 높이만큼 —
 * 그림 바탕이 단색이라 띠 바탕과 이어진다. 왼쪽 아래 유리 딱지 = 내 전적 · 그 옆 내 루비(옛 요약 카드의 두 값 그대로 · 값이 없으면 그 딱지만 빠짐).
 */
@Composable
fun GamesLobbyHero(
    entryID: String, record: String?, ruby: Long?, modifier: Modifier = Modifier, recordAccessibility: String? = null,
    /** 루비 대신 서는 한 마디(윷놀이 '루비 없이 하는 게임' — 루비를 걸지 않는 게임 · 아이폰 GamesLobbyHero.note). null 이면 없음. */
    note: String? = null,
) {
    val shape = RoundedCornerShape(AingDimens.radiusCard)
    val entry = GamesHubCatalog.entry(entryID)
    Box(
        modifier.testTag(GamesLobbyTags.HERO).fillMaxWidth().height(GamesLobbyHeroMetrics.height).clip(shape)
            .background(Color(0xFF000000 or (entry?.backdrop ?: 0x1A1C26L))).glassEdge(shape),
    ) {
        if (entry != null) GamesHubEntryArt(entry, Modifier.align(Alignment.CenterEnd).size(GamesLobbyHeroMetrics.height).clearAndSetSemantics { })
        Row(
            Modifier.align(Alignment.BottomStart).padding(GamesLobbyHeroMetrics.chipInset),
            horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            if (record != null) {
                AingChip(record, Modifier.testTag(GamesLobbyTags.HERO_RECORD).clearAndSetSemantics { contentDescription = recordAccessibility ?: record }, style = ChipStyle.Overlay)
            }
            if (ruby != null) HeroRubyChip(ruby)
            if (note != null) AingChip(note, style = ChipStyle.Overlay)
        }
    }
}

/** 내 루비 딱지: 루비 14 + type12 흰 글 · glassChip 캡슐 + 흰 14% 머리카락 테 · 최소 24. */
@Composable
private fun HeroRubyChip(balance: Long) {
    Row(
        Modifier.testTag(GamesLobbyTags.HERO_RUBY).clearAndSetSemantics { contentDescription = GamesLobbyText.rubyAccessibility(balance) }
            .heightIn(min = 24.dp).clip(CircleShape).background(AingTheme.colors.glassChip)
            .border(AingDimens.hairline, Color.White.copy(alpha = 0.14f), CircleShape).padding(horizontal = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        RubyIcon(rememberRubyArt(14f), size = 14.dp)
        Text(TokenNumberFormatter.grouped(balance), style = AingType.type12.copy(fontFeatureSettings = "tnum"), color = Color.White, maxLines = 1)
    }
}

/** 큰 글자(접근성 크기) — 안드로이드 글자 배율 1.3 이상(다른 화면과 같은 문턱). */
@Composable
internal fun gamesLargeText(): Boolean = LocalDensity.current.fontScale >= 1.3f

/**
 * 받은 신청 한 줄: 얼굴 40 · 글 두 줄 · 오른쪽 작은 [거절][수락]. 큰 글자면 얼굴 → 글 → 단추 줄 위아래(옆에 두면 판돈 줄이 꺾이고 단추 글자가 낱글자로 꺾인다).
 * 단추 · 동작 · 막힘은 게임마다 넘긴다(이 부품은 자리만 정한다). 여럿이면 한 카드 안에 줄 + 머리카락 선(부르는 쪽).
 */
@Composable
fun GamesLobbyInviteRow(
    modifier: Modifier = Modifier,
    face: @Composable () -> Unit,
    texts: @Composable () -> Unit,
    buttons: @Composable RowScope.() -> Unit,
) {
    val m = modifier.testTag(GamesLobbyTags.INVITE_ROW).fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = AingDimens.cardPadding, vertical = 12.dp)
    if (gamesLargeText()) {
        Column(m, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            face()
            texts()
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), content = buttons)
        }
    } else {
        Row(m, horizontalArrangement = Arrangement.spacedBy(AingDimens.space3), verticalAlignment = Alignment.CenterVertically) {
            face()
            Box(Modifier.weight(1f)) { texts() }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically, content = buttons)
        }
    }
}

/**
 * 연습 상대 한 줄: 카드 하나 · 로봇 아잉 얼굴 40 · 제목 type15 600 · 설명 type13 label2 · ›. 못 하는 동안(판 · 신청)은 흐리고 › 없음.
 */
@Composable
fun GamesLobbyPracticeCard(
    title: String,
    subtitle: String,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    /** 누르면 무엇이 열리는지(화면 읽기 — 게임 문구 그대로). */
    hint: String? = null,
) {
    val colors = AingTheme.colors
    InsetGroup(modifier.testTag(GamesLobbyTags.PRACTICE)) {
        Row(
            Modifier.fillMaxWidth()
                .let { if (enabled) it.clickable(onClickLabel = hint, role = Role.Button, onClick = onClick) else it }
                .semantics(mergeDescendants = true) { }
                .heightIn(min = 64.dp).padding(horizontal = AingDimens.cardPadding, vertical = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(AingDimens.space3), verticalAlignment = Alignment.CenterVertically,
        ) {
            BoardPortrait("robot", CharacterMood.Plain, 40.dp, stoneIsBlack = null, modifier = Modifier.alpha(if (enabled) 1f else 0.5f), subject = null)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = AingType.type15Strong, color = if (enabled) colors.label else colors.label2)
                Text(subtitle, style = AingType.type13, color = colors.label2)
            }
            if (enabled) AingIcon(AppIcon.ChevronRight, contentDescription = null, size = 18.dp, tint = colors.label3)
        }
    }
}

/** 머리 오른쪽 책 단추(규칙 시트 열기). 화면 읽기 이름 = 게임의 '규칙' 글. */
@Composable
fun GamesRulesBookButton(label: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    if (LocalGamesPhoneDesign.current) {
        // 〔판 14 출시 전 R46 · C05 '게임 규칙(책) · 원 44'〕 폰은 동그란 유리 단추 + 기호 label(아이폰과 같다 — 전엔 보라 맨 기호).
        com.yehsung.aingcheck.ui.components.kit.GlassIconButton(AppIcon.MenuBook, label, onClick, modifier.testTag(GamesLobbyTags.RULES_BOOK))
        return
    }
    Box(
        modifier.testTag(GamesLobbyTags.RULES_BOOK).size(AingDimens.minimumTarget).clip(CircleShape)
            .clickable(onClickLabel = label, role = Role.Button, onClick = onClick).semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) { AingIcon(AppIcon.MenuBook, contentDescription = null, size = 22.dp, tint = AingTheme.colors.accent) }
}

/** 규칙 시트(머리 책 → 아래 시트). 번호 줄 목록 — 번호 원 22(accentTint 바탕 · accent 글) · 글 type15. 글은 게임 문구 그대로. */
@Composable
fun GamesRulesListSheet(title: String, lines: List<String>, onDismiss: () -> Unit, subtitle: String? = null) {
    val colors = AingTheme.colors
    GamesSheet(onDismiss) {
        GamesHeaderBar(title, subtitle = subtitle, onBack = onDismiss, backIcon = AppIcon.Close)
        Column(
            Modifier.testTag(GamesLobbyTags.RULES_SHEET).verticalScroll(rememberScrollState())
                .padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.space4),
        ) {
            InsetGroup {
                lines.forEachIndexed { index, line ->
                    GroupRow(
                        dividerInset = if (index == lines.size - 1) null else AingDimens.cardPadding + 22.dp + AingDimens.space3,
                        modifier = Modifier.semantics(mergeDescendants = true) { },
                    ) {
                        Box(Modifier.size(22.dp).clip(CircleShape).background(colors.accentTint).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
                            Text("${index + 1}", style = AingType.type12.copy(fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum"), color = colors.accent)
                        }
                        Text(line, style = AingType.type15, color = colors.label, modifier = Modifier.weight(1f))
                    }
                }
            }
            Spacer(Modifier.height(AingDimens.space6))
        }
    }
}

// MARK: 관전 줄 두 얼굴(§8)

/** '지금 대결 중' 줄의 한 사람 얼굴(이름 · 색 씨앗 id · 사진 · 착용 캐릭터). */
data class GamesLiveFace(val name: String, val id: String, val url: String?, val characterID: String?)

object GamesLiveFacesMetrics {
    val size = 32.dp
    val overlap = 10.dp
    val ring = 2.dp
}

/**
 * 〔새 디자인 4단계 · §8 관전 줄〕 두 얼굴 겹침 32(아이폰 GamesLiveFaces 30fed83a7) — 'A vs B' 는 옆 이름 줄이 말하므로 얼굴 사이 "vs" 글자는 없다.
 * 뒤 얼굴이 앞 얼굴을 10 덮고, 카드 바탕 테 2 로 둘을 가른다. 화면 읽기는 이름 줄만 읽는다(얼굴은 숨김).
 */
@Composable
fun GamesLiveFaces(a: GamesLiveFace, b: GamesLiveFace, modifier: Modifier = Modifier) {
    val ringColor = AingTheme.colors.surface
    val side = GamesLiveFacesMetrics.size
    val step = side - GamesLiveFacesMetrics.overlap
    Box(modifier.testTag(GamesLobbyTags.LIVE_FACES).width(side + step).height(side).clearAndSetSemantics { }) {
        BoardAvatar(a.name, a.id, side, url = a.url, characterHint = a.characterID)
        Box(
            Modifier.offset(x = step).size(side).drawBehind {
                drawCircle(ringColor, radius = this.size.minDimension / 2 + GamesLiveFacesMetrics.ring.toPx())
            },
        ) { BoardAvatar(b.name, b.id, side, url = b.url, characterHint = b.characterID) }
    }
}

// MARK: 게임 안 순위 줄(§8)

/** 순위 줄 한 문장(화면 읽기) — "3위, 이름, 나, +4, 6승 2패". 순위를 모르면 순위 칸을 뺀다. */
object GamesSimpleRankText {
    fun accessibility(rank: Int?, name: String, isMe: Boolean, value: String, detail: String?): String =
        listOfNotNull(rank?.let { "${it}위" }, name, if (isMe) "나" else null, value, detail).joinToString(", ")
}

/**
 * 〔새 디자인 4단계 · §8 게임 안 순위〕 순위 한 줄(아이폰 GamesSimpleRankRow 4ab499173) — 오목 · 체스 · 뒤집기 · 1:1 테트리스 · 큐브 순위와 같은 꼴
 * (순위 배지 24 · 얼굴 30 · 이름 + 센터 · 오른쪽 값 굵게 + 작은 줄 · 최소 48 · 내 행 칠 + '나'). 순위를 모르는 줄(마작 서버 null)은 "—".
 */
@Composable
fun GamesSimpleRankRow(
    rank: Int?, name: String, id: String, url: String?, characterID: String?, value: String, isMe: Boolean, isLast: Boolean,
    modifier: Modifier = Modifier, center: String? = null, detail: String? = null,
) {
    val colors = AingTheme.colors
    com.yehsung.aingcheck.ui.games.minigame.kit.GroupRow(
        dividerInset = if (isLast) null else AingDimens.cardPadding + 24.dp + AingDimens.space3 + 30.dp + AingDimens.space3,
        minHeight = 48.dp,
        padding = androidx.compose.foundation.layout.PaddingValues(horizontal = AingDimens.cardPadding, vertical = 7.dp),
        isHighlighted = isMe,
        modifier = modifier.testTag(GamesLobbyTags.RANK_ROW).clearAndSetSemantics { contentDescription = GamesSimpleRankText.accessibility(rank, name, isMe, value, detail) },
    ) {
        if (rank != null) {
            RankBadge(rank)
        } else {
            Text("—", Modifier.width(24.dp), style = AingType.type15Strong, color = colors.label2, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
        PersonAvatar(name, id, 30.dp, url = url, characterHint = characterID)
        PersonName(name, Modifier.weight(1f), center = center, isMe = isMe)
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(value, style = androidx.compose.material3.MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum"), color = colors.label, maxLines = 1)
            if (detail != null) Text(detail, style = rowSubtitleStyle().copy(fontFeatureSettings = "tnum"), color = colors.label2, maxLines = 1)
        }
    }
}

// MARK: 판돈 칸(§8 판돈 시트)

object GamesStakeText {
    const val SELECTED = "선택됨"
    fun accessibility(stake: Int): String = if (stake <= 0) com.yehsung.aingcheck.core.stores.games.DuelGroupText.stakeFree else "판돈 루비 $stake"
}

/**
 * 〔새 디자인 4단계 · §8 판돈 시트〕 판돈 칸 하나(아이폰 GamesStakeCell f74db1e27) — 1:1 테트리스 판돈 칸과 같은 꼴을 여러 게임이 나눠 쓴다.
 * 고른 칸 = 라벤더 옅은 바탕 + 라벤더 테 2 + 오른쪽 위 체크 · 모자라면 흐린 가격 + 비활성. **고르기만** 한다(신청은 시트 아래 주 단추 하나).
 * [gainLine] 은 가격 아래 작은 줄(1:1 은 "이기면 +N") — 없으면(마작 · 나눠 받는 판) 가격만 · 칸 높이 56.
 */
@Composable
fun GamesStakeCell(
    stake: Int,
    isSelected: Boolean,
    affordable: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    gainLine: String? = null,
    shortfall: String = "",
    accessibility: String = GamesStakeText.accessibility(stake),
) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.tileRadius)
    Box(
        modifier.heightIn(min = if (gainLine == null) 56.dp else 72.dp).clip(shape).background(if (isSelected) colors.accentTint else colors.surface, shape)
            .then(if (isSelected) Modifier.border(2.dp, colors.accent, shape) else Modifier)
            .clickable(enabled = affordable && enabled, role = Role.Button, onClick = onClick)
            .semantics {
                contentDescription = accessibility
                stateDescription = if (isSelected) GamesStakeText.SELECTED else if (affordable) "" else shortfall
                selected = isSelected
            },
        contentAlignment = Alignment.Center,
    ) {
        Column(Modifier.padding(vertical = 12.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            // 판돈 없이 — 루비 그림 · 숫자 없이 한 낱말.
            if (stake <= 0) {
                Text(
                    com.yehsung.aingcheck.core.stores.games.DuelGroupText.stakeFree,
                    style = androidx.compose.material3.MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold), color = colors.label, maxLines = 1,
                )
            } else {
                com.yehsung.aingcheck.ui.components.RubyPrice(stake.toLong(), isShort = !affordable, art = rememberRubyArt(20f), gemSize = 20.dp, fontSize = 20f)
            }
            if (gainLine != null) {
                Text(
                    gainLine, style = androidx.compose.material3.MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal, fontFeatureSettings = "tnum"),
                    color = if (affordable) colors.label2 else colors.label3Text,
                )
            }
        }
        if (isSelected) {
            Box(Modifier.align(Alignment.TopEnd).padding(7.dp)) {
                AingIcon(AppIcon.CheckCircleFill, contentDescription = null, size = 16.dp, tint = colors.accent)
            }
        }
    }
}
