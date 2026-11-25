// 그룹 개편 대결 묶음(계약 판 1 · §3-9 · §3-10 · §2-2 대결 줄 · 결정 DU-01 · DU-04 · DU-06 · RK-01 · RK-02) — 게임 8종이 함께 쓰는 몫.
//
// ── 두 모드 ──
// 서버는 같은 함수로 legacy(켜는 날 전 — 지금과 똑같이)와 group(켜는 날 뒤)에 답한다(계약 §0-2). 새 판은 두 모드를 다 견딘다:
//  · 판돈 없이(0) — 서버가 내려주는 `stakes` 배열에 0 이 있을 때만 고를 수 있다. legacy 서버는 0 을 안 내리므로 지금 그대로 3·5·10.
//  · 순위 범위 — `DuelRankQuery.legacy`(p_scope · p_team_id 를 싣지 않음)가 기본이라 지금 본문과 같다.
//  · 같은 그룹 신청 — 서버는 그룹 밖 상대에게 **지금 '대상 없음' 상태값**(invalid)을 그대로 준다(계약 §0-5 3번 · 새 상태값 없음).
//    그 값이 왔을 때 문구만 모드를 보고 고른다(`DuelGroupText.challengeInvalid`).
//  · 빠른 문구만 — group 모드에서만 자유 입력을 스토어가 막는다(서버도 group 모드에서만 거절한다, 계약 §3-9).
//
// ── 모드 값은 한 곳 ──
// `DuelGroupMode` 는 앱이 `app_bootstrap` 의 `mode` 를 읽은 뒤 한 번 넣는다(공용 층 몫 — 게임 파일은 bootstrap 모델을 모른다).
// 넣기 전에는 legacy 로 본다(지금과 같은 문구 · 같은 동작). 로그아웃하면 `reset()`.
import Foundation
import Observation
import os

/// 서버 모드(계약 §0-2 `app__mode`). 앱 전체 한 값 — 같은 쪽끼리만 닿으므로 한 사람의 판정 안에서 모드가 섞이지 않는다.
package nonisolated enum DuelGroupMode {
    private static let state = OSAllocatedUnfairLock(initialState: false)

    /// group 모드인가. 아직 모르면(앱이 bootstrap 을 못 읽음) false = legacy.
    package static var isGroup: Bool { state.withLock { $0 } }

    /// `app_bootstrap.mode`('legacy' · 'group'). 모르는 값 · nil 은 legacy 로 접는다.
    package static func update(mode: String?) {
        let group = mode == "group"
        state.withLock { $0 = group }
    }

    package static func reset() { state.withLock { $0 = false } }
}

/// 게임 8종이 함께 쓰는 대결 문구(그룹 개편 몫만 — 게임마다 다른 말은 각 NoticeText 에 남는다).
package nonisolated enum DuelGroupText {
    /// 판돈 0 의 이름. "이기면 +0 루비" 같은 문구를 만들지 않는다.
    package static let stakeFree = "판돈 없이"
    /// 판돈 0 판의 결과 · 정산 한 줄(루비가 오가지 않는다).
    package static let stakeFreeResult = "판돈 없는 판이라 루비는 그대로예요"
    /// 신청 대상 없음(invalid)의 group 모드 문구.
    package static let challengeSameGroupOnly = "같은 그룹 사람에게만 신청할 수 있어요"
    /// 초대 대상 없음(invalid — 큐브 · 마작)의 group 모드 문구.
    package static let inviteSameGroupOnly = "같은 그룹 사람만 초대할 수 있어요"
    /// group 모드에서 자유 입력을 보내려 할 때(입력칸이 아직 남은 옛 화면 · ↩ 길).
    package static let quickPhrasesOnly = "대결 중에는 빠른 문구만 보낼 수 있어요"

    /// 신청 결과가 '대상 없음'(invalid)일 때. legacy 는 지금 문구 그대로(`legacy` 인자), group 은 같은 그룹 안내.
    package static func challengeInvalid(legacy: String, groupMode: Bool = DuelGroupMode.isGroup) -> String {
        groupMode ? challengeSameGroupOnly : legacy
    }

    /// 초대 결과가 '대상 없음'(invalid)일 때(큐브 · 마작).
    package static func inviteInvalid(legacy: String, groupMode: Bool = DuelGroupMode.isGroup) -> String {
        groupMode ? inviteSameGroupOnly : legacy
    }

    /// 판돈 짧은 이름: 0 → "판돈 없이", 그 밖 → "판돈 N".
    package static func stakeLabel(_ stake: Int) -> String {
        stake <= 0 ? stakeFree : "판돈 \(stake)"
    }

    /// 판돈 한 줄(신청 · 방 · 초대): 0 → "판돈 없이", 그 밖 → "N · 이기면 +N"(수수료 0 — `DuelFee.winnerNet`).
    package static func stakeLine(_ stake: Int) -> String {
        stake <= 0 ? stakeFree : "\(stake) · 이기면 +\(DuelFee.winnerNet(stake: stake))"
    }

    /// 판이 끝난 뒤 루비 변화 한 줄. 0 판이면 루비 말을 하지 않는다(nil 이 아니라 정해진 한 줄).
    /// - Parameter delta: 그 판으로 내 루비가 변한 양(승 +판돈 · 패 −판돈 · 무 0).
    package static func settlementLine(stake: Int, delta: Int) -> String {
        guard stake > 0 else { return stakeFreeResult }
        if delta > 0 { return "루비 +\(delta)" }
        if delta < 0 { return "루비 \(delta)" }
        return "판돈을 돌려받았어요"
    }
}

/// 게임마다 있는 판돈 enum(3 · 5 · 10 + 판돈 없이 0)이 함께 따르는 꼴.
///
/// **`allCases` 는 늘 보이는 단추(3 · 5 · 10)만이다** — 맥 · 폰 화면이 `allCases` 로 단추를 그리므로, 0 을 더해도 화면이
/// legacy 서버 앞에서 '판돈 없이' 단추를 그리지 않는다. '판돈 없이'는 서버 `stakes` 에 0 이 있을 때만 `offered(serverStakes:)` 가 낸다.
/// 0 이 enum 에 있어야 하는 까닭: 받은 신청 · 대결 중 줄을 `X(rawValue:)` 로 옮기는 자리(오목 · 체스 · 테트리스 관전 줄)가
/// 0 판을 줄째 버리지 않게.
package protocol DuelStakeChoice: RawRepresentable, CaseIterable, Sendable where RawValue == Int, AllCases == [Self] {
    /// 판돈 없음(0).
    static var free: Self { get }
}

extension DuelStakeChoice {
    /// 판돈 없는 판인가(루비 확인 · '루비 부족' 판정 · 수수료 없음).
    package var isFree: Bool { rawValue <= 0 }

    /// 화면이 고를 수 있는 판돈. 서버 `stakes` 가 없거나 비면 지금 단추(3 · 5 · 10). 0 이 있으면 맨 앞에 '판돈 없이'.
    /// 서버가 모르는 값(예: 7)은 버린다 — enum 밖 값은 보낼 수 없다.
    package static func offered(serverStakes: [Int]?) -> [Self] {
        guard let serverStakes, !serverStakes.isEmpty else { return allCases }
        let paid = allCases.filter { serverStakes.contains($0.rawValue) }
        let base = paid.isEmpty ? allCases : paid
        return serverStakes.contains(0) ? [free] + base : base
    }

    /// 이 잔액으로 걸 수 있는가. 판돈 없음은 언제나 참(루비를 보지 않는다).
    package func affordable(balance: Int?) -> Bool {
        if isFree { return true }
        guard let balance else { return true }
        return balance >= rawValue
    }

    /// 판돈 한 줄(`DuelGroupText.stakeLine`).
    package var line: String { DuelGroupText.stakeLine(rawValue) }
}

/// 판돈이 Int 인 게임(큐브)의 같은 판정.
package nonisolated enum DuelStakeInts {
    package static let paidDefaults = [3, 5, 10]

    package static func offered(serverStakes: [Int]?) -> [Int] {
        guard let serverStakes, !serverStakes.isEmpty else { return paidDefaults }
        return serverStakes.filter { $0 >= 0 }
    }

    package static func affordable(_ stake: Int, balance: Int?) -> Bool {
        if stake <= 0 { return true }
        guard let balance else { return true }
        return balance >= stake
    }
}

/// 게임 스토어마다 하나씩 드는 그룹 개편 상태(서버 판돈 목록 · 순위 범위 · '켜면 보여요' · 빠른 문구).
/// 스토어 본체에 칸을 여럿 더하지 않으려고 한 덩어리로 둔다. 관찰 가능 — 화면은 `store.duelGroup.x` 를 그대로 읽는다.
@MainActor
@Observable
package final class DuelGroupState {
    /// 로비가 내려준 판돈 목록(nil = 아직 모름 · 옛 서버). 0 이 들어 있으면 '판돈 없이'를 고를 수 있다.
    package internal(set) var serverStakes: [Int]?
    /// 순위 범위. 기본 legacy(지금 본문 그대로).
    package internal(set) var rankQuery: DuelRankQuery = .legacy
    /// 순위 응답의 `need_opt_in` — 참이면 빈 목록을 '아무도 없음'이 아니라 '전체 순위를 켜면 보여요'로 그린다.
    package internal(set) var rankNeedOptIn = false
    /// 판 안 빠른 문구(서버 정본 · 없으면 오목 여덟 문구).
    package internal(set) var quickPhrases: [DuelQuickPhrase] = DuelQuickPhrase.fallback
    /// 빠른 문구를 서버에서 한 번이라도 받았는가(세션마다 한 번만 부르게).
    package internal(set) var quickPhrasesLoaded = false

    /// 시험 · 미리보기용 모드 고정(nil = 앱 전체 값 `DuelGroupMode`). 전역을 뒤집지 않고 스토어 하나만 group 으로 본다.
    @ObservationIgnored package var groupModeOverride: Bool?

    package init() {}

    /// 이 스토어가 group 모드로 도는가(빠른 문구만 · 같은 그룹 안내).
    package var isGroupMode: Bool { groupModeOverride ?? DuelGroupMode.isGroup }

    /// 서버 판돈 목록에 0 이 있는가(= 판돈 없이를 고를 수 있다).
    package var offersFreeStake: Bool { serverStakes?.contains(0) == true }

    package func noteServerStakes(_ stakes: [Int]?) {
        guard let stakes, !stakes.isEmpty, serverStakes != stakes else { return }
        serverStakes = stakes
    }

    /// 순위 범위를 바꾼다. 바뀌었으면 true(부른 쪽이 순위를 다시 읽는다). 범위가 바뀌면 '켜면 보여요'는 다음 응답이 정한다.
    @discardableResult
    package func setRankQuery(_ query: DuelRankQuery) -> Bool {
        guard rankQuery != query else { return false }
        rankQuery = query
        if rankNeedOptIn { rankNeedOptIn = false }
        return true
    }

    /// 순위 응답의 `need_opt_in`(없으면 false — legacy 서버 · legacy 본문).
    package func noteRankNeedOptIn(_ value: Bool?) {
        let next = value ?? false
        if rankNeedOptIn != next { rankNeedOptIn = next }
    }

    package func applyQuickPhrases(_ phrases: [DuelQuickPhrase], loaded: Bool) {
        if quickPhrases != phrases { quickPhrases = phrases }
        if loaded, !quickPhrasesLoaded { quickPhrasesLoaded = true }
    }

    /// 로그아웃 · 계정 바뀜. 서버 값을 버리고 처음으로.
    package func reset() {
        serverStakes = nil
        rankQuery = .legacy
        rankNeedOptIn = false
        quickPhrases = DuelQuickPhrase.fallback
        quickPhrasesLoaded = false
    }
}
