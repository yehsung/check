// 원본: Sources/CheckMobileKit/Me/MeTab.swift @ 3bd04bd (MeHomeView · MeStageCard · MeMenuGroup · MeMenuRowContent)
// 원본: Sources/CheckMobileKit/Me/MeRecordsViews.swift @ 3bd04bd (MeRecordsCard · MeGrassCard · MeRhythmSection · MeRhythmGrid)
// 원본: Sources/CheckMobileKit/Me/MeMissionsView.swift:40-100 @ 3bd04bd (MeMissionsRow — 루트 [미션] 줄. 미션 화면 본문은 W4-c ui/missions)
//
// 나 탭 루트(SPEC-ios §3.6 · w15): **무대**(착용 캐릭터 · 이름 · 팀 · 센터 · 큰 루비 칩 · 근무 상태 · [캐릭터 바꾸기][상점]) → [미션] 줄 →
// **기록**(지난주 회고 + 근무 리듬) → **잔디**(12주 근무 · AI 토큰) → **AI 리밋** → 프로필 · 제보 · 설정 그룹.
// 하위 화면은 [open] 으로 연다(조립 K11 — Android 는 NavController, 데스크톱은 페이지). 화면은 판정을 품지 않는다(MeHomeRules).
// 무대 왼쪽 칸은 [MeStageContent] 자리다(W5-c 살아 있는 미리보기가 채운다 — MeStageSlot).
package com.yehsung.aingcheck.ui.screens.me

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.insights.WorkRhythmHeatmap
import com.yehsung.aingcheck.core.rules.insights.WorkDailyGrid
import com.yehsung.aingcheck.core.stores.me.MeDestination
import com.yehsung.aingcheck.core.stores.me.MeGrassAxis
import com.yehsung.aingcheck.core.stores.me.MeStageMood
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.equippedCharacterID
import com.yehsung.aingcheck.core.stores.me.hasUnseenFeedbackReply
import com.yehsung.aingcheck.core.stores.me.missionClaimableCount
import com.yehsung.aingcheck.core.stores.me.retroForDisplay
import com.yehsung.aingcheck.core.stores.me.showsMissionsRow
import com.yehsung.aingcheck.ui.components.AingPullRefresh
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.ContributionAxis
import com.yehsung.aingcheck.ui.components.ContributionGridCanvas
import com.yehsung.aingcheck.ui.components.ContributionLevels
import com.yehsung.aingcheck.ui.components.RubyBalanceChip
import com.yehsung.aingcheck.ui.components.RubyChipStyle
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.groups.groupPhotosShown
import com.yehsung.aingcheck.ui.screens.settingscommon.AingChipLabel
import com.yehsung.aingcheck.ui.screens.settingscommon.CenterBadge
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.settingscommon.LocalScreenArt
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.Dp
import com.yehsung.aingcheck.core.rules.achievements.HeaderStreakCopy
import com.yehsung.aingcheck.core.stores.me.dailyMissionRows
import com.yehsung.aingcheck.core.stores.me.loadRecords
import com.yehsung.aingcheck.core.stores.me.showsWeeklyWork
import com.yehsung.aingcheck.core.stores.me.streakDays
import com.yehsung.aingcheck.ui.components.kit.AingCard
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.CharacterStageCard
import com.yehsung.aingcheck.ui.components.kit.CountBadge
import com.yehsung.aingcheck.ui.components.kit.GlassIconButton
import com.yehsung.aingcheck.ui.components.kit.HeaderPill
import com.yehsung.aingcheck.ui.components.kit.ProgressBar
import com.yehsung.aingcheck.ui.components.kit.RowChevron
import com.yehsung.aingcheck.ui.components.kit.ScreenHeader
import com.yehsung.aingcheck.ui.components.kit.StagePlacement
import com.yehsung.aingcheck.ui.components.kit.StageSlotGeometry
import com.yehsung.aingcheck.ui.components.kit.StepBar
import com.yehsung.aingcheck.ui.components.kit.WorkingLabel
import com.yehsung.aingcheck.ui.components.kit.AingButton as KitButton
import com.yehsung.aingcheck.ui.components.kit.GroupRow as KitGroupRow
import com.yehsung.aingcheck.ui.components.kit.InsetGroup as KitInsetGroup
import com.yehsung.aingcheck.ui.theme.AingType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlin.math.max
import com.yehsung.aingcheck.core.rules.insights.WorkRhythmWeekText
import com.yehsung.aingcheck.core.rules.insights.addingLive
import com.yehsung.aingcheck.core.stores.me.setRhythmWeekOffset
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import androidx.compose.ui.semantics.clearAndSetSemantics

/**
 * 나 탭 루트.
 * @param presence 내 근무 상태(MeHomeRules.presence — 지금 탭 내 카드 → 위젯 스냅숏 → null). 조립이 NowStore 에서 넘긴다.
 * @param myGroups 〔판 10 · WP-03〕 '내 그룹' 줄([MeHomeRules.myGroupsRow] — 그룹 화면 문이 열렸을 때만). null 이면 지금처럼 팀 이름 줄.
 * @param stage 무대 자리(기본 정지 초상 — W5-c 가 살아 있는 미리보기로 바꾼다).
 * @param open 하위 화면 열기(Swift `router.push(_, on: .me)`).
 * @param scope 다시 시도·당겨서 새로고침이 띄우는 자리(화면 수명 스코프 — rememberCoroutineScope).
 * @param cakeGiftRow 생일 선물 '다시 열기' 줄 자리(W4-c 몫 — 무대 바로 아래).
 */
@Composable
fun MeHomeScreen(
    store: MeStore,
    presence: MeStageMood?,
    open: (MeDestination) -> Unit,
    scope: CoroutineScope,
    modifier: Modifier = Modifier,
    stage: MeStageContent = MeStageDefaults.Static,
    cakeGiftRow: @Composable () -> Unit = {},
    scrollable: Boolean = true,
    myGroups: MeMyGroupsRow? = null,
    /** 〔판 13 · B04〕 당겨서 새로고침(폰 조립이 넘긴다 — 아이폰 MeTab `.refreshable { refreshRoot() }`). null 이면 당기기 없음(Windows · 스냅숏). */
    onPullRefresh: (suspend () -> Unit)? = null,
    /** 〔새 디자인 C13〕 목록 끝 아래 여백. 폰은 떠 있는 탭 막대 자리 + 24(LocalShellContentBottom), 기본은 옛 여백(Windows · 스냅숏). */
    contentBottom: Dp = AingDimens.space6,
) {
    val colors = AingTheme.colors
    val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
    val pull = onPullRefresh?.takeIf { scrollable }
    AingPullRefresh(pull, modifier) { Column(
        (if (pull != null) Modifier.fillMaxSize() else modifier)
            .background(colors.background)
            .then(scroll)
            .padding(bottom = contentBottom),
    ) {
        // 〔새 디자인 2단계 · SCREENS §5 · 시안 a-me〕 머리 '나' + 톱니 원 단추(C05 · C11) → 무대(C18) → 미션 카드 → 이번 주 근무 + 잔디 → AI 리밋 → 메뉴.
        ScreenHeader(MeScreenText.tabTitle, trailing = {
            // 〔판 18 · 맑은 유리 6번〕 나 탭 설정은 유리 원(게임 판 화면의 원 단추는 그대로).
            GlassIconButton(AppIcon.Settings, MeText.settingsTitle, onClick = { open(MeDestination.Settings) }, modifier = Modifier.testTag(MeHomeTags.SETTINGS_GEAR), liquid = true)
        })
        Column(Modifier.padding(horizontal = AingDimens.sideMargin), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            MeStageCard(store, MeHomeRules.characterMood(presence), stage, open, scope, Modifier.testTag(MeAnchor.Header.tag), myGroups)
            cakeGiftRow()
            // INV-MeTab-1dd608f6 이식: 1.0.13 「일일 미션」 절은 **여기 두지 않는다**("나 탭에 미션들 쭈루룩 다 나열하니까 칸이 너무 길어져 —
            //   미션 창 버튼 두고 그거 누르면 미션 페이지 따로" 사용자 지시). 루트에는 [미션] 카드 하나만 남고(숫자 둘 — 오늘 완료 · 주간 남은 시간),
            //   받을 것은 카드 머리 배지가 말한다(missionClaimableCount = 일일 + 누적 + 주간). 줄 목록은 [미션] 화면 안(W4-c).
            if (store.showsMissionsRow) MeMissionsCard(store, onOpen = { open(MeDestination.Missions) }, modifier = Modifier.testTag(MeAnchor.Missions.tag))
            // 〔대표-07 ①〕 지난주 회고 · 근무 리듬은 잔디 상세로 옮겼다(GrassDetailScreen 맨 아래 — MeRecordsCard). 루트는 이번 주 근무 + 잔디 한 장.
            MeWeekCard(store, open, scope, Modifier.testTag(MeAnchor.Records.tag))
            MeAILimitsCard(store.aiLimits, MeText.retry, onRetry = { scope.launch { store.aiLimits.load() } }, modifier = Modifier.testTag(MeAnchor.AILimits.tag))
            MeMenuGroup(MeHomeRules.menuRows(store.hasUnseenFeedbackReply), open, Modifier.testTag(MeAnchor.Menu.tag))
        }
    } }
}

// ---------------------------------------------------------------- 무대

/**
 * 무대 카드(C18 · 시안 a-me `.hero.me` · `.prof`): 캐릭터(오른쪽 46 · 카드 위 32)가 카드 **뒤**에 서고, 카드 안쪽 16 에
 * 이름(`type26` 700) → 그룹 이름(`type15` 500 `label2` — 그룹 문이 열렸으면 누르면 내 그룹) → 칩 줄(루비 작은 머리 알약 · 근무 글)
 * → (머리 실패면 다시 시도) → 2열 [캐릭터 바꾸기][상점](sec · 44). 발밑 빛 · 그림자 없음.
 */
@Composable
internal fun MeStageCard(
    store: MeStore,
    mood: CharacterMood?,
    stage: MeStageContent,
    open: (MeDestination) -> Unit,
    scope: CoroutineScope,
    modifier: Modifier = Modifier,
    myGroups: MeMyGroupsRow? = null,
) {
    val spec = MeStageSpec(characterId = store.equippedCharacterID, mood = mood, artSize = StagePlacement.Me.artSize, floor = false, shadow = false)
    CharacterStageCard(
        StagePlacement.Me,
        // 자리 크기는 무대 계약(StageSlotGeometry · MeStageSpec)이 정한다 — 내용(정지 초상 · 살아 있는 미리보기)이 무엇이든 카드 배치가 흔들리지 않는다.
        character = { m -> stage(spec, m.testTag(MeStageTags.SLOT)) },
        // 그림 칸 위 끝이 머리줄 위 끝보다 올라가면 스크롤 칸 위에서 잘린다(여우 귀 — 몸 상자 위로 솟는 캐릭터). 시안 위 32 에 12 를 더해 칸이 화면 안에 선다.
        modifier = Modifier.padding(top = MeStageLayout.extraTop),
        cardModifier = modifier,
        padding = PaddingValues(AingDimens.cardPadding),
    ) {
        MeStageIdentity(store, mood, open, myGroups)
        if (MeHomeRules.showsHeaderRetry(store.headerState)) {
            LoadFailureRow(MeText.headerLoadFailed, MeText.retry, isRetrying = store.headerState.isLoading, modifier = Modifier.padding(top = 8.dp)) {
                scope.launch { store.loadHeader() }
            }
        }
        Row(Modifier.padding(top = AingDimens.cardPadding), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            KitButton(MeText.changeCharacter, { open(MeDestination.Characters) }, Modifier.weight(1f),
                kind = ButtonKind.Secondary, size = ButtonSize.Md, fillsWidth = true, icon = AppIcon.AccountBox, maxLines = 1)
            KitButton(MeText.shopTitle, { open(MeDestination.Shop) }, Modifier.weight(1f),
                kind = ButtonKind.Secondary, size = ButtonSize.Md, fillsWidth = true, icon = AppIcon.ShoppingBag, maxLines = 1)
        }
    }
}

object MeStageTags {
    const val SLOT = "me-stage-slot"
}

/** 나 탭 무대 자리 덧값. */
object MeStageLayout {
    /** 시안 위 32 에 더하는 여백 — 그림 칸(카드 위 끝 − 107)이 머리줄(66) 위 끝을 넘지 않게(카드 위 끝 = 66 + 32 + 12 = 110). */
    val extraTop: Dp = 12.dp
}

@Composable
private fun MeStageIdentity(store: MeStore, mood: CharacterMood?, open: (MeDestination) -> Unit, myGroups: MeMyGroupsRow? = null) {
    val colors = AingTheme.colors
    val email = store.context.sessionStore.profile?.email
    val name = MeHomeRules.identityName(store.displayName, store.headerState.hasLoaded, email)
    // 이름 줄은 무대 캐릭터 몸 왼쪽에서 멈춘다(몸 아래 끝 = 카드 위 끝 + 48 — 이름 줄 높이와 겹친다. 아이폰 유리 판은 몸이 흐리게 비친다).
    // 그룹 줄은 몸 아래 끝보다 아래라 카드 폭을 다 쓴다('내 그룹 3개 · 이름' 이 몸 옆 좁은 칸에 갇히면 수까지 말줄임된다).
    val nameEnd = StageSlotGeometry.bodyLeftFromEnd(StagePlacement.Me) - AingDimens.cardPadding + 8.dp
    Column(Modifier.padding(start = 4.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(name, style = AingType.type26.copy(fontWeight = FontWeight.Bold), color = colors.label, maxLines = 2, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(end = nameEnd))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (myGroups == null) {
                Text(store.teamName ?: MeText.noTeam, style = AingType.type15.copy(fontWeight = FontWeight.Medium), color = colors.label2, maxLines = 1,
                    overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
            } else {
                // 〔판 10 · WP-03〕 그룹 화면 문이 열렸다 — 팀 이름 자리가 '내 그룹' 줄이 된다(누르면 내 그룹 목록, B안).
                MeMyGroupsLine(myGroups, onOpen = { open(MeDestination.Groups) }, modifier = Modifier.weight(1f, fill = false))
            }
            CenterBadge(store.centerServerValue)
        }
    }
    // 칩 줄(시안 `.pchips` — 위 12 · 사이 10): 루비 작은 머리 알약(누르면 상점) · 근무 글(근무 중 · 끊김만 — 쉬는 중은 말하지 않는다).
    Row(Modifier.padding(top = AingDimens.rowSpacing, start = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        RubyBalanceChip(
            count = store.rubyBalance,
            art = LocalScreenArt.current.ruby(RubyChipStyle.HeaderSmall.gem.value),
            style = RubyChipStyle.HeaderSmall,
            onClick = { open(MeDestination.Shop) },
        )
        MeStatusLine(store, mood)
    }
}

/** 〔판 10 · WP-03〕 '내 그룹 3개 · 고른 그룹 ›'(누르면 내 그룹 목록). 좁으면 꼬리(이름)만 말줄임 — 수는 머리에 있어 늘 보인다. */
@Composable
private fun MeMyGroupsLine(row: MeMyGroupsRow, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Row(
        modifier.clickable(role = Role.Button, onClick = onOpen).testTag(MeHomeTags.MY_GROUPS),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        // 〔판 13 · 그룹 사진 #19〕 폰만(Windows 는 앞머리가 없어 지금 줄 그대로). 누름 줄이 말을 합친다 — 표지 말은 숨김.
        if (row.showsGroupIcon && groupPhotosShown()) {
            GroupPhotoIcon(row.photoPath, row.summary, 18.dp, Modifier.padding(end = 4.dp))
        }
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = colors.label)) { append(row.title) }
                append(" · ")
                append(row.summary)
            },
            style = MaterialTheme.typography.bodyMedium,
            color = colors.label2,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        AingIcon(AppIcon.ChevronRight, contentDescription = null, size = 14.dp, tint = colors.label3)
    }
}

/** 나 탭 루트 시험 꼬리표. */
object MeHomeTags {
    /** 〔판 10 · WP-03〕 '내 그룹' 줄. */
    const val MY_GROUPS = "me-my-groups"
    /** 〔B13〕 머리 톱니 = 설정으로 가는 하나뿐인 길. 읽는 말 '설정'. */
    const val SETTINGS_GEAR = "me-settings-gear"
}

/**
 * 근무 글(C17 `WorkingLabel` — 시안 `.live`): 근무 중 = 민트 점 + '근무 중' · 끊김 = 대기색 점 + 글. 쉬는 중 · 모름은 글을 세우지 않는다
 * (시안은 근무 중만 칩 줄에 선다 — '민트는 근무 중만'). 착용 캐릭터 이름 줄은 없앴다 — 착용값을 못 읽었을 때만 그 사실을 대기색 한 줄로 말한다.
 */
@Composable
private fun MeStatusLine(store: MeStore, mood: CharacterMood?) {
    val colors = AingTheme.colors
    when (mood) {
        CharacterMood.Working -> MeText.stageStatus(MeStageMood.working)?.let { WorkingLabel(it, colors.working) }
        CharacterMood.Lost -> MeText.stageStatus(MeStageMood.lost)?.let { WorkingLabel(it, colors.pending) }
        CharacterMood.Off, CharacterMood.Plain, null -> Unit
    }
    val (wear, kind) = MeHomeRules.wearLine(store.equippedLoaded, store.equippedLoadFailed, store.equippedCharacterID)
    if (kind == MeWearKind.Failed) {
        Text(wear, style = AingType.type13, color = colors.pending, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

// ---------------------------------------------------------------- [미션] 카드

/**
 * 루트 [미션] 카드(시안 a-me `.mis` — 안쪽 위 14 · 좌우 18 · 아래 16): 머리 = 체크 목록 기호 `accent` 20 + '미션' `type16` 600 · 받을 것 배지(C07) · ›
 * → 2열(1 : 1.25, 사이 18): [오늘 · 3/6 완료 · 칸 막대] [주간 20시간 보상까지 · 4시간 12분 · 막대]. 카드 전체가 미션 화면을 연다.
 * 숫자는 스토어가 이미 읽은 값(일일 줄 · 이번 주 근무)만 — 없으면 그 칸을 세우지 않는다(지어내지 않는다). 받을 것이 있다는 사실은 배지와 읽는 말 둘이 말한다.
 */
@Composable
internal fun MeMissionsCard(store: MeStore, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val claimable = store.missionClaimableCount
    val (hint, isBadge) = MeHomeRules.missionsTrailing(claimable)
    val daily = MeHomeRules.missionDaily(store.dailyMissionRows)
    val weekly = MeHomeRules.missionWeekly(store.weeklyWork, store.showsWeeklyWork)
    val (source, pressed) = rememberCardPress()
    AingCard(
        modifier
            .clickable(interactionSource = source, indication = null, role = Role.Button, onClick = onOpen)
            .semantics(mergeDescendants = true) { contentDescription = MeHomeRules.missionsCardSpoken(daily, weekly, if (isBadge) hint else null) },
        padding = 0.dp,
        spacing = 0.dp,
    ) {
        Column(
            Modifier.fillMaxWidth().background(if (pressed) colors.pressedOverlay else androidx.compose.ui.graphics.Color.Transparent)
                .padding(start = 18.dp, end = 18.dp, top = 14.dp, bottom = 16.dp),
        ) {
            Row(Modifier.fillMaxWidth().heightIn(min = 24.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                AingIcon(AppIcon.Checklist, contentDescription = null, size = 20.dp, tint = colors.accent)
                Text(MeText.missionsPageTitle, style = AingType.type16Strong, color = colors.label, modifier = Modifier.weight(1f))
                if (isBadge) CountBadge(claimable)
                RowChevron()
            }
            if (daily != null || weekly != null) {
                Row(Modifier.fillMaxWidth().padding(top = AingDimens.rowSpacing), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                    if (daily != null) {
                        MissionColumn(MeHomeRules.missionDailyCaption, Modifier.weight(1f)) {
                            Text(
                                buildAnnotatedString {
                                    append("${daily.done}")
                                    withStyle(SpanStyle(fontSize = AingType.type15.fontSize, color = colors.label2)) { append(MeHomeRules.missionDailyTail(daily.total)) }
                                },
                                style = AingType.type22.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"), color = colors.label, maxLines = 1,
                            )
                            StepBar(daily.total, daily.done, Modifier.padding(top = 6.dp))
                        }
                    }
                    if (weekly != null) {
                        MissionColumn(weekly.title, Modifier.weight(1.25f)) {
                            Text(weekly.value, style = AingType.type22.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"), color = colors.label, maxLines = 1)
                            ProgressBar(weekly.fraction, Modifier.padding(top = 6.dp))
                        }
                    }
                }
            } else if (!isBadge) {
                Text(hint, style = AingType.type13, color = colors.label2, modifier = Modifier.padding(top = 6.dp))
            }
        }
    }
}

@Composable
private fun MissionColumn(caption: String, modifier: Modifier, content: @Composable () -> Unit) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(caption, style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = AingTheme.colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
        content()
    }
}

/** 카드 전체 눌림(pressedOverlay — 줄 · 카드 전체는 불투명도가 아니라 덮개). */
@Composable
private fun rememberCardPress(): Pair<MutableInteractionSource, Boolean> {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    return source to pressed
}

// ---------------------------------------------------------------- 기록(지난주 회고 + 리듬)

@Composable
internal fun MeRecordsCard(store: MeStore, scope: CoroutineScope, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val state = store.recordsState
    val retro = if (state.hasLoaded) store.retroForDisplay else null
    val phase = MeHomeRules.recordsPhase(state)
    // 〔새 디자인 2단계 · 대표-07 ①〕 나 탭 루트에서 잔디 상세 맨 아래로 옮긴 카드(C08 — 반지름 24 · 테 · 위 빛). 안의 짜임은 그대로.
    AingCard(modifier) {
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(MeText.retroTitle, style = MaterialTheme.typography.titleMedium, color = colors.label, modifier = Modifier.weight(1f).semantics { heading() })
                // 〔판 10 · 검토〕 목표 없는 회고(group 개인)는 칩이 없다 — % 없이 시간만.
                if (retro != null) MeText.retroChip(retro)?.let { chip ->
                    if (retro.metGoal) AingChipLabel(chip, tint = colors.working)
                    else AingChipLabel(chip, tint = colors.label2, background = colors.fill)
                }
            }
            if (retro != null) {
                Text(MeText.retroHeadline(retro), style = MaterialTheme.typography.headlineSmall, color = colors.label, modifier = Modifier.padding(top = 2.dp))
                Text(MeText.retroSummaryLine(retro), style = MaterialTheme.typography.bodySmall, color = colors.label2)
            } else if (state.hasLoaded) {
                Text(MeText.noRetro, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
            }
        }
        Box(Modifier.fillMaxWidth().height(AingDimens.hairline).background(colors.separator))
        Column(Modifier.testTag(MeAnchor.Rhythm.tag), verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
            if (state.hasLoaded && store.rhythmWeeks.weekStarts.isNotEmpty()) {
                MeRhythmWeekly(store)
            } else {
                Text(MeText.heatmapTitle, style = MaterialTheme.typography.titleMedium, color = colors.label, modifier = Modifier.semantics { heading() })
                MeRhythmGrid(if (state.hasLoaded) store.heatmap else WorkRhythmHeatmap.empty, dimmed = phase != MeRecordsPhase.Ready)
                Text(MeHomeRules.rhythmCaption(phase, store.heatmap), style = MaterialTheme.typography.bodySmall, color = colors.label2)
            }
            if (phase == MeRecordsPhase.Failed) {
                LoadFailureRow(MeText.recordsFailed, MeText.retry, isRetrying = state.isLoading) { scope.launch { store.loadRecords() } }
            }
        }
    }
}

/**
 * 판 8(폰 1.0.18 · 맥 0.3.78 #d_V0mJ363LONEW) — 주별 근무 리듬: 머리 오른쪽 ◀ ▶ · 이번 주는 1분마다 진행 중 근무를 얹고 안 온 시간은 흐리게.
 */
@Composable
private fun MeRhythmWeekly(store: MeStore) {
    val colors = AingTheme.colors
    val offset = store.rhythmWeekOffset
    val weeks = store.rhythmWeeks
    val weekStart = weeks.weekStart(offset)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(WorkRhythmWeekText.title(offset, weekStart), style = MaterialTheme.typography.titleMedium, color = colors.label,
            modifier = Modifier.weight(1f).semantics { heading() })
        RhythmWeekButton(AppIcon.ChevronLeft, MeText.rhythmPreviousWeek, enabled = offset < weeks.maxOffset) { store.setRhythmWeekOffset(offset + 1) }
        RhythmWeekButton(AppIcon.ChevronRight, MeText.rhythmNextWeek, enabled = offset > 0) { store.setRhythmWeekOffset(offset - 1) }
    }
    val now = rememberNow(store.context.clock, 60).timeIntervalSince1970
    val base = weeks.heatmap(offset) ?: WorkRhythmHeatmap.empty
    val heatmap = if (offset == 0 && weekStart != null) base.addingLive(store.rhythmLiveStart, now, weekStart) else base
    Box(Modifier.clearAndSetSemantics { }) { MeRhythmGrid(heatmap, dimmed = false, futureFrom = WorkRhythmWeekText.futureFrom(offset, now)) }
    Text(WorkRhythmWeekText.caption(heatmap, offset), style = MaterialTheme.typography.bodySmall, color = colors.label2)
}

@Composable
private fun RhythmWeekButton(icon: AppIcon, label: String, enabled: Boolean, onClick: () -> Unit) {
    val colors = AingTheme.colors
    Box(
        Modifier.size(AingDimens.minimumTarget)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        AingIcon(icon, contentDescription = null, size = 18.dp, tint = if (enabled) colors.accent else colors.label3Text)
    }
}

/** 근무 리듬(요일 7 × 시 24). 칸 농도는 잔디와 같은 사다리(한 칸 3600초가 가장 진하다). [futureFrom] 부터의 빈 칸은 흐리게(이번 주 — 아직 안 온 시간). */
@Composable
internal fun MeRhythmGrid(heatmap: WorkRhythmHeatmap, dimmed: Boolean, futureFrom: Pair<Int, Int>? = null) {
    val colors = AingTheme.colors
    val type = MaterialTheme.typography.labelSmall
    val measurer = rememberTextMeasurer()
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val width = maxWidth.value
        val height = MeRhythmMetrics.height(width)
        Canvas(Modifier.fillMaxWidth().height(height.dp).semantics { }) {
            val d = density
            val cell = MeRhythmMetrics.cellSize(width) * d
            val gap = MeRhythmMetrics.GAP * d
            val left = MeRhythmMetrics.LABEL_WIDTH * d
            val top = MeRhythmMetrics.HOUR_LABEL_HEIGHT * d
            for (hour in MeRhythmMetrics.markedHours) {
                drawText(measurer.measure("$hour", type.copy(color = colors.label2)), topLeft = Offset(left + hour * (cell + gap), 0f))
            }
            for (day in 0 until WorkRhythmHeatmap.DAY_COUNT) {
                val y = top + day * (cell + gap)
                if (day % 2 == 0) {
                    val layout = measurer.measure(MeText.dayNames[day], type.copy(color = colors.label2))
                    drawText(layout, topLeft = Offset(0f, y + (cell - layout.size.height) / 2f))
                }
                for (hour in 0 until WorkRhythmHeatmap.HOUR_COUNT) {
                    val seconds = heatmap.buckets.getOrNull(day)?.getOrNull(hour) ?: 0L
                    val level = MeText.rhythmLevel(seconds)
                    val isFuture = futureFrom?.let { day > it.first || (day == it.first && hour >= it.second) } ?: false
                    val color = if (isFuture && level == 0) colors.fill.copy(alpha = colors.fill.alpha * 0.45f)
                    else if (level == 0 || dimmed) colors.fill
                    else ContributionAxis.Work.tint(colors).let { it.copy(alpha = it.alpha * ContributionLevels.opacity(level)) }
                    drawRoundRect(color, Offset(left + hour * (cell + gap), y), Size(cell, cell), CornerRadius(max(1.5f * d, cell * 0.22f)))
                }
            }
        }
    }
}

// ---------------------------------------------------------------- 이번 주 근무 + 잔디(13주 근무 · AI 토큰)

/**
 * 이번 주 근무 카드(시안 a-me `.work` — 안쪽 위 14 · 좌우 18 · 아래 18): 머리 = '이번 주 근무' `type13` 500 `label2` + 시간 `type26` 500
 * · 오른쪽 작은 머리 알약 '연속 N일'(불꽃 `accent` — 서버가 알려 줄 때만) → 2열 잔디(사이 18 · 제목 `type12` 500 `label2` · 근무 = 민트 · AI = 라벤더 4단계).
 * 잔디를 누르면 그 축의 잔디 상세(지난주 회고 · 근무 리듬도 거기 — 대표-07 ①). '잔디 자세히 보기' 줄은 없앴다(잔디 자체가 누르는 자리).
 */
@Composable
internal fun MeWeekCard(store: MeStore, open: (MeDestination) -> Unit, scope: CoroutineScope, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val loaded = store.recordsState.hasLoaded
    val week = MeHomeRules.weekWorkValue(store.weeklyWork, store.showsWeeklyWork)
    AingCard(modifier, padding = 0.dp, spacing = 0.dp) {
        Column(Modifier.fillMaxWidth().padding(start = 18.dp, end = 18.dp, top = 14.dp, bottom = 18.dp)) {
            Row(Modifier.fillMaxWidth().padding(bottom = 14.dp), verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(MeText.weeklyTitle, style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2, maxLines = 1)
                    Text(week, style = AingType.type26.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"), color = colors.label, maxLines = 1)
                }
                store.streakDays?.let { days ->
                    HeaderPill(Modifier.clearAndSetSemantics { contentDescription = HeaderStreakCopy.accessibilityLabel(days) }) {
                        AingIcon(AppIcon.LocalFireDepartmentFill, contentDescription = null, size = 15.dp, tint = colors.accent)
                        Text(MeHomeRules.streakPill(days), style = AingType.type13Strong, color = colors.label, maxLines = 1)
                    }
                }
            }
            Row(Modifier.testTag(MeAnchor.TokenGrass.tag), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                MeGrassBlock(
                    title = MeText.workGrassTitle,
                    axis = ContributionAxis.Work,
                    levels = if (loaded) MeGrassLevels.work(store.dailyGrid) else MeGrassLevels.blank(),
                    dimmed = !loaded,
                    summary = if (loaded) MeText.workGrassAccessibility(store.dailyGrid) else null,
                    onOpen = { open(MeHomeRules.grassDestination(MeGrassAxis.work)) },
                    modifier = Modifier.weight(1f),
                )
                if (store.showsTokenGrid) {
                    MeGrassBlock(
                        title = MeText.tokenGrassTitle,
                        axis = ContributionAxis.Token,
                        levels = if (loaded) MeGrassLevels.token(store.tokenGrid) else MeGrassLevels.blank(),
                        dimmed = !loaded,
                        summary = if (loaded) MeText.tokenGrassAccessibility(store.tokenGrid) else null,
                        onOpen = { open(MeHomeRules.grassDestination(MeGrassAxis.token)) },
                        modifier = Modifier.weight(1f),
                    )
                }
            }
            if (MeHomeRules.recordsPhase(store.recordsState) == MeRecordsPhase.Failed) {
                LoadFailureRow(MeText.recordsFailed, MeText.retry, isRetrying = store.recordsState.isLoading, modifier = Modifier.padding(top = 8.dp)) {
                    scope.launch { store.loadRecords() }
                }
            }
        }
    }
}

@Composable
private fun MeGrassBlock(
    title: String,
    axis: ContributionAxis,
    levels: List<List<Int?>>,
    dimmed: Boolean,
    summary: String?,
    onOpen: () -> Unit,
    modifier: Modifier,
) {
    val colors = AingTheme.colors
    Column(
        modifier
            .clickable(role = Role.Button, onClickLabel = MeText.grassOpenRow, onClick = onOpen)
            .semantics(mergeDescendants = true) { contentDescription = summary ?: title },
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(title, style = AingType.type12Regular, color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
        ContributionGridCanvas(levels, axis, Modifier.fillMaxWidth(), dimmed = dimmed)
    }
}

/** 잔디 단계(주 × 요일 — null = 미래 칸). 코어 격자(WorkDailyGrid · TokenDailyGrid)의 값을 사다리 단계로만 바꾼다. */
object MeGrassLevels {
    fun work(grid: WorkDailyGrid): List<List<Int?>> = List(grid.weeks) { week ->
        List(WorkRhythmHeatmap.DAY_COUNT) { day ->
            if (grid.isFuture(week, day)) null else MeText.gridLevel(grid.seconds[week][day], WorkDailyGrid.fullDaySeconds.toLong())
        }
    }

    fun token(grid: com.yehsung.aingcheck.core.rules.insights.TokenDailyGrid): List<List<Int?>> = List(grid.weeks) { week ->
        List(WorkRhythmHeatmap.DAY_COUNT) { day ->
            if (grid.isFuture(week, day)) null else MeText.gridLevel(grid.tokens[week][day], com.yehsung.aingcheck.core.rules.insights.TokenDailyGrid.fullDayTokens)
        }
    }

    /** 불러오기 전 빈 격자(13주 · 트랙만). */
    fun blank(weeks: Int = 13): List<List<Int?>> = List(weeks) { List(WorkRhythmHeatmap.DAY_COUNT) { 0 } }
}

// ---------------------------------------------------------------- 메뉴 그룹

/**
 * 메뉴 묶음(C09 — 시안 밖): 줄 50 · 맨 기호 22 `label3`(아이콘 타일 없앰) · 제목 `type16` 500 · 보조 글 `type15` `label2` · ›.
 * 제보 답장 배지는 숫자 배지(C07)와 같은 꼴의 글 배지다.
 */
@Composable
internal fun MeMenuGroup(rows: List<MeMenuRow>, open: (MeDestination) -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    KitInsetGroup(modifier) {
        rows.forEachIndexed { index, row ->
            KitGroupRow(
                dividerInset = if (index == rows.lastIndex) null else AingDimens.dividerInset,
                minHeight = 50.dp,
                onClick = { open(row.destination) },
            ) {
                AingIcon(row.icon, contentDescription = null, size = 22.dp, tint = colors.label3)
                Text(row.title, style = AingType.type16.copy(fontWeight = FontWeight.Medium), color = colors.label, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (row.showsReply) ReplyBadge(MeText.feedbackReplyBadge) else Text(row.detail, style = AingType.type15, color = colors.label2, maxLines = 1)
                RowChevron()
            }
        }
    }
}

/** 글 배지(C07 꼴 — 18 · 반지름 9 · accentFill + onAccentFill 11/700). */
@Composable
private fun ReplyBadge(text: String) {
    val colors = AingTheme.colors
    Box(Modifier.heightIn(min = 18.dp).background(colors.accentFill, RoundedCornerShape(9.dp)).padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
        Text(text, style = AingType.type11.copy(fontWeight = FontWeight.Bold), color = colors.onAccentFill, maxLines = 1)
    }
}
