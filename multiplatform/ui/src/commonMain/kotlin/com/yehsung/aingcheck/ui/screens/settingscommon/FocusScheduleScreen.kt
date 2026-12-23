// 원본: 아이폰 1.0.27(ios-1027-c 308f9931f) Sources/CheckMobileKit/Me/MeFocusScheduleView.swift — 정본 pics-1218 A11 절 · 그림 a11-dark/light.png
// 〔판 16 다음 · 미룬 A11 · 대표 #d_tovf0RgIypgx〕 설정 '안전' 집중 모드 줄 아래 '시간 정해 두기' › — 정한 시간에 집중 모드를 저절로 켠다.
// '내 주간 목표' 화면과 같은 틀: 설명 한 줄 → 묶음 한 장(시작 · 끝 · 요일) → 손으로 끈 때 한 줄 → [저장] · [정한 시간 끄기].
// 시간은 한국 시각(기기 시간대와 상관없이 — 분으로 다룬다) · 자정을 넘으면 끝 옆에 '다음 날' · 요일은 시작하는 날 기준.
// [저장] 전엔 서버에 쓰지 않는다. 저장되면 설정으로 돌아간다. 어두운 · 밝은 모드는 색만 다르다(#r_HxsSbcUerv2o).
// 시각 고르기: 아이폰은 줄 안 작은 고르개 → 안드로이드는 시각 알약을 누르면 아래 시트의 시계(24시간) + [확인].
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TimePickerDefaults
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.stores.messages.FocusScheduleRules
import com.yehsung.aingcheck.core.stores.messages.FocusScheduleText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.wire.models.FocusSchedule
import com.yehsung.aingcheck.ui.components.kit.AingSheet
import com.yehsung.aingcheck.ui.components.kit.AingSheetTitle
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch

object FocusScheduleTags {
    const val ROW = "settings-focus-schedule"
    const val SCREEN = "focus-schedule-screen"
    const val START = "focus-schedule-start"
    const val END = "focus-schedule-end"
    const val NEXT_DAY = "focus-schedule-next-day"
    const val SAVE = "focus-schedule-save"
    const val TURN_OFF = "focus-schedule-turn-off"
    const val NOTICE = "focus-schedule-notice"
    const val PICKER = "focus-schedule-picker"
    const val PICKER_DONE = "focus-schedule-picker-done"
    fun day(index: Int) = "focus-schedule-day:$index"
}

/** 시각 시트의 단추(안드로이드만 — 아이폰은 줄 안 고르개라 단추가 없다). */
object FocusSchedulePickerText {
    const val done = "확인"
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FocusScheduleScreen(store: MessagesStore, onClose: () -> Unit, modifier: Modifier = Modifier, scrollable: Boolean = true) {
    val colors = AingTheme.colors
    val saved = store.focusSchedule
    // 저장된 예약으로 한 번 놓는다(없으면 평일 22:00 ~ 7:00). [저장] 전에는 서버에 쓰지 않는다.
    val initial = saved ?: FocusScheduleRules.suggested
    var start by rememberSaveable { mutableIntStateOf(initial.startMin) }
    var end by rememberSaveable { mutableIntStateOf(initial.endMin) }
    var days by rememberSaveable { mutableIntStateOf(initial.days and FocusScheduleRules.EVERY_DAY) }
    var picking by rememberSaveable { mutableStateOf<String?>(null) }
    val saving = store.isSavingFocusSchedule
    val scope = rememberCoroutineScope()
    DisposableEffect(store) { onDispose { store.focusScheduleDidDisappear() } }
    // 서버 스위치가 내려갔다(저장 중 not_enabled · 다시 읽기) — 이 화면에 머물 까닭이 없다.
    LaunchedEffect(store.focusScheduleAvailable) { if (store.focusScheduleAvailable == false) onClose() }
    fun save(schedule: FocusSchedule) {
        scope.launch { if (store.saveFocusSchedule(schedule)) onClose() }
    }
    val draft = FocusSchedule(start, end, days, enabled = true)
    val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
    Column(
        modifier.fillMaxWidth().background(colors.background).then(scroll).padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing)
            .testTag(FocusScheduleTags.SCREEN),
        verticalArrangement = Arrangement.spacedBy(AingDimens.space3),
    ) {
        Text(
            FocusScheduleText.description,
            style = MaterialTheme.typography.bodySmall,
            color = colors.label2,
            modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
        )
        InsetGroup {
            GroupRow(divider = RowDivider.Card) {
                RowTitle(FocusScheduleText.start)
                Spacer(Modifier.weight(1f))
                TimePill(start, FocusScheduleText.start, enabled = !saving, tag = FocusScheduleTags.START) { picking = FocusScheduleTags.START }
            }
            GroupRow(divider = RowDivider.Card) {
                RowTitle(FocusScheduleText.end)
                Spacer(Modifier.weight(1f))
                if (FocusScheduleRules.crossesMidnight(start, end)) {
                    Text(
                        FocusScheduleText.nextDay, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                        modifier = Modifier.padding(end = AingDimens.space2).testTag(FocusScheduleTags.NEXT_DAY),
                    )
                }
                TimePill(end, FocusScheduleText.end, enabled = !saving, tag = FocusScheduleTags.END) { picking = FocusScheduleTags.END }
            }
            GroupRow(divider = RowDivider.None, minHeight = 60.dp) {
                RowTitle(FocusScheduleText.days)
                Spacer(Modifier.weight(1f).width(AingDimens.space2))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    FocusScheduleRules.weekdays.indices.forEach { index ->
                        DayChip(index, FocusScheduleRules.contains(days, index), enabled = !saving) { days = FocusScheduleRules.toggled(days, index) }
                    }
                }
            }
        }
        Text(
            FocusScheduleText.manualNote,
            style = MaterialTheme.typography.bodySmall,
            color = colors.label2,
            modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
        )
        store.focusScheduleNotice?.let { InlineNotice(it, NoticeKind.Error, Modifier.testTag(FocusScheduleTags.NOTICE)) }
        Column(Modifier.padding(top = AingDimens.space1), verticalArrangement = Arrangement.spacedBy(AingDimens.space1)) {
            AingButton(
                FocusScheduleText.save,
                AingButtonKind.Filled,
                onClick = { save(draft) },
                modifier = Modifier.testTag(FocusScheduleTags.SAVE),
                enabled = FocusScheduleRules.canSave(draft) && !saving,
                busy = saving,
                fillsWidth = true,
            )
            // 저장된 예약이 켜져 있을 때만 — 끄면 값은 남기고 enabled=false.
            if (saved != null && saved.enabled) {
                AingButton(
                    FocusScheduleText.turnOff,
                    AingButtonKind.Plain,
                    onClick = { save(saved.copy(enabled = false)) },
                    modifier = Modifier.testTag(FocusScheduleTags.TURN_OFF),
                    enabled = !saving,
                    fillsWidth = true,
                )
            }
        }
    }
    picking?.let { which ->
        val isStart = which == FocusScheduleTags.START
        val value = if (isStart) start else end
        val state = rememberTimePickerState(initialHour = value / 60, initialMinute = value % 60, is24Hour = true)
        AingSheet(onDismiss = { picking = null }, tag = FocusScheduleTags.PICKER) {
            AingSheetTitle(if (isStart) FocusScheduleText.start else FocusScheduleText.end)
            Spacer(Modifier.height(AingDimens.space3))
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                TimePicker(
                    state,
                    colors = TimePickerDefaults.colors(
                        clockDialColor = colors.fill,
                        clockDialSelectedContentColor = colors.onAccentFill,
                        clockDialUnselectedContentColor = colors.label,
                        selectorColor = colors.accentFill,
                        containerColor = colors.surface,
                        timeSelectorSelectedContainerColor = colors.accentFill,
                        timeSelectorUnselectedContainerColor = colors.fill,
                        timeSelectorSelectedContentColor = colors.onAccentFill,
                        timeSelectorUnselectedContentColor = colors.label,
                    ),
                )
            }
            Spacer(Modifier.height(AingDimens.space3))
            AingButton(
                FocusSchedulePickerText.done,
                AingButtonKind.Filled,
                onClick = {
                    val minute = state.hour * 60 + state.minute
                    if (isStart) start = minute else end = minute
                    picking = null
                },
                modifier = Modifier.testTag(FocusScheduleTags.PICKER_DONE),
                fillsWidth = true,
            )
        }
    }
}

@Composable
private fun RowTitle(text: String) {
    Text(text, style = MaterialTheme.typography.bodyLarge, color = AingTheme.colors.label, maxLines = 1)
}

/** 시각 알약 '22:00'(17 · tnum · fill 바탕) — 누르면 시트의 시계. 화면 읽기 '시작, 22:00'. */
@Composable
private fun TimePill(minute: Int, label: String, enabled: Boolean, tag: String, onClick: () -> Unit) {
    val colors = AingTheme.colors
    val text = FocusScheduleRules.clock(minute)
    Box(
        Modifier.sizeIn(minHeight = 44.dp).clip(RoundedCornerShape(8.dp)).clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = "$label, $text" }.testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text,
            style = MaterialTheme.typography.bodyLarge.copy(fontFeatureSettings = "tnum"),
            color = if (enabled) colors.label else colors.label3,
            modifier = Modifier.clip(RoundedCornerShape(8.dp)).background(colors.fill).padding(horizontal = 12.dp, vertical = 6.dp),
        )
    }
}

/** 요일 동그라미 30(고른 것 = accentFill · onAccentFill, 안 고른 것 = fill · label2) · 누름 영역 높이 44. 화면 읽기 '월요일'. */
@Composable
private fun DayChip(index: Int, on: Boolean, enabled: Boolean, onClick: () -> Unit) {
    val colors = AingTheme.colors
    Box(
        Modifier.sizeIn(minWidth = 30.dp, minHeight = 44.dp).clickable(enabled = enabled, role = Role.Checkbox, onClick = onClick)
            .semantics(mergeDescendants = true) {
                contentDescription = FocusScheduleText.weekdaySpoken(index)
                selected = on
            }
            .testTag(FocusScheduleTags.day(index)),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(30.dp).clip(CircleShape).background(if (on) colors.accentFill else colors.fill), contentAlignment = Alignment.Center) {
            Text(
                FocusScheduleRules.weekdays[index],
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                color = if (on) colors.onAccentFill else colors.label2,
            )
        }
    }
}
