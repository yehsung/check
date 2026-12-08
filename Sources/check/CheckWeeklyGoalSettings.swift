import CheckCore
import SwiftUI

// MARK: - 설정 › 근무 › 내 주간 목표(A48 12-08 · 맥 0.4.6)
//
// 화면 정본: 안드로이드 판 14 `android-v14-a48-done.md` 3절(글 · 처음 값 · 단추 · 안내). 맥에서 다른 곳만:
// · 자리: 근무 칸 스위치 묶음 아래 '주간 목표' 절(맥 설정 창에는 화면 · 그룹 절이 없다).
// · 고르개: 설정 창 알약 단추 [−] · [+](팝오버 그룹 목표 스테퍼와 같은 1~168).
// · 색: 설정 창 한 벌(`SettingsLook`). 구성은 밝은 · 어두운 모드가 같다.
// 판정 · 글은 전부 공용 `WeeklyGoalRules` · `WeeklyGoalText`(아이폰과 같은 표). 서버 스위치가 꺼진 출시 빌드에서는 이 줄 · 화면이 아예 없다.

/// 근무 칸 '주간 목표' 절의 '내 주간 목표 · 주 N시간 ›' 줄(부르는 쪽이 `store.weeklyGoalSettingsRowShown` 으로 건다).
struct WeeklyGoalSettingsEntryRow: View {
    let store: WorkTimerStore

    var body: some View {
        Button {
            store.openWeeklyGoalSettings()
        } label: {
            HStack(alignment: .center, spacing: 10) {
                SettingsRowLabel(title: WeeklyGoalText.row)
                Spacer(minLength: 8)
                Text(WeeklyGoalText.rowValue(store.personalWeeklyGoal?.goalHours))
                    .font(.system(size: 12.5))
                    .foregroundStyle(SettingsLook.secondaryText)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SettingsLook.secondaryText)
                    .accessibilityHidden(true)
            }
            .settingsRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("\(WeeklyGoalText.row) \(WeeklyGoalText.rowValue(store.personalWeeklyGoal?.goalHours))")
    }
}

/// 근무 › 내 주간 목표(하위 화면). 목차는 그대로, 근무 칸 자리에 선다. ‹ 로 돌아간다.
struct CheckWeeklyGoalSettingsPage: View {
    let store: WorkTimerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSubpageHeader(title: WeeklyGoalText.row, backHelp: SettingsPane.work.title) {
                store.closeWeeklyGoalSettings()
            }
            if store.weeklyGoalPreviewNoticeShown {
                Text(WeeklyGoalText.previewNotice)
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.warn)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            Text(WeeklyGoalText.description)
                .font(.system(size: 12))
                .foregroundStyle(SettingsLook.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            SettingsGroup { picker.padding(14) }
                .padding(.top, SettingsLook.groupGap)

            HStack(spacing: 10) {
                if let notice = store.personalWeeklyGoalNotice {
                    Text(notice)
                        .font(SettingsLook.smallFont)
                        .foregroundStyle(store.personalWeeklyGoalNoticeIsError ? SettingsLook.error : SettingsLook.ok)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if store.personalWeeklyGoal?.goalHours != nil {
                    Button(WeeklyGoalText.clear) { store.clearPersonalWeeklyGoal() }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .font(SettingsLook.buttonFont)
                        .foregroundStyle(SettingsLook.buttonText)
                        .disabled(!store.canClearPersonalWeeklyGoal)
                        .opacity(store.canClearPersonalWeeklyGoal ? 1 : 0.5)
                }
                SettingsFilledButton(
                    title: store.personalWeeklyGoalSaving ? "저장하는 중…" : WeeklyGoalText.save,
                    enabled: store.canSavePersonalWeeklyGoal
                ) {
                    store.savePersonalWeeklyGoal()
                }
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var picker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(WeeklyGoalText.perWeek)
                        .font(SettingsLook.smallFont)
                        .foregroundStyle(SettingsLook.secondaryText)
                    Text(WeeklyGoalText.hours(store.personalWeeklyGoalDraft))
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(SettingsLook.primaryText)
                        .monospacedDigit()
                }
                Spacer(minLength: 8)
                SettingsPillButton(
                    title: "−", enabled: store.personalWeeklyGoalDraft > WeeklyGoalWire.hoursRange.lowerBound && !store.personalWeeklyGoalSaving
                ) {
                    store.stepPersonalWeeklyGoalDraft(by: -1)
                }
                .accessibilityLabel("1시간 줄이기")
                SettingsPillButton(
                    title: "+", enabled: store.personalWeeklyGoalDraft < WeeklyGoalWire.hoursRange.upperBound && !store.personalWeeklyGoalSaving
                ) {
                    store.stepPersonalWeeklyGoalDraft(by: 1)
                }
                .accessibilityLabel("1시간 늘리기")
            }
            if store.personalWeeklyGoal?.goalHours == nil {
                Text(WeeklyGoalText.noGoalLine)
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(SettingsLook.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
