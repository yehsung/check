import CheckCore
import Foundation

// MARK: - 사람 프로필 카드(맥 팝업 안 덮개) — 순수 규칙 한 곳 (2026-12-05)
//
// 대표 "그리고 이거 프로필 화면좀 만들자. 모바일에서 특히 그룹 목록에서 사람 클릭하면 아무것도 안뜨는게 이상해. 그 프로필에 상대방
// 정보같은거 몇개 띄어주고 메세지 보내기 버튼도 있고 이런식이면 좋을듯. 맥에서도 적용해야할진 고민이야…"(12-05) ·
// 맥 결재 #d_ORa7uVpFoKEK "팝업 안에서 보던 화면 위에 카드 덮기" · 범위 #d_8dQ72Rrka7eq(메시지 · 콕 · 신고/차단, 대결 신청 없음) ·
// 맥 0.4.3 묶음 #d_uj2p9gbCAn9B. 인계 `.claude/profile-1205/handoff-mac.md`.
//
// 이 파일은 **값만** 다룬다(스토어 · 화면을 모른다). 스토어(`WorkTimerStorePersonProfile`)가 사실을 모아 넘기고, 카드
// (`CheckPersonProfileCard`)가 결과를 그린다. 서버는 바꾸지 않는다 — 새 RPC 없음, 보이는 범위 그대로.

/// [메시지 보내기] 뒤 대화의 [뒤로]가 돌아갈 곳(카드를 연 화면).
enum PersonProfileReturn: Equatable, Sendable {
    case home
    case poke
    /// 그룹 설정(명단) · 그룹 대화방. 연 순간의 고른 그룹과 '콕 목록에서 연 방' 표시를 함께 담는다 —
    /// 대화를 열면 `closeGroupPanel()` 이 화면 · 방 · 표시를 모두 지우기 때문이다.
    case group(GroupPanelPage, teamID: String?, returnsToPoke: Bool)
}

/// 카드를 연 자리(카드가 서는 화면). 1:1 머리에서 연 카드의 [메시지 보내기]는 카드만 닫는다.
enum PersonProfileAnchor: Equatable, Sendable {
    case screen(PersonProfileReturn)
    case messageHeader(peerID: String)
}

/// 누른 자리가 이미 아는 얼굴 — 보드 · 목록에 그 사람이 없을 때(다른 그룹 대화방 줄 · 첫 대화 상대) 이름 · 사진 · 캐릭터를 잃지 않게.
struct PersonProfileSeed: Equatable, Sendable {
    var name: String?
    var avatarURL: URL?
    var character: String?

    init(name: String? = nil, avatarURL: URL? = nil, character: String? = nil) {
        self.name = name
        self.avatarURL = avatarURL
        self.character = character
    }
}

/// 지금 팝업 본문에 무엇이 보이는가. 카드는 연 순간의 열쇠와 지금 열쇠가 같을 때만 선다(레일 · 말풍선 도착 · 그룹 바꾸기가 한 곳에서 닫는다).
enum PersonProfileScreen: Equatable, Sendable {
    case home
    case poke
    /// 콕 · 대화 · 그룹 밖의 하위 패널(리그 · 토큰 · 기록 · 미션 · 상점 …). 사람을 누르는 자리가 없다.
    case other
    case group(GroupPanelPage)
    case message(peerID: String)
}

struct PersonProfileScreenKey: Equatable, Sendable {
    let screen: PersonProfileScreen
    /// 고른 그룹(`currentTeamID`). 그룹을 바꾸면 보드가 비므로 카드도 닫는다(인계 6-11).
    let teamID: String?
}

/// 카드 모양(인계 5절 — 위에서부터 먼저 맞는 것). 탈퇴한 사람은 카드를 열지 않으므로 여기 없다.
enum PersonProfileShape: Equatable, Sendable {
    /// 나 — [내 프로필 고치기]. 콕 · ··· 없음.
    case me
    /// 내가 차단한 사람 — 이름 · 캐릭터 + '차단한 사람'. ··· 는 [차단 해제] 하나.
    case blocked
    /// 정지된 그룹원(기준 그룹 보드가 말할 때만) — 이름 · 캐릭터 + '이용 정지'. ··· 는 [차단] 하나.
    case suspended
    /// 같은 그룹인지 아직 모른다(목록 전 · 옛 서버 · 그룹 모드 아님). **'아님'으로 접지 않는다** — 아는 것만 그린다.
    case unknown
    /// 같은 그룹이 아니다(서버가 별명 · 캐릭터만 준다). ··· 는 [차단] 하나(신고는 서버가 invalid).
    case notPeer
    /// 같은 그룹 사람.
    case peer
}

/// ··· 팝업 항목(프로필 전용 — `BlockReportMenuItem` 에 칸을 더하면 1:1 머리 · 오목의 ··· 도 같은 칸을 얻는다).
enum PersonProfileMenuEntry: Equatable, Sendable {
    /// 신고 ▸ 사유 넷(고른 순간 보낸다 — 대화방 글 신고와 같은 관례).
    case report
    /// 신고하고 차단 ▸ 사유 넷(신고가 ok 일 때만 차단 확인 시트로 넘어간다).
    case reportAndBlock
    case block
    case unblock
}

/// 콕 단추 모양. 쿨타임(초)은 화면의 시계 잎(`MenuClockLeaf`)이 따로 본다.
enum PersonProfilePokeState: Equatable, Sendable {
    /// 그리지 않는다(나 · 차단 · 정지 · 같은 그룹 아님 · 새로 받은 목록에 그 사람이 없음).
    case hidden
    /// 카드를 열며 목록을 새로 받는 중 — 낡은 근무 · 집중 값으로 잠그거나 열지 않는다.
    case loading
    /// 흐리게(사유는 툴팁) — 콕 목록 행과 같은 사유 · 같은 문장.
    case blocked(String)
    case ready
}

/// 이 카드가 연 순간 부른 사람 목록(`app_user_directory`) 받기의 결과(덧붙임 M-4). 앞서 실패한 적이 있어도 이 카드의 받기만 센다.
enum PersonProfileDirectoryOutcome: Equatable, Sendable {
    case loading
    case ok
    case failed
}

/// 근무 칸(근무 줄 · 타일 셋) 자리에 무엇을 그리는가(덧붙임 M-3 — 받는 중 · 실패를 '근무 숨김'과 갈라 그린다).
enum PersonProfileWorkState: Equatable, Sendable {
    /// 받았고 근무가 보인다.
    case shown
    /// 그리지 않는다(근무 숨김 · 근무 칸이 없는 모양 · 기준 그룹을 모름).
    case hidden
    /// 기준 보드(또는 같은 그룹 판정에 쓸 목록)가 아직 없다 — '불러오는 중…' 한 줄.
    case loading
    /// 이 카드가 부른 받기가 실패했다 — '프로필을 불러오지 못했어요' + [다시 시도].
    case failed
}

/// 이번 주 순위 타일 값.
struct PersonProfileRank: Equatable, Sendable {
    let rank: Int
    let of: Int
}

/// 근무 줄 하나(시계가 정한다).
enum PersonProfileWorkLine: Equatable, Sendable {
    case working(seconds: Int)
    case resting
    case stale
}

/// 근무 줄 · 타일 셋에 들어가는 값(시계가 정한다 — `MenuClockLeaf` 안에서만 센다).
struct PersonProfileWork: Equatable, Sendable {
    let line: PersonProfileWorkLine
    let todaySeconds: Int
    let weekSeconds: Int
    /// 이번 주 목표 진행(0~1). 목표를 모르면 nil(막대를 그리지 않는다).
    let goalFraction: Double?
}

enum PersonProfileCopy {
    static let sendMessage = "메시지 보내기"
    static let poke = "콕 찌르기"
    static let editMyProfile = "내 프로필 고치기"
    static let close = "닫기"
    static let blockedPerson = "차단한 사람"
    static let suspended = "이용 정지"
    /// 1:1 머리의 집중 칩과 같은 글자(`MessagePeerFocusChip` 은 화면 타입이라 메인 액터에서 읽는다).
    @MainActor static var focus: String { MessagePeerFocusChip.text }
    static let resting = "쉬는 중"
    static let stale = "연결 끊김"
    static let today = "오늘"
    static let week = "이번 주"
    static let rank = "이번 주 순위"
    static let rankUnknown = "—"
    static let sharedGroups = "같이 있는 그룹"
    static let loading = "불러오는 중…"
    /// 받기 실패 줄 · 단추(두 폰과 같은 글 — 덧붙임 M-3).
    static let loadFailed = "프로필을 불러오지 못했어요"
    static let retry = "다시 시도"
    /// 근무 시작 1분 안(두 폰과 같은 글 — 덧붙임 M-6). 타일의 '0분'은 그대로 둔다.
    static let justStarted = "근무 중 · 방금 시작했어요"
    static let pokeCooldown = "잠시 후 다시 찌를 수 있어요"
    static let report = "신고"
    static let reportAndBlock = "신고하고 차단"
    static let block = "차단"
    static let unblock = BlockReportText.unblockAction
    static let cancel = "취소"
    static let more = BlockReportText.menuAccessibilityLabel

    static func working(_ seconds: Int) -> String {
        seconds < 60 ? justStarted : "근무 중 · \(PersonProfileRules.hoursMinutes(seconds))째"
    }
    static func rankValue(_ rank: Int) -> String { "\(rank)위" }
    static func rankOf(_ count: Int) -> String { "\(count)명 중" }
    static func basis(_ groupName: String) -> String { "\(groupName) 기준" }
    static func openProfile(_ name: String) -> String { "\(name) 프로필" }
    /// 설정 [차단한 사람] 줄과 같은 글(12-06 검토 — '님 차단을' / '님의 차단을'이 갈렸다).
    static func unblockQuestion(_ name: String) -> String { BlockReportText.unblockConfirmTitle(name) }
    static let unblockQuestionDetail = BlockReportText.unblockConfirmMessage
    /// 해제 요청이 날아가는 동안(설정 줄의 단추 글과 같다).
    static let unblocking = "푸는 중…"
    static func moreGroups(_ count: Int) -> String { "+\(count)" }
}

enum PersonProfileRules {
    // MARK: 모양(인계 5절)

    /// 모양을 고르는 데 쓰는 사실들. 스토어가 모아 넘긴다.
    struct Facts: Equatable, Sendable {
        var isMe = false
        /// 바로 숨긴 사람(`blockHiddenPeerIDs`) 또는 차단 목록(`list_blocks`)에 있다.
        var isBlocked = false
        /// 기준 그룹 보드(고른 그룹이면 명단)에 그 사람 줄이 있다 — 같은 그룹이 **확정**된다.
        var onBasisBoard = false
        /// 그 보드 줄이 정지된 남이다.
        var suspended = false
        /// 1:1 서버 칸이 '보낼 수 없음'(`can_send == false`)이라 말한다. 보드에 있으면 보드가 이긴다.
        var readOnlyPeer = false
        /// 이 카드가 연 순간 부른 목록(`app_user_directory`) 받기가 **성공**했다(실패 · 받는 중이면 거짓 — 덧붙임 M-4).
        var directoryOK = false
        /// 그룹 모드다(legacy 는 `team_ids` 를 빈 배열로 준다 — 모름).
        var groupMode = false
        /// 새로 받은 목록에 그 사람이 있다(그룹 모드의 목록 = 나와 같은 그룹 ∧ 차단 아님 ∧ 받는 사람 정지 아님 — `reach__peers`).
        var inDirectory = false
    }

    static func shape(_ facts: Facts) -> PersonProfileShape {
        if facts.isMe { return .me }
        if facts.isBlocked { return .blocked }
        if facts.onBasisBoard { return facts.suspended ? .suspended : .peer }
        if facts.readOnlyPeer { return .notPeer }
        // 목록 받기가 **성공**했을 때만 '아님'을 말한다 — 받는 중 · 실패면 모름(덧붙임 M-4).
        guard facts.directoryOK, facts.groupMode else { return .unknown }
        // 그룹 모드의 목록은 같은 그룹 사람만 준다 — 목록에 있으면 같은 그룹이다(내 그룹 목록이 낡아 겹침이 비어도 — 덧붙임 M-7).
        return facts.inDirectory ? .peer : .notPeer
    }

    /// 근무 줄 · 타일 셋을 그리는 모양인가(근무 숨김 · 보드 값 없음은 부르는 쪽이 따로 본다).
    static func showsWork(_ shape: PersonProfileShape) -> Bool {
        shape == .me || shape == .peer
    }

    /// [메시지 보내기]를 그리는가. 차단 · 정지는 서버가 보내기를 막는다. 같은 그룹이 아닌 사람은 1:1 머리에서 연 카드에만 둔다
    /// (이미 그 대화라 누르면 카드만 닫힌다 — 두 폰 규칙 3, 덧붙임 M-7).
    static func showsMessage(_ shape: PersonProfileShape, anchor: PersonProfileAnchor) -> Bool {
        switch shape {
        case .peer, .unknown: return true
        case .notPeer:
            if case .messageHeader = anchor { return true }
            return false
        case .me, .blocked, .suspended: return false
        }
    }

    /// 상태 메시지를 보이는가(두 폰 규칙 2, 덧붙임 M-5). 근무를 숨긴 남은 **이 카드가 받은 목록에 있을 때만** 보인다 —
    /// 보드는 차단을 보지 않고 상태 메시지를 싣는다(나를 차단한 사람의 글이 처음 보이게 된다). 목록은 차단 사이를 양쪽에서 뺀다.
    static func showsStatusMessage(isMe: Bool, workHidden: Bool, inFreshDirectory: Bool) -> Bool {
        isMe || !workHidden || inFreshDirectory
    }

    /// 근무 칸 자리(덧붙임 M-3). `workAvailable` = 근무 값의 원천이 섰다. `basisKnown` = 기준 그룹을 안다.
    /// `basisFailed` = 이 카드가 부른 다른 그룹 보드 받기가 실패했고 받은 보드가 없다.
    /// `refreshing`: 카드를 열 때 기준 보드가 60초보다 오래돼 새로 받는 중이다 — 받기가 끝날 때까지 낡은 값을 한 번도 보이지 않는다
    /// (세 기기 표준 · 12-05 밤 — 안드로이드 2차 검토). 열려 있는 동안의 다시 받기는 이 깃발을 세우지 않는다(값을 그대로 둬 깜박이지 않게).
    /// `basisBoardPresent`: 기준 그룹 보드가 와 있다. 와 있는데 근무 값이 없으면(그 사람 줄이 없다 — 그 그룹을 나갔다) 근무 칸을 뺀다.
    /// '불러오는 중'은 보드가 아직 안 왔을 때만이다 — 오지 않을 줄을 기다리며 카드를 닫을 때까지 멈춰 있지 않게(12-06 검토 H-2).
    static func workState(shape: PersonProfileShape, groupMode: Bool, workAvailable: Bool, workHidden: Bool,
                          basisKnown: Bool, basisFailed: Bool, directory: PersonProfileDirectoryOutcome,
                          refreshing: Bool = false, basisBoardPresent: Bool = false) -> PersonProfileWorkState {
        switch shape {
        case .me, .peer:
            if refreshing { return .loading }
            if workAvailable { return .shown }
            if workHidden { return .hidden }
            if basisFailed { return .failed }
            if !basisKnown {
                switch directory {
                case .loading: return groupMode ? .loading : .hidden
                case .failed: return .failed
                case .ok: return .hidden
                }
            }
            return basisBoardPresent ? .hidden : .loading
        case .unknown:
            guard groupMode else { return .hidden }
            switch directory {
            case .loading: return .loading
            case .failed: return .failed
            case .ok: return .hidden
            }
        case .blocked, .suspended, .notPeer:
            return .hidden
        }
    }

    // MARK: 같이 있는 그룹 · 기준 그룹(인계 2-1 · 2-2)

    /// 같이 있는 그룹 id(내 그룹 순서). nil = 모름(줄째 뺀다).
    /// - 내 카드: 내 그룹 전부.
    /// - 남: 목록의 `team_ids`(알 때) ∪ 그 사람이 있는 보드의 그룹 → 내 그룹과 겹친 것만.
    static func sharedGroupIDs(isMe: Bool, directoryTeamIDs: [String]?, directoryKnown: Bool,
                               boardTeamIDs: Set<String>, myGroupOrder: [String]) -> [String]? {
        if isMe { return myGroupOrder.isEmpty ? nil : myGroupOrder }
        var ids = boardTeamIDs
        if directoryKnown, let fromDirectory = directoryTeamIDs {
            ids.formUnion(fromDirectory)
        } else if boardTeamIDs.isEmpty {
            return nil
        }
        let ordered = myGroupOrder.filter(ids.contains)
        return ordered.isEmpty ? nil : ordered
    }

    /// 역할 · 근무 · 순위를 세는 그룹. 홈에서 연 카드는 고른 그룹(홈 줄은 늘 고른 그룹 명단이다). 그룹 화면(명단 · 대화방) · 콕 목록 ·
    /// 1:1 머리는 고른 그룹이 그 사람과 겹치면 그것, 아니면 겹치는 첫 그룹(내 그룹 순서) — 대화방 옛 글에는 이 그룹을 나간 사람도 있다
    /// (12-06 검토 H-2). 모르면 nil(목록이 오면 다시 고른다).
    static func basisTeamID(anchor: PersonProfileAnchor, isMe: Bool, currentTeamID: String?,
                            onCurrentRoster: Bool, sharedOrdered: [String]?) -> String? {
        if isMe { return currentTeamID }
        switch anchor {
        case .screen(.home):
            return currentTeamID
        case .screen(.group), .screen(.poke), .messageHeader:
            if let current = currentTeamID, onCurrentRoster || sharedOrdered?.contains(current) == true { return current }
            return sharedOrdered?.first
        }
    }

    // MARK: 시간(인계 2-4) — 폰 `NowTimeMath.todaySeconds` 와 같은 식

    /// 오늘(KST) 근무 초. 닫힌 몫은 받은 시각이 오늘일 때만 쓴다(받은 뒤 자정이 지났으면 어제 몫). 열린 몫은 오늘 0시부터,
    /// 끝은 `openEnd`(신호가 끊긴 줄은 보드 시각 · 마지막 신호)와 지금 중 이른 쪽이다.
    static func todaySeconds(closedToday: Int, fetchedAt: Date?, openSince: Date?, openEnd: Date?, now: Date) -> Int {
        windowSeconds(closed: closedToday, fetchedAt: fetchedAt, openSince: openSince, openEnd: openEnd, now: now,
                      windowStart: TeamWeeklyGoal.koreanDayStart)
    }

    /// 이번 주(KST 월요일부터) 근무 초 — 다른 그룹 보드 줄에 쓴다(고른 그룹은 홈 줄과 같은 `displayWeeklySeconds`).
    static func weekSeconds(closedWeek: Int, fetchedAt: Date?, openSince: Date?, openEnd: Date?, now: Date) -> Int {
        windowSeconds(closed: closedWeek, fetchedAt: fetchedAt, openSince: openSince, openEnd: openEnd, now: now,
                      windowStart: TeamWeeklyGoal.koreanWeekStart)
    }

    private static func windowSeconds(closed: Int, fetchedAt: Date?, openSince: Date?, openEnd: Date?, now: Date,
                                      windowStart: (Date) -> Date) -> Int {
        let start = windowStart(now)
        let sameWindow = fetchedAt.map { windowStart($0) == start } ?? true
        let closedPart = sameWindow ? max(0, closed) : 0
        guard let since = openSince else { return closedPart }
        let end = min(now, openEnd ?? now)
        return closedPart + max(0, Int(end.timeIntervalSince(max(since, start))))
    }

    /// 폰 `GroupsRules.hoursMinutes` 와 같은 글: `5시간 40분` · `45분` · `3시간`.
    static func hoursMinutes(_ seconds: Int) -> String {
        let minutes = max(0, seconds) / 60
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest)분" }
        return rest == 0 ? "\(hours)시간" : "\(hours)시간 \(rest)분"
    }

    // MARK: 순위(인계 2-3)

    /// 그 사람의 이번 주 순위. 서버 `rank()`(동점 같은 등수, 없으면 차례) · 'N명 중' = 줄 수(보이기를 켠 그룹원 수).
    /// 줄에 없으면(보이기 끔) · 응답이 없으면 nil(타일에 '—').
    static func rank(rows: [PersonRankRow]?, userID: String) -> PersonProfileRank? {
        guard let rows, let index = rows.firstIndex(where: { $0.person.userId == userID }) else { return nil }
        return PersonProfileRank(rank: rows[index].rank ?? index + 1, of: rows.count)
    }

    // MARK: 단추 · 메뉴(인계 4절)

    static func menuEntries(_ shape: PersonProfileShape, reportsAllowed: Bool) -> [PersonProfileMenuEntry] {
        switch shape {
        case .me: return []
        case .blocked: return [.unblock]
        case .suspended, .notPeer: return [.block]
        case .peer, .unknown: return reportsAllowed ? [.report, .reportAndBlock, .block] : [.block]
        }
    }

    /// 콕 단추. 사유는 콕 목록 행과 **같은 함수**(`PokeDirectoryRowView.pokeBlockedReason`)다 — 화면과 스토어가 같은 사유를 말한다.
    @MainActor
    static func pokeState(_ shape: PersonProfileShape, directory: PersonProfileDirectoryOutcome, entry: PokeDirectoryEntry?,
                          canPoke: Bool, isMyselfFocused: Bool) -> PersonProfilePokeState {
        guard shape == .peer || shape == .unknown else { return .hidden }
        // 받는 중이면 낡은 근무 · 집중 값으로 잠그거나 열지 않는다. 실패면 앞 목록 값으로 그린다(콕은 서버가 최종 판정한다).
        guard directory != .loading else { return .loading }
        guard let entry else { return .hidden }
        if let reason = PokeDirectoryRowView.pokeBlockedReason(canPoke: canPoke, isMyselfFocused: isMyselfFocused, entry: entry) {
            return .blocked(reason)
        }
        return .ready
    }
}
