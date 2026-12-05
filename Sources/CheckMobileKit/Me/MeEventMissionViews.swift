#if os(iOS)
import CheckCore
import SwiftUI

// MARK: - 「크리스마스 이벤트」 묶음 (1.0.24 A01 — 맥 0.4.0 `CheckEventMissionRows.swift` · 안드로이드 판 13 `EventMissionSection.kt` 와 같은 네 상태)
//
// 미션 화면 **맨 위**. 줄마다: 보상 캐릭터 얼굴 · 서버 제목 · 진행 막대 · 부제(실패면 실패 글) + 오른쪽 상태.
//  · 진행 중   → "7/20시간"
//  · 받을 수 있음 → [받기](글자만 — 받는 것은 캐릭터다 · 보이스오버 "받기, 순록 아잉이")
//  · 받음      → "✓ 받음"
//  · 끝남(못 채움) → 흐리게 '끝났어요'(받기 없음)
// 글(제목 · 부제)은 서버 글자다. 판정은 스토어(`eventMissionRows` · `isClaimingEventMission` · `eventMissionClaimFailure`)가 한다.
struct MeEventMissionsSection: View {
    let store: MeStore

    var body: some View {
        let rows = store.eventMissionRows
        if !rows.isEmpty || store.eventMissionNotice != nil {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                Text(EventMissionCopy.sectionTitle)
                    .font(.headline)
                    .foregroundStyle(MobileTheme.label)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: MeAchievementLayout.rowSpacing) {
                    ForEach(rows) { MeEventMissionRow(store: store, mission: $0) }
                }
                if let notice = store.eventMissionNotice {
                    Text(notice)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MobileTheme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(MobileTheme.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MobileTheme.groupRadius, style: .continuous).fill(MobileTheme.surface))
        }
    }
}

struct MeEventMissionRow: View {
    let store: MeStore
    let mission: EventMission

    var body: some View {
        let state = mission.rowState
        let tint = state == .claimed ? MobileTheme.working : MobileTheme.accent
        let failure = state == .claimable ? store.eventMissionClaimFailure(mission.key) : nil
        let name = MeCharacterCards.displayName(for: mission.characterID)
        HStack(alignment: .center, spacing: MobileTheme.space3) {
            CharacterPortrait(id: mission.characterID, mood: .plain, size: 30)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.14)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MobileTheme.space1) {
                Text(mission.title)
                    .font(MobileTheme.rowTitle)
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                ProgressBar(mission.fraction, style: state == .claimed ? .done : .accent, thin: true)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: MobileTheme.space2) {
                    Text(failure ?? mission.subtitle)
                        .font(.caption)
                        .foregroundStyle(failure != nil ? MobileTheme.pending : MobileTheme.label3Text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: MobileTheme.space1)
                    trailing(state)
                }
            }
            if state == .claimable {
                MeCharacterClaimButton(inFlight: store.isClaimingEventMission(mission.key),
                                       accessibility: DevAingMission.claimAccessibility(name: name)) {
                    store.claimEventMission(key: mission.key)
                }
            }
        }
        .padding(.vertical, MobileTheme.space1)
        .frame(maxWidth: .infinity, minHeight: MeAchievementLayout.rowMinHeight, alignment: .leading)
        .opacity(state == .endedUnmet ? 0.55 : 1)
        .accessibilityElement(children: state == .claimable ? .contain : .combine)
        .accessibilityLabel(Text(MeEventMissionText.accessibility(mission, characterName: name, failure: failure)))
    }

    @ViewBuilder
    private func trailing(_ state: EventMission.RowState) -> some View {
        switch state {
        case .claimed:
            HStack(spacing: 2) {
                Image(systemName: "checkmark").font(.caption2.weight(.heavy))
                Text(MeText.claimedMark).font(.caption.weight(.bold))
            }
            .foregroundStyle(MobileTheme.working)
            .fixedSize()
        case .inProgress:
            Text(EventMissionCopy.count(mission))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label2)
                .fixedSize()
        case .endedUnmet:
            Text(EventMissionCopy.endedMark)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MobileTheme.label2)
                .fixedSize()
        case .claimable:
            EmptyView()
        }
    }
}
#endif
