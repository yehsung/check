import CheckCore
import Foundation

// 홈 그룹 카드의 그룹 이름 = 그룹 고르기(12-01 대표 "그리고 이렇게 2중으로 나누지 말고 밑에 소마 라고 나외있는 부분이 그냥 그룹 선택창이
// 되게끔. 저거 클릭하면 그룹들 종류 뜨는 게 약간 팝업처럼 쫘르륵 뜨게끔. 해서 위에 쓸데없이 줄 하나 더 쓰는것좀 개선하자").
//
// 팀 카드 위 그룹 칩 줄(`GroupSwitcherBar` — 칩 · [대화방] · [+] · [설정])을 없앴다. 대신:
//  · 카드 첫 줄 그룹 이름 옆 ▾ — 누르면 카드 위로 목록이 아래로 펼쳐진다(`GroupPickerList`).
//  · 목록 = 내 그룹 전부(서버 `team_mine` 순서 · 이름만 · 지금 그룹 ✓) → 구분선 → '+ 그룹'(찾기 · 코드 · 만들기 허브).
//    그룹이 하나여도 같은 목록이다. 아이폰 1.0.22(`GroupsRules.pickerEntries` · 결정 #d_IfKcSmb5GTMo)와 같은 순서 · 같은 글자.
//  · 칩 줄 오른쪽 [대화방] · [설정] 단추는 카드 첫 줄 오른쪽('N명 근무중' 칩 뒤)으로 옮겼다. [+] 는 목록 맨 아래 '+ 그룹'.
//  · 그룹이 0개면(개인) 지금처럼 개인 카드 — 목록도 ▾ 도 없다(`showsGroupSwitcher` 가 거짓).

/// 목록 한 줄(순수 값 — 시험이 값만으로 묻는다).
struct GroupPickerEntry: Equatable, Identifiable, Sendable {
    let teamID: String
    var name: String
    var isSelected: Bool
    /// 기다리는 가입 요청 수(그룹장 · 부그룹장 — 지난 칩 줄의 배지를 그대로 옮겼다. 아이폰 목록에는 없다).
    var pendingRequests: Int
    /// 그룹 사진 주소(`team_mine.photo_path`, 꼴이 틀리면 nil — 0.4.3 그룹 사진 보기). nil 이면 첫 글자 네모.
    var photoURL: URL? = nil
    /// 그 그룹 대화방 안 읽은 수(맥 셋째 판 §4-3-3 1 — 다른 그룹 줄만. 고른 그룹은 머리 [대화방] 단추가 말한다).
    var chatUnread: Int = 0
    /// 방금 가입 요청이 승인됐다 — 줄 끝에 한 번 '들어왔어요'(§4-3-3 2).
    var joinedNow: Bool = false

    var id: String { teamID }
}

/// ▾ 목록 아래 칸의 한 줄 — 기다리는 가입 요청('기다리는 중 [거두기]') 또는 끝난 요청('들어가지 못했어요' 한 번).
struct GroupPickerWaitingEntry: Equatable, Identifiable, Sendable {
    let teamID: String
    var name: String
    var photoURL: URL? = nil
    /// 참 = 요청이 끝났다(들어가지 못했어요 · 단추 없음). 거짓 = 기다리는 중 · [거두기].
    var closed: Bool = false

    var id: String { teamID }
}

enum GroupPickerText {
    /// 맨 아래 줄(아이폰 `GroupsText.addGroupChip` 과 같은 글자).
    static let addGroup = "+ 그룹"
    static let addGroupHelp = "그룹 찾기 · 코드로 들어가기 · 만들기"
    /// 이름 단추 툴팁 · 보이스오버 힌트(아이폰 `GroupsText.pickerHint` 와 같은 말).
    static let pickerHint = "그룹 바꾸기"
    static let settingsHelp = "그룹 설정"
    /// 다른 그룹 줄 오른쪽 칸 — 그 그룹 설정(가입 요청)으로 간다.
    static func requests(_ count: Int) -> String { "요청 \(count) ›" }
    static func requestsHelp(_ count: Int) -> String { "가입 요청 \(count)개 보기" }
    static func chatHelp(_ count: Int) -> String { "안 읽은 글 \(count)개" }
    /// ▾ 옆 빨간 수의 말(다른 그룹에 기다리는 가입 요청).
    static func badgeHelp(_ count: Int) -> String { "다른 그룹 가입 요청 \(count)개" }
}

extension WorkTimerStore {
    /// 목록 줄들 — 내 그룹 전부(서버 순서 그대로), 지금 고른 그룹에 ✓. 문이 닫혀 있으면 빈 목록.
    var groupPickerEntries: [GroupPickerEntry] {
        guard showsGroupSwitcher else { return [] }
        let joined = Set(groupJoinOutcomes.filter(\.joined).map(\.teamID))
        return myGroups.map { group in
            let isSelected = group.teamId == selectedGroupID
            return GroupPickerEntry(
                teamID: group.teamId,
                name: group.name ?? "그룹",
                isSelected: isSelected,
                pendingRequests: isSelected ? 0 : pendingRequestBadge(for: group),
                photoURL: GroupPhoto.url(path: group.photoPath),
                // 고른 그룹의 새 글은 머리 [대화방] 단추가 말한다 — 목록에는 다른 그룹 것만(할 일이 있는 것만).
                chatUnread: isSelected || !showsGroupChat ? 0 : groupChatUnread(for: group.teamId),
                joinedNow: joined.contains(group.teamId)
            )
        }
    }

    /// ▾ 목록 아래 칸 — 기다리는 가입 요청(서버 순서) 뒤에 끝난 요청('들어가지 못했어요' 한 번). 둘째 판의 '2일'은 넣지 않는다.
    var groupPickerWaitingEntries: [GroupPickerWaitingEntry] {
        guard showsGroupSwitcher else { return [] }
        let waiting = outgoingJoinRequests.compactMap { request -> GroupPickerWaitingEntry? in
            guard let teamID = request.teamId else { return nil }
            return GroupPickerWaitingEntry(teamID: teamID, name: request.name ?? "그룹",
                                           photoURL: GroupPhoto.url(path: request.photoPath))
        }
        let closed = groupJoinOutcomes.filter { !$0.joined }.map {
            GroupPickerWaitingEntry(teamID: $0.teamID, name: $0.name, photoURL: GroupPhoto.url(path: $0.photoPath), closed: true)
        }
        return waiting + closed
    }

    /// ▾ 옆 빨간 수 — 다른 그룹에 기다리는 가입 요청의 합(할 일). 0 이면 없음.
    var groupPickerBadge: Int {
        groupPickerEntries.reduce(0) { $0 + $1.pendingRequests }
    }

    /// 목록이 보였다가 접혔다 — 그 안에서 한 번 말한 가입 결과를 지운다(들어왔어요 · 들어가지 못했어요 모두 목록에 있었다).
    func acknowledgePickerJoinOutcomes() {
        guard showsGroupSwitcher else { return }
        acknowledgeGroupJoinOutcomes(groupJoinOutcomes.map(\.teamID))
    }

    /// 다른 그룹 줄의 '요청 N ›' — 그 그룹을 고르고 그 그룹 설정(가입 요청 칸이 있는 곳)을 연다.
    func openGroupRequestsFromPicker(_ teamID: String) async {
        guard showsGroupSwitcher else { return }
        if teamID != selectedGroupID {
            guard await selectGroup(teamID) else { return }
        }
        openGroupPanel(.settings)
    }

    /// 목록에서 골랐다 — 지난 칩과 같은 길(`selectGroup`). 이미 고른 그룹이면 아무 일도 없다.
    func pickGroupFromPicker(_ teamID: String) async {
        guard showsGroupSwitcher, teamID != selectedGroupID else { return }
        await selectGroup(teamID)
    }

    /// 맨 아래 '+ 그룹' — 지난 칩 줄의 [+] 와 같은 허브(찾기 · 코드 · 만들기).
    func openGroupHubFromPicker() {
        openGroupPanel(.hub(.find))
    }
}
