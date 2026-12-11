import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · A05〕 1:1 대화마다 알림 끄기 — 안드로이드 판 13(9b6f0b63)과 같은 규칙. 계약 `server/A05-message-mute-contract.md`.
@MainActor
@Suite("1.0.24 — 1:1 대화별 알림 끄기(A05)", .serialized)
struct V1024MessageMuteTests {
    static let peer = "Peer-ABC"

    /// 읽기 · 쓰기를 손으로 쥔 스토어(답을 시험이 정하고, 문을 열 때까지 붙잡을 수 있다).
    @MainActor
    final class Fake {
        var reads: [MessageMuteStore.ReadResult] = []
        var writes: [MessageMuteStore.WriteResult] = []
        var readGate: BaseGate?
        var writeGate: BaseGate?
        var noticeGate = BaseGate()
        private(set) var readCount = 0
        private(set) var written: [(String, Bool)] = []
        let store: MessageMuteStore

        init() {
            store = MessageMuteStore()
            store.read = { [unowned self] in
                self.readCount += 1
                if let gate = self.readGate { await gate.wait() }
                return self.reads.isEmpty ? .failed : self.reads.removeFirst()
            }
            store.write = { [unowned self] peer, muted in
                self.written.append((peer, muted))
                if let gate = self.writeGate { await gate.wait() }
                return self.writes.isEmpty ? .failed : self.writes.removeFirst()
            }
            let gate = noticeGate
            store.sleep = { _ in await gate.wait() }
        }
    }

    @Test("읽기: ok 전 · 실패면 종 없음 · ok 면 섬(대문자 id 도 알아봄) · 섰다가 실패하면 그대로 · 함수 없음이면 숨겼다가 다음 열기에서 다시")
    func readRules() async {
        let f = Fake()
        let s = f.store
        #expect(!s.showsBell(for: Self.peer, me: "me", peerDeleted: false), "읽기 전에 종이 섰다")
        f.reads = [.failed]
        await s.refresh()
        #expect(!s.showsBell(for: Self.peer, me: "me", peerDeleted: false), "읽기 실패인데 종이 섰다(모름)")

        f.reads = [.ok(["PEER-abc", "other"])]
        await s.refresh()
        #expect(s.showsBell(for: Self.peer, me: "me", peerDeleted: false))
        #expect(s.isMuted("peer-abc") && s.isMuted(Self.peer), "대소문자가 달라 끈 상대를 못 알아봤다")
        #expect(!s.showsBell(for: Self.peer, me: "PEER-abc", peerDeleted: false), "나 자신에게 종")
        #expect(!s.showsBell(for: Self.peer, me: "me", peerDeleted: true), "탈퇴한 상대에게 종")

        f.reads = [.failed]
        await s.refresh()
        #expect(s.showsBell(for: Self.peer, me: "me", peerDeleted: false) && s.isMuted(Self.peer), "섰던 종이 읽기 실패로 사라지거나 바뀌었다")

        f.reads = [.missing]
        await s.refresh()
        #expect(!s.showsBell(for: Self.peer, me: "me", peerDeleted: false), "함수 없음인데 종이 남았다")
        f.reads = [.ok([])]
        await s.refresh()
        #expect(s.showsBell(for: Self.peer, me: "me", peerDeleted: false) && !s.isMuted(Self.peer), "다음 열기에서 다시 묻지 않았다")
        #expect(f.readCount == 5)
    }

    @Test("누르기: 곧바로 바뀜 → ok 면 서버 값 · 한 줄 / 거절 · 실패면 되돌리고 빨간 줄 / 취소는 조용히 되돌림 / 함수 없음은 되돌리고 종 숨김")
    func toggleRules() async {
        let f = Fake()
        let s = f.store
        f.reads = [.ok([])]
        await s.refresh()

        f.writes = [.ok(nil)]
        await s.toggle(Self.peer)
        #expect(s.isMuted(Self.peer) && f.written.last! == (Self.peer, true))
        #expect(s.notice?.text == "이 대화 알림을 껐어요" && s.notice?.isError == false)

        f.writes = [.ok(true)]   // 서버가 '아직 꺼짐'이라 답하면 그 값을 들인다
        await s.toggle(Self.peer)
        #expect(f.written.last! == (Self.peer, false))
        #expect(s.isMuted(Self.peer) && s.notice?.text == "이 대화 알림을 껐어요", "응답 muted 를 들이지 않았다")

        f.writes = [.rejected]
        await s.toggle(Self.peer)
        #expect(s.isMuted(Self.peer), "거절인데 되돌리지 않았다")
        #expect(s.notice == MessageMuteStore.Notice(text: "알림 설정을 바꾸지 못했어요. 잠시 후 다시 시도해 주세요", isError: true, serial: 3))

        f.writes = [.failed]
        await s.toggle(Self.peer)
        #expect(s.isMuted(Self.peer) && s.notice?.isError == true && s.notice?.serial == 4)

        f.writes = [.cancelled]
        await s.toggle(Self.peer)
        #expect(s.isMuted(Self.peer) && s.notice?.serial == 4, "취소에 글을 띄웠다")

        f.writes = [.missing]
        await s.toggle(Self.peer)
        #expect(s.isMuted(Self.peer) && !s.showsBell(for: Self.peer, me: "me", peerDeleted: false) && s.notice?.serial == 4,
                "함수 없음: 되돌리고 종을 숨기고 글은 없다")
        f.noticeGate.open()
    }

    @Test("왕복 하나: 날아가는 동안 같은 상대 종은 잠김 · 다른 상대는 됨 / 읽기가 날아가는 사이 누른 상대는 늦게 온 목록이 덮지 않는다")
    func inFlightAndLateRead() async {
        let f = Fake()
        let s = f.store
        f.reads = [.ok([])]
        await s.refresh()

        let gate = BaseGate()
        f.writeGate = gate
        f.writes = [.ok(true), .ok(true)]
        let first = Task { await s.toggle(Self.peer) }
        _ = await baseWaitUntil { s.isBusy(Self.peer) }
        await s.toggle(Self.peer)   // 잠김 — 부르지 않는다
        #expect(f.written.count == 1 && s.isMuted(Self.peer), "날아가는 동안 두 번째 왕복을 띄웠다")
        gate.open()
        await first.value
        #expect(!s.isBusy(Self.peer) && s.isMuted(Self.peer))
        f.writeGate = nil

        // 읽기를 붙잡은 사이 다른 상대를 끈다 → 늦게 온 목록(그 상대 없음)이 덮지 않는다.
        let readGate = BaseGate()
        f.readGate = readGate
        f.reads = [.ok([])]   // 서버는 아직 아무도 안 껐다고 말한다(오래된 답)
        let reading = Task { await s.refresh() }
        _ = await baseWaitUntil { f.readCount == 2 }
        f.writes = [.ok(true)]
        await s.toggle("other")
        readGate.open()
        await reading.value
        #expect(s.isMuted("other"), "읽기 사이에 끈 상대를 늦게 온 목록이 켜 버렸다")
        #expect(!s.isMuted(Self.peer), "읽는 사이 안 누른 상대는 서버 목록을 따른다")
        f.noticeGate.open()
    }

    @Test("한 줄은 2.5초 뒤 걷힌다(새 줄이 섰으면 그 줄은 안 걷음) · 로그아웃 · 계정 바꾸기(reset)는 비우고 날아가던 답을 버린다")
    func noticeAndReset() async {
        let f = Fake()
        let s = f.store
        f.reads = [.ok([])]
        await s.refresh()
        f.writes = [.ok(true)]
        await s.toggle(Self.peer)
        #expect(s.notice != nil)
        f.noticeGate.open()
        _ = await baseWaitUntil { s.notice == nil }
        #expect(s.notice == nil, "한 줄이 걷히지 않았다")

        let gate = BaseGate()
        f.writeGate = gate
        f.writes = [.ok(false)]
        let flying = Task { await s.toggle(Self.peer) }
        _ = await baseWaitUntil { s.isBusy(Self.peer) }
        s.reset()
        #expect(!s.showsBell(for: Self.peer, me: "me", peerDeleted: false) && s.muted.isEmpty && s.inFlight.isEmpty)
        gate.open()
        await flying.value
        #expect(s.muted.isEmpty && s.notice == nil && !s.available, "앞 사람의 늦은 답이 다음 사람 화면에 남았다")
    }

    @Test("전선: 읽기 응답의 글자 아닌 원소는 버리고 · 모르는 모양이어도 깨지지 않는다 · 보내는 본문은 p_peer_id · p_muted")
    func wire() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let mine = try decoder.decode(MessageMutesMineResponse.self, from: Data(#"{"status":"ok","peer_ids":["A",3,null,"b"]}"#.utf8))
        #expect(mine == MessageMutesMineResponse(status: "ok", peerIds: ["A", "b"]))
        let odd = try decoder.decode(MessageMutesMineResponse.self, from: Data(#"{"status":"ok","peer_ids":"x"}"#.utf8))
        #expect(odd.status == "ok" && odd.peerIds.isEmpty)
        let set = try decoder.decode(MessageMuteSetResponse.self, from: Data(#"{"status":"ok","peer_id":"p","muted":"yes"}"#.utf8))
        #expect(set == MessageMuteSetResponse(status: "ok", peerId: "p", muted: nil))
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        let body = String(decoding: try encoder.encode(MessageMuteSetRequest(peerID: "p", muted: true)), as: UTF8.self)
        #expect(body == #"{"p_muted":true,"p_peer_id":"p"}"#)
    }

    @Test("스토어 거쳐: 대화가 설 때 message_mutes_mine 을 한 번 · 누르면 message_mute_set · 404 면 종 숨김 · 거절 낱말이면 되돌림")
    func throughMessagesStore() async throws {
        let h = await MessagesHarness.make { server in
            server.override("message_mutes_mine") { _ in .json(#"{"status":"ok","peer_ids":["PEER-ABC"]}"#) }
            server.override("message_mute_set") { request in
                request.bodyText.contains("\"p_muted\":false") ? .json(#"{"status":"not_found"}"#) : .json(#"{"status":"ok","peer_id":"peer-abc","muted":true}"#)
            }
        }
        defer { h.tearDown() }
        #expect(h.count("message_mutes_mine") == 0, "대화를 열기 전에 물었다")
        h.store.conversationDidAppear(peerID: Self.peer, token: UUID())
        _ = await baseWaitUntil { h.store.mutes.available }
        #expect(h.count("message_mutes_mine") == 1)
        #expect(h.bodies("message_mutes_mine").first == "{}")
        #expect(h.store.mutes.isMuted(Self.peer))

        await h.store.mutes.toggle(Self.peer)   // 켜기 → not_found(탈퇴) → 되돌림
        #expect(h.store.mutes.isMuted(Self.peer) && h.store.mutes.notice?.isError == true)
        let body = try #require(h.bodies("message_mute_set").last)
        #expect(body.contains("\"p_peer_id\":\"Peer-ABC\"") && body.contains("\"p_muted\":false"), "\(body)")

        h.server.override("message_mutes_mine") { _ in .missingFunction("message_mutes_mine") }
        h.store.conversationDidAppear(peerID: Self.peer, token: UUID())
        _ = await baseWaitUntil { !h.store.mutes.available }
        #expect(!h.store.mutes.available, "함수 없음인데 종이 남았다")
        h.expectNoForbiddenCalls()

        await h.switchAccount()
        #expect(h.store.mutes.muted.isEmpty && !h.store.mutes.available, "계정을 바꿨는데 앞 사람의 종이 남았다")
    }

    @Test("소스 계약: 종은 ⋯ 바로 앞 · 계정 바꾸기 사슬에서 비움 · 대화가 설 때 읽기")
    func wiring() throws {
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift").filter { !$0.isWhitespace }
        #expect(view.contains("ToolbarItem(placement:.topBarTrailing){muteBell}ToolbarItem(placement:.topBarTrailing){moreMenu}"), "종이 ⋯ 바로 앞이 아니다")
        #expect(view.contains("peerDeleted:store.readOnlyBlock(for:peerID)==.peerDeleted"))
        #expect(view.contains(".disabled(mutes.isBusy(peerID))"))
        #expect(view.contains("ifletnotice=store.mutes.notice{MessageMuteNoticeLine(notice:notice)}"))
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesStore.swift").filter { !$0.isWhitespace }
        #expect(store.contains("megaphoneFeed.reset()mutes.reset()"))
        #expect(store.contains("loadOlderOnOpenIfShort(peerID:peerID)refreshMessageMutes()}"))
    }
}
