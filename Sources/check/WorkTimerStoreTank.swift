import CheckCore
import Foundation

// MARK: - 아잉 탱크 — 스토어 몫(이어하기 자리 · 그룹 막기 까닭)
//
// 설계서 v0.1 §5 '이어하기': 놀이 중 6 · 11 · 16번째 판에 **들어서면** 그 자리가 열린다. 이 기기 · 이 계정에 저장
// (`check.minigame.tank.checkpoint.<uid>`, 값 1 · 6 · 11 · 16), 로그아웃 · 계정 지우기 정리 때 같이 지운다. 서버에는 안 올린다.
// 한 번 열린 자리는 계속 열린다(결정 D2 — 더 앞 자리로 내려가지 않는다).
extension WorkTimerStore {
    static func tankCheckpointKey(userID: String?) -> String {
        "check.minigame.tank.checkpoint.\(userID ?? "signed-out")"
    }

    /// 열린 이어하기 자리(1 = 없음 · 6 · 11 · 16).
    var tankCheckpoint: Int {
        _ = tankCheckpointRevision
        return TankStartChoice.checkpoint(stored: defaults.integer(forKey: Self.tankCheckpointKey(userID: session?.userID)))
    }

    /// 화면이 '6 · 11 · 16번째 판에 들어섰다'를 알렸다. 더 앞 자리로는 안 내려간다.
    func noteTankCheckpoint(_ stage: Int) {
        guard TankStages.checkpoints.contains(stage), stage > tankCheckpoint else { return }
        defaults.set(stage, forKey: Self.tankCheckpointKey(userID: session?.userID))
        tankCheckpointRevision &+= 1
    }

    /// 로그아웃 · 계정 지우기 정리.
    func clearTankCheckpoint() {
        defaults.removeObject(forKey: Self.tankCheckpointKey(userID: session?.userID))
        tankCheckpointRevision &+= 1
    }

    /// 이 게임을 그룹이 막았으면 한 줄 까닭(막히지 않았으면 nil). 공용 GGL 코어 한 값(`GameBlocks` — 키는 `MiniGameKind.rawValue` = §2 키)
    /// · 까닭 글은 `GameBlockText.reason`(세 기기 같은 글).
    func miniGameBlockReason(_ kind: MiniGameKind) -> String? {
        GameBlocks.of(switchOn: true, rows: miniGameBlockedGames).reason(kind.rawValue)
    }

    /// 사이드바 자물쇠 칸들.
    var miniGameLockedKinds: Set<MiniGameKind> {
        Set(MiniGameKind.macCases.filter { miniGameBlockReason($0) != nil })
    }
}
