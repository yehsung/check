// 원본: 없음 — 〔판 14 · A48 · #d_cE8xEARbAKGx · 운영 #d_cT61l3wPIo3I(스위치 꺼짐)〕 설정 > '내 주간 목표'(안드로이드가 먼저 — 아이폰 · 맥은 android-v14-a48-done.md).
// 한 주에 일할 시간 1~168(그룹 목표 고르개와 같은 모양 · 같은 범위) + [저장] + [내 목표 없애기](`p_hours:null`). 어두운 · 밝은 모드는 색만 다르다(#r_HxsSbcUerv2o).
package com.yehsung.aingcheck.ui.screens.settingscommon

import com.yehsung.aingcheck.ui.screens.session.LocalDesktopWording
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import com.yehsung.aingcheck.core.stores.now.WeeklyGoalStore
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalRules
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalText
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalWire
import com.yehsung.aingcheck.ui.screens.session.StepperButtons
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch

object WeeklyGoalTags {
    const val ROW = "settings-weekly-goal"
    const val SCREEN = "weekly-goal-screen"
    const val PREVIEW = "weekly-goal-preview"
    const val VALUE = "weekly-goal-value"
    const val SAVE = "weekly-goal-save"
    const val CLEAR = "weekly-goal-clear"
    const val NOTICE = "weekly-goal-notice"
}

/** 화면 판정(순수 — 세 기기 같은 답). */
object WeeklyGoalScreenRules {
    /** 디버그 빌드에서 스위치가 꺼진 채 미리 보는 중인가(맨 위 한 줄). */
    fun showsPreviewLine(preview: Boolean, enabled: Boolean?): Boolean = preview && enabled == false

    /** [내 목표 없애기]는 내 목표가 있을 때만. */
    fun showsClear(goalHours: Int?): Boolean = goalHours != null

    /** [저장]은 고른 값이 지금 내 목표와 다를 때만 누를 수 있다(같은 값을 다시 쓰지 않는다). */
    fun canSave(selected: Int, goalHours: Int?, isSaving: Boolean): Boolean = !isSaving && selected in WeeklyGoalWire.hoursRange && selected != goalHours
}

@Composable
fun WeeklyGoalScreen(store: WeeklyGoalStore, modifier: Modifier = Modifier, scrollable: Boolean = true) {
    val colors = AingTheme.colors
    val goal = store.goal
    // 처음 받은 값으로 한 번 놓는다(내 목표 → 고리의 그룹 목표 → 40). 저장 전에는 서버에 쓰지 않는다.
    var hours by rememberSaveable(goal != null) { mutableIntStateOf(WeeklyGoalRules.suggestedHours(goal)) }
    DisposableEffect(store) {
        store.settingsDidAppear()
        onDispose { store.clearNotice() }
    }
    val scope = rememberCoroutineScope()
    val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
    Column(
        modifier.fillMaxWidth().background(colors.background).then(scroll).padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing)
            .testTag(WeeklyGoalTags.SCREEN),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        if (WeeklyGoalScreenRules.showsPreviewLine(store.preview, goal?.enabled)) {
            InlineNotice(WeeklyGoalText.previewLine, NoticeKind.Info, Modifier.testTag(WeeklyGoalTags.PREVIEW))
        }
        Text(
            WeeklyGoalText.lede,
            style = MaterialTheme.typography.bodySmall,
            color = colors.label2,
            modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
        )
        AingCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f).semantics(mergeDescendants = true) { stateDescription = "${hours}시간" }) {
                    Text(WeeklyGoalText.stepperLabel, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                    Text("${hours}시간", style = MaterialTheme.typography.headlineSmall, color = colors.label, modifier = Modifier.testTag(WeeklyGoalTags.VALUE))
                }
                StepperButtons(
                    onMinus = { hours = (hours - 1).coerceIn(WeeklyGoalWire.hoursRange) },
                    onPlus = { hours = (hours + 1).coerceIn(WeeklyGoalWire.hoursRange) },
                    canMinus = hours > WeeklyGoalWire.hoursRange.first && !store.isSaving,
                    canPlus = hours < WeeklyGoalWire.hoursRange.last && !store.isSaving,
                )
            }
            if (goal?.goalHours == null) {
                Text(WeeklyGoalText.noGoalLine, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            }
        }
        store.notice?.let { InlineNotice(it.text, if (it.isError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(WeeklyGoalTags.NOTICE)) }
        AingButton(
            WeeklyGoalText.save,
            AingButtonKind.Filled,
            onClick = { scope.launch { store.save(hours) } },
            modifier = Modifier.testTag(WeeklyGoalTags.SAVE),
            enabled = goal != null && WeeklyGoalScreenRules.canSave(hours, goal.goalHours, store.isSaving),
            busy = store.isSaving,
            fillsWidth = true,
        )
        if (WeeklyGoalScreenRules.showsClear(goal?.goalHours)) {
            AingButton(
                WeeklyGoalText.clear,
                AingButtonKind.Plain,
                onClick = { scope.launch { store.save(null) } },
                modifier = Modifier.testTag(WeeklyGoalTags.CLEAR),
                enabled = !store.isSaving,
                fillsWidth = true,
            )
        }
        // 〔판 22〕 설정 첫 화면에서 옮겨 온 폰 근무 설명(Windows 는 없다).
        if (!LocalDesktopWording.current) WorkNotes(Modifier.padding(top = AingDimens.space2))
    }
}
