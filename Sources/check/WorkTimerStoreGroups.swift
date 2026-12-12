import CheckCore
import Foundation
import Observation

// 그룹 개편 M3 — 맥 스토어의 그룹 상태 · 화면 담당이 쓰는 API(정리표: .claude/restructure-1125/mac/ui-store-api.md).
// 근거: 서버 계약 판 1(§3-2 · §3-3 · §13-6 A·B·K·L · §13-7) · 결정 GR-01 · GR-02 · GR-05 · GR-07 · GR-10 · GR-11 · PR-03 · PR-04.
//
// 두 모드(계약 §0-2):
//  · legacy(켜는 날 전) — 지금과 **같은 요청 · 같은 상태**. 팀 칸(currentTeamID · teamName · teamRole · teamGoalSeconds ·
//    myTeamInviteCode)은 지금처럼 `confirmMembership`(첫 팀 하나)이 채우고, `myGroups` 는 그 칸으로 한 줄을 지어 보인다.
//    그룹 전용 쓰기(나가기 · 관리 · 요청 · 공개 목록)는 `.unavailable` 로 접는다(서버도 not_enabled, §13-6 A).
//  · group(켜는 날부터 · 숨김 쪽 Phase B) — `team_mine` 이 목록을 주고 **고른 그룹**(처음 든 그룹 먼저, 고른 것은 계정마다 영속)이
//    팀 칸을 채운다. 팀 칸은 고른 그룹의 거울이라 지금 화면(팀 카드 · 헤더 목표 · 리그 내 팀 줄)이 모드를 몰라도 돈다.
//    그룹이 없으면 개인(`isPersonal`) — 앱을 막지 않는다(GR-02, `isTeamless` 는 legacy 에서만 참).
// 모드의 정본은 `groupGates`(appBootstrap) 하나다. 부트를 채우는 쪽(막기 갈래)은 이 파일을 몰라도 된다 — 다음 30초 현황 ·
// 팝오버 메타 갱신이 모드 바뀜을 스스로 알아채 목록을 다시 읽는다(`refreshGroupStatus` · `refreshTeamMeta`).

// MARK: - 상태 한 벌

/// 그룹 상태 저장소. 스토어(`WorkTimerStore.groupState`)가 하나를 든다 — 스토어 본문에 칸을 흩지 않으려고 따로 뒀다.
/// 화면은 이 객체보다 `WorkTimerStore` 의 계산 속성(`myGroups` · `selectedGroup` …)을 읽는다.
@MainActor
@Observable
final class GroupStoreState {
    /// group 모드에서 `team_mine` 이 준 목록. **nil = legacy 로 돌고 있다**(팀 칸이 정본). 모드가 group → legacy 로
    /// 되돌아가면(되돌리기) 비우고 첫 팀을 다시 확정한다.
    var list: GroupList?
    /// 고른 그룹 현황 원본(`team_status_board`). 역할 · 보이기 · 오래된 신호(stale)는 여기서만 읽힌다(팀 카드 줄은 `teamMembers`).
    var board: GroupBoard?
    /// 개인(그룹 없음)일 때 내 근무(`my_work_state`) — 헤더의 '이번 주' 숫자가 명단 없이도 돌게.
    var myWorkState: MyWorkState?
    @ObservationIgnored var myWorkStateFetchedAt: Date?

    /// 공개 그룹 찾기(`team_public_list`).
    var publicGroups: [PublicGroupItem] = []
    var publicNext: ServerCursor?
    var publicQuery = ""
    var publicLoading = false
    /// 한 번이라도 받았는가(빈 목록 = '없음'과 '아직 모름'을 가른다).
    var publicLoaded = false

    /// 초대 코드 미리보기(로그인 뒤 · 앱 안).
    var invitePreview: GroupInvitePreview?
    var invitePreviewMessage = ""
    @ObservationIgnored var invitePreviewGeneration = 0

    /// 그룹별 받은 가입 요청(그룹장 · 부그룹장, `team_requests`).
    var joinRequests: [String: [GroupJoinRequest]] = [:]

    /// 내 가입 요청의 결과(한 번 — 맥 셋째 판 §4-3-3 2 · 6, `WorkTimerStoreGroupJoinOutcome`). 계정마다 이 맥에 적어 둔다.
    var joinOutcomes: [GroupJoinOutcome] = []
    /// 위 값을 어느 계정의 기록에서 읽었나(계정이 바뀌면 다시 읽는다).
    @ObservationIgnored var joinOutcomesUserID: String?

    /// 리그 줄 중 내 그룹(서버 `is_mine`) — 여러 그룹이라 '내 팀 한 줄'로 다시 가르지 않는다.
    var leagueMineIDs: Set<String> = []

    /// 그룹 쓰기가 진행 중인가(두 번 눌림 막기 — 화면은 단추를 잠근다).
    var actionInFlight = false
    /// 마지막 그룹 쓰기의 한 줄 문구(성공이면 빈 글자). 화면이 단추 아래에 그린다.
    var message = ""
    /// 만들기 재시도에 같은 값을 싣는 요청 id(`p_request_id` — 두 번 만들어지지 않게). 확답(성공 · 거절)을 받으면 비운다.
    @ObservationIgnored var pendingCreateRequestID: String?
    /// 방금 `team_create` 가 준 새 그룹 id — 만든 뒤 그룹 사진을 그 그룹에 올린다(0.4.5 사진 필수). 고른 그룹과 따로 든다.
    @ObservationIgnored var lastCreatedTeamID: String?

    // MARK: 화면 상태(M4 — WorkTimerStoreGroupScreens). 그리는 쪽은 CheckGroupScreens.

    /// 그룹 화면의 어느 쪽인가(`isGroupPanelVisible` 이 참일 때만 뜻이 있다).
    var panelPage: GroupPanelPage = .hub(.find)
    /// 만들기 칸들(GR-08 기본 공개 · GR-05 기본 바로 들어옴).
    var createName = ""
    var createGoalHours = TeamWeeklyGoal.defaultGoalHours
    var createPublic = true
    var createNeedsApproval = false
    /// 코드 · 링크 칸(붙여 넣은 링크는 `GroupInviteInput.code(from:)` 가 코드로 바꾼다).
    var codeDraft = ""
    /// 공개 그룹 찾기 칸(입력 중인 글자 — 요청에 실린 글자는 `publicQuery`).
    var findDraft = ""
    /// 이름 바꾸기 칸(설정 화면을 열 때 지금 이름으로 채운다).
    var renameDraft = ""
    /// 〔GGL §3-1〕 '막은 게임' 고르는 중인 값(저장 전까지 화면에만 — nil = 저장된 값 그대로). 그룹을 바꾸거나 설정을 다시 열면 버린다.
    var gameBlocksDraft: [String]?
    /// 고르는 값이 어느 그룹의 것인가(그룹을 바꾸면 앞 그룹의 고르던 값을 그리지 않는다).
    var gameBlocksDraftTeamID: String?
    /// 〔GGL〕 '막은 게임' 칸 아래 한 줄(저장됨 · 저장 못 함). 칸을 다시 열면 지운다.
    var gameBlocksNotice: String?
    /// 화면 쓰기의 마지막 결과(성공이면 nil 로 접는다) — 화면 아래 한 줄.
    var screenResult: GroupActionResult?
    /// 방금 들어간 그룹(들어왔어요 · '이 그룹에 내 근무가 보여요 [끄기]' 한 줄, PR-02).
    var joinedGroupID: String?
    /// 한 번 더 눌러야 하는 일(나가기 · 해산 · 내보내기 · 넘기기 · 코드 바꾸기).
    var pendingConfirm: GroupConfirm?
    /// 그룹원 관리 줄 중 펼친 사람(역할 · 넘기기 · 내보내기 단추).
    var expandedMemberID: String?
    /// 그룹 설정에서 펼친 칸(셋째 판 4-4-3 ③ — 처음엔 모두 접힘. 그룹 화면을 열고 닫으면 다시 접힘).
    var openSettingsFolds: Set<GroupSettingsFold> = []

    init() {}

    /// 화면 칸만 처음으로(목록 · 현황은 그대로) — 그룹 화면을 열고 닫을 때.
    func resetScreen(keepDrafts: Bool) {
        if !keepDrafts {
            createName = ""
            createGoalHours = TeamWeeklyGoal.defaultGoalHours
            createPublic = true
            createNeedsApproval = false
            codeDraft = ""
            findDraft = ""
            invitePreview = nil
            invitePreviewMessage = ""
            invitePreviewGeneration += 1
        }
        renameDraft = ""
        gameBlocksDraft = nil
        gameBlocksNotice = nil
        screenResult = nil
        joinedGroupID = nil
        pendingConfirm = nil
        expandedMemberID = nil
        openSettingsFolds = []
        message = ""
    }

    func reset() {
        list = nil
        board = nil
        myWorkState = nil
        myWorkStateFetchedAt = nil
        publicGroups = []
        publicNext = nil
        publicQuery = ""
        publicLoading = false
        publicLoaded = false
        invitePreview = nil
        invitePreviewMessage = ""
        invitePreviewGeneration += 1
        joinRequests = [:]
        joinOutcomes = []
        joinOutcomesUserID = nil
        leagueMineIDs = []
        actionInFlight = false
        message = ""
        pendingCreateRequestID = nil
        panelPage = .hub(.find)
        resetScreen(keepDrafts: false)
    }
}

/// 초대 코드 미리보기(화면용). group 은 `team_preview`, legacy 는 지금 `lookup_team_by_code` 를 같은 모양으로 접는다.
/// 들어가기는 코드로만 한다(계약 §3-2). 그룹 id 는 **이미 든 그룹을 열 때만** 쓴다(G04b — 로그인한 사람에게만 `id` · `is_member`).
struct GroupInvitePreview: Equatable {
    /// 정규화한 코드(대문자 · 공백 · 하이픈 뺌).
    let code: String
    let status: RPCStatus
    var name: String?
    var memberCount: Int?
    var weeklyGoalHours: Int?
    var joinPolicy: GroupJoinPolicy?
    var visibility: GroupVisibility?
    /// `team.id`(로그인했을 때만). legacy 접기 · anon 은 nil.
    var teamID: String? = nil
    /// `team.is_member`(로그인했을 때만). 참이면 만료 · 가득이어도 ok 로 온다.
    var isMember: Bool? = nil
    /// 그룹 사진 주소(`team.photo_path` — 비공개 그룹 포함, 결재 #d_WJ3xvgGlgEdG). legacy · 꼴 틀림이면 nil(첫 글자 네모).
    var photoURL: URL? = nil
    /// 〔GGL §3-2〕 들기 전 한 줄("오목·체스는 이 그룹 사람끼리 할 수 없어요") — 켜짐이면 서버가 `team.game_blocks` 를 싣는다(로그인 전 포함).
    /// 막은 게임이 없거나 모르는 키뿐이면 nil(줄 없음). 이미 든 그룹이면 그리지 않는다.
    var gameBlocksLine: String? = nil

    /// 이미 든 그룹 — '이미 든 그룹이에요 [열기]'(그 id 로 연다). 이름으로 찾지 않는다(같은 이름의 그룹이 여럿일 수 있다).
    var isAlreadyMember: Bool { status == .ok && isMember == true && teamID?.isEmpty == false }
    /// 들어가기 단추를 열어도 되는가(이미 든 그룹이면 들어가기가 아니라 [열기]).
    var canJoin: Bool { status == .ok && !isAlreadyMember }
    /// 승인을 받아야 들어가는 그룹인가(들어가기 = 요청 보내기).
    var needsApproval: Bool { joinPolicy == .approval }
}

/// 그룹 쓰기 한 번의 결과. 화면은 `.done`/`.requested` 면 닫고, 나머지는 `message` 를 한 줄로 보인다.
enum GroupActionResult: Equatable {
    /// 끝났다(목록 · 현황을 다시 읽었다).
    case done
    /// 승인을 기다린다(승인제 그룹에 들어가기).
    case requested
    /// 서버가 거절했다(상태값 + 쉬운 문구).
    case refused(RPCStatus, message: String)
    /// 이 서버(또는 지금 모드)에는 아직 없는 기능이다 — 화면은 그 입구를 숨기는 게 맞다.
    case unavailable(message: String)
    /// 통신 실패 등(문구가 빈 글자면 취소 — 아무것도 그리지 않는다).
    case failed(message: String)

    var message: String? {
        switch self {
        case .done: return nil
        case .requested: return WorkTimerStore.groupRequestedMessage
        case .refused(_, let message), .unavailable(let message), .failed(let message): return message
        }
    }

    var succeeded: Bool { self == .done || self == .requested }
}

/// 문구를 고를 때의 '무슨 일을 하다가'(같은 상태값도 일마다 뜻이 다르다 — not_found 가 대표).
enum GroupAction {
    case create, joinCode, joinPublic, cancelRequest, leave, kick, setRole, transfer, disband, update, rotateCode,
         decideRequest, loadRequests, prefs, weeklyGoal, gameBlocks
}

// MARK: - 읽기(화면이 묻는 것)

extension WorkTimerStore {
    nonisolated static let groupUnavailableMessage = "아직 열리지 않은 기능이에요"
    nonisolated static let groupRequestedMessage = "가입 요청을 보냈어요. 승인을 기다리는 중이에요"
    nonisolated static let groupSelectionKeyPrefix = "group.selectedTeamID."

    /// 켜는 날부터(또는 숨김 쪽 Phase B) 그룹 모드인가. 모드의 정본은 `app_bootstrap.mode` 하나(`groupGates`).
    var isGroupMode: Bool { groupGates.isGroupMode }

    /// 그룹 화면(목록 · 고르기 · 만들기 · 설정 · 요청)을 보여도 되는가 — `features.groups_ui`(켜는 날까지 거짓).
    var showsGroupScreens: Bool { groupGates.groupsUI }

    /// 그룹 없이도 앱(근무 · 미션 · 상점 · 메시지 …)을 쓰는가(GR-02). group 모드 ∧ 서버가 사람 키 근무 쓰기를 받을 때
    /// (◇41 `features.person_work` — group 모드면 켜져 있다). 둘 중 하나라도 아니면 지금처럼 '팀 없으면 합류 패널'.
    /// ★ 이 판정 하나가 스토어 게이트(`isTeamless` → 단축키 · 넛지 자동 시작)와 화면 분기(`CheckMenuView.content` 의
    ///   `store.isTeamless`)를 **함께** 연다 — 짝을 한쪽만 고치지 않게 정의를 여기 한 곳에 둔다.
    var allowsPersonalUse: Bool { groupGates.isGroupMode && groupGates.personWorkKeys }

    /// 개인(그룹 없음)으로 앱을 쓰는 중(group 모드). 화면은 개인 홈 · 그룹 찾기/만들기 입구를 그린다.
    var isPersonal: Bool { isSignedIn && currentTeamID == nil && allowsPersonalUse }

    /// 내 그룹 목록(처음 든 그룹 먼저). group = `team_mine`, legacy = 지금 팀 칸으로 지은 한 줄(없으면 빈 목록 — 요청 0).
    var myGroups: [GroupSummary] {
        if isGroupMode, let list = groupState.list { return list.groups }
        guard let teamID = currentTeamID else { return [] }
        return [GroupSummary(teamId: teamID, name: teamName, role: teamRole.map(GroupRole.init(rawValue:)),
                             weeklyGoalHours: teamGoalSeconds / 3600)]
    }

    var myGroupIDs: Set<String> { Set(myGroups.map(\.teamId)) }

    /// 고른 그룹 id = 팀 칸(`currentTeamID`). 근무 쓰기 · 현황 · 리그 내 줄이 모두 이 값을 쓴다.
    var selectedGroupID: String? { currentTeamID }

    var selectedGroup: GroupSummary? {
        guard let id = currentTeamID else { return nil }
        return myGroups.first { $0.teamId == id }
    }

    /// 고른 그룹에서 내 역할. 모르는 값은 그룹원으로 본다(단추를 숨기는 쪽 — 판정은 서버 forbidden).
    var selectedGroupRole: GroupRole? {
        guard currentTeamID != nil else { return nil }
        return selectedGroup?.role ?? teamRole.map(GroupRole.init(rawValue:))
    }

    /// 주간 목표 연필을 보일까. legacy = 지금처럼 팀원 누구나(옛 서버 규칙), group = 그룹장 · 부그룹장(PR-04).
    var canEditSelectedGroupGoal: Bool {
        guard currentTeamID != nil else { return false }
        guard isGroupMode else { return true }
        return selectedGroupRole?.canEditGoal == true
    }

    /// 가입 요청 보기 · 승인 · 코드 바꾸기 · 그룹원 내보내기(group 모드, 그룹장 · 부그룹장).
    var canManageSelectedGroupRequests: Bool { isGroupMode && selectedGroupRole?.canManageRequests == true }

    /// 이름 · 공개 · 승인제 · 초대 허용 · 부그룹장 지정 · 넘기기 · 해산(group 모드, 그룹장).
    var canEditSelectedGroupSettings: Bool { isGroupMode && selectedGroupRole?.canEditSettings == true }

    /// 고른 그룹 초대 코드(꺼낼 수 있는 사람에게만 — 없으면 nil = 코드 단추 숨김). legacy 는 지금 참여코드.
    var selectedGroupInviteCode: String? { myTeamInviteCode }

    /// 고른 그룹 초대 링크(서버가 지은 주소 그대로 — 앱은 주소를 짓지 않는다, ◇38). legacy 는 없음.
    var selectedGroupInviteLink: String? {
        guard isGroupMode, let link = selectedGroup?.invite?.link, !link.isEmpty else { return nil }
        return link
    }

    /// 내가 낸 대기 중 가입 요청(앱을 다시 켜도 '승인 기다리는 중' · [요청 거두기]).
    var outgoingJoinRequests: [GroupOutgoingRequest] {
        guard isGroupMode else { return [] }
        return groupState.list?.outgoingRequests ?? []
    }

    /// 한 사람이 들 수 있는 그룹 수(서버 값만 — 상한을 가정하지 않는다, Q25). 모르면 nil.
    var groupsMax: Int? { appBootstrap?.limits?.teamsMax }

    var hasReachedGroupLimit: Bool {
        guard let max = groupsMax else { return false }
        return myGroups.count >= max
    }

    /// 그룹 만들기 입구를 보일까(group 모드 · 자격 · 상한). 판정은 서버가 다시 한다(not_allowed · limit_*).
    var canCreateGroup: Bool {
        isSignedIn && isGroupMode && appBootstrap?.me?.canCreateTeam != false && !hasReachedGroupLimit
    }

    /// 그룹마다 내 설정(근무 보이기 · 알림 끄기 · 대화방 알림 끄기 · 축하). legacy · 모름 = nil.
    func groupPrefs(for teamID: String) -> GroupPrefs? {
        guard isGroupMode else { return nil }
        return groupState.list?.groups.first { $0.teamId == teamID }?.prefs
    }

    /// 고른 그룹 현황 원본 줄들(역할 · 보이기 · stale). legacy 는 빈 배열(팀 카드는 `teamMembers` 그대로).
    var groupBoardMembers: [GroupBoardMember] {
        guard isGroupMode, groupState.board?.team?.teamId == currentTeamID else { return [] }
        return groupState.board?.members ?? []
    }

    func groupBoardMember(_ userID: String) -> GroupBoardMember? {
        groupBoardMembers.first { $0.userId == userID }
    }

    /// 고른 그룹에 '출근 인사' 말풍선을 띄워도 되나(그룹마다 알림 끄기 — NT-01). legacy 는 늘 참.
    var selectedGroupAllowsGreetings: Bool {
        guard let id = currentTeamID, let prefs = groupPrefs(for: id) else { return true }
        return prefs.notifyMuted != true
    }

    /// 고른 그룹 목표 달성 축하를 띄워도 되나(그룹마다 축하 끄기 — NT-01). legacy 는 늘 참.
    var selectedGroupAllowsCelebration: Bool {
        guard let id = currentTeamID, let prefs = groupPrefs(for: id) else { return true }
        return prefs.celebrate != false
    }

    /// 대결 화면 등에 그릴 **내 얼굴** — 명단이 아니라 내 값으로(GR-02: 개인은 명단이 없다). 이름 · 사진은 명단의 내 줄이
    /// 있으면 그것, 없으면 로그인 때 받은 별명(사진 없음). 센터는 서버 미러(`myCenter`).
    var myPersonCard: PersonCard? {
        guard let userID = session?.userID else { return nil }
        let mine = teamMembers.first { $0.id == userID }
        let board = groupBoardMember(userID)
        let name = mine?.name ?? board?.displayName ?? displayName
        return PersonCard(
            userId: userID,
            displayName: name.isEmpty ? nil : name,
            avatarUrl: mine?.avatarURL?.absoluteString ?? board?.avatarUrl,
            character: board?.character,
            statusMessage: board?.statusMessage,
            focusMode: board?.focusMode,
            center: myCenter,
            badge: board?.badge
        )
    }

    /// 개인(그룹 없음)일 때 '이번 주 내 근무'(초) — `my_work_state` 기준 + 받은 뒤 흐른 몫. 모르면 nil(호출부가 오늘 누적으로).
    func personalLiveWeeklySeconds(now: Date) -> Int? {
        guard isGroupMode, let state = groupState.myWorkState, let base = state.weekSeconds,
              let fetchedAt = groupState.myWorkStateFetchedAt
        else { return nil }
        // 받은 뒤 주가 넘어갔으면 그 숫자는 지난 주 것이다.
        guard TeamWeeklyGoal.koreanWeekStart(for: now) <= fetchedAt else { return nil }
        var total = max(0, base)
        if state.isWorking, state.stale != true {
            total += max(0, Int(now.timeIntervalSince(fetchedAt)))
        }
        return max(total, todayDuration)
    }

    // MARK: 고른 그룹 영속(계정마다)

    func storedSelectedGroupID() -> String? {
        guard let userID = session?.userID else { return nil }
        return defaults.string(forKey: Self.groupSelectionKeyPrefix + userID)
    }

    func persistSelectedGroupID(_ teamID: String?) {
        guard let userID = session?.userID else { return }
        let key = Self.groupSelectionKeyPrefix + userID
        if let teamID {
            defaults.set(teamID, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

// MARK: - 목록 · 고르기 · 거울

extension WorkTimerStore {
    /// 목록을 다시 읽는다(모드 무관 입구). group = `team_mine`, legacy = 지금 `confirmMembership`(첫 팀 하나).
    func reloadGroups() async {
        await confirmMembership()
    }

    /// group 모드의 멤버십 확정(`confirmMembership` 의 group 갈래). `team_mine` 이 없는 서버면 서비스가 첫 팀 하나로 접는다.
    /// 오류(취소 · 네트워크)는 지금 상태를 지킨다 — 정상 응답일 때만 목록 · 고른 그룹을 바꾼다(빈 목록 = 개인 확정).
    func confirmGroupMembership(allowRetryForFreshSignup: Bool = false) async {
        guard session != nil else { return }
        let generation = sessionGeneration
        let attempts = allowRetryForFreshSignup ? 3 : 1
        for attempt in 0..<attempts {
            let goalWriteGen = teamGoalWriteGeneration
            let list: GroupList
            do {
                list = try await withSessionRetry { activeSession in
                    try await service.loadMyGroups(accessToken: activeSession.accessToken, userID: activeSession.userID)
                }
            } catch {
                return
            }
            guard generation == sessionGeneration else { return }
            if !list.groups.isEmpty || attempt + 1 == attempts {
                applyGroupList(list, goalWriteGeneration: goalWriteGen)
                return
            }
            try? await Task.sleep(for: .seconds(1))
            guard generation == sessionGeneration else { return }
        }
    }

    /// 목록 반영 + 고른 그룹 정하기(영속한 것 → 지금 것 → 처음 든 그룹 → 없으면 개인) + 팀 칸 거울.
    func applyGroupList(_ list: GroupList, goalWriteGeneration: Int) {
        // 가입 요청 결과(한 번 — 맥 셋째 판 §4-3-3 2 · 6): 지난번 적어 둔 기다림과 이 목록을 견준다.
        noteGroupJoinOutcomes(list)
        if groupState.list != list { groupState.list = list }
        membershipConfirmed = true
        let groups = list.groups
        let saved = storedSelectedGroupID()
        let chosen = groups.first { $0.teamId == saved }
            ?? groups.first { $0.teamId == currentTeamID }
            ?? groups.first
        if chosen?.teamId != saved, chosen != nil || saved != nil { persistSelectedGroupID(chosen?.teamId) }
        mirrorSelectedGroup(chosen, goalWriteGeneration: goalWriteGeneration)
    }

    /// 고른 그룹(또는 개인 = nil)을 팀 칸에 비춘다. 값이 같으면 대입하지 않는다(30초 폴링이 숨은 트리를 헛무효화하지 않게).
    func mirrorSelectedGroup(_ row: GroupSummary?, goalWriteGeneration: Int) {
        let newID = row?.teamId
        if currentTeamID != newID {
            // 다른 그룹(또는 개인)으로 바뀌면 앞 그룹 명단 · 원본 · 축하 기준을 지운다 — 새 이름 밑에 앞 그룹 사람이 남지 않게.
            if !teamMembers.isEmpty { teamMembers = [] }
            if groupState.board != nil { groupState.board = nil }
            groupBoardReceivedAt = nil
            teamGoalComplete = nil
            // 앞 그룹에서 열어 둔 목표 편집을 내린다 — 남기면 스테퍼가 앞 그룹 값을 든 채 [목표 저장]이 새 그룹 목표를 덮는다(검토 ui#9).
            if isEditingWeeklyGoal { isEditingWeeklyGoal = false }
            currentTeamID = newID
        }
        let name = row.map { $0.name ?? "그룹" } ?? "팀"
        if teamName != name { teamName = name }
        let role = row?.role?.rawValue
        if teamRole != role { teamRole = role }
        if teamGoalWriteGeneration == goalWriteGeneration {
            let goal = (row?.weeklyGoalHours ?? TeamWeeklyGoal.defaultGoalHours) * 3600
            if teamGoalSeconds != goal { teamGoalSeconds = goal }
            reconcileInsightsGoal()
        }
        let code = row?.invite?.code.flatMap { $0.isEmpty ? nil : $0 }
        if myTeamInviteCode != code { myTeamInviteCode = code }
    }

    /// 그룹 고르기(PR-03 — 한 번에 한 그룹 카드). 고른 것은 계정마다 영속한다. group 모드 · 내 그룹일 때만.
    @discardableResult
    func selectGroup(_ teamID: String) async -> Bool {
        guard isGroupMode, let row = groupState.list?.groups.first(where: { $0.teamId == teamID }) else { return false }
        persistSelectedGroupID(teamID)
        guard currentTeamID != teamID else { return true }
        mirrorSelectedGroup(row, goalWriteGeneration: teamGoalWriteGeneration)
        await refreshTeamStatus()
        // 내 주간 목표(A48 12-08) — 고른 그룹이 바뀌면 그 그룹 기준으로 다시 읽는다(고리의 '그룹 목표' 갈래).
        refreshPersonalWeeklyGoalIfStale()
        return true
    }

    /// 모드가 group → legacy 로 되돌아갔을 때(되돌리기) 그룹 상태를 접는다. 다음 확정은 지금 길(첫 팀 하나)이 한다.
    func dropGroupListForLegacy() {
        // 내 주간 목표(A48 12-08)는 group 모드의 것이다 — legacy 로 돌아가면 받아 둔 값을 비운다(고리는 지금 규칙).
        resetPersonalWeeklyGoalState()
        groupState.list = nil
        groupState.board = nil
        groupBoardReceivedAt = nil
        groupState.myWorkState = nil
        groupState.myWorkStateFetchedAt = nil
        groupState.joinRequests = [:]
    }

    /// 로그아웃이 부른다(signOut). 고른 그룹 영속값은 계정 키라 남긴다(같은 사람이 다시 들어오면 그 그룹부터).
    func resetGroupState() {
        groupState.reset()
        groupBoardReceivedAt = nil
        groupChat.reset()
        groupRank.reset()
        groupAccount.resetForSignOut()
        groupReport.reset()
        groupPhoto.reset()
        // 그룹 화면도 계정의 것이다 — 다음 사람이 로그인하자마자 앞 사람의 설정 화면이 서지 않게.
        isGroupPanelVisible = false
    }
}

// MARK: - 현황(group 모드)

extension WorkTimerStore {
    /// `refreshTeamStatus` 의 group 갈래. 고른 그룹이 있으면 `team_status_board`, 개인이면 `my_work_state`(헤더 '이번 주').
    ///
    /// ★ 현황 줄로 **내 근무 상태를 맞추지 않는다**(legacy 의 applyRemoteOwnStatus · 방치 마감 · 스캐빈저를 부르지 않는다).
    ///   보드에는 열린 행 신원 · 마지막 신호 · 기기 행이 없어서, 그것으로 맞추면 근무 중인 이 맥이 서버 시차로 내려갈 수 있다.
    ///   group 모드의 내 상태 맞추기는 내 상태 응답(`work_tick_v2.me`, 근무 쓰기 갈래) 몫이다.
    func refreshGroupStatus() async {
        guard session != nil else { return }
        // legacy 에서 막 group 으로 바뀌었다(부트가 새로 옴) — 목록부터 읽어 고른 그룹을 정한다.
        if groupState.list == nil {
            await confirmGroupMembership()
            guard session != nil else { return }
        }
        let legacyTeamlessMessage = "소속 팀이 없어요 — 팀 코드로 참여해 주세요"
        guard let teamID = currentTeamID else {
            // 개인: 명단 없음이 정상이다(GR-02). 지금 판의 '팀 코드로 참여' 문구를 남기지 않는다.
            if !teamMembers.isEmpty { teamMembers = [] }
            if groupState.board != nil { groupState.board = nil }
            groupBoardReceivedAt = nil
            if syncMessage == legacyTeamlessMessage { syncMessage = "동기화됨" }
            await refreshMyWorkStateIfDue()
            return
        }
        let generation = sessionGeneration
        let writeGeneration = workStateWriteGeneration
        let goalWriteGen = teamGoalWriteGeneration
        do {
            let board = try await withSessionRetry { activeSession in
                try await service.fetchGroupBoard(accessToken: activeSession.accessToken, teamID: teamID)
            }
            guard generation == sessionGeneration, teamID == currentTeamID else { return }
            guard let board, board.status != .notEnabled else {
                // 함수가 없거나 아직 안 열린 서버 — 지금 길(표 GET 넷)로 같은 그룹을 읽는다(그 길은 내 줄이 온전하다).
                let members = try await withSessionRetry { activeSession in
                    try await service.fetchTeamStatuses(accessToken: activeSession.accessToken, teamID: teamID)
                }
                await applyFetchedTeamStatuses(members, generation: generation, writeGeneration: writeGeneration)
                return
            }
            if board.status == .notMember {
                // 내보내졌거나 해산됐다 — 목록을 다시 읽어 다른 그룹(또는 개인)으로 옮긴다.
                await confirmGroupMembership()
                return
            }
            if let status = board.status, status != .ok { return }
            applyGroupBoard(board, generation: generation, goalWriteGeneration: goalWriteGen)
            // 대화방 안 읽은 수(팝오버가 열려 있을 때 · 60초 하한 — 문이 닫혀 있으면 0건). 실시간 신호가 놓친 몫을 메운다.
            await refreshGroupChatUnreadIfDue()
        } catch {
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration else { return }
            syncMessage = authMessage(for: error, fallback: "동기화 실패")
        }
    }

    /// 명단 줄 이름이 비었을 때의 글자 — 팀 카드의 빈 명단 자리표(`CheckMenuView` 명단)와 **같은 글자**다. 그룹 화면 문이 열리면 '그룹원',
    /// 아니면 옛 길과 같은 '팀원'. 보드 줄을 명단으로 바꾸는 두 길(`applyGroupBoard` · work_tick_v2 조립)이 이 값을 넘긴다.
    var rosterFallbackName: String {
        showsGroupScreens ? GroupScreenCopy.personalMemberPlaceholder : TeamMemberStatus.boardFallbackName
    }

    /// 보드 반영 — 명단(팀 카드 줄) · 원본 · 고른 그룹 칸(이름 · 목표 · 내 역할) · 인사/축하 감지.
    ///
    /// 이름 없는 줄의 대체 글자는 30초 박자 길(`WorkTickV2Assembler.teamMembers`)과 **같은 규칙**이다 — 남의 줄은 화면 자리표
    /// (`rosterFallbackName`), 내 줄은 내 별명(`ownRowFallbackName`). 두 길이 같은 `teamMembers` 를 번갈아 쓰므로, 내 줄 대체가 다르면
    /// 보드의 내 이름이 비어 있는 동안(별명 정하기 전 같은 틈) 명단의 내 줄이 박자마다 '그룹원' ↔ 별명으로 바뀐다.
    func applyGroupBoard(_ board: GroupBoard, generation: Int, goalWriteGeneration: Int) {
        guard generation == sessionGeneration else { return }
        lastTeamStatusAt = clock()
        let boardNow = board.now?.date
        let fallbackName = rosterFallbackName
        let ownUserID = session?.userID
        let members = (board.members ?? []).map { row in
            TeamMemberStatus(
                groupBoardMember: row, boardNow: boardNow,
                fallbackName: row.userId == ownUserID ? ownRowFallbackName(userID: row.userId) : fallbackName,
                isMe: row.userId == ownUserID
            )
        }
        if teamMembers != members { teamMembers = members }
        adoptGroupBoardSnapshot(board, goalWriteGeneration: goalWriteGeneration)
        detectTeamReactions()
        if syncMessage != "동기화됨" { syncMessage = "동기화됨" }
    }

    /// 보드 원본 · 고른 그룹 칸(이름 · 목표 · 내 역할)만 반영한다 — 명단(`teamMembers`)은 건드리지 않는다.
    /// `applyGroupBoard` 가 부르고, 합칠 때 근무 쓰기 갈래의 `work_tick_v2` 성공 길도 응답 `board` 로 부른다
    /// (그 길은 명단을 `me` 로 내 줄까지 따로 짓는다). 다른 그룹의 보드 · 비정상 보드는 버린다.
    func adoptGroupBoardSnapshot(_ board: GroupBoard, goalWriteGeneration: Int) {
        guard isGroupMode, board.status == nil || board.status == .ok,
              let teamID = currentTeamID, (board.team?.teamId ?? teamID) == teamID else { return }
        if groupState.board != board { groupState.board = board }
        // 받아들인 시각 — 값이 같아도 찍는다(새로 받았다는 사실이 중요하다 — 덧붙임 M-1).
        groupBoardReceivedAt = clock()
        if let team = board.team {
            if let name = team.name, teamName != name { teamName = name }
            if let role = team.myRole?.rawValue, teamRole != role { teamRole = role }
            if let hours = team.weeklyGoalHours, teamGoalWriteGeneration == goalWriteGeneration {
                let goal = hours * 3600
                if teamGoalSeconds != goal {
                    teamGoalSeconds = goal
                    reconcileInsightsGoal()
                }
            }
        }
    }

    /// 개인의 내 근무를 읽는다. 팝오버가 열려 있으면 매번(30초), 닫혀 있으면 5분에 한 번 — 개인 한 사람당 요청을 늘리지 않게.
    func refreshMyWorkStateIfDue(force: Bool = false) async {
        guard isGroupMode, session != nil else { return }
        let now = clock()
        if !force, !isMenuPresented, let at = groupState.myWorkStateFetchedAt, now.timeIntervalSince(at) < 300 { return }
        let generation = sessionGeneration
        do {
            let state = try await withSessionRetry { activeSession in
                try await service.fetchMyWorkState(accessToken: activeSession.accessToken)
            }
            guard generation == sessionGeneration else { return }
            groupState.myWorkStateFetchedAt = clock()
            if groupState.myWorkState != state { groupState.myWorkState = state }
        } catch {
            return
        }
    }
}

// MARK: - 리그(group 모드)

extension WorkTimerStore {
    /// 리그 한 판 — legacy 는 지금 `team_weekly_leaderboard`(같은 요청), group 은 `team_league`(없으면 지금 길).
    /// 반환 모양은 지금 화면이 그리는 `TeamLeaderboardPage` 그대로다. 내 그룹 줄들은 `myGroupIDs`(또는 줄의 is_mine)로 가른다.
    func fetchLeaguePageForCurrentMode(accessToken: String, weekOffset: Int) async throws -> TeamLeaderboardPage {
        guard isGroupMode else {
            return try await service.fetchTeamLeaderboard(accessToken: accessToken, weekOffset: weekOffset)
        }
        let clamped = TeamLeagueWeekNavigator.clamp(weekOffset)
        guard let page = try await service.fetchLeague(accessToken: accessToken, weekOffset: clamped),
              page.status == nil || page.status == .ok
        else {
            return try await service.fetchTeamLeaderboard(accessToken: accessToken, weekOffset: weekOffset)
        }
        let rows = page.rows ?? []
        let mine = Set(rows.filter { $0.isMine == true }.map(\.teamId))
        if groupState.leagueMineIDs != mine { groupState.leagueMineIDs = mine }
        let entries = rows.map { TeamLeaderboardEntry(groupLeagueRow: $0, weekStart: page.weekStart) }
        return TeamLeaderboardPage(entries: entries, requestedWeekOffset: clamped, supportsWeekOffset: true)
    }

    /// 리그 줄이 내 그룹인가(여러 그룹 — 줄의 is_mine 또는 내 목록).
    func isMyLeagueRow(_ teamID: String) -> Bool {
        groupState.leagueMineIDs.contains(teamID) || myGroupIDs.contains(teamID)
    }

    /// 리그 화면이 '내 그룹' 칩을 다는 줄들(그룹 화면 문이 열렸을 때만 — legacy 는 빈 집합이라 칩은 지금처럼 고른 팀 하나뿐).
    /// `isMyLeagueRow` 와 같은 근거(줄의 is_mine ∪ 내 목록)다.
    var leagueMyGroupIDs: Set<String> {
        guard showsGroupScreens, isGroupMode else { return [] }
        return groupState.leagueMineIDs.union(myGroupIDs)
    }
}

// MARK: - 쓰기(만들기 · 들어가기 · 나가기 · 관리 · 요청 · 내 설정)

extension WorkTimerStore {
    /// 그룹 쓰기 공통 틀: 로그인 · 두 번 눌림 막기 · 세대 가드 · 취소는 조용히 · 실패 문구.
    private func runGroupAction(fallback: String, _ body: () async throws -> GroupActionResult) async -> GroupActionResult {
        guard session != nil else { return .failed(message: "다시 로그인해 주세요") }
        guard !groupState.actionInFlight else { return .failed(message: "") }
        groupState.actionInFlight = true
        defer { groupState.actionInFlight = false }
        let generation = sessionGeneration
        do {
            let result = try await body()
            guard generation == sessionGeneration else { return .failed(message: "") }
            let text = result.message ?? ""
            if groupState.message != text { groupState.message = text }
            return result
        } catch {
            guard generation == sessionGeneration else { return .failed(message: "") }
            if case .cancelled = classifyAuthError(error) { return .failed(message: "") }
            let text = authMessage(for: error, fallback: fallback)
            groupState.message = text
            return .failed(message: text)
        }
    }

    private func refused(_ status: RPCStatus, _ action: GroupAction) -> GroupActionResult {
        .refused(status, message: Self.groupStatusMessage(status, action: action, teamsMax: groupsMax))
    }

    private var unavailableResult: GroupActionResult { .unavailable(message: Self.groupUnavailableMessage) }

    /// 쓰기 뒤 공통 마무리 — 목록(역할 · 인원 · 코드 · 요청 수)과 고른 그룹 현황을 다시 읽는다.
    private func reloadAfterGroupWrite() async {
        await confirmGroupMembership()
        await refreshTeamStatus()
    }

    /// 그룹 만들기. group = `team_create`(공개 · 승인제 선택, 재시도에 같은 요청 id), legacy = 지금 `create_team`(팀이 없을 때만).
    /// 성공하면 새 그룹을 고르고 초대 코드를 `createdTeamCode`(공유 안내)에 둔다.
    @discardableResult
    func createGroup(name: String, weeklyGoalHours: Int, visibility: GroupVisibility? = nil,
                     joinPolicy: GroupJoinPolicy? = nil) async -> GroupActionResult {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return refused(.nameInvalid, .create) }
        guard (1...168).contains(weeklyGoalHours) else { return refused(.invalid, .weeklyGoal) }
        let groupMode = isGroupMode
        if !groupMode, currentTeamID != nil {
            // 켜는 날 전에는 팀 하나만 — 지금 판과 같은 규칙(둘째 팀을 만들면 화면은 첫 팀만 본다).
            return .unavailable(message: "켜는 날 전에는 팀을 하나만 들 수 있어요")
        }
        return await runGroupAction(fallback: "그룹을 만들지 못했어요") {
            guard groupMode else {
                let created = try await withSessionRetry { activeSession in
                    try await service.createTeam(accessToken: activeSession.accessToken, name: trimmed, goalHours: weeklyGoalHours)
                }
                createdTeamCode = created.inviteCode
                await confirmMembership()
                await refreshTeamStatus()
                startStatusRefreshLoop()
                return .done
            }
            let requestID = groupState.pendingCreateRequestID ?? UUID().uuidString.lowercased()
            groupState.pendingCreateRequestID = requestID
            let response = try await withSessionRetry { activeSession in
                try await service.createGroup(accessToken: activeSession.accessToken, name: trimmed, weeklyGoalHours: weeklyGoalHours,
                                              visibility: visibility, joinPolicy: joinPolicy, requestID: requestID)
            }
            groupState.pendingCreateRequestID = nil
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, .create) }
            createdTeamCode = response.inviteCode
            groupState.lastCreatedTeamID = response.teamId
            if let teamID = response.teamId { persistSelectedGroupID(teamID) }
            await reloadAfterGroupWrite()
            return .done
        }
    }

    /// 초대 코드 미리보기(로그인 뒤). 마지막 요청만 반영한다(빨리 고쳐 친 코드). 결과는 `groupState.invitePreview`.
    func previewInvite(code: String) async {
        groupState.invitePreviewGeneration += 1
        let generation = groupState.invitePreviewGeneration
        let normalized = SupabaseWorkService.normalizeInviteCode(code)
        guard !normalized.isEmpty else {
            groupState.invitePreview = nil
            groupState.invitePreviewMessage = ""
            return
        }
        groupState.invitePreviewMessage = "확인 중"
        do {
            let preview: GroupInvitePreview
            if isGroupMode,
               let response = try await service.previewGroup(code: normalized, accessToken: session?.accessToken) {
                let team = response.team
                preview = GroupInvitePreview(
                    code: normalized, status: response.status ?? .ok, name: team?.name, memberCount: team?.memberCount,
                    weeklyGoalHours: team?.weeklyGoalHours, joinPolicy: team?.joinPolicy, visibility: team?.visibility,
                    teamID: team?.id, isMember: team?.isMember, photoURL: GroupPhoto.url(path: team?.photoPath),
                    gameBlocksLine: MacGameBlocksTakedown.preJoinLine(team?.gameBlocks?.keys)
                )
            } else if let legacy = try await service.lookupTeamByCode(code: normalized) {
                preview = GroupInvitePreview(code: normalized, status: .ok, name: legacy.name, memberCount: legacy.memberCount,
                                             weeklyGoalHours: legacy.weeklyGoalHours)
            } else {
                preview = GroupInvitePreview(code: normalized, status: .notFound)
            }
            guard generation == groupState.invitePreviewGeneration else { return }
            groupState.invitePreview = preview
            groupState.invitePreviewMessage = preview.canJoin || preview.isAlreadyMember
                ? "" : Self.groupStatusMessage(preview.status, action: .joinCode, teamsMax: groupsMax)
        } catch {
            guard generation == groupState.invitePreviewGeneration else { return }
            groupState.invitePreview = nil
            groupState.invitePreviewMessage = "코드를 확인해 주세요"
        }
    }

    /// 코드 · 링크로 들어가기. group = `team_join`(승인제면 `.requested`), legacy = 지금 `join_team`(팀이 없을 때만).
    /// 들어가면 그 그룹을 고른다.
    @discardableResult
    func joinGroup(code: String) async -> GroupActionResult {
        let normalized = SupabaseWorkService.normalizeInviteCode(code)
        guard !normalized.isEmpty else { return refused(.notFound, .joinCode) }
        let groupMode = isGroupMode
        if !groupMode, currentTeamID != nil {
            return .unavailable(message: "켜는 날 전에는 팀을 하나만 들 수 있어요")
        }
        return await runGroupAction(fallback: "들어가지 못했어요") {
            guard groupMode else {
                let joined = try await withSessionRetry { activeSession in
                    try await service.joinTeam(accessToken: activeSession.accessToken, code: normalized)
                }
                guard joined != nil else { return refused(.notFound, .joinCode) }
                await confirmMembership()
                await refreshTeamStatus()
                startStatusRefreshLoop()
                return .done
            }
            let response = try await withSessionRetry { activeSession in
                try await service.joinGroup(accessToken: activeSession.accessToken, code: normalized)
            }
            guard let response else { return unavailableResult }
            return await finishJoin(response, action: .joinCode)
        }
    }

    /// 공개 목록에서 들어가기(`team_join_public`) — group 모드만.
    @discardableResult
    func joinPublicGroup(_ teamID: String) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        return await runGroupAction(fallback: "들어가지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.joinPublicGroup(accessToken: activeSession.accessToken, teamID: teamID)
            }
            guard let response else { return unavailableResult }
            return await finishJoin(response, action: .joinPublic)
        }
    }

    private func finishJoin(_ response: GroupJoinResponse, action: GroupAction) async -> GroupActionResult {
        let status = response.status ?? .ok
        switch status {
        case .ok:
            if let teamID = response.teamId { persistSelectedGroupID(teamID) }
            if groupState.invitePreview != nil { groupState.invitePreview = nil }
            await reloadAfterGroupWrite()
            return .done
        case .requested:
            // 승인 대기 — 목록의 requests_out 이 '기다리는 중'을 그린다(다시 켜도 남는다).
            await confirmGroupMembership()
            return .requested
        case .alreadyMember:
            if let teamID = response.teamId { persistSelectedGroupID(teamID) }
            await reloadAfterGroupWrite()
            return refused(status, action)
        default:
            return refused(status, action)
        }
    }

    /// 미리보기가 '이미 든 그룹'일 때의 [열기] — 그 그룹 id 로 고르고 그룹 화면을 닫는다(현황이 그 그룹으로). `team_join` 을 부르지 않는다.
    /// 목록에 아직 없으면(다른 기기에서 막 들었다) 고른 그룹으로 적고 목록 · 현황을 다시 읽는다.
    @discardableResult
    func openAlreadyJoinedGroupFromPreview() async -> Bool {
        guard isGroupMode, let preview = groupState.invitePreview, preview.isAlreadyMember, let teamID = preview.teamID else { return false }
        if groupState.list?.groups.contains(where: { $0.teamId == teamID }) == true {
            _ = await selectGroup(teamID)
        } else {
            persistSelectedGroupID(teamID)
            await reloadAfterGroupWrite()
        }
        groupState.codeDraft = ""
        groupState.invitePreview = nil
        groupState.invitePreviewMessage = ""
        closeGroupPanel()
        return true
    }

    /// 내 가입 요청 거두기(`team_request_cancel`).
    @discardableResult
    func cancelJoinRequest(teamID: String) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        // 거둔 요청을 '들어가지 못했어요'로 말하지 않게(맥 셋째 판 §4-3-3 6).
        forgetOutgoingJoinRequest(teamID: teamID)
        return await runGroupAction(fallback: "요청을 거두지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.cancelJoinRequest(accessToken: activeSession.accessToken, teamID: teamID)
            }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            await confirmGroupMembership()
            return status == .ok ? .done : refused(status, .cancelRequest)
        }
    }

    /// 그룹 나가기(`team_leave` — 근무 기록은 남음, GR-10). 그룹장은 넘긴 뒤에만(혼자면 해산으로 끝남, GR-11).
    /// 고른 그룹을 나가면 남은 첫 그룹(없으면 개인)으로 옮긴다.
    @discardableResult
    func leaveGroup(_ teamID: String) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        return await runGroupAction(fallback: "그룹에서 나가지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.leaveGroup(accessToken: activeSession.accessToken, teamID: teamID)
            }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, .leave) }
            if storedSelectedGroupID() == teamID { persistSelectedGroupID(nil) }
            groupState.joinRequests[teamID] = nil
            await reloadAfterGroupWrite()
            return .done
        }
    }

    /// 그룹 설정 바꾸기(`team_update`) — 이름 · 공개 · 승인제 · 초대 허용(그룹장), 주간 목표(그룹장 · 부그룹장). nil 칸은 안 바꾼다.
    @discardableResult
    func updateGroupSettings(teamID: String, patch: GroupPatch) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        if let name = patch.name, name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return refused(.nameInvalid, .update) }
        if let hours = patch.weeklyGoalHours, !(1...168).contains(hours) { return refused(.invalid, .weeklyGoal) }
        return await runGroupAction(fallback: "바꾸지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.updateGroup(accessToken: activeSession.accessToken, teamID: teamID, patch: patch)
            }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, .update) }
            if patch.weeklyGoalHours != nil, teamID == currentTeamID { teamGoalWriteGeneration += 1 }
            await reloadAfterGroupWrite()
            return .done
        }
    }

    func renameGroup(teamID: String, name: String) async -> GroupActionResult {
        await updateGroupSettings(teamID: teamID, patch: GroupPatch(name: name.trimmingCharacters(in: .whitespacesAndNewlines)))
    }

    func setGroupVisibility(teamID: String, _ visibility: GroupVisibility) async -> GroupActionResult {
        await updateGroupSettings(teamID: teamID, patch: GroupPatch(visibility: visibility))
    }

    func setGroupJoinPolicy(teamID: String, _ joinPolicy: GroupJoinPolicy) async -> GroupActionResult {
        await updateGroupSettings(teamID: teamID, patch: GroupPatch(joinPolicy: joinPolicy))
    }

    func setGroupInviteByMembers(teamID: String, _ on: Bool) async -> GroupActionResult {
        await updateGroupSettings(teamID: teamID, patch: GroupPatch(inviteByMembers: on))
    }

    /// 〔GGL §3-1〕 '막은 게임' 바꾸기(`team_update{game_blocks}` — 그룹장 · 부그룹장). 보내는 값은 §2 차례 · 겹침 하나 · 모르는 키 뺌 ·
    /// `["all"]` · `[]` = 다 풀기. **스위치가 꺼졌으면 부르지 않는다**(서버 `invalid`). 됐으면 `team_mine` 을 다시 읽는다(내 그룹이 막은 게임이
    /// 내게도 걸리므로 게임 입구 자물쇠가 곧바로 맞는다 — `updateGroupSettings` 의 쓰기 뒤 다시 읽기).
    func setGroupGameBlocks(teamID: String, keys: [String]) async -> GroupActionResult {
        guard groupGates.teamGameBlocks else { return unavailableResult }
        let next = GameBlockKey.normalized(keys)
        return await runGroupAction(fallback: "바꾸지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.updateGroup(accessToken: activeSession.accessToken, teamID: teamID,
                                              patch: GroupPatch(gameBlocks: next))
            }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, .gameBlocks) }
            await reloadAfterGroupWrite()
            return .done
        }
    }

    /// 초대 코드 바꾸기 · 기한 · 횟수(`team_rotate_code`, 그룹장 · 부그룹장). 답에 `invite`(§13-7 — team_mine 과 같은 모양)가 있으면
    /// 그 그룹 줄의 invite 만 바꾸고 목록을 다시 읽지 않는다. 없으면(옛 초안 서버) 지금처럼 다시 읽은 목록의 invite 를 쓴다.
    @discardableResult
    func rotateInviteCode(teamID: String, expiresAt: Date? = nil, maxUses: Int? = nil) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        return await runGroupAction(fallback: "코드를 바꾸지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.rotateInviteCode(accessToken: activeSession.accessToken, teamID: teamID,
                                                   expiresAt: expiresAt, maxUses: maxUses)
            }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, .rotateCode) }
            if let invite = response.invite, adoptRotatedInvite(invite, teamID: teamID) { return .done }
            await confirmGroupMembership()
            return .done
        }
    }

    /// 바꾼 초대를 지금 목록의 그 그룹 줄에 넣는다. 목록이 없거나 그 그룹이 없으면 false(호출부가 다시 읽는다).
    /// 고른 그룹이면 화면이 읽는 거울 칸(`myTeamInviteCode` — '초대' 칸 · 팝오버 참여코드 줄)도 같은 규칙으로 맞춘다.
    /// 옛 길(다시 읽기 → applyGroupList → mirrorSelectedGroup)은 이 칸도 고쳤다 — 건너뛰면 무효가 된 옛 코드가 새 링크 옆에 남는다.
    /// 이름 · 목표 칸은 건드리지 않는다(목표 쓰기가 도는 중이면 줄의 옛 목표가 덮을 수 있다 — 코드 칸만).
    func adoptRotatedInvite(_ invite: GroupInvite, teamID: String) -> Bool {
        guard var list = groupState.list, var teams = list.teams,
              let index = teams.firstIndex(where: { $0.teamId == teamID })
        else { return false }
        teams[index].invite = invite
        list.teams = teams
        groupState.list = list
        if teamID == currentTeamID {
            let code = invite.code.flatMap { $0.isEmpty ? nil : $0 }
            if myTeamInviteCode != code { myTeamInviteCode = code }
        }
        return true
    }

    /// 그룹원 내보내기(`team_kick` — 그룹장, 부그룹장은 일반 그룹원만).
    @discardableResult
    func kickGroupMember(teamID: String, userID: String) async -> GroupActionResult {
        await memberWrite(teamID: teamID, action: .kick, fallback: "내보내지 못했어요") { token in
            try await service.kickMember(accessToken: token, teamID: teamID, userID: userID)
        }
    }

    /// 부그룹장 지정 · 해제(`team_set_role` — 그룹장). deputy ↔ member.
    @discardableResult
    func setGroupMemberRole(teamID: String, userID: String, role: GroupRole) async -> GroupActionResult {
        await memberWrite(teamID: teamID, action: .setRole, fallback: "역할을 바꾸지 못했어요") { token in
            try await service.setMemberRole(accessToken: token, teamID: teamID, userID: userID, role: role)
        }
    }

    /// 그룹장 넘기기(`team_transfer_owner` — 옛 그룹장은 부그룹장이 된다).
    @discardableResult
    func transferGroupOwnership(teamID: String, userID: String) async -> GroupActionResult {
        await memberWrite(teamID: teamID, action: .transfer, fallback: "넘기지 못했어요") { token in
            try await service.transferOwnership(accessToken: token, teamID: teamID, userID: userID)
        }
    }

    private func memberWrite(teamID: String, action: GroupAction, fallback: String,
                             _ call: (String) async throws -> RPCStatusResponse?) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        return await runGroupAction(fallback: fallback) {
            let response = try await withSessionRetry { activeSession in try await call(activeSession.accessToken) }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, action) }
            await reloadAfterGroupWrite()
            return .done
        }
    }

    /// 해산(`team_disband` — 그룹장). 즉시 화면 · 리그에서 빠지고 그룹원은 개인(또는 다른 그룹)으로.
    @discardableResult
    func disbandGroup(_ teamID: String) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        return await runGroupAction(fallback: "해산하지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.disbandGroup(accessToken: activeSession.accessToken, teamID: teamID)
            }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, .disband) }
            if storedSelectedGroupID() == teamID { persistSelectedGroupID(nil) }
            groupState.joinRequests[teamID] = nil
            await reloadAfterGroupWrite()
            return .done
        }
    }

    /// 받은 가입 요청 읽기(`team_requests` — 그룹장 · 부그룹장). 결과는 `groupState.joinRequests[teamID]`.
    @discardableResult
    func loadJoinRequests(teamID: String) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        guard session != nil else { return .failed(message: "다시 로그인해 주세요") }
        let generation = sessionGeneration
        do {
            let response = try await withSessionRetry { activeSession in
                try await service.fetchJoinRequests(accessToken: activeSession.accessToken, teamID: teamID)
            }
            guard generation == sessionGeneration else { return .failed(message: "") }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, .loadRequests) }
            let items = response.items ?? []
            if groupState.joinRequests[teamID] != items { groupState.joinRequests[teamID] = items }
            return .done
        } catch {
            if case .cancelled = classifyAuthError(error) { return .failed(message: "") }
            return .failed(message: authMessage(for: error, fallback: "요청을 불러오지 못했어요"))
        }
    }

    /// 가입 요청 승인 · 거절(`team_request_decide`). 처리한 줄은 바로 지우고 목록 · 현황을 다시 읽는다.
    @discardableResult
    func decideJoinRequest(teamID: String, requestID: String, approve: Bool) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        return await runGroupAction(fallback: "처리하지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.decideJoinRequest(accessToken: activeSession.accessToken, requestID: requestID, approve: approve)
            }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            // 이미 처리된 요청(not_found)도 목록에서는 지운다 — 다른 부그룹장이 먼저 눌렀다.
            if status == .ok || status == .notFound {
                groupState.joinRequests[teamID]?.removeAll { $0.requestId == requestID }
            }
            guard status == .ok else { return refused(status, .decideRequest) }
            await reloadAfterGroupWrite()
            return .done
        }
    }

    /// 그룹마다 내 설정(`team_set_my_prefs` — 근무 보이기 · 알림 끄기 · 대화방 알림 끄기 · 축하). nil 칸은 안 바꾼다.
    /// 성공하면 목록의 그 줄 prefs 만 고친다(다시 읽지 않음).
    @discardableResult
    func setMyGroupPrefs(teamID: String, patch: GroupPrefs) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        return await runGroupAction(fallback: "설정을 바꾸지 못했어요") {
            let response = try await withSessionRetry { activeSession in
                try await service.setMyGroupPrefs(accessToken: activeSession.accessToken, teamID: teamID, patch: patch)
            }
            guard let response else { return unavailableResult }
            let status = response.status ?? .ok
            guard status == .ok else { return refused(status, .prefs) }
            if var list = groupState.list, let index = list.teams?.firstIndex(where: { $0.teamId == teamID }) {
                let old = list.teams?[index].prefs ?? GroupPrefs()
                list.teams?[index].prefs = response.prefs ?? GroupPrefs(
                    showWork: patch.showWork ?? old.showWork, notifyMuted: patch.notifyMuted ?? old.notifyMuted,
                    chatMuted: patch.chatMuted ?? old.chatMuted, celebrate: patch.celebrate ?? old.celebrate
                )
                groupState.list = list
            }
            if patch.showWork != nil, teamID == currentTeamID { await refreshTeamStatus() }
            return .done
        }
    }

    /// 공개 그룹 찾기(`team_public_list`). `more` 면 다음 쪽을 잇는다. legacy · 함수 없음 → 빈 목록 + `.unavailable`.
    @discardableResult
    func loadPublicGroups(query: String? = nil, more: Bool = false) async -> GroupActionResult {
        guard isGroupMode else { return unavailableResult }
        guard session != nil else { return .failed(message: "다시 로그인해 주세요") }
        if let query { groupState.publicQuery = query }
        let text = groupState.publicQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let after = more ? groupState.publicNext : nil
        if more, after == nil { return .done }
        let generation = sessionGeneration
        groupState.publicLoading = true
        defer { groupState.publicLoading = false }
        do {
            let page = try await withSessionRetry { activeSession in
                try await service.fetchPublicGroups(accessToken: activeSession.accessToken, query: text.isEmpty ? nil : text,
                                                    limit: nil, after: after)
            }
            guard generation == sessionGeneration, text == groupState.publicQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            else { return .failed(message: "") }
            guard let page else { return unavailableResult }
            let status = page.status ?? .ok
            guard status == .ok else { return refused(status, .joinPublic) }
            let items = page.items ?? []
            groupState.publicGroups = more ? groupState.publicGroups + items : items
            groupState.publicNext = page.next
            groupState.publicLoaded = true
            return .done
        } catch {
            if case .cancelled = classifyAuthError(error) { return .failed(message: "") }
            return .failed(message: authMessage(for: error, fallback: "그룹 목록을 불러오지 못했어요"))
        }
    }

    /// 주간 목표 한 번 쓰기(`updateTeamGoal` 의 전선) — legacy = 지금 `set_team_weekly_goal`(같은 요청), group = 고른 그룹의
    /// `team_update{weekly_goal_hours}`(그룹장 · 부그룹장). 거절은 쉬운 문구의 오류로 던져 호출부의 지금 문구 경로를 그대로 탄다.
    func setWeeklyGoalForCurrentMode(accessToken: String, hours: Int) async throws -> Int {
        guard isGroupMode else {
            return try await service.setTeamWeeklyGoal(accessToken: accessToken, goalHours: hours)
        }
        guard let teamID = currentTeamID else {
            throw SupabaseWorkServiceError.authMessage("그룹을 고른 뒤에 목표를 바꿀 수 있어요")
        }
        guard let response = try await service.updateGroup(accessToken: accessToken, teamID: teamID,
                                                           patch: GroupPatch(weeklyGoalHours: hours))
        else {
            throw SupabaseWorkServiceError.authMessage(Self.groupUnavailableMessage)
        }
        let status = response.status ?? .ok
        guard status == .ok else {
            throw SupabaseWorkServiceError.authMessage(Self.groupStatusMessage(status, action: .weeklyGoal, teamsMax: groupsMax))
        }
        return response.team?.weeklyGoalHours ?? hours
    }

    // MARK: 문구

    /// 서버 상태값 → 쉬운 한국어 한 줄(영어 낱말 없이). 모르는 값은 일반 실패 문구(§0-4 — 새 상태값은 열린 낱말).
    nonisolated static func groupStatusMessage(_ status: RPCStatus, action: GroupAction, teamsMax: Int?) -> String {
        switch status {
        case .ok: return ""
        case .requested: return groupRequestedMessage
        case .alreadyMember: return "이미 든 그룹이에요"
        case .notFound:
            switch action {
            case .joinCode: return "코드를 확인해 주세요"
            case .joinPublic: return "지금은 들어갈 수 없는 그룹이에요"
            case .cancelRequest, .decideRequest: return "이미 처리된 요청이에요"
            default: return "그룹을 찾을 수 없어요"
            }
        case .expired: return "기한이 지난 코드예요"
        case .usedUp: return "쓸 수 있는 횟수를 다 쓴 코드예요"
        case .full: return "그룹 인원이 다 찼어요"
        case .limitTeams:
            if action == .decideRequest { return "그 사람은 그룹을 더 들 수 없어요" }
            return teamsMax.map { "그룹은 \($0)개까지 들 수 있어요" } ?? "그룹을 더 들 수 없어요"
        case .limitCreated: return "만들 수 있는 그룹 수를 다 썼어요"
        case .limitDaily: return "오늘은 그룹을 더 만들 수 없어요. 내일 다시 해 주세요"
        case .notAllowed: return "이 계정은 그룹을 만들 수 없어요"
        case .nameInvalid: return "그룹 이름을 확인해 주세요"
        case .suspended: return "이용이 잠시 멈춘 계정이에요"
        case .notEnabled: return groupUnavailableMessage
        case .forbidden:
            switch action {
            case .weeklyGoal: return "주간 목표는 그룹장과 부그룹장만 바꿀 수 있어요"
            default: return "이 그룹에서 할 수 있는 권한이 없어요"   // 〔GGL〕 막은 게임도 그룹 설정 다른 칸과 같은 글
            }
        case .ownerMustTransfer: return "그룹장을 다른 사람에게 넘긴 뒤에 나갈 수 있어요"
        case .notMember:
            switch action {
            case .kick, .setRole, .transfer: return "이 그룹에 없는 사람이에요"
            default: return "이 그룹에 들어 있지 않아요"
            }
        case .invalid:
            if action == .gameBlocks { return GameBlockText.saveFailed }   // 〔GGL〕 스위치가 그사이 꺼짐 · 모르는 키
            return action == .weeklyGoal ? "목표는 1시간에서 168시간 사이로 정해 주세요" : "입력한 값을 확인해 주세요"
        default: return "잠시 후 다시 해 주세요"
        }
    }
}
