import CheckCore
import SwiftUI

// 콕 찌르기 목록 맨 위 '그룹 대화방' 묶음(12-01 대표 "그리고 단체방도 콕/메세지 창으로 위치하게 해야되는거 아니야? 지금 위치 이상해.").
// 판정 · 문구 · 순서는 `WorkTimerStoreGroupChatRooms.swift`, 여기는 그리기만. 아이폰 메시지 탭 맨 위 묶음(B안 ④)과 같은 줄 구성이다.
//  · 높이는 고정 셈(`height(rowCount:)`)이다 — 콕 찌르기 목록이 그만큼 사람 줄 예산을 양보한다(팝오버 700pt 상한).
//  · 방이 `maxVisibleRows` 보다 많으면 묶음 안에서 스크롤(스냅샷은 잘라 그린다 — ImageRenderer 는 스크롤 안을 못 그린다).

enum GroupChatRoomsLayout {
    static let headerHeight: CGFloat = 14
    static let headerGap: CGFloat = 6
    static let rowHeight: CGFloat = 40
    static let rowSpacing: CGFloat = 4
    static let maxVisibleRows = 3
    static let badgeSize: CGFloat = 28

    /// 묶음 전체 높이(머리 + 보이는 줄). 줄이 없으면 0(묶음을 세우지 않는다). 접어 두면 머리 한 줄(셋째 판 4-4-6 ①).
    static func height(rowCount: Int, collapsed: Bool = false) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        if collapsed { return headerHeight }
        return headerHeight + headerGap + listHeight(rowCount: rowCount)
    }

    /// 접은 머리의 빨간 수 — 알림을 켠 방의 안 읽은 글만 센다(레일 [콕 / 메시지] 점 · `hasUnreadGroupChatRooms` 와 같은 범위).
    static func collapsedUnread(_ rows: [GroupChatRoomRow]) -> Int {
        rows.filter { !$0.muted }.reduce(0) { $0 + max(0, $1.unread) }
    }

    static func listHeight(rowCount: Int) -> CGFloat {
        let shown = min(max(0, rowCount), maxVisibleRows)
        guard shown > 0 else { return 0 }
        return CGFloat(shown) * rowHeight + CGFloat(shown - 1) * rowSpacing
    }

    /// 줄 오른쪽 위 시각 — 세 기기 공용 대화 목록 시각(F16 · 12-08 대표 #d_xmRAvukTIJBd · CheckCore `ChatListTime`):
    /// 오늘 '13:58' · 어제 · 'M월 d일' · 지난해 'yyyy. M. d.'(한국 시각 달력). 예전 '방금 / N분 전 / N일 전'(콕 찌르기 줄 눈금)은 이 자리에서 쓰지 않는다.
    static func timeText(_ date: Date, now: Date) -> String {
        ChatListTime.text(date: date, now: now)
    }
}

/// 묶음 — 머리('› 그룹 대화방 · N개') + 줄들. 머리 꺾쇠로 접고 편다(셋째 판 4-4-6 ① — 자리 · 순서 그대로).
struct GroupChatRoomsSection: View {
    let rows: [GroupChatRoomRow]
    /// 지금 시각 읽기(시각 글자) — 이 묶음의 잎만 부른다(패널 body 가 초당 돌지 않게).
    let clock: () -> Date
    let onOpen: (String) -> Void
    /// 스냅샷 전용: 넘치는 줄을 스크롤 대신 잘라 그린다.
    var clipsOverflow: Bool = false
    /// 접어 두었는가(스토어가 기억한다 — `pokeGroupRoomsCollapsed`). 접으면 머리 한 줄 + 안 읽은 수 빨간 점만.
    var collapsed: Bool = false
    var onToggleCollapsed: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: GroupChatRoomsLayout.headerGap) {
            // 머리 — 왼쪽 꺾쇠 · '그룹 대화방'(접으면 빨간 수) · 오른쪽 'N개'(펼친 때만 — 아이폰 메시지 탭 묶음 머리와 같은 배치).
            HStack(spacing: 6) {
                Button(action: onToggleCollapsed) {
                    HStack(spacing: 4) {
                        Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(CheckTheme.secondaryText)
                            .frame(width: 9)
                        Text(GroupChatRoomText.sectionTitle)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(CheckTheme.primaryText)
                        let unread = GroupChatRoomsLayout.collapsedUnread(rows)
                        if collapsed, unread > 0 {
                            Text(unread > 99 ? "99+" : "\(unread)")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .frame(minWidth: 15, minHeight: 14)
                                .background(Capsule().fill(CheckTheme.danger))
                                .fixedSize()
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .checkTooltip(collapsed ? GroupChatRoomText.expandHelp : GroupChatRoomText.collapseHelp)
                .accessibilityLabel(GroupChatRoomText.sectionTitle)
                .accessibilityValue(collapsed ? GroupChatRoomText.collapsedValue(GroupChatRoomsLayout.collapsedUnread(rows)) : "")
                Spacer(minLength: 0)
                if !collapsed {
                    Text(GroupChatRoomText.sectionCount(rows.count))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                }
            }
            .frame(height: GroupChatRoomsLayout.headerHeight)
            if !collapsed { list }
        }
        .frame(height: GroupChatRoomsLayout.height(rowCount: rows.count, collapsed: collapsed), alignment: .top)
    }

    @ViewBuilder
    private var list: some View {
        let height = GroupChatRoomsLayout.listHeight(rowCount: rows.count)
        if rows.count <= GroupChatRoomsLayout.maxVisibleRows {
            lines
        } else if clipsOverflow {
            lines.frame(height: height, alignment: .top).clipped()
        } else {
            ScrollView(.vertical, showsIndicators: true) { lines }
                .frame(height: height)
        }
    }

    private var lines: some View {
        MenuClockLeaf(read: clock) { now in
            VStack(spacing: GroupChatRoomsLayout.rowSpacing) {
                ForEach(rows) { row in
                    GroupChatRoomLine(row: row, now: now, onOpen: { onOpen(row.teamID) })
                }
            }
        }
    }
}

/// 줄 하나 — 그룹 그림 · 이름 · 인원 · (빗금 종) / 마지막 글 · 시각 · 안 읽은 수(알림 끈 방은 회색).
struct GroupChatRoomLine: View {
    let row: GroupChatRoomRow
    let now: Date
    let onOpen: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                // 그룹 표지(사진 → 첫 글자 네모). 옆에 이름 글자가 보이고 줄 말을 손으로 달았으므로 표지는 숨김.
                GroupPhotoBadge(name: row.name, url: row.photoURL, size: GroupChatRoomsLayout.badgeSize, decorative: true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(row.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(CheckTheme.primaryText)
                            .lineLimit(1)
                        Text(GroupChatRoomText.memberCount(row.memberCount))
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .monospacedDigit()
                            .fixedSize()
                        if row.muted {
                            Image(systemName: "bell.slash.fill")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(CheckTheme.secondaryText.opacity(0.8))
                                .accessibilityLabel(GroupChatRoomText.mutedLabel)
                        }
                    }
                    Text(row.lastLine ?? GroupChatRoomText.empty)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 3) {
                    if let at = row.lastAt {
                        Text(GroupChatRoomsLayout.timeText(at, now: now))
                            .font(.system(size: 9).monospacedDigit())
                            .foregroundStyle(CheckTheme.secondaryText.opacity(0.85))
                            .fixedSize()
                    }
                    if row.unread > 0 {
                        HStack(spacing: 2) {
                            if row.callsMe { GroupChatCallsMeMark() }
                            Text(row.unread > 99 ? "99+" : "\(row.unread)")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 15, minHeight: 15)
                            .background(Capsule().fill(row.muted ? CheckTheme.secondaryText.opacity(0.6) : CheckTheme.danger))
                            .fixedSize()
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .frame(height: GroupChatRoomsLayout.rowHeight)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.09 : 0.05))
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .checkTooltip(GroupChatRoomText.openHelp(row.name))
        .accessibilityLabel(accessibility)
    }

    private var accessibility: String {
        var parts = [GroupChatRoomText.openHelp(row.name), GroupChatRoomText.memberCount(row.memberCount)]
        if row.unread > 0 { parts.append("안 읽은 글 \(row.unread)개") }
        if row.muted { parts.append(GroupChatRoomText.mutedLabel) }
        return parts.joined(separator: ", ") + (row.callsMe ? GroupChatMentionText.listTail : "")
    }
}

// 그룹 그림 첫 글자 네모(`GroupRoomBadge`)는 0.4.5 에 없앴다 — 그룹 표지는 `GroupPhotoBadge` 한 부품이 그리고,
// 사진이 없으면 기본 아잉이 얼굴이다(결재 #d_rHCheXp7xG1x · 공통 §7).
