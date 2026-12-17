import Testing
@testable import check
@testable import CheckCore

// 맥 0.4.9 — B13 알까기 빠른 문구를 서버 목록에서 받기(12-18 미룬 일 · 정할 것 없음). 받는 함수(`AlkkagiOnlineStore.refreshQuickPhrases`)를
// 부르는 곳이 없었다 — 판 화면의 빠른 문구 칸이 온라인 · group 모드에서 한 번 부른다(오목 빠른 문구 칸과 같은 문).
@MainActor
@Suite("맥 0.4.9 — 알까기 빠른 문구 서버 목록(B13)")
struct AlkkagiQuickPhraseRefreshTests {
    @Test("받을 때 = 온라인 판 · group 모드 — 연습 판 · legacy 는 받지 않고 여덟 문구 그대로")
    func refreshGate() async {
        let practice = AlkkagiLocalModel()
        #expect(!practice.refreshesQuickPhrases && practice.quickChoices.count == GomokuQuickPhrase.allCases.count)
        await practice.refreshQuickPhrasesIfNeeded()   // 연습 판은 아무것도 안 한다(스토어가 없다)

        let online = AlkkagiLocalModel()
        let store = AlkkagiOnlineStore()
        online.onlineStore = store
        store.duelGroup.gates = { GroupGates(bootstrap: AppBootstrap(status: .ok, mode: .legacy)) }
        #expect(!online.refreshesQuickPhrases, "legacy 판인데 서버 목록을 받으려 한다")
        store.duelGroup.gates = { GroupGates(bootstrap: AppBootstrap(status: .ok, mode: .group)) }
        #expect(online.refreshesQuickPhrases, "group 모드 온라인 판인데 목록을 안 받는다")
        // 받기 전 · 스토어가 아직 연결되지 않았으면(host 없음) 여덟 문구 그대로 — 판 화면이 비지 않는다.
        await online.refreshQuickPhrasesIfNeeded()
        #expect(online.quickChoices.map(\.text) == store.duelGroup.quickPhrases.map(\.text) && !online.quickChoices.isEmpty)
    }
}
