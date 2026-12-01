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

    private static func theirs(_ id: Int64, _ sender: String?, _ seconds: Double) -> GroupChatMessageState {
        GroupChatMessageState(id: id, isMine: false, senderName: sender, kind: .text("글 \(id)"), sentAt: at(seconds), senderID: sender.map { "u-\($0)" })
    }

    private static func mine(_ id: Int64, _ seconds: Double, failed: Bool = false) -> GroupChatMessageState {
        GroupChatMessageState(id: id, isMine: true, senderName: nil, kind: .text("내 글 \(id)"), sentAt: at(seconds), sendFailed: failed)
    }

    private static func flags(_ lines: [GroupsRules.ChatLine]) -> (sender: [Bool], time: [Bool], starts: [Bool]) {
        (lines.map(\.showsSender), lines.map(\.showsTime), lines.map(\.startsRun))
    }

    // MARK: - 묶음 규칙

    @Test("같은 사람이 이어 말하면 사진 · 별명은 첫 말에만 · 같은 분이면 시각은 마지막 말에만")
    func runShowsSenderOnceAndTimeLast() {
        let lines = GroupsRules.chatLines([Self.theirs(1, "다나", 1), Self.theirs(2, "다나", 20), Self.theirs(3, "다나", 50)])
        let f = Self.flags(lines)
        #expect(f.sender == [true, false, false], "\(f.sender)")
        #expect(f.time == [false, false, true], "\(f.time)")
        #expect(f.starts == [true, false, false])
    }

    @Test("같은 사람이라도 분이 넘어가면 시각은 그 분의 마지막마다 · 사진은 여전히 묶음 첫 말에만")
    func minuteBoundarySplitsTimeNotSender() {
        let lines = GroupsRules.chatLines([Self.theirs(1, "다나", 10), Self.theirs(2, "다나", 59), Self.theirs(3, "다나", 61), Self.theirs(4, "다나", 70)])
        let f = Self.flags(lines)
        #expect(f.sender == [true, false, false, false])
        #expect(f.time == [false, true, false, true], "\(f.time)")
    }

    @Test("사이에 다른 사람 말이 끼면 묶음이 끊긴다 — 다시 말한 사람은 사진 · 별명이 다시 선다")
    func otherSpeakerBreaksRun() {
        let lines = GroupsRules.chatLines([Self.theirs(1, "다나", 1), Self.theirs(2, "민준", 2), Self.theirs(3, "다나", 3)])
        let f = Self.flags(lines)
        #expect(f.sender == [true, true, true])
        #expect(f.time == [true, true, true])
        #expect(f.starts == [true, true, true])
    }

    @Test("내 말은 사진 · 별명 없음 · 같은 분 묶음은 마지막에만 시각 · 내 말이 남의 묶음을 끊는다 · 보내지 못한 줄은 따로")
    func mineHasNoSenderAndBreaksRuns() {
        let lines = GroupsRules.chatLines([Self.theirs(1, "다나", 1), Self.mine(2, 2), Self.mine(3, 3), Self.theirs(4, "다나", 4),
                                           Self.mine(5, 5), Self.mine(6, 6, failed: true)])
        let f = Self.flags(lines)
        #expect(f.sender == [true, false, false, true, false, false], "\(f.sender)")
        #expect(f.time == [true, false, true, true, true, true], "\(f.time)")
        #expect(f.starts == [true, true, false, true, true, true], "\(f.starts)")
    }

    @Test("탈퇴한 사람(id 없음)은 이어져도 묶지 않는다 — 두 사람이 한 사람처럼 붙지 않게")
    func deletedSendersNeverJoin() {
        let lines = GroupsRules.chatLines([Self.theirs(1, nil, 1), Self.theirs(2, nil, 2)])
        #expect(Self.flags(lines).sender == [true, true])
        #expect(Self.flags(lines).time == [true, true])
        #expect(GroupsRules.chatLines([]).isEmpty)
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
            if case .chatSend(_, let body, _) = write { sent.mutate { $0.append(body) } }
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
        #expect(compact.contains("letmessages=groups.roomMessages[groupID]??[]") && compact.contains("GroupsRules.chatLines(messages)"),
                "대화방이 묶음 규칙을 쓰지 않는다")
        #expect(compact.contains("cachesPhoto:true"), "보내는 사람 사진이 캐시를 거치지 않는다")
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
