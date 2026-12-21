import CheckCore
import CheckMobileShared
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CheckMobileKit

/// 〔1.0.22〕 그룹 대화방 두 가지.
///  - 보내는 사람 프로필 사진(대표 "채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐" — 맥 · 안드로이드와 같은 보이는 규칙):
///    남의 말 묶음의 첫 말에만 사진 · 별명, 같은 분 묶음의 마지막 말에만 시각, 내 말은 오른쪽 · 사진 없음, 사진 없음 · 탈퇴는 기본 그림.
///    재료는 이미 받는 `team_chat_page` 의 `from`(person__card) — 서버 변경 없음. 사진은 캐시(`MobileAvatarPhotoCache`).
///  - 아잉이 이모티콘(대표 #d_BsLT4asPOLPq "아이폰부터 먼저 넣기"): 1:1 과 같은 토큰 글자로 보내고 큰 그림으로 그린다 · 방 목록은 '아잉이 기쁨'.
@Suite("1.0.22 — 그룹 대화방 보내는 사람 사진 · 묶음 · 아잉이 이모티콘")
struct V1022GroupChatTests {
    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    private static let base = Date(timeIntervalSince1970: 1_789_621_200)   // 분 경계(…:00)
    private static func at(_ seconds: Double) -> Date { base.addingTimeInterval(seconds) }

    /// 공용 시험 표의 말 한 줄(보낸 사람 · 시각). `sender == "나"` 면 내 말, nil 이면 탈퇴, `pending` 이면 보내는 중인 내 말.
    private static func row(_ sender: String?, _ clock: String?, pending: Bool = false) -> GroupChatMessageState {
        let sentAt = clock.map { text -> Date in
            let p = text.split(separator: ":").compactMap { Double($0) }
            return Self.base.addingTimeInterval(p[0] * 3600 + p[1] * 60 + p[2])
        } ?? Self.base
        let mine = sender == "나"
        return GroupChatMessageState(id: Int64.random(in: 1...Int64.max), isMine: mine, senderName: mine ? nil : sender,
                                     kind: .text("x"), sentAt: sentAt, isPending: pending, senderID: mine ? nil : sender)
    }

    private static func marks(_ rows: [GroupChatMessageState]) -> (sender: String, time: String) {
        let m = GroupsRules.chatMarks(rows)
        return (m.map { $0.showsSender ? "T" : "F" }.joined(separator: " "), m.map { $0.showsTime ? "T" : "F" }.joined(separator: " "))
    }

    // MARK: - 묶음 규칙 — 공용 `GroupChatRuns`(맥 버그 개선 · HANDOFF-chat-avatars-1201 시험 표 그대로)

    @Test("공용 시험 표 여섯 줄: 아이폰 화면 상태를 공용 규칙에 넣으면 맥과 같은 답", arguments: [
        ([("a", "11:35:01"), ("a", "11:35:10"), ("a", "11:35:20"), ("a", "11:35:59")], "T F F F", "F F F T"),
        ([("a", "10:00:10"), ("a", "10:00:59"), ("a", "10:01:00"), ("a", "10:03:00")], "T F F F", "F T T T"),
        ([("A0", "09:00:00"), ("b1", "09:00:05"), ("a0", "09:00:06"), ("A0", "09:00:07")], "T T T F", "T T F T"),
        ([(nil, "08:00:00"), (nil, "08:00:01"), ("a", "08:00:02")], "T T T", "T T T"),
        ([("same", "07:00:00"), ("나", "07:00:01")], "T F", "T T"),
    ] as [([(String?, String)], String, String)])
    func sharedTable(_ input: [(String?, String)], _ sender: String, _ time: String) {
        let got = Self.marks(input.map { Self.row($0.0, $0.1) })
        #expect(got.sender == sender && got.time == time, "\(input) → \(got)")
    }

    @Test("공용 표 넷째 줄: 내 말 · 내 말 · 보내는 중(시각 모름) · 남 — 보내는 중은 같은 분으로 잇지 않는다 · 보내지 못한 줄도 같다")
    func pendingMineDoesNotJoinMinute() {
        let got = Self.marks([Self.row("나", "12:00:01"), Self.row("나", "12:00:30"), Self.row("나", nil, pending: true), Self.row("x", "12:00:40")])
        #expect(got.sender == "F F F T" && got.time == "F T T T", "\(got)")
        var failed = Self.row("나", "12:00:40")
        failed.sendFailed = true
        let withFailed = Self.marks([Self.row("나", "12:00:30"), failed])
        #expect(withFailed.time == "T T", "보내지 못한 줄이 앞 줄의 시각을 지웠다: \(withFailed)")
    }

    @MainActor
    @Test("아이폰 안에 묶음 규칙을 다시 만들지 않는다 — 화면은 공용 GroupChatRuns 를 부른다")
    func usesSharedRuns() throws {
        let rules = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupsRules.swift").filter { !$0.isWhitespace }
        #expect(rules.contains("GroupChatRuns.marks(messages.map(chatRunInput))"))
        #expect(!rules.contains("minute("), "아이폰 규칙 파일에 분 판정이 다시 생겼다")
    }

    // MARK: - 재료(서버 변경 없음)

    @Test("글 한 줄: 보낸 사람 id · 사진 주소 · 캐릭터를 이미 받는 from 에서 · 탈퇴면 셋 다 비움 · 사진 주소는 http(s) 만")
    func messageCarriesSenderFace() throws {
        let row = try Self.decode(GroupChatMessage.self, """
        {"message_id":7,"from":{"user_id":"u-dana","display_name":"다나","avatar_url":"https://x.invalid/a/dana.jpg","character":"shiba"},
         "body":"안녕","created_at":"2026-09-17T05:00:00Z"}
        """)
        let state = GroupsServerMapping.message(row, myUserID: "u-me")
        #expect(state.senderID == "u-dana" && state.senderName == "다나" && state.senderCharacter == "shiba")
        #expect(state.senderAvatarURL?.absoluteString == "https://x.invalid/a/dana.jpg")

        let gone = try Self.decode(GroupChatMessage.self, """
        {"message_id":8,"from":{"user_id":"u-old","display_name":"옛이름","avatar_url":"https://x.invalid/old.jpg"},"from_deleted":true,"body":"…"}
        """)
        let goneState = GroupsServerMapping.message(gone, myUserID: "u-me")
        #expect(goneState.senderID == nil && goneState.senderAvatarURL == nil && goneState.senderName == nil, "탈퇴한 사람의 얼굴 재료가 남았다")
        #expect(GroupsRules.senderLabel(goneState) == GroupsText.deletedUser)

        for bad in ["", "  ", "javascript:alert(1)", "ftp://x.invalid/a.jpg", "dana.jpg"] {
            #expect(GroupsServerMapping.avatarURL(bad) == nil, "'\(bad)' 를 사진 주소로 받았다")
        }
        #expect(GroupsServerMapping.avatarURL(nil) == nil)
    }

    @Test("기본 그림: 사진이 없으면 착용 캐릭터 → 모르면 이니셜, 탈퇴(id 없음)는 이니셜 — 순위 · 멤버 목록과 같은 PersonAvatar 판정")
    func fallbackFaceMatchesOtherScreens() throws {
        let directory = AppUserCharacterDirectory(knownIDs: AingCharacterArt.knownIDs)
        let url = try #require(URL(string: "https://x.invalid/a/dana.jpg"))
        #expect(directory.avatar(for: "u-dana", photoURL: url, characterHint: "shiba") == .photo(url, fallbackCharacterID: "shiba"))
        #expect(directory.avatar(for: "u-dana", photoURL: nil, characterHint: "shiba") == .character("shiba"))
        #expect(directory.avatar(for: "u-dana", photoURL: nil, characterHint: nil) == .initials)
        #expect(directory.avatar(for: nil, photoURL: nil, characterHint: nil) == .initials)
    }

    @Test("방 목록 마지막 줄: 이모티콘 글은 날것 토큰이 아니라 '아잉이 기쁨'(남 · 나 모두) · 평범한 글은 그대로")
    func roomListPreviewNamesSticker() throws {
        let summaries = [try Self.decode(GroupSummary.self, #"{"team_id":"g-a","name":"가","member_count":3}"#),
                         try Self.decode(GroupSummary.self, #"{"team_id":"g-b","name":"나","member_count":3}"#),
                         try Self.decode(GroupSummary.self, #"{"team_id":"g-c","name":"다","member_count":3}"#)]
        let unread = try Self.decode(GroupChatUnreadList.self, """
        {"status":"ok","items":[
          {"team_id":"g-a","unread":1,"last":{"message_id":1,"from_display_name":"다나","preview":"\(AingSticker.joy.token)","created_at":"2026-09-17T05:00:00Z"}},
          {"team_id":"g-b","unread":0,"last":{"message_id":2,"from_display_name":"지우","preview":"\(AingSticker.heart.token)","mine":true,"created_at":"2026-09-17T05:00:00Z"}},
          {"team_id":"g-c","unread":0,"last":{"message_id":3,"from_display_name":"민준","preview":"[아잉:기쁨] 같이 가요","created_at":"2026-09-17T05:00:00Z"}}]}
        """)
        let rows = GroupsServerMapping.chatRows(unread, summaries: summaries)
        #expect(rows.map(\.lastLine) == ["다나: \(AingStickerText.preview(for: AingSticker.joy.token))",
                                         "\(GroupsText.meChip): \(AingStickerText.preview(for: AingSticker.heart.token))",
                                         "민준: [아잉:기쁨] 같이 가요"], "\(rows.map(\.lastLine))")
        #expect(rows[0].lastLine?.contains("[아잉:") == false, "방 목록에 날것 토큰이 남았다")
    }

    // MARK: - 이모티콘 보내기

    @MainActor
    @Test("이모티콘 보내기: '보내는 중' 줄이 바로 서고(시트가 곧장 닫힘) · 본문은 1:1 과 같은 토큰 · 서버 답이 오면 그 id 로 · 모르는 방이면 false")
    func sendStickerUsesTokenThroughChatSend() async throws {
        let store = GroupsStore()
        store.applyChat(rows: [GroupChatRowState(id: "g-a", name: "가", memberCount: 3)])
        let sent = BaseLockedBox<[String]>([])
        store.writeCall = { write in
            if case .chatSend(_, let body, _, _, _) = write { sent.mutate { $0.append(body) } }
            return .chatSent(messageID: 501, at: Self.at(5))
        }
        #expect(store.sendSticker("g-a", .joy, now: Self.at(1)))
        let local = try #require(store.roomMessages["g-a"]?.last)
        #expect(local.isMine && local.isPending && local.kind == .text(AingSticker.joy.token), "보내는 중 줄이 바로 서지 않았다: \(local)")
        #expect(await baseWaitUntil { store.roomMessages["g-a"]?.last?.id == 501 }, "서버 답으로 바꾸지 않았다")
        #expect(sent.get() == [AingSticker.joy.token], "\(sent.get())")
        #expect(store.roomMessages["g-a"]?.last?.isPending == false)
        #expect(!store.sendSticker("g-none", .joy, now: Self.at(1)), "모르는 방에 보냈다")
    }

    @MainActor
    @Test("그룹 이모티콘 시트: 보내는 문은 sendSticker 하나 · 쓰기 칸 초안을 건드리지 않는다 · 1:1 과 같은 칸 · 닫을 손잡이 · 말풍선 판정은 drawable 하나")
    func stickerSheetContract() throws {
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift")
        let sheet = try #require(view.range(of: "private struct GroupChatStickerSheet")).upperBound
        let end = view.range(of: "private struct GroupChatPhotoPreviewSheet", range: sheet..<view.endIndex)?.lowerBound ?? view.endIndex
        let body = String(view[sheet..<end])
        #expect(body.contains("MessagesStickerCell(sticker: sticker)") && body.contains("ForEach(AingSticker.allCases"))
        #expect(body.contains("SheetHeader(AingStickerText.gridTitle"), "닫는 손잡이가 없다")
        #expect(!body.contains("draft"), "이모티콘 시트가 쓰기 칸 초안을 만진다")
        let compact = view.filter { !$0.isWhitespace }
        #expect(compact.contains("GroupChatStickerSheet{stickeringroups.sendSticker(groupID,sticker,now:now())}"),
                "시트가 groups.sendSticker 한 문으로 보내지 않는다")
        #expect(compact.contains("case.text(lettext)whereAingStickerArt.drawable(for:text)!=nil"), "이모티콘 판정이 drawable 하나가 아니다")
        #expect(compact.contains("letmessages=groups.roomMessages[groupID]??[]") && compact.contains("GroupsRules.chatMarks(messages)"),
                "대화방이 묶음 규칙을 쓰지 않는다")
        #expect(compact.contains("cachesPhoto:true"), "보내는 사람 사진이 캐시를 거치지 않는다")
    }

    // MARK: - [모두 읽음] 대화방 몫(안드로이드와 맞춤 — 서버까지)

    @MainActor
    @Test("[모두 읽음]: 화면 수는 곧바로 0 · 안 읽은 방마다 서버에 마지막 글 id(응답 last 와 받아 둔 글 중 큰 쪽)까지 읽음 · 다 읽은 방은 안 보냄")
    func markAllChatsReadSendsServer() async throws {
        let store = GroupsStore()
        store.apply(items: [GroupChipItem(id: "g-a", name: "가", chatUnread: 3), GroupChipItem(id: "g-b", name: "나", chatUnread: 0),
                            GroupChipItem(id: "g-c", name: "다", chatUnread: 2)],
                    cards: [GroupCardState(groupID: "g-a", name: "가", memberCount: 3, chatUnread: 3)])
        store.applyChat(rows: [GroupChatRowState(id: "g-a", name: "가", memberCount: 3, unread: 3, lastMessageID: 40),
                               GroupChatRowState(id: "g-b", name: "나", memberCount: 3, unread: 0, lastMessageID: 9),
                               GroupChatRowState(id: "g-c", name: "다", memberCount: 3, unread: 2, lastMessageID: 70)],
                        messages: ["g-c": [GroupChatMessageState(id: 75, isMine: false, senderName: "x", kind: .text("x"), sentAt: Self.at(1)),
                                           GroupChatMessageState(id: -1, isMine: true, senderName: nil, kind: .text("y"), sentAt: Self.at(2), isPending: true)]])
        let sent = BaseLockedBox<[String]>([])
        let refreshes = BaseLockedBox<[GroupRefresh]>([])
        store.writeCall = { write in
            if case .chatMarkRead(let id, let upTo) = write { sent.mutate { $0.append("\(id):\(upTo)") } }
            return .ok
        }
        store.refreshCall = { refresh in refreshes.mutate { $0.append(refresh) } }
        let task = store.markAllChatsRead()
        #expect(store.chatRows.allSatisfy { $0.unread == 0 } && store.items.allSatisfy { $0.chatUnread == 0 } && store.cards["g-a"]?.chatUnread == 0,
                "화면 수가 곧바로 0 이 아니다")
        await task?.value
        #expect(sent.get() == ["g-a:40", "g-c:75"], "\(sent.get())")
        #expect(refreshes.get().isEmpty, "다 받아졌는데 다시 읽었다")
    }

    @MainActor
    @Test("[모두 읽음]: 한 방이라도 서버가 거절하거나 마지막 글 id 를 모르면 안 읽은 수를 서버에서 다시 읽는다 · 안 읽은 방이 없으면 서버에 아무것도 안 보낸다")
    func markAllChatsReadRecoversOnFailure() async throws {
        let store = GroupsStore()
        store.applyChat(rows: [GroupChatRowState(id: "g-a", name: "가", memberCount: 3, unread: 1, lastMessageID: 5),
                               GroupChatRowState(id: "g-b", name: "나", memberCount: 3, unread: 2)])
        let calls = BaseLockedBox(0)
        let refreshes = BaseLockedBox<[GroupRefresh]>([])
        store.writeCall = { _ in calls.mutate { $0 += 1 }; return .failed }
        store.refreshCall = { refresh in refreshes.mutate { $0.append(refresh) } }
        await store.markAllChatsRead()?.value
        #expect(calls.get() == 1 && refreshes.get() == [.groups], "실패 · id 모름을 되읽지 않았다: \(refreshes.get())")

        let quiet = GroupsStore()
        quiet.applyChat(rows: [GroupChatRowState(id: "g-a", name: "가", memberCount: 3, unread: 0, lastMessageID: 5)])
        quiet.writeCall = { _ in calls.mutate { $0 += 1 }; return .ok }
        #expect(quiet.markAllChatsRead() == nil && calls.get() == 1, "안 읽은 방이 없는데 서버에 보냈다")
    }

    @Test("방 목록 줄에 마지막 글 id 를 싣는다(안 읽은 수 응답 last.message_id)")
    func chatRowCarriesLastMessageID() throws {
        let summaries = [try Self.decode(GroupSummary.self, #"{"team_id":"g-a","name":"가","member_count":3}"#)]
        let unread = try Self.decode(GroupChatUnreadList.self, #"{"status":"ok","items":[{"team_id":"g-a","unread":2,"last":{"message_id":88,"preview":"안녕","created_at":"2026-09-17T05:00:00Z"}}]}"#)
        #expect(GroupsServerMapping.chatRows(unread, summaries: summaries).first?.lastMessageID == 88)
    }

    // MARK: - 지금 탭 그룹 고르기 팝업(대표 #d_IfKcSmb5GTMo "아이폰·안드로이드도 맥처럼 바꾸기")

    @Test("팝업 줄: 내 그룹(서버 순서 그대로 · 지금 고른 그룹에 체크) → 맨 아래 '+ 그룹' · 그룹이 하나여도 같은 팝업 · 0개면 팝업 없음")
    func pickerEntries() {
        let items = [GroupChipItem(id: "g-soma", name: "소마 15기", memberCount: 79), GroupChipItem(id: "g-w", name: "주말 스터디", memberCount: 6)]
        #expect(GroupsRules.pickerEntries(items: items, selectedID: "g-w") == [
            .group(id: "g-soma", name: "소마 15기", isSelected: false),
            .group(id: "g-w", name: "주말 스터디", isSelected: true),
            .addGroup,
        ])
        #expect(GroupsRules.pickerEntries(items: [items[0]], selectedID: "g-soma") == [.group(id: "g-soma", name: "소마 15기", isSelected: true), .addGroup],
                "그룹이 하나면 팝업이 달라졌다")
        #expect(GroupsRules.pickerEntries(items: [], selectedID: nil).isEmpty)
        #expect(GroupsRules.pickerEntries(items: items, selectedID: nil).filter { if case .group(_, _, true) = $0 { return true } else { return false } }.isEmpty)
    }

    @MainActor
    @Test("지금 탭: 맨 위 칩 줄이 없다 · 그룹 카드 이름이 팝업(고르기 = groups.select · '+ 그룹' = 내 그룹 시트) · 그룹 0개는 '혼자서도 돼요' 카드 그대로")
    func nowTabUsesCardPicker() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift").filter { !$0.isWhitespace }
        #expect(!tab.contains("GroupChipBar"), "지금 탭에 칩 줄이 남았다")
        #expect(tab.contains("picker:GroupsRules.pickerEntries(items:groups.items,selectedID:groups.selectedID)"))
        #expect(tab.contains("onSelect:{groups.select($0)}") && tab.contains("onAddGroup:{showsMyGroups=true}"))
        // 〔1.0.27 · 20번〕 맨 위 승인 대기 한 줄(pendingLine)이 앞에 붙었다 — 카드 · 코드 넣기 길은 그대로.
        #expect(tab.contains("GroupSoloCard(pendingLine:") && tab.contains("onEnterCode:{showsMyGroups=true}"), "그룹 0개 카드가 빠졌다")
        let card = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupNowViews.swift").filter { !$0.isWhitespace }
        #expect(!card.contains("structGroupChipBar"), "옛 칩 줄이 남았다")
        #expect(card.contains("Menu{") && card.contains("Button(GroupsText.addGroupChip,systemImage:\"plus\",action:onAddGroup)"))
        #expect(card.contains("Button{onSelect(id)}"))
        #expect(card.contains("structGroupChip:View"), "순위 탭 칩(같은 모양)이 사라졌다")
    }

    // MARK: - 사진 캐시

    private static func pngData(side: Int = 400) throws -> Data {
        let context = try #require(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.9, green: 0.4, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @MainActor
    @Test("사진 캐시: 같은 주소는 한 번만 받고(동시에 여럿이어도) 작게 줄여 든다 · 못 받은 주소는 1분 동안 다시 묻지 않는다")
    func avatarCacheFetchesOnceAndBacksOffFailures() async throws {
        let host = BaseStub.makeHost("avatar")
        defer { MobileStubURLProtocol.unregister(host: host) }
        let png = try Self.pngData()
        MobileStubURLProtocol.register(host: host) { request in
            request.path.hasSuffix("/broken.jpg") ? MobileStubResponse(status: 404, body: Data()) : MobileStubResponse(status: 200, body: png, delay: 0.05)
        }
        let now = BaseLockedBox(Self.base)
        let cache = MobileAvatarPhotoCache(session: MobileStubURLProtocol.makeSession(), clock: { now.get() })
        let url = try #require(URL(string: "https://\(host)/storage/v1/object/public/avatars/dana.jpg"))

        async let first = cache.load(url)
        async let second = cache.load(url)
        let (a, b) = await (first, second)
        #expect(a != nil && b != nil, "사진을 받지 못했다")
        #expect(cache.fetchCount == 1, "같은 주소를 \(cache.fetchCount)번 받았다")
        #expect(max(a?.width ?? 0, a?.height ?? 0) <= MobileAvatarPhotoCache.maxPixelSize, "줄이지 않고 들었다: \(a?.width ?? 0)")
        #expect(cache.cached(url) != nil)
        _ = await cache.load(url)
        #expect(cache.fetchCount == 1, "캐시에 있는데 다시 받았다")

        let broken = try #require(URL(string: "https://\(host)/storage/v1/object/public/avatars/broken.jpg"))
        #expect(await cache.load(broken) == nil)
        #expect(await cache.load(broken) == nil)
        #expect(cache.fetchCount == 2, "못 받은 주소를 곧바로 다시 물었다: \(cache.fetchCount)")
        now.mutate { $0 = $0.addingTimeInterval(MobileAvatarPhotoCache.retryAfterSeconds + 1) }
        _ = await cache.load(broken)
        #expect(cache.fetchCount == 3, "1분 뒤에도 다시 묻지 않았다")
    }
}
