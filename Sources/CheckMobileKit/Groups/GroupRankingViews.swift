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
                            GroupChip(title: item.name, count: nil, isSelected: scope == .group(item.id), badgeName: item.name, badgeURL: item.photoURL) {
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
                let picked = scope.groupID.flatMap { id in groups.items.first { $0.id == id } }
                let name = picked?.name
                HStack(spacing: 6) {
                    // 〔1.0.24 · 그룹 사진 B1-5 · 계약 §8-5-5〕 고른 그룹 이름 앞 16pt 표지(작은 칩과 같은 모양 · 읽는 말은 이름 글자가 맡는다).
                    if let picked {
                        GroupBadgeIcon(name: picked.name, url: picked.photoURL, size: 16, outlined: true).accessibilityHidden(true)
                    }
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
    /// 〔그룹 사진 1.0.23 · 계약 §3 → 1.0.24 B1-6〕 길게 눌러 고른 신고 대상(남의 그룹 · 이름 가린 줄은 사진만). 받으면 시트가 닫히고
    /// 토스트는 순위 탭(`.groupToast`)에 뜬다. `GroupReportTarget` 은 Identifiable 이 아니라 `item:` 대신 이 꼴.
    @State private var reportTarget: GroupReportTarget?

    var body: some View {
        content
            // 주를 넘기면(또는 처음 서면) 그 주 리그를 서버에 다시 부탁한다(데모면 버린다).
            .task(id: groups.leagueWeeksAgo) { groups.needs(.rankings) }
            .sheet(isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } })) {
                if let reportTarget { GroupReportSheet(groups: groups, target: reportTarget) }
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
                        } else {
                            switch GroupsRules.leagueReport(row, canReport: groups.canReport, photoOpen: groups.teamPhotoOpen) {
                            case .group?:
                                // 남의 줄: 길게 누르기 → [이 그룹 신고]. 줄이 한 요소(.ignore)라 VoiceOver 는 같은 동작으로 닿는다 —
                                // 사진 고르기가 서는 줄이면 동작 이름은 "그룹 신고"(계약 §8-2-3).
                                let spoken = groups.reportChoices(row.id).count > 1 ? GroupsText.reportGroupFlag : GroupsText.reportGroup
                                line
                                    .contextMenu {
                                        Button(GroupsText.reportGroup, role: .destructive) { reportTarget = .group(groupID: row.id) }
                                    }
                                    .accessibilityAction(named: Text(spoken)) { reportTarget = .group(groupID: row.id) }
                            case .photoOnly?:
                                // 이름 가린 남의 줄 · 사진 보임 — [그룹 사진 신고]만(계약 §8-3-4).
                                line
                                    .contextMenu {
                                        Button(GroupsText.reportPhotoFlag, role: .destructive) { reportTarget = .groupPhoto(groupID: row.id) }
                                    }
                                    .accessibilityAction(named: Text(GroupsText.reportPhotoFlag)) { reportTarget = .groupPhoto(groupID: row.id) }
                            case nil:
                                line
                            }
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
    static let cover: CGFloat = 44

    let rank: Int
    let row: GroupLeagueRowState
    let top: Int
    let isLast: Bool
    let metrics: RankingsScaledMetrics

    var body: some View {
        // 〔새 디자인 SCREENS §4 근무 리그〕 표지 44 · 막대 = 내 것 `accent` · 남 `label3`(그라데이션 없음).
        RankingsGroupRow(isMine: row.isMine, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: Self.cover), verticalPadding: (12, 13)) {
            RankingsAdaptiveRow(rank: rank, alignment: .top, badgeTopOffset: metrics.badgeTopOffset(faceBase: Self.cover)) {
                GroupBadgeIcon(name: row.name, url: row.photoURL, size: Self.cover).accessibilityHidden(true)
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    RankingsTitleLine {
                        PersonName(row.name, chips: row.isMine ? [.accent(GroupsText.myGroupChip)] : [], onTint: true)
                    } value: {
                        GroupHoursValue(seconds: row.averageSeconds)
                    }
                    GroupLeagueSubtitle(row: row)
                        .padding(.top, 2)
                    ProgressBar(GroupsRules.barFraction(row.averageSeconds, top: top), style: row.isMine ? .accent : .muted, thin: true)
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
        RankingsGroupRow(isMine: false, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: GroupLeagueRow.cover), verticalPadding: (11, 11)) {
            HStack(alignment: .top, spacing: RankRowMetrics.gap) {
                Image(systemName: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label3)
                    .frame(width: metrics.rankSide, height: metrics.rankSide)
                    .padding(.top, metrics.badgeTopOffset(faceBase: GroupLeagueRow.cover))
                GroupBadgeIcon(name: row.name, url: row.photoURL, size: GroupLeagueRow.cover).accessibilityHidden(true)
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
        // 〔새 디자인 SCREENS §4 그룹 안 사람별 — 시안 a-group 순위 줄〕 줄 56 · 얼굴 40(사진 우선) · 상태 type13(근무 중 `working`) · 막대 없음.
        RankingsGroupRow(isMine: row.isMe, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: RankRowMetrics.face)) {
            RankingsAdaptiveRow(rank: rank, alignment: .center) {
                RankingsFace(name: row.name, colorSeed: row.id, url: row.avatarURL, userID: row.id, base: RankRowMetrics.face, characterHint: row.character)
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
        case .working: return MobileTheme.working
        default: return MobileTheme.label2
        }
    }
}

// MARK: - 전체 × AI 토큰·미니게임 — 아직 안 켠 사람(need_opt_in)

struct GroupGlobalOptInCard: View {
    let onOptIn: () -> Void

    var body: some View {
        // 〔새 디자인 SCREENS §4 전체 순위 켜기〕 면 카드 안쪽 16: 한 줄 `type15` 500 + 설명 `type13` `label2` + Btn.pri 50(화면 주 단추 하나).
        // 설명 · 설정 안내는 남긴다(켜면 다른 그룹 사람에게 무엇이 보이는지 — 고르기 전에 읽어야 한다).
        InsetGroup {
            VStack(alignment: .leading, spacing: 8) {
                Text(GroupsText.optInTitle)
                    .font(MobileTheme.type15)
                    .foregroundStyle(MobileTheme.label)
                    .fixedSize(horizontal: false, vertical: true)
                Text(GroupsText.optInBody)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                AingButton(GroupsText.optInButton, kind: .filled, size: .lg, fillsWidth: true, action: onOptIn)
                    .padding(.top, 6)
                Text(GroupsText.optInSettingsHint)
                    .font(MobileTheme.type12Regular)
                    .foregroundStyle(MobileTheme.label3Text)
                    .fixedSize(horizontal: false, vertical: true)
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
            .font(MobileTheme.type17Num)
            .monospacedDigit()
            .foregroundStyle(MobileTheme.label)
    }
}
#endif
