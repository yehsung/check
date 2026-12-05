#if os(iOS)
import SwiftUI

// 순위 탭 그룹 모드(1.0.20 B안 그림 ⑦ · 명세 12). 켜는 날 전(`GroupsStore.isVisible == false`)에는 하나도 그려지지 않는다 —
// 순위 탭은 지금 모습(팀 리그 · AI 토큰 · 미니게임) 그대로다. 줄·메달·주 넘기기는 순위 탭 공용 부품을 그대로 쓴다.

/// 순위 탭 맨 위 칩 줄: [🌐 전체] [소마 15기] [주말 스터디]. 지금 탭과 같은 칩 · 그룹이 넷 이상이면 이름 한 줄 펼침 메뉴(보완 (6)).
/// 그룹이 0개면 [전체] 하나.
struct GroupRankingChipBar: View {
    let groups: GroupsStore

    var body: some View {
        let scope = groups.rankingScope
        Group {
            if GroupsRules.usesMenu(chipCount: groups.items.count) {
                menu(scope: scope)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        allChip(isSelected: scope == .all)
                        ForEach(groups.items) { item in
                            GroupChip(title: item.name, count: nil, isSelected: scope == .group(item.id)) {
                                groups.selectRankingGroup(item.id)
                            }
                        }
                    }
                    .padding(.horizontal, MobileTheme.sideMargin)
                }
                .padding(.horizontal, -MobileTheme.sideMargin)
            }
        }
    }

    private func allChip(isSelected: Bool) -> some View {
        GroupChip(title: GroupsText.rankingsAllChip, count: nil, isSelected: isSelected, systemImage: "globe") {
            groups.selectRankingAll()
        }
    }

    private func menu(scope: GroupRankingScope) -> some View {
        HStack(spacing: 8) {
            allChip(isSelected: scope == .all)
            Menu {
                ForEach(groups.items) { item in
                    Button {
                        groups.selectRankingGroup(item.id)
                    } label: {
                        if scope == .group(item.id) { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                    }
                }
            } label: {
                let name = scope.groupID.flatMap { id in groups.items.first { $0.id == id }?.name }
                HStack(spacing: 6) {
                    Text(name ?? GroupsText.menuTitle(count: groups.items.count))
                        .font(.subheadline.weight(name == nil ? .regular : .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                }
                .foregroundStyle(name == nil ? MobileTheme.label : MobileTheme.onAccentFill)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(name == nil ? MobileTheme.surface : MobileTheme.accentFill))
                .overlay(Capsule().strokeBorder(name == nil ? MobileTheme.separator : Color.clear, lineWidth: 0.5))
            }
        }
    }
}

// MARK: - 전체 × 근무 = 그룹 리그

struct GroupLeagueSection: View {
    let groups: GroupsStore
    /// 내 그룹 줄을 누르면 칩이 그 그룹으로, 세그먼트는 [근무](명세 12-3 ◇).
    let onOpenMine: (String) -> Void
    private let metrics = RankingsScaledMetrics()
    /// 〔그룹 사진 1.0.23 · 계약 §3〕 길게 눌러 [이 그룹 신고]를 고른 남의 그룹. 받으면 시트가 닫히고 토스트는 순위 탭(`.groupToast`)에 뜬다.
    @State private var reportGroupID: String?

    var body: some View {
        content
            // 주를 넘기면(또는 처음 서면) 그 주 리그를 서버에 다시 부탁한다(데모면 버린다).
            .task(id: groups.leagueWeeksAgo) { groups.needs(.rankings) }
            .sheet(isPresented: Binding(get: { reportGroupID != nil }, set: { if !$0 { reportGroupID = nil } })) {
                if let id = reportGroupID { GroupReportSheet(groups: groups, target: .group(groupID: id)) }
            }
    }

    @ViewBuilder
    private var content: some View {
        let entries = groups.leagueEntries
        let locked = groups.leagueLockedMine
        let weeksAgo = groups.leagueWeeksAgo
        let top = entries.first?.averageSeconds ?? 0
        VStack(alignment: .leading, spacing: 0) {
            RankingsSectionHeader(title: GroupsText.leagueTitle) {
                GroupWeekStepper(weeksAgo: weeksAgo, step: groups.stepLeagueWeek(by:))
            }
            GroupInfoNote(text: GroupsText.leagueNote)
            if entries.isEmpty {
                RankingsEmptyCard(text: GroupsRules.leagueEmptyText(weeksAgo: weeksAgo), showsRetry: false, isLoading: false, retry: {})
            } else {
                InsetGroup {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, row in
                        let line = GroupLeagueRow(rank: index + 1, row: row, top: top, isLast: index == entries.count - 1, metrics: metrics)
                        if row.isMine {
                            Button { onOpenMine(row.id) } label: { line }.buttonStyle(.plain)
                        } else if GroupsRules.canReportLeagueRow(row, canReport: groups.canReport) {
                            // 남의 줄: 길게 누르기 → [이 그룹 신고]. 줄이 한 요소(.ignore)라 VoiceOver 는 같은 이름의 동작으로 닿는다.
                            line
                                .contextMenu {
                                    Button(GroupsText.reportGroup, role: .destructive) { reportGroupID = row.id }
                                }
                                .accessibilityAction(named: Text(GroupsText.reportGroup)) { reportGroupID = row.id }
                        } else {
                            line
                        }
                    }
                }
            }
            if !locked.isEmpty {
                InsetGroup {
                    ForEach(Array(locked.enumerated()), id: \.element.id) { index, row in
                        Button { onOpenMine(row.id) } label: {
                            GroupLeagueLockedRow(row: row, isLast: index == locked.count - 1, metrics: metrics)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 10)
            }
        }
    }
}

private struct GroupLeagueRow: View {
    let rank: Int
    let row: GroupLeagueRowState
    let top: Int
    let isLast: Bool
    let metrics: RankingsScaledMetrics

    var body: some View {
        RankingsGroupRow(isMine: row.isMine, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: 36), verticalPadding: (12, 13)) {
            RankingsAdaptiveRow(rank: rank, alignment: .top, badgeTopOffset: metrics.badgeTopOffset(faceBase: 36)) {
                GroupBadgeIcon(name: row.name, url: row.photoURL, size: 36).accessibilityHidden(true)
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    RankingsTitleLine {
                        PersonName(row.name, chips: row.isMine ? [.accent(GroupsText.myGroupChip)] : [], onTint: true)
                    } value: {
                        GroupHoursValue(seconds: row.averageSeconds)
                    }
                    GroupLeagueSubtitle(row: row)
                        .padding(.top, 2)
                    ProgressBar(GroupsRules.barFraction(row.averageSeconds, top: top), style: row.isMine ? .accent : .gauge, thin: true)
                        .padding(.top, 8)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(rank)위 \(row.name)\(row.isMine ? " 내 그룹" : "") · 1인당 \(GroupsRules.hoursMinutes(row.averageSeconds)) · \(GroupsText.memberCount(row.visibleMembers)) · \(GroupsRules.leagueWorkingText(row))"))
    }
}

/// 리그에 안 나가는 내 그룹(흐린 줄 · 자물쇠 · "비공개라 리그엔 안 나가요 · 우리만 봐요").
private struct GroupLeagueLockedRow: View {
    let row: GroupLeagueRowState
    let isLast: Bool
    let metrics: RankingsScaledMetrics

    var body: some View {
        RankingsGroupRow(isMine: false, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: 36), verticalPadding: (11, 11)) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label3)
                    .frame(width: metrics.rankSide, height: metrics.rankSide)
                    .padding(.top, metrics.badgeTopOffset(faceBase: 36))
                GroupBadgeIcon(name: row.name, url: row.photoURL, size: 36).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    RankingsTitleLine {
                        PersonName(row.name, chips: [.accent(GroupsText.myGroupChip)])
                    } value: {
                        GroupHoursValue(seconds: row.averageSeconds)
                    }
                    Text(row.lock == .tooFew ? GroupsText.lockedTooFew : GroupsText.lockedPrivate)
                        .font(MobileTheme.rowSubtitle)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .opacity(0.72)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "12명 · ● 4명 근무 중" / "8명 · 근무 중 없음" — 점은 근무 중인 사람이 있을 때만(초록).
private struct GroupLeagueSubtitle: View {
    let row: GroupLeagueRowState

    var body: some View {
        let members = GroupsText.memberCount(row.visibleMembers)
        let working = GroupsRules.leagueWorkingText(row)
        Group {
            if row.workingCount > 0 {
                Text("\(members) · ") + Text("\(Text(Image(systemName: "circle.fill")).font(.system(size: 6)).baselineOffset(1.5)) \(working)")
                    .foregroundStyle(MobileTheme.workingDot)
            } else {
                Text("\(members) · \(working)")
            }
        }
        .font(MobileTheme.rowSubtitle)
        .monospacedDigit()
        .foregroundStyle(MobileTheme.label2)
        .lineLimit(1)
    }
}

// MARK: - 그룹 × 근무 = 그 그룹 사람별 순위

struct GroupPersonRankingSection: View {
    let groups: GroupsStore
    let groupID: String
    /// 〔1.0.23〕 줄 → 사람 프로필([메시지 보내기] · 차단).
    var router: MobileRouter?
    var messages: MessagesStore?
    var now: (() -> Date)?
    @State private var profile: PersonProfileKey?
    private let metrics = RankingsScaledMetrics()

    var body: some View {
        content
            .task(id: "\(groupID)#\(groups.personWeeksAgo)") { groups.needs(.rankings) }
            .sheet(item: $profile) { key in
                if let router, let now { GroupPersonSheet(groups: groups, key: key, messages: messages, router: router, now: now) }
            }
    }

    @ViewBuilder
    private var content: some View {
        let rows = groups.personRows(groupID)
        let weeksAgo = groups.personWeeksAgo
        let top = rows.first?.seconds ?? 0
        VStack(alignment: .leading, spacing: 0) {
            RankingsSectionHeader(title: GroupsText.personTitle(GroupsRules.weekName(weeksAgo: weeksAgo))) {
                GroupWeekStepper(weeksAgo: weeksAgo, step: groups.stepPersonWeek(by:))
            }
            if rows.isEmpty {
                RankingsEmptyCard(text: GroupsRules.personEmptyText(weeksAgo: weeksAgo), showsRetry: false, isLoading: false, retry: {})
            } else {
                InsetGroup {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        // 지난 주를 보고 있어도 프로필 타일은 이번 주다(지난 주 줄의 나간 사람이면 프로필이 연 그룹을 다시 고른다).
                        GroupPersonRankRow(rank: row.displayRank(index: index), row: row, top: top, isLast: index == rows.count - 1, metrics: metrics)
                            .profileTap(router == nil || now == nil ? nil : {
                                profile = PersonProfileKey(userID: row.id, fallbackName: row.name, groupID: groupID, origin: .rankings, isMe: row.isMe)
                            })
                    }
                }
            }
            Text(GroupsText.personFooter)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                .padding(.top, 8)
        }
    }
}

struct GroupPersonRankRow: View {
    let rank: Int
    let row: GroupPersonRankRowState
    let top: Int
    let isLast: Bool
    let metrics: RankingsScaledMetrics

    var body: some View {
        RankingsGroupRow(isMine: row.isMe, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: 36), verticalPadding: (12, 13)) {
            RankingsAdaptiveRow(rank: rank, alignment: .top, badgeTopOffset: metrics.badgeTopOffset(faceBase: 36)) {
                RankingsFace(name: row.name, colorSeed: row.id, url: row.avatarURL, userID: row.id, base: 36, characterHint: row.character)
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    RankingsTitleLine {
                        PersonName(row.name, isMe: row.isMe, chips: roleChips, onTint: true)
                    } value: {
                        GroupHoursValue(seconds: row.seconds)
                    }
                    if let status = GroupsRules.personStatusText(row.status) {
                        Text(status)
                            .font(MobileTheme.rowSubtitle)
                            .monospacedDigit()
                            .foregroundStyle(statusColor)
                            .lineLimit(1)
                            .padding(.top, 2)
                    }
                    ProgressBar(GroupsRules.barFraction(row.seconds, top: top), style: row.isMe ? .accent : .gauge, thin: true)
                        .padding(.top, 8)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(rank)위 \(row.name)\(row.isMe ? " 나" : "") · \(GroupsRules.hoursMinutes(row.seconds))\(GroupsRules.personStatusText(row.status).map { " · \($0)" } ?? "")"))
    }

    private var roleChips: [PersonName.Chip] {
        GroupsRules.roleBadge(row.role).map { [.muted($0)] } ?? []
    }

    private var statusColor: Color {
        switch row.status {
        case .working: return MobileTheme.workingDot
        default: return MobileTheme.label2
        }
    }
}

// MARK: - 전체 × AI 토큰·미니게임 — 아직 안 켠 사람(need_opt_in)

struct GroupGlobalOptInCard: View {
    let onOptIn: () -> Void

    var body: some View {
        InsetGroup {
            VStack(alignment: .leading, spacing: 10) {
                Text(GroupsText.optInTitle)
                    .font(.headline)
                    .foregroundStyle(MobileTheme.label)
                Text(GroupsText.optInBody)
                    .font(.subheadline)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                AingButton(GroupsText.optInButton, kind: .filled, size: .md, action: onOptIn)
                    .padding(.top, 4)
                Text(GroupsText.optInSettingsHint)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MobileTheme.cardPadding)
        }
        .padding(.top, 14)
    }
}

// MARK: - 조각

/// ‹ › 주 넘기기(이번 주 + 지난 6주) — 순위 탭 공용 `RankingsPeriodStepper` 를 그대로 쓴다.
private struct GroupWeekStepper: View {
    let weeksAgo: Int
    let step: (Int) -> Void

    var body: some View {
        RankingsPeriodStepper(
            unit: .week,
            periodName: GroupsRules.weekName(weeksAgo: weeksAgo),
            canStepBack: weeksAgo < GroupsStore.maxWeeksBack,
            canStepForward: weeksAgo > 0,
            previous: { step(-1) },
            next: { step(1) }
        )
    }
}

/// 머리 아래 (i) 안내 한 줄.
private struct GroupInfoNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "info.circle").font(.footnote)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(MobileTheme.rowSubtitle)
        .foregroundStyle(MobileTheme.label2)
        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
        .padding(.bottom, 8)
    }
}

/// 줄 오른쪽 큰 숫자 "25시간 07분"(분은 두 자리 — 그림 ⑦).
private struct GroupHoursValue: View {
    let seconds: Int

    var body: some View {
        Text(GroupsRules.hoursMinutesPadded(seconds))
            .font(MobileTheme.number(.subheadline, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(MobileTheme.label)
    }
}
#endif
