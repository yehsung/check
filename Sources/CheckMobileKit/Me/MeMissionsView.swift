#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

// MARK: - 「미션」 화면 + 루트 [미션] 줄 (폰 1.0.13)
//
// 사용자 지시(2026-10-23, 원문): "폰에서 나 탭에 미션들 쭈루룩 다 나열하니까 칸이 너무 길어져. 미션 창 버튼 두고 그거 누르면
// 미션 페이지 따로 있게 해줘"
//
// 루트에서 나간 것은 **둘**이다 — 「이번 주 근무」 카드와 「도전 미션」 절. 재 보면 절이 9줄(계열마다 하나 ·
// `MeAchievementLayout.placeholderRows`)이고 줄 최소 높이 64 + 틈 12 라 본문만 ≈ 672pt, 거기에 주간 카드(게이지 · 칩 ·
// [받기] · 규칙 ≈ 200pt)가 더해져 루트가 화면 두 장을 넘었다.
//
// 도전 미션만 옮기고 주간 카드를 루트에 남기지 **않은** 까닭(되돌리면 이것들이 돌아온다):
//  · 탭 막대 나 탭 배지가 이미 **둘을 합친 수**다(`MeStore.missionClaimableCount` = 도전 미션 + 주간 단계). 주간만 루트에
//    남기면 배지 "1"을 보고 들어온 사람에게 그것이 루트에 있는지 이 화면에 있는지 알 길이 없다 — 배지가 가리키는 곳이 둘로 갈린다.
//  · 맥 [미션] 화면(`MissionPanel` — 3시간 줄 → 이번 주 근무 → 도전 미션, 사용자 지시 2026-10-16)이 이미 그 둘을 담는다.
//    폰이 다르게 가르면 같은 사람이 두 기계에서 다른 곳을 찾는다.
//  · 둘은 **같은 [받기] 버튼**(`MeClaimButton`)과 **같은 받기 햅틱**(`missionClaimBurstSerial`)을 쓴다. 갈라 두면 햅틱을
//    두 화면에 달아야 하고, 그러면 "한 번 받고 두 번 운다"가 되돌아온다(그 결함이 0.3.58 에 햅틱을 한 곳으로 모은 까닭이다).
//
// 즉 "미션"은 **루비를 받는 곳 전부**이고 들어가는 문은 하나다.
//
// 이 파일은 **그림만** 그린다. 두 카드는 자기 안에서 자기 상태(불러오는 중 · 실패 · 숨김)를 다 그리므로 그 분기를 여기서
// 다시 쓰지 않는다. 줄을 세울지 · 화면이 비었는지도 스토어가 판정한다(`showsMissionsRow` · `missionsPageIsEmpty`) —
// 화면이 `weeklyWorkAvailable` 같은 반쪽 값을 직접 보면 줄과 카드가 서로 다른 말을 한다.

// MARK: - 루트의 카드

/// 루트 미션 카드(〔새 디자인 2단계 · 시안 a-me `.mis`〕 — v1.0.13 [미션] 줄의 새 모양) — 누르면 미션 화면을 쌓는다(`MeDestination.missions`).
/// 머리(체크 기호 `accent` 20 · '미션' `type16` 600 · 받을 것 배지 C07 · ›) → 2열(1 : 1.25 · 사이 18)
/// [오늘 · `3`/6 완료 · 칸 막대] [주간 N시간 보상까지 · 남은 시간 · 막대]. 숫자 규칙 = `MeHomeRules`(안드로이드와 같은 말).
/// 둘 다 없으면 머리 아래 보조 글("일일 · 이번 주 · 누적 미션"). 카드 전체가 한 단추 · 한 요소다.
///
/// 서버에 주간·도전 미션이 **둘 다 없으면 카드가 아예 안 선다**(`store.showsMissionsRow`) — 눌러 들어갔더니 빈 화면인 일은 없다.
/// 받을 보상 수는 **탭 막대 배지와 같은 함수**를 지난다(`missionClaimableCount` — 도전 미션 + 주간).
struct MeMissionsRow: View {
    let store: MeStore

    var body: some View {
        if store.showsMissionsRow {
            let daily = MeHomeRules.missionDaily(store.dailyMissionRows)
            let weekly = MeHomeRules.missionWeekly(store.weeklyWork, shows: store.showsWeeklyWork)
            let claimable = store.missionClaimableCount
            let claimHint = MeText.claimPendingHint(store.missionClaimableCount)
            Button {
                store.context.router.push(MeDestination.missions, on: .me)
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    head(claimable: claimable)
                    if daily != nil || weekly != nil {
                        // 큰 글자에서 두 칸이 한 줄에 안 들어가면 위아래로 쌓는다(`MeRatioColumns` 의 이상 폭 = 두 칸 글자가 잘리지 않는 폭).
                        ViewThatFits(in: .horizontal) {
                            MeRatioColumns(spacing: 18) { columns(daily: daily, weekly: weekly) }
                            VStack(alignment: .leading, spacing: MobileTheme.space3) { columns(daily: daily, weekly: weekly) }
                        }
                        .padding(.top, MobileTheme.space3)
                    } else {
                        Text(MeText.missionsRowDetail)
                            .font(MobileTheme.type13)
                            .foregroundStyle(MobileTheme.label2)
                            .padding(.top, MobileTheme.space1)
                    }
                }
                .padding(MobileTheme.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    let shape = RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous)
                    shape.fill(MobileTheme.surface).aingEdge(shape)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressedOpacityStyle())
            // 카드 전체가 한 요소 — "미션, 오늘 3/6 완료, 주간 20시간 보상까지 4시간 12분, 받을 보상 2개, 버튼".
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(MeHomeRules.missionsCardSpoken(daily: daily, weekly: weekly, claimHint: claimHint)))
            .accessibilityAddTraits(.isButton)
        }
    }

    @ViewBuilder
    private func columns(daily: MeMissionDaily?, weekly: MeMissionWeekly?) -> some View {
        if let daily { dailyColumn(daily) }
        if let weekly { weeklyColumn(weekly) }
    }

    private func head(claimable: Int) -> some View {
        HStack(spacing: MobileTheme.space2) {
            // 기호는 맥 레일 [미션] 칸과 같은 `checklist` 다(같은 곳을 가리키는 그림은 두 기계에서 같아야 한다).
            Image(systemName: "checklist")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(MobileTheme.accent)
                .frame(width: 22, height: 22)
            Text(MeText.missionsPageTitle)
                .font(MobileTheme.type16Strong)
                .foregroundStyle(MobileTheme.label)
            Spacer(minLength: MobileTheme.space2)
            // 받을 것 배지(C07 라벤더 — 탭 막대 '나' 배지와 같은 수).
            CountBadge(claimable)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MobileTheme.label3)
        }
        .frame(minHeight: 24)
    }

    private func dailyColumn(_ daily: MeMissionDaily) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(MeHomeRules.missionDailyCaption)
                .font(MobileTheme.type13)
                .foregroundStyle(MobileTheme.label2)
            (Text("\(daily.done)").font(MobileTheme.type22.weight(.medium)).foregroundStyle(MobileTheme.label)
                + Text(MeHomeRules.missionDailyTail(total: daily.total)).font(MobileTheme.type15).foregroundStyle(MobileTheme.label2))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            // 칸 막대: 한 칸 = 일일 줄 하나(다 한 줄 = 라벤더). 덧그림이라 칸 폭을 넓히지 않는다(큰 글자 판정은 글자 폭만 본다).
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 6, maxHeight: 6)
                .overlay(alignment: .leading) {
                    HStack(spacing: 4) {
                        ForEach(0..<daily.total, id: \.self) { index in
                            Capsule()
                                .fill(index < daily.done ? MobileTheme.accent : MobileTheme.fill)
                                .frame(maxWidth: 24, minHeight: 6, maxHeight: 6)
                        }
                    }
                }
                .padding(.top, 6)
        }
    }

    private func weeklyColumn(_ weekly: MeMissionWeekly) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(weekly.title)
                .font(MobileTheme.type13)
                .foregroundStyle(MobileTheme.label2)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(weekly.value)
                .font(MobileTheme.type22.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            ProgressBar(weekly.fraction, style: .accent)
                .padding(.top, 6)
        }
    }
}

/// 두 칸을 1 : 1.25 로 나눈다(시안 a-me `.mis` — 사이 `spacing`). 칸이 하나면 그 칸이 폭을 다 쓴다.
private struct MeRatioColumns: Layout {
    let spacing: CGFloat
    private let weights: [CGFloat] = [1, 1.25]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // 이상 폭(제안 폭 없음 — `ViewThatFits` 가 잰다) = 칸마다 글자가 잘리지 않는 폭을 비율로 되돌린 것 중 가장 큰 것.
        let width = proposal.width ?? idealWidth(subviews)
        let widths = columnWidths(total: width, count: subviews.count)
        let height = zip(subviews, widths).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = columnWidths(total: bounds.width, count: subviews.count)
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }

    private func idealWidth(_ subviews: Subviews) -> CGFloat {
        let used = Array(weights.prefix(subviews.count))
        let sum = used.reduce(0, +)
        let unit = zip(subviews, used).map { $0.sizeThatFits(.unspecified).width / $1 }.max() ?? 0
        return unit * sum + spacing * CGFloat(max(0, subviews.count - 1))
    }

    private func columnWidths(total: CGFloat, count: Int) -> [CGFloat] {
        guard count > 1 else { return [total] }
        let used = Array(weights.prefix(count))
        let free = max(0, total - spacing * CGFloat(count - 1))
        let sum = used.reduce(0, +)
        return used.map { free * $0 / sum }
    }
}

// MARK: - 화면

/// 「미션」 화면(1.0.13) — 「일일 미션」 → 「이번 주 근무」 → 「누적 미션」 세 묶음.
/// **맥 0.3.64 [미션] 화면과 같은 순서**다(두 기계에서 같은 순서를 본다). 주간·누적은 루트에서 옮겨 온 것이고
/// 일일은 1.0.13 에 새로 생겼다.
///
/// 하위 화면 스크롤 깃발(`MeDemoHooks.scrollTarget()`)은 쓰지 않는다 — 이 화면은 두 카드뿐이라 짧다.
/// 당겨서 새로 고치기는 **이 화면에 있는 둘만** 다시 읽는다(`store.refreshMissions()` — 루트 새로고침이 아니다).
struct MeMissionsView: View {
    let store: MeStore

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                // 1.0.13 세 묶음은 **맥 0.3.64 미션 화면과 같은 순서**다 — 일일 → 이번 주 → 누적.
                // 범위가 좁은 쪽부터 넓어진다(오늘 → 이번 주 → 통산). 한때 일일 절이 나 탭 루트의 주간 카드
                // 위에 서 있었는데, 그건 사용자가 고치라고 한 "쭈루룩 나열"을 하나 더 늘리는 일이었다
                // (`MeTab.swift` 의 ★ 주석). 셋 다 서버에 기능이 없으면 자기 절이 통째로 빠진다.
                // 〔1.0.24 A01〕 기간 이벤트(크리스마스 근무 미션 → 순록 아잉이)는 맨 위(맥 · 안드로이드와 같은 자리). 기간 밖이면 없다.
                MeEventMissionsSection(store: store)
                MeDailyMissionsSection(store: store)
                MeWeeklyWorkCard(store: store)
                MeAchievementsSection(store: store)
                    .id("achievements")
                if store.missionsPageIsEmpty {
                    // 줄을 눌러 들어온 뒤 빈 화면이 되는 일은 없다(둘 다 없으면 루트 줄 자체가 안 선다 —
                    // `showsMissionsRow`). 하지만 들어온 **뒤** 서버가 기능을 잃거나 세션이 끊길 수는 있어서,
                    // 그때 아무 말도 없는 흰 화면이 남지 않게 한 줄이 선다.
                    Text(MeText.missionsEmpty)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, MobileTheme.space6)
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, MobileTheme.space1)
            .padding(.bottom, MobileTheme.space6)
        }
        #if DEBUG
        // 〔1.0.27 · F12〕 캡처 전용(`-AingCheckDemo1027 missions-poke`) — 도전 미션(찌르기 누적 줄)까지 내린다.
        .task {
            guard store.context.isDemo, MobileDemoGroups.scene1027() == "missions-poke" else { return }
            try? await Task.sleep(for: .seconds(2))
            proxy.scrollTo("achievements", anchor: .top)
        }
        #endif
        }
        .refreshable { await store.refreshMissions() }
        // 받기 성공 햅틱 — **이 한 곳**이다(1.0.13 에 나 탭 루트에서 여기로 옮겼다). 주간 카드와 도전 미션 절이 각자 달면
        // 한 번 받을 때 두 번 운다(그 결함이 0.3.58 에 햅틱을 한 곳으로 모은 까닭이다). 루트가 아니라 이 화면인 까닭은
        // 하나다: [받기] 버튼이 이제 루트에 **하나도 없다** — 루트에 남겨 두면 영원히 울지 않는 수식어가 된다.
        .sensoryFeedback(.success, trigger: store.missionClaimBurstSerial)
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(MeText.missionsPageTitle)
        // 받으면 숫자가 오르는 자리(맥 미션 화면 제목 행 `MissionRubyBalance`). 상점 오른쪽 위와 **같은 공용 부품**이고 값도 같은
        // 미러다 — 받기 응답이 옮기는 곳이 이 값이라 따로 묻지 않는다. 미션 화면 안이라 누를 곳은 없다.
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                RubyBalanceChip(store.rubyBalance, style: .toolbar)
            }
        }
    }
}
#endif
