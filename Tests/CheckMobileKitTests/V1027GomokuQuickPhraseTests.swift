@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 미룬 일 B13 '오목 빠른 문구를 서버 목록으로'〕 아이폰 오목 대화 서랍의 빠른 문구 알약을 앱 안 여덟 문구 대신
/// `duelGroup.quickPhrases`(서버 `duel_quick_phrases()` — 맥 `GomokuPanel` 과 같은 CheckCore 길)로 그린다. 판이 열리면 한 번 받고,
/// 받기 전 · 실패면 지금 여덟 문구 그대로. 보낼 때는 문구 id(오목 코드 자리).
@MainActor
@Suite("1.0.27 — 오목 빠른 문구: 서버 목록 · 받기 전/실패 여덟 · 보낼 때 id", .serialized)
struct V1027GomokuQuickPhraseTests {
    static let groupGates = GroupGates(bootstrap: AppBootstrap(status: .ok, mode: .group))
    static let serverList = #"{"status":"ok","items":[{"id":"hi","text":"반가워요!"},{"id":"gg","text":"잘 뒀어요"},{"id":"rematch","text":"한 판 더?"}]}"#

    private func inMatch(_ label: String) async throws -> GamesHarness {
        let harness = GamesHarness(label: label)
        await harness.signIn()
        let gomoku = harness.gomoku
        gomoku.pollStepSeconds = 3_600
        gomoku.duelGroup.gates = { Self.groupGates }
        let nowMs = harness.serverNowMs
        harness.server.setDefault("gomoku_state", json: GamesGomokuJSON.state(nowMs: nowMs, matchID: "m-quick"))
        harness.server.setDefault("gomoku_chat_send", json: #"{"status":"ok","server_now_ms":\#(nowMs)}"#)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        gomoku.applyState(try decoder.decode(GomokuStatePayload.self, from: Data(GamesGomokuJSON.state(nowMs: nowMs, matchID: "m-quick").utf8)))
        #expect(gomoku.match?.id == "m-quick", "전제: 판 안")
        return harness
    }

    @Test("받기 전: 지금 여덟 문구 그대로(코드 · 글 같음)")
    func beforeLoadIsEight() async throws {
        let harness = try await inMatch("v1027-quick-before")
        let phrases = harness.gomoku.duelGroup.quickPhrases
        #expect(phrases.count == 8)
        #expect(phrases.map(\.id) == GomokuQuickPhrase.allCases.map(\.rawValue))
        #expect(phrases.map(\.text) == GomokuQuickPhrase.allCases.map(\.text))
        await harness.tearDown()
    }

    @Test("서버 목록이 오면 그 목록 · 한 번 받으면 다시 안 부른다")
    func serverListWins() async throws {
        let harness = try await inMatch("v1027-quick-server")
        harness.server.setDefault("duel_quick_phrases", json: Self.serverList)
        await harness.gomoku.refreshQuickPhrases()
        #expect(harness.gomoku.duelGroup.quickPhrases.map(\.id) == ["hi", "gg", "rematch"])
        #expect(harness.gomoku.duelGroup.quickPhrases.first?.text == "반가워요!")
        await harness.gomoku.refreshQuickPhrases()
        #expect(harness.server.requests("duel_quick_phrases").count == 1, "받은 뒤에도 또 불렀다")
        await harness.tearDown()
    }

    @Test("실패(500 · 빈 목록) → 여덟 그대로 · 다음 계기에 다시 부른다 · 함수 없음 → 여덟 그대로")
    func failureKeepsEight() async throws {
        let harness = try await inMatch("v1027-quick-fail")
        harness.server.setDefault("duel_quick_phrases", json: #"{"message":"boom"}"#, status: 500)
        await harness.gomoku.refreshQuickPhrases()
        #expect(harness.gomoku.duelGroup.quickPhrases == DuelQuickPhrase.fallback)
        #expect(!harness.gomoku.duelGroup.quickPhrasesLoaded)
        harness.server.setDefault("duel_quick_phrases", json: #"{"status":"ok","items":[]}"#)
        await harness.gomoku.refreshQuickPhrases()
        #expect(harness.gomoku.duelGroup.quickPhrases == DuelQuickPhrase.fallback)
        #expect(harness.server.requests("duel_quick_phrases").count == 2, "실패 뒤 다시 부르지 않았다")
        await harness.tearDown()

        let missing = try await inMatch("v1027-quick-missing")
        await missing.gomoku.refreshQuickPhrases()   // 기본 응답 = 함수 없음(PGRST202)
        #expect(missing.gomoku.duelGroup.quickPhrases == DuelQuickPhrase.fallback)
        await missing.tearDown()
    }

    @Test("보낼 때: 빠른 문구 kind 에 문구 id(서버 글이 아니라) · 쓰던 초안은 건드리지 않는다")
    func sendsPhraseID() async throws {
        let harness = try await inMatch("v1027-quick-send")
        harness.server.setDefault("duel_quick_phrases", json: Self.serverList)
        await harness.gomoku.refreshQuickPhrases()
        let phrase = try #require(harness.gomoku.duelGroup.quickPhrases.first { $0.id == "rematch" })
        harness.gomoku.sendQuickPhrase(phrase)
        #expect(await baseWaitUntil { !harness.server.requests("gomoku_chat_send").isEmpty }, "보내지 않았다")
        let body = try #require(harness.server.requests("gomoku_chat_send").first?.jsonBody)
        #expect(body["p_kind"] as? String == "quick")
        #expect(body["p_body"] as? String == "rematch", "id 가 아니라 \(String(describing: body["p_body"]))")
        await harness.tearDown()
    }

    @Test("화면 배선: 알약은 duelGroup.quickPhrases · 보내기는 sendQuickPhrase · 판이 열리면 refreshQuickPhrases · 앱 여덟 문구 직접 그리기 없음")
    func drawerWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesGomokuChat.swift").filter { !$0.isWhitespace }
        #expect(code.contains("ForEach(store.duelGroup.quickPhrases){phraseinquickChip(phrase)}"))
        #expect(code.contains("store.sendQuickPhrase(phrase)"))
        #expect(code.contains("awaitstore.refreshQuickPhrases()"))
        #expect(code.contains(".task(id:store.duelGroup.isGroupMode)"))
        #expect(!code.contains("GomokuQuickPhrase.allCases"), "앱 안 여덟 문구를 직접 그린다")
        #expect(!code.contains("store.sendQuick("), "옛 코드 보내기 길이 남았다")
    }
}
