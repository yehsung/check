import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 0.4.9 — 미니게임 오늘 순위 [자랑하기](12-18 기능 조사 16번 · 대표 #d_T8pL8z38PPG8 "앞지른 사람이 [자랑하기]로 한마디 보내기").
// 규칙 · 글은 두 폰(안드로이드 판 16 MiniGameBrag.kt)과 같다. 서버 그대로(지금 있는 send_message) · 게임마다 하루 한 번(KST · 이 기기).
@MainActor
@Suite("맥 0.4.9 — 미니게임 [자랑하기]", .serialized)
struct MiniGameBragTests {
    static func row(_ id: String, _ name: String, _ score: Int) -> MiniGameBoardEntry {
        MiniGameBoardEntry(userID: id, name: name, avatarURL: nil, bestScore: score, bestAt: nil, plays: 1)
    }

    static func boardJSON(_ rows: [(String, String, Int)]) -> String {
        "[" + rows.map { #"{"user_id":"\#($0.0)","display_name":"\#($0.1)","best_score":\#($0.2),"plays":1}"# }.joined(separator: ",") + "]"
    }

    @Test("앞지른 사람 — 제출 전 내 위 → 제출 뒤 내 아래 중 가장 높은 사람 · 나 · 차단은 건너뜀 · 처음 오른 판은 맨 아래에서 · 제출 전 순위가 없으면 없음")
    func overtakenRule() {
        let a = Self.row("a", "가", 300), b = Self.row("b", "나", 200), c = Self.row("c", "다", 150), me = Self.row("me", "나야", 100)
        let meUp = Self.row("me", "나야", 250)
        // 둘(b · c)을 앞질렀다 → 그중 지금 가장 높은 b.
        #expect(MiniGameBragRules.overtaken(before: [a, b, c, me], after: [a, meUp, b, c], me: "me", isExcluded: { _ in false })?.userID == "b")
        // b 를 차단했으면 다음 사람 c.
        #expect(MiniGameBragRules.overtaken(before: [a, b, c, me], after: [a, meUp, b, c], me: "ME", isExcluded: { $0 == "b" })?.userID == "c")
        // 순위가 그대로(아무도 못 앞지름) → 없음.
        #expect(MiniGameBragRules.overtaken(before: [a, b, c, me], after: [a, b, c, Self.row("me", "나야", 120)], me: "me", isExcluded: { _ in false }) == nil)
        // 오늘 첫 판(제출 전 순위표에 없음) — 맨 아래였던 것으로 본다.
        #expect(MiniGameBragRules.overtaken(before: [a, b, c], after: [a, b, meUp, c], me: "me", isExcluded: { _ in false })?.userID == "c")
        // 제출 전 순위를 못 쥐었으면(역대를 보던 중 · 못 읽음) 견주지 않는다.
        #expect(MiniGameBragRules.overtaken(before: nil, after: [meUp, a], me: "me", isExcluded: { _ in false }) == nil)
        // 다시 읽은 순위에 내가 없으면 없음 · 새로 들어온 사람(제출 전 없음)은 앞지른 사람이 아니다.
        #expect(MiniGameBragRules.overtaken(before: [a, me], after: [a, b], me: "me", isExcluded: { _ in false }) == nil)
        #expect(MiniGameBragRules.overtaken(before: [a, me], after: [a, meUp, Self.row("z", "새", 10)], me: "me", isExcluded: { _ in false }) == nil)
    }

    @Test("글 — 두 폰과 같은 글 · 한마디에 게임 이름 · 하루 한 번 열쇠는 KST 날짜(15:00 UTC 경계)")
    func copyAndKey() {
        #expect(MiniGameBragText.line("홍길동") == "오늘 순위에서 홍길동님을 앞질렀어요")
        #expect(MiniGameBragText.button == "자랑하기" && MiniGameBragText.sent == "보냈어요" && MiniGameBragText.retry == "다시 보내기")
        #expect(MiniGameBragText.message(.flappy, name: "홍길동") == "[플래피 아잉] 오늘 순위에서 홍길동님을 앞질렀어요! 🏆")
        let late = ISO8601DateFormatter().date(from: "2026-12-18T14:59:59Z")!
        let next = ISO8601DateFormatter().date(from: "2026-12-18T15:00:00Z")!
        #expect(MiniGameBragRules.day(late) == "2026-12-18" && MiniGameBragRules.day(next) == "2026-12-19")
        #expect(MiniGameBragRules.sentKey(me: "ME", kind: .tetris, day: "2026-12-18") == "check.minigame.brag.me.tetris.2026-12-18")
        #expect(MiniGameBragStrip.buttonTitle(.ready) == "자랑하기" && MiniGameBragStrip.buttonTitle(.sent) == "보냈어요"
                && MiniGameBragStrip.buttonTitle(.failed) == "다시 보내기")
    }

    /// 제출 → 다시 읽은 오늘 순위 → [자랑하기] 줄 → 보내기(지금 있는 send_message) 를 스텁 서버로 끝까지.
    static func flowStore(_ label: String, submit: String, board: String, send: @escaping @Sendable (Int) -> String,
                          function: String = #function) -> (WorkTimerStore, String) {
        let host = V0355WeeklyStoreTests.host("brag-\(label)")
        GomokuStubProtocol.register(host: host) { rpc, _, index in
            switch rpc {
            case "minigame_submit_score": return .init(body: submit)
            case "minigame_board": return .init(body: board)
            case "minigame_start_round": return .init(body: #"{"status":"ok","token":"tok-next"}"#)
            case "send_message": return .init(body: send(index))
            default: return nil
            }
        }
        let store = V0355WeeklyStoreTests.store(host: host, label: "brag-\(label)",
                                                clock: V0355Clock(ISO8601DateFormatter().date(from: "2026-12-18T05:00:00Z")!), function: function)
        store.miniGameKind = .flappy
        store.isMiniGamePanelVisible = true
        store.miniGameBoardScope = .today
        store.miniGameBoard = [row("a", "가", 300), row("b", "나", 200), row("me", "나야", 100)]
        store.miniGameBoardLoaded = true
        return (store, host)
    }

    /// 판은 스토어 시계(12-18 05:00Z)와 **같은 KST 날** 1분 전에 끝났다 — 코덱스 고침(보내기 직전 자정 확인 `ensureSendable`)이
    /// 다른 날 판은 보내지 않으므로, 옛 기준 시각(t0 · 6월)을 쓰면 제출이 안 나가 줄이 서지 않는다.
    static let playedAt = ISO8601DateFormatter().date(from: "2026-12-18T04:59:00Z")!

    static func entry() -> MiniGamePendingSubmit {
        MiniGamePendingSubmit(id: UUID(), kind: .flappy, score: 250, token: "tok-1",
                              tokenIssuedAt: playedAt, recordedAt: playedAt, attempts: 0)
    }

    @Test("새 최고로 b 를 앞질렀다 → 줄이 선다 → [자랑하기] 가 정해 둔 한마디를 b 에게 보낸다 → '보냈어요' · 오늘 그 게임은 다시 안 선다 · 새 판은 줄을 접는다")
    func submitThenBrag() async throws {
        let (store, host) = Self.flowStore("ok",
                                           submit: #"{"status":"ok","best_score":250,"plays":2,"improved":true}"#,
                                           board: Self.boardJSON([("a", "가", 300), ("me", "나야", 250), ("b", "나", 200)]),
                                           send: { _ in #"{"status":"ok"}"# })
        await store.performSubmitMiniGameScore(entry: Self.entry())
        #expect(await V0354CoreStub.waitUntil { store.miniGameBrag != nil }, "앞질렀는데 줄이 안 섰다")
        let brag = try #require(store.miniGameBrag)
        #expect(brag.peerID == "b" && brag.peerName == "나" && brag.state == .ready && brag.day == "2026-12-18")
        #expect(GomokuStubProtocol.count(host: host, rpc: "send_message") == 0, "누르기 전에 보냈다")

        store.sendMiniGameBrag()
        #expect(await V0354CoreStub.waitUntil { store.miniGameBrag?.state == .sent }, "보냈는데 '보냈어요'가 아니다")
        let call = try #require(GomokuStubProtocol.calls(host: host, rpc: "send_message").first)
        #expect(call.json["p_to"] as? String == "b")
        #expect(call.json["p_body"] as? String == "[플래피 아잉] 오늘 순위에서 나님을 앞질렀어요! 🏆")
        #expect(store.defaults.bool(forKey: MiniGameBragRules.sentKey(me: "me", kind: .flappy, day: "2026-12-18")))
        store.sendMiniGameBrag()
        await V0355WeeklyStoreTests.settle()
        #expect(GomokuStubProtocol.count(host: host, rpc: "send_message") == 1, "보낸 줄을 또 눌러 두 번 보냈다")

        // 새 판이 시작되면 줄을 접는다 · 같은 날 같은 게임은 또 앞질러도 다시 안 선다.
        store.beginMiniGameRound(kind: .flappy)
        #expect(store.miniGameBrag == nil)
        store.miniGameBoard = [Self.row("a", "가", 300), Self.row("me", "나야", 250)]
        store.noteMiniGameOvertake(kind: .flappy, before: .init(rows: [Self.row("a", "가", 300), Self.row("me", "나야", 250)],
                                                               rankKey: store.rankArgumentsKey))
        store.miniGameBoard = [Self.row("me", "나야", 400), Self.row("a", "가", 300)]
        store.noteMiniGameOvertake(kind: .flappy, before: .init(rows: [Self.row("a", "가", 300), Self.row("me", "나야", 250)],
                                                               rankKey: store.rankArgumentsKey))
        #expect(store.miniGameBrag == nil, "오늘 이미 보낸 게임에 줄이 또 섰다")
    }

    @Test("기준선 — 최고를 못 갈았으면(improved false) · 역대를 보던 중이면 줄이 안 선다 · 보내기 거절은 까닭 + [다시 보내기] · 메시지 창 안내는 그대로")
    func baselinesAndFailure() async throws {
        let (flat, _) = Self.flowStore("flat",
                                       submit: #"{"status":"ok","best_score":300,"plays":2,"improved":false}"#,
                                       board: Self.boardJSON([("a", "가", 300), ("me", "나야", 250), ("b", "나", 200)]),
                                       send: { _ in #"{"status":"ok"}"# })
        await flat.performSubmitMiniGameScore(entry: Self.entry())
        await V0355WeeklyStoreTests.settle()
        #expect(flat.miniGameBrag == nil, "최고를 못 갈았는데 줄이 섰다")

        let (allTime, _) = Self.flowStore("alltime",
                                          submit: #"{"status":"ok","best_score":250,"plays":2,"improved":true}"#,
                                          board: Self.boardJSON([("a", "가", 300), ("me", "나야", 250), ("b", "나", 200)]),
                                          send: { _ in #"{"status":"ok"}"# })
        allTime.miniGameBoardScope = .allTime
        #expect(allTime.miniGameBragBoardSnapshot() == nil, "역대 순위로 견줬다")

        let (refused, host) = Self.flowStore("refused",
                                             submit: #"{"status":"ok","best_score":250,"plays":2,"improved":true}"#,
                                             board: Self.boardJSON([("a", "가", 300), ("me", "나야", 250), ("b", "나", 200)]),
                                             send: { index in index == 0 ? #"{"status":"target_not_working"}"# : #"{"status":"ok"}"# })
        await refused.performSubmitMiniGameScore(entry: Self.entry())
        #expect(await V0354CoreStub.waitUntil { refused.miniGameBrag != nil })
        refused.messageNotice = "메시지 창 글"
        refused.sendMiniGameBrag()
        #expect(await V0354CoreStub.waitUntil { refused.miniGameBrag?.state == .failed })
        #expect(refused.miniGameBrag?.failure == WorkTimerStore.messageTargetNotWorkingNotice)
        #expect(refused.messageNotice == "메시지 창 글", "자랑하기가 메시지 창 안내를 바꿨다")
        #expect(!refused.defaults.bool(forKey: MiniGameBragRules.sentKey(me: "me", kind: .flappy, day: "2026-12-18")), "실패했는데 오늘 보냈다고 적었다")
        refused.sendMiniGameBrag()
        #expect(await V0354CoreStub.waitUntil { refused.miniGameBrag?.state == .sent }, "[다시 보내기] 가 안 갔다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "send_message") == 2)
    }

    @Test("그림 — 게임 창(늘 어두운 창 · darkAqua) 아래 띠의 줄: 준비 · 보냄 · 실패 — 창 크기 그대로")
    func renders() throws {
        let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]
        let (store, _) = Self.flowStore("render", submit: "{}", board: "[]", send: { _ in "{}" })
        store.miniGameBoard = [Self.row("a", "가", 300), Self.row("me", "나야", 250), Self.row("b", "홍길동", 200)]
        let states: [(String, MiniGameBrag)] = [
            ("ready", MiniGameBrag(kind: .flappy, day: "2026-12-18", peerID: "b", peerName: "홍길동")),
            ("sent", MiniGameBrag(kind: .flappy, day: "2026-12-18", peerID: "b", peerName: "홍길동", state: .sent)),
            ("failed", MiniGameBrag(kind: .flappy, day: "2026-12-18", peerID: "b", peerName: "홍길동", state: .failed,
                                    failure: WorkTimerStore.messageTargetNotWorkingNotice)),
        ]
        let size = MiniGameWindowLayout.contentSize
        for (name, brag) in states {
            store.miniGameBrag = brag
            // 게임 창은 시스템 모드와 상관없이 늘 어둡다(`CheckMiniGameWindow` window.appearance = darkAqua) — 그 모양 하나로 그린다.
            let view = CheckMiniGameWindowView(store: store, clipsOverflowInsteadOfScroll: true)
                .frame(width: size.width, height: size.height)
                .background(CheckTheme.background)
            let rep = try #require(PopoverGiftScreensTests.bitmap(view, dark: true))
            #expect(rep.size == size, "\(name): 창 크기가 바뀌었다 \(rep.size)")
            if let dir {
                try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
                try #require(rep.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("minigame-brag-\(name).png"))
            }
        }
        store.miniGameBrag = nil
    }
}
