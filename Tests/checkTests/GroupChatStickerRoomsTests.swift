import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 12-01 그룹 대화방 추가 둘(총괄 전달):
//  ① 아잉이 이모티콘 — 대표 결재 #d_BsLT4asPOLPq "아이폰부터 먼저 넣기" · 메모 "그리고 나머지도 빨리 다 넣어".
//     1:1 과 같은 전선(본문 = 토큰) · 같은 여섯 칸 · 같은 그림 판정. 서버 변경 없음.
//  ② 대화방 위치 — 대표 "그리고 단체방도 콕/메세지 창으로 위치하게 해야되는거 아니야? 지금 위치 이상해."
//     콕 찌르기 목록 맨 위 '그룹 대화방' 묶음(아이폰 메시지 탭 맨 위 묶음과 같은 줄) · 누르면 그 방 · [뒤로]는 그 목록.
//  렌더 한 장(CHECK_GROUP_RENDER_DIR 가 있으면 ui4-chat-sticker-rooms.png — 창은 안 띄운다).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply

@MainActor private func chatStore(_ host: String, bootstrap: AppBootstrap? = G2.boot(), function: String = #function,
                                  handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
}

private func last(_ id: Int, from name: String?, preview: String, at: String, mine: Bool? = nil) -> GroupChatLastMessage {
    let nameJSON = name.map { "\"\($0)\"" } ?? "null"
    let mineJSON = mine.map { $0 ? "true" : "false" } ?? "null"
    return F.decode(GroupChatLastMessage.self,
                    #"{"message_id":\#(id),"from_display_name":\#(nameJSON),"preview":"\#(preview)","created_at":"\#(at)","from_user_id":null,"mine":\#(mineJSON)}"#)
}

private func muted(_ row: String) -> String {
    row.replacingOccurrences(of: #""chat_muted":false"#, with: #""chat_muted":true"#)
}

// MARK: - ① 이모티콘

@Suite("그룹 대화방 — 아잉이 이모티콘", .serialized)
@MainActor
struct GroupChatStickerTests {
    @Test("이모티콘을 고르면 본문 = 토큰으로 team_chat_send(1:1 과 같은 전선) · 쓰던 글은 그대로 · 여섯 칸은 접힌다")
    func sendsTokenAndKeepsDraft() async throws {
        let host = "group-chat-sticker-send"
        let store = chatStore(host) { call, _ in
            switch call.rpc {
            case "team_chat_send": return Reply(body: #"{"status":"ok","message_id":301}"#)
            case "team_chat_page": return Reply(body: G2.page([G2.message(301, from: F.me, name: "예성", body: "[아잉:하트]")]))
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.groupChat.teamID = F.teamA
        store.groupChat.draft = "쓰던 글"
        #expect(store.showsGroupChatStickerButton && store.canSendGroupChatStickerNow)

        store.toggleGroupChatStickerGrid()
        #expect(store.groupChatStickerGridShown)
        #expect(store.pickGroupChatSticker(.heart))
        #expect(!store.groupChat.stickerGridOpen, "보냈는데 여섯 칸이 남았다")
        // 고른 그 순간 떠난 보내기가 끝나길 기다린다(최대 3초).
        for _ in 0..<60 where !GroupStoreStubProtocol.rpcs(host: host).contains("team_chat_send") {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        for _ in 0..<60 where store.groupChat.sending { try await Task.sleep(nanoseconds: 50_000_000) }
        let sends = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_send" }
        #expect(sends.count == 1)
        #expect(sends.first?.json["p_body"] as? String == "[아잉:하트]")
        #expect(sends.first?.json["p_team_id"] as? String == F.teamA)
        #expect(store.groupChat.draft == "쓰던 글", "이모티콘이 쓰던 글을 지웠다")
        #expect(AingSticker.allCases.map(\.token).contains(sends.first?.json["p_body"] as? String ?? ""))
    }

    @Test("보내는 중이면 칸을 골라도 안 나가고 한 줄로 말한다 · 여섯 칸은 남는다(1:1 과 같은 규칙)")
    func blockedWhileSending() async {
        let host = "group-chat-sticker-busy"
        let store = chatStore(host)
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.groupChat.teamID = F.teamA
        store.toggleGroupChatStickerGrid()
        store.groupChat.sending = true
        #expect(store.groupChatStickerCanToggle, "펼친 동안에는 닫기로 눌려야 한다")
        #expect(!store.pickGroupChatSticker(.joy))
        #expect(store.groupChat.notice == AingStickerText.sendingNowNotice)
        #expect(store.groupChat.stickerGridOpen)
        #expect(await store.sendGroupChatSticker(.joy) == false)
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("team_chat_send"))
        // 방을 닫으면 여섯 칸도 접힌다.
        store.groupChat.closeRoom()
        #expect(!store.groupChat.stickerGridOpen)
    }

    @Test("문이 닫힌 곳(켜는 날 전 legacy · 대화방 문 닫힘)에는 [이모티콘] 단추도 묶음도 없다")
    func gates() {
        let legacy = chatStore("group-chat-sticker-legacy", bootstrap: G2.boot(mode: "legacy", groupsUI: false, teamChat: false))
        defer { groupScreenStopLoops(legacy) }
        legacy.groupChat.teamID = F.teamA
        #expect(!legacy.showsGroupChatStickerButton)
        #expect(legacy.groupChatRoomRows.isEmpty)

        let closed = chatStore("group-chat-sticker-closed", bootstrap: G2.boot(teamChat: false))
        defer { groupScreenStopLoops(closed) }
        groupScreenSeed(closed, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        closed.groupChat.teamID = F.teamA
        #expect(!closed.showsGroupChatStickerButton)
        #expect(closed.groupChatRoomRows.isEmpty)
    }

    @Test("말풍선: 토큰이면 말풍선 없이 그림 · 모르는 토큰은 글자 그대로 · 사진 설명의 토큰은 '아잉이 기쁨'")
    func rowDrawsSticker() throws {
        #expect(AingStickerArt.drawable(for: "[아잉:기쁨]") != nil, "이 시험 빌드에 이모티콘 그림이 없다")
        func message(_ body: String) -> GroupChatMessage {
            F.decode(GroupChatPage.self, G2.page([G2.message(1, from: F.minji, name: "민지", body: body)])).items![0]
        }
        func render(_ body: String) throws -> NSBitmapImageRep {
            try #require(CheckRenderSettle.bitmap(
                GroupChatMessageRow(message: message(body), isMine: false, senderName: "민지", showsSender: false, rendersPlainText: true)
                    .frame(width: 340).fixedSize(horizontal: false, vertical: true), scale: 2))
        }
        let sticker = try render("[아잉:기쁨]")
        let text = try render("안녕하세요")
        let unknown = try render("[아잉:없는것]")
        #expect(abs(CGFloat(sticker.pixelsHigh) / 2 - GroupChatRowLayout.stickerSide) <= 2, "그림 줄 높이: \(sticker.pixelsHigh / 2)")
        #expect(text.pixelsHigh < sticker.pixelsHigh / 2)
        #expect(unknown.pixelsHigh == text.pixelsHigh, "모르는 토큰이 글 말풍선이 아니다")
        #expect(AingStickerText.preview(for: "[아잉:없는것]") == "[아잉:없는것]")
    }
}

// MARK: - ② 콕 찌르기 목록의 그룹 대화방 묶음

@Suite("그룹 대화방 — 콕 찌르기 목록 맨 위 묶음", .serialized)
@MainActor
struct GroupChatRoomsTests {
    @Test("줄: 마지막 글 '이름: 미리보기' · 내 글은 '나:' · 이모티콘은 '아잉이 기쁨' · 순서는 서버 그룹 순서 그대로 · 알림 끈 방")
    func rows() {
        let store = chatStore("group-chat-rooms-rows")
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([
            F.row(F.teamA, "아잉 스터디", role: "owner", count: 5),
            muted(F.row(F.teamB, "소마 연수생", role: "member", count: 80)),
            F.row(F.teamC, "주말 모각코", role: "member", count: 6),
        ]))
        store.groupChat.last[F.teamA] = last(11, from: "민지", preview: "[아잉:기쁨]", at: "2026-12-01T07:00:00+00:00")
        store.groupChat.last[F.teamB] = last(12, from: "예성", preview: "점심 뭐 먹지", at: "2026-12-01T07:05:00+00:00", mine: true)
        store.groupChat.unread[F.teamA] = 3
        store.groupChat.unread[F.teamB] = 12
        let rows = store.groupChatRoomRows
        // 최근 글순으로 다시 세우지 않는다(아이폰 인계 '정렬' — B 의 글이 더 최근이어도 A 가 먼저).
        #expect(rows.map(\.teamID) == [F.teamA, F.teamB, F.teamC])
        #expect(rows.map(\.lastLine) == ["민지: 아잉이 기쁨", "나: 점심 뭐 먹지", nil])
        #expect(rows.map(\.unread) == [3, 12, 0])
        #expect(rows.map(\.muted) == [false, true, false])
        #expect(rows.map(\.memberCount) == [5, 80, 6])
        #expect(store.showsGroupChatRooms)
        // 레일 점: 알림 켠 방(A)에 안 읽은 글이 있다. A 를 0 으로 두면 알림 끈 방(B)의 12 는 세지 않는다.
        #expect(store.hasUnreadGroupChatRooms)
        store.groupChat.unread[F.teamA] = 0
        #expect(!store.hasUnreadGroupChatRooms)
    }

    @Test("[모두 읽음]의 대화방 몫 — 안 읽은 방마다 마지막 글까지 읽음 커서(team_chat_mark_read) · 마지막 글을 모르는 방은 그대로")
    func markAllRooms() async throws {
        let host = "group-chat-rooms-mark-all"
        let store = chatStore(host) { call, _ in
            call.rpc == "team_chat_mark_read" ? Reply(body: #"{"status":"ok"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner"),
                                                 F.row(F.teamB, "소마 연수생", role: "member", count: 80),
                                                 F.row(F.teamC, "주말 모각코", role: "member", count: 6)]))
        store.groupChat.last[F.teamA] = last(21, from: "민지", preview: "안녕", at: "2026-12-01T07:00:00+00:00")
        store.groupChat.last[F.teamB] = last(22, from: "준호", preview: "[아잉:졸림]", at: "2026-12-01T07:01:00+00:00")
        store.groupChat.unread[F.teamA] = 2
        store.groupChat.unread[F.teamB] = 5
        store.groupChat.unread[F.teamC] = 1   // 마지막 글을 아직 못 받았다
        store.markAllGroupChatRoomsRead()
        #expect(store.groupChatUnread(for: F.teamA) == 0 && store.groupChatUnread(for: F.teamB) == 0)
        #expect(store.groupChatUnread(for: F.teamC) == 1)
        for _ in 0..<60 where GroupStoreStubProtocol.rpcs(host: host).filter({ $0 == "team_chat_mark_read" }).count < 2 {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        let marks = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_chat_mark_read" }
        let pairs = Set(marks.compactMap { call -> String? in
            guard let team = call.json["p_team_id"] as? String, let upTo = call.json["p_up_to"] as? NSNumber else { return nil }
            return "\(team)@\(upTo.int64Value)"
        })
        #expect(pairs == ["\(F.teamA)@21", "\(F.teamB)@22"], "\(pairs)")
        // 같은 자리는 두 번 보내지 않는다.
        store.groupChat.unread[F.teamA] = 1
        store.markAllGroupChatRoomsRead()
        try await Task.sleep(nanoseconds: 200_000_000)
        #expect(GroupStoreStubProtocol.rpcs(host: host).filter { $0 == "team_chat_mark_read" }.count == 2)
    }

    @Test("줄을 누르면 그 그룹을 고르고 대화방 · [뒤로]는 콕 찌르기 목록 — 그룹 화면의 [대화방] 단추로 연 방의 [뒤로]는 지금처럼 홈")
    func openFromPokeAndBack() async {
        let store = chatStore("group-chat-rooms-open") { call, _ in
            call.rpc == "team_chat_page" ? Reply(body: G2.page([])) : nil
        }
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner"),
                                                 F.row(F.teamB, "소마 연수생", role: "member", count: 80)]))
        _ = await store.selectGroup(F.teamA)
        store.isPokePanelVisible = true

        await store.openGroupChatFromPoke(teamID: F.teamB)
        #expect(store.currentTeamID == F.teamB)
        #expect(store.isGroupPanelVisible && store.groupState.panelPage == .chat)
        #expect(!store.isPokePanelVisible)
        #expect(store.groupChat.returnsToPoke)

        store.backFromGroupPanel()
        #expect(!store.isGroupPanelVisible)
        #expect(store.isPokePanelVisible, "[뒤로]가 콕 찌르기 목록으로 안 돌아갔다")
        #expect(!store.groupChat.returnsToPoke)

        // 그룹 화면 [대화방] 단추로 연 방은 [뒤로]가 홈이다(지금 그대로).
        store.closePokePanel()
        store.openGroupChat()
        #expect(store.isGroupPanelVisible && !store.groupChat.returnsToPoke)
        store.backFromGroupPanel()
        #expect(!store.isGroupPanelVisible && !store.isPokePanelVisible)

        // 내 그룹이 아닌 id 는 아무 일도 없다.
        await store.openGroupChatFromPoke(teamID: "ffffffff-0000-0000-0000-00000000000f")
        #expect(!store.isGroupPanelVisible)
    }

    @Test("묶음 높이만큼 사람 줄 예산을 양보한다 · 셋을 넘으면 묶음 안에서 스크롤")
    func layoutBudget() {
        #expect(GroupChatRoomsLayout.height(rowCount: 0) == 0)
        #expect(GroupChatRoomsLayout.height(rowCount: 1) == CGFloat(60))
        #expect(GroupChatRoomsLayout.height(rowCount: 5) == GroupChatRoomsLayout.height(rowCount: 3))
        // 줄 시각은 세 기기 공용 대화 목록 시각(F16 · `ChatListTime` — 정답표는 `ChatListTimeCasesTests`). 여기서는 이 자리가 그 규칙을 부르는지만 본다.
        // 1970-01-01 00:00Z = 한국 시각 09:00. 예전 눈금('방금' · 'N분 전' · 'N일 전')이 돌아오면 빨강이다.
        let at = Date(timeIntervalSince1970: 0)
        #expect(GroupChatRoomsLayout.timeText(at, now: Date(timeIntervalSince1970: 30)) == "09:00", "오늘 글이 시각(13:58 꼴)이 아니다")
        #expect(GroupChatRoomsLayout.timeText(at, now: Date(timeIntervalSince1970: 125)) == "09:00")
        #expect(GroupChatRoomsLayout.timeText(at, now: Date(timeIntervalSince1970: 86_400)) == "어제")
        #expect(GroupChatRoomsLayout.timeText(at, now: Date(timeIntervalSince1970: 3 * 86_400 + 5)) == "1월 1일")
        #expect(GroupChatRoomsLayout.timeText(at, now: Date(timeIntervalSince1970: 400 * 86_400)) == "1970. 1. 1.")
    }
}

// MARK: - 렌더(대표에게 보일 한 장)

/// 렌더 헬퍼는 한 그림을 굳을 때까지 여러 번 굽고, 앞 판이 내려갈 때 팝오버의 `.onDisappear` 가 '닫힘'을 적어 시계가 멈춘다
/// (`menuClockNow` = distantPast → 시각 글자가 모두 '방금'). 대표에게 보일 그림만은 판마다 '열림'으로 되돌려 실제 시각을 그린다.
private struct OpenPopoverForRender: View {
    let store: WorkTimerStore

    var body: some View {
        let _ = (store.isMenuPresented = true)
        CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)
    }
}

@Suite("그룹 대화방 — 이모티콘 · 묶음 렌더", .serialized)
@MainActor
struct GroupChatStickerRoomsRenderTests {
    @Test("렌더 — 왼쪽: 콕 찌르기 목록 맨 위 '그룹 대화방' 묶음 · 가운데: 이모티콘이 섞인 대화방 · 오른쪽: 이모티콘 여섯 칸")
    func renderStickerAndRooms() throws {
        let now = Date()
        func iso(_ minutesAgo: Double) -> String { F.iso(now.addingTimeInterval(-minutesAgo * 60)) }

        // 왼쪽 — 콕 찌르기 목록.
        let poke = chatStore("group-chat-rooms-render")
        defer { groupScreenStopLoops(poke) }
        groupScreenSeed(poke, mine: F.mineJSON([
            F.row(F.teamA, "아잉 스터디", role: "owner", count: 5),
            muted(F.row(F.teamB, "소마 연수생", role: "member", count: 80)),
        ]))
        poke.groupChat.last[F.teamA] = last(11, from: "민지", preview: "[아잉:기쁨]", at: iso(3))
        poke.groupChat.last[F.teamB] = last(12, from: "준호", preview: "내일 발표 자료 올렸어요", at: iso(42))
        poke.groupChat.unread[F.teamA] = 2
        poke.groupChat.unread[F.teamB] = 14
        poke.pokeDirectory = [
            PokeDirectoryEntry(userID: F.minji, name: "민지", avatarURL: nil, isWorking: true),
            PokeDirectoryEntry(userID: F.junho, name: "준호", avatarURL: nil, isWorking: true),
            PokeDirectoryEntry(userID: F.haneul, name: "하늘", avatarURL: nil, isWorking: false),
        ]
        poke.pokeDirectoryLoaded = true
        poke.isPokePanelVisible = true
        // 시각 글자('3분 전')가 읽는 시계 — 팝오버가 열려 있을 때만 흐른다(`menuClockNow`). 앱은 1초 박자가 채운다.
        poke.isMenuPresented = true
        poke.displayNow = now
        let pokeView = OpenPopoverForRender(store: poke)

        // 가운데 · 오른쪽 — 이모티콘이 섞인 대화방.
        func roomStore(_ host: String) -> WorkTimerStore {
            let store = chatStore(host)
            groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", count: 5)]),
                            board: F.studyBoard(now: now, myRole: "owner"))
            store.isGroupPanelVisible = true
            store.groupState.panelPage = .chat
            store.groupChat.teamID = F.teamA
            store.groupChat.messages = F.decode(GroupChatPage.self, G2.page([
                G2.message(401, from: F.minji, name: "민지", body: "오늘 스터디 몇 시에 시작해요?", at: iso(6)),
                G2.message(402, from: F.minji, name: "민지", body: "[아잉:기쁨]", at: iso(6)),
                G2.message(403, from: F.me, name: "예성", body: "7시요!", at: iso(4)),
                G2.message(404, from: F.me, name: "예성", body: "[아잉:하트]", at: iso(4)),
                G2.message(405, from: F.junho, name: "준호", body: "[아잉:졸림]", at: iso(3)),
            ])).items!
            store.groupChat.loaded = true
            return store
        }
        let room = roomStore("group-chat-sticker-render")
        defer { groupScreenStopLoops(room) }
        let grid = roomStore("group-chat-sticker-grid-render")
        defer { groupScreenStopLoops(grid) }
        grid.groupChat.stickerGridOpen = true
        #expect(grid.groupChatStickerGridShown)

        func panel(_ store: WorkTimerStore, full: Bool) -> some View {
            GroupPanel(store: store, clipsOverflowInsteadOfScroll: true, showsFullContentForPreview: full, onBack: {})
                .environment(\.groupPlainFieldPreview, true)
                .frame(width: CheckMenuView.contentColumnWidth)
                .padding(12)
                .background(CheckTheme.background)
                .foregroundStyle(CheckTheme.primaryText)
                .appUserAvatarCharacters(from: store)
        }
        let view = HStack(alignment: .top, spacing: 16) {
            pokeView
            panel(room, full: true)
            panel(grid, full: false)
        }
        .padding(16)
        .background(Color(nsColor: NSColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)))
        let rep = try #require(CheckRenderSettle.bitmap(view.fixedSize(), scale: 2))
        if let out = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] {
            let url = URL(fileURLWithPath: out, isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try #require(rep.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("ui4-chat-sticker-rooms.png"))
        }
        // 팝오버 쪽은 700pt 상한 안(묶음이 사람 줄 예산을 양보했다).
        let pokeOnly = try #require(CheckRenderSettle.bitmap(pokeView.fixedSize(), scale: 2))
        #expect(CGFloat(pokeOnly.pixelsHigh) / 2 <= 700, "콕 찌르기 팝오버가 700pt 를 넘었다: \(pokeOnly.pixelsHigh / 2)")
    }
}
