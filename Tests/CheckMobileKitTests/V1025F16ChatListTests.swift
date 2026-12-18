@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 〔1.0.25 · F16〕 대화 목록 시각 · 탈퇴한 사람 얼굴을 세 기기 하나로(대표 #d_xmRAvukTIJBd "오늘 시각은 13:58, 탈퇴한 사람은 '탈' 글자").
// 정본 안드로이드 판 14(af53418b · `.claude/feature-survey-1206/android/android-v14-f16-done.md`) · 공용 규칙 `ChatListTime` · `DeletedPersonFace`
// (맥 3790ac3e 를 cherry-pick — 그 정답표 시험 `ChatListTimeCasesTests` 는 checkTests 에서 돈다). 여기는 **아이폰 배선**만 잰다:
// 1:1 목록 줄 · 그룹 대화방 목록 줄이 그 규칙을 지나는가 · 탈퇴한 상대 얼굴이 사진 · 캐릭터 표를 안 보는가.
//
// 기기 시간대: 규칙은 한국 달력을 못 박는다. 이 맥은 한국 시간대라 `TZ=America/Los_Angeles swift test --filter V1025F16` 로도 돌린다
// (시험 안에서 `NSTimeZone.default` 를 바꾸지 않는다 — 나란히 도는 남의 시험이 `Calendar.current` 를 읽는다).

private enum F16 {
    struct Case {
        let id: String
        let now: Date
        let at: Date
        let expected: String
        let note: String
    }

    /// 세 기기 공용 정답표(맥 · 안드로이드와 같은 파일). 기대값을 이 파일에 베끼지 않는다.
    static func cases() throws -> [Case] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tests/checkTests/Fixtures/chat-list-time/cases.tsv")
        let raw = try String(contentsOf: url, encoding: .utf8)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        var header: [String]?
        var out: [Case] = []
        for line in raw.split(separator: "\n", omittingEmptySubsequences: true) where !line.hasPrefix("#") {
            let cells = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard let columns = header else { header = cells; continue }
            func cell(_ name: String) throws -> String {
                let index = try #require(columns.firstIndex(of: name), "정답표에 \(name) 열이 없다")
                return try #require(index < cells.count ? cells[index] : nil, "\(name) 칸이 비었다: \(line)")
            }
            out.append(Case(id: try cell("id"),
                            now: try #require(iso.date(from: try cell("now_kst"))),
                            at: try #require(iso.date(from: try cell("at_utc"))),
                            expected: try cell("expected_24h"),
                            note: try cell("note")))
        }
        return out
    }

    /// 1.0.24 까지의 1:1 목록 규칙(같은 날 → 시각, 아니면 날짜 줄 꼴) — 기준선.
    static func oldListRule(_ date: Date, now: Date) -> String {
        let calendar = MobileRelativeTime.kst
        if calendar.isDate(date, inSameDayAs: now) { return MessageThreadBuilder.clockText(date, calendar: calendar) }
        return MessageThreadBuilder.dayLabel(date, now: now, calendar: calendar)
    }

    static func kst(_ text: String) -> Date {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: text)!
    }

    static func entry(_ id: String, peer: String, at: Date) -> MessageHistoryEntry {
        MessageHistoryEntry(id: id, peerUserID: peer, peerName: peer.uppercased(), peerAvatarURL: nil, body: id,
                            createdAt: at, isMine: false, readByPeer: nil, isUnread: false)
    }
}

@Suite("1.0.25 F16 — 목록 시각이 공용 규칙을 지난다")
struct V1025F16ListTimeTests {
    @Test("정답표 18줄: 1:1 · 그룹 대화방 목록이 쓰는 MessagesListRules.timeText 가 expected_24h 와 같다(기준선: 옛 두 규칙은 갈린다)")
    func tableThroughPhoneRule() throws {
        let rows = try F16.cases()
        #expect(rows.count == 18, "정답표가 \(rows.count)줄이다")
        for row in rows {
            let text = MessagesListRules.timeText(row.at, now: row.now)
            #expect(text == row.expected, "\(row.id) \(row.note): '\(text)' ≠ '\(row.expected)' (기기 시간대 \(TimeZone.current.identifier))")
        }
        // 기준선 — 옛 1:1 규칙 · 옛 그룹 대화방 줄('방금' · 'N분 전')은 표와 갈린다(위 단언이 우연히 초록이 아님).
        #expect(rows.contains { F16.oldListRule($0.at, now: $0.now) != $0.expected }, "옛 1:1 규칙도 표와 같다 — 기준선이 안 된다")
        #expect(rows.contains { MobileRelativeTime.text(for: $0.at, now: $0.now) != $0.expected }, "옛 그룹 줄 규칙도 표와 같다")
    }

    @Test("1:1 목록 줄: 기기 시계가 느려 내일 날짜로 온 글은 시각 · 지난해 글은 해까지(줄 재료 → 표시값 그대로)")
    func threadRowsUseSharedRule() {
        let now = F16.kst("2026-12-08T13:58:00+09:00")
        let ahead = F16.kst("2026-12-09T00:10:00+09:00")
        let lastYear = F16.kst("2025-12-04T10:00:00+09:00")
        let yesterday = F16.kst("2026-12-07T23:59:00+09:00")
        let threads = [
            MessageThread(peerUserID: "a", peerName: "가", peerAvatarURL: nil, messages: [F16.entry("a1", peer: "a", at: ahead)]),
            MessageThread(peerUserID: "b", peerName: "나", peerAvatarURL: nil, messages: [F16.entry("b1", peer: "b", at: lastYear)]),
            MessageThread(peerUserID: "c", peerName: "다", peerAvatarURL: nil, messages: [F16.entry("c1", peer: "c", at: yesterday)]),
        ]
        let rows = MessagesThreadListRules.rows(threads: threads, pokes: [], chronology: [:], messageUnreadPeerIDs: [], pokeUnreadPeerIDs: [],
                                                unreadCounts: [:], workingPeerIDs: [], workKnown: false, now: now)
        let byPeer = Dictionary(uniqueKeysWithValues: rows.map { ($0.peerUserID, $0.timeText) })
        #expect(byPeer["a"] == "00:10", "\(byPeer)")
        #expect(byPeer["b"] == "2025. 12. 4.", "\(byPeer)")
        #expect(byPeer["c"] == "어제", "\(byPeer)")
        // 기준선: 옛 규칙이면 앞선 글은 날짜 · 지난해 글은 해 없이 섰다.
        #expect(F16.oldListRule(ahead, now: now) != "00:10" && F16.oldListRule(lastYear, now: now) != "2025. 12. 4.")
    }
}

@MainActor
@Suite("1.0.25 F16 — 자리 계약(주석 걷고)")
struct V1025F16WiringContractTests {
    static func code(_ relative: String) throws -> String {
        try IntegrationContractTests.code(relative)
    }

    static func block(of marker: String, in source: String) throws -> String {
        let hit = try #require(source.range(of: marker), "'\(marker)' 를 못 찾았다(이름이 바뀌었나)")
        var depth = 0
        var started = false
        var out = ""
        for character in source[hit.upperBound...] {
            if character == "{" { depth += 1; started = true }
            if started { out.append(character) }
            if character == "}" {
                depth -= 1
                if started && depth == 0 { break }
            }
        }
        return out
    }

    @Test("그룹 대화방 목록 줄 시각 = MessagesListRules.timeText(1:1 줄과 같은 함수) — 상대 시각('방금' · 'N분 전') 아님")
    func groupRowTime() throws {
        let views = try Self.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift")
        let row = try Self.block(of: "private struct GroupChatRow: View", in: views)
        // 〔1.0.26 · 새 줄〕 시각은 한 번 만들어 오른쪽 열(`Text(timeText)`)과 읽는 말(`chatRowAccessibilityText`)이 같이 쓴다.
        #expect(row.contains("let timeText = row.lastAt.map { at in MessagesListRules.timeText(at, now: now) }") && row.contains("Text(timeText)"),
                "그룹 대화방 줄이 공용 시각을 안 쓴다")
        #expect(!row.contains("MobileRelativeTime"), "그룹 대화방 줄에 상대 시각이 남았다")
        let rules = try Self.code("Sources/CheckMobileKit/Messages/MessagesRules.swift")
        let listRules = try Self.block(of: "static func timeText(_ date: Date, now: Date, calendar: Calendar = ChatListTime.calendar) -> String", in: rules)
        #expect(listRules.contains("ChatListTime.text(date: date, now: now, calendar: calendar)"), "목록 규칙이 공용 ChatListTime 을 안 부른다")
    }

    @Test("탈퇴한 상대 얼굴: 1:1 목록 줄 · 1:1 머리가 DeletedPersonFace 로 열쇠 · 사진을 비우고 이름 · 색 씨앗 = '탈퇴한 사용자'")
    func deletedFaceWiring() throws {
        let tab = try Self.code("Sources/CheckMobileKit/Messages/MessagesTab.swift")
        let list = try Self.block(of: "struct MessagesListView: View", in: tab)
        #expect(list.contains("peerDeleted: store.isPeerDeleted(row.peerUserID))"), "목록이 줄에 탈퇴를 안 넘긴다 — 기본값 false 로 조용히 캐릭터가 선다")
        let row = try Self.block(of: "struct MessagesThreadRow: View", in: tab)
        #expect(row.contains("name: peerDeleted ? DeletedPersonFace.name : row.peerName"))
        #expect(row.contains("url: DeletedPersonFace.photoURL(row.peerAvatarURL, deleted: peerDeleted)"))
        #expect(row.contains("userID: DeletedPersonFace.lookupUserID(row.peerUserID, deleted: peerDeleted)"))
        #expect(!row.contains("userID: row.peerUserID"), "줄 얼굴이 규칙을 건너뛰고 상대 id 로 표를 찾는다")

        let conversation = try Self.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift")
        #expect(conversation.contains("let peerDeleted = store.isPeerDeleted(peerID)"))
        #expect(conversation.contains("name: peerDeleted ? DeletedPersonFace.name : avatarName"))
        #expect(conversation.contains("url: DeletedPersonFace.photoURL(avatarURL, deleted: peerDeleted)"))
        #expect(conversation.contains("userID: DeletedPersonFace.lookupUserID(peerID, deleted: peerDeleted)"))
        let headFace = try #require(conversation.range(of: "ToolbarItem(placement: .principal)"), "머리 자리를 못 찾았다")
        let head = try Self.block(of: "Group", in: String(conversation[headFace.upperBound...]))
        #expect(head.contains("PersonAvatar(") && !head.contains("userID: peerID,"), "머리 얼굴이 규칙을 건너뛰고 상대 id 로 표를 찾는다")

        // 그룹 대화방 보낸 사람은 이미 '탈' — 탈퇴 글이면 보낸 사람 칸(이름 · id · 사진 · 착용값)을 통째로 비운다.
        let mapping = try Self.code("Sources/CheckMobileKit/Groups/GroupsServerMapping.swift")
        #expect(mapping.contains("let sender = message.fromDeleted == true ? nil : message.from"))
        #expect(GroupsText.deletedUser == DeletedPersonFace.name, "그룹 '탈퇴한 사용자'와 1:1 이름이 갈렸다(글자 · 색 씨앗)")
    }

    @Test("얼굴 규칙: 표가 탈퇴한 상대의 옛 착용값을 알아도 이니셜(기준선: 탈퇴 전이면 캐릭터)")
    func faceRule() throws {
        let gone = "00000000-0000-4000-8000-0000000f1625"
        let table = AppUserCharacterDirectory(knownIDs: ["fox"], rows: [AppUserCharacterRow(userId: gone, character: "fox")])
        let photo = try #require(URL(string: "https://example.invalid/p.png"))
        #expect(table.avatar(for: DeletedPersonFace.lookupUserID(gone, deleted: true),
                             photoURL: DeletedPersonFace.photoURL(photo, deleted: true), characterHint: nil) == .initials)
        #expect(table.avatar(for: DeletedPersonFace.lookupUserID(gone, deleted: false), photoURL: nil, characterHint: nil) == .character("fox"))
    }
}

@MainActor
@Suite("1.0.25 F16 — 탈퇴 판정(스토어)", .serialized)
struct V1025F16StoreTests {
    nonisolated static let gone = "peer-gone"
    nonisolated static let alive = "peer-alive"
    nonisolated static let readOnly = "peer-readonly"

    @Test("isPeerDeleted: 서버 대화 목록이 peer_deleted 를 실은 상대만 · 읽기만 판정과 같은 사실")
    func isPeerDeletedFollowsServer() async {
        let base = MessagesHarness.base
        let h = await MessagesHarness.make { server in
            server.setRows([])
            server.override(MessagesRecentThreadRules.rpcName) { _ in
                .json("[" + [
                    V1023RecentThreadsTests.threadRow(Self.alive, name: "살아 있음", body: "안녕", epochSeconds: base - 86_400),
                    V1023RecentThreadsTests.threadRow(Self.gone, name: "떠난 사람", body: "잘 지내", epochSeconds: base - 2 * 86_400,
                                                      canSend: false, peerDeleted: true),
                    V1023RecentThreadsTests.threadRow(Self.readOnly, name: "읽기만", body: "예전 말", epochSeconds: base - 3 * 86_400,
                                                      canSend: false),
                ].joined(separator: ",") + "]")
            }
        }
        defer { h.tearDown() }
        h.store.listDidAppear()
        await h.settle()
        _ = await baseWaitUntil { !h.store.recentThreadsInFlight }
        await h.settle()
        #expect(h.store.isPeerDeleted(Self.gone))
        #expect(!h.store.isPeerDeleted(Self.alive))
        #expect(!h.store.isPeerDeleted("peer-unknown"))
        #expect(!h.store.isPeerDeleted(Self.readOnly) && h.store.readOnlyBlock(for: Self.readOnly) == .readOnly, "읽기만 상대를 탈퇴로 봤다")
        #expect(h.store.readOnlyBlock(for: Self.gone) == .peerDeleted)
        // 목록 줄의 이름도 '탈퇴한 사용자'(얼굴 이름과 같은 상수).
        let rows = h.store.threadItems(now: h.store.context.clock.now())
        #expect(rows.first { $0.peerUserID == Self.gone }?.peerName == DeletedPersonFace.name)
    }
}
