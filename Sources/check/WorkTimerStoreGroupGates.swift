import CheckCore
import Foundation

// 그룹 개편 — 맥 화면 · 근무 쓰기가 읽는 문 한 벌(계약 판 1 §0-2 · §13-2 ◇41·◇42). 판정은 CheckCore `GroupGates` 한 곳이다.
extension WorkTimerStore {
    /// 지금 문. 부트가 없으면(옛 서버 · 로그인 전 · 개발 빌드) 지금 화면 그대로(그룹 화면 숨김 · 팀 키 근무 쓰기).
    var groupGates: GroupGates { GroupGates(bootstrap: appBootstrap) }
}
