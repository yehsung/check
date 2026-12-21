import CheckCore
import SwiftUI

// MARK: - 미션 화면 맨 위 '크리스마스 이벤트' 묶음 (크리스마스 근무 미션 → 순록 아잉이)
//
// 대표(2026-11-23 #d_NIXcpCrxw7xF) "근무 미션 · 12-14~25 · 맥 먼저"(기간 안 근무 20시간이면 [받기]).
// 서버 `event_missions` 에 항목이 있을 때만(12-14 00:00 ~ 2027-01-01 00:00 KST) 미션 화면 **맨 위**에 묶음 머리(`MissionGroupHeader` 그대로)와
// 줄이 선다. 줄은 누적 미션 줄(`AchievementRowView`)과 **같은 뼈대 · 같은 높이(56pt)** 다:
//   아이콘 · 서버 제목 + 오른쪽 보상 칩(순록 초상 + 이름) · 진행 막대 · 서버 부제 + 오른쪽 진행 숫자("7/20시간").
// 상태 다섯(`EventMission.rowState`):
//   · 진행 중         — 막대 · "N/20시간".
//   · 채움(기간 중)    — 칩 · 숫자 대신 오른쪽에 [받기 + 초상] · 막대 가득 · 테두리 강조색.
//   · 받음            — 근무색 · "✓ 받음".
//   · 끝남 · 못 채움   — 줄 전체를 흐리게 · 오른쪽 '끝났어요' · 받기 없음.
//   · 끝남 · 채움      — [받기] 그대로(받기 마감 전까지 항목이 보인다 — 서버가 받아 준다).
// 받기가 실패 · 거절되면 그 줄의 부제 자리에 어휘별 짧은 안내(주황 — `EventMissionCopy.claimFailure`). 받기 연출 · 안내줄은 개발 아잉이와 같다.

/// 이벤트 줄 아이콘(선물 — macOS 11+, 배포 타깃 14 ✓).
enum EventMissionIcon {
    static let symbol = "gift.fill"
}

/// 이벤트 묶음의 높이 규약(순수 — 미션 화면의 스크롤 판정이 이 값으로 내용 높이를 센다). 줄 · 간격 · 머리는 누적 절과 같은 값이다.
enum EventMissionSectionLayout {
    /// 묶음 전체 높이(**뒤 묶음과의 간격 포함** — 미션 화면 맨 위에 서고 그 아래 일일 머리가 온다). 줄이 없으면 0(묶음이 없다).
    static func height(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        let spacing = AchievementSectionLayout.rowSpacing
        return MissionGroupLayout.headerHeight + spacing
            + CGFloat(rowCount) * AchievementSectionLayout.rowHeight + CGFloat(rowCount - 1) * spacing + spacing
    }
}

/// 이벤트 묶음(머리 + 줄들). 줄이 없으면 아무것도 안 그린다. 받기 동작은 환경값(`missionClaim`)으로 줄에 내려간다.
struct EventMissionSectionView: View {
    let rows: [EventMission]
    /// 산타 보스전 줄(12-21 — 입구가 열렸을 때만). 묶음 맨 위에 선다.
    var santaBoss: SantaBossRowModel? = nil

    var body: some View {
        if !rows.isEmpty || santaBoss != nil {
            VStack(spacing: AchievementSectionLayout.rowSpacing) {
                MissionGroupHeader(title: EventMissionCopy.sectionTitle, pendingCount: rows.filter(\.isClaimable).count)
                if let santaBoss { SantaBossRowView(row: santaBoss) }
                ForEach(rows) { EventMissionRowView(mission: $0) }
            }
        }
    }
}

/// 산타 보스전 한 줄(12-21 · 대표 #d_DsRR0MIxBrlY). 이벤트 줄과 **같은 뼈대 · 같은 높이(56pt)**: 아이콘 · 제목 + 보상 칩 / 부제 + 기간 · 오른쪽 [도전].
/// 막대는 없다(진행이 없는 도전이다). 가진 뒤에도 줄은 남는다 — 또 잡을 수 있다(부제만 바뀐다).
struct SantaBossRowView: View {
    let row: SantaBossRowModel

    @Environment(\.missionClaim) private var claim

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "snowflake")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CheckTheme.accent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(SantaBossCopy.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    CharacterRewardLabel(characterID: SantaBoss.characterID)
                        .foregroundStyle(row.owned ? CheckTheme.working : CheckTheme.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill((row.owned ? CheckTheme.working : CheckTheme.accent).opacity(0.16)))
                }
                HStack(spacing: 6) {
                    Text(row.owned ? SantaBossCopy.subtitleOwned : SantaBossCopy.subtitle)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    if !row.until.isEmpty {
                        Text(row.until)
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                    }
                }
            }
            Button(action: claim.playSantaBoss) {
                Text(SantaBossCopy.play)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(CheckTheme.accent))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(SantaBossCopy.title) \(SantaBossCopy.play)")
        }
        .padding(.horizontal, 10)
        .frame(height: AchievementSectionLayout.rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.accent.opacity(0.55), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

/// 이벤트 한 줄. private 가 아닌 이유: 렌더 시험이 이 줄 하나만 그려 상태 다섯을 픽셀로 잰다(누적 줄과 같은 이유).
struct EventMissionRowView: View {
    let mission: EventMission

    @Environment(\.missionClaim) private var claim
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    /// 끝났는데 못 채운 줄의 흐림(받기가 없다 — 지난 이벤트라는 것만 보인다).
    static let endedOpacity: Double = 0.5

    var body: some View {
        let reduces = claim.reduceMotion ?? systemReduceMotion
        let state = mission.rowState
        let tint = state == .claimed ? CheckTheme.working : CheckTheme.accent
        let squeeze: CGFloat = state == .claimable ? 0.8 : 1
        // 실패 · 거절 안내는 받은 줄엔 뜻이 없다(그 사이 다른 기기에서 받았다).
        let failure = state == .claimed ? nil : claim.eventFailures[mission.key]
        HStack(spacing: 10) {
            Image(systemName: EventMissionIcon.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(mission.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(squeeze)
                    Spacer(minLength: 4)
                    if state != .claimable {
                        CharacterRewardLabel(characterID: mission.characterID)
                            .foregroundStyle(tint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(tint.opacity(0.16)))
                    }
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(CheckTheme.trackFill)
                        Capsule()
                            .fill(tint)
                            .frame(width: max(0, proxy.size.width * mission.fraction))
                    }
                }
                .frame(height: 4)
                HStack(spacing: 6) {
                    Text(failure ?? mission.subtitle)
                        .font(failure != nil ? .caption2.weight(.semibold) : .caption2)
                        .foregroundStyle(failure != nil ? CheckTheme.pending : CheckTheme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(squeeze)
                    Spacer(minLength: 4)
                    switch state {
                    case .claimed:
                        HStack(spacing: 2) {
                            Image(systemName: "checkmark").font(.system(size: 8, weight: .bold))
                            Text(AchievementCopy.claimedMark).font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(CheckTheme.working)
                    case .inProgress:
                        Text(EventMissionCopy.count(mission))
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(CheckTheme.secondaryText)
                    case .endedUnmet:
                        Text(EventMissionCopy.endedMark)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(CheckTheme.secondaryText)
                    case .claimable:
                        EmptyView()
                    }
                }
            }
            if state == .claimable {
                MissionClaimButton(amount: 0, inFlight: claim.eventInFlightKeys.contains(mission.key),
                                   characterID: mission.characterID) {
                    claim.claimEvent(mission.key)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: AchievementSectionLayout.rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(state == .endedUnmet ? Self.endedOpacity : 1)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(state == .claimable ? CheckTheme.accent.opacity(0.55) : CheckTheme.border, lineWidth: 1))
        .overlay(alignment: .trailing) {
            if let burst = claim.bursts[MissionClaimBurst.eventTarget(key: mission.key)] {
                MissionClaimBurstView(amount: burst.amount, reduceMotion: reduces, characterID: burst.characterID)
                    .id(burst.serial)
                    .padding(.trailing, 12)
            }
        }
        .animation(MissionClaimMotion.rowSettle(reduceMotion: reduces), value: state)
        .accessibilityElement(children: state == .claimable ? .contain : .combine)
    }
}
