@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 기능 조사 12-18 16번 · 대표 #d_T8pL8z38PPG8 "앞지른 사람이 [자랑하기]로 한마디 보내기"〕 미니게임 오늘 순위에서 앞질렀을 때
/// 결과 칸 한 줄 + [자랑하기] → 기존 1:1 메시지로 정해 둔 한마디. 규칙은 안드로이드 판 16 과 같다(GamesMiniGameBrag.swift 머리 주석).
@MainActor
@Suite("1.0.27 — 미니게임 [자랑하기]: 앞지른 사람 · 하루 한 번 · 차단 · 나 제외 · 보내기 모양 · 실패 뒤 다시", .serialized)
struct V1027MiniGameBragTests {
    static let me = GamesHarness.userID

    static func row(_ id: String, _ name: String, _ score: Int, at minute: Int = 0) -> MiniGameBoardEntry {
        MiniGameBoardEntry(userID: id, name: name, avatarURL: nil, bestScore: score,
                           bestAt: Date(timeIntervalSince1970: 1_790_000_000 + Double(minute) * 60), plays: 1)
    }

    nonisolated static func boardJSON(_ rows: [(id: String, name: String, score: Int)]) -> String {
        "[" + rows.enumerated().map { index, row in
            #"{"user_id":"\#(row.id)","display_name":"\#(row.name)","avatar_url":null,"best_score":\#(row.score),"best_at":"2026-09-17T0\#(index):00:00Z","plays":2,"center":null}"#
        }.joined(separator: ",") + "]"
    }

    // MARK: - 순수: 누구를 앞질렀나

    @Test("앞지른 사람 없음 → nil · 있으면 앞지른 사람 중 제출 전에 가장 높던 사람")
    func overtakenPicksHighestPassed() {
        let before = [Self.row("p-1", "구름", 50), Self.row("p-2", "솜", 45), Self.row(Self.me, "나", 40)]
        let none = [Self.row("p-1", "구름", 50), Self.row("p-2", "솜", 45), Self.row(Self.me, "나", 44)]
        #expect(MiniGameBragRules.overtaken(before: before, after: none, me: Self.me, isBlocked: { _ in false }) == nil)
        let passedTwo = [Self.row(Self.me, "나", 60), Self.row("p-1", "구름", 50), Self.row("p-2", "솜", 45)]
        #expect(MiniGameBragRules.overtaken(before: before, after: passedTwo, me: Self.me, isBlocked: { _ in false })?.userID == "p-1")
        let passedOne = [Self.row("p-1", "구름", 50), Self.row(Self.me, "나", 48), Self.row("p-2", "솜", 45)]
        #expect(MiniGameBragRules.overtaken(before: before, after: passedOne, me: Self.me, isBlocked: { _ in false })?.userID == "p-2")
        // 제출 전 순위에 내가 없었다 → 그 순위의 모두가 내 위였다.
        let without = [Self.row("p-1", "구름", 50), Self.row("p-2", "솜", 45)]
        #expect(MiniGameBragRules.overtaken(before: without, after: passedOne, me: Self.me, isBlocked: { _ in false })?.userID == "p-2")
        // 제출 뒤 순위에 내가 없으면(공개 끔 등) 견주지 않는다.
        #expect(MiniGameBragRules.overtaken(before: before, after: without, me: Self.me, isBlocked: { _ in false }) == nil)
        // 서버가 거꾸로 줘도 다시 세운다.
        #expect(MiniGameBragRules.overtaken(before: before.reversed(), after: passedTwo.reversed(), me: Self.me, isBlocked: { _ in false })?.userID == "p-1")
    }

    @Test("내가 차단한 사람 · 나는 고르지 않는다 → 그다음 앞지른 사람 · 남는 사람이 없으면 nil · id 는 대소문자 무시")
    func blockedAndMeSkipped() {
        let before = [Self.row("p-1", "구름", 50), Self.row("p-2", "솜", 45), Self.row(Self.me, "나", 40)]
        let after = [Self.row(Self.me, "나", 60), Self.row("p-1", "구름", 50), Self.row("p-2", "솜", 45)]
        #expect(MiniGameBragRules.overtaken(before: before, after: after, me: Self.me, isBlocked: { $0 == "p-1" })?.userID == "p-2")
        #expect(MiniGameBragRules.overtaken(before: before, after: after, me: Self.me, isBlocked: { _ in true }) == nil)
        let upper = [Self.row(Self.me.uppercased(), "나", 60), Self.row("p-1", "구름", 50)]
        #expect(MiniGameBragRules.overtaken(before: before, after: upper, me: Self.me, isBlocked: { _ in false })?.userID == "p-1")
    }

    @Test("글: 결과 한 줄 · 보내는 한마디 · 단추 셋(자랑하기 · 보냈어요 · 다시 보내기)")
    func texts() {
        var brag = MiniGameBrag(kind: .flappy, targetID: "p-1", targetName: "구름")
        #expect(brag.line == "오늘 순위에서 구름님을 앞질렀어요")
        #expect(brag.message == "[플래피 아잉] 오늘 순위에서 구름님을 앞질렀어요! 🏆")
        #expect(brag.buttonTitle == "자랑하기" && brag.canSend && brag.failureNotice == nil)
        brag.phase = .sending
        #expect(brag.buttonTitle == "자랑하기" && !brag.canSend)
        brag.phase = .sent
        #expect(brag.buttonTitle == "보냈어요" && !brag.canSend)
        brag.phase = .failed(MessagesSendRules.connectionNotice)
        #expect(brag.buttonTitle == "다시 보내기" && brag.canSend && brag.failureNotice == MessagesSendRules.connectionNotice)
    }

    @Test("하루 한 번: 같은 날 두 번째는 막힘 · 다른 게임은 따로 · KST 날을 넘기면 다시 · 계정마다 따로")
    func oncePerDay() throws {
        let suite = "v1027-brag-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let day = ISO8601DateFormatter().date(from: "2026-12-18T05:00:00Z")!   // KST 14:00
        #expect(!MiniGameBragRules.alreadySent(userID: Self.me, kind: .flappy, now: day, defaults: defaults))
        MiniGameBragRules.markSent(userID: Self.me, kind: .flappy, now: day, defaults: defaults)
        #expect(MiniGameBragRules.alreadySent(userID: Self.me, kind: .flappy, now: day.addingTimeInterval(9 * 3600 - 60), defaults: defaults), "같은 KST 날")
        #expect(!MiniGameBragRules.alreadySent(userID: Self.me, kind: .tetris, now: day, defaults: defaults), "다른 게임이 막혔다")
        #expect(!MiniGameBragRules.alreadySent(userID: Self.me, kind: .flappy, now: day.addingTimeInterval(10 * 3600), defaults: defaults), "KST 자정을 넘겼는데 막혔다")
        #expect(!MiniGameBragRules.alreadySent(userID: "u-other", kind: .flappy, now: day, defaults: defaults), "다른 계정이 막혔다")
    }

    // MARK: - 허브 · 보내기

    private func harness(_ label: String, before: [(id: String, name: String, score: Int)], improved: Bool = true) async -> GamesHarness {
        let harness = GamesHarness(label: label)
        gamesServeRoundTokens(harness, prefix: "tok-\(label)")
        harness.server.setDefault("minigame_board", json: Self.boardJSON(before))
        harness.server.setDefault("minigame_yesterday_winner", json: "[]")
        harness.server.setDefault("/rest/v1/profiles", json: #"[{"minigame_public":true}]"#)
        harness.server.setDefault("minigame_submit_score", json: #"{"status":"ok","best_score":60,"plays":4,"improved":\#(improved)}"#)
        await harness.signIn()
        harness.hub.openScreen(.flappy)
        #expect(await baseWaitUntil { harness.hub.boards[.flappy]?.loaded == true }, "오늘 순위가 안 닿았다")
        #expect(await baseWaitUntil { harness.server.requests("minigame_yesterday_winner").count >= 1 })
        await harness.barrier()
        return harness
    }

    static let beforeRows: [(id: String, name: String, score: Int)] = [("p-1", "구름", 50), ("p-2", "솜", 45), (GamesHarness.userID, "나", 40)]
    static let afterRows: [(id: String, name: String, score: Int)] = [(GamesHarness.userID, "나", 60), ("p-1", "구름", 50), ("p-2", "솜", 45)]

    private func submitAndSettle(_ harness: GamesHarness, after: [(id: String, name: String, score: Int)]) async {
        harness.server.setDefault("minigame_board", json: Self.boardJSON(after))
        let boards = harness.server.requests("minigame_board").count
        harness.hub.recordScore(kind: .flappy, score: 60)
        #expect(await baseWaitUntil { harness.hub.pendingSubmit == nil && harness.server.requests("minigame_board").count > boards },
                "제출 · 순위 다시 읽기가 안 끝났다")
        await harness.barrier()
    }

    @Test("새 최고 · 앞지름: 줄이 선다(가장 높던 사람) · [자랑하기] → 그 사람에게 정해 둔 한마디 1:1 · '보냈어요' · 같은 날 다시 앞질러도 줄 없음")
    func happyPathAndOncePerDay() async throws {
        let harness = await harness("v1027-brag-happy", before: Self.beforeRows)
        await submitAndSettle(harness, after: Self.afterRows)
        let brag = try #require(harness.hub.brag, "앞질렀는데 줄이 없다")
        #expect(brag.kind == .flappy && brag.targetID == "p-1" && brag.line == "오늘 순위에서 구름님을 앞질렀어요")
        #expect(harness.hub.bragLine(for: .flappy) == brag && harness.hub.bragLine(for: .tetris) == nil)

        harness.server.setDefault("send_message", json: #"{"status":"ok","body":"x","ring":"sent","message_id":"m-1"}"#)
        harness.hub.sendBrag()
        #expect(await baseWaitUntil { harness.hub.brag?.phase == .sent }, "보냈어요가 안 섰다: \(String(describing: harness.hub.brag?.phase))")
        let sends = harness.server.requests("send_message")
        #expect(sends.count == 1)
        let body = try #require(sends.first?.jsonBody)
        #expect(body["p_to"] as? String == "p-1")
        #expect(body["p_body"] as? String == "[플래피 아잉] 오늘 순위에서 구름님을 앞질렀어요! 🏆")
        #expect(MiniGameRuleCheck.sentToday(harness, .flappy))
        harness.hub.sendBrag()
        await harness.barrier()
        #expect(harness.server.requests("send_message").count == 1, "보낸 뒤 또 보냈다")

        // 새 판 → 줄이 걷힌다. 같은 날 또 앞질러도 줄 없음.
        harness.hub.beginRound(kind: .flappy)
        #expect(harness.hub.brag == nil, "새 판인데 지난 줄이 남았다")
        harness.server.setDefault("minigame_board", json: Self.boardJSON(Self.beforeRows))
        await harness.hub.loadBoard(.flappy, withWinner: false)
        await submitAndSettle(harness, after: Self.afterRows)
        #expect(harness.hub.brag == nil, "같은 날 같은 게임에 두 번째 줄이 섰다")
        await harness.tearDown()
    }

    @Test("앞지른 사람 없음 · 새 최고가 아님(improved false) → 줄 없음")
    func noLineWithoutOvertake() async throws {
        let harness = await harness("v1027-brag-none", before: Self.beforeRows)
        await submitAndSettle(harness, after: [("p-1", "구름", 50), ("p-2", "솜", 45), (GamesHarness.userID, "나", 44)])
        #expect(harness.hub.brag == nil)
        await harness.tearDown()

        let flat = await self.harness("v1027-brag-flat", before: Self.beforeRows, improved: false)
        await submitAndSettle(flat, after: Self.afterRows)
        #expect(flat.hub.brag == nil, "새 최고가 아닌데 줄이 섰다")
        await flat.tearDown()
    }

    @Test("내가 차단한 사람은 고르지 않는다(그다음 앞지른 사람)")
    func blockedPersonSkipped() async throws {
        let harness = await harness("v1027-brag-block", before: Self.beforeRows)
        harness.model.messages.hiddenBlockedPeerIDs.insert("p-1")
        await submitAndSettle(harness, after: Self.afterRows)
        #expect(harness.hub.brag?.targetID == "p-2", "\(String(describing: harness.hub.brag))")
        await harness.tearDown()
    }

    @Test("실패 → '다시 보내기' · 기존 메시지 실패 문구 · 다시 누르면 보냄 · 하루 표시는 성공 뒤에만")
    func failureThenRetry() async throws {
        let harness = await harness("v1027-brag-retry", before: Self.beforeRows)
        await submitAndSettle(harness, after: Self.afterRows)
        #expect(harness.hub.brag != nil)
        harness.server.setDefault("send_message") { _ in .networkFailure() }
        harness.hub.sendBrag()
        #expect(await baseWaitUntil { harness.hub.brag?.failureNotice != nil }, "실패가 안 보였다")
        #expect(harness.hub.brag?.buttonTitle == "다시 보내기")
        #expect(harness.hub.brag?.failureNotice == MessagesSendRules.connectionNotice)
        #expect(!MiniGameRuleCheck.sentToday(harness, .flappy), "실패했는데 하루 한 번을 써 버렸다")

        harness.server.setDefault("send_message", json: #"{"status":"ok","body":"x","ring":"sent","message_id":"m-2"}"#)
        await harness.barrier()
        harness.hub.sendBrag()
        #expect(await baseWaitUntil { harness.hub.brag?.phase == .sent }, "다시 보내기가 안 됐다")
        #expect(MiniGameRuleCheck.sentToday(harness, .flappy))
        await harness.tearDown()
    }

    @Test("상대가 나를 차단해 서버가 거절(invalid) → 줄을 접는다 · 하루 표시는 안 한다")
    func refusedFolds() async throws {
        let harness = await harness("v1027-brag-refused", before: Self.beforeRows)
        await submitAndSettle(harness, after: Self.afterRows)
        harness.server.setDefault("send_message", json: #"{"status":"invalid"}"#)
        harness.hub.sendBrag()
        #expect(await baseWaitUntil { harness.hub.brag == nil }, "거절됐는데 줄이 남았다")
        #expect(!MiniGameRuleCheck.sentToday(harness, .flappy))
        await harness.tearDown()
    }

    // MARK: - 화면 배선(소스 계약)

    @Test("화면 배선: 머리 줄 아래 자랑하기 줄 · 작은 단추가 sendBrag · 메시지는 기존 몸통(performSend)으로")
    func wiring() throws {
        let screen = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift").filter { !$0.isWhitespace }
        #expect(screen.contains("ifletbrag=hub.bragLine(for:kind){GamesMiniGameBragRow(brag:brag){hub.sendBrag()}}ifletnotice=hub.submitNotice"),
                "자랑하기 줄이 최고 · 순위 줄 바로 아래가 아니다")
        let row = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMiniGameBragRow.swift").filter { !$0.isWhitespace }
        #expect(row.contains("AingButton(brag.buttonTitle,kind:.tinted,size:.sm,isBusy:brag.phase==.sending){send()}.disabled(!brag.canSend)"))
        #expect(row.contains("ifletfailure=brag.failureNotice"))
        let messages = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesStore.swift").filter { !$0.isWhitespace }
        #expect(messages.contains("returnperformSend(body:body,to:peerID,restoresDraftOnFailure:false,completion:completion)"))
    }
}

@MainActor
enum MiniGameRuleCheck {
    static func sentToday(_ harness: GamesHarness, _ kind: MiniGameKind) -> Bool {
        MiniGameBragRules.alreadySent(userID: GamesHarness.userID, kind: kind, now: harness.clock.now, defaults: harness.storage.defaults)
    }
}
