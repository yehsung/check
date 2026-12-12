import Foundation
import CheckCore

// MARK: - 미션 화면 › · 안내줄 (맥 셋째 판 4-4-5)

extension WorkTimerStore {
    /// 미션 화면이 그리는 안내줄. 저절로 받는 3시간 랩 안내('3시간 채웠어요 — 루비 +3')는 빼고(위 루비 숫자만 오른다 — 셋째 판 4번),
    /// 그 밖의 안내(캐릭터 받음 · 이벤트 받기 실패 등)는 그대로 그린다. 뒤에 다른 안내가 오면 그 글은 랩 글과 달라 그대로 선다.
    var missionPanelNotice: String? {
        guard let notice = missionNotice, notice != missionLapNotice else { return nil }
        return notice
    }

    /// 미션 줄 › (셋째 판 4-4-5 1 · 2번) — 그 미션을 하는 곳을 연다. 창으로 가는 것은 창을 먼저 연다(팝오버는 그 창이 앞으로 오며 닫힌다).
    func openMissionDestination(_ destination: MissionDestination) {
        switch destination {
        case .miniGame(let kind):
            if let kind { selectMiniGame(kind) }
            openMiniGameWindow()
        case .duel(let game):
            switch game {
            case "gomoku": openGomokuFromMiniGame()
            case "chess": openChessFromMiniGame()
            case "tetris_duel": openTetrisDuelFromMiniGame()
            case "rummy": openRummyFromMiniGame()
            case "reversi": openReversiFromMiniGame()
            case "mahjong": openMahjongFromMiniGame()
            case "crossy_duel": openCrossyDuelFromMiniGame()
            case "alkkagi": openAlkkagiFromMiniGame()
            case "yut": openYutFromMiniGame()
            case "tug": openTugFromMiniGame()
            default: break
            }
        case .poke:
            // 콕 화면 머리에 '3초 꾹 = 울트라' 안내가 늘 있다 — 울트라 줄도 같은 화면이다.
            if !isPokePanelVisible { togglePokePanel() }
        case .todoBoard:
            onOpenTodoBoard?()
        }
    }
}
