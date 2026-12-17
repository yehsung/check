import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 이모지 반응 · 경합〕 누르는 동안 떠난 다시 읽기가 **답보다 늦게** 와도 답의 칩을 덮지 않는다(그룹 대화방 · 1:1).
/// 맥 0.4.6 이 고친 구멍(`touchMessageReaction` 두 번 — 누를 때 · 답을 적을 때 · 맥 시험 `ReactionsMessageMacTests.staleReadKeepsAnswer` ·
/// 그룹 '늦은 읽기 덮음'). 예전 아이폰은 '반응 시계'를 누를 때만 올려, 누른 뒤 떠난 읽기가 답 뒤에 오면 방금 단 칩이 잠깐 사라졌다 다시 생겼다.
/// 차례: 누름(답 잠금) → 다시 읽기가 떠남(그때 서버 값 = 반응 전) → 답 → 늦은 읽기 도착 → 칩은 답 그대로 · 그 뒤에 떠난 읽기는 서버 값.
@MainActor
@Suite("1.0.25 — 반응: 누르는 동안 떠난 읽기가 답보다 늦게 와도 답을 덮지 않는다(그룹 · 1:1)", .serialized)
struct V1025ReactionStaleReadTests {
    private static func chip(_ kind: ChatReactionKind, _ count: Int, mine: Bool = false) -> ChatReactionChip {
        ChatReactionChip(kind: kind, count: count, mine: mine)
    }

    // MARK: 1:1

    @Test("1:1 — 누른 뒤 떠난 읽기가 답 뒤에 와도 답의 칩 · 다른 말은 읽은 값 · 답 뒤에 떠난 읽기는 서버 값")
    func directStaleReadKeepsAnswer() async {
        let f = V1025ChatReactionsTests.Fake()
        let s = f.store
        s.gateOpen = true
        let answer = [Self.chip(.heart, 1, mine: true)]

        let writeGate = BaseGate()
        f.writeGate = writeGate
        f.writes = [.applied(answer)]
        let press = Task { await s.react(messageID: "m1", kind: .heart) }
        #expect(await baseWaitUntil { s.isBusy("m1") && writeGate.arrivals == 1 })

        // 누른 뒤 떠난 읽기 — 서버엔 아직 반응이 적히기 전(m1 빈 칩) · m2 는 상대가 단 반응.
        let readGate = BaseGate()
        f.readGate = readGate
        f.reads = [.ok(["m1": [], "m2": [Self.chip(.check, 1)]])]
        let staleRead = Task { await s.refreshRecent() }
        #expect(await baseWaitUntil { readGate.arrivals == 1 })

        writeGate.open()
        #expect(await press.value)
        #expect(s.chips(for: "m1") == answer, "답의 칩으로 바꾸지 않았다")
        readGate.open()
        await staleRead.value
        #expect(s.chips(for: "m1") == answer, "답보다 늦게 온 읽기가 답의 칩을 덮었다: \(s.chips(for: "m1"))")
        #expect(s.chips(for: "m2") == [Self.chip(.check, 1)], "기준선: 다른 말은 읽은 값")

        // 답 뒤에 떠난 읽기는 서버 값을 따른다.
        f.readGate = nil
        f.reads = [.ok(["m1": [Self.chip(.heart, 2, mine: true)], "m2": []])]
        await s.refreshRecent()
        #expect(s.chips(for: "m1") == [Self.chip(.heart, 2, mine: true)], "답 뒤에 떠난 읽기를 버렸다")
    }

    @Test("1:1 — 실패로 되돌린 뒤에도 누르는 동안 떠난 읽기는 되돌린 칩을 덮지 않는다(맥 1:1 과 같다 — 답이 오면 성패와 상관없이 시계를 올린다)")
    func directStaleReadKeepsRevert() async {
        let f = V1025ChatReactionsTests.Fake()
        let s = f.store
        s.gateOpen = true

        let writeGate = BaseGate()
        f.writeGate = writeGate
        f.writes = [.failed]
        let press = Task { await s.react(messageID: "m1", kind: .heart) }
        #expect(await baseWaitUntil { s.isBusy("m1") && writeGate.arrivals == 1 })
        let readGate = BaseGate()
        f.readGate = readGate
        f.reads = [.ok(["m1": [Self.chip(.heart, 1, mine: true)]])]
        let staleRead = Task { await s.refreshRecent() }
        #expect(await baseWaitUntil { readGate.arrivals == 1 })

        writeGate.open()
        #expect(!(await press.value))
        #expect(s.chips(for: "m1").isEmpty, "실패했는데 되돌리지 않았다")
        readGate.open()
        await staleRead.value
        #expect(s.chips(for: "m1").isEmpty, "되돌린 뒤 늦게 온 읽기가 칩을 덮었다: \(s.chips(for: "m1"))")
    }

    // MARK: 그룹 대화방

    /// 가짜 서버 — 읽기는 **떠날 때**의 서버 값을 들고 가고(늦은 읽기), 문이 있으면 그 앞에서 기다린다.
    @MainActor
    final class Room {
        static let groupID = "g-rx"
        // 스크래치 경로(절대 경로) — ~/Library/Preferences 에 떨어지지 않게(`PreferencesLeakGateTests`). 스위트가 .serialized 이고
        // `defaults` 가 부를 때마다 비우므로 시험마다 빈 값에서 시작한다.
        let store = GroupsStore(defaults: MobileTestScratch.defaults("v1025-rx-stale"))
        /// 서버의 지금 반응(글 id → 칩). 없는 글은 빈 칩.
        var server: [Int64: [ChatReactionChip]] = [:]
        var answer: ChatReactionOutcome = .failed
        var readGate: BaseGate?
        var writeGate: BaseGate?

        init() {
            store.chatReactionsOpen = true
            store.readCall = { [unowned self] read in
                let snapshot: GroupReadResult
                switch read {
                case .chatPage(_, let before) where before == nil:
                    snapshot = .chatPage(self.messages([1, 2, 3]), hasMore: false)
                case .chatItems(_, let ids):
                    snapshot = .chatItems(self.messages(ids), requested: ids)
                default:
                    snapshot = .failed
                }
                if let gate = self.readGate { await gate.wait() }
                return snapshot
            }
            store.writeCall = { [unowned self] write in
                guard case .chatReact = write else { return .ok }
                if let gate = self.writeGate { await gate.wait() }
                return .chatReact(self.answer)
            }
        }

        func messages(_ ids: [Int64]) -> [GroupChatMessageState] {
            ids.sorted().map { id in
                GroupChatMessageState(id: id, isMine: false, senderName: "다나", kind: .text("글 \(id)"),
                                      sentAt: Date(timeIntervalSince1970: 1_780_000_000 + Double(id)), senderID: "u-dana",
                                      reactions: server[id] ?? [])
            }
        }

        func reactions(_ id: Int64) -> [ChatReactionChip]? {
            store.roomMessages[Self.groupID]?.first { $0.id == id }?.reactions
        }
    }

    /// 대화방 글을 다시 읽는 세 길 — 첫 쪽(방 열기 · 실시간 team_chat) · team_chat_items(가리기 · not_found 뒤) · 받아 둔 글(실시간 team_chat_update).
    enum ReadPath: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case firstPage, items, loadedItems
        var testDescription: String { rawValue }

        @MainActor
        func run(_ store: GroupsStore) async {
            switch self {
            case .firstPage: await store.loadRoom(Room.groupID, markRead: false)
            case .items: await store.reloadItems(Room.groupID, ids: [1, 2, 3])
            case .loadedItems: await store.reloadLoadedItems(Room.groupID)
            }
        }
    }

    @Test("그룹 — 누른 뒤 떠난 다시 읽기가 답 뒤에 와도 답의 칩(늦은 읽기 덮음) · 다른 글 · 다른 칸은 읽은 값 · 답 뒤에 떠난 읽기는 서버 값",
          arguments: ReadPath.allCases)
    func groupStaleReadKeepsAnswer(_ path: ReadPath) async {
        let room = Room()
        let store = room.store
        let g = Room.groupID
        await store.loadRoom(g, markRead: false)
        #expect(store.roomMessages[g]?.map(\.id) == [1, 2, 3])
        let answer = [Self.chip(.wow, 1, mine: true)]

        let writeGate = BaseGate()
        room.writeGate = writeGate
        room.answer = .applied(answer)
        let press = Task { await store.react(g, messageID: 2, kind: .wow) }
        #expect(await baseWaitUntil { store.reactingMessageIDs.contains(2) && writeGate.arrivals == 1 })

        // 누른 뒤 떠난 다시 읽기 — 서버엔 아직 반응이 적히기 전(글 2 빈 칩) · 글 1 은 다른 사람이 단 반응.
        room.server[1] = [Self.chip(.check, 1)]
        let readGate = BaseGate()
        room.readGate = readGate
        let staleRead = Task { await path.run(store) }
        #expect(await baseWaitUntil { readGate.arrivals == 1 })

        writeGate.open()
        #expect(await press.value)
        #expect(room.reactions(2) == answer, "답의 칩으로 바꾸지 않았다")
        room.server[2] = answer
        readGate.open()
        await staleRead.value
        #expect(room.reactions(2) == answer, "답보다 늦게 온 읽기가 답의 칩을 덮었다(\(path)): \(room.reactions(2) ?? [])")
        #expect(room.reactions(1) == [Self.chip(.check, 1)], "기준선: 다른 글은 읽은 값")
        #expect(store.roomMessages[g]?.map(\.id) == [1, 2, 3])

        // 답 뒤에 떠난 읽기는 서버 값을 따른다(그 사이 다른 사람도 같은 반응).
        room.readGate = nil
        room.server[2] = [Self.chip(.wow, 2, mine: true)]
        await path.run(store)
        #expect(room.reactions(2) == [Self.chip(.wow, 2, mine: true)], "답 뒤에 떠난 읽기를 버렸다(\(path))")
    }

    @Test("그룹 — 실패면 되돌리고, 누르는 동안 떠난 읽기는 서버 값을 그대로 보인다(맥 그룹과 같다 — 답의 칩을 적을 때만 시계를 올린다)")
    func groupStaleReadAfterFailureShowsServer() async {
        let room = Room()
        let store = room.store
        let g = Room.groupID
        await store.loadRoom(g, markRead: false)

        let writeGate = BaseGate()
        room.writeGate = writeGate
        room.answer = .flood(retryAfterSeconds: nil)
        let press = Task { await store.react(g, messageID: 2, kind: .wow) }
        #expect(await baseWaitUntil { store.reactingMessageIDs.contains(2) && writeGate.arrivals == 1 })
        room.server[2] = [Self.chip(.heart, 1)]
        let readGate = BaseGate()
        room.readGate = readGate
        let staleRead = Task { await store.reloadItems(g, ids: [2]) }
        #expect(await baseWaitUntil { readGate.arrivals == 1 })

        writeGate.open()
        #expect(!(await press.value))
        #expect(room.reactions(2) == [], "실패했는데 되돌리지 않았다")
        readGate.open()
        await staleRead.value
        #expect(room.reactions(2) == [Self.chip(.heart, 1)], "실패 뒤엔 그 사이 읽은 서버 값이 보여야 한다")
    }
}
