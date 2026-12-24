// 정본: .claude/mobile-design-1207/handoff/stage3-4-1211.md §1 · 시안 mock/s34-1211(shots a-r1 · a-r4 · a-r5 · a-r6 · 밝은 l-mist-a-r*) · s34.css
//
// 〔새 디자인 3단계 · 순위〕 폰 순위 탭(isPhone)의 조각 — 기간 줄 · 리그 줄(78) · 사람별 줄(C16 56) · 토큰 줄(64) · 게임 그림 칩 줄 · 어제 1등(68) ·
// 맨 아래 상금 한 줄. Windows 플라이아웃은 RankingsScreen.kt 의 옛 조각 그대로(v1 동결). 글 · 판정은 RankingsText · RankingsScreenRules 그대로.
package com.yehsung.aingcheck.ui.screens.rankings

import androidx.compose.ui.graphics.compositeOver
import com.yehsung.aingcheck.core.stores.messages.PresenceStatus
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.core.stores.groups.GroupRankStatusKind
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.layout.Placeable
import androidx.compose.foundation.layout.PaddingValues
import com.yehsung.aingcheck.core.stores.rankings.TokenBoardText
import com.yehsung.aingcheck.ui.components.kit.GroupRow
import com.yehsung.aingcheck.ui.components.kit.RankName
import com.yehsung.aingcheck.ui.components.kit.RankNumber
import com.yehsung.aingcheck.ui.components.kit.rankColumnExtra
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionOnScreen
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import kotlin.math.roundToInt
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.stores.rankings.isPastWeek
import com.yehsung.aingcheck.core.wire.CenterLabel
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameWinner
import com.yehsung.aingcheck.core.wire.models.TeamLeaderboardEntry
import com.yehsung.aingcheck.core.wire.models.TokenBoardEntry
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.components.kit.AingChip
import com.yehsung.aingcheck.ui.components.kit.ChipTone
import com.yehsung.aingcheck.ui.components.kit.RankRow as KitRankRow
import com.yehsung.aingcheck.ui.components.kit.RankRowDefaults
import com.yehsung.aingcheck.ui.components.kit.RankStatus
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.games.minigame.hub.GameThumb
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.settingscommon.CenterBadge
import com.yehsung.aingcheck.ui.screens.settingscommon.InitialAvatar
import com.yehsung.aingcheck.ui.screens.settingscommon.LocalScreenArt
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

/** 폰 순위 탭 시험 꼬리표. */
object PhoneRankingsTags {
    const val PERIOD = "rankings-period"
    const val CHAMPION = "rankings-champion"
    const val PRIZE = "rankings-prize-line"
    const val GAME_CHIPS = "rankings-game-chips"
    fun gameChip(kind: MiniGameKind): String = "rankings-game-chip:${kind.rawValue}"
    fun leagueRow(teamID: String): String = "rankings-league-row:$teamID"
    /** 〔B11a〕 길게 눌러 뜬 겹: 덮개 · 떠오른 줄 · '신고하기' 메뉴 줄. */
    const val LIFT_SCRIM = "rankings-lift-scrim"
    const val LIFTED_ROW = "rankings-lift-row"
    const val LIFT_REPORT = "rankings-lift-report"
}

/** 기준 그림이 이 그룹 줄을 길게 누른 장면을 그리게(시험만 — 앱은 null). */
internal val LocalLeagueLiftAtStart = androidx.compose.runtime.staticCompositionLocalOf<String?> { null }

internal object PhoneRankingsMetrics {
    /** 리그 줄 글자 시작 = 좌 16 + 숫자 16 + 12 + 표지 44 + 12 — 구분선이 여기서 시작한다. */
    val leagueDivider: Dp = 100.dp
    val leagueCover: Dp = 44.dp
}

// ---------------------------------------------------------------- 기간 줄

/** 판 위 기간 줄(§1-3): 위 18 · 아래 8 · 최소 30 · 왼쪽 글 13/500 `label2`(바깥 4 들임) · 오른쪽 기간 넘기기. */
@Composable
internal fun PhonePeriodLine(text: String, modifier: Modifier = Modifier, stepper: (@Composable () -> Unit)? = null) {
    Row(
        modifier.fillMaxWidth().padding(top = 18.dp, bottom = 8.dp).heightIn(min = 30.dp).padding(start = 4.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text, Modifier.weight(1f).testTag(PhoneRankingsTags.PERIOD), style = AingType.type13, color = AingTheme.colors.label2,
            maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
        stepper?.invoke()
    }
}

/** 기간 넘기기(§1-3): 알약 30 · 바탕 `fill` · ‹ │ › 각 40 폭 · 기호 17 · 사이 금 1×14 · 갈 수 없으면 `label3`. */
@Composable
internal fun PhonePeriodStepper(canStepBack: Boolean, canStepForward: Boolean, backLabel: String, forwardLabel: String, previous: () -> Unit, next: () -> Unit) {
    val c = AingTheme.colors
    Row(Modifier.height(30.dp).clip(CircleShape).background(c.fill, CircleShape), verticalAlignment = Alignment.CenterVertically) {
        PhoneStepperArrow(AppIcon.ChevronLeft, backLabel, canStepBack, previous)
        Box(Modifier.width(1.dp).height(14.dp).background(c.separator))
        PhoneStepperArrow(AppIcon.ChevronRight, forwardLabel, canStepForward, next)
    }
}

@Composable
private fun PhoneStepperArrow(icon: AppIcon, label: String, enabled: Boolean, action: () -> Unit) {
    val c = AingTheme.colors
    Box(
        Modifier.width(40.dp).height(30.dp).clickable(enabled = enabled, role = Role.Button, onClick = action).semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) { AingIcon(icon, contentDescription = null, size = 17.dp, tint = if (enabled) c.label else c.label3) }
}

// ---------------------------------------------------------------- 공용

/** 리그 막대(§1-4 ③): 높이 5 · 길 `fill` · 채움 한 색(그라데이션 없음) — 채움은 높이보다 짧아지지 않는다. */
@Composable
internal fun PhoneRankBar(fraction: Double, color: Color, modifier: Modifier = Modifier) {
    val c = AingTheme.colors
    val f = if (fraction.isNaN()) 0f else fraction.coerceIn(0.0, 1.0).toFloat()
    Box(modifier.fillMaxWidth().height(5.dp).clip(CircleShape).background(c.fill)) {
        if (f > 0f) Box(Modifier.fillMaxWidth(f).defaultMinSize(minWidth = 5.dp).height(5.dp).clip(CircleShape).background(color))
    }
}

/** 점수 글을 숫자와 꼬리 단위로 가른다('968점' → '968' + '점'). 꼬리가 없으면 둘째는 빈 글. */
internal fun scoreParts(text: String): Pair<String, String> {
    val last = text.indexOfLast { it.isDigit() }
    if (last < 0 || last == text.lastIndex) return text to ""
    return text.substring(0, last + 1) to text.substring(last + 1)
}

/** 점수 값(17/500 고정폭 + 단위 13/500 `label2`). */
@Composable
internal fun PhoneScoreValue(text: String, modifier: Modifier = Modifier) {
    val c = AingTheme.colors
    val (number, unit) = scoreParts(text)
    Text(
        buildAnnotatedString {
            append(number)
            if (unit.isNotEmpty()) withStyle(SpanStyle(fontSize = 13.sp, color = c.label2)) { append(unit) }
        },
        modifier, style = AingType.type17Num.copy(fontFeatureSettings = "tnum"), color = c.label, maxLines = 1,
    )
}

// ---------------------------------------------------------------- 근무 리그 줄(그룹)

/**
 * 리그 줄(§1-4): 최소 78 · 안쪽 위 13 좌우 16 아래 12 · [숫자][표지 44][본문 3줄] — ① 이름 16/500 + 꼬리표 ······ 값 17/500
 * ② 'n명 · ● n명 근무 중 · 목표 40시간' 13/500 ③ 막대 5 + '63%' 12/600. 내 그룹 줄 바탕 `mineHighlight` · 막대 · % = `accent`, 남 = `barOther` · `label3Text`.
 * 줄은 한 문장으로 읽힌다([RankingsText.leagueRowAccessibility]).
 * 〔B11a〕 신고가 되는 줄([onLift] 있음)은 깃발 없이 0.5초 길게 누르면(가벼운 진동) 줄이 떠오르고 '신고하기' 메뉴가 뜬다 — 화면 읽기는 줄의
 * 사용자 동작 '신고하기'([onReport] — 메뉴를 건너 신고 창으로 바로). [lifted] = 떠오른 겹의 복사본(바탕 · 구분선 · 꼬리표 없음).
 */
@Composable
internal fun PhoneLeagueRow(
    rank: Int,
    entry: TeamLeaderboardEntry,
    isMyTeam: Boolean,
    privateOurs: Boolean,
    showsDivider: Boolean,
    now: SwiftDate,
    groupWording: Boolean,
    groupPhoto: Boolean,
    onReport: (() -> Unit)?,
    modifier: Modifier = Modifier,
    onLift: ((topLeftOnScreen: Offset, size: IntSize) -> Unit)? = null,
    lifted: Boolean = false,
) {
    val c = AingTheme.colors
    val name = RankingsText.leagueName(entry)
    val haptics = LocalHapticFeedback.current
    val place = remember { arrayOfNulls<LayoutCoordinates>(1) }
    val liftAtStart = LocalLeagueLiftAtStart.current
    val startLift = remember { booleanArrayOf(liftAtStart == entry.id) }
    val press = if (onLift == null) Modifier else Modifier
        .onGloballyPositioned { coords ->
            place[0] = coords
            if (startLift[0]) {
                startLift[0] = false
                onLift(coords.positionOnScreen(), coords.size)
            }
        }
        .pointerInput(onLift) {
            detectTapGestures(onLongPress = {
                val coords = place[0]
                if (coords != null && coords.isAttached) {
                    haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    onLift(coords.positionOnScreen(), coords.size)
                }
            })
        }
    Column(
        modifier.fillMaxWidth().testTag(if (lifted) PhoneRankingsTags.LIFTED_ROW else PhoneRankingsTags.leagueRow(entry.id))
            .background(if (isMyTeam && !lifted) c.mineHighlight else Color.Transparent)
            .then(press)
            .clearAndSetSemantics {
                contentDescription = RankingsText.leagueRowAccessibility(rank, entry, isMyTeam, now, privateOurs, groupWording)
                if (onReport != null && !lifted) customActions = listOf(CustomAccessibilityAction(BlockReportText.reportAction) { onReport(); true })
            },
    ) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 78.dp).padding(start = 16.dp, end = 16.dp, top = 13.dp, bottom = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            RankNumber(rank, Modifier.padding(top = 12.dp))
            // 〔인계 §6〕 표지는 한 부품(GroupPhotoIcon — 사진 우선, 없으면 지금 글자 꼴). 문이 닫힌 legacy 는 지금처럼 글자 원.
            if (groupPhoto) GroupPhotoIcon(entry.photoPath, name, PhoneRankingsMetrics.leagueCover)
            else InitialAvatar(name, PhoneRankingsMetrics.leagueCover)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(name, Modifier.weight(1f, fill = false), style = AingType.type16, color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        // 〔판 10〕 group 은 센터 칩을 뺀다(RG-01) · legacy 는 판 9 처럼 센터 칩.
                        if (!groupWording) CenterBadge(RankingsScreenRules.centerServerValue(entry.center))
                        for (chip in RankingsScreenRules.leagueChips(isMyTeam, privateOurs)) {
                            when (chip) {
                                RankingsChip.MyTeam -> AingChip(RankingsText.myChip(groupWording), small = true, tone = ChipTone.Accent)
                                RankingsChip.PrivateOurs -> AingChip(RankingsText.privateOursChip, small = true)
                                else -> Unit
                            }
                        }
                    }
                    Spacer(Modifier.width(10.dp))
                    Text(RankingsText.leagueValue(entry), style = AingType.type17Num.copy(fontFeatureSettings = "tnum"), color = c.label, maxLines = 1)
                }
                PhoneLeagueSubtitle(entry, now)
                Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    // 〔아이폰 16d876b7 맞춤〕 막대 = 내 그룹 · 목표 달성 `accent` / 남 `barOther`(판정은 RankingsText.leagueBarKind 그대로 · 색만).
                    val barColor = if (RankingsText.leagueBarKind(entry, isMyTeam) == RankingsText.LeagueBarKind.accent) c.barOther else c.accent
                    PhoneRankBar(entry.goal.progress, barColor, Modifier.weight(1f))
                    Text(
                        RankingsText.leaguePercentText(entry), Modifier.widthIn(min = 28.dp),
                        style = AingType.type12.copy(fontFeatureSettings = "tnum"), color = if (isMyTeam) c.accent else c.label3Text,
                        textAlign = TextAlign.End, maxLines = 1,
                    )
                }
            }
        }
        if (showsDivider && !lifted) Box(Modifier.padding(start = PhoneRankingsMetrics.leagueDivider + rankColumnExtra()).fillMaxWidth().height(AingDimens.hairline).background(c.separator))
    }
}

private const val WORKING_DOT = "working-dot"

/** 둘째 줄: 'n명 · ● n명 근무 중 · 목표 40시간'(근무 중 = `working` 점 6 + 글). 지난 주는 '근무 중' 조각 없이 지금 글 그대로. 한 줄 말줄임. */
@Composable
private fun PhoneLeagueSubtitle(entry: TeamLeaderboardEntry, now: SwiftDate) {
    val c = AingTheme.colors
    val past = entry.isPastWeek(now)
    val working = !past && entry.workingCount > 0
    val text: AnnotatedString = if (past) AnnotatedString(RankingsText.leagueSubtitle(entry, now)) else buildAnnotatedString {
        append(RankingsText.leagueMembers(entry))
        append(" · ")
        if (working) {
            appendInlineContent(WORKING_DOT, "●")
            withStyle(SpanStyle(color = c.working)) { append(RankingsText.leagueWorking(entry)) }
        } else {
            append(RankingsText.leagueWorking(entry))
        }
        append(" · ")
        append(RankingsText.leagueGoal(entry))
    }
    val dot = mapOf(
        WORKING_DOT to InlineTextContent(Placeholder(10.sp, 13.sp, PlaceholderVerticalAlign.TextCenter)) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.CenterStart) { Box(Modifier.size(6.dp).background(c.workingDot, CircleShape)) }
        },
    )
    Text(text, style = AingType.type13, color = c.label2, maxLines = 1, overflow = TextOverflow.Ellipsis, inlineContent = dot)
}

// ---------------------------------------------------------------- 사람별 · 토큰 · 미니게임 줄(C16 RankRow)

/** 구분선: 마지막 줄 · 내 줄과 그 다음 줄 위아래는 숨김(css:191). */
internal fun phoneDivider(index: Int, lastIndex: Int, isMine: (Int) -> Boolean): Dp? =
    if (index == lastIndex || isMine(index) || isMine(index + 1)) null else RankRowDefaults.dividerInset

/**
 * 그룹을 고른 근무 판의 사람 줄(§1-6): 얼굴 40(사진 우선 · 근무 점) · 이름 + '나' · 상태 13(근무 중 `working` '근무 중 · 1시간 20분째' /
 * 끊김 `pending` / 쉬는 중 `label2` / 모르면 없음 — 한 줄) · 값 17/500. 막대 없음. 상태 글 · 점은 그룹 화면 순위(GroupInfoScreen)와 같은 규칙.
 */
@Composable
internal fun PhonePersonRow(
    rank: Int, name: String, userID: String, avatarURL: String?, character: String?, seconds: Long, isMe: Boolean, me: RankingsMyFace?,
    dividerInset: Dp?, onClick: (() -> Unit)?, onClickLabel: String?, tag: String?,
    status: Pair<String, GroupRankStatusKind>? = null,
) {
    val c = AingTheme.colors
    val presence = when (status?.second) {
        GroupRankStatusKind.Working -> PresenceStatus.working
        GroupRankStatusKind.Stale -> PresenceStatus.pending
        else -> null
    }
    KitRankRow(
        rank = rank, name = name,
        description = RankingsText.peopleRowAccessibility(rank, name, seconds, isMe, status?.first),
        face = {
            PersonAvatar(
                name, userID, avatarURL, RankRowDefaults.faceSize, status = presence,
                ringColor = if (isMe) c.mineHighlight.compositeOver(c.surface) else c.surface,
                characterHint = if (me != null) me.characterId ?: DEFAULT_CHARACTER else character,
            )
        },
        status = status?.let { (text, kind) ->
            {
                when (kind) {
                    GroupRankStatusKind.Working -> RankStatus(text, c.working, dot = true)
                    GroupRankStatusKind.Stale -> RankStatus(text, c.pending, dot = true)
                    GroupRankStatusKind.Resting -> RankStatus(text, c.label2)
                }
            }
        },
        modifier = if (tag != null) Modifier.testTag(tag) else Modifier,
        value = RankingsText.peopleValue(seconds),
        isMine = isMe, mineLabel = if (isMe) RankingsText.meChip else null,
        dividerInset = dividerInset, onClick = onClick, onClickLabel = onClickLabel,
    )
}

/**
 * AI 토큰 줄(§1-7 · 〔판 20〕 대표 12-22 "숫자 전부 표시"): 최소 64 · 얼굴 40 · 이름 + 지역/'비공개'/'나' … 총합 17/500 · 그 아래 도구마다 한 줄과
 * '오늘'(늘었으면 `accent` 600, 아니면 `label3Text` 500) — 이름은 왼쪽, 숫자는 오른쪽 끝에 맞춘다. 숫자는 전부 전체 숫자 · 고정폭. 막대 없음.
 */
@Composable
internal fun PhoneTokenRow(
    rank: Int, entry: TokenBoardEntry, isMe: Boolean, me: RankingsMyFace?, chips: List<RankingsChip>, todayKey: String?, dividerInset: Dp?,
) {
    val c = AingTheme.colors
    val description = RankingsText.tokenRowAccessibility(rank, entry, isMe, RankingsChip.PrivateUsage in chips, todayKey)
    GroupRow(
        Modifier.clearAndSetSemantics { contentDescription = description },
        dividerInset = dividerInset?.let { it + rankColumnExtra() }, minHeight = 64.dp,
        padding = PaddingValues(horizontal = AingDimens.cardPadding, vertical = 8.dp),
        highlighted = isMe,
    ) {
        TokenRowLayout(
            Modifier.weight(1f),
            rank = { RankNumber(rank) },
            face = { RowFace(entry.name, entry.userID, entry.avatarURL?.absoluteString, RankRowDefaults.faceSize, me) },
            name = { RankName(entry.name) },
            badges = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    CenterBadge(RankingsScreenRules.centerServerValue(entry.center))
                    if (RankingsChip.PrivateUsage in chips) AingChip(RankingsText.privateChip, small = true)
                    if (isMe) AingChip(RankingsText.meChip, small = true, tone = ChipTone.Accent)
                }
            },
            total = {
                Text(RankingsText.tokenTotalNumber(entry), style = AingType.type17Num.copy(fontFeatureSettings = "tnum"), color = c.label, maxLines = 1, softWrap = false, modifier = Modifier.everyDigit())
            },
            lines = {
                val style = AingType.type13.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum")
                TokenBoardText.toolUsageLines(entry).forEach { (tool, number) -> NumberLine(tool, number, style, c.label2, c.label2) }
                if (todayKey != null) {
                    val grew = entry.todayDelta(todayKey) > 0
                    val color = if (grew) c.accent else c.label3Text
                    NumberLine(
                        RankingsText.tokenTodayTitle, RankingsText.tokenTodayNumber(entry, todayKey),
                        style.copy(fontWeight = if (grew) FontWeight.SemiBold else FontWeight.Medium), color, color,
                    )
                }
            },
        )
    }
}

/**
 * 마지막 안전판: 줄 전체를 내줘도 안 들어가는 숫자(320dp 폰 · 글씨 200% · 1천억 이상)만 그 폭에 맞게 줄여 그린다 — 자리가 잘린 숫자는 틀린 숫자로
 * 읽힌다. 그 밖에는 제 크기 그대로다.
 */
private fun Modifier.everyDigit(): Modifier = layout { measurable, constraints ->
    val p = measurable.measure(Constraints())
    val scale = if (constraints.hasBoundedWidth && p.width > constraints.maxWidth) constraints.maxWidth.toFloat() / p.width else 1f
    layout((p.width * scale).roundToInt(), (p.height * scale).roundToInt()) {
        if (scale == 1f) p.place(0, 0) else p.placeWithLayer(0, 0) { scaleX = scale; scaleY = scale; transformOrigin = TransformOrigin(0f, 0f) }
    }
}

/**
 * 이름 … 숫자 한 줄: 이름은 왼쪽, 숫자는 오른쪽 끝. 숫자는 자르지도 줄이지도 않는다 — 한 줄에 안 들어가면(아주 큰 글씨) 숫자를 아랫줄 오른쪽으로 내린다.
 */
@Composable
internal fun NumberLine(label: String, number: String, style: TextStyle, labelColor: Color, numberColor: Color, modifier: Modifier = Modifier, labelStyle: TextStyle = style) {
    Layout({
        Text(label, style = labelStyle, color = labelColor, maxLines = 1)
        Text(number, style = style, color = numberColor, maxLines = 1, softWrap = false, modifier = Modifier.everyDigit())
    }, modifier) { (labelM, numberM), constraints ->
        val gap = 8.dp.roundToPx()
        val l = labelM.measure(Constraints(maxWidth = constraints.maxWidth))
        val n = numberM.measure(Constraints(maxWidth = constraints.maxWidth))
        val natural = l.width + gap + n.width
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else natural
        if (natural <= width) {
            val height = maxOf(l.height, n.height)
            layout(width, height) {
                l.placeRelative(0, (height - l.height) / 2)
                n.placeRelative(width - n.width, (height - n.height) / 2)
            }
        } else {
            layout(width, l.height + n.height) {
                l.placeRelative(0, 0)
                n.placeRelative(width - n.width, l.height)
            }
        }
    }
}

/**
 * 토큰 줄 자리 — 잘리는 글은 한 줄보다 긴 이름뿐이고, 숫자는 안 들어가면 **줄을 바꿔** 다 보인다(두 폰 같은 규칙):
 *  ① 이름 줄 = 이름 + 딱지 … 총합. 셋이 한 줄에 다 안 들어가면 총합은 바로 아랫줄 오른쪽(이름은 자르지 않는다).
 *     딱지 때문에 이름이 세 글자 남짓([MIN_NAME])도 못 남으면 딱지도 아랫줄.
 *  ② 그 아래 [lines](도구 · 오늘) — 이름은 왼쪽, 숫자는 총합과 같은 오른쪽 끝.
 *  ③ 숫자 줄 하나라도 얼굴 옆 칸보다 길면(큰 글씨) 숫자 줄들만 얼굴 아래 줄 전체 폭으로 내린다.
 */
@Composable
internal fun TokenRowLayout(
    modifier: Modifier,
    rank: @Composable () -> Unit, face: @Composable () -> Unit, name: @Composable () -> Unit, badges: @Composable () -> Unit,
    total: @Composable () -> Unit, lines: @Composable () -> Unit,
) {
    Layout(listOf(rank, face, name, badges, total, lines), modifier) { slots, constraints ->
        val width = constraints.maxWidth
        val gap = 8.dp.roundToPx()
        val badgeGap = 6.dp.roundToPx()
        val lineGap = 2.dp.roundToPx()
        val inset = 12.dp.roundToPx()
        val rankP = slots[0].first().measure(Constraints())
        val faceP = slots[1].first().measure(Constraints())
        val lead = rankP.width + inset + faceP.width + inset
        val beside = (width - lead).coerceAtLeast(0)
        val totalM = slots[4].first()
        val totalW = totalM.maxIntrinsicWidth(Constraints.Infinity)
        val widest = maxOf(totalW, slots[5].maxOfOrNull { it.maxIntrinsicWidth(Constraints.Infinity) } ?: 0)

        val under = widest > beside
        val numbersX = if (under) 0 else lead
        val numbersW = width - numbersX

        val nameM = slots[2].first()
        val badgeP = slots[3].first().measure(Constraints(maxWidth = beside))
        val nameW = nameM.maxIntrinsicWidth(Constraints.Infinity)
        val badgeW = if (badgeP.width > 0) badgeGap + badgeP.width else 0
        val badgesBeside = minOf(nameW, MIN_NAME.roundToPx()) + badgeW <= beside
        val totalBeside = badgesBeside && nameW + badgeW + gap + totalW <= beside
        val nameP = nameM.measure(
            Constraints(maxWidth = (beside - (if (badgesBeside) badgeW else 0) - (if (totalBeside) gap + totalW else 0)).coerceAtLeast(0)),
        )
        val totalP = totalM.measure(Constraints(maxWidth = numbersW))
        val lineHeads = maxOf(nameP.height, if (badgesBeside) badgeP.height else 0, if (totalBeside) totalP.height else 0)

        // 이름 줄 아래에 차례로 서는 조각: (x, 조각, 얼굴 아래로 내려도 되는 숫자인가).
        val rest = buildList {
            if (!badgesBeside) add(Triple(lead, badgeP, false))
            if (!totalBeside) add(Triple(width - totalP.width, totalP, true))
            slots[5].forEach { m -> add(Triple(numbersX, m.measure(Constraints.fixedWidth(numbersW)), true)) }
        }
        val (belowFace, besideFace) = rest.partition { under && it.third }
        fun tall(parts: List<Triple<Int, Placeable, Boolean>>) = parts.sumOf { it.second.height + lineGap }
        val textH = lineHeads + tall(besideFace)
        val topH = maxOf(rankP.height, faceP.height, textH)
        val height = (topH + tall(belowFace)).coerceIn(constraints.minHeight, constraints.maxHeight)
        layout(width, height) {
            val top = (height - topH - tall(belowFace)) / 2
            rankP.placeRelative(0, top + (topH - rankP.height) / 2)
            faceP.placeRelative(rankP.width + inset, top + (topH - faceP.height) / 2)
            var y = top + (topH - textH) / 2
            fun onHead(p: Placeable, x: Int) = p.placeRelative(x, y + (lineHeads - p.height) / 2)
            onHead(nameP, lead)
            if (badgesBeside && badgeP.width > 0) onHead(badgeP, lead + nameP.width + badgeGap)
            if (totalBeside) onHead(totalP, width - totalP.width)
            y += lineHeads + lineGap
            besideFace.forEach { (x, p, _) -> p.placeRelative(x, y); y += p.height + lineGap }
            y = top + topH + lineGap
            belowFace.forEach { (x, p, _) -> p.placeRelative(x, y); y += p.height + lineGap }
        }
    }
}

/** 이름이 적어도 차지할 폭(16sp 세 글자 남짓 — 글자 크기를 따라 커진다). */
private val MIN_NAME = 56.sp

/** 미니게임 순위 줄(§1-8): 56 · 얼굴 40 · 이름 + 지역/'나' · 값 '968점'(단위 13/500 `label2`) · [역대]는 값 앞 작은 날짜. */
@Composable
internal fun PhoneMiniGameRow(
    rank: Int, entry: MiniGameBoardEntry, isMe: Boolean, me: RankingsMyFace?, kind: MiniGameKind, dividerInset: Dp?, dateCaption: String? = null,
) {
    val c = AingTheme.colors
    KitRankRow(
        rank = rank, name = entry.name,
        description = RankingsText.miniGameRowAccessibility(rank, entry, isMe, kind, dateCaption),
        face = { RowFace(entry.name, entry.userID, entry.avatarURL?.absoluteString, RankRowDefaults.faceSize, me) },
        isMine = isMe, mineLabel = if (isMe) RankingsText.meChip else null,
        nameExtras = { CenterBadge(RankingsScreenRules.centerServerValue(entry.center)) },
        trailing = {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                if (dateCaption != null) Text(dateCaption, style = AingType.type11Semi, color = c.label3Text, maxLines = 1)
                PhoneScoreValue(RankingsText.score(entry.bestScore, kind))
            }
        },
        dividerInset = dividerInset,
    )
}

// ---------------------------------------------------------------- 미니게임 머리

/** 게임 고르기 그림 칩 줄(§1-8): 옆으로 넘김 · 좌우 끝까지(안쪽 16) · 칩 48 알약 · GameThumb 40 · 이름 14/500 `label2` · 고름 = 테 2 `accent` + `accentTint` + 이름 `label` 600. */
@Composable
internal fun PhoneGameChips(selected: MiniGameKind, kinds: List<MiniGameKind>, modifier: Modifier = Modifier, select: (MiniGameKind) -> Unit) {
    val side = AingDimens.sideMargin
    Row(
        modifier
            // 부모의 좌우 16 을 넘어 화면 끝까지 — 줄 안쪽에 같은 16 을 둔다.
            .layout { measurable, constraints ->
                val extra = (side * 2).roundToPx()
                val placeable = measurable.measure(constraints.copy(minWidth = constraints.maxWidth + extra, maxWidth = constraints.maxWidth + extra))
                layout(constraints.maxWidth, placeable.height) { placeable.place(-extra / 2, 0) }
            }
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = side)
            .testTag(PhoneRankingsTags.GAME_CHIPS),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        for (kind in kinds) PhoneGameChip(kind, kind == selected) { select(kind) }
    }
}

@Composable
private fun PhoneGameChip(kind: MiniGameKind, isSelected: Boolean, tap: () -> Unit) {
    val c = AingTheme.colors
    val shape = CircleShape
    val frame = if (isSelected) Modifier.background(c.accentTint, shape).border(2.dp, c.accent, shape) else Modifier.background(c.surface, shape).glassEdge(shape)
    Row(
        Modifier.height(48.dp).clip(shape).then(frame)
            .clickable(role = Role.Tab, onClick = tap)
            .testTag(PhoneRankingsTags.gameChip(kind))
            .clearAndSetSemantics {
                contentDescription = kind.title
                selected = isSelected
                role = Role.Tab
                onClick { tap(); true }
            }
            .padding(start = 4.dp, end = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        GameThumb(kind.rawValue, 40.dp)
        Text(
            kind.title, style = AingType.type15.copy(fontSize = 14.sp, lineHeight = 18.sp, fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium),
            color = if (isSelected) c.label else c.label2, maxLines = 1,
        )
    }
}

/**
 * 어제 1등(§1-8 ChampionRow 68 · 면 카드): 얼굴 40 + 얼굴 오른쪽 위 왕관 원 22(`accentFill` · 기호 14 `onAccentFill`) · '어제 1등' 12/500 `label2` /
 * 이름 15/600 + 지역 · 오른쪽 점수 + '루비 20 받음' 칩 26(`accentTint` · `accent` 12/600). 한 문장으로 읽힌다.
 */
@Composable
internal fun PhoneChampionRow(winner: MiniGameWinner, title: String, kind: MiniGameKind, modifier: Modifier = Modifier) {
    val c = AingTheme.colors
    val award = RankingsScreenRules.championAward(winner.awarded)
    val description = buildList {
        add(title)
        add(winner.name)
        CenterLabel.display(RankingsScreenRules.centerServerValue(winner.center))?.let { add(it) }
        add(RankingsText.score(winner.score, kind))
        if (award != null) add("루비 ${award}개 받음")
    }.joinToString(", ")
    val shape = androidx.compose.foundation.shape.RoundedCornerShape(AingDimens.radiusCard)
    Row(
        modifier.fillMaxWidth().heightIn(min = 68.dp).clip(shape).background(c.surface, shape).glassEdge(shape)
            .testTag(PhoneRankingsTags.CHAMPION).clearAndSetSemantics { contentDescription = description }
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.size(46.dp, 40.dp)) {
            Box(Modifier.align(Alignment.CenterStart)) { RowFace(winner.name, winner.userID, winner.avatarURL?.absoluteString, 40.dp, null) }
            Box(
                // 시안 .champ .crown(left 40 · top 8): 얼굴 왼쪽에서 24 · 얼굴 위로 6 나온 자리.
                Modifier.align(Alignment.TopEnd).offset(y = (-6).dp).size(22.dp).background(c.accentFill, CircleShape),
                contentAlignment = Alignment.Center,
            ) { AingIcon(AppIcon.CrownFill, contentDescription = null, size = 14.dp, tint = c.onAccentFill) }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(title, style = AingType.type12Regular, color = c.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(winner.name, Modifier.weight(1f, fill = false), style = AingType.type15Strong, color = c.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                CenterBadge(RankingsScreenRules.centerServerValue(winner.center))
            }
        }
        PhoneScoreValue(RankingsText.score(winner.score, kind))
        if (award != null) {
            val gem = LocalScreenArt.current.ruby(14f)
            Row(
                Modifier.height(26.dp).background(c.accentTint, CircleShape).padding(start = 7.dp, end = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(3.dp),
            ) {
                RubyIcon(gem, 14.dp)
                Text("$award $AWARDED", style = AingType.type12, color = c.accent, maxLines = 1)
            }
        }
    }
}

private const val AWARDED = "받음"

/** 맨 아래 한 줄(§1-8 · 위 12): 트로피 15 `accent` + '자정에 1·2·3등 [루비] 20·10·5 · n명 참여' 13/500 `label2`(금액 600 `label`). 소리는 한 문장. */
@Composable
internal fun PhonePrizeLine(players: String?, modifier: Modifier = Modifier, spokenExtra: String? = null) {
    val c = AingTheme.colors
    val gem = LocalScreenArt.current.ruby(14f)
    // 소리는 줄여 쓰지 않는다 — 상금 문장 + (있으면) 정족수 문장 '오늘 n명 참여 · 3명부터 지급'.
    val spoken = listOfNotNull(RankingsText.prizeCaption, spokenExtra ?: players).joinToString(", ")
    Row(
        modifier.padding(horizontal = 4.dp).testTag(PhoneRankingsTags.PRIZE).clearAndSetSemantics { contentDescription = spoken },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        AingIcon(AppIcon.TrophyFill, contentDescription = null, size = 15.dp, tint = c.accent)
        Text(RankingsText.prizeShortLead, style = AingType.type13, color = c.label2, maxLines = 1)
        RubyIcon(gem, 14.dp)
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = c.label)) { append(RankingsText.prizeAmounts) }
                if (players != null) append(" · $players")
            },
            style = AingType.type13.copy(fontFeatureSettings = "tnum"), color = c.label2, maxLines = 1,
        )
    }
}

// ---------------------------------------------------------------- 〔B11a〕 길게 눌러 신고

/** 떠오른 줄(화면 좌표 · 크기)과 그 줄의 신고 첫 걸음. */
internal class LeagueLift(val entry: TeamLeaderboardEntry, val rank: Int, val topLeftOnScreen: Offset, val size: IntSize, val firstStep: String?)

/** 겹 창을 앱 창 맨 위 왼쪽에 둔다(안에서 화면 좌표 차로 줄 자리를 맞춘다). */
private object WindowOrigin : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset = IntOffset.Zero
}

/**
 * 길게 누른 뒤 겹(§1-5): 화면 전체 덮개 `scrim`(뒤 순위 몸은 흐림 4 — 몸이 건다) · 그 줄만 1.03배 · `radius` 20 · `menuSurface` + 메뉴 그림자 ·
 * 줄 바로 아래(사이 8) 왼쪽 28 에 메뉴 200 한 줄 '신고하기'(깃발 18 + 글 `danger`). 아래 자리가 모자라면 줄 위로. 밖을 누르거나 뒤로 가면 닫힌다.
 */
@Composable
internal fun PhoneLiftOverlay(lift: LeagueLift, onDismiss: () -> Unit, onReport: () -> Unit, row: @Composable () -> Unit) {
    val c = AingTheme.colors
    Popup(popupPositionProvider = WindowOrigin, onDismissRequest = onDismiss, properties = PopupProperties(focusable = true)) {
        var origin by remember { mutableStateOf<Offset?>(null) }
        val quiet = remember { MutableInteractionSource() }
        Box(
            Modifier.fillMaxSize().testTag(PhoneRankingsTags.LIFT_SCRIM)
                .onGloballyPositioned { origin = it.positionOnScreen() }
                .background(c.scrim)
                .clickable(interactionSource = quiet, indication = null, onClickLabel = LIFT_CLOSE) { onDismiss() },
        ) {
            val o = origin ?: return@Box
            val local = lift.topLeftOnScreen - o
            val shape = RoundedCornerShape(20.dp)
            Layout(
                content = {
                    Box(
                        Modifier.graphicsLayer { scaleX = LIFT_SCALE; scaleY = LIFT_SCALE }
                            .shadow(20.dp, shape, ambientColor = c.menuShadow, spotColor = c.menuShadow)
                            .clip(shape).background(c.menuSurface, shape),
                    ) { row() }
                    PhoneMenuSurface(width = 200.dp) {
                        Row(
                            Modifier.fillMaxWidth().height(46.dp).clickable(role = Role.Button, onClick = onReport)
                                .testTag(PhoneRankingsTags.LIFT_REPORT).padding(horizontal = 16.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            AingIcon(AppIcon.Flag, contentDescription = null, size = 18.dp, tint = c.danger)
                            Text(BlockReportText.reportAction, style = AingType.type16.copy(fontWeight = FontWeight.Medium), color = c.danger, maxLines = 1)
                        }
                    }
                },
            ) { measurables, constraints ->
                val rowPlaceable = measurables[0].measure(Constraints.fixed(lift.size.width, lift.size.height))
                val menu = measurables[1].measure(constraints.copy(minWidth = 0, minHeight = 0))
                val grow = (lift.size.height * (LIFT_SCALE - 1f) / 2f).roundToInt()
                val gap = 8.dp.roundToPx()
                val rowX = local.x.roundToInt()
                val rowY = local.y.roundToInt()
                val below = rowY + lift.size.height + grow + gap
                val menuY = if (below + menu.height <= constraints.maxHeight - gap) below else (rowY - grow - gap - menu.height).coerceAtLeast(0)
                layout(constraints.maxWidth, constraints.maxHeight) {
                    rowPlaceable.place(rowX, rowY)
                    menu.place(28.dp.roundToPx(), menuY)
                }
            }
        }
    }
}

private const val LIFT_SCALE = 1.03f
private const val LIFT_CLOSE = "닫기"
