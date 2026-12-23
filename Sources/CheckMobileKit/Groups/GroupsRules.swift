import CheckCore
import Foundation

/// 그룹 화면의 순수 규칙(1.0.20 B안 보완 (5)(6)(7)). 맥 `swift test` 가 잰다.
package enum GroupsRules {
    /// 칩이 이보다 많으면 칩 줄 대신 '고른 그룹 이름 한 줄 + 펼침 메뉴'(보완 (6)). 한 사람 그룹 상한은 5(GR-01).
    package static let chipMenuThreshold = 3

    package static func usesMenu(chipCount: Int) -> Bool { chipCount > chipMenuThreshold }

    /// 〔1.0.24 · F07〕 그룹 화면 · 그룹 설정이 아직 그룹 현황(카드)을 못 받았을 때: 받는 중이면 도는 표시, 화면을 연 뒤 받기가 실패했고
    /// 다시 받는 중이 아니면 실패 줄 + [다시 시도]. 연 시각보다 앞선 실패는 세지 않는다(열 때 다시 부르므로 — 사람 프로필과 같은 규칙).
    package static func detailLoadFailed(fetching: Bool, failedAt: Date?, openedAt: Date) -> Bool {
        guard !fetching, let failedAt else { return false }
        return failedAt >= openedAt
    }

    /// 고른 그룹 id 를 정한다: 저장한 값이 목록에 있으면 그것, 없으면 처음 든 그룹(목록 첫 줄 — 서버가 처음 든 순서로 준다).
    /// 그룹이 0개면 nil(= 개인).
    package static func resolvedSelection(saved: String?, items: [GroupChipItem]) -> String? {
        if let saved, items.contains(where: { $0.id == saved }) { return saved }
        return items.first?.id
    }

    /// 메시지 탭·앱 아이콘 배지에 더할 대화방 안 읽음 — 방 알림을 끈 방과 '이 그룹 알림 끄기'를 켠 그룹은 뺀다(목록 줄 숫자는 그대로 보인다).
    package static func chatBadge(_ items: [GroupChipItem], notifyMuted: Set<String> = []) -> Int {
        items.reduce(0) { $0 + ($1.chatMuted || notifyMuted.contains($1.id) ? 0 : max(0, $1.chatUnread)) }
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

    // MARK: 지금 탭 그룹 고르기 팝업(1.0.22 · 대표 #d_IfKcSmb5GTMo "아이폰·안드로이드도 맥처럼 바꾸기")

    /// 그룹 카드 이름(▾)을 누르면 뜨는 팝업의 한 줄.
    package enum GroupPickerEntry: Equatable, Sendable {
        /// 내 그룹 하나(이름 · 지금 고른 그룹이면 체크).
        case group(id: String, name: String, isSelected: Bool)
        /// 맨 아래 '+ 그룹'(만들기 · 코드 넣기 · 찾기 — 내 그룹 시트).
        case addGroup
    }

    /// 팝업 줄들: 내 그룹(서버 `team_mine` 순서 그대로) → '+ 그룹'. 그룹이 하나여도 같은 팝업이다(맥 · 안드로이드 같은 순서).
    /// 그룹이 0개면 팝업이 없다 — 카드 대신 '혼자서도 돼요' 카드가 코드 넣기 · 찾기 · 만들기를 든다.
    package static func pickerEntries(items: [GroupChipItem], selectedID: String?) -> [GroupPickerEntry] {
        guard !items.isEmpty else { return [] }
        return items.map { .group(id: $0.id, name: $0.name, isSelected: $0.id == selectedID) } + [.addGroup]
    }

    // MARK: 대화방 줄 묶기(1.0.22 · 대표 "보내는 사람 프로필 사진도 … 카톡방 참고")

    /// 화면 상태 → 공용 묶음 재료. **규칙은 CheckCore `GroupChatRuns` 한 벌**(맥 · 아이폰 같이 씀 · 주인 버그 개선 — 바꾸려면 그쪽에).
    /// 아직 서버에 안 간 내 줄(보내는 중 · 보내지 못함)은 시각을 모르는 말로 넣는다 — 같은 분 묶음에 잇지 않는다(규칙 ②).
    package static func chatRunInput(_ message: GroupChatMessageState) -> GroupChatRunInput {
        GroupChatRunInput(senderID: message.senderID, isMine: message.isMine,
                          sentAt: (message.isPending || message.sendFailed) ? nil : message.sentAt)
    }

    /// 글 목록(위 → 아래) → 줄마다 사진 · 별명 · 시각 판정(`GroupChatRuns.marks`).
    package static func chatMarks(_ messages: [GroupChatMessageState]) -> [GroupChatRunMark] {
        GroupChatRuns.marks(messages.map(chatRunInput))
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
        if row.workingCount > 0 { return GroupsText.workingCount(row.workingCount) }
        // 〔1.0.25 출시 전 R49〕 이번 주 기록이 아예 없으면 '이번 주 기록 없음'(안드로이드 leagueWorking 과 같은 갈림).
        return row.averageSeconds > 0 ? GroupsText.nobodyWorkingShort : GroupsText.leagueNoRecord
    }

    /// 〔1.0.25 출시 전 R49 · 시안 §1-4〕 막대 길이 = 그 그룹의 **주간 목표 달성률**(1인당 평균 ÷ 목표, 0~1 에서 멈춤).
    /// 전엔 1등과 견준 길이(`barFraction`)였다 — % 글과 막대가 같은 값을 말하게 바꾼다. 목표를 모르면 nil.
    package static func leagueGoalProgress(_ row: GroupLeagueRowState) -> Double? {
        guard let hours = row.weeklyGoalHours, hours > 0 else { return nil }
        return min(1, max(0, Double(row.averageSeconds) / Double(hours * 3600)))
    }

    /// 〔R49〕 막대 오른쪽 '63%'(반올림은 0에서 먼 쪽 — 안드로이드 leaguePercent 와 같음). 평균 0 · 목표 모름은 '—'.
    package static func leaguePercentText(_ row: GroupLeagueRowState) -> String {
        guard row.averageSeconds > 0, let progress = leagueGoalProgress(row) else { return GroupsText.leagueNoPercent }
        return "\(Int((progress * 100).rounded(.toNearestOrAwayFromZero)))%"
    }

    /// 〔R49〕 리그 줄 둘째 줄 조각. 이번 주 = [인원, 근무 중(또는 없음 · 기록 없음), 목표] · 지난 주 = [인원, 목표](근무 중 조각은 주 판정으로 뺀다).
    package static func leagueSubtitlePieces(_ row: GroupLeagueRowState, isPastWeek: Bool) -> [String] {
        var pieces = [GroupsText.memberCount(row.visibleMembers)]
        if !isPastWeek { pieces.append(leagueWorkingText(row)) }
        if let hours = row.weeklyGoalHours, hours > 0 { pieces.append(GroupsText.leagueGoal(hours)) }
        return pieces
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

    // MARK: 그룹 화면 · 설정 · 초대 · 내 그룹(명세 3·4·5·8·9)

    /// 그룹장 · 부그룹장(목표 연필 · 코드 바꾸기 · 가입 요청 · 지난 확성기). 운영자 관리 그룹은 관리 칸이 없다.
    /// 〔1.0.20 · SF-06 · 가이드라인 1.2〕 대화방 글에 [이 글 신고하기]를 다는가 — 신고 문(그룹 화면) · 남의 글 · 서버에 닿은 글(임시 id 는 음수) ·
    /// 운영자가 가린 글이 아님. 신고는 `report_target('team_chat', p_ref: 글 id, p_team_id)`.
    package static func canReportMessage(_ message: GroupChatMessageState, canReport: Bool) -> Bool {
        guard canReport, !message.isMine, !message.isPending, message.id > 0 else { return false }
        return !message.isHidden
    }

    /// 〔1.0.24 · '새 글 N개 ↓' · 안드로이드 판 13 85ba2c81 과 같은 규칙〕 그룹 대화방 끝이 바뀌었을 때 무엇이 새로 붙었나.
    /// 그룹은 줄 자리가 아니라 **본 가장 큰 서버 글 id**(`seenMaxID`)로 판단한다 — 차단으로 맨 아래 글이 걸러지거나(작아짐) 되살아나도(같음) 새 글이 아니다.
    ///  · `jumps`: 처음 연 방(본 것 없음) · 받은 줄이 통째로 바뀜(첫 서버 글 id > 본 가장 큰 id — 틈) → 맨 밑에서 다시 선다.
    ///  · `arrival.count`: 본 것보다 큰 id 의 **남의** 글 수. `anyMine`: 그 가운데 내 글이 있거나, 끝 줄이 바뀌었고 그 줄이 내가 보내는 중인 글.
    ///  · 새로 둘 넘게 한꺼번에 와도 판단은 같다(안드로이드 옛 판정 '줄 번호 ≤ 1' 이 맨 밑에서 못 따라가던 자리 — 시험이 잰다).
    package static func chatArrival(_ messages: [GroupChatMessageState], seenMaxID: Int64?, lastChanged: Bool) -> GroupChatArrival {
        let serverMax = messages.lazy.filter { $0.id > 0 }.map(\.id).max()
        let nextSeen = [seenMaxID, serverMax].compactMap { $0 }.max()
        guard let seen = seenMaxID else {
            return GroupChatArrival(jumps: true, arrival: MessagesArrival(count: 0, anyMine: false), seenMaxID: nextSeen)
        }
        if let firstServer = messages.first(where: { $0.id > 0 }), firstServer.id > seen {
            return GroupChatArrival(jumps: true, arrival: MessagesArrival(count: 0, anyMine: false), seenMaxID: nextSeen)
        }
        let fresh = messages.filter { $0.id > seen }
        let sendingNow = lastChanged && messages.last.map { $0.isMine && $0.isPending } == true
        let arrival = MessagesArrival(count: fresh.filter { !$0.isMine }.count, anyMine: sendingNow || fresh.contains { $0.isMine })
        return GroupChatArrival(jumps: false, arrival: arrival, seenMaxID: nextSeen)
    }

    /// 〔1.0.24 · 안드로이드 판 13 ead00a34 와 같은 자리〕 말풍선 편집 메뉴에 [차단]을 다는가 — 남의 글 · 보낸 사람을 안다(탈퇴 아님) ·
    /// 가린 글 아님(가린 글은 기울인 안내 그대로) · 차단할 문(메시지 스토어)이 있다 · 이미 차단해 숨긴 사람이 아니다. 보내는 중은 내 글뿐이라 따로 보지 않는다.
    package static func canBlockSender(_ message: GroupChatMessageState, blockAvailable: Bool, alreadyBlocked: Set<String>) -> Bool {
        guard blockAvailable, !message.isMine, let sender = message.senderID, !sender.isEmpty, !alreadyBlocked.contains(sender) else { return false }
        return !message.isHidden
    }

    /// 〔1.0.24 · A46 · 결재 #d_9xzfoKYshnX2 · REACTIONS-HIDE-contract §2-6〕 말풍선 메뉴에 [가리기]를 다는가 — 서버 문(`features.team_chat_hide`)이 열렸고 ·
    /// 이 그룹의 그룹장 · 부그룹장이고(운영자가 관리하는 그룹은 아님 — 확성기 내리기와 같은 판정) · 서버에 닿은 글(보내는 중 · 실패 아님) ·
    /// 아직 가리지 않은 글(글 · 이모티콘 · 사진). 내 글도 가릴 수 있다. **부그룹장은 그룹장 글을 못 가린다**(아는 때만 거른다 — 모르면 서버가 `forbidden`).
    package static func canHideMessage(_ message: GroupChatMessageState, hideOpen: Bool, card: GroupCardState?, senderRole: GroupRole?) -> Bool {
        guard hideOpen, let card, canManage(card), message.id > 0, !message.isPending, !message.sendFailed, !message.isHidden else { return false }
        return !deputyFacesOwner(message, card: card, senderRole: senderRole)
    }

    /// 〔1.0.24 · A46〕 그룹장 · 부그룹장이 가린 자리표에 [다시 보이기]를 다는가 — 운영자가 가린 자리표에는 메뉴가 없다(서버도 `admin_hidden` 으로 막는다).
    package static func canUnhideMessage(_ message: GroupChatMessageState, hideOpen: Bool, card: GroupCardState?, senderRole: GroupRole?) -> Bool {
        guard hideOpen, let card, canManage(card), message.id > 0, case .hiddenByLeader = message.kind else { return false }
        return !deputyFacesOwner(message, card: card, senderRole: senderRole)
    }

    /// 부그룹장이 그룹장 글을 마주했나(서버 `forbidden` 과 같은 판정 — 내 글이면 아니다).
    private static func deputyFacesOwner(_ message: GroupChatMessageState, card: GroupCardState, senderRole: GroupRole?) -> Bool {
        card.role == .deputy && !message.isMine && senderRole == .owner
    }

    /// 〔1.0.24 · A46〕 가리기 · 다시 보이기 답 → 안내 한 줄. 됐으면 '글을 가렸어요' / '글을 다시 보이게 했어요'.
    /// 〔1.0.25 · 반응〕 반응을 달 수 있는 글 — 문이 열렸고 · 서버 글(보내는 중 · 실패 아님) · 가린 글 아님 · 그릴 수 없는 사진(자리표) 아님.
    /// 글 · 이모티콘 · 사진 모두(안드로이드 판 13 과 같다).
    package static func canReact(_ message: GroupChatMessageState, open: Bool) -> Bool {
        guard open, message.id > 0, !message.isPending, !message.sendFailed else { return false }
        switch message.kind {
        case .text: return true
        case .photo(let attachment, _): return attachment != nil
        case .hiddenByOperator, .hiddenByLeader: return false
        }
    }

    package static func hideText(_ outcome: GroupChatHideOutcome, hiding: Bool) -> String {
        switch outcome {
        case .done(let hidden, _): hidden ? GroupsText.messageHiddenToast : GroupsText.messageUnhiddenToast
        case .forbidden: hiding ? GroupsText.hideForbidden : GroupsText.unhideForbidden
        case .adminDecided: GroupsText.hideAdminDecided
        case .adminHidden: GroupsText.unhideAdminHidden
        case .notFound: GroupsText.hideNotFound
        case .suspended: GroupsText.suspendedAction
        case .unavailable: GroupsText.hideUnavailable
        case .failed: hiding ? GroupsText.hideFailed : GroupsText.unhideFailed
        }
    }

    /// 〔그룹 사진 1.0.24 · 계약 group-photo-1206 §8-3-4 · §8-7-1〕 리그 줄 길게 누르기 신고 입구. 신고 문이 닫혔거나 내 그룹 줄이면 없음.
    /// 이름이 보이는 남의 줄 = `.group`(지금 [이 그룹 신고] — 사진이 있으면 시트 첫 걸음에서 고른다). 이름 가린 남의 줄은 이름 신고가 뜻이 없어
    /// 사진 문이 열리고 사진이 보일 때만 `.photoOnly`([그룹 사진 신고]). 1.0.23 의 `canReportLeagueRow` 는 `== .group` 과 같았다.
    package static func leagueReport(_ row: GroupLeagueRowState, canReport: Bool, photoOpen: Bool) -> GroupLeagueReport? {
        guard canReport, !row.isMine else { return nil }
        guard row.nameHidden else { return .group }
        return photoOpen && row.photoURL != nil ? .photoOnly : nil
    }

    /// 〔1.0.24 · 계약 §8-5-3 · §8-7-1〕 공개 찾기 줄의 깃발. 내 그룹 줄은 신고 입구가 없다(자기 그룹 신고는 그룹 설정 [이 그룹 신고]로만 —
    /// 맥 · 안드로이드도 남의 그룹 줄에만). 이름 가린 줄은 사진 문 ∧ 사진 보임일 때만 [그룹 사진 신고], 그 밖은 지금 깃발(`.group`).
    package static func publicReport(_ row: GroupPublicRowState, canReport: Bool, photoOpen: Bool) -> GroupLeagueReport? {
        guard canReport, !row.isMember else { return nil }
        guard row.nameHidden else { return .group }
        return photoOpen && row.photoURL != nil ? .photoOnly : nil
    }

    /// 〔1.0.24 · 계약 §8-1-10 · §8-3-17 · §8-7-3〕 그룹 신고(`.group`)에서 고를 수 있는 것.
    ///  · [그룹 이름]: 그룹장은 못 한다(신고 대상 = 그룹장 = 자기라 서버가 늘 invalid). 남의 그룹(`card` 없음)은 된다.
    ///  · [그룹 사진]: 사진 문 ∧ 사진 있음(가렸으면 서버가 경로를 null 로 줘 없음) ∧ 내가 올린 사진이 아님(`photo_mine` 하나로 — 역할로 빼지 않는다).
    /// 둘이면 시트 첫 걸음 '무엇을 신고할까요?', 하나면 그것으로 바로, 없으면 설정 줄을 숨긴다.
    package static func reportChoices(card: GroupCardState?, photoOpen: Bool, hasPhoto: Bool) -> [GroupReportChoice] {
        var choices: [GroupReportChoice] = []
        if card?.role != .owner { choices.append(.name) }
        if photoReportable(photoMine: card?.photoMine == true, hasPhoto: hasPhoto, gateOpen: photoOpen) { choices.append(.photo) }
        return choices
    }

    /// 〔1.0.24〕 [그룹 사진]을 신고할 수 있나(인계 B1-4).
    package static func photoReportable(photoMine: Bool, hasPhoto: Bool, gateOpen: Bool) -> Bool {
        gateOpen && hasPhoto && !photoMine
    }

    /// 〔1.0.24 · 그룹 사진 바꾸기〕 그룹 사진 칸 · 큰 표지 누르기를 여는 역할 — 그룹장 · 부그룹장. **`adminManaged` 를 보지 않는다**
    /// (#d_juIw4xHqPWH9 — 그룹 사진에는 소마 예외가 없다). `canManage` · `isOwner` 는 소마에서 늘 거짓이라 쓰지 않는다.
    package static func canEditGroupPhoto(_ card: GroupCardState) -> Bool {
        card.role == .owner || card.role == .deputy
    }

    /// 〔1.0.25 · 그룹 만들 때 사진 필수 §3〕 그룹 화면 맨 위 띠 — 그룹장 · 부그룹장에게만, 사진 문이 열렸고 보이는 사진이 없을 때만.
    /// 차례는 안드로이드 `GroupSettingsStore.photoBand` · 맥 0.4.5 와 같다: 잠금 → 가림 → 만든 직후 실패(든 사진) → 사진 없음.
    package static func photoBand(_ card: GroupCardState?, photoOpen: Bool, holdsCreatePhoto: Bool) -> GroupPhotoBand? {
        guard photoOpen, let card, canEditGroupPhoto(card), card.photoURL == nil else { return nil }
        if card.photoLocked { return .locked }
        if card.photoHidden { return .hidden }
        if holdsCreatePhoto { return .failed }
        return .prompt
    }

    /// 〔1.0.25 · §1〕 [만들기]가 켜지나 — 올바른 이름 ∧ (사진 문이 닫혔거나 사진을 골랐다). 문이 닫히면 지금 그대로 사진 없이 만든다.
    package static func canSubmitCreate(name: String, photoOpen: Bool, hasPhoto: Bool) -> Bool {
        validGroupName(name) != nil && (!photoOpen || hasPhoto)
    }

    /// 〔1.0.24〕 사진 칸 안내 줄 — 잠금이 가림보다 앞선다. 가림은 경로와 상관없다(계약 §8-3-12 — 가리면 서버가 경로를 늘 null 로 준다).
    package static func photoNote(locked: Bool, hidden: Bool) -> GroupPhotoNote? {
        if locked { return .locked }
        return hidden ? .hidden : nil
    }

    /// 〔1.0.24〕 바꾸기 · 지우기 결과 한 줄. 실패 글자는 둘이 따로다(계약 §8-3-1 — 지우기 실패에 올리기 실패 글자를 쓰지 않는다).
    /// 거절(권한 · 잠금 · 정지)은 서버 세 함수가 같은 순서로 거절하므로 같은 글자.
    package static func photoText(_ outcome: GroupPhotoOutcome) -> String {
        switch outcome {
        case .changed: return GroupsText.photoChanged
        case .forbidden: return GroupsText.photoForbidden
        case .locked: return GroupsText.photoLockedNote
        case .suspended: return GroupsText.suspendedAction
        case .rateLimited: return GroupsText.photoRateLimited
        case .notEnabled, .failed: return GroupsText.photoFailed
        }
    }

    package static func canManage(_ card: GroupCardState) -> Bool {
        !card.adminManaged && card.role != .member
    }

    /// 그룹장만(이름 · 공개 · 승인 스위치 · 부그룹장 지정 · 넘기기 · 해산).
    package static func isOwner(_ card: GroupCardState) -> Bool {
        !card.adminManaged && card.role == .owner
    }

    /// 초대 입구(그룹 화면 타일 · 지금 탭 카드 [초대])가 서는가 — 서버가 invite 를 준 사람만(명세 8-1 'invite 가 null 이면 입구 없음').
    package static func showsInvite(_ card: GroupCardState, _ home: GroupHomeState?) -> Bool {
        guard card.canInvite else { return false }
        guard let home else { return card.role != .member }
        return home.invite != nil
    }

    /// 정보 카드 둘째 줄: "6 / 50명 · 부그룹장 다나"(여럿이면 "부그룹장 다나 외 1").
    package static func infoLine(_ card: GroupCardState, _ home: GroupHomeState) -> String {
        var parts = [GroupsText.memberOfLimit(card.memberCount, home.memberLimit)]
        if let deputies = GroupsText.deputyLine(home.deputyNames) { parts.append(deputies) }
        return parts.joined(separator: " · ")
    }

    /// 목표 대비 %(0 이상, 반올림 — 100 을 넘을 수 있다). 목표나 평균을 모르면 nil.
    package static func goalPercent(averageSeconds: Int?, goalHours: Int?) -> Int? {
        guard let averageSeconds, let goalHours, goalHours > 0 else { return nil }
        return Int((Double(max(0, averageSeconds)) / Double(goalHours * 3600) * 100).rounded())
    }

    // MARK: 〔새 디자인 2단계 · 그룹 화면〕 무대 · 순위 줄(C16) — 안드로이드 `GroupHomeRules` 와 같은 뜻

    /// 무대에 설 사람: 근무 중(끊김 아님)인 줄을 순위 순으로 최대 셋. 근무를 숨긴 나는 서지 않는다.
    /// (착용 캐릭터를 이 빌드가 그릴 수 없는 사람은 화면이 뺀다 — 물음표 그림 금지.)
    package static func stage(_ rows: [GroupPersonRankRowState], showWork: Bool) -> [GroupPersonRankRowState] {
        Array(rows.filter { row in
            guard case .working = row.status else { return false }
            return !row.isMe || showWork
        }.prefix(stageMax))
    }

    package static let stageMax = 3

    /// 〔B3〕 지금 탭 그룹 카드 머리 얼굴: 근무 중 가운데 다른 사람 먼저 · 나는 끝(근무 줄 이름 차례와 같다), 최대 3.
    package static func headFaces<T>(_ working: [T], isMe: (T) -> Bool) -> [T] {
        Array((working.filter { !isMe($0) } + working.filter(isMe)).prefix(3))
    }

    /// 무대 캐릭터 id — 표가 아는 착용 → 줄이 실어 온 착용. 이 빌드가 그릴 수 없으면(`canDraw`) 그 사람은 서지 않는다(물음표 그림 금지).
    package static func stageCharacters(_ rows: [GroupPersonRankRowState], characters: AppUserCharacterDirectory,
                                        canDraw: (String) -> Bool) -> [String] {
        rows.compactMap { row in
            guard let id = characters.characterID(for: row.id) ?? row.character, canDraw(id) else { return nil }
            return id
        }
    }

    /// 순위 줄 아래 상태 글과 뜻. 근무 중 = "근무 중 · 1시간 20분째"(1분 안 = "근무 중 · 방금 시작했어요") · 끊김 · 쉬는 중 · 집중.
    /// 그룹 화면 '이번 주 순위'와 순위 탭 그룹 사람별 판(〔1.0.25 출시 전 R03〕)이 같은 이 규칙을 쓴다(안드로이드 `GroupHomeRules.status` 와 같은 갈림).
    package static func homeStatus(_ status: GroupPersonRankRowState.Status?) -> (text: String, kind: GroupHomeStatusKind)? {
        switch status {
        case .working(let seconds):
            return (seconds >= 60 ? GroupsText.profileWorking(hoursMinutes(seconds)) : GroupsText.profileWorkingJustStarted, .working)
        case .disconnected: return (GroupsText.statusDisconnected, .stale)
        case .resting: return (GroupsText.statusResting, .resting)
        case .focus: return (GroupsText.statusFocus, .resting)
        case nil: return nil
        }
    }

    /// 얼굴 점(상태 글과 한 짝): 근무 중 = 초록 · 끊김 = 대기색 · 쉬는 중 · 집중 · 없음 = 점 없음(안드로이드 `PhonePersonRow` 와 같은 갈림).
    package static func homePresence(_ kind: GroupHomeStatusKind?) -> PresenceStatus? {
        switch kind {
        case .working: return .working
        case .stale: return .pending
        case .resting, nil: return nil
        }
    }

    /// 순위 줄 읽는 말 한 문장: "1위, 다나, 근무 중 · 1시간 20분째, 이번 주 26시간 5분". 근무를 숨긴 내 줄(rank nil) = "나, 이 그룹엔 근무를 안 보여요".
    package static func homeRowSpoken(rank: Int?, row: GroupPersonRankRowState) -> String {
        guard let rank else { return "\(GroupsText.meChip), \(GroupsText.myRowHidden)" }
        var parts = ["\(rank)위", row.isMe ? "\(row.name), \(GroupsText.meChip)" : row.name]
        if let status = homeStatus(row.status) { parts.append(status.text) }
        parts.append("\(GroupsText.thisWeek) \(hoursMinutes(row.seconds))")
        return parts.joined(separator: ", ")
    }

    /// 순위 머리 오른쪽 "● 3명 근무 중" — 지금 근무 중인 줄 수.
    package static func workingCount(_ rows: [GroupPersonRankRowState]) -> Int {
        rows.filter { if case .working = $0.status { return true } else { return false } }.count
    }

    /// 초대 코드 아래 줄: "7일 뒤 만료 · 20번 중 3번 씀" · "만료 없음 · 횟수 제한 없음". 남은 날은 KST 날짜로 센다.
    package static func inviteUsageLine(_ invite: GroupInviteState, now: Date, calendar: Calendar = MobileRelativeTime.kst) -> String {
        let expiry: String
        if let expiresAt = invite.expiresAt, expiresAt <= now {
            expiry = GroupsText.expired
        } else if let expiresAt = invite.expiresAt {
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: expiresAt)).day ?? 0
            expiry = GroupsText.expiresIn(days: days)
        } else {
            expiry = GroupsText.noExpiry
        }
        let uses = invite.maxUses.map { GroupsText.usesOf(invite.usedCount, $0) } ?? GroupsText.noUseLimit
        return "\(expiry) · \(uses)"
    }

    /// 나가기를 눌렀을 때의 갈래(명세 4-3).
    package static func leaveConfirm(_ card: GroupCardState) -> GroupLeaveConfirm {
        if card.adminManaged { return .adminManaged }
        guard card.role == .owner else { return .member }
        return card.memberCount > 1 ? .ownerMustTransfer : .ownerAlone
    }

    /// 멤버 화면 ⋯ 메뉴의 관리 동작(명세 4-2). 나 자신 · 운영자 관리 그룹 · 그룹원이 보는 메뉴에는 없다.
    /// 부그룹장은 일반 그룹원만 내보낼 수 있다(계약 l.414). 정지된 사람은 부그룹장으로 지정하거나 넘길 수 없다.
    package static func memberActions(viewer: GroupCardState, target: GroupMemberState) -> [GroupMemberAction] {
        guard !viewer.adminManaged, !target.isMe, target.role != .owner else { return [] }
        switch viewer.role {
        case .owner:
            var actions: [GroupMemberAction] = []
            if target.role == .deputy {
                actions.append(.removeDeputy)
            } else if !target.isSuspended {
                actions.append(.makeDeputy)
            }
            if !target.isSuspended { actions.append(.transferOwner) }
            actions.append(.kick)
            return actions
        case .deputy:
            return target.role == .member ? [.kick] : []
        case .member:
            return []
        }
    }

    /// 멤버 화면 줄 순서: 그룹장 → 부그룹장 → 나 → 나머지(이름순).
    package static func sortedMembers(_ members: [GroupMemberState]) -> [GroupMemberState] {
        func rank(_ m: GroupMemberState) -> Int {
            switch m.role {
            case .owner: return 0
            case .deputy: return 1
            case .member: return m.isMe ? 2 : 3
            }
        }
        return members.sorted { rank($0) != rank($1) ? rank($0) < rank($1) : $0.name < $1.name }
    }

    /// 가입 요청 [승인] 오류 한 줄(명세 9-2). 성공이면 nil.
    package static func decisionError(_ decision: GroupRequestDecision) -> String? {
        switch decision {
        case .ok: return nil
        case .full: return GroupsText.requestFull
        case .limitTeams: return GroupsText.requestLimitTeams
        case .notFound: return GroupsText.requestNotFound
        case .failed: return GroupsText.retryLater
        }
    }

    /// 내 그룹 시트 줄 둘째 줄: "79명 · 비공개 · ● 14명 근무 중"(근무 중이 없으면 그 칸은 뺀다).
    package static func myGroupLine(_ card: GroupCardState) -> String {
        var parts = [GroupsText.memberCount(card.memberCount),
                     card.isPublic ? GroupsText.visibilityPublic : GroupsText.visibilityPrivate]
        if !card.workingNames.isEmpty { parts.append("● " + GroupsText.workingCount(card.workingNames.count)) }
        return parts.joined(separator: " · ")
    }

    /// 내 그룹 시트 줄 칩: 운영자 관리 / 그룹장 / 부그룹장(그룹원은 없음).
    package static func myGroupChip(_ card: GroupCardState) -> String? {
        card.adminManaged ? GroupsText.adminManaged : roleBadge(card.role)
    }

    /// 〔B11e ③ · 두 폰 합의 12-11〕 내 그룹 줄 배지 하나: 안 읽은 대화 수(방 알림 끔이면 흐린 배지),
    /// 없으면 관리하는 사람(그룹장 · 부그룹장)에게 받은 가입 요청 수. 둘 다 없으면 nil.
    package static func myGroupBadge(_ item: GroupChipItem, card: GroupCardState?) -> (count: Int, muted: Bool)? {
        if item.chatUnread > 0 { return (item.chatUnread, item.chatMuted) }
        if let card, canManage(card), card.pendingRequests > 0 { return (card.pendingRequests, false) }
        return nil
    }

    /// 〔B11e ⑥ · 두 폰 합의 12-11〕 1인당 주 목표 시간 범위 — 서버 · 맥 · 안드로이드 · 지금 탭 목표와 같은 1~168
    /// (옛 그룹 시트 1~80 은 다른 기기에서 80 넘게 정한 그룹을 범위 밖 값으로 받았다).
    package static let goalHoursRange: ClosedRange<Int> = 1...168

    /// 그룹을 더할 수 있나(GR-01 — 든 그룹 수가 상한보다 적다). 기다리는 요청은 세지 않는다(서버가 승인 때 다시 잰다).
    package static func canAddGroup(count: Int, max: Int) -> Bool { count < max }

    /// '새 그룹 만들기' 부제(명세 5).
    package static func createSubtitle(_ ability: GroupCreateAbility) -> String {
        switch ability {
        case .allowed: return GroupsText.createAllowed
        case .needsSocialAccount: return GroupsText.createNeedsSocial
        case .suspended: return GroupsText.createSuspended
        }
    }

    /// 그룹 이름 칸 검사(1~20자 · 앞뒤 공백 걷음 — 계약 ◇7). 맞으면 걷은 이름, 아니면 nil.
    package static func validGroupName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...GroupsText.nameLimit).contains(name.count) else { return nil }
        return name
    }

    /// 초대 코드 칸 다듬기: 공백을 걷고 대문자로(코드는 대문자 · 숫자 — 계약 l.419). 비면 nil.
    package static func normalizedCode(_ raw: String) -> String? {
        let code = raw.filter { !$0.isWhitespace }.uppercased()
        return code.isEmpty ? nil : code
    }

    /// 들어가기 결과 한 줄(명세 9-3).
    package static func joinText(_ outcome: GroupJoinOutcome, teamsMax: Int) -> String {
        switch outcome {
        case .joined(_, let name): return GroupsText.joinedToast(name)
        case .requested: return GroupsText.requestSent
        case .alreadyMember: return GroupsText.alreadyMember
        case .notFound: return GroupsText.joinNotFound
        case .expired: return GroupsText.joinExpired
        case .usedUp: return GroupsText.joinUsedUp
        case .full: return GroupsText.joinFull
        case .limitTeams: return GroupsText.joinLimitTeams(teamsMax)
        case .suspended: return GroupsText.suspendedAction
        case .failed: return GroupsText.retryLater
        }
    }

    /// 만들기 실패 한 줄(명세 6 결과). 만들었으면 · 이유 카드로 가는 갈래(not_allowed · suspended)는 nil.
    package static func createText(_ outcome: GroupCreateOutcome, teamsMax: Int) -> String? {
        switch outcome {
        case .created, .notAllowed, .suspended: return nil
        case .limitTeams: return GroupsText.createLimitTeams(teamsMax)
        case .limitCreated: return GroupsText.createLimitCreated
        case .limitDaily: return GroupsText.createLimitDaily
        case .nameInvalid: return GroupsText.nameInvalid
        case .failed: return GroupsText.retryLater
        }
    }

    /// 링크 미리보기 오류 한 줄(명세 10). 찾았거나 이미 든 그룹이면 nil(시트가 그 상태를 그린다).
    package static func previewErrorText(_ outcome: GroupPreviewOutcome) -> String? {
        switch outcome {
        case .found, .alreadyMember: return nil
        case .notFound: return GroupsText.previewNotFound
        case .expired: return GroupsText.joinExpired
        case .usedUp: return GroupsText.joinUsedUp
        case .full: return GroupsText.joinFull
        case .failed: return GroupsText.retryLater
        }
    }

    /// 공개 목록 빈 글 — 검색어가 있으면 '찾는 그룹이 없어요…', 없으면 '아직 공개 그룹이 없어요'.
    package static func publicEmptyText(query: String) -> String {
        query.isEmpty ? GroupsText.findEmptyAll : GroupsText.findEmptySearch
    }

    // MARK: 지금 탭 '혼자서도 돼요'(1.0.27 · 6번 · 20번)

    /// 〔1.0.27 · 6번 · 대표 #d_yIFarIKYxtnP〕 '혼자서도 돼요' 카드를 세우는가 — 이 로그인에서 내 그룹 목록을 **받은 뒤**(빈 목록 포함)에만.
    /// 받기 전 · 받기 실패를 '그룹 없음'으로 읽으면 그룹에 든 사람에게 앱을 켤 때마다 카드가 잘못 떴다(실패면 최대 5분 남음).
    /// 안드로이드 `NowScreen` 의 `groupsLoaded == true` 와 같은 문 — 받기 전에는 그룹 카드 자리에 아무것도 그리지 않는다.
    package static func showsSoloCard(itemsLoaded: Bool, hasGroups: Bool) -> Bool {
        itemsLoaded && !hasGroups
    }

    /// 든 그룹이 없고 살아 있는(아직 답 없는) 가입 요청이 있으면 카드 맨 위 한 줄 — 가장 최근 요청의 그룹 이름 + 나머지 수(안드로이드 판 16 과 같은 규칙).
    /// 그룹이 있거나 요청이 없으면 nil(줄 없음). 값은 '내 그룹' 시트가 그리는 `outgoingRequests` 그대로다.
    package static func soloPendingLine(hasGroups: Bool, requests: [GroupOutgoingRequestState]) -> String? {
        guard !hasGroups, let latest = requests.max(by: { $0.createdAt < $1.createdAt }) else { return nil }
        return GroupsText.soloPendingLine(latest.name, others: requests.count - 1)
    }

    // MARK: 나 탭(보완 4 · 명세 13)

    /// 프로필 카드 소속 줄: 고른 그룹 이름(+ "외 n") · 그룹이 0개면 "그룹 없음".
    package static func meProfileLine(items: [GroupChipItem], selectedID: String?) -> String {
        guard let selected = items.first(where: { $0.id == selectedID }) ?? items.first else { return GroupsText.meNoGroups }
        return GroupsText.meProfileGroup(selected.name, others: items.count - 1)
    }

    /// '내 그룹' 줄 오른쪽: "호두 연구소 · 주말 스터디  2/5" · 0개면 "그룹에 들어 보세요".
    package static func meRowDetail(items: [GroupChipItem], max: Int) -> String {
        guard !items.isEmpty else { return GroupsText.meJoinPrompt }
        return items.map(\.name).joined(separator: " · ") + "  " + "\(items.count)/\(max)"
    }
}

// MARK: - 〔1.0.23〕 대화방 최근 쪽을 다시 받을 때 남길 앞 글(`GroupsStore.applyRoomPage` · `ChatAutoLoadRules` ③)

extension GroupsRules {
    /// 최근 쪽(`incoming`, id 오름차순)을 받았을 때 지금 가진 서버 글(`current` 의 양수 id) 가운데 **그대로 둘 앞 글**.
    /// 둘이 이어질 때만(가진 글의 가장 새 id ≥ 최근 쪽의 가장 옛 id) 최근 쪽보다 옛 글을 남긴다. 이어지지 않거나(그 사이 한 쪽보다 많은 새 글)
    /// 최근 쪽이 비었으면 남기지 않는다 — 구멍 난 대화를 이어 보이게 하지 않는다.
    package static func olderKeptOnRefresh(current: [GroupChatMessageState], incoming: [GroupChatMessageState]) -> [GroupChatMessageState] {
        let server = current.filter { $0.id > 0 }
        guard let incomingOldest = incoming.map(\.id).min(),
              let currentNewest = server.map(\.id).max(),
              currentNewest >= incomingOldest else { return [] }
        return server.filter { $0.id < incomingOldest }.sorted { $0.id < $1.id }
    }
}

// MARK: 〔1.0.25 · '@이름'〕 대화방 목록 줄

extension GroupsRules {
    /// 대화방 목록 줄의 읽어 주기 값 — 나를 부른 안 읽은 글이 있으면 '나를 부른 글이 있어요'(세 기기 같은 글 `GroupChatMentionText.listTail` 의
    /// 앞 쉼표는 이어 붙이는 기기 몫이다 — 보이스오버는 값 앞에서 쉰다). 없으면 nil.
    package static func chatRowMentionValue(_ row: GroupChatRowState) -> String? {
        guard row.mentionsUnread else { return nil }
        return GroupChatMentionText.listTail.trimmingCharacters(in: CharacterSet(charactersIn: ", "))
    }

    /// 〔1.0.26 · 메시지 탭 새 줄〕 대화방 목록 줄의 읽는 말 — 화면에서 'n명'을 뺐어도 1.0.25 줄이 읽던 그대로(인계 "보이스오버 한 마디는 지금 그대로 ·
    /// 인원 수도 읽어 줘도 된다"): 이름 · 인원 · (알림 끔) · (시각) · 마지막 글(없으면 빈 방 글) · (안 읽은 수). 예전에는 버튼이 줄 조각을 이 순서로 이어 읽었다.
    /// '@'(나를 부른 글)는 여기 넣지 않는다 — 꼬리 값 `chatRowMentionValue` 가 따로 읽는다.
    package static func chatRowAccessibilityText(_ row: GroupChatRowState, timeText: String?) -> String {
        var parts = [row.name, GroupsText.memberCount(row.memberCount)]
        if row.muted { parts.append(GroupsText.chatRowMutedSpoken) }
        if let timeText { parts.append(timeText) }
        parts.append(row.lastLine ?? GroupsText.roomEmpty)
        if row.unread > 0 { parts.append(CountBadgeRule.text(row.unread)) }
        return parts.joined(separator: ", ")
    }

    /// 고르기 목록에서 뺄 사람(소문자 id) — 차단해서 화면에서 걷어낸 사람 + 차단 목록(맥과 같은 두 갈래). 서버는 차단 사이를 빼지 않으므로 앱이 뺀다(계약 §1).
    package static func mentionExcluded(hidden: Set<String>, blocked: [BlockedUser]) -> Set<String> {
        Set((Array(hidden) + blocked.map(\.userID)).map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
    }
}

/// 〔새 디자인 2단계 · 그룹 화면〕 순위 줄 상태의 뜻(색 · 점) — 근무 중 = 초록 점 · 끊김 = 대기색 점 · 쉬는 중 = 회색 글.
package enum GroupHomeStatusKind: Equatable, Sendable {
    case working
    case stale
    case resting
}

/// 〔새 디자인 2단계 · 그룹 화면〕 자리 값(시안 a-group — 안드로이드 `GroupHomeLayout` 과 같은 값).
package enum GroupHomeLayout {
    /// 무대가 있을 때 카드 위 여백(css:165 `.hero.grpx{margin-top:44px}`).
    package static let stageTop: CGFloat = 44
    /// 무대 캐릭터 칸 · 카드 위로 보이는 높이(판 테가 입 바로 아래 — css:166-169).
    package static let stageArt: CGFloat = 72
    package static let stageVisible: CGFloat = 38
    /// 무대 캐릭터 사이(오른쪽 끝에서 4 · 56 · 108).
    package static let stageStep: CGFloat = 52
    package static let stageEnd: CGFloat = 4
    /// 머리 가운데 이름이 나타나는 스크롤 거리(카드 이름 줄을 지나면).
    package static let titleAfterScroll: CGFloat = 120
}
