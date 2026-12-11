// 그룹 개편 대결 묶음 — 반박 검토 review2(client-review.md) 결함 1~4 · 6 을 고친 뒤 **결과**를 재는 시험.
// 도우미만 재지 않는다: 스토어 공개 함수 · 로그아웃 길(`clearPersistedSession`) · 실제로 나간 본문 · 맥 화면 문구 함수를 부른다.
// 모드는 전역이 아니라 주입이다 — host 가 `DuelGroupGatesSource` 를 따르면 스토어가 `bind(host:)` 로 읽고, 시험은 그 host 나
// `duelGroup.gates` 클로저를 넣는다. 전역 상태를 바꾸지 않으므로 다른 묶음과 병렬로 돌아도 서로 흔들지 않는다.
// 없으면 어떤 결함이 초록으로 통과하는가:
//  · (a) 순위가 도는 중 범위를 바꾸면 새 범위 요청이 버려지고 옛 범위 줄이 새 탭에 앉는다
//        → `rankScopeSwitchDuringInFlightRereadsNewScope` · `mahjongLateOldResponseIsDropped`.
//  · (b) 로그아웃 뒤 앞 계정의 범위 · 판돈 목록 · 문구 · 스위치가 다음 계정으로 넘어간다 → `signOutClearsDuelGroupInAllEightStores`.
//  · (c) 알까기 group 모드가 글을 보내거나(운영자가 글을 고치면 invalid) legacy 가 id 를 보낸다(옛 서버가 'gg' 를 그대로 저장)
//        → `alkkagiSendsIDInGroupAndTextInLegacy` · 받은 id 본문을 글로 그리는지 → `alkkagiDrawsReceivedIDAsText`.
//  · (d) 공용 층이 host 에 붙인 GroupGates 가 스토어에 닿지 않는다(group 서버인데 오목 자유 입력이 나가 invalid 만 쌓인다)
//        → `hostGatesReachGomokuChatAndChallenge` · `bindFollowsHostAndFallsBackToLegacy`.
//  · (e) 판돈 0 판이 맥 화면에서 '루비 0' · '0 · 이기면 +0' · '+0' 으로 샌다 → `macTextNeverSaysZeroStake`.
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

private let fixMe = "00000000-0000-0000-0000-0000000000a1"
private let fixRival = "00000000-0000-0000-0000-0000000000b2"
private let fixMatchID = "dddddddd-0000-0000-0000-00000000dddd"
/// 공용 층이 app_bootstrap mode 'group' 을 읽어 준 값.
private let fixGroupGates = GroupGates(bootstrap: AppBootstrap(status: .ok, mode: .group))
/// 내 대결 전체 순위 스위치가 꺼진 계정(`my_account.rank.duel` — 계약 §13-7).
private let fixGlobalOff = RankVisibility(duel: RankSwitchPair(group: true, global: false))

private func fixJSON(_ object: Any) -> String {
    String(decoding: try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
}

private func fixNowMs() -> Double { Date().timeIntervalSince1970 * 1000 }

@MainActor
private enum FixRetention {
    static var stores: [WorkTimerStore] = []
    static var hosts: [FixGatesHost] = []
}

/// 앱의 host(맥 `WorkTimerStore` · 폰 `MobileGomokuHost`)처럼 세션 · 서비스를 빌려주고, 공용 층 몫인 모드 값도 내준다.
@MainActor
private final class FixGatesHost: GomokuStoreHost, DuelGroupGatesSource {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?
    var duelGroupGates: GroupGates = .legacy
    var duelAccountRank: RankVisibility?

    init(service: SupabaseWorkService) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: fixMe)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw CancellationError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

/// 알까기 서버 스텁 — 부른 것을 적고, 들고 있는 판 하나를 늘 돌려준다(네트워크 0).
@MainActor
private final class FixAlkkagiService: AlkkagiServing {
    var calls: [AlkkagiCall] = []
    var match: AlkkagiMatch

    init(match: AlkkagiMatch) { self.match = match }

    func call(_ call: AlkkagiCall) async throws -> AlkkagiResponse {
        calls.append(call)
        return AK.response(match)
    }

    var chatBodies: [String] {
        calls.compactMap { call in
            if case let .chatSend(_, body, _) = call { return body }
            return nil
        }
    }
}

@MainActor
private func fixService(_ label: String, handler: @escaping GomokuStubProtocol.Handler) -> (SupabaseWorkService, String) {
    let host = "v0400-fix-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host, handler: handler)
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key", session: GomokuStubProtocol.session())
    return (service, host)
}

@MainActor
private func fixWorkStore(_ service: SupabaseWorkService, _ label: String) -> WorkTimerStore {
    let store = WorkTimerStore(
        service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: GomokuTestDefaults.make("v0400-fix-\(label)"), workspaceNotifications: nil)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: fixMe)
    FixRetention.stores.append(store)
    return store
}

@MainActor
private func fixSettle(_ condition: @MainActor () -> Bool) async {
    for _ in 0..<2_000 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

private func fixGomokuRanking(rows: [[String: Any]]) -> String {
    fixJSON(["status": "ok", "server_now_ms": fixNowMs(), "record_since_ms": NSNull(), "me": NSNull(), "rows": rows])
}

private func fixGomokuGroupRow() -> [String: Any] {
    [
    "rank": 1, "user_id": fixRival, "display_name": "같은그룹", "avatar_url": NSNull(), "character": NSNull(),
    "center": NSNull(), "wins": 3, "losses": 0, "draws": 0, "points": 3
    ]
}

private func fixGomokuActiveState() -> [String: Any] {
    [
        "status": "ok",
        "match": [
            "id": fixMatchID, "status": "active", "stake": 0,
            "black": fixRival, "white": fixMe, "challenger": fixRival, "opponent": fixMe,
            "move_count": 1, "turn": "white", "deadline_ms": NSNull(),
            "result": NSNull(), "end_reason": NSNull(), "winner": NSNull(), "invite_expires_ms": NSNull()
        ],
        "moves": [["seq": 1, "color": "black", "x": 7, "y": 7, "kind": "stone"]],
        "my_color": "white",
        "opponent": ["user_id": fixRival, "display_name": "라이벌", "avatar_url": NSNull(), "character": NSNull()],
        "ruby_balance": NSNull(),
        "server_now_ms": fixNowMs()
    ]
}

@Suite("그룹 개편 · 대결 묶음 고침(review2) — 결과 시험")
struct V0400DuelGroupClientFixTests {
    // MARK: (a) 순위 범위 경합

    @MainActor
    @Test("(a) 오목 — 순위가 도는 중 범위를 바꾸면 옛 범위 줄을 버리고, 끝난 뒤 새 범위로 한 번 더 읽는다", .gomokuDefaultsCleanup)
    func rankScopeSwitchDuringInFlightRereadsNewScope() async throws {
        let (service, host) = fixService("race") { rpc, body, _ in
            guard rpc == "gomoku_ranking" else { return GomokuStubProtocol.Reply(body: "[]") }
            if body.contains("global") { return GomokuStubProtocol.Reply(body: fixGomokuRanking(rows: [])) }
            // 그룹(지금 본문) 순위 — 0.4초 늦게 온다(60초 폴링 · 탭 열기가 낸 요청).
            return GomokuStubProtocol.Reply(body: fixGomokuRanking(rows: [fixGomokuGroupRow()]), delay: 0.4)
        }
        let store = fixWorkStore(service, "race")
        let gomoku = store.gomoku
        gomoku.spectatorFeaturesEnabled = true
        gomoku.pollStepSeconds = 3_600
        gomoku.duelGroup.accountRank = { fixGlobalOff }

        let first = Task { @MainActor in await gomoku.loadRanking() }
        await fixSettle { GomokuStubProtocol.count(host: host, rpc: "gomoku_ranking") == 1 }
        await gomoku.selectRankQuery(.global)       // 도는 중 — 이 부름은 요청을 안 낸다(도는 쪽이 뒤따르기를 맡는다)
        await first.value

        let scopes = GomokuStubProtocol.calls(host: host, rpc: "gomoku_ranking").map { $0.json["p_scope"] as? String }
        #expect(scopes == [nil, "global"], "도는 중 바꾼 범위도 끝난 뒤 한 번 더 나간다(옛 코드: 한 번뿐)")
        #expect(gomoku.duelGroup.rankQuery == .global)
        #expect(gomoku.ranking?.entries.isEmpty == true, "옛 범위(그룹) 줄이 전체 탭에 앉지 않는다")
        #expect(gomoku.needsRankOptIn, "전체 범위 + 내 대결 전체 스위치 꺼짐 → '켜면 보여요'")

        // 기준선: 범위를 안 바꾸면 늦게 와도 그 줄이 그대로 앉는다(버리는 규칙이 범위 변경에만 걸린다).
        await gomoku.selectRankQuery(.group())
        #expect(gomoku.ranking?.entries.count == 1 && !gomoku.needsRankOptIn)
    }

    @MainActor
    @Test("(a) 마작 — 겹쳐 돈 순위에서 먼저 낸 요청의 늦은 응답이 새 범위 줄을 덮지 않는다", .gomokuDefaultsCleanup)
    func mahjongLateOldResponseIsDropped() async throws {
        let (service, host) = fixService("mj-race") { rpc, body, _ in
            guard rpc == "mahjong_ranking" else { return GomokuStubProtocol.Reply(body: "[]") }
            let row: [String: Any] = ["rank": 1, "user_id": fixRival, "display_name": "같은그룹", "avatar_url": NSNull(),
                                      "character": NSNull(), "center": NSNull(), "games": 12, "firsts": 3, "avg_rank": 2.1]
            let global = body.contains("global")
            let reply = fixJSON(["status": "ok", "server_now_ms": fixNowMs(), "record_since_ms": NSNull(), "me": NSNull(),
                                 "rows": global ? [] : [row]])
            return GomokuStubProtocol.Reply(body: reply, delay: global ? 0 : 0.4)
        }
        let store = fixWorkStore(service, "mj-race")
        let mahjong = store.mahjong
        mahjong.rankingEnabled = true

        let first = Task { @MainActor in await mahjong.refreshRanking() }
        await fixSettle { GomokuStubProtocol.count(host: host, rpc: "mahjong_ranking") == 1 }
        await mahjong.selectRankQuery(.global)      // 마작은 도는 중 막기가 없어 곧바로 새 범위 요청이 나간다
        #expect(GomokuStubProtocol.count(host: host, rpc: "mahjong_ranking") == 2)
        #expect(mahjong.ranking?.rows?.isEmpty == true)
        await first.value
        #expect(mahjong.ranking?.rows?.isEmpty == true, "늦게 온 옛 범위(그룹) 응답이 전체 탭을 덮었다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "mahjong_ranking") == 2, "새 범위를 이미 읽었으면 뒤따르기는 없다")
    }

    // MARK: (b) 로그아웃

    @MainActor
    @Test("(b) 로그아웃(clearPersistedSession) — 여덟 스토어의 범위 · 판돈 목록 · 문구 · 스위치를 비운다", .gomokuDefaultsCleanup)
    func signOutClearsDuelGroupInAllEightStores() {
        let (service, _) = fixService("signout") { _, _, _ in GomokuStubProtocol.Reply(body: "[]") }
        let store = fixWorkStore(service, "signout")
        let states: [(String, DuelGroupState)] = [
            ("오목", store.gomoku.duelGroup), ("체스", store.chess.duelGroup), ("테트리스", store.tetris.duelGroup),
            ("뒤집기", store.reversi.duelGroup), ("길건너", store.crossyDuel.duelGroup), ("알까기", store.alkkagi.duelGroup),
            ("큐브", store.rummy.duelGroup), ("마작", store.mahjong.duelGroup)
        ]
        let switched = SetRankVisibilityResponse(status: .ok, rank: RankVisibility(duel: RankSwitchPair(group: true, global: true)))
        for (_, state) in states {
            state.noteServerStakes([0, 3, 5, 10])
            state.setRankQuery(.global)
            state.noteRankNeedOptIn(true)
            state.applyQuickPhrases([DuelQuickPhrase(id: "x", text: "앞 계정 문구")], loaded: true)
            state.noteRankVisibility(switched)
        }
        // 기준선: 로그아웃 전에는 앞 계정 값이 차 있다(비었다는 단언이 공짜로 참이 되지 않게).
        #expect(states.allSatisfy { $0.1.offersFreeStake && $0.1.rankQuery == .global && $0.1.quickPhrasesLoaded })

        store.clearPersistedSession()

        for (name, state) in states {
            #expect(state.serverStakes == nil, "\(name): 앞 계정의 '판돈 없이' 가 남았다")
            #expect(state.rankQuery == .legacy, "\(name): 다음 계정 첫 순위 본문에 p_scope 가 실린다")
            #expect(!state.rankNeedOptIn && state.changedDuelRankSwitch == nil, "\(name): 앞 계정 스위치가 남았다")
            #expect(state.quickPhrases == DuelQuickPhrase.fallback && !state.quickPhrasesLoaded, "\(name): 문구를 다시 안 부른다")
        }
    }

    // MARK: (c) 알까기 보내기 본문

    @MainActor
    @Test("(c) 알까기 — group 모드는 문구 id, legacy 는 문구 글 · 목록 밖 글은 group 에서만 막는다")
    func alkkagiSendsIDInGroupAndTextInLegacy() async throws {
        let service = FixAlkkagiService(match: AK.match())
        let store = AlkkagiOnlineStore(service: service, pollSeconds: 3_600)
        store.outsidePollStepSeconds = 3_600
        defer { store.reset() }
        await store.refreshLobby()
        try #require(store.state != nil)
        let gg = DuelQuickPhrase(id: "gg", text: "잘 뒀어요")

        // legacy(주입 없음 = 공용 층 기본) — 지금처럼 글. 자유 입력도 산다.
        await store.sendQuickPhrase(gg)
        await store.sendChat(body: "아무 말이나")
        #expect(service.chatBodies == ["잘 뒀어요", "아무 말이나"], "legacy 서버는 본문을 그대로 저장한다 — id 를 보내면 'gg' 가 남는다")

        // group — 단추든 손으로 친 문구 글이든 id 로, 목록 밖 글은 안 나간다.
        store.duelGroup.gates = { fixGroupGates }
        await store.sendQuickPhrase(gg)
        await store.sendChat(body: " 잘 뒀어요 ")
        await store.sendChat(body: "아무 말이나")
        #expect(service.chatBodies == ["잘 뒀어요", "아무 말이나", "gg", "gg"])
        #expect(store.notice == DuelGroupText.quickPhrasesOnly)
    }

    @MainActor
    @Test("(c) 알까기 — 받은 본문이 문구 id 면 group 모드에서만 글로 그린다")
    func alkkagiDrawsReceivedIDAsText() async throws {
        func received(groupMode: Bool) async throws -> String? {
            var next = AK.match(revision: 8)
            next.chatSeq = 1
            next.chat = [AlkkagiChatMessage(seq: 1, senderID: AK.white.id, body: "gg", sentAtMs: AK.nowMs)]
            let service = FixAlkkagiService(match: next)
            let store = AlkkagiOnlineStore(service: service, pollSeconds: 3_600)
            store.outsidePollStepSeconds = 3_600
            defer { store.reset() }
            if groupMode { store.duelGroup.gates = { fixGroupGates } }
            await store.refreshLobby()
            return store.chat.last?.body
        }
        #expect(try await received(groupMode: true) == "잘 뒀어요")
        #expect(try await received(groupMode: false) == "gg", "legacy 는 손대지 않는다(자유 입력으로 'gg' 를 쓴 사람)")
    }

    // MARK: (d) 주입한 GroupGates

    @MainActor
    @Test("(d) host 의 GroupGates 가 group 이면 오목 자유 입력이 막히고 신청 invalid 가 같은 그룹 안내 · legacy 면 지금 그대로",
          .gomokuDefaultsCleanup)
    func hostGatesReachGomokuChatAndChallenge() async throws {
        let (service, host) = fixService("gates") { rpc, _, _ in
            switch rpc {
            case "gomoku_chat_send":
                return GomokuStubProtocol.Reply(body: fixJSON(["status": "ok", "server_now_ms": fixNowMs()]))
            case "gomoku_challenge":
                return GomokuStubProtocol.Reply(body: fixJSON(["status": "invalid", "server_now_ms": fixNowMs()]))
            case "gomoku_state":
                return GomokuStubProtocol.Reply(body: fixJSON(fixGomokuActiveState()))
            default:
                return GomokuStubProtocol.Reply(body: "[]")
            }
        }
        let gatesHost = FixGatesHost(service: service)
        FixRetention.hosts.append(gatesHost)
        gatesHost.duelGroupGates = fixGroupGates
        let gomoku = GomokuStore(host: gatesHost)       // 앱과 같은 길 — init(host:) 가 duelGroup.bind(host:) 를 부른다
        gomoku.pollStepSeconds = 3_600
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        gomoku.applyState(try decoder.decode(GomokuStatePayload.self, from: Data(fixJSON(fixGomokuActiveState()).utf8)))

        #expect(gomoku.duelGroup.isGroupMode)
        gomoku.chatDraft = "아무 말이나"
        #expect(!gomoku.canSendChatNow)
        gomoku.sendChatDraft()
        try? await Task.sleep(for: .milliseconds(150))
        #expect(GomokuStubProtocol.count(host: host, rpc: "gomoku_chat_send") == 0, "group 서버에 자유 입력이 나갔다")
        #expect(gomoku.chatNotice == DuelGroupText.quickPhrasesOnly)
        await gomoku.challenge(userID: fixRival)
        #expect(gomoku.notice == DuelGroupText.challengeSameGroupOnly)

        // 공용 층이 legacy 로 읽으면(켜는 날 전 · 되돌리기) 지금 동작 그대로.
        gatesHost.duelGroupGates = .legacy
        #expect(gomoku.canSendChatNow)
        gomoku.sendChatDraft()
        await fixSettle { GomokuStubProtocol.count(host: host, rpc: "gomoku_chat_send") == 1 }
        let body = GomokuStubProtocol.calls(host: host, rpc: "gomoku_chat_send").first?.json
        #expect(body?["p_kind"] as? String == "text" && body?["p_body"] as? String == "아무 말이나")
        await gomoku.challenge(userID: fixRival)
        #expect(gomoku.notice == "신청할 수 없는 상대예요")
    }

    @MainActor
    @Test("(d) bind — host 값을 매번 읽고, host 가 사라지거나 프로토콜을 안 따르면 legacy · 스위치 모름")
    func bindFollowsHostAndFallsBackToLegacy() {
        let (service, _) = fixService("bind") { _, _, _ in GomokuStubProtocol.Reply(body: "[]") }
        let state = DuelGroupState()
        var gatesHost: FixGatesHost? = FixGatesHost(service: service)
        state.bind(host: gatesHost)
        #expect(!state.isGroupMode && state.duelRankSwitch == nil)
        gatesHost?.duelGroupGates = fixGroupGates
        gatesHost?.duelAccountRank = fixGlobalOff
        #expect(state.isGroupMode && state.duelRankSwitch?.global == false, "host 값을 붙잡아 두지 않고 매번 읽는다")
        gatesHost = nil
        #expect(!state.isGroupMode && state.duelRankSwitch == nil, "host 가 사라지면 legacy")

        // 프로토콜을 안 따르는 host(공용 층이 아직 안 붙인 앱) — 바꾸지 않는다(legacy).
        let plain = DuelGroupState()
        plain.bind(host: NSObject())
        #expect(!plain.isGroupMode)
    }

    // MARK: (e) 맥 화면 문구

    @MainActor
    @Test("(e) 판돈 0 — 맥 말풍선 · 판돈 줄 · 단추 · 칩 · 큐브 · 마작 글자가 '판돈 없이'(루비 0 · +0 · 판돈 0 없음), 유료 판은 그대로")
    func macTextNeverSaysZeroStake() {
        let free: [String] = [
            CheckOverlayController.gomokuInviteBubbleText(name: "민수", stake: 0),
            CheckOverlayController.chessInviteBubbleText(name: "민수", stake: 0),
            CheckOverlayController.tetrisInviteBubbleText(name: "민수", stake: 0),
            CheckOverlayController.crossyDuelInviteBubbleText(name: "민수", stake: 0),
            CheckOverlayController.rummyInviteBubbleText(name: "민수", stake: 0),
            ReversiText.bubbleText(name: "민수", stake: 0),
            AlkkagiText.inviteBubbleText(name: "민수", stake: 0),
            MahjongInviteText.bubbleText(name: "민수", stake: 0),
            GomokuText.stakeLine(0), ChessText.stakeLine(0), TetrisDuelText.stakeLine(0), ReversiText.stakeLine(0),
            AlkkagiText.stakeLine(0), CrossyDuelText.stakeLine(0), CrossyDuelText.stakeChip(0),
            GomokuText.stakePromptChosen(0), ChessText.stakePromptChosen(0), TetrisDuelText.stakePromptChosen(0),
            ReversiText.stakePromptChosen(0), AlkkagiText.stakePromptChosen(0), CrossyDuelText.stakePromptChosen(0),
            GomokuText.challengeWithStake(0), ChessText.challengeWithStake(0), TetrisDuelText.challengeWithStake(0),
            ReversiText.challengeWithStake(0), AlkkagiText.challengeWithStake(0), CrossyDuelText.challengeWithStake(0),
            GomokuStakeChip.text(stake: 0, showsReward: true), GomokuStakeChip.text(stake: 0, showsReward: false),
            ChessStakeChip.text(stake: 0, showsReward: true), ChessStakeChip.text(stake: 0, showsReward: false),
            AlkkagiText.outgoingRowLine(stake: 0, secondsLeft: 31),
            RummyLobbyText.pot(stake: 0, players: 3), RummyLobbyText.stakeCaption(0), RummyText.stake(0),
            RummyMatchText.pot(stake: 0, seats: 3), MahjongText.stake(0), MahjongText.split(stake: 0)
        ]
        for text in free {
            #expect(!text.contains("루비 0") && !text.contains("+0") && !text.contains("판돈 0") && !text.contains("0 걸고")
                    && !text.contains("× "), "판돈 0 이 숫자로 샜다: \(text)")
        }
        #expect(free.filter { $0.contains(DuelGroupText.stakeFree) }.count >= free.count - 2,
                "말풍선 · 줄 · 단추는 '판돈 없이' 로 말한다(큐브 등수 · 마작 분배는 '판돈 없는 판')")
        #expect(RummyText.split(seatCount: 3, stake: 0) == "", "판돈 없는 판엔 등수별 루비 표가 없다")
        #expect(AlkkagiGameViewResign.warning(stake: 0) == AlkkagiNoticeText.resignHelp, "잃을 판돈이 없다")

        // 기준선: 유료 판(5)은 지금 글자 그대로다.
        #expect(CheckOverlayController.gomokuInviteBubbleText(name: "민수", stake: 5).hasSuffix("루비 5"))
        #expect(ReversiText.bubbleText(name: "민수", stake: 5).hasSuffix("루비 5"))
        #expect(ChessText.stakeLine(5) == "5 · 이기면 +5" && GomokuText.stakePromptChosen(3) == "판돈 3 · 이기면 +3")
        #expect(GomokuText.challengeWithStake(10) == "10 걸고 도전하기")
        #expect(CrossyDuelText.stakeChip(5) == "판돈 5 · 이기면 +5")
        #expect(RummyLobbyText.pot(stake: 5, players: 3) == "5 × 3명 = 15" && RummyText.stake(5) == "판돈 5")
        #expect(MahjongText.split(stake: 5) == "1위 +10 · 2위 본전 · 3·4위 −5")
        #expect(AlkkagiGameViewResign.warning(stake: 5) == AlkkagiNoticeText.resignWarning)
    }
}

/// 알까기 기권 경고 자리(`AlkkagiMatchSide.resignWarning(stake:)`)를 부르는 짧은 이름.
@MainActor
private enum AlkkagiGameViewResign {
    static func warning(stake: Int?) -> String { AlkkagiMatchSide<EmptyView, EmptyView>.resignWarning(stake: stake) }
}
