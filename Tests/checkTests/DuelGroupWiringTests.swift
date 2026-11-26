import CheckCore
import Foundation
import Testing
@testable import check

// 맥 대결 스토어 8종이 공용 층 모드를 읽는 연결(WorkTimerStoreDuelGroup.swift). 연결이 빠지면 group 모드에서도 legacy 로 남는다
// — 아래 group 시험이 빨갛다(연결 전 판에서 isGroupMode 가 늘 false).
@MainActor
@Suite(.serialized)
struct DuelGroupWiringTests {
    private func stores(_ store: WorkTimerStore) -> [(String, DuelGroupState)] {
        [
            ("gomoku", store.gomoku.duelGroup), ("chess", store.chess.duelGroup), ("tetris", store.tetris.duelGroup),
            ("rummy", store.rummy.duelGroup), ("reversi", store.reversi.duelGroup), ("mahjong", store.mahjong.duelGroup),
            ("crossy", store.crossyDuel.duelGroup), ("alkkagi", store.alkkagi.duelGroup),
        ]
    }

    @Test func groupModeReachesAllEightDuelStores() {
        let store = groupScreenStore("duel-wiring-group.test", bootstrap: GroupScreensFixture.bootstrap(mode: "group"))
        for (name, duel) in stores(store) {
            #expect(duel.isGroupMode, "\(name) 이 group 모드를 못 읽는다")
        }
    }

    @Test func legacyModeStaysLegacy() {
        let store = groupScreenStore("duel-wiring-legacy.test", bootstrap: GroupScreensFixture.bootstrap(mode: "legacy", groupsUI: false))
        for (name, duel) in stores(store) {
            #expect(!duel.isGroupMode, "\(name) 이 legacy 인데 group 으로 읽는다")
        }
    }

    @Test func signedOutFallsBackToLegacy() {
        let store = groupScreenStore("duel-wiring-signedout.test", bootstrap: GroupScreensFixture.bootstrap(mode: "group"))
        store.session = nil
        for (name, duel) in stores(store) {
            #expect(!duel.isGroupMode, "\(name) 이 로그아웃 뒤에도 group 으로 읽는다")
        }
    }

    @Test func accountRankComesFromLoadedVisibility() {
        let store = groupScreenStore("duel-wiring-rank.test", bootstrap: GroupScreensFixture.bootstrap(mode: "group"))
        #expect(store.gomoku.duelGroup.accountRank() == nil)
        store.groupRank.visibility = WorkTimerStore.rankVisibility(RankVisibility(), board: .duel, global: true)
        #expect(store.gomoku.duelGroup.accountRank()?.duel?.global == true)
    }
}
