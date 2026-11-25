// 그룹 개편 대결 몫 — 게임 스토어 8종에 한 줄씩(DuelRoomAdoption.swift 와 같은 꼴).
//
//  · `offeredStakes` — 화면이 고를 수 있는 판돈. 서버 `stakes` 에 0 이 있으면 맨 앞에 '판돈 없이'(DU-04). 옛 서버면 3 · 5 · 10.
//  · `selectRankQuery(_:)` — 순위 범위(그룹 · 전체)를 바꾸고 바뀌었으면 순위를 다시 읽는다(RK-01 · RK-02).
//    legacy(기본)는 지금 본문 그대로라 화면이 이 함수를 부르지 않는 한 아무것도 달라지지 않는다.
//  · `rankNeedsOptIn` — 빈 순위를 '아무도 없음'이 아니라 '전체 순위를 켜면 보여요'로 그릴 때.
import Foundation

extension GomokuStore {
    package var offeredStakes: [GomokuStake] { GomokuStake.offered(serverStakes: duelGroup.serverStakes) }
    package var rankNeedsOptIn: Bool { duelGroup.rankNeedOptIn }
    package func selectRankQuery(_ query: DuelRankQuery) async {
        guard duelGroup.setRankQuery(query) else { return }
        await loadRanking()
    }
}

extension ChessStore {
    package var offeredStakes: [ChessStake] { ChessStake.offered(serverStakes: duelGroup.serverStakes) }
    package var rankNeedsOptIn: Bool { duelGroup.rankNeedOptIn }
    package func selectRankQuery(_ query: DuelRankQuery) async {
        guard duelGroup.setRankQuery(query) else { return }
        await loadRanking()
    }
}

extension TetrisDuelStore {
    package var offeredStakes: [TetrisDuelStake] { TetrisDuelStake.offered(serverStakes: duelGroup.serverStakes) }
    package var rankNeedsOptIn: Bool { duelGroup.rankNeedOptIn }
    package func selectRankQuery(_ query: DuelRankQuery) async {
        guard duelGroup.setRankQuery(query) else { return }
        await loadRanking()
    }
}

extension ReversiStore {
    package var offeredStakes: [ReversiStake] { ReversiStake.offered(serverStakes: duelGroup.serverStakes) }
    package var rankNeedsOptIn: Bool { duelGroup.rankNeedOptIn }
    package func selectRankQuery(_ query: DuelRankQuery) async {
        guard duelGroup.setRankQuery(query) else { return }
        await refreshRanking()
    }
}

extension CrossyDuelStore {
    package var offeredStakes: [CrossyDuelStake] { CrossyDuelStake.offered(serverStakes: duelGroup.serverStakes) }
    package var rankNeedsOptIn: Bool { duelGroup.rankNeedOptIn }
    package func selectRankQuery(_ query: DuelRankQuery) async {
        guard duelGroup.setRankQuery(query) else { return }
        await refreshRanking()
    }
}

extension AlkkagiOnlineStore {
    package var offeredStakes: [AlkkagiStake] { AlkkagiStake.offered(serverStakes: duelGroup.serverStakes) }
    package var rankNeedsOptIn: Bool { duelGroup.rankNeedOptIn }
    package func selectRankQuery(_ query: DuelRankQuery) async {
        guard duelGroup.setRankQuery(query) else { return }
        await refreshRanking()
    }
}

extension RummyStore {
    /// 큐브 판돈은 Int 다(서버 목록 그대로 · 0 = 판돈 없이).
    package var offeredStakes: [Int] { DuelStakeInts.offered(serverStakes: duelGroup.serverStakes) }
    package var rankNeedsOptIn: Bool { duelGroup.rankNeedOptIn }
    package func selectRankQuery(_ query: DuelRankQuery) async {
        guard duelGroup.setRankQuery(query) else { return }
        await loadRanking()
    }
}

extension MahjongStore {
    package var offeredStakes: [MahjongStake] { MahjongStake.offered(serverStakes: duelGroup.serverStakes) }
    package var rankNeedsOptIn: Bool { duelGroup.rankNeedOptIn }
    package func selectRankQuery(_ query: DuelRankQuery) async {
        guard duelGroup.setRankQuery(query) else { return }
        await refreshRanking()
    }
}
