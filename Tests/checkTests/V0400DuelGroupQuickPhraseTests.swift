// 그룹 개편 대결 묶음 ④ 판 안 빠른 문구만 — 계약 §3-9 `duel_quick_phrases()` → `{status, items:[{id,text}]}` · `gomoku_chat_send` ·
// `alkkagi_chat_send` 는 group 모드에서 목록 밖 본문을 invalid · 결정 DU-06.
// 없으면 어떤 결함이 초록으로 통과하는가:
//  · 함수가 아직 없는 서버(PGRST202)에서 문구 칸이 비면 판 안에서 아무 말도 못 한다 → `resolveFallsBackToGomokuEight`.
//  · 깨진 문구 줄 하나가 목록 전체를 지운다 → `responseDecodeIsLossy`.
//  · group 모드에서 자유 입력이 나가면 서버 invalid 만 쌓인다(사용자는 '잠시 뒤에' 를 본다) → `gomokuGroupModeBlocksFreeText`.
//  · legacy 에서 자유 입력을 막으면 켜는 날 전 새 판 사용자의 채팅이 먼저 죽는다 → 같은 시험의 legacy 쪽.
//  · 오목 빠른 문구가 글을 보내면 서버 코드 검사(`gomoku_chat_quick_codes`)에 걸린다 → `gomokuQuickPhraseSendsID`.
import Foundation
import Testing
@testable import check
@testable import CheckCore

private let me = "00000000-0000-0000-0000-0000000000a1"
private let rival = "00000000-0000-0000-0000-0000000000b2"
private let matchID = "dddddddd-0000-0000-0000-00000000dddd"

private func jsonText(_ object: Any) -> String {
    String(decoding: try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
}

private func activeState() -> [String: Any] {
    [
        "status": "ok",
        "match": [
            "id": matchID, "status": "active", "stake": 0,
            "black": rival, "white": me, "challenger": rival, "opponent": me,
            "move_count": 1, "turn": "white", "deadline_ms": NSNull(),
            "result": NSNull(), "end_reason": NSNull(), "winner": NSNull(), "invite_expires_ms": NSNull()
        ],
        "moves": [["seq": 1, "color": "black", "x": 7, "y": 7, "kind": "stone"]],
        "my_color": "white",
        "opponent": ["user_id": rival, "display_name": "라이벌", "avatar_url": NSNull(), "character": NSNull()],
        "ruby_balance": NSNull(),
        "server_now_ms": Date().timeIntervalSince1970 * 1000
    ]
}

@MainActor
private enum PhraseRetention { static var stores: [WorkTimerStore] = [] }

@MainActor
private func gomokuInMatch(_ label: String) throws -> (GomokuStore, String) {
    let host = "v0400-phrase-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { rpc, _, _ in
        switch rpc {
        case "gomoku_chat_send":
            return GomokuStubProtocol.Reply(body: jsonText(["status": "ok", "server_now_ms": Date().timeIntervalSince1970 * 1000]))
        case "gomoku_state":
            return GomokuStubProtocol.Reply(body: jsonText(activeState()))
        default:
            return GomokuStubProtocol.Reply(body: "[]")
        }
    }
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key", session: GomokuStubProtocol.session())
    let store = WorkTimerStore(
        service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: GomokuTestDefaults.make("v0400-phrase"), workspaceNotifications: nil)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: me)
    PhraseRetention.stores.append(store)
    let gomoku = store.gomoku
    gomoku.pollStepSeconds = 3_600
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    gomoku.applyState(try decoder.decode(GomokuStatePayload.self, from: Data(jsonText(activeState()).utf8)))
    return (gomoku, host)
}

@MainActor
private func settle(_ condition: @MainActor () -> Bool) async {
    for _ in 0..<2_000 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@Suite("그룹 개편 · 판 안 빠른 문구", .serialized)
struct V0400DuelGroupQuickPhraseTests {
    @Test("응답 디코드 — 깨진 줄 · 빈 글은 빠지고 나머지는 산다")
    func responseDecodeIsLossy() throws {
        let json = #"{"status":"ok","items":[{"id":"hi","text":"안녕하세요"},{"id":7},{"id":"gg","text":""},{"id":"nice","text":"좋은 수네요"}]}"#
        let response = try JSONDecoder().decode(DuelQuickPhrasesResponse.self, from: Data(json.utf8))
        #expect(response.status == "ok" && response.items.map(\.id) == ["hi", "nice"])
        let weird = try JSONDecoder().decode(DuelQuickPhrasesResponse.self, from: Data(#"{"items":"nope"}"#.utf8))
        #expect(weird.status == "unknown" && weird.items.isEmpty)
    }

    @Test("함수 없음(PGRST202) → 오목 여덟 문구 · 다시 안 부름. 그 밖 실패 → 들고 있던 것 · 다음에 다시")
    func resolveFallsBackToGomokuEight() {
        #expect(DuelQuickPhrase.fallback.count == 8)
        #expect(DuelQuickPhrase.fallback.first == DuelQuickPhrase(id: "hi", text: "안녕하세요"))
        let server = [DuelQuickPhrase(id: "p1", text: "잘 부탁해요")]
        let ok = DuelQuickPhrase.resolve(.success(DuelQuickPhrasesResponse(status: "ok", items: server)), current: DuelQuickPhrase.fallback)
        #expect(ok.phrases == server && ok.loaded)
        let missing = DuelQuickPhrase.resolve(.failure(SupabaseWorkServiceError.databaseSchemaMissing), current: server)
        #expect(missing.phrases == DuelQuickPhrase.fallback && missing.loaded)
        let offline = DuelQuickPhrase.resolve(.failure(URLError(.notConnectedToInternet)), current: server)
        #expect(offline.phrases == server && !offline.loaded)
        let refused = DuelQuickPhrase.resolve(.success(DuelQuickPhrasesResponse(status: "not_enabled", items: [])), current: server)
        #expect(refused.phrases == server && !refused.loaded)
    }

    @MainActor
    @Test("스토어 상태 — 서버 목록을 받으면 다시 부르지 않는다 · 알까기 본문 판정")
    func duelGroupStateCachesPhrases() async {
        let state = DuelGroupState()
        #expect(state.quickPhrases == DuelQuickPhrase.fallback && !state.quickPhrasesLoaded)
        state.applyQuickPhrases([DuelQuickPhrase(id: "p1", text: "잘 부탁해요")], loaded: true)
        #expect(state.quickPhrasesLoaded && state.isQuickPhraseText(" 잘 부탁해요 ") && !state.isQuickPhraseText("아무 말"))
        await state.refreshQuickPhrases(host: nil)
        #expect(state.quickPhrases.count == 1, "받은 뒤엔 부르지 않는다(호스트가 없어도 그대로)")
        state.reset()
        #expect(state.quickPhrases == DuelQuickPhrase.fallback && !state.quickPhrasesLoaded)
    }

    @MainActor
    @Test("오목 group 모드 — 자유 입력은 안 나가고 안내 한 줄 · legacy 는 지금처럼 나간다", .gomokuDefaultsCleanup)
    func gomokuGroupModeBlocksFreeText() async throws {
        let (gomoku, host) = try gomokuInMatch("free")
        gomoku.duelGroup.groupModeOverride = true
        gomoku.chatDraft = "아무 말이나"
        #expect(!gomoku.canSendChatNow)
        gomoku.sendChatDraft()
        try? await Task.sleep(for: .milliseconds(150))
        #expect(GomokuStubProtocol.count(host: host, rpc: "gomoku_chat_send") == 0)
        #expect(gomoku.chatNotice == DuelGroupText.quickPhrasesOnly && gomoku.chatDraft == "아무 말이나", "초안은 지우지 않는다")

        gomoku.duelGroup.groupModeOverride = false
        #expect(gomoku.canSendChatNow)
        gomoku.sendChatDraft()
        await settle { GomokuStubProtocol.count(host: host, rpc: "gomoku_chat_send") == 1 }
        let body = GomokuStubProtocol.calls(host: host, rpc: "gomoku_chat_send").first?.json
        #expect(body?["p_kind"] as? String == "text" && body?["p_body"] as? String == "아무 말이나")
    }

    @MainActor
    @Test("오목 빠른 문구 — 코드 자리에 문구 id 를 싣는다", .gomokuDefaultsCleanup)
    func gomokuQuickPhraseSendsID() async throws {
        let (gomoku, host) = try gomokuInMatch("quick")
        gomoku.duelGroup.groupModeOverride = true
        gomoku.sendQuickPhrase(DuelQuickPhrase(id: "gg", text: "잘 뒀어요"))
        await settle { GomokuStubProtocol.count(host: host, rpc: "gomoku_chat_send") == 1 }
        let body = GomokuStubProtocol.calls(host: host, rpc: "gomoku_chat_send").first?.json
        #expect(body?["p_kind"] as? String == "quick" && body?["p_body"] as? String == "gg")
    }

    @Test("알까기 빠른 문구 — 본문에 문구 글 그대로")
    func alkkagiQuickPhraseSendsText() throws {
        let phrase = DuelQuickPhrase(id: "nice", text: "좋은 수네요")
        let parameters = AlkkagiCall.chatSend(matchID: UUID(), body: phrase.text, actionID: UUID()).parameters
        #expect(parameters.pBody == "좋은 수네요")
    }

    @MainActor
    @Test("빠른 문구 서비스 — 인자 없는 본문 {}")
    func quickPhraseServiceBody() async throws {
        let host = "v0400-phrase-svc-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { _, _, _ in
            GomokuStubProtocol.Reply(body: #"{"status":"ok","items":[{"id":"hi","text":"안녕하세요"}]}"#)
        }
        let service = SupabaseWorkService(
            projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key", session: GomokuStubProtocol.session())
        let response = try await service.duelQuickPhrases(accessToken: "t")
        #expect(response.items == [DuelQuickPhrase(id: "hi", text: "안녕하세요")])
        #expect(GomokuStubProtocol.calls(host: host, rpc: "duel_quick_phrases").first?.body == "{}")
    }
}
