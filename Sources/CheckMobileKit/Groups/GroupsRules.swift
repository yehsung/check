import Foundation

/// 그룹 화면의 순수 규칙(1.0.20 B안 보완 (5)(6)(7)). 맥 `swift test` 가 잰다.
package enum GroupsRules {
    /// 칩이 이보다 많으면 칩 줄 대신 '고른 그룹 이름 한 줄 + 펼침 메뉴'(보완 (6)). 한 사람 그룹 상한은 5(GR-01).
    package static let chipMenuThreshold = 3

    package static func usesMenu(chipCount: Int) -> Bool { chipCount > chipMenuThreshold }

    /// 고른 그룹 id 를 정한다: 저장한 값이 목록에 있으면 그것, 없으면 처음 든 그룹(목록 첫 줄 — 서버가 처음 든 순서로 준다).
    /// 그룹이 0개면 nil(= 개인).
    package static func resolvedSelection(saved: String?, items: [GroupChipItem]) -> String? {
        if let saved, items.contains(where: { $0.id == saved }) { return saved }
        return items.first?.id
    }

    /// 메시지 탭·앱 아이콘 배지에 더할 대화방 안 읽음 — 알림을 끈 방은 뺀다(목록 줄 숫자는 그대로 보인다).
    package static func chatBadge(_ items: [GroupChipItem]) -> Int {
        items.reduce(0) { $0 + ($1.chatMuted ? 0 : max(0, $1.chatUnread)) }
    }

    /// 메시지 탭 부제 "안 읽은 메시지 N" 에 더할 대화방 안 읽음 — **알림 끈 방도 센다**(그림 ④ 18 · 명세 배지 규칙 ◇).
    /// 그래서 부제와 탭 배지(알림 끈 방 제외)는 달라질 수 있다 — 배지는 알림, 부제는 실제로 안 읽은 글 수다.
    package static func chatUnreadAll(_ items: [GroupChipItem]) -> Int {
        items.reduce(0) { $0 + max(0, $1.chatUnread) }
    }

    /// 그룹 카드 둘째 줄: "6명 · 공개 · 그룹 평균 15시간 40분"(운영자 관리 그룹은 공개 칸 대신 '운영자 관리').
    package static func cardSubtitle(_ card: GroupCardState) -> String {
        var parts = [GroupsText.memberCount(card.memberCount)]
        parts.append(card.adminManaged ? GroupsText.adminManaged
                                       : (card.isPublic ? GroupsText.visibilityPublic : GroupsText.visibilityPrivate))
        if let average = card.averageSeconds { parts.append(GroupsText.groupAverage(hoursMinutes(average))) }
        return parts.joined(separator: " · ")
    }

    /// "15시간 40분" · "40분" · "0분".
    package static func hoursMinutes(_ seconds: Int) -> String {
        let minutes = max(0, seconds) / 60
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m)분" }
        return m == 0 ? "\(h)시간" : "\(h)시간 \(m)분"
    }

    /// 카드의 근무 중 줄: "3명 근무 중 · 다나 · 민준 · 나"(이름은 앞 셋까지).
    package static func workingLine(_ card: GroupCardState) -> String {
        guard !card.workingNames.isEmpty else { return GroupsText.nobodyWorking }
        let head = GroupsText.workingCount(card.workingNames.count)
        return ([head] + card.workingNames.prefix(3)).joined(separator: " · ")
    }

    package static func roleBadge(_ role: GroupCardState.Role) -> String? {
        switch role {
        case .owner: return GroupsText.roleOwner
        case .deputy: return GroupsText.roleDeputy
        case .member: return nil
        }
    }

    /// 그룹 대화방 묶음 순서: 마지막 글 최근순(글 없는 방은 뒤), 같으면 이름순.
    package static func sortedChatRows(_ rows: [GroupChatRowState]) -> [GroupChatRowState] {
        rows.sorted { a, b in
            switch (a.lastAt, b.lastAt) {
            case let (x?, y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default: return a.name < b.name
            }
        }
    }

    /// 대화방 글의 보낸 사람 이름(탈퇴한 사람은 "탈퇴한 사용자").
    package static func senderLabel(_ message: GroupChatMessageState) -> String {
        message.senderName ?? GroupsText.deletedUser
    }

    /// 말풍선 옆 시각 "13:40"(KST).
    package static func clockStamp(_ date: Date) -> String {
        let parts = MobileRelativeTime.kst.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    // MARK: 순위 탭(B안 ⑦ · 명세 12)

    /// 순위 줄 오른쪽 숫자: "25시간 07분"(시간이 있으면 분은 두 자리 — 그림 ⑦) · "40분" · "0분".
    package static func hoursMinutesPadded(_ seconds: Int) -> String {
        let minutes = max(0, seconds) / 60
        let h = minutes / 60, m = minutes % 60
        return h == 0 ? "\(m)분" : "\(h)시간 \(String(format: "%02d", m))분"
    }

    /// 그룹 리그 순서: 1인당 평균 큰 순, 같으면 이름순.
    package static func sortedLeague(_ rows: [GroupLeagueRowState]) -> [GroupLeagueRowState] {
        rows.sorted { $0.averageSeconds != $1.averageSeconds ? $0.averageSeconds > $1.averageSeconds : $0.name < $1.name }
    }

    /// 사람별 순위 순서: 이번 주 근무 큰 순, 같으면 이름순.
    package static func sortedPeople(_ rows: [GroupPersonRankRowState]) -> [GroupPersonRankRowState] {
        rows.sorted { $0.seconds != $1.seconds ? $0.seconds > $1.seconds : $0.name < $1.name }
    }

    /// 막대 길이(0…1): 1등 값 대비(그림 ⑦ — 1등 100%, 18시간 25분 73%). 1등이 0 이면 모두 0.
    package static func barFraction(_ value: Int, top: Int) -> Double {
        guard top > 0 else { return 0 }
        return min(1, max(0, Double(value) / Double(top)))
    }

    /// 리그 줄 둘째 줄 앞부분: "12명" + (근무 중 있으면) "4명 근무 중" / (없으면) "근무 중 없음".
    package static func leagueWorkingText(_ row: GroupLeagueRowState) -> String {
        row.workingCount > 0 ? GroupsText.workingCount(row.workingCount) : GroupsText.nobodyWorkingShort
    }

    /// 사람 줄 둘째 줄(그림 ③): 초록 "지금 1시간 20분째" · "쉬는 중" · "연결 끊김" · "집중". 없으면 nil(줄 없음).
    package static func personStatusText(_ status: GroupPersonRankRowState.Status?) -> String? {
        switch status {
        case .working(let seconds): return GroupsText.workingFor(hoursMinutes(seconds))
        case .resting: return GroupsText.statusResting
        case .disconnected: return GroupsText.statusDisconnected
        case .focus: return GroupsText.statusFocus
        case nil: return nil
        }
    }

    /// 주 넘기기 이름: "이번 주" · "지난주" · "3주 전".
    package static func weekName(weeksAgo: Int) -> String {
        switch weeksAgo {
        case ...0: return GroupsText.thisWeek
        case 1: return GroupsText.lastWeek
        default: return GroupsText.weeksAgo(weeksAgo)
        }
    }

    /// 리그 · 사람별 순위 빈 글(이번 주 / 지난 주).
    package static func leagueEmptyText(weeksAgo: Int) -> String {
        weeksAgo == 0 ? GroupsText.leagueEmptyThisWeek : GroupsText.leagueEmptyPastWeek
    }

    package static func personEmptyText(weeksAgo: Int) -> String {
        weeksAgo == 0 ? GroupsText.personEmptyThisWeek : GroupsText.personEmptyPastWeek
    }

}
