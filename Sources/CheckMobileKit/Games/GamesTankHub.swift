import CheckCore
import Foundation

// MARK: - 아잉 탱크 — 폰 허브 몫(이어하기 자리 · 구동기 배선)
//
// 설계서 v0.1 §5 '이어하기' · v0.2: 놀이 중 6 · 11 · 16번째 판에 **들어서면** 그 자리가 열린다. 이 기기 · 이 계정에 저장
// (`aing.minigame.tank.checkpoint.<uid 소문자>`, 값 1 · 6 · 11 · 16), 로그아웃(`reset`) · 계정 지우기(`forgetPendingSubmits`) 때 지운다.
// 서버에는 안 올린다. 한 번 열린 자리는 계속 열린다(결정 D2 — 더 앞 자리로 내려가지 않는다). 맥 `WorkTimerStoreTank.swift` 와 같은 규칙.
//
// 그룹 막기(GGL v2 · 12-11): 탱크는 혼자뿐이라 그룹이 막지 않는다(대표 #d_HrSigZXx2cNw — 막는 것은 같은 그룹 사람끼리 함께 하는 판뿐).

/// 탱크 시작 카드가 읽는 값 한 벌.
package struct GamesTankStart: Equatable, Sendable {
    /// 열린 이어하기 자리(1 = 없음 · 6 · 11 · 16).
    package var checkpoint = 1
    /// 이 놀이를 시작할 때의 최고(결과 부제 '신기록!' 판정).
    package var best = 0

    package init(checkpoint: Int = 1, best: Int = 0) {
        self.checkpoint = checkpoint
        self.best = best
    }
}

extension GamesMiniGameHub {
    /// 이어하기 자리 저장 키(계정별 — 맥은 `check.minigame.tank.checkpoint.<uid>`, 폰은 폰 머리 `aing.`).
    package nonisolated static func tankCheckpointKey(userID: String) -> String {
        "aing.minigame.tank.checkpoint.\(userID.lowercased())"
    }

    /// 열린 이어하기 자리(1 = 없음 · 6 · 11 · 16). 로그인 안 했으면 1.
    package var tankCheckpoint: Int {
        _ = tankCheckpointRevision
        guard let uid = context.session.session?.userID else { return 1 }
        return TankStartChoice.checkpoint(stored: context.storage.defaults.integer(forKey: Self.tankCheckpointKey(userID: uid)))
    }

    /// 화면이 '6 · 11 · 16번째 판에 들어섰다'를 알렸다. 더 앞 자리로는 안 내려간다.
    package func noteTankCheckpoint(_ stage: Int) {
        guard TankStages.checkpoints.contains(stage), stage > tankCheckpoint,
              let uid = context.session.session?.userID else { return }
        context.storage.defaults.set(stage, forKey: Self.tankCheckpointKey(userID: uid))
        tankCheckpointRevision &+= 1
    }

    /// 로그아웃 정리 — 이 기기의 **모든 계정** 탱크 이어하기 자리를 지운다(로그아웃 순간 세션이 이미 비었을 수 있어 머리로 찾는다).
    func clearTankCheckpoints() {
        let defaults = context.storage.defaults
        let head = Self.tankCheckpointKey(userID: "")
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(head) {
            defaults.removeObject(forKey: key)
        }
        tankCheckpointRevision &+= 1
    }

    /// 탱크 구동기 배선 — 시작 카드 값은 **누르는 순간** 읽는다(최고 · 자리가 화면이 열린 뒤에 바뀌어도 맞게).
    func wireTank(_ controller: GamesPlayController) {
        controller.tankStart = { [weak self] in
            guard let self else { return GamesTankStart() }
            return GamesTankStart(checkpoint: self.tankCheckpoint, best: self.best(for: .tank))
        }
        controller.onTankCheckpoint = { [weak self] stage in self?.noteTankCheckpoint(stage) }
    }
}
