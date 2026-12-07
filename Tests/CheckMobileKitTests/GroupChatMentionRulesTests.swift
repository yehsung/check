@testable import CheckCore
import Foundation
import Testing

// 계약: .claude/chat-asks-1206/server/MENTION-contract.md §1 · §2 · §3 · §5 · 대표 결재 #d_KTgASmLvh9MM "추천안대로 만들기".
// 그룹 대화방 '@이름' 부르기의 공용 규칙(맥 0.4.5 가 애플 기기 처음 — 아이폰이 그대로 쓴다). 안드로이드 판 13 `TeamChatMentionRulesTest`(9e583114)의
// 일곱 시험을 **같은 입력 · 같은 답**으로 옮겼다(자리는 UTF-16). 선(디코드 · 요청 바이트) 시험을 더했다.

private let me = "00000000-0000-4000-8000-000000000001"
private let king = "aaaaaaaa-0000-4000-8000-000000000002"
private let king2 = "aaaaaaaa-0000-4000-8000-000000000003"
private let mint = "bbbbbbbb-0000-4000-8000-000000000004"
private let noname = "cccccccc-0000-4000-8000-000000000005"
private let space = "dddddddd-0000-4000-8000-000000000006"
private let blocked = "eeeeeeee-0000-4000-8000-000000000007"

private func decoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}

private func member(_ id: String, _ name: String?) -> GroupBoardMember {
    let nameJSON = name.map { "\"\($0)\"" } ?? "null"
    return try! decoder().decode(GroupBoardMember.self, from: Data(#"{"user_id":"\#(id)","display_name":\#(nameJSON),"avatar_url":null,"character":"fox"}"#.utf8))
}

private let roster = [
    member(me, "나"), member(king, "킹예성"), member(king2, "킹예성2"), member(mint, "민트"),
    member(noname, nil), member(space, "민 지"), member(blocked, "차단된사람"),
]

private typealias R = GroupChatMentionRules

/// UTF-16 자리로 자른다(서버 · 규칙과 같은 잣대).
private func cut(_ text: String, _ start: Int, _ end: Int) -> String {
    (text as NSString).substring(with: NSRange(location: start, length: end - start))
}

/// 말풍선이 그리는 글(이모티콘 폴백 → 서식 조각) — 맥 `ChatMarkdownText.nsAttributed` 의 글자와 같다.
private func drawn(_ body: String, _ format: ChatMarkdownFormat = .full) -> String {
    ChatMarkdownPieces.pieces(AingStickerText.preview(for: body), format: format).map(\.text).joined()
}

@Suite("그룹 대화방 '@이름' — 공용 규칙(안드로이드 판 13 과 같은 답)")
struct GroupChatMentionRulesTests {
    // 없으면: '@' 를 쳐도 목록이 안 뜨거나 · 메일 주소 · 줄 넘김 · 긴 글에서 엉뚱하게 뜬다.
    @Test func activeQueryFindsTheAtBeforeTheCursor() {
        #expect(R.activeQuery("@", cursor: 1) == GroupChatMentionQuery(start: 0, end: 1, text: ""))
        #expect(R.activeQuery("회의 @킹예", cursor: 6) == GroupChatMentionQuery(start: 3, end: 6, text: "킹예"))
        #expect(R.activeQuery("@민 ", cursor: 3) == GroupChatMentionQuery(start: 0, end: 3, text: "민 "), "띄어쓰기가 든 별명도 이어 찾는다")
        #expect(R.activeQuery("me@mail.com", cursor: 6) == nil, "글자 바로 뒤 '@'(메일 꼴)는 부르기가 아니다")
        #expect(R.activeQuery("@킹\n안녕", cursor: 5) == nil, "줄을 넘으면 끝")
        #expect(R.activeQuery("안녕", cursor: 2) == nil)
        let long = String(repeating: "가", count: R.maxQueryLength + 1)
        #expect(R.activeQuery("@" + long, cursor: R.maxQueryLength + 2) == nil)
        #expect(R.activeQuery("@" + String(repeating: "가", count: 24), cursor: 25)?.text == String(repeating: "가", count: R.maxQueryLength))
        #expect(R.activeQuery("@킹예성 안녕 @", cursor: 9) == GroupChatMentionQuery(start: 8, end: 9, text: ""), "커서에 가까운 '@' 가 이긴다")
        #expect(R.activeQuery("@킹", cursor: 9) == nil, "커서가 글 밖이면 없다")
        // UTF-16: 이모지(둘) 뒤의 '@'.
        #expect(R.activeQuery("😀 @민", cursor: 5) == GroupChatMentionQuery(start: 3, end: 5, text: "민"))
    }

    // 없으면: 목록에 내가 · 차단한 사람 · 별명 없는 사람이 뜨거나, 이름 앞부분이 맞는 사람이 뒤로 밀린다.
    @Test func candidatesDropMeBlockedAndNamelessAndPutPrefixFirst() {
        let all = R.candidates(roster, me: me.uppercased(), excluded: [blocked], query: "")
        #expect(all.map(\.name) == ["킹예성", "킹예성2", "민트", "민 지"], "빈 검색어 = 모두(명단 차례)")
        #expect(R.candidates(roster, me: me, excluded: [blocked], query: "킹").map(\.name) == ["킹예성", "킹예성2"])
        #expect(R.candidates(roster, me: me, excluded: [], query: "민").map(\.name) == ["민트", "민 지"])
        #expect(R.candidates(roster, me: me, excluded: [], query: "2").map(\.name) == ["킹예성2"])
        let ordered = [member(king, "가민"), member(mint, "민트")]
        #expect(R.candidates(ordered, me: me, excluded: [], query: "민").map(\.name) == ["민트", "가민"], "앞이 맞는 사람이 먼저")
        #expect(R.candidates(roster, me: me, excluded: [], query: "없는이름").isEmpty)
        #expect(all.first?.userID == king, "id 는 소문자")
        #expect(R.candidates([member(king, "킹예성"), member(king.uppercased(), "킹예성")], me: me, excluded: [], query: "").count == 1)
    }

    // 없으면: 고른 이름이 '@검색어' 를 다 바꾸지 못하거나 · 띄어쓰기가 두 번 들어가거나 · 커서가 엉뚱한 자리로 간다.
    @Test func insertReplacesTheQueryAndPlacesTheCursorAfterTheSpace() throws {
        let q = try #require(R.activeQuery("회의 @킹", cursor: 5))
        let a = R.insert("회의 @킹", query: q, name: "킹예성")
        #expect(a.text == "회의 @킹예성 " && a.cursor == 8)
        let mid = try #require(R.activeQuery("@킹 안녕", cursor: 2))
        let b = R.insert("@킹 안녕", query: mid, name: "킹예성")
        #expect(b.text == "@킹예성 안녕" && b.cursor == 5, "뒤가 이미 띄어쓰기면 한 칸만")
        let tail = try #require(R.activeQuery("@킹안녕", cursor: 2))
        let c = R.insert("@킹안녕", query: tail, name: "킹예성")
        #expect(c.text == "@킹예성 안녕" && c.cursor == 5)
    }

    // 없으면: 고른 뒤 글자를 지운 사람까지 불리거나 · 손으로 친 '@이름'이 불리거나 · 같은 사람이 두 번 · 11명이 나간다.
    @Test func mentionsToSendKeepOnlyPickedNamesStillInTheBody() {
        let picked = [GroupChatPickedMention(userID: king, name: "킹예성"), GroupChatPickedMention(userID: mint, name: "민트"),
                      GroupChatPickedMention(userID: king, name: "킹예성")]
        #expect(R.mentionsToSend("@킹예성 @민트 회의", picked: picked) == [king, mint])
        #expect(R.mentionsToSend("@민트 회의", picked: picked) == [mint], "지운 이름은 빠진다")
        #expect(R.mentionsToSend("@민 지 회의", picked: picked).isEmpty, "손으로 친 이름은 싣지 않는다")
        let many = (0..<12).map { GroupChatPickedMention(userID: "u-\($0)", name: "사람\($0)") }
        let body = many.map { "@" + $0.name }.joined(separator: " ")
        #expect(R.mentionsToSend(body, picked: many).count == R.maxMentions)
        #expect(R.mentionsToSend("@킹예성", picked: [GroupChatPickedMention(userID: king.uppercased(), name: "킹예성")]) == [king], "소문자로")
    }

    // 없으면: 10명을 넘게 고를 수 있거나(서버가 글 전체를 거절) · 이미 부른 사람을 다시 고르는 것까지 막힌다.
    @Test func canPickStopsAtTenNewPeopleButAllowsAlreadyPresentOnes() {
        let ten = (0..<10).map { GroupChatPickedMention(userID: "u-\($0)", name: "사람\($0)") }
        let body = ten.map { "@" + $0.name }.joined(separator: " ")
        #expect(!R.canPick(body, picked: ten, userID: "u-new"))
        #expect(R.canPick(body, picked: ten, userID: "u-3"), "이미 남은 사람은 수가 늘지 않는다")
        let dropFirst = String(body.drop { $0 != " " }.dropFirst())
        #expect(R.canPick(dropFirst, picked: ten, userID: "u-new"), "한 명 지우면 다시 된다")
    }

    // 없으면: 서버 자리가 본문 밖 · '@' 아닌 자리 · 겹친 자리면 엉뚱한 글자가 칠해지거나 앱이 죽는다.
    @Test func validRangesDropOutOfBoundsNonAtAndOverlapping() {
        let body = "@킹예성 회의 @민트"
        let ranges = [
            GroupChatMention(userId: mint, start: 8, length: 3), GroupChatMention(userId: king, start: 0, length: 4),
            GroupChatMention(userId: "x", start: 1, length: 3), GroupChatMention(userId: "y", start: 9, length: 5),
            GroupChatMention(userId: "z", start: 0, length: 0), GroupChatMention(userId: "w", start: -1, length: 2),
        ]
        #expect(R.validRanges(body, mentions: ranges).map(\.userId) == [king, mint], "start 차례")
        #expect(cut(body, 5, 7) == "회의")
        let nonAt = [GroupChatMention(userId: king, start: 0, length: 4), GroupChatMention(userId: "v", start: 5, length: 2),
                     GroupChatMention(userId: mint, start: 8, length: 3)]
        #expect(R.validRanges(body, mentions: nonAt).map(\.userId) == [king, mint], "'@' 아닌 자리는 버린다")
    }

    // 없으면: 굵게 · 링크 · 이모티콘 글자를 그리며 글자 자리가 밀려 엉뚱한 글자가 칠해진다(계약 §2).
    @Test func drawnRangesFollowMarkdownAndStickerFallback() {
        let plain = "😀 @킹예성 안녕"
        #expect(R.drawnRanges(body: plain, drawn: drawn(plain), mentions: [GroupChatMention(userId: king, start: 3, length: 4)])
                == [GroupChatDrawnMention(userID: king, start: 3, end: 7)])
        #expect(cut(plain, 3, 7) == "@킹예성", "이모지 = UTF-16 둘")

        let bold = "**공지** @킹예성 @민트"
        let d = drawn(bold)
        #expect(d == "공지 @킹예성 @민트")
        let got = R.drawnRanges(body: bold, drawn: d, mentions: [GroupChatMention(userId: king, start: 7, length: 4),
                                                                    GroupChatMention(userId: mint, start: 12, length: 3)])
        #expect(got.map { cut(d, $0.start, $0.end) } == ["@킹예성", "@민트"])

        let twice = "**a** @민트 그리고 @민트"
        let dt = drawn(twice)
        let lastInBody = (twice as NSString).range(of: "@민트", options: .backwards).location
        let second = R.drawnRanges(body: twice, drawn: dt, mentions: [GroupChatMention(userId: mint, start: lastInBody, length: 3)])
        #expect(second.map(\.start) == [(dt as NSString).range(of: "@민트", options: .backwards).location])

        let link = "[보기](https://a.example/@mint) @mint"
        let dl = drawn(link)
        #expect(dl.components(separatedBy: "@mint").count - 1 == 1, "주소는 그리지 않는다: \(dl)")
        let inURL = (link as NSString).range(of: "@mint").location
        #expect(R.drawnRanges(body: link, drawn: dl, mentions: [GroupChatMention(userId: mint, start: inURL, length: 5)]).isEmpty,
                "본문 · 그린 글의 수가 다르면 버린다")

        let off = drawn(bold, .linksOnly)
        #expect(off == bold)
        #expect(R.drawnRanges(body: bold, drawn: off, mentions: [GroupChatMention(userId: king, start: 7, length: 4)])
                == [GroupChatDrawnMention(userID: king, start: 7, end: 11)])
    }

    // 없으면: 서버 칸 하나가 틀린 모양이면 대화방 쪽 · 안 읽음 목록 전체가 안 읽힌다.
    @Test func mentionFieldsAreReadLeniently() throws {
        let page = #"{"status":"ok","items":[{"message_id":1,"body":"@민트 안녕","mentions":[{"user_id":"\#(mint)","start":0,"length":3},{"user_id":5},"x"],"mentions_me":true},{"message_id":2,"body":"b","mentions":"oops","mentions_me":"yes"},{"message_id":3,"body":"c"},{"message_id":4,"body":null,"hidden":true,"mentions":[{"user_id":"\#(mint)","start":0,"length":3}],"mentions_me":true}],"next":null}"#
        let decoded = try decoder().decode(GroupChatPage.self, from: Data(page.utf8))
        let items = try #require(decoded.items)
        #expect(items.count == 4)
        #expect(items[0].mentionRanges == [GroupChatMention(userId: mint, start: 0, length: 3)] && items[0].callsMe)
        #expect(items[1].mentionRanges.isEmpty && !items[1].callsMe, "모양이 틀린 칸은 없는 것으로")
        #expect(items[2].mentions == nil && !items[2].callsMe, "옛 서버(칸 없음)")
        #expect(items[3].mentionRanges.isEmpty && !items[3].callsMe, "가린 글은 칠하지 않는다")

        let unread = #"{"status":"ok","items":[{"team_id":"t1","unread":3,"mentions_unread":1,"last":{"message_id":9,"preview":"@나","mentions_me":true}},{"team_id":"t2","unread":1,"mentions_unread":"many","last":{"message_id":8,"mentions_me":3}},{"team_id":"t3","unread":0}]}"#
        let list = try #require(try decoder().decode(GroupChatUnreadList.self, from: Data(unread.utf8)).items)
        #expect(list.map(\.mentionsUnread) == [1, nil, nil])
        #expect(list[0].last?.mentionsMe?.value == true && list[1].last?.mentionsMe?.value == false && list[2].last == nil)
    }

    // 없으면: 고른 사람이 없을 때도 p_mentions 키가 실려 옛 바이트가 바뀌거나(서버 적용 전이면 404), 고른 사람이 안 실린다.
    @Test func sendRequestCarriesMentionsOnlyWhenPicked() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        let plain = String(decoding: try encoder.encode(TeamChatSendRequest(pTeamId: "t", pBody: "안녕", pClientMessageId: "c")), as: UTF8.self)
        #expect(plain == #"{"p_body":"안녕","p_client_message_id":"c","p_team_id":"t"}"#)
        let called = String(decoding: try encoder.encode(TeamChatSendRequest(pTeamId: "t", pBody: "@민트", pClientMessageId: "c",
                                                                              pMentions: [mint])), as: UTF8.self)
        #expect(called == #"{"p_body":"@민트","p_client_message_id":"c","p_mentions":["\#(mint)"],"p_team_id":"t"}"#)
        #expect(RPCStatus(rawValue: "too_many_mentions") == .tooManyMentions)
        #expect(GroupChatMentionText.tooMany == "한 글에 10명까지 부를 수 있어요")
    }
}
