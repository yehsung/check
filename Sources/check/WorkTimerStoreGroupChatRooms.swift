import CheckCore
import Foundation

// 콕 찌르기(메시지) 목록 맨 위 '그룹 대화방' 묶음(12-01 대표 "그리고 단체방도 콕/메세지 창으로 위치하게 해야되는거 아니야? 지금 위치 이상해.").
//
// 아이폰 1.0.20 메시지 탭 B안 ④(#d_JTKIs4okxaxt)와 같은 줄을 맥 콕 찌르기 목록 위에 세운다 — 1:1 대화를 여는 그 목록에서 단체방에도 들어간다.
//  · 줄: 그룹 그림(이름 첫 글자 둥근 네모) · 이름 · 인원 · (알림 끈 방은 빗금 종) · 마지막 글('이름: 미리보기', 내 글은 '나: …',
//    이모티콘은 '아잉이 기쁨') · 시각 · 안 읽은 수(알림 끈 방은 회색). 순서는 서버 `team_mine` 의 그룹 순서 그대로다(최근 글순으로
//    다시 세우지 않는다 — 아이폰 인계 HANDOFF-group-chat-placement-1201.md '정렬'. 바꾸려면 세 기기를 같이).
//  · [모두 읽음]은 1:1 · 찌르기와 함께 대화방도 읽음으로 둔다 · 레일 [콕 / 메시지] 점은 알림 켠 방의 안 읽은 글도 센다(아이폰 탭 배지와 같은 뜻).
//  · 누르면 그 그룹을 고르고(홈 카드도 그 그룹이 된다 — 맥 대화방은 고른 그룹의 방이다) 대화방을 연다. [뒤로]는 콕 찌르기 목록으로 돌아온다
//    (1:1 대화의 `messagePanelOrigin == .poke` 와 같은 규약).
//  · 데이터는 이미 받는 것만 쓴다: 내 그룹 목록(`team_mine`) + `team_chat_unread`(마지막 글 · 안 읽은 수 · muted). 서버 변경 없음.

/// 묶음 한 줄(순수 값 — 렌더 시험이 값만으로 그린다).
struct GroupChatRoomRow: Equatable, Identifiable, Sendable {
    let teamID: String
    var name: String
    var memberCount: Int
    /// '이름: 미리보기' · '나: 미리보기' · 미리보기. 글이 없으면 nil('아직 글이 없어요').
    var lastLine: String?
    var lastAt: Date?
    var unread: Int
    var muted: Bool
    /// 안 읽은 글 가운데 나를 부른 글이 있다(배지 앞 '@' — 방 알림을 꺼 둔 방에도 · 멘션 계약 §3).
    var callsMe: Bool = false
    /// 그룹 사진 주소(`team_mine.photo_path` → `GroupPhoto.url(path:)`, 꼴이 틀리면 nil — 0.4.3 그룹 사진 보기). nil 이면 첫 글자 네모.
    var photoURL: URL? = nil

    var id: String { teamID }
}

enum GroupChatRoomText {
    static let sectionTitle = "그룹 대화방"
    static func sectionCount(_ count: Int) -> String { "\(count)개" }
    static let empty = "아직 글이 없어요 · 첫 인사를 남겨 보세요"
    static let me = "나"
    static func memberCount(_ count: Int) -> String { "\(count)명" }
    static let mutedLabel = "알림 끔"
    static func openHelp(_ name: String) -> String { "\(name) 대화방 열기" }
    /// 머리 꺾쇠(셋째 판 4-4-6 ①).
    static let expandHelp = "대화방 펼치기"
    static let collapseHelp = "대화방 접기"
    static func collapsedValue(_ unread: Int) -> String { unread > 0 ? "접힘, 안 읽은 글 \(unread)개" : "접힘" }
}

enum GroupChatRoomRules {
    /// 마지막 글 한 줄 — 이모티콘은 '아잉이 기쁨'(1:1 미리보기 · 서버 푸시와 같은 글자), 내 글은 '나: …'.
    static func lastLine(_ last: GroupChatLastMessage?, isMine: Bool) -> String? {
        guard let last, let raw = last.preview else { return nil }
        let preview = AingStickerText.preview(for: raw)
        guard !preview.isEmpty else { return nil }
        if isMine { return "\(GroupChatRoomText.me): \(preview)" }
        return last.fromDisplayName.map { "\($0): \(preview)" } ?? preview
    }

}

extension WorkTimerStore {
    /// 묶음이 서는가 — 대화방 문이 열렸고 든 그룹이 하나라도 있다(켜는 날 전 · 개인 · legacy 는 지금 그림 그대로).
    var showsGroupChatRooms: Bool {
        showsGroupChat && !myGroups.isEmpty
    }

    /// 묶음 줄들(서버 `team_mine` 순서 그대로). 문이 닫혀 있으면 빈 목록.
    var groupChatRoomRows: [GroupChatRoomRow] {
        guard showsGroupChatRooms else { return [] }
        return myGroups.map { group -> GroupChatRoomRow in
            let last = groupChat.last[group.teamId]
            let prefs = groupPrefs(for: group.teamId)
            let muted = prefs?.chatMuted == true || prefs?.notifyMuted == true || groupChat.serverMutedTeamIDs.contains(group.teamId)
            return GroupChatRoomRow(
                teamID: group.teamId,
                name: group.name ?? "",
                memberCount: max(0, group.memberCount ?? 0),
                lastLine: GroupChatRoomRules.lastLine(last, isMine: last.map(isMyGroupChatLast) ?? false),
                lastAt: last?.createdAt?.date,
                unread: groupChatUnread(for: group.teamId),
                muted: muted,
                callsMe: groupChatCallsMe(teamID: group.teamId),
                photoURL: GroupPhoto.url(path: group.photoPath)
            )
        }
    }

    /// 알림을 켠 방에 안 읽은 글이 있는가 — 레일 [콕 / 메시지] 점(1:1 안 읽음과 함께). 알림 끈 방은 세지 않는다.
    var hasUnreadGroupChatRooms: Bool {
        groupChatRoomRows.contains { $0.unread > 0 && !$0.muted }
    }

    /// [모두 읽음]의 대화방 몫 — 안 읽은 글이 있고 마지막 글 id 를 아는 방마다 읽음 커서를 그 글까지 옮긴다(방 첫 쪽을 읽은 것과 같은 일).
    /// 마지막 글을 아직 못 받은 방(`team_chat_unread` 전)은 건드리지 않는다. 같은 자리는 두 번 보내지 않는다.
    func markAllGroupChatRoomsRead() {
        guard showsGroupChatRooms else { return }
        for group in myGroups {
            let teamID = group.teamId
            guard groupChatUnread(for: teamID) > 0, let newest = groupChat.last[teamID]?.messageId else { continue }
            groupChat.unread[teamID] = 0
            groupChat.mentionsUnread[teamID] = 0
            noteGroupChatReadForBubbles(teamID: teamID, upTo: newest)
            guard (groupChat.markedReadUpTo[teamID] ?? 0) < newest else { continue }
            groupChat.markedReadUpTo[teamID] = newest
            let sessionGen = sessionGeneration
            Task { @MainActor in
                guard sessionGen == sessionGeneration else { return }
                _ = try? await withSessionRetry { activeSession in
                    try await service.markGroupChatRead(accessToken: activeSession.accessToken, teamID: teamID, upTo: newest)
                }
            }
        }
    }

    /// 묶음 줄을 눌렀다 — 그 그룹을 고르고 대화방을 연다. [뒤로]는 콕 찌르기 목록으로(`backFromGroupPanel`).
    func openGroupChatFromPoke(teamID: String) async {
        guard showsGroupChatRooms, myGroups.contains(where: { $0.teamId == teamID }) else { return }
        if currentTeamID != teamID {
            guard await selectGroup(teamID), currentTeamID == teamID else { return }
        }
        guard showsGroupChat else { return }
        openGroupPanel(.chat)
        guard isGroupPanelVisible, groupState.panelPage == .chat else { return }
        groupChat.returnsToPoke = true
    }

    /// 그룹 화면 [뒤로]. 콕 찌르기 목록에서 연 대화방이면 그 목록으로 돌아간다 — 아니면 지금처럼 홈으로.
    func backFromGroupPanel() {
        let toPoke = groupChat.returnsToPoke && groupState.panelPage == .chat
        closeGroupPanel()
        guard toPoke else { return }
        // `togglePokePanel()` 이 아니라 직접 세운다(1:1 대화 [뒤로]와 같은 까닭 — 토글은 열린 판정에 따라 닫을 수 있다).
        isPokePanelVisible = true
        loadPokeDirectory()
    }
}
