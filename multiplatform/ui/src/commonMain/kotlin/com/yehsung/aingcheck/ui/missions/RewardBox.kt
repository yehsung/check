// 원본: Sources/CheckMobileKit/Me/MeRewardBoxView.swift @ f4f3281ee(폰 1.0.32)
//
// 미션 화면 맨 위 '받을 보상 6개 [모두 받기]'(판 22 · 대표 #d_zQiE4fInhgTI — 규칙은 MeStoreRewardBox.kt). 받을 것이 없으면 칸도 빈자리도 없다.
package com.yehsung.aingcheck.ui.missions

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.character.DevAingMission
import com.yehsung.aingcheck.core.stores.me.MeCharacterCards
import com.yehsung.aingcheck.core.stores.me.MeClaimBurst
import com.yehsung.aingcheck.core.stores.me.MeRewardBox
import com.yehsung.aingcheck.core.stores.me.MeRewardBoxText
import com.yehsung.aingcheck.core.stores.me.MeRewardClaim
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.claimBurstDidEnd
import com.yehsung.aingcheck.core.stores.me.claimReward
import com.yehsung.aingcheck.core.stores.me.rewardBox
import com.yehsung.aingcheck.core.stores.me.rewardBoxBurst
import com.yehsung.aingcheck.core.stores.me.rewardFailure
import com.yehsung.aingcheck.core.stores.me.rubyRewardFailure
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.shop.MeButton
import com.yehsung.aingcheck.ui.shop.MeButtonSize
import com.yehsung.aingcheck.ui.shop.MeType
import com.yehsung.aingcheck.ui.shop.MeType.digits
import com.yehsung.aingcheck.ui.shop.rememberPortrait
import com.yehsung.aingcheck.ui.shop.rememberRuby
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** [frozenBurstProgress] 는 스냅숏이 받기 연출을 한 시점에 세울 때만. */
@Composable
fun MeRewardBoxSection(store: MeStore, reduceMotion: Boolean = false, frozenBurstProgress: Float? = null, modifier: Modifier = Modifier) {
    val box = store.rewardBox
    val burst = if (reduceMotion) null else store.rewardBoxBurst
    // 마지막 것을 받아도 "+N" 이 다 떠오를 때까지 칸을 남긴다.
    if (box == null && burst == null) return
    MissionCard(modifier.testTag(MissionTags.REWARDS)) {
        Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
            Header(store, box)
            val characters = box?.characters.orEmpty()
            val showsRuby = box?.ruby != null || burst != null
            characters.forEachIndexed { index, row ->
                CharacterLine(store, row)
                if (index < characters.lastIndex || showsRuby) HorizontalDivider(thickness = AingDimens.hairline, color = AingTheme.colors.separator)
            }
            if (showsRuby) RubyLine(store, box?.ruby, burst, frozenBurstProgress)
        }
    }
}

/** 아주 큰 글자에서는 단추가 글 아래로 내려간다. */
@Composable
private fun stacksButtons(): Boolean = LocalDensity.current.fontScale >= 1.5f

@Composable
private fun Header(store: MeStore, box: MeRewardBox?) {
    val c = AingTheme.colors
    val title: @Composable (Modifier) -> Unit = { modifier ->
        Row(modifier.semantics(mergeDescendants = true) { heading() }, horizontalArrangement = Arrangement.spacedBy(AingDimens.space1)) {
            Text(MeRewardBoxText.title, Modifier.alignByBaseline(), style = MeType.headline, color = c.label)
            if (box != null) Text(MeRewardBoxText.count(box.count), Modifier.alignByBaseline(), style = MeType.footnote.digits(), color = c.label2, maxLines = 1)
        }
    }
    val claimAll: @Composable () -> Unit = {
        if (box != null && box.showsClaimAll) {
            MeButton(
                MeText.claimAllButton, Modifier.testTag(MissionTags.REWARDS_ALL), size = MeButtonSize.Sm,
                enabled = store.rewardClaimRunning == null, isBusy = store.rewardClaimRunning == MeRewardClaim.All,
                contentDescription = MeRewardBoxText.claimAllAccessibility(box),
            ) { store.claimReward(MeRewardClaim.All) }
        }
    }
    if (stacksButtons()) {
        Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) { title(Modifier); claimAll() }
    } else {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space2)) { title(Modifier.weight(1f)); claimAll() }
    }
}

@Composable
private fun CharacterLine(store: MeStore, row: MeRewardBox.Character) {
    val name = MeCharacterCards.displayName(row.characterID)
    val claim = MeRewardClaim.Character(row.id)
    Line(
        title = name, detail = row.missionTitle, failure = store.rewardFailure(row),
        picture = { rememberPortrait(row.characterID)?.let { Image(it, contentDescription = null, modifier = Modifier.size(PICTURE)) } },
    ) {
        MeRowClaimButton(
            DevAingMission.claimAccessibility(name), inFlight = store.rewardClaimRunning == claim, enabled = store.rewardClaimRunning == null,
            modifier = Modifier.testTag(MissionTags.reward(row.id)),
        ) { store.claimReward(claim) }
    }
}

@Composable
private fun RubyLine(store: MeStore, ruby: MeRewardBox.Ruby?, burst: MeClaimBurst?, frozenBurstProgress: Float?) {
    Box(Modifier.fillMaxWidth()) {
        Line(
            title = ruby?.let { MeRewardBoxText.ruby(it.total) }.orEmpty(), detail = ruby?.detail.orEmpty(), failure = store.rubyRewardFailure,
            picture = { RubyIcon(rememberRuby(26f), 26.dp) },
        ) {
            if (ruby != null) {
                MeRowClaimButton(
                    MeText.claimAccessibility(ruby.total), inFlight = store.rewardClaimRunning == MeRewardClaim.Ruby,
                    enabled = store.rewardClaimRunning == null && burst == null,
                    modifier = Modifier.testTag(MissionTags.REWARDS_RUBY).hiddenWhile(burst?.let { it.serial to it.amount }),
                ) { store.claimReward(MeRewardClaim.Ruby) }
            }
        }
        if (burst != null) {
            MeClaimBurstView(burst.amount, burst.serial, Modifier.align(Alignment.CenterEnd), frozenBurstProgress) { store.claimBurstDidEnd(burst.serial) }
        }
    }
}

/** 그림 34 · 이름 + 미션 이름 · [받기]. */
@Composable
private fun Line(title: String, detail: String, failure: String?, picture: @Composable () -> Unit, button: @Composable () -> Unit) {
    val c = AingTheme.colors
    val words: @Composable (Modifier) -> Unit = { modifier ->
        Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            Box(Modifier.size(PICTURE).clearAndSetSemantics { }, contentAlignment = Alignment.Center) { picture() }
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = MeType.rowTitle.digits(), color = c.label)
                Text(failure ?: detail, style = MeType.caption, color = if (failure == null) c.label3Text else c.pending)
            }
        }
    }
    if (stacksButtons()) {
        Column(Modifier.fillMaxWidth().heightIn(min = LINE_MIN), verticalArrangement = Arrangement.spacedBy(AingDimens.space1)) { words(Modifier.fillMaxWidth()); button() }
    } else {
        Row(
            Modifier.fillMaxWidth().heightIn(min = LINE_MIN), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(AingDimens.space3),
        ) { words(Modifier.weight(1f)); button() }
    }
}

private val PICTURE = 34.dp
private val LINE_MIN = 48.dp
