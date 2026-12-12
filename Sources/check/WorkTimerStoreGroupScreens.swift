import CheckCore
import Foundation

// 그룹 개편 M4(맥 화면 1) — 팝오버 안 그룹 화면의 판정 · 흐름 · 문구. 그리는 쪽은 `CheckGroupScreens.swift` 이고, 뷰는 여기 값을
// 읽고 여기 함수를 부르기만 한다(판정을 뷰에 흩지 않는다 — 시험이 이 파일만 재면 화면의 문 · 권한이 다 잡힌다).
// 근거: 결정 GR-01 · GR-02 · GR-05 · GR-07 · GR-08 · GR-09 · GR-10 · GR-11 · PR-02 · PR-03 · PR-04 · DV-04 · DV-09 · NT-01,
//       계약 판 1 §3-2 역할표 · §13-6 K(보이기 · stale) · §13-7(requests_out · invite_by_members).
//
// ★ 문은 하나다: `showsGroupScreens`(= `features.groups_ui`). 거짓이면(켜는 날 전 · 옛 서버) 이 파일의 화면 판정은 전부 거짓이고
//   `openGroupPanel` 은 아무것도 안 한다 — 지금 화면이 한 픽셀도 안 바뀐다.

// MARK: - 화면 갈래

/// 그룹 화면의 쪽. 설정은 언제나 **고른 그룹**의 것이다(다른 그룹 설정은 그 그룹을 고른 뒤 — 명단 · 역할이 고른 그룹 것뿐이라서).
enum GroupPanelPage: Equatable, Sendable {
    /// 내 그룹 · 기다리는 요청 · (찾기 | 코드 | 만들기).
    case hub(GroupHubMode)
    /// 고른 그룹 설정(내 설정 · 초대 · 받은 요청 · 관리 · 그룹원 · 나가기).
    case settings
    /// 고른 그룹 대화방(MS-05 — 화면 2, WorkTimerStoreGroupChat). 대화방 문(`showsGroupChat`)이 열렸을 때만.
    case chat
}

enum GroupHubMode: String, CaseIterable, Equatable, Sendable {
    case find, code, create

    var title: String {
        switch self {
        case .find: return "그룹 찾기"
        case .code: return "코드로 들어가기"
        case .create: return "만들기"
        }
    }
}

/// 한 번 더 눌러야 하는 일. 되돌리기 어렵거나 남에게 닿는 일만 여기 둔다(역할 바꾸기 · 요청 승인은 바로 한다).
enum GroupConfirm: Equatable {
    case leave
    case disband
    case rotateCode
    case kick(userID: String)
    case transfer(userID: String)
}

/// 그룹 설정 아래쪽 세 칸(셋째 판 4-4-3 ③ — 순서 그대로 '제목 · 개수 · ⌄' 한 줄로 접어 두고, 누르면 그 자리에서 펼친다).
enum GroupSettingsFold: Hashable, CaseIterable, Sendable {
    case admin, gameBlocks, roster
}

/// 그룹원 한 줄에 펼칠 수 있는 관리 단추(계약 §3-2 역할표).
enum GroupMemberAction: Equatable, CaseIterable {
    case makeDeputy, makeMember, transfer, kick

    var title: String {
        switch self {
        case .makeDeputy: return "부그룹장으로"
        case .makeMember: return "부그룹장 해제"
        case .transfer: return "그룹장 넘기기"
        case .kick: return "내보내기"
        }
    }
}

/// 그룹마다 내 설정 넷(`team_set_my_prefs`). 화면은 '켜짐 = 받는다/보인다'로 그린다 — 서버의 `*_muted` 는 뒤집어 싣는다.
enum GroupPrefField: CaseIterable, Equatable {
    case showWork, notify, celebrate, chat

    var title: String {
        switch self {
        case .showWork: return "이 그룹에 내 근무 보이기"
        case .notify: return "그룹 알림 받기"
        case .celebrate: return "목표 달성 축하 보기"
        case .chat: return "대화방 알림 받기"
        }
    }

    var detail: String {
        switch self {
        case .showWork: return "끄면 이 그룹 현황과 리그 숫자에서 내 근무가 빠져요"
        case .notify: return "그룹원 출근 인사 말풍선과 가입 알림이에요"
        case .celebrate: return "그룹이 주간 목표를 채우면 캐릭터가 축하해요"
        case .chat: return "그룹 대화방에 새 글이 오면 알려요"
        }
    }

    /// 지금 값(화면 기준 — 켜짐 = 보인다/받는다). 서버 기본값(PR-02 · NT-01)은 모두 켜짐이라 nil 도 켜짐으로 읽는다.
    func isOn(_ prefs: GroupPrefs?) -> Bool {
        switch self {
        case .showWork: return prefs?.showWork != false
        case .notify: return prefs?.notifyMuted != true
        case .celebrate: return prefs?.celebrate != false
        case .chat: return prefs?.chatMuted != true
        }
    }

    /// 이 칸만 바꾸는 쓰기 패치(나머지 nil = 안 바꿈).
    func patch(on: Bool) -> GroupPrefs {
        switch self {
        case .showWork: return GroupPrefs(showWork: on)
        case .notify: return GroupPrefs(notifyMuted: !on)
        case .celebrate: return GroupPrefs(celebrate: on)
        case .chat: return GroupPrefs(chatMuted: !on)
        }
    }
}

// MARK: - 코드 · 링크 입력

/// 받은 초대 링크(`https://<랜딩>/g/<code>`, DV-14)를 붙여 넣어도 들어가게 — 링크면 `/g/` 뒤 코드만 꺼낸다(대소문자 무관).
/// 앱은 주소를 **짓지** 않고(◇38) 읽기만 한다. 정규화(대문자 · 공백 · 하이픈 뺌)는 지금 규칙 그대로.
enum GroupInviteInput {
    static func code(from raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = text.range(of: "/g/", options: [.caseInsensitive, .backwards]) {
            let tail = text[range.upperBound...]
            let code = tail.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
            return SupabaseWorkService.normalizeInviteCode(String(code))
        }
        return SupabaseWorkService.normalizeInviteCode(text)
    }
}

// MARK: - 문구(DV-09 — '팀'이 아니라 '그룹', 영어 낱말 없음)

enum GroupScreenCopy {
    static let hubTitle = "그룹"
    static let settingsTitle = "그룹 설정"
    static let personalTitle = "혼자 쓰는 중"
    /// PR-03 개인 칸: '카드 대신 내 근무와 그룹에 들면 함께 보여요 안내'.
    static let personalLead = "그룹에 들면 함께 근무하는 사람이 여기 보여요. 근무 · 미션 · 상점은 지금도 다 쓸 수 있어요."
    static let waitingApproval = "승인 기다리는 중"
    static let cancelRequest = "요청 거두기"
    static let inviteCodeLabel = "초대 코드"
    static let codeOnlyForManagers = "초대 코드는 그룹장과 부그룹장만 볼 수 있어요"
    static let codeHint = "받은 초대 코드나 링크를 넣어 주세요"
    static let findEmpty = "찾는 그룹이 없어요"
    static let findLoading = "불러오는 중…"
    static let noRequests = "기다리는 가입 요청이 없어요"
    static let adminManaged = "운영자가 관리하는 그룹이에요. 이름 · 공개 · 승인은 운영자가 정해요"
    /// 그룹장의 [그룹 나가기] 확인 창 안 안내(셋째 판 4-4-3 ④ — 나가기 칸에 늘 떠 있던 두 줄을 확인 창으로 옮김).
    static let ownerLeaveNote = "그룹장은 다른 사람에게 넘긴 뒤에 나갈 수 있어요. 혼자 남았으면 나가는 순간 그룹이 없어져요"
    static let personalMemberPlaceholder = "그룹원"
    static let hiddenWork = "근무 시간을 보이지 않아요"
    static let hiddenChip = "비공개"
    /// 정지된 그룹원 줄의 상태 칩(G04b — 이름 · 캐릭터 · 배지만 남기고 근무 칸은 안 그린다).
    static let suspendedChip = "정지"
    static let staleSignal = "신호가 끊긴 지 좀 됐어요"
    static let joinedVisibleLine = "이 그룹에 내 근무가 보여요"
    static let joinedHiddenLine = "이 그룹에는 내 근무를 안 보여요"
    static let createdTitle = "그룹이 만들어졌어요"
    static let createdCaption = "이 코드를 알려 주세요"
    /// 만든 뒤 카드 제목 한 줄(셋째 판 decl-13 — 주소 글 줄 · 아래 안내 줄을 빼고 제목에 합침).
    static var createdHeadline: String { "\(createdTitle) · \(createdCaption)" }

    static func roleLabel(_ role: GroupRole?) -> String {
        switch role {
        case .owner?: return "그룹장"
        case .deputy?: return "부그룹장"
        default: return "그룹원"
        }
    }

    static func visibilityLabel(_ visibility: GroupVisibility?) -> String {
        visibility == .private ? "비공개" : "공개"
    }

    /// 내 그룹 한 줄 설명 — "그룹장 · 12명 · 공개 · 승인제".
    static func summaryLine(_ group: GroupSummary) -> String {
        var parts = [roleLabel(group.role)]
        if let count = group.memberCount { parts.append("\(count)명") }
        parts.append(visibilityLabel(group.visibility))
        if group.joinPolicy == .approval { parts.append("승인제") }
        return parts.joined(separator: " · ")
    }

    /// 공개 그룹 한 줄 설명 — "12명 · 주 40시간 · 승인제".
    static func publicLine(_ item: PublicGroupItem) -> String {
        var parts: [String] = []
        if let count = item.memberCount { parts.append("\(count)명") }
        if let hours = item.weeklyGoalHours { parts.append("주 \(hours)시간") }
        if item.joinPolicy == .approval { parts.append("승인제") }
        return parts.joined(separator: " · ")
    }

    /// 코드 미리보기 한 줄 — "그룹 아잉 · 3명 · 주 40시간".
    /// 미리보기가 이미 든 그룹일 때(G04b `is_member`) — 들어가기 대신 [열기].
    static let alreadyMemberLine = "이미 든 그룹이에요"
    static let openJoinedGroup = "열기"

    static func previewLine(_ preview: GroupInvitePreview) -> String {
        var parts = ["그룹 \(preview.name ?? "이름 없음")"]
        if let count = preview.memberCount { parts.append("\(count)명") }
        if let hours = preview.weeklyGoalHours { parts.append("주 \(hours)시간") }
        return parts.joined(separator: " · ")
    }

    static func joinButtonTitle(needsApproval: Bool) -> String {
        needsApproval ? "가입 요청 보내기" : "들어가기"
    }

    static func joinedTitle(_ name: String?) -> String {
        "\(name ?? "그룹")에 들어왔어요"
    }

    static func groupCountLine(count: Int, max: Int?) -> String {
        max.map { "내 그룹 \(count)/\($0)" } ?? "내 그룹 \(count)"
    }

    /// 그룹 화면 머리 오른쪽 — 다 찼을 때만 '5/5 · 더 들어갈 수 없어요'(셋째 판 decl-13). 덜 찼으면 nil(아무것도 안 씀).
    static func groupFullLine(count: Int, max: Int?) -> String? {
        guard let max, count >= max else { return nil }
        return "\(count)/\(max) · 더 들어갈 수 없어요"
    }

    /// 접은 칸 한 줄 — 제목 · 개수(셋째 판 4-4-3 ③). 개수가 없거나 0이면 제목만, '모두 막기'면 '막은 게임 모두'.
    static func foldTitle(_ title: String, count: Int?) -> String {
        guard let count, count > 0 else { return title }
        return "\(title) \(count)"
    }

    static func gameBlocksFoldTitle(_ keys: [String]?) -> String {
        let named = keys ?? []
        if named.contains(GameBlockKey.all) { return "\(GameBlockText.settingsTitle) 모두" }
        return foldTitle(GameBlockText.settingsTitle, count: named.count)
    }

    /// 확인 창 안 둘째 줄(없으면 nil) — 그룹장의 나가기만.
    static func confirmNote(_ confirm: GroupConfirm, isOwner: Bool) -> String? {
        confirm == .leave && isOwner ? ownerLeaveNote : nil
    }

    static func limitLine(max: Int?) -> String {
        max.map { "그룹은 \($0)개까지 들 수 있어요" } ?? "그룹을 더 들 수 없어요"
    }

    static func confirmTitle(_ confirm: GroupConfirm, name: String?) -> String {
        let who = name ?? "이 사람"
        switch confirm {
        case .leave: return "이 그룹에서 나갈까요? 내 근무 기록은 그대로 남아요"
        case .disband: return "그룹을 해산할까요? 그룹원 모두가 이 그룹에서 빠지고 되돌릴 수 없어요"
        case .rotateCode: return "새 코드로 바꿀까요? 지금 코드와 링크는 더 쓸 수 없어요"
        case .kick: return "\(who) 님을 내보낼까요?"
        case .transfer: return "\(who) 님에게 그룹장을 넘길까요? 나는 부그룹장이 돼요"
        }
    }

    static func confirmButton(_ confirm: GroupConfirm) -> String {
        switch confirm {
        case .leave: return "나가기"
        case .disband: return "해산하기"
        case .rotateCode: return "바꾸기"
        case .kick: return "내보내기"
        case .transfer: return "넘기기"
        }
    }
}

// MARK: - 판정(화면이 묻는 것)

extension WorkTimerStore {
    /// 개인 홈(그룹 없이 헤더 카드 · 근무 단추 + 그룹 찾기/만들기 입구, GR-02 · DV-04)을 그리는가.
    /// 이 값이 참이면 팀 카드 대신 개인 카드가 서고 헤더의 목표 줄이 없어진다(PR-04 — 개인은 목표 고리 없음).
    var showsPersonalHome: Bool { showsGroupScreens && isPersonal }

    /// 현황 패널 위 그룹 고르기 칩 줄(PR-03)을 그리는가 — 그룹 화면 문 · group 모드 · 고른 그룹이 있을 때.
    var showsGroupSwitcher: Bool { showsGroupScreens && isGroupMode && currentTeamID != nil && !myGroups.isEmpty }

    /// 만들기를 못 하는 까닭(없으면 nil). 판정은 서버가 다시 한다(not_allowed · limit_*).
    var createGroupBlockedReason: String? {
        guard isGroupMode else { return Self.groupUnavailableMessage }
        if hasReachedGroupLimit { return GroupScreenCopy.limitLine(max: groupsMax) }
        if appBootstrap?.me?.canCreateTeam == false {
            // GR-04: 켜는 날 뒤 이메일로 가입한 계정은 들어가기만 한다.
            return "이 계정은 그룹을 만들 수 없어요. 받은 코드로 들어가 주세요"
        }
        return nil
    }

    /// 더 들어갈 수 없는 까닭(상한 — 서버 `limits.teams_max` 만). 없으면 nil.
    var joinGroupBlockedReason: String? {
        hasReachedGroupLimit ? GroupScreenCopy.limitLine(max: groupsMax) : nil
    }

    /// 그룹마다 받은 가입 요청 수 배지(그룹장 · 부그룹장에게만). 서버 `pending_requests`.
    func pendingRequestBadge(for group: GroupSummary) -> Int {
        guard group.role?.canManageRequests == true else { return 0 }
        return max(0, group.pendingRequests ?? 0)
    }

    /// 대화방 알림 칸은 대화방 문이 열렸을 때만(그 전엔 없는 방의 스위치다).
    var shownGroupPrefFields: [GroupPrefField] {
        groupGates.teamChat ? GroupPrefField.allCases : GroupPrefField.allCases.filter { $0 != .chat }
    }

    // MARK: 막은 게임(GGL §3 — 아이폰 1.0.25 `GroupsStore.showsGameBlocks` · 안드로이드 판 14 `GroupSettingsStore` 와 같은 판정)

    /// '막은 게임' 칸이 서는가 — 스위치가 켜졌고 이 그룹 줄에 칸이 왔다(꺼짐이면 칸도 호출도 없다).
    var showsSelectedGroupGameBlocks: Bool {
        groupGates.teamGameBlocks && selectedGroup?.gameBlocks != nil
    }

    /// 고를 수 있는가 — 그룹장 · 부그룹장 ∧ 운영자가 관리하는 그룹이 아님(주간 목표와 같은 자리). 아니면 읽기만.
    /// (맥은 내 계정 정지를 앞서 모른다 — 정지면 서버가 `suspended` 로 거절하고 그 글이 칸 아래에 선다.)
    var canEditSelectedGroupGameBlocks: Bool {
        showsSelectedGroupGameBlocks && canManageSelectedGroupRequests && selectedGroup?.adminManaged != true
    }

    /// 저장된 값(§2 차례로 고친 키).
    var selectedGroupSavedGameBlocks: [String] {
        GameBlockKey.normalized(selectedGroup?.gameBlocks?.keys)
    }

    /// 화면이 그리는 값 — 고르는 중이면 그 값, 아니면 저장된 값.
    var selectedGroupGameBlocksShown: [String] {
        if let draft = groupState.gameBlocksDraft, groupState.gameBlocksDraftTeamID == currentTeamID { return draft }
        return selectedGroupSavedGameBlocks
    }

    private func setSelectedGroupGameBlocksDraft(_ keys: [String]) {
        groupState.gameBlocksDraftTeamID = currentTeamID
        groupState.gameBlocksDraft = keys
        groupState.gameBlocksNotice = nil
    }

    /// '모두 막기' 줄을 눌렀다 — 켜면 `["all"]`, 끄면 다 풀기(`[]`).
    func toggleSelectedGroupGameBlocksAll() {
        guard canEditSelectedGroupGameBlocks, !groupState.actionInFlight else { return }
        let allOn = selectedGroupGameBlocksShown.contains(GameBlockKey.all)
        setSelectedGroupGameBlocksDraft(allOn ? [] : [GameBlockKey.all])
    }

    /// 낱개 줄을 눌렀다. '모두 막기'가 켜져 있으면 낱개는 모두 켠 채 흐리다(먼저 '모두 막기'를 끈다 — §2).
    func toggleSelectedGroupGameBlock(_ key: String) {
        guard canEditSelectedGroupGameBlocks, !groupState.actionInFlight else { return }
        let current = selectedGroupGameBlocksShown
        guard !current.contains(GameBlockKey.all) else { return }
        setSelectedGroupGameBlocksDraft(GameBlockKey.normalized(current.contains(key) ? current.filter { $0 != key } : current + [key]))
    }

    /// [막은 게임 저장]을 누를 수 있는가 — 고칠 수 있고 · 저장된 값과 다르고 · 다른 쓰기가 떠 있지 않다.
    var canSaveSelectedGroupGameBlocks: Bool {
        canEditSelectedGroupGameBlocks && !groupState.actionInFlight
            && GameBlockKey.normalized(selectedGroupGameBlocksShown) != selectedGroupSavedGameBlocks
    }

    /// [막은 게임 저장]. **같은 값이면 부르지 않는다.** 됨 = '막은 게임을 저장했어요' · `invalid` = '저장하지 못했어요' ·
    /// 권한 · 망 실패 = 그룹 설정 다른 칸과 같은 글(칸 아래 한 줄).
    @discardableResult
    func saveSelectedGroupGameBlocks() async -> GroupActionResult? {
        guard canSaveSelectedGroupGameBlocks, let teamID = currentTeamID else { return nil }
        let keys = GameBlockKey.normalized(selectedGroupGameBlocksShown)
        let result = await setGroupGameBlocks(teamID: teamID, keys: keys)
        if result == .done {
            groupState.gameBlocksDraft = nil
            groupState.gameBlocksNotice = GameBlockText.saved
        } else if let message = result.message, !message.isEmpty {
            groupState.gameBlocksNotice = message
        }
        return result
    }

    /// 고른 그룹의 관리 칸(이름 · 공개 · 승인제 · 초대 허용)을 그리는가 — 그룹장이고, 운영자가 관리하는 그룹이 아닐 때.
    var showsSelectedGroupAdminSection: Bool {
        canEditSelectedGroupSettings && selectedGroup?.adminManaged != true
    }

    /// 그룹원 관리 줄들(그룹장 · 부그룹장 · 그룹원 순, 같은 역할은 이름 순). 그룹장 · 부그룹장만 본다.
    var groupManagementRoster: [GroupBoardMember] {
        guard canManageSelectedGroupRequests else { return [] }
        func rank(_ role: GroupRole?) -> Int {
            switch role {
            case .owner?: return 0
            case .deputy?: return 1
            default: return 2
            }
        }
        return groupBoardMembers.sorted { lhs, rhs in
            let l = rank(lhs.role), r = rank(rhs.role)
            if l != r { return l < r }
            return (lhs.displayName ?? "").localizedStandardCompare(rhs.displayName ?? "") == .orderedAscending
        }
    }

    /// 그 사람 줄에 펼칠 관리 단추(계약 §3-2 역할표). 나 · 그룹장에게는 없다.
    /// 그룹장: 부그룹장 지정/해제 · 넘기기 · 내보내기. 부그룹장: 일반 그룹원 내보내기만. 그룹원: 없음.
    func groupMemberActions(for member: GroupBoardMember) -> [GroupMemberAction] {
        guard showsGroupScreens, member.userId != session?.userID, member.role != .owner else { return [] }
        switch selectedGroupRole {
        case .owner?:
            let roleAction: GroupMemberAction = member.role == .deputy ? .makeMember : .makeDeputy
            return [roleAction, .transfer, .kick]
        case .deputy?:
            return member.role == .deputy ? [] : [.kick]
        default:
            return []
        }
    }

    // MARK: 현황 줄 덧씌우기(§13-6 K)

    /// 현황 한 줄의 보이기 · 오래된 신호. 그룹 화면 문이 열려 있고 그 사람의 보드 원본이 있을 때만(legacy = nil → 지금 판정 그대로).
    /// 오래된 신호 = 서버가 받은 순간 준 `work.stale` **또는** 받기가 끊긴 보드의 남의 근무 중 줄(`groupBoardOverdue`).
    /// 홈 줄 · 근무 중 수 · 사람 프로필 카드가 모두 이 한 판정을 쓴다 — 같은 사람이 홈과 카드에서 다른 말을 하지 않게
    /// (12-05 결재 #d_BkiIxCt8zPeQ '홈 줄도 함께', 덧붙임 M-1). 내 줄은 내 시계라 빼고 그대로 센다.
    func groupRowOverlay(for userID: String, now: Date) -> (hidden: Bool, stale: Bool)? {
        guard showsGroupScreens, let member = groupBoardMember(userID) else { return nil }
        // 숨김 판정은 `groupRowHidden` 한 곳이다(홈 줄 · 카드 몸통이 갈리지 않게 — 12-06 2차 검토 '작은 것').
        let hidden = groupRowHidden(for: userID)
        let work = member.work
        let overdue = userID != session?.userID && groupBoardOverdue(now: now)
        return (hidden, !hidden && work?.isWorking == true && (work?.stale == true || overdue))
    }

    /// 그 사람이 고른 그룹 보드에서 근무를 숨겼는가 — `groupRowOverlay(for:now:).hidden` 과 같은 값이되 **시계를 읽지 않는다**.
    /// 사람 프로필 카드 몸통이 이것을 쓴다(시각을 넘기면 관찰되는 `displayNow` 를 읽게 돼 카드 전체가 매초 다시 그려진다 — 인계 6-7,
    /// 12-06 검토 S-1).
    func groupRowHidden(for userID: String) -> Bool {
        guard showsGroupScreens, let member = groupBoardMember(userID) else { return false }
        return member.work?.isVisible != true
    }

    /// 고른 그룹 보드의 받기가 끊겼는가 — 남의 근무 중 줄을 '연결 끊김'으로 멈출 때. 받은 지 90초(`TeamMemberStatus.stalePresenceSeconds`)가
    /// 넘었고, 그 뒤 받기 시도가 새 보드 없이 끝났거나(`groupBoardMissedAt` — 망 끊김 · 실패 · 과부하 쉬기) 받은 지 근무 밖 박자 상한
    /// (`groupBoardQuietCeilingSeconds`)마저 넘었을 때(잠에서 깬 뒤 첫 받기 전)만 참이다.
    /// 근무 밖에 팝업이 닫혀 있으면 받기는 약 300초마다라, 받기가 잘 되는 동안에도 보드가 90초를 넘긴다 — '받은 지 90초' 하나로 보면
    /// 팝업을 열 때마다 근무 중인 동료가 잠깐 '연결 끊김'으로 깜박였다(12-06 검토 H-1). 아이폰 · 안드로이드의 '받기가 실패했을 때'와 같은 뜻이다.
    func groupBoardOverdue(now: Date) -> Bool {
        guard let at = groupBoardReceivedAt else { return false }
        let age = now.timeIntervalSince(at)
        guard age > TeamMemberStatus.stalePresenceSeconds else { return false }
        return groupBoardMissedAt != nil || age > Self.groupBoardQuietCeilingSeconds
    }

    /// 근무 밖 박자 상한(초) — 30초 루프의 느린 주기(슬라이스 10개, 슬라이스마다 잠 여유 1/6)에 받기 왕복 여유 두 슬라이스를 더한 410초.
    /// 이보다 오래 받기 시도조차 없었으면 루프가 멈춰 있었다(맥이 잠들었다) — 첫 받기가 닿기 전까지 '연결 끊김'으로 본다.
    static let groupBoardQuietCeilingSeconds: TimeInterval =
        WorkTimerStore.heartbeatIntervalSeconds * 10 * 7 / 6 + WorkTimerStore.heartbeatIntervalSeconds * 2

    /// 고른 그룹 보드 받기 시도 하나의 시작 — 그룹 · 세션 세대 · 받은 차례를 쥔다(개인이면 nil).
    struct GroupBoardAttempt {
        let teamID: String
        let generation: Int
        let serial: Int
    }

    func beginGroupBoardAttempt() -> GroupBoardAttempt? {
        guard let teamID = currentTeamID else { return nil }
        return GroupBoardAttempt(teamID: teamID, generation: sessionGeneration, serial: groupBoardReceiptSerial)
    }

    /// 받기 시도 하나의 끝 — 같은 사람 · 같은 그룹인데 그 사이 보드를 받지 못했으면(실패 · 과부하 쉬기 · 백오프 · 426) '받기 끊김'을 적는다.
    /// 30초 박자(`workTickIfPossible`) · 팝업 즉시 새로고침(`refreshTeamStatusOnDemand`) · 지금 길(`refreshTeamStatus`)이 `defer` 로 부른다.
    /// **취소는 끊김이 아니다**(팝업을 열자마자 닫으면 `.task` 가 취소된다 — 그걸 적으면 다시 열 때 동료가 '연결 끊김'으로 깜박인다, 12-06 2차 검토 권장-1).
    /// `defer` 는 같은 작업 안에서 돌아 `Task.isCancelled` 가 그 시도의 취소를 안다.
    func endGroupBoardAttempt(_ attempt: GroupBoardAttempt?) {
        guard !Task.isCancelled,
              let attempt, attempt.generation == sessionGeneration, attempt.teamID == currentTeamID,
              attempt.serial == groupBoardReceiptSerial, groupBoardReceivedAt != nil else { return }
        groupBoardMissedAt = clock()
    }

    /// 현황 줄의 표시 상태. 보이기를 끈 사람은 근무 안 함, 신호가 오래된 사람은 '연결 끊김'(시각은 안 준다 — SF-03, 숫자는 보드 시각에 멈춤).
    func displayPresence(of member: TeamMemberStatus, now: Date) -> MemberPresence {
        if member.suspended { return .offWork }  // 정지된 남(내 줄은 늘 거짓) — 근무 중 수에서도 빠진다
        guard let overlay = groupRowOverlay(for: member.id, now: now) else { return member.presence(now: now) }
        if overlay.hidden { return .offWork }
        if overlay.stale, member.status == .working {
            return .staleWorking(frozenDurationSeconds: groupStaleFrozenSeconds(member, now: now))
        }
        return member.presence(now: now)
    }

    /// 오래된 신호 줄의 주간 누적(보드 시각에 멈춤). 아니면 지금 공식 그대로.
    func displayWeeklySeconds(of member: TeamMemberStatus, now: Date) -> Int {
        guard let overlay = groupRowOverlay(for: member.id, now: now), overlay.stale, member.status == .working,
              let since = member.currentSessionStartedAt
        else { return member.liveWeeklyDurationSeconds(now: now) }
        let frozenAt = min(now, groupState.board?.now?.date ?? now)
        let weekOpen = max(0, Int(frozenAt.timeIntervalSince(max(since, TeamWeeklyGoal.koreanWeekStart(for: frozenAt)))))
        return member.weeklyDurationSeconds + weekOpen
    }

    /// 오늘(KST) 근무 초 — 사람 프로필 카드의 '오늘' 타일(2026-12-05, 인계 2-4). 코어 `liveTodayDurationSeconds` 를 쓰지 않는다:
    /// 자정을 넘긴 세션을 시작부터 통째로 더하고, 보드 줄은 `updatedAt` 이 비어 '연결 끊김'에서도 멈추지 않는다.
    /// 닫힌 몫은 보드를 받은 시각이 오늘일 때만 쓰고, 열린 몫은 오늘 0시부터 센다. 오래된 신호면 보드 시각에 멈춘다.
    /// 폰 `NowTimeMath.todaySeconds` 와 같은 식이다(`PersonProfileRules.todaySeconds`).
    func displayTodaySeconds(of member: TeamMemberStatus, now: Date) -> Int {
        let working = member.status == .working
        let openSince = working ? member.currentSessionStartedAt : nil
        let boardNow = groupState.board?.now?.date
        if let overlay = groupRowOverlay(for: member.id, now: now) {
            let frozen = overlay.stale && working ? min(now, boardNow ?? now) : nil
            return PersonProfileRules.todaySeconds(closedToday: member.todayDurationSeconds, fetchedAt: boardNow ?? lastTeamStatusAt,
                                                   openSince: openSince, openEnd: frozen, now: now)
        }
        // 그룹 화면 문이 닫힌 옛 길(legacy): 끊긴 신호의 끝은 마지막 신호 시각이다(지금 `presence(now:)` 판정 그대로).
        var frozen: Date?
        if case .staleWorking = member.presence(now: now) { frozen = member.updatedAt }
        return PersonProfileRules.todaySeconds(closedToday: member.todayDurationSeconds, fetchedAt: lastTeamStatusAt,
                                               openSince: openSince, openEnd: frozen, now: now)
    }

    private func groupStaleFrozenSeconds(_ member: TeamMemberStatus, now: Date) -> Int {
        guard let since = member.currentSessionStartedAt else { return 0 }
        let frozenAt = min(now, groupState.board?.now?.date ?? now)
        return max(0, Int(frozenAt.timeIntervalSince(since)))
    }
}

// MARK: - 오가기(화면 열고 닫기)

extension WorkTimerStore {
    /// 그룹 화면을 연다. 그룹 화면 문이 닫혀 있으면 아무것도 안 한다(켜는 날까지 숨김). 다른 하위 패널 전부와 배타 —
    /// 순서는 미션 화면과 같다(`closeMessagePanel()` 이 맨 앞, 울트라는 되살림 없이).
    func openGroupPanel(_ page: GroupPanelPage) {
        guard showsGroupScreens, isSignedIn else { return }
        if case .settings = page, currentTeamID == nil { return }
        if case .chat = page, !showsGroupChat { return }
        // 콕 찌르기 목록에서 연 방이라는 표시는 그 길(`openGroupChatFromPoke`)이 이 뒤에 다시 세운다 — 다른 문으로 열면 [뒤로]는 홈이다.
        groupChat.returnsToPoke = false
        closeMessagePanel()
        closeFeedbackPanel()
        closeCharacterPanel()
        closeShopPanel()
        isLeaderboardVisible = false
        closeTokenBoard()
        closePokePanel()
        closeUltraPanelForAnotherScreen()
        closeMissionPanel()
        isInsightsPanelVisible = false
        let wasOpen = isGroupPanelVisible
        groupState.resetScreen(keepDrafts: wasOpen)
        if page != .chat { groupChat.closeRoom() }
        groupState.panelPage = page
        isGroupPanelVisible = true
        loadForGroupPage(page)
    }

    /// 그룹 화면을 닫는 **유일한** 경로(멱등). [뒤로] · 다른 패널을 여는 자리 · 로그아웃이 전부 여기를 지난다.
    func closeGroupPanel() {
        guard isGroupPanelVisible else { return }
        isGroupPanelVisible = false
        groupChat.returnsToPoke = false
        // 만들었어요 카드를 [확인] 없이 [뒤로]로 닫았어도 다음에 열 때 그 카드가 다시 서지 않게(코드는 설정 화면에 있다).
        if createdTeamCode != nil { dismissCreatedTeamCode() }
        groupState.resetScreen(keepDrafts: false)
        groupChat.closeRoom()
        // 패널을 닫았다 다시 열 때 옛 자르기 덮개가 서지 않게(그룹 사진 0.4.4).
        groupPhoto.discardDraft()
        // 만들기 칸에서 고른 사진도 버린다(0.4.5 — 만들지 않고 닫으면 버린다, 공통 §1).
        groupPhoto.discardCreatePhoto()
        // 서버가 문을 닫아 칸 대신 남긴 실패 줄은 한 번만 보인다.
        if groupPhoto.serverClosed { groupPhoto.notice = nil }
        groupState.panelPage = .hub(.find)
    }

    /// 허브 안 갈래 바꾸기(찾기 · 코드 · 만들기). 앞 갈래의 결과 줄은 지운다.
    func switchGroupHubMode(_ mode: GroupHubMode) {
        guard groupState.panelPage != .hub(mode) else { return }
        groupState.panelPage = .hub(mode)
        groupState.screenResult = nil
        groupState.message = ""
        loadForGroupPage(.hub(mode))
    }

    private func loadForGroupPage(_ page: GroupPanelPage) {
        switch page {
        case .hub(.find):
            // 열 때마다 다시 읽는다(인원 · 승인제가 바뀌었을 수 있다 — 한 쪽 30줄). 이미 읽는 중이면 그것을 기다린다.
            guard !groupState.publicLoading else { return }
            let query = groupState.findDraft
            Task { @MainActor in await loadPublicGroups(query: query) }
        case .hub:
            return
        case .settings:
            groupState.renameDraft = selectedGroup?.name ?? teamName
            groupState.gameBlocksDraft = nil      // 〔GGL〕 고르던 값은 열 때마다 버린다
            groupState.gameBlocksNotice = nil
            guard canManageSelectedGroupRequests, let teamID = currentTeamID else { return }
            Task { @MainActor in await loadJoinRequests(teamID: teamID) }
        case .chat:
            // 방은 언제나 고른 그룹의 것이다 — 앞 방이 남아 있으면 비우고 새로 읽는다(늦은 응답은 세대로 버린다).
            if groupChat.teamID != currentTeamID { groupChat.closeRoom() }
            groupChat.teamID = currentTeamID
            Task { @MainActor in await loadGroupChat() }
        }
    }
}

// MARK: - 흐름(화면 단추 → 스토어 쓰기 → 결과 한 줄)

extension WorkTimerStore {
    private func recordScreenResult(_ result: GroupActionResult) {
        // 빈 문구(취소 · 두 번 눌림)는 아무것도 그리지 않는다. 성공은 줄을 지운다(카드가 결과를 말한다).
        if case .failed(let message) = result, message.isEmpty { return }
        groupState.screenResult = result == .done ? nil : result
    }

    /// [그룹 만들기] — 이름 · 주간 목표 · 공개 · 승인제(GR-07 · GR-08 · GR-05). 성공하면 만든 그룹을 고르고 코드 카드가 선다.
    /// 0.4.5 — 사진 문(team_photo)이 열려 있으면 **사진이 있어야** 만든다(결재 #d_m5z8s2VhxRtW · 공통 §1 · §2):
    /// 사진 없이 누르면 요청 없이 사진 줄을 흔들고, 있으면 만든 **뒤** 새 그룹 id 로 begin → 올리기 → set. 올리기 실패는 만들기를
    /// 되돌리지 않는다(그룹은 남고 그룹 화면 띠가 [다시 올리기]를 건넨다).
    @discardableResult
    func submitGroupCreate() async -> GroupActionResult {
        let state = groupState
        guard !groupPhoto.creating else { return .failed(message: "") }
        if groupCreateMissingPhoto {
            nudgeGroupCreatePhoto()
            return .failed(message: "")
        }
        let photo = groupCreateNeedsPhoto ? groupPhoto.createPhoto : nil
        let generation = sessionGeneration
        if photo != nil { groupPhoto.creating = true }
        defer { if generation == sessionGeneration { groupPhoto.creating = false } }
        state.lastCreatedTeamID = nil
        let result = await createGroup(
            name: state.createName, weeklyGoalHours: state.createGoalHours,
            visibility: state.createPublic ? .public : .private,
            joinPolicy: state.createNeedsApproval ? .approval : .open
        )
        guard generation == sessionGeneration else { return result }
        if result == .done, let photo, let teamID = state.lastCreatedTeamID {
            await uploadCreatedGroupPhoto(photo.jpeg, teamID: teamID)
            guard generation == sessionGeneration else { return result }
        }
        recordScreenResult(result)
        if result == .done {
            state.createName = ""
            state.createGoalHours = TeamWeeklyGoal.defaultGoalHours
            state.createPublic = true
            state.createNeedsApproval = false
            groupPhoto.discardCreatePhoto()
        }
        return result
    }

    /// 코드 칸이 바뀌었다(화면이 0.5초 뒤 부른다) — 링크도 코드로 바꿔 미리본다.
    func previewInviteDraft() async {
        await previewInvite(code: GroupInviteInput.code(from: groupState.codeDraft))
    }

    /// [들어가기]/[가입 요청 보내기](코드 · 링크). 들어가면 '들어왔어요' 카드, 승인제면 기다리는 줄.
    @discardableResult
    func submitGroupJoinByCode() async -> GroupActionResult {
        let code = GroupInviteInput.code(from: groupState.codeDraft)
        let result = await joinGroup(code: code)
        recordScreenResult(result)
        switch result {
        case .done:
            groupState.joinedGroupID = currentTeamID
            groupState.codeDraft = ""
            groupState.invitePreview = nil
            groupState.invitePreviewMessage = ""
        case .requested:
            groupState.codeDraft = ""
            groupState.invitePreview = nil
            groupState.invitePreviewMessage = ""
        default:
            break
        }
        return result
    }

    /// 공개 목록에서 [들어가기]/[요청].
    @discardableResult
    func submitGroupJoinPublic(_ teamID: String) async -> GroupActionResult {
        let result = await joinPublicGroup(teamID)
        recordScreenResult(result)
        if result == .done { groupState.joinedGroupID = currentTeamID }
        return result
    }

    /// [찾기] 칸 — 입력이 멈추면 화면이 부른다.
    func submitGroupFind() async {
        let result = await loadPublicGroups(query: groupState.findDraft)
        if case .done = result { groupState.screenResult = nil } else { recordScreenResult(result) }
    }

    /// 내 그룹 줄을 눌렀다 — 그 그룹을 고르고 홈(그 그룹 현황)으로.
    func chooseGroupFromHub(_ teamID: String) async {
        await selectGroup(teamID)
        closeGroupPanel()
    }

    /// 기다리는 내 요청 거두기(개인 홈 · 허브 공용).
    @discardableResult
    func submitCancelJoinRequest(teamID: String) async -> GroupActionResult {
        let result = await cancelJoinRequest(teamID: teamID)
        recordScreenResult(result)
        return result
    }

    /// '들어왔어요' 카드의 [끄기] — 방금 들어간 그룹에 내 근무 보이기를 끈다(PR-02 — 공개 그룹에 낯선 사람이 있다).
    @discardableResult
    func hideMyWorkInJoinedGroup() async -> GroupActionResult {
        guard let teamID = groupState.joinedGroupID else { return .failed(message: "") }
        let result = await setMyGroupPrefs(teamID: teamID, patch: GroupPrefs(showWork: false))
        recordScreenResult(result)
        return result
    }

    /// '들어왔어요' · '만들어졌어요' 카드의 [확인] — 홈으로.
    func finishGroupResultCard() {
        closeGroupPanel()
    }

    /// 내 설정 스위치 하나(고른 그룹).
    @discardableResult
    func setSelectedGroupPref(_ field: GroupPrefField, on: Bool) async -> GroupActionResult {
        guard let teamID = currentTeamID else { return .failed(message: "") }
        let result = await setMyGroupPrefs(teamID: teamID, patch: field.patch(on: on))
        recordScreenResult(result)
        return result
    }

    /// 관리 스위치(그룹장): 공개 · 승인제 · 그룹원도 초대 코드 보기.
    @discardableResult
    func setSelectedGroupPublic(_ on: Bool) async -> GroupActionResult {
        guard let teamID = currentTeamID else { return .failed(message: "") }
        let result = await setGroupVisibility(teamID: teamID, on ? .public : .private)
        recordScreenResult(result)
        return result
    }

    @discardableResult
    func setSelectedGroupApproval(_ on: Bool) async -> GroupActionResult {
        guard let teamID = currentTeamID else { return .failed(message: "") }
        let result = await setGroupJoinPolicy(teamID: teamID, on ? .approval : .open)
        recordScreenResult(result)
        return result
    }

    @discardableResult
    func setSelectedGroupInviteByMembers(_ on: Bool) async -> GroupActionResult {
        guard let teamID = currentTeamID else { return .failed(message: "") }
        let result = await setGroupInviteByMembers(teamID: teamID, on)
        recordScreenResult(result)
        return result
    }

    /// [이름 바꾸기](그룹장 — GR-09 길이 제한은 서버, 빈 이름은 여기서 막는다).
    @discardableResult
    func submitRenameSelectedGroup() async -> GroupActionResult {
        guard let teamID = currentTeamID else { return .failed(message: "") }
        let result = await renameGroup(teamID: teamID, name: groupState.renameDraft)
        recordScreenResult(result)
        if result == .done { groupState.renameDraft = selectedGroup?.name ?? groupState.renameDraft }
        return result
    }

    /// 받은 요청 승인 · 거절(그룹장 · 부그룹장).
    @discardableResult
    func submitDecideJoinRequest(requestID: String, approve: Bool) async -> GroupActionResult {
        guard let teamID = currentTeamID else { return .failed(message: "") }
        let result = await decideJoinRequest(teamID: teamID, requestID: requestID, approve: approve)
        recordScreenResult(result)
        return result
    }

    /// 그룹 설정의 접은 칸 펼치기 · 접기(셋째 판 4-4-3 ③). 묻던 줄(나가기 · 내보내기 …)은 접는다 — 그룹원 줄 펼치기와 같은 규칙.
    func toggleGroupSettingsFold(_ fold: GroupSettingsFold) {
        groupState.pendingConfirm = nil
        if groupState.openSettingsFolds.contains(fold) {
            groupState.openSettingsFolds.remove(fold)
            if fold == .roster { groupState.expandedMemberID = nil }
        } else {
            groupState.openSettingsFolds.insert(fold)
        }
    }

    /// 그룹원 줄 펼치기 · 접기(한 번에 한 줄).
    func toggleGroupMemberRow(_ userID: String) {
        groupState.pendingConfirm = nil
        groupState.expandedMemberID = groupState.expandedMemberID == userID ? nil : userID
    }

    /// 관리 단추. 역할 바꾸기는 바로, 넘기기 · 내보내기는 한 번 더 묻는다(`pendingConfirm`).
    @discardableResult
    func performGroupMemberAction(_ action: GroupMemberAction, userID: String) async -> GroupActionResult {
        guard let teamID = currentTeamID else { return .failed(message: "") }
        switch action {
        case .kick:
            groupState.pendingConfirm = .kick(userID: userID)
            return .failed(message: "")
        case .transfer:
            groupState.pendingConfirm = .transfer(userID: userID)
            return .failed(message: "")
        case .makeDeputy, .makeMember:
            let result = await setGroupMemberRole(teamID: teamID, userID: userID, role: action == .makeDeputy ? .deputy : .member)
            recordScreenResult(result)
            if result == .done { groupState.expandedMemberID = nil }
            return result
        }
    }

    /// 한 번 더 묻는 줄에서 [확인]. 나가기 · 해산이 끝나면 홈(다음 그룹 또는 개인)으로 돌아간다.
    @discardableResult
    func confirmPendingGroupAction() async -> GroupActionResult {
        guard let confirm = groupState.pendingConfirm, let teamID = currentTeamID else { return .failed(message: "") }
        let result: GroupActionResult
        switch confirm {
        case .leave:
            result = await leaveGroup(teamID)
        case .disband:
            result = await disbandGroup(teamID)
        case .rotateCode:
            result = await rotateInviteCode(teamID: teamID)
        case .kick(let userID):
            result = await kickGroupMember(teamID: teamID, userID: userID)
        case .transfer(let userID):
            result = await transferGroupOwnership(teamID: teamID, userID: userID)
        }
        groupState.pendingConfirm = nil
        recordScreenResult(result)
        if result == .done {
            groupState.expandedMemberID = nil
            if confirm == .leave || confirm == .disband { closeGroupPanel() }
        }
        return result
    }

    func cancelPendingGroupAction() {
        groupState.pendingConfirm = nil
    }
}
