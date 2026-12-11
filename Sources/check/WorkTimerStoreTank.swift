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

    // 〔GGL v2 · 12-11〕 탱크(혼자뿐)는 그룹이 막지 않는다(대표 #d_HrSigZXx2cNw) — v1 의 임시 자리(`miniGameBlockReason` · 사이드바 자물쇠)는 걷었다.
}
