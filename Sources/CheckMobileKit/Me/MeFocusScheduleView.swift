#if os(iOS)
import CheckCore
import SwiftUI

/// 〔1.0.27 · A11 · 대표 #d_tovf0RgIypgx〕 설정 '안전' 집중 모드 줄 아래 '시간 정해 두기' › — 정한 시간에 집중 모드를 저절로 켠다
/// (메시지 · 대결 신청까지 막힘 — 손으로 켠 집중 모드와 같다).
/// '내 주간 목표' 화면과 같은 틀: 설명 한 줄 → 묶음 한 장(시작 · 끝 · 요일) → 손으로 끈 때 한 줄 → [저장] · [정한 시간 끄기].
/// 시간은 한국 시각(기기 시간대와 상관없이) · 자정을 넘으면 끝 옆에 '다음 날' · 요일은 시작하는 날 기준.
/// **[저장] 전엔 서버에 쓰지 않는다.** 저장되면 설정으로 돌아간다(줄 값이 새 예약으로 선다). 밝은 · 어두운 모드는 색만 다르다.
struct MeFocusScheduleView: View {
    let messages: MessagesStore
    @Environment(\.dismiss) private var dismiss
    @State private var start = FocusScheduleRules.date(minute: FocusScheduleRules.suggested.startMin, reference: .now)
    @State private var end = FocusScheduleRules.date(minute: FocusScheduleRules.suggested.endMin, reference: .now)
    @State private var days = FocusScheduleRules.suggested.days
    @State private var placed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.space3) {
                Text(FocusScheduleText.description)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                InsetGroup {
                    GroupRow(divider: .inset(MobileTheme.cardPadding)) {
                        rowTitle(FocusScheduleText.start)
                        Spacer(minLength: MobileTheme.space2)
                        picker($start, label: FocusScheduleText.start)
                    }
                    GroupRow(divider: .inset(MobileTheme.cardPadding)) {
                        rowTitle(FocusScheduleText.end)
                        Spacer(minLength: MobileTheme.space2)
                        if crossesMidnight {
                            Text(FocusScheduleText.nextDay)
                                .font(MobileTheme.type13)
                                .foregroundStyle(MobileTheme.label2)
                        }
                        picker($end, label: FocusScheduleText.end)
                    }
                    GroupRow(divider: .none, minHeight: 60) {
                        rowTitle(FocusScheduleText.days)
                        Spacer(minLength: MobileTheme.space2)
                        HStack(spacing: 6) {
                            ForEach(FocusScheduleRules.weekdays.indices, id: \.self) { index in dayChip(index) }
                        }
                    }
                }
                Text(FocusScheduleText.manualNote)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                if let notice = messages.focusScheduleNotice {
                    InlineNotice(text: notice, kind: .error)
                }
                VStack(spacing: MobileTheme.space1) {
                    AingButton(FocusScheduleText.save, kind: .filled, size: .lg, fillsWidth: true, isBusy: messages.isSavingFocusSchedule) {
                        save(draft)
                    }
                    .disabled(!FocusScheduleRules.canSave(draft) || messages.isSavingFocusSchedule)
                    // 저장된 예약이 켜져 있을 때만 — 끄면 값은 남기고 `p_enabled=false`.
                    if let saved = messages.focusSchedule, saved.enabled {
                        AingButton(FocusScheduleText.turnOff, kind: .plain, size: .md, fillsWidth: true) {
                            var off = saved
                            off.enabled = false
                            save(off)
                        }
                        .disabled(messages.isSavingFocusSchedule)
                    }
                }
                .padding(.top, MobileTheme.space1)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(FocusScheduleText.row)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: placeIfReady)
        .onDisappear { messages.focusScheduleDidDisappear() }
        // 서버 스위치가 내려갔다(저장 중 `not_enabled` · 다시 읽기) — 이 화면에 머물 까닭이 없다.
        .onChange(of: messages.focusScheduleAvailable) { _, available in
            if available == false { dismiss() }
        }
    }

    /// 화면의 지금 값(한국 시각 분).
    private var draft: FocusSchedule {
        FocusSchedule(startMin: FocusScheduleRules.minuteOfDay(start), endMin: FocusScheduleRules.minuteOfDay(end), days: days, enabled: true)
    }

    private var crossesMidnight: Bool {
        FocusScheduleRules.crossesMidnight(startMin: FocusScheduleRules.minuteOfDay(start), endMin: FocusScheduleRules.minuteOfDay(end))
    }

    private func save(_ schedule: FocusSchedule) {
        Task {
            if await messages.saveFocusSchedule(schedule) { dismiss() }
        }
    }

    /// 저장된 예약이 있으면 그 값으로 한 번 놓는다(없으면 평일 22:00 ~ 7:00).
    private func placeIfReady() {
        guard !placed else { return }
        placed = true
        guard let saved = messages.focusSchedule else { return }
        start = FocusScheduleRules.date(minute: saved.startMin, reference: .now)
        end = FocusScheduleRules.date(minute: saved.endMin, reference: .now)
        days = saved.days & FocusScheduleRules.everyDay
    }

    private func rowTitle(_ text: String) -> some View {
        Text(text)
            .font(MobileTheme.type16)
            .foregroundStyle(MobileTheme.label)
            .fixedSize()
    }

    private func picker(_ value: Binding<Date>, label: String) -> some View {
        DatePicker(label, selection: value, displayedComponents: .hourAndMinute)
            .labelsHidden()
            // 한국 시각으로 고르고 보인다(기기 시간대와 상관없이 — 서버가 한국 시각으로 센다).
            .environment(\.timeZone, TeamWeeklyGoal.kstCalendar.timeZone)
            .tint(MobileTheme.accent)
            .disabled(messages.isSavingFocusSchedule)
    }

    private func dayChip(_ index: Int) -> some View {
        let on = FocusScheduleRules.contains(days, index)
        return Button {
            days = FocusScheduleRules.toggled(days, index)
        } label: {
            Text(FocusScheduleRules.weekdays[index])
                .font(MobileTheme.type13Strong)
                .foregroundStyle(on ? MobileTheme.onAccentFill : MobileTheme.label2)
                .frame(width: 30, height: 30)
                .background(Circle().fill(on ? MobileTheme.accentFill : MobileTheme.fill))
                .frame(minWidth: 30, minHeight: AingButtonMetrics.minimumTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(messages.isSavingFocusSchedule)
        .accessibilityLabel(Text(FocusScheduleText.weekdaySpoken(index)))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
#endif
