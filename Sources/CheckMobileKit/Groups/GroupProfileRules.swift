import CheckCore
import Foundation

// 〔1.0.23 · 사람 프로필 — 대표 #d_8dQ72Rrka7eq "대결 신청은 빼고 시안대로"〕 사람을 누르면 뜨는 프로필의 판정.
// 플랫폼과 무관하다(맥 `swift test` 가 잰다). 화면은 `GroupPersonSheet`(iOS).
//
// 서버는 바꾸지 않는다 — 새 RPC 가 없고 보이는 범위도 넓히지 않는다. 앱이 이미 받아 둔 것만 모은다:
// 그룹 현황(`team_status_board` → `GroupsStore.boards`) · 이번 주 사람별 순위(`team_person_ranking`) · 디렉터리(`app_user_directory`
// teamIds) · 내 그룹(`team_mine`) · 차단 목록(`list_blocks`). 새로 보이는 값은 남의 '오늘 근무 시간' 하나다(대표 승인).
//
// 판정 순서(위가 이긴다 — 안드로이드 · 맥과 같은 규칙): 나 → 정지 → 내가 차단 → 보드 받는 중 → 같은 그룹 아님 → 근무 숨김 →
// 근무 중 / 끊김 / 쉬는 중. 지킬 것 넷: '근무 숨김'과 '근무 칸 없음'이 같은 답 · 정지 · 차단 · 같은 그룹 아님은 사진을 지운다 ·
// 차단 여부를 모르면 [메시지 보내기]가 잠긴다 · 보드를 받기 전에는 '같은 그룹 아님'으로 떨어지지 않는다.
//
// 〔12-05 덧붙임 — 두 폰을 하나로(.claude/profile-1205/handoff-ios-addendum-1205.md)〕
// 1 순위 숫자는 서버 등수(동점 같은 등수) · 2 근무 숨김의 상태 메시지는 디렉터리에 있을 때만 · 3 '같은 그룹 아님'의 [메시지 보내기]는
// 1:1 머리에서만 · 6 근무 시작 1분 안은 '방금 시작했어요' · 7 연 그룹 보드 받기 실패면 '불러오지 못했어요' + [다시 시도] ·
// 8 '같은 그룹 아님'은 디렉터리를 **받은 뒤** 겹침이 없을 때만(받는 중이면 받는 중, 연 뒤 실패면 실패 줄).
// 2절 낡은 보드(12-05 밤 고침): **열 때** 연 그룹 보드가 60초보다 낡았으면 다시 받기가 끝날 때까지 근무 줄 · 세 칸을 '불러오는 중'으로
// 그린다(낡은 값을 한 번도 보이지 않는다). **열려 있는 동안** 60초가 넘으면 1분 틱에 다시 받되 이전 값을 그대로 둔다(깜박이지 않게).
// 자동 다시 받기는 이미 받은 보드에만 한다 — 연 뒤 받기가 실패했으면 거듭 부르지 않고 [다시 시도]만 기다린다(안드로이드는 실패 때
// 서버를 끝없이 부르는 고리가 생겼다). 실패한 채 받은 지 90초가 넘으면 근무 중인 사람을 '연결 끊김'으로 보고 원값을 쓴다.

/// 프로필을 연 자리(일곱 입구). [메시지 보내기]의 동작이 입구로 갈린다 — 1:1 머리에서 열었으면 시트만 닫는다.
package enum GroupProfileOrigin: String, Equatable, Hashable, Sendable {
    /// 그룹 화면 '이번 주 순위' 줄.
    case groupHome
    /// 그룹 멤버 화면 줄.
    case members
    /// 지금 탭 근무 중 '우리 팀' 줄.
    case nowTeam
    /// 지금 탭 [전체 보기] 명단 줄.
    case roster
    /// 순위 탭 '내 그룹' 사람별 순위 줄.
    case rankings
    /// 그룹 대화방 보낸 사람 사진.
    case groupChat
    /// 1:1 대화 머리(얼굴 · 이름표).
    case conversation
}

/// 프로필 시트 열쇠(입구 일곱이 같은 것을 쓴다).
package struct PersonProfileKey: Identifiable, Hashable, Sendable {
    package var userID: String
    /// 보드에 이름이 없을 때 쓸 이름(입구가 이미 그린 글자).
    package var fallbackName: String
    /// 역할 · 근무 · 순위 타일의 기준 그룹(연 그룹). 1:1 머리는 nil — 고른 그룹이 겹치면 그것, 아니면 겹치는 첫 그룹.
    package var groupID: String?
    package var origin: GroupProfileOrigin
    /// 입구가 이미 아는 '내 줄'(순위 · 멤버 · 명단 줄의 `isMe`).
    package var isMe: Bool

    package init(userID: String, fallbackName: String, groupID: String?, origin: GroupProfileOrigin, isMe: Bool = false) {
        self.userID = userID
        self.fallbackName = fallbackName
        self.groupID = groupID
        self.origin = origin
        self.isMe = isMe
    }

    package var id: String { "\(origin.rawValue)#\(groupID ?? "-")#\(userID)" }
}

package enum GroupProfileKind: Equatable, Sendable {
    case me, suspended, blockedByMe, loading, outsideGroup, workHidden, working, disconnected, resting
}

/// 근무 한 줄.
package enum GroupProfileWork: Equatable, Sendable {
    /// "근무 중 · 2시간 13분째"(시작 시각을 모르면 "근무 중").
    case working(since: Date?)
    /// "연결 끊김"(서버가 마지막 접속 시각을 주지 않는다 — '몇 분 전'은 없다).
    case disconnected
    /// "쉬는 중".
    case resting
}

/// 타일 셋 — [오늘] [이번 주(+ 목표 막대)] [이번 주 순위].
package struct GroupProfileTiles: Equatable, Sendable {
    package var todaySeconds: Int
    package var weekSeconds: Int
    /// 주간 목표 대비(0…1). nil = 목표를 모른다 → 막대 없음.
    package var goalProgress: Double?
    package var goalMet: Bool
    /// 이번 주 순위(서버 등수 — 동점이면 같은 등수, 없으면 줄 자리 + 1: 그룹 화면 순위와 같은 숫자). nil = 줄에 없다 → 순위 타일을 뺀다.
    package var rank: Int?
    package var rankTotal: Int

    package init(todaySeconds: Int, weekSeconds: Int, goalProgress: Double? = nil, goalMet: Bool = false, rank: Int? = nil, rankTotal: Int = 0) {
        self.todaySeconds = todaySeconds
        self.weekSeconds = weekSeconds
        self.goalProgress = goalProgress
        self.goalMet = goalMet
        self.rank = rank
        self.rankTotal = rankTotal
    }
}

/// '불러오지 못했어요' 줄의 [다시 시도]가 다시 받을 것.
package enum GroupProfileRetry: Equatable, Sendable {
    /// 그 그룹 현황(+ 차단 목록).
    case board(String)
    /// 디렉터리(+ 차단 목록) — 1:1 머리에서 같은 그룹인지 아직 못 가렸다.
    case directory
}

/// 디렉터리(`app_user_directory`)를 받았나.
package enum GroupProfileDirectoryLoad: Equatable, Sendable {
    case loaded
    /// 아직 받지 않았고 받기도 떠 있지 않다 — 프로필이 한 번 부탁한다(`needsDirectory`).
    case notRequested
    case loading
    /// 프로필을 연 뒤에 부른 받기가 실패했다(그 전의 실패는 세지 않는다).
    case failed
}

/// 타일 자리.
package enum GroupProfileTileArea: Equatable, Sendable {
    case none
    /// 연 그룹 보드를 받는 중(`LoadingRow`).
    case loading
    /// 받기가 실패했다 — '프로필을 불러오지 못했어요' + [다시 시도](덧붙임 7 · 8).
    case failed(GroupProfileRetry)
    /// 그 그룹에 내 근무 보이기를 껐다 — 타일 대신 `GroupsText.myRowHidden` 한 줄(그룹 화면 PR-02 와 같다).
    case myRowHidden
    case tiles(GroupProfileTiles)
}

package enum GroupProfileMessageButton: Equatable, Sendable {
    case hidden
    case enabled
    /// 차단 여부를 아직 모른다(`list_blocks` 받는 중 · 실패) — 그리되 잠근다.
    case locked
}

/// 단추 · ⋯ 메뉴.
package struct GroupProfileActions: Equatable, Sendable {
    package var message: GroupProfileMessageButton = .hidden
    package var editMine = false
    package var report = false
    package var block = false
    package var reportAndBlock = false
    package var unblock = false

    package init(message: GroupProfileMessageButton = .hidden, editMine: Bool = false, report: Bool = false, block: Bool = false,
                 reportAndBlock: Bool = false, unblock: Bool = false) {
        self.message = message
        self.editMine = editMine
        self.report = report
        self.block = block
        self.reportAndBlock = reportAndBlock
        self.unblock = unblock
    }

    /// ⋯ 단추가 서는가.
    package var hasMenu: Bool { report || block || reportAndBlock || unblock }
}

/// 받아 둔 보드 한 장에서 그 사람의 줄(입력용 — CheckCore 의 `GroupBoardMember` 는 밖에서 만들 수 없어 평평하게 옮긴다).
/// 오늘 · 이번 주는 `GroupProfileRules.workTotals` 를 거친 값이다.
package struct GroupProfileBoardRow: Equatable, Sendable {
    package var name: String?
    package var photoURL: URL?
    /// 이 빌드가 아는 캐릭터 id 일 때만(모르면 nil).
    package var character: String?
    package var role: GroupCardState.Role
    package var center: String?
    package var focusMode: Bool
    package var statusMessage: String?
    package var suspended: Bool
    package var workVisible: Bool
    package var isWorking: Bool
    package var workingSince: Date?
    package var stale: Bool
    package var todaySeconds: Int
    package var weekSeconds: Int

    package init(name: String? = nil, photoURL: URL? = nil, character: String? = nil, role: GroupCardState.Role = .member, center: String? = nil,
                 focusMode: Bool = false, statusMessage: String? = nil, suspended: Bool = false, workVisible: Bool = true,
                 isWorking: Bool = false, workingSince: Date? = nil, stale: Bool = false, todaySeconds: Int = 0, weekSeconds: Int = 0) {
        self.name = name
        self.photoURL = photoURL
        self.character = character
        self.role = role
        self.center = center
        self.focusMode = focusMode
        self.statusMessage = statusMessage
        self.suspended = suspended
        self.workVisible = workVisible
        self.isWorking = isWorking
        self.workingSince = workingSince
        self.stale = stale
        self.todaySeconds = todaySeconds
        self.weekSeconds = weekSeconds
    }

    /// 보드 줄 → 입력 줄. `knownCharacters` = 이 빌드가 그릴 수 있는 캐릭터 id(모르는 id 를 아잉으로 단정하지 않는다).
    /// `expired` = 그 보드가 낡았고 다시 받기도 실패했다(`GroupProfileRules.boardExpired`) — 근무 중이면 끊김으로 보고 원값을 쓴다.
    package init(member: GroupBoardMember, boardNow: Date?, now: Date, isMe: Bool, knownCharacters: Set<String>, expired: Bool = false) {
        let work = member.work
        let totals = GroupProfileRules.workTotals(member: member, boardNow: boardNow, now: now, isMe: isMe, expired: expired)
        self.init(
            name: TeamMemberStatus.boardName(member.displayName),
            photoURL: member.avatarUrl.flatMap { $0.isEmpty ? nil : URL(string: $0) },
            character: member.character.flatMap { knownCharacters.contains($0) ? $0 : nil },
            role: GroupsServerMapping.role(member.role),
            center: member.center,
            focusMode: member.focusMode == true,
            statusMessage: member.statusMessage,
            suspended: member.suspended && !isMe,
            workVisible: work?.isVisible == true,
            isWorking: work?.isWorking == true,
            workingSince: work?.workingSince?.date,
            stale: work?.stale == true || (expired && work?.isWorking == true),
            todaySeconds: totals.today,
            weekSeconds: totals.week
        )
    }
}

/// 판정 입력(평평한 값 하나 — 스토어도 CheckCore 보드도 받지 않아 표 인자 시험이 바로 돈다).
package struct GroupProfileInput: Equatable, Sendable {
    package var key: PersonProfileKey
    package var isMe: Bool
    package var selectedGroupID: String?
    /// 내 그룹(`items` 순서).
    package var myGroups: [GroupChipItem]
    /// 받아 둔 보드가 있는 그룹(그 사람이 없더라도).
    package var loadedBoards: Set<String>
    /// 받아 둔 보드에 그 사람이 있는 그룹 → 그 줄.
    package var rows: [String: GroupProfileBoardRow]
    /// 디렉터리의 그 사람 `team_ids`(nil = 모름 — 받기 전 · 그 사람 줄 없음 · 옛 서버).
    package var directoryTeamIDs: [String]?
    /// 디렉터리를 받았나(덧붙임 8 — '같은 그룹 아님'은 받은 뒤에만).
    package var directoryLoad: GroupProfileDirectoryLoad
    /// 그 사람이 받은 디렉터리에 있다(덧붙임 2 — 차단은 양방향이라 나를 차단한 사람은 디렉터리에서 빠진다).
    package var inDirectory: Bool
    /// 그룹 → 받아 둔 보드가 받은 지 몇 초(앱 시계).
    package var boardAge: [String: TimeInterval]
    /// 프로필을 연 뒤 보드 받기가 실패한 그룹.
    package var failedBoards: Set<String>
    /// 프로필을 **열 때** 이미 60초보다 낡아 있던 보드(그 뒤 새로 받으면 빠진다) — 근무 줄 · 세 칸을 '불러오는 중'으로.
    package var staleAtOpenBoards: Set<String>
    /// 보드 받기가 떠 있는 그룹.
    package var fetchingBoards: Set<String>
    /// 이번 주 사람별 순위를 받아 둔 그룹 → 정렬된 줄.
    package var rankRows: [String: [GroupPersonRankRowState]]
    /// 그룹 → 주간 목표(시간).
    package var goalHours: [String: Int]
    /// 그룹 → 내 근무 보이기(나일 때만 쓴다).
    package var myShowWork: [String: Bool]
    /// 앱 캐릭터 표가 아는 그 사람의 캐릭터(`AppUserCharacterDirectory.characterID(for:)`).
    package var knownCharacterID: String?
    /// 메시지 쪽 명부가 그 사람을 집중 중이라 한다(`MessagesStore.isPeerFocused`).
    package var focusedElsewhere: Bool
    /// 내가 차단했나. nil = 모른다.
    package var blockedByMe: Bool?
    package var canReport: Bool
    /// 차단 · 차단 해제를 부를 메시지 스토어가 있다.
    package var canBlock: Bool

    package init(key: PersonProfileKey, isMe: Bool = false, selectedGroupID: String? = nil, myGroups: [GroupChipItem] = [],
                 loadedBoards: Set<String> = [], rows: [String: GroupProfileBoardRow] = [:], directoryTeamIDs: [String]? = nil,
                 directoryLoad: GroupProfileDirectoryLoad = .loaded, inDirectory: Bool = true, boardAge: [String: TimeInterval] = [:],
                 failedBoards: Set<String> = [], staleAtOpenBoards: Set<String> = [], fetchingBoards: Set<String> = [],
                 rankRows: [String: [GroupPersonRankRowState]] = [:], goalHours: [String: Int] = [:], myShowWork: [String: Bool] = [:],
                 knownCharacterID: String? = nil, focusedElsewhere: Bool = false, blockedByMe: Bool? = false,
                 canReport: Bool = true, canBlock: Bool = true) {
        self.key = key
        self.isMe = isMe
        self.selectedGroupID = selectedGroupID
        self.myGroups = myGroups
        self.loadedBoards = loadedBoards
        self.rows = rows
        self.directoryTeamIDs = directoryTeamIDs
        self.directoryLoad = directoryLoad
        self.inDirectory = inDirectory
        self.boardAge = boardAge
        self.failedBoards = failedBoards
        self.staleAtOpenBoards = staleAtOpenBoards
        self.fetchingBoards = fetchingBoards
        self.rankRows = rankRows
        self.goalHours = goalHours
        self.myShowWork = myShowWork
        self.knownCharacterID = knownCharacterID
        self.focusedElsewhere = focusedElsewhere
        self.blockedByMe = blockedByMe
        self.canReport = canReport
        self.canBlock = canBlock
    }
}

/// 판정 결과 — 화면은 이것만 그린다.
package struct GroupProfileState: Equatable, Sendable {
    package var kind: GroupProfileKind
    package var name: String
    /// 정지 · 차단 · 같은 그룹 아님이면 nil(입력에 사진 주소가 있어도).
    package var photoURL: URL?
    /// nil 이면 무대를 접고 얼굴만.
    package var characterID: String?
    package var mood: CharacterMood
    package var roleBadge: String?
    package var center: String?
    package var isFocused: Bool
    package var statusMessage: String?
    /// '이용 정지' · '차단한 사람' 같은 회색 꼬리표.
    package var mutedChip: String?
    package var work: GroupProfileWork?
    package var tileArea: GroupProfileTileArea
    package var openGroupID: String?
    package var openGroupName: String?
    /// 같이 있는 그룹(연 그룹이 맨 앞). 비면 그 줄이 없다.
    package var sharedGroups: [GroupChipItem]
    /// 받아 달라고 할 그룹(보드 · 이번 주 순위가 없다 · 보드가 60초보다 낡았다 — `groups.needs(.detail)`). 화면은 1분에 한 번까지만 부르고
    /// 받기가 떠 있으면 부르지 않는다.
    package var needsDetail: String?
    /// 디렉터리를 한 번 받아 달라(`NowStore.loadDirectory` — 같은 그룹인지 아직 못 가렸다).
    package var needsDirectory: Bool
    /// 받아 둔 값은 그리되 연 뒤 다시 받기가 실패했다 — 타일 아래 '불러오지 못했어요' + [다시 시도](자동으로 거듭 부르지 않는다).
    package var refreshFailed: GroupProfileRetry?
    package var actions: GroupProfileActions
}

package enum GroupProfileRules {
    /// 〔1.0.24 · 프로필 재검토 2차 R-4〕 장면 단계(SwiftUI `ScenePhase` 셋 — 순수 판정이 SwiftUI 없이 재도록).
    package enum SceneStep: Equatable, Sendable { case active, inactive, background }

    /// 프로필을 연 채 앱이 **뒤로 갔다가**(잠금 · 다른 앱) 돌아오면 그 시각을 '다시 연 시각'으로 준다. 알림 센터 · 제어 센터를 잠깐
    /// 내렸다 올리는 것(`.inactive` → `.active`)은 다시 연 것이 아니다 — nil.
    package static func reopenedAt(step: SceneStep, wasBackground: inout Bool, now: Date) -> Date? {
        switch step {
        case .background:
            wasBackground = true
            return nil
        case .active:
            guard wasBackground else { return nil }
            wasBackground = false
            return now
        case .inactive:
            return nil
        }
    }

    /// 연 그룹 고르기의 결과.
    package enum OpenGroup: Equatable, Sendable {
        /// 받아 둔 보드에 그 사람이 있다.
        case found(String)
        /// 그 그룹 보드를 아직 받지 않았다.
        case loading(String)
        /// 받아 둔 보드 · 받은 디렉터리 어디에도 겹치는 그룹이 없다.
        case outside
        /// 받아 둔 보드에는 없는데 디렉터리를 아직 못 받았다 — 같은 그룹인지 모른다(덧붙임 8: '같은 그룹 아님'으로 단정하지 않는다).
        case undecided
    }

    /// 연 그룹 보드가 이만큼 낡았으면 다시 받는다(덧붙임 2절). '열 때 낡음'(근무 줄 · 세 칸을 '불러오는 중')도 이 값이다.
    package static let boardRefreshAfter: TimeInterval = 60
    /// 열려 있는 동안의 1분 틱 여유 — 받기가 끝난 시각이 '받은 시각'이라, 틱에서 60초를 그대로 재면 갓 받은 보드가 59초쯤이라
    /// 한 틱을 건너뛰어 2분마다가 된다(안드로이드 3차 검토 F3). 50초가 넘었으면 그 틱에 받는다(응답 10초까지 1분마다).
    package static let boardRefreshSlack: TimeInterval = 10
    /// 다시 받기가 실패한 채 이만큼 지나면 근무 중인 사람을 끊김으로 본다(지금 탭 끊김 90초와 같은 값).
    package static let boardExpireAfter: TimeInterval = 90

    /// 낡은 보드 판정 — 연 뒤 다시 받기가 실패했고 받은 지 90초가 넘었다.
    package static func boardExpired(age: TimeInterval?, failed: Bool) -> Bool {
        failed && (age ?? 0) > boardExpireAfter
    }

    /// 같이 있는 그룹 = (디렉터리 teamIds ∪ 받아 둔 보드에서 그 사람이 있는 그룹) ∩ 내 그룹 — `items` 순서.
    /// 상대의 다른 그룹(내가 안 든 그룹)은 디렉터리에 있어도 나오지 않는다.
    package static func sharedGroupIDs(_ input: GroupProfileInput) -> [String] {
        let directory = Set(input.directoryTeamIDs ?? [])
        return input.myGroups.map(\.id).filter { directory.contains($0) || input.rows[$0] != nil }
    }

    /// 연 그룹 고르기(인계 2-2 (a)(b)(c)).
    /// 1. 첫 후보 — 입구가 준 그룹. 1:1 머리(입구 그룹 없음)는 고른 그룹이 겹치면 그것, 아니면 겹치는 첫 그룹.
    /// 2. 첫 후보 보드를 아직 안 받았으면 받는 중. 받았고 그 사람이 있으면 그 그룹.
    /// 3. 다시 고르기 — 받아 둔 보드 중 그 사람이 있는 내 그룹(`items` 순서) → 디렉터리 겹침 중 보드를 아직 안 받은 첫 그룹(받는 중).
    /// 4. 둘 다 없을 때만 '같은 그룹 아님'.
    package static func openGroup(_ input: GroupProfileInput) -> OpenGroup {
        let mine = input.myGroups.map(\.id)
        let first: String?
        if input.key.origin == .conversation || input.key.groupID == nil {
            let shared = sharedGroupIDs(input)
            first = input.selectedGroupID.flatMap { shared.contains($0) ? $0 : nil } ?? shared.first
        } else {
            first = input.key.groupID
        }
        if let first, mine.contains(first) {
            if !input.loadedBoards.contains(first) { return .loading(first) }
            if input.rows[first] != nil { return .found(first) }
        }
        if let id = mine.first(where: { input.rows[$0] != nil }) { return .found(id) }
        let directory = Set(input.directoryTeamIDs ?? [])
        if let id = mine.first(where: { directory.contains($0) && !input.loadedBoards.contains($0) }) { return .loading(id) }
        // 〔검토 꼭-2〕 그 사람이 없다고 본 보드(입구 그룹 · 디렉터리가 겹친다는 내 그룹)가 열 때 60초보다 낡았으면 한 번 다시 받는다 —
        // 그 사이 새로 들어온 그룹원을 '같은 그룹 아님'으로 굳히지 않는다. 받으면(받은 시각 > 연 시각) 낡음에서 빠져 고리가 없고,
        // 그래도 없으면 그때 '같은 그룹 아님'. 실패면 [다시 시도](저절로 거듭 부르지 않는다).
        let askers = ([first].compactMap { $0 } + mine.filter { directory.contains($0) }).filter { mine.contains($0) }
        if let id = askers.first(where: { input.staleAtOpenBoards.contains($0) }) { return .loading(id) }
        return input.directoryLoad == .loaded ? .outside : .undecided
    }

    /// 이번 주 순위 — 서버 등수(동점이면 같은 등수 · 없으면 줄 자리 + 1), "N명 중" = 줄 수. 그룹 화면 · 순위 탭과 같은 숫자(`displayRank`).
    /// 줄에 없으면 nil.
    package static func rank(of userID: String, in rows: [GroupPersonRankRowState]) -> (rank: Int, total: Int)? {
        guard let index = rows.firstIndex(where: { $0.id == userID }) else { return nil }
        return (rows[index].displayRank(index: index), rows.count)
    }

    /// 오늘 · 이번 주(초) — 셈 규칙 셋(섞어 쓰지 않는다).
    /// 1. 근무 칸이 보이고 · 끊김이 아니고 · `board.now` 가 있으면: 열린 몫을 뺀 닫힌 몫(`TeamMemberStatus(groupBoardMember:boardNow:)`)에
    ///    `NowTimeMath` 로 지금까지의 열린 몫을 더한다(`fetchedAt` = `board.now`). 지금 = `board.now` 면 서버 원값과 같고 그 뒤로 자란다.
    ///    받은 뒤 자정 · 주가 넘었으면 닫힌 몫은 0 으로 접힌다.
    /// 2. 끊김(`work.stale == true`): 보드 원값 그대로(보드로 만든 줄엔 마지막 신호 시각이 없어 NowTimeMath 가 끊긴 사람도 계속 키운다).
    /// 3. `board.now` 가 nil: 원값 그대로(변환이 열린 몫을 빼지 않았으니 다시 더하면 두 번 세진다).
    /// 4. 낡은 보드(`expired` — 연 뒤 다시 받기 실패 · 받은 지 90초 넘음): 끊김과 같게 원값 그대로.
    /// 근무 칸이 안 보이면 0(화면은 타일을 그리지 않는다).
    package static func workTotals(member: GroupBoardMember, boardNow: Date?, now: Date, isMe: Bool, expired: Bool = false) -> (today: Int, week: Int) {
        guard let work = member.work, work.isVisible else { return (0, 0) }
        let rawToday = max(0, work.todaySeconds ?? 0)
        let rawWeek = max(0, work.weekSeconds ?? 0)
        guard work.stale != true, !expired, let boardNow else { return (rawToday, rawWeek) }
        let status = TeamMemberStatus(groupBoardMember: member, boardNow: boardNow, isMe: isMe)
        return (NowTimeMath.todaySeconds(status, fetchedAt: boardNow, now: now),
                NowTimeMath.weekSeconds(status, fetchedAt: boardNow, now: now))
    }

    /// "근무 중 · 2시간 13분째"(시작 시각을 모르면 "근무 중"). 시작 1분 안은 "근무 중 · 방금 시작했어요"(덧붙임 6 — '0분째'가 아니다).
    package static func workingLine(since: Date?, now: Date) -> String {
        guard let since else { return GroupsText.profileWorkingPlain }
        let seconds = max(0, Int(now.timeIntervalSince(since)))
        guard seconds >= 60 else { return GroupsText.profileWorkingJustStarted }
        return GroupsText.profileWorking(GroupsRules.hoursMinutes(seconds))
    }

    package static func state(_ input: GroupProfileInput) -> GroupProfileState {
        let open = openGroup(input)
        let openID: String? = switch open {
        case .found(let id), .loading(let id): id
        case .outside, .undecided: nil
        }
        let row = openID.flatMap { input.rows[$0] }
        let anyRow = row ?? input.myGroups.lazy.compactMap { input.rows[$0.id] }.first
        let name = anyRow?.name ?? input.key.fallbackName
        let suspended = !input.isMe && input.rows.values.contains(where: \.suspended)

        var state = GroupProfileState(
            kind: .loading, name: name, photoURL: nil, characterID: input.knownCharacterID ?? anyRow?.character, mood: .plain,
            roleBadge: nil, center: nil, isFocused: false, statusMessage: nil, mutedChip: nil, work: nil, tileArea: .none,
            openGroupID: openID, openGroupName: openID.flatMap { id in input.myGroups.first { $0.id == id }?.name },
            sharedGroups: [], needsDetail: nil, needsDirectory: false, refreshFailed: nil, actions: GroupProfileActions()
        )
        // 받기 부탁 — 연 뒤 실패했으면(받기가 떠 있지 않으면) 어느 경우든 부르지 않고 [다시 시도]를 기다린다.
        // 받지 않은 보드는 한 번 · 받아 둔 보드는 순위가 없거나 60초보다 낡았을 때(화면이 1분 틱에만 부른다).
        let boardFailed = openID.map { input.failedBoards.contains($0) && !input.fetchingBoards.contains($0) } ?? false
        let staleAtOpen = openID.map { input.staleAtOpenBoards.contains($0) } ?? false
        switch open {
        case .loading(let id): state.needsDetail = boardFailed ? nil : id
        case .found(let id):
            let stale = (input.boardAge[id] ?? 0) > boardRefreshAfter - boardRefreshSlack
            state.needsDetail = !boardFailed && (input.rankRows[id] == nil || stale) ? id : nil
        case .undecided: state.needsDirectory = input.directoryLoad == .notRequested
        case .outside: break
        }
        let message: GroupProfileMessageButton = input.blockedByMe == nil ? .locked : .enabled
        // 덧붙임 3: 같은 그룹이 아니면(또는 아직 모르면) 서버가 보내기를 거절한다 — 단추는 1:1 머리(누르면 시트만 닫힘)에서만.
        let messageIfOutside: GroupProfileMessageButton = input.key.origin == .conversation ? message : .hidden

        if input.isMe {
            state.kind = .me
            state.photoURL = anyRow?.photoURL
            fillCard(&state, row: row, input: input)
            if case .loading = open { state.tileArea = boardFailed ? .failed(.board(openID ?? "")) : .loading }
            if let openID, input.myShowWork[openID] == false, row != nil {
                state.tileArea = .myRowHidden
            } else if staleAtOpen, let openID {
                hideStaleWork(&state, failed: boardFailed, groupID: openID)
            } else if boardFailed, row != nil, let openID {
                state.refreshFailed = .board(openID)
            }
            state.actions = GroupProfileActions(editMine: true)
            return state
        }
        if suspended {
            state.kind = .suspended
            state.mutedChip = GroupsText.suspendedMember
            state.needsDetail = nil
            state.needsDirectory = false
            // 내가 이미 차단한 사람이 정지됐으면 ⋯ = [차단 해제] — 프로필에서 풀 길을 남긴다(안드로이드와 같다 · 프로필 검토 R-3).
            state.actions = input.blockedByMe == true ? GroupProfileActions(unblock: input.canBlock) : GroupProfileActions(block: input.canBlock)
            return state
        }
        if input.blockedByMe == true {
            state.kind = .blockedByMe
            state.mutedChip = BlockReportText.blockedListTitle
            state.needsDetail = nil
            state.needsDirectory = false
            state.actions = GroupProfileActions(unblock: input.canBlock)
            return state
        }
        switch open {
        case .loading(let id):
            state.kind = .loading
            state.photoURL = anyRow?.photoURL
            state.tileArea = boardFailed ? .failed(.board(id)) : .loading
            state.sharedGroups = ordered(sharedGroupIDs(input), first: openID, input: input)
            state.actions = GroupProfileActions(message: message, block: input.canBlock)
            return state
        case .undecided:
            // 같은 그룹인지 아직 모른다 — 받는 중(연 뒤 실패면 실패 줄). 사진 · 근무 · 타일은 '같은 그룹 아님'처럼 비운다.
            state.kind = .loading
            state.tileArea = input.directoryLoad == .failed ? .failed(.directory) : .loading
            state.actions = GroupProfileActions(message: messageIfOutside, block: input.canBlock)
            return state
        case .outside:
            state.kind = .outsideGroup
            state.actions = GroupProfileActions(message: messageIfOutside, block: input.canBlock)
            return state
        case .found:
            break
        }
        state.photoURL = row?.photoURL
        fillCard(&state, row: row, input: input)
        state.isFocused = state.isFocused || input.focusedElsewhere
        state.sharedGroups = ordered(sharedGroupIDs(input), first: openID, input: input)
        let report = input.canReport
        state.actions = GroupProfileActions(message: message, report: report, block: input.canBlock, reportAndBlock: report && input.canBlock)
        if staleAtOpen, let openID, row?.workVisible == true {
            // 열 때 낡은 보드 — 새로 받기 전엔 근무 줄 · 세 칸을 그리지 않는다(근무 숨김인 사람은 그릴 근무가 없다).
            hideStaleWork(&state, failed: boardFailed, groupID: openID)
            state.kind = .loading
            return state
        }
        if boardFailed, let openID, row?.workVisible == true { state.refreshFailed = .board(openID) }
        switch state.work {
        case .working: state.kind = .working
        case .disconnected: state.kind = .disconnected
        case .resting: state.kind = .resting
        case nil:
            state.kind = .workHidden
            // 덧붙임 2: 보드는 차단 사이에도 상태 메시지를 싣는다 — 디렉터리에 있는 사람(서로 차단하지 않은 사람)일 때만 보인다.
            if !input.inDirectory || input.directoryLoad != .loaded { state.statusMessage = nil }
        }
        return state
    }

    /// 열 때 낡은 보드의 근무 줄 · 세 칸을 걷는다 — 받는 중이면 '불러오는 중', 연 뒤 실패면 실패 줄([다시 시도]).
    private static func hideStaleWork(_ state: inout GroupProfileState, failed: Bool, groupID: String) {
        state.work = nil
        state.mood = .plain
        state.tileArea = failed ? .failed(.board(groupID)) : .loading
    }

    /// 보드 줄로 꼬리표 · 상태 메시지 · 근무 한 줄 · 타일 · 표정을 채운다(나 · 보이는 남).
    private static func fillCard(_ state: inout GroupProfileState, row: GroupProfileBoardRow?, input: GroupProfileInput) {
        guard let row else { return }
        state.roleBadge = GroupsRules.roleBadge(row.role)
        state.center = row.center
        state.isFocused = row.focusMode
        state.statusMessage = StatusMessage.display(row.statusMessage)
        guard row.workVisible else {
            state.work = nil
            state.tileArea = .none
            state.mood = .plain
            return
        }
        if row.isWorking {
            state.work = row.stale ? .disconnected : .working(since: row.workingSince)
            state.mood = row.stale ? .lost : .working
        } else {
            state.work = .resting
            state.mood = .plain
        }
        var tiles = GroupProfileTiles(todaySeconds: row.todaySeconds, weekSeconds: row.weekSeconds)
        if let id = state.openGroupID {
            if let hours = input.goalHours[id], hours > 0 {
                let goal = TeamWeeklyGoal(workedSeconds: row.weekSeconds, goalSeconds: hours * 3600)
                tiles.goalProgress = goal.progress
                tiles.goalMet = goal.isComplete
            }
            if let rows = input.rankRows[id], let rank = rank(of: input.key.userID, in: rows) {
                tiles.rank = rank.rank
                tiles.rankTotal = rank.total
            }
        }
        state.tileArea = .tiles(tiles)
    }

    private static func ordered(_ ids: [String], first: String?, input: GroupProfileInput) -> [GroupChipItem] {
        let items = ids.compactMap { id in input.myGroups.first { $0.id == id } }
        guard let first, let index = items.firstIndex(where: { $0.id == first }) else { return items }
        var result = items
        result.insert(result.remove(at: index), at: 0)
        return result
    }
}

// MARK: - 스토어 → 입력

extension GroupProfileInput {
    /// 앱이 받아 둔 값으로 입력을 채운다(서버를 부르지 않는다). `messages` 가 nil 이면 차단 여부는 '모름'이다.
    /// `openedAt` = 프로필을 연 시각 — 그보다 앞선 받기 실패는 세지 않는다(덧붙임 7 · 8).
    @MainActor
    package static func make(key: PersonProfileKey, groups: GroupsStore, messages: MessagesStore?, characters: AppUserCharacterDirectory,
                             now: Date, openedAt: Date) -> GroupProfileInput {
        let myUserID = messages?.context.session.userID
        let isMe = key.isMe || (myUserID.map { !$0.isEmpty && $0 == key.userID } ?? false)
        var loaded: Set<String> = []
        var rows: [String: GroupProfileBoardRow] = [:]
        var rankRows: [String: [GroupPersonRankRowState]] = [:]
        var goals: [String: Int] = [:]
        var showWork: [String: Bool] = [:]
        var ages: [String: TimeInterval] = [:]
        var failed: Set<String> = []
        var staleAtOpen: Set<String> = []
        for item in groups.items {
            let board = groups.boards[item.id]
            if let failedAt = groups.boardFailedAt[item.id], failedAt >= openedAt { failed.insert(item.id) }
            if let board {
                loaded.insert(item.id)
                let fetchedAt = groups.boardFetchedAt[item.id]
                let age = fetchedAt.map { now.timeIntervalSince($0) }
                if let age { ages[item.id] = age }
                if let fetchedAt, openedAt.timeIntervalSince(fetchedAt) > GroupProfileRules.boardRefreshAfter { staleAtOpen.insert(item.id) }
                if let member = board.members?.first(where: { $0.userId == key.userID }) {
                    rows[item.id] = GroupProfileBoardRow(member: member, boardNow: board.now?.date, now: now, isMe: isMe,
                                                         knownCharacters: characters.knownIDs,
                                                         expired: GroupProfileRules.boardExpired(age: age, failed: failed.contains(item.id)))
                }
            }
            if groups.hasPersonRows(item.id, weeksAgo: 0) { rankRows[item.id] = groups.personRows(item.id, weeksAgo: 0) }
            if let hours = groups.home(item.id)?.weeklyGoalHours ?? board?.team?.weeklyGoalHours { goals[item.id] = hours }
            if let prefs = groups.home(item.id)?.prefs { showWork[item.id] = prefs.showWork }
        }
        let nowStore = messages?.context.links.now
        let directory = nowStore?.directory.first { $0.userId == key.userID }
        // 지금 탭 스토어가 없으면(받을 길이 없다) '받음 · 빈 목록'으로 본다 — 받는 중으로 영원히 남지 않게.
        let directoryLoad: GroupProfileDirectoryLoad = if let nowStore, !nowStore.hasLoadedDirectory {
            if nowStore.isLoadingDirectory { .loading }
            else if let failedAt = nowStore.directoryFailedAt, failedAt >= openedAt { .failed }
            else { .notRequested }
        } else { .loaded }
        var blocked: Bool?
        if let messages {
            if messages.isHiddenByBlock(key.userID) {
                blocked = true
            } else if messages.blocksLoaded {
                blocked = messages.blockedPeople.contains { $0.userID == key.userID }
            }
        }
        return GroupProfileInput(
            key: key, isMe: isMe, selectedGroupID: groups.selectedID, myGroups: groups.items, loadedBoards: loaded, rows: rows,
            directoryTeamIDs: directory?.teamIds, directoryLoad: directoryLoad, inDirectory: directory != nil,
            boardAge: ages, failedBoards: failed, staleAtOpenBoards: staleAtOpen, fetchingBoards: groups.boardFetching,
            rankRows: rankRows, goalHours: goals, myShowWork: showWork,
            knownCharacterID: characters.characterID(for: key.userID), focusedElsewhere: messages?.isPeerFocused(key.userID) ?? false,
            blockedByMe: blocked, canReport: groups.canReport, canBlock: messages != nil
        )
    }
}
