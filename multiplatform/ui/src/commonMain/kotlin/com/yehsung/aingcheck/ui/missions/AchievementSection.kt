// 원본: Sources/CheckMobileKit/Me/MeAchievementViews.swift @ 3bd04bd (MeAchievementsSection · MeAchievementRow) · 0c3168bd(캐릭터 보상 줄 — 폰 1.0.18)
//
// 「누적 미션」(도전 미션) 카드 — 소제목 + 계열마다 한 줄. 사장님 확정(2026-10-19): 달성하면 [받기]가
// 생기고 누르면 받아진다. 이 파일은 **그림만** 그린다 — 제목 · 보조 문장 · 보상 · 목표 · 순서는 전부 서버 응답이고(스토어 achievementSection),
// 판정도 스토어다. 그래서 이 파일에 미션 제목도, 50 · 20 · 10 같은 보상 숫자도 한 줄 없다.
//  · 받는 단추 · 받기 실패는 화면 맨 위 칸에만 있다(판 22 — RewardBox.kt).
//  · 불러오는 중 · 실패에도 **자리를 지킨다**(MeAchievementLayout.reservedHeight — 답이 오기 전에 아래 카드가 내려앉지 않게).
//  · 루비는 💎 글자가 아니라 RubyIcon + "+N"(사용자 결정 v0.3.64).
package com.yehsung.aingcheck.ui.missions

import com.yehsung.aingcheck.core.stores.me.MissionDestinations
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.achievements.AchievementStatus
import com.yehsung.aingcheck.core.stores.me.MeAchievementSection
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.achievementSection
import com.yehsung.aingcheck.core.stores.me.retryAchievements
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.icons.SfSymbols
import com.yehsung.aingcheck.ui.shop.MeLoadFailureRow
import com.yehsung.aingcheck.ui.shop.MeLoadingRow
import com.yehsung.aingcheck.ui.shop.MeProgressBar
import com.yehsung.aingcheck.ui.shop.MeType
import com.yehsung.aingcheck.ui.shop.MeType.digits
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import androidx.compose.foundation.Image
import com.yehsung.aingcheck.ui.shop.rememberPortrait

object MissionTags {
    const val RUBY_BALANCE = "missions-ruby-balance"
    const val ACHIEVEMENTS = "missions.achievements"
    const val DAILY = "missions.daily"
    /** 맨 위 '받을 보상' 칸 · [모두 받기] · 루비 줄의 [받기](판 22). */
    const val REWARDS = "missions.rewards"
    const val REWARDS_ALL = "missions.rewards.all"
    const val REWARDS_RUBY = "missions.rewards.ruby"
    fun reward(id: String) = "missions.rewards.$id"
    const val WEEKLY = "missions.weekly"
    const val EMPTY = "missions.empty"
    /** 받은 순간 떠오르는 '+N'(〔판 20〕 한 번만 — 다시 들어와도 없다). */
    const val BURST = "missions.burst"
    fun row(key: String) = "missions.row.$key"
}

/** 「누적 미션」 카드. 네 갈래: Hidden(카드째 없다) · Loading · Failed(자리를 지키고 [다시 시도]) · Loaded. */
@Composable
fun MeAchievementsSection(store: MeStore, modifier: Modifier = Modifier) {
    val section = store.achievementSection
    if (section == MeAchievementSection.Hidden) return
    MissionCard(modifier.testTag(MissionTags.ACHIEVEMENTS)) {
        Text(MeText.missionsTitle, style = MeType.headline, color = AingTheme.colors.label, modifier = Modifier.semantics { heading() })
        when (section) {
            MeAchievementSection.Hidden -> Unit
            MeAchievementSection.Loading, MeAchievementSection.Failed -> Column(Modifier.fillMaxWidth().heightIn(min = MeAchievementLayout.reservedHeight)) {
                if (section == MeAchievementSection.Failed) {
                    MeLoadFailureRow(MeText.missionsLoadFailed, isRetrying = store.achievementsState.isLoading) { store.retryAchievements() }
                } else {
                    MeLoadingRow(MeText.loading)
                }
            }
            is MeAchievementSection.Loaded -> Column(verticalArrangement = Arrangement.spacedBy(MeAchievementLayout.rowSpacing)) {
                section.rows.forEach { AchievementRow(store, it) }
            }
        }
    }
}

/** 카드 판(표면 · 모서리 22 · 안쪽 16 · 줄 사이 12). */
@Composable
internal fun MissionCard(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Column(
        modifier
            .fillMaxWidth()
            .background(AingTheme.colors.surface, RoundedCornerShape(AingDimens.groupRadius))
            .padding(AingDimens.cardPadding),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) { content() }
}

/** 미션 기호(SF 이름 → Material — 모르는 이름은 별). */
internal fun missionIcon(sfName: String): AppIcon = SfSymbols.icon(sfName) ?: AppIcon.StarFill

/**
 * 도전 미션 한 줄(계열 하나) — 아이콘 · 제목 + 보상("+50") · 진행 막대 · 보조 문장 + 오른쪽 상태.
 *  · 진행 중 → 오른쪽 "23/50" · 받을 수 있음 → 다 찬 막대 · 받음 → "✓ 받음"(체크 기호는 화면이 그린다).
 */
@Composable
private fun AchievementRow(store: MeStore, mission: AchievementStatus.Mission) {
    val state = mission.state
    MissionRow(
        modifier = Modifier.testTag(MissionTags.row(mission.key)),
        icon = missionIcon(MeText.missionIcon(mission.key)),
        // 캐릭터 보상 줄(개발에 찌든 아잉이 — 판 8)은 받는 캐릭터의 얼굴.
        portraitID = mission.characterID,
        title = mission.title,
        rewardChip = MeText.missionReward(mission.reward),
        fraction = mission.fraction,
        isClaimed = state == AchievementStatus.RowState.claimed,
        // 〔판 16 다음 · F12〕 찌르기 계열의 빈 보조 글은 '맥에서 할 수 있어요' — 나머지는 서버 글자 그대로.
        caption = MeText.achievementCaption(mission.series, mission.detail),
        progress = if (state == AchievementStatus.RowState.inProgress) MeText.missionProgress(mission) else null,
        claimedMark = if (state == AchievementStatus.RowState.claimed) MeText.claimedMark else null,
        accessibility = MeText.missionAccessibility(mission),
        onOpen = missionOpenAction(if (state == AchievementStatus.RowState.inProgress) { isOpen -> MissionDestinations.achievement(mission.key, isOpen) } else null, store),
    )
}

/** 미션 한 줄의 그림(이벤트 · 일일 · 누적이 같은 모양). 받는 단추 · 실패 글 · 연출은 여기 없다 — 화면 맨 위 칸([MeRewardBoxSection])에만 있다. */
@Composable
internal fun MissionRow(
    modifier: Modifier,
    icon: AppIcon,
    title: String,
    rewardChip: String?,
    fraction: Double,
    isClaimed: Boolean,
    caption: String,
    progress: String?,
    claimedMark: String?,
    accessibility: String,
    /** 〔판 16 · 17번〕 아직 안 한 줄을 누르면 그 게임 · 할 일로 간다(없으면 누를 수 없는 줄 그대로). 새 표시는 없다. */
    onOpen: (() -> Unit)? = null,
    /** 캐릭터 보상 줄이면 그 캐릭터 id — 아이콘 칸에 초상을 그린다. */
    portraitID: String? = null,
) {
    val c = AingTheme.colors
    val tint = if (isClaimed) c.working else c.accent
    Box(
        modifier
            .fillMaxWidth()
            .heightIn(min = MeAchievementLayout.rowMinHeight)
            .then(if (onOpen != null) Modifier.clickable(role = Role.Button, onClickLabel = MissionOpenText.clickLabel, onClick = onOpen) else Modifier),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .padding(vertical = AingDimens.space1)
                .semantics(mergeDescendants = true) { contentDescription = accessibility },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(AingDimens.space3),
        ) {
            // 〔새 디자인 2단계 · C09〕 아이콘 타일 없앰 — 맨 기호 22 `label3`(받은 줄은 근무 초록 그대로 — 다 했다는 뜻). 캐릭터 보상 줄은 초상 그대로.
            val glyph = if (isClaimed) c.working else c.label3
            Box(Modifier.size(30.dp).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
                if (portraitID != null) {
                    val art = rememberPortrait(portraitID)
                    if (art != null) Image(art, contentDescription = null, modifier = Modifier.size(28.dp)) else AingIcon(icon, contentDescription = null, size = 22.dp, tint = glyph)
                } else {
                    AingIcon(icon, contentDescription = null, size = 22.dp, tint = glyph)
                }
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(AingDimens.space1)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
                    Text(title, style = MeType.rowTitle, color = c.label, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                    if (rewardChip != null) MeRewardAmount(rewardChip) { tint }
                }
                MeProgressBar(fraction, done = isClaimed, thin = true)
                // 보조 문장이 비어도 자리는 비워 둔다 — 받는 순간 "✓ 받음"이 서면서 제목 · 막대가 밀려 올라가지 않게.
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
                    Text(caption, style = MeType.caption, color = c.label3Text, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                    if (claimedMark != null) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            AingIcon(AppIcon.Check, contentDescription = null, size = 12.dp, tint = c.working)
                            Text(claimedMark, style = MeType.caption.copy(fontWeight = FontWeight.Bold), color = c.working)
                        }
                    } else if (progress != null) {
                        Text(progress, style = MeType.caption.copy(fontWeight = FontWeight.SemiBold).digits(), color = c.label2)
                    }
                }
            }
        }
    }
}
