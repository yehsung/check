#if os(iOS)
import CheckCore
import SwiftUI

/// 〔1.0.25 · A48 · 서버 #d_cT61l3wPIo3I(스위치 꺼짐)〕 설정 '근무' › '내 주간 목표' — 그룹 목표와 따로 한 주에 일할 시간(1~168).
/// 정본 `.claude/feature-survey-1206/android/android-v14-a48-done.md` 3절 · 안드로이드 `WeeklyGoalScreen.kt` 와 같은 구성 · 같은 글:
/// (디버그 · 꺼짐이면 미리 보기 한 줄) → 설명(13 `label2`) → 카드['한 주에' · 'N시간'(큰 숫자) · [−][+]] (+ 내 목표가 없으면 한 줄)
/// → 결과 한 줄 → [저장](주 단추 · 같은 값이면 잠김) → [내 목표 없애기](글자 단추 · 내 목표가 있을 때만).
/// **[저장] 전엔 서버에 쓰지 않는다.** 밝은 · 어두운 모드는 색만 다르고 구성이 같다(#r_HxsSbcUerv2o).
struct MeWeeklyGoalView: View {
    let goal: MobileWeeklyGoalStore
    let teamID: String?
    @State private var hours = 40
    @State private var placed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.space3) {
                if goal.showsPreviewNotice {
                    InlineNotice(text: WeeklyGoalText.previewNotice, kind: .info)
                }
                Text(WeeklyGoalText.description)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                InsetGroup {
                    GroupRow(divider: goal.goal?.goalHours == nil ? .inset(MobileTheme.cardPadding) : .none, minHeight: 76) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(WeeklyGoalText.perWeek)
                                .font(MobileTheme.type13)
                                .foregroundStyle(MobileTheme.label2)
                            Text(WeeklyGoalText.hours(hours))
                                .font(MobileTheme.number(.title2, weight: .bold))
                                .foregroundStyle(MobileTheme.label)
                                .contentTransition(.numericText())
                        }
                        .accessibilityElement(children: .combine)
                        Spacer(minLength: MobileTheme.space2)
                        Stepper(WeeklyGoalText.hours(hours), value: $hours, in: WeeklyGoalWire.hoursRange)
                            .labelsHidden()
                            .disabled(goal.isSaving)
                            .accessibilityLabel(Text(WeeklyGoalText.perWeek))
                            .accessibilityValue(Text(WeeklyGoalText.hours(hours)))
                    }
                    if goal.goal?.goalHours == nil {
                        GroupRow(divider: .none) {
                            Text(WeeklyGoalText.noGoalLine)
                                .font(MobileTheme.type13)
                                .foregroundStyle(MobileTheme.label2)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
                if let notice = goal.notice {
                    InlineNotice(text: notice.text, kind: notice.isError ? .error : .info)
                }
                VStack(spacing: MobileTheme.space1) {
                    AingButton(WeeklyGoalText.save, kind: .filled, size: .lg, fillsWidth: true, isBusy: goal.isSaving) {
                        Task { await goal.save(hours: hours) }
                    }
                    .disabled(goal.goal == nil || !goal.canSave(hours))
                    if goal.goal?.goalHours != nil {
                        AingButton(WeeklyGoalText.clear, kind: .plain, size: .md, fillsWidth: true) {
                            Task { await goal.save(hours: nil) }
                        }
                        .disabled(goal.isSaving)
                    }
                }
                .padding(.top, MobileTheme.space1)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(WeeklyGoalText.row)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            goal.settingsDidAppear(teamID: teamID)
            placeIfReady()
        }
        .onDisappear { goal.clearNotice() }
        // 처음 받은 값으로 한 번 놓는다(내 목표 → 고리의 그룹 목표 → 40). 저장 · 비움 뒤에는 고른 값을 그대로 둔다.
        .onChange(of: goal.goal != nil) { _, _ in placeIfReady() }
    }

    private func placeIfReady() {
        guard !placed, goal.goal != nil else { return }
        placed = true
        hours = goal.suggestedHours
    }
}
#endif
