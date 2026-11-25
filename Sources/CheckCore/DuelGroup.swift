// 그룹 개편 대결 묶음(계약 판 1 · §3-9 · §3-10 · §2-2 대결 줄 · §13-6 H · §13-7 · 결정 DU-01 · DU-04 · DU-06 · RK-01 · RK-02) — 게임 8종이 함께 쓰는 몫.
//
// ── 두 모드 ──
// 서버는 같은 함수로 legacy(켜는 날 전 — 지금과 똑같이)와 group(켜는 날 뒤)에 답한다(계약 §0-2). 새 판은 두 모드를 다 견딘다:
//  · 판돈 없이(0) — 서버가 내려주는 `stakes` 배열에 0 이 있을 때만 고를 수 있다. legacy 서버는 0 을 안 내리므로 지금 그대로 3·5·10.
//  · 순위 범위 — `DuelRankQuery.legacy`(p_scope · p_team_id 를 싣지 않음)가 기본이라 지금 본문과 같다.
//  · 같은 그룹 신청 — 서버는 그룹 밖 상대에게 **지금 '대상 없음' 상태값**(invalid)을 그대로 준다(계약 §0-5 3번 · 새 상태값 없음).
//    그 값이 왔을 때 문구만 모드를 보고 고른다(`DuelGroupText.challengeInvalid`).
//  · 빠른 문구만 — group 모드에서만 자유 입력을 스토어가 막는다(서버도 group 모드에서만 거절한다, 계약 §3-9).
//
// ── 모드 값은 공용 층 한 곳(GroupGates) ──
// 모드 정본은 공용 층의 `GroupGates`(app_bootstrap → `GroupGates(bootstrap:)`)다. 대결 쪽은 자기 사본을 두지 않고 **읽기만** 한다:
// 스토어 8종은 같은 host 하나(맥 `WorkTimerStore` · 폰 `MobileGomokuHost`)를 받는다. 그 host 가 `DuelGroupGatesSource` 를 따르면
// `attach(host:)`(또는 `init(host:)`) 때 `DuelGroupState.bind(host:)` 가 읽는 길을 잇는다. 따르지 않으면 legacy(지금 문구 · 지금 동작).
// 시험은 전역을 흔들지 않고 스토어마다 `duelGroup.gates` · `duelGroup.accountRank` 클로저를 바로 넣는다(전역 상태 없음).
import Foundation
import Observation

/// 대결 8종이 공용 층에서 읽는 값 둘. 공용 층(버그 개선)이 host 에 붙인다 — 대결 쪽은 프로토콜만 둔다.
/// 붙이는 자리(맥 예): `extension WorkTimerStore: DuelGroupGatesSource { var duelGroupGates: GroupGates { <들고 있는 GroupGates> } }`
/// (`my_account` 를 들게 되면 `var duelAccountRank: RankVisibility? { <my_account.rank> }` 한 줄 더).
@MainActor
package protocol DuelGroupGatesSource: AnyObject {
    /// 모드 정본(`GroupGates(bootstrap:)`). 로그아웃 · 아직 모름 = `.legacy`.
    var duelGroupGates: GroupGates { get }
    /// `my_account.rank`(계약 §13-7 — `{token, minigame, duel}` 각 `{group, global}`). 모름(옛 서버 · 아직 안 읽음) = nil.
    var duelAccountRank: RankVisibility? { get }
}

extension DuelGroupGatesSource {
    /// 공용 층이 `my_account` 를 아직 안 들면 nil(스위치를 모른다 → 서버 `need_opt_in` 만 본다).
    package var duelAccountRank: RankVisibility? { nil }
}

/// 게임 8종이 함께 쓰는 대결 문구(그룹 개편 몫만 — 게임마다 다른 말은 각 NoticeText 에 남는다).
package nonisolated enum DuelGroupText {
    /// 판돈 0 의 이름. "이기면 +0 루비" 같은 문구를 만들지 않는다.
    package static let stakeFree = "판돈 없이"
    /// 판돈 0 판의 결과 · 정산 한 줄(루비가 오가지 않는다).
    package static let stakeFreeResult = "판돈 없는 판이라 루비는 그대로예요"
    /// 판돈 0 판에서 '돌려받기 · 잃기' 문구 자리(판돈이 없으니 돌려받을 것도 잃을 것도 없다).
    package static let stakeFreeMatch = "판돈 없는 판이에요"
    /// 신청 대상 없음(invalid)의 group 모드 문구.
    package static let challengeSameGroupOnly = "같은 그룹 사람에게만 신청할 수 있어요"
    /// 초대 대상 없음(invalid — 큐브 · 마작)의 group 모드 문구.
    package static let inviteSameGroupOnly = "같은 그룹 사람만 초대할 수 있어요"
    /// group 모드에서 자유 입력을 보내려 할 때(입력칸이 아직 남은 옛 화면 · ↩ 길).
    package static let quickPhrasesOnly = "대결 중에는 빠른 문구만 보낼 수 있어요"
    /// 내가 정지됐을 때 대결 신청 · 수락 · 대기방이 돌려주는 'suspended'(계약 SF-07 — group · legacy 모두). 안드로이드 판 10 과 같은 글.
    package static let suspended = "이용이 정지된 계정이라 지금은 대결할 수 없어요"
    /// '전체' 순위가 빈 까닭이 내 스위치일 때(§13-6 H — 서버는 빈 배열만 준다).
    package static let rankNeedOptIn = "전체 순위 공개를 켜면 보여요"

    /// 신청 결과가 '대상 없음'(invalid)일 때. legacy 는 지금 문구 그대로(`legacy` 인자), group 은 같은 그룹 안내.
    /// `groupMode` 는 부르는 스토어가 `duelGroup.isGroupMode` 로 넘긴다(전역 값 없음 — 기본 legacy).
    package static func challengeInvalid(legacy: String, groupMode: Bool = false) -> String {
        groupMode ? challengeSameGroupOnly : legacy
    }

    /// 초대 결과가 '대상 없음'(invalid)일 때(큐브 · 마작).
    package static func inviteInvalid(legacy: String, groupMode: Bool = false) -> String {
        groupMode ? inviteSameGroupOnly : legacy
    }

    /// 판돈 짧은 이름: 0 → "판돈 없이", 그 밖 → "판돈 N".
    package static func stakeLabel(_ stake: Int) -> String {
        stake <= 0 ? stakeFree : "판돈 \(stake)"
    }

    /// 루비 그림 옆 판돈 숫자 자리: 0 → "판돈 없이", 그 밖 → "N". 0 이면 화면은 루비 그림 · '판돈' 머리말도 그리지 않는다
    /// (`showsRuby` — "판돈 판돈 없이" · 루비 0 금지).
    package static func stakeAmount(_ stake: Int) -> String {
        stake <= 0 ? stakeFree : "\(stake)"
    }

    /// 판돈 자리에 루비 그림(과 '판돈' 머리말)을 그리는가. 0 판이면 false. nil(모름)은 지금처럼 그린다.
    package static func showsRuby(stake: Int?) -> Bool {
        stake.map { $0 > 0 } ?? true
    }

    /// 판돈 낱말(말풍선 · 알림 — 루비 그림을 못 넣는 순수 글자): 0 → "판돈 없이", 그 밖 → "루비 N".
    package static func rubyStake(_ stake: Int) -> String {
        stake <= 0 ? stakeFree : "루비 \(stake)"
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

    /// '판돈을 돌려받았어요' 자리(무승부 · 무효 판). 0 판이면 '판돈 없는 판이에요'.
    package static func refundLine(stake: Int?, paid: String = "판돈을 돌려받았어요") -> String {
        guard let stake, stake <= 0 else { return paid }
        return stakeFreeMatch
    }

    /// 결과 카드의 루비 숫자(+N · −N). 0 판이면 nil — 카드는 루비 칸을 그리지 않는다('+0' 금지).
    package static func signedRuby(stake: Int?, delta: Int?) -> String? {
        if let stake, stake <= 0 { return nil }
        guard let delta else { return nil }
        if delta > 0 { return "+\(delta)" }
        if delta < 0 { return "−\(-delta)" }
        return "0"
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

    /// 화면이 고를 수 있는 판돈. 서버 `stakes` 가 없거나 비면 지금 단추(3 · 5 · 10).
    /// 있으면 **서버가 준 값만**(0 이 있으면 맨 앞에 '판돈 없이'). 서버가 `[0]` 만 주면 '판돈 없이' 하나다(막은 3 · 5 · 10 을 다시 열지 않는다).
    /// 서버가 모르는 값(예: 7)은 버린다 — enum 밖 값은 보낼 수 없다. 아는 값이 하나도 없으면 지금 단추.
    package static func offered(serverStakes: [Int]?) -> [Self] {
        guard let serverStakes, !serverStakes.isEmpty else { return allCases }
        let paid = allCases.filter { serverStakes.contains($0.rawValue) }
        let offered = (serverStakes.contains(0) ? [free] : []) + paid
        return offered.isEmpty ? allCases : offered
    }

    /// 이 잔액으로 걸 수 있는가. 판돈 없음은 언제나 참(루비를 보지 않는다).
    package func affordable(balance: Int?) -> Bool {
        if isFree { return true }
        guard let balance else { return true }
        return balance >= rawValue
    }

    /// 판돈 한 줄(`DuelGroupText.stakeLine`).
    package var line: String { DuelGroupText.stakeLine(rawValue) }
    /// 판돈 짧은 이름(`DuelGroupText.stakeLabel`).
    package var label: String { DuelGroupText.stakeLabel(rawValue) }
}

/// 판돈이 Int 인 게임(큐브)의 같은 판정.
package nonisolated enum DuelStakeInts {
    package static let paidDefaults = [3, 5, 10]

    /// 서버 목록 그대로(음수 버림). 0 은 맨 앞('판돈 없이'), 나머지는 받은 차례대로.
    package static func offered(serverStakes: [Int]?) -> [Int] {
        guard let serverStakes, !serverStakes.isEmpty else { return paidDefaults }
        let known = serverStakes.filter { $0 >= 0 }
        guard !known.isEmpty else { return paidDefaults }
        return known.filter { $0 == 0 } + known.filter { $0 > 0 }
    }

    package static func affordable(_ stake: Int, balance: Int?) -> Bool {
        if stake <= 0 { return true }
        guard let balance else { return true }
        return balance >= stake
    }
}

/// 순위 요청 한 건의 번호표(범위 + 차례). 응답을 앉히기 전에 `DuelGroupState.admitsRank` 로 묻는다.
package nonisolated struct DuelRankTicket: Equatable, Sendable {
    package let query: DuelRankQuery
    package let number: Int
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
    /// 순위 응답의 `need_opt_in`(서버가 준 값 — 옛 판 서버는 주지 않는다). 화면은 `needsRankOptIn` 을 읽는다.
    package internal(set) var rankNeedOptIn = false
    /// 이 세션에서 `set_rank_visibility` 로 바꾼 뒤 서버가 돌려준 대결 스위치 한 쌍(§13-7 `rank.duel`). 계정 값보다 새것이라 먼저 본다.
    package internal(set) var changedDuelRankSwitch: RankSwitchPair?
    /// 판 안 빠른 문구(서버 정본 · 없으면 오목 여덟 문구).
    package internal(set) var quickPhrases: [DuelQuickPhrase] = DuelQuickPhrase.fallback
    /// 빠른 문구를 서버에서 한 번이라도 받았는가(세션마다 한 번만 부르게).
    package internal(set) var quickPhrasesLoaded = false

    /// 공용 층 모드 정본을 읽는 길(주입). 기본 legacy. 앱은 `bind(host:)` 로, 시험은 직접 넣는다.
    @ObservationIgnored package var gates: @MainActor () -> GroupGates = { .legacy }
    /// 공용 층 `my_account.rank` 를 읽는 길(주입). 기본 nil(모름).
    @ObservationIgnored package var accountRank: @MainActor () -> RankVisibility? = { nil }

    /// 낸 순위 요청 수(번호표 차례). 늦은 응답 · 범위가 바뀐 응답을 가른다.
    @ObservationIgnored package private(set) var rankRequestCount = 0
    /// 마지막으로 낸 순위 요청의 범위(nil = 아직 안 냄).
    @ObservationIgnored private var lastRequestedRankQuery: DuelRankQuery?

    package init() {}

    /// host 가 공용 층 값을 들고 있으면 읽는 길을 잇는다(스토어 `attach(host:)` · `init(host:)` 가 부른다).
    /// 약참조 — host 가 사라지면 legacy · 모름으로 접는다. host 가 프로토콜을 안 따르면 아무것도 바꾸지 않는다.
    package func bind(host: AnyObject?) {
        guard let source = host as? any DuelGroupGatesSource else { return }
        gates = { [weak source] in source?.duelGroupGates ?? .legacy }
        accountRank = { [weak source] in source?.duelAccountRank }
    }

    /// 이 스토어가 group 모드로 도는가(빠른 문구만 · 같은 그룹 안내). 정본은 공용 층 `GroupGates.isGroupMode`.
    package var isGroupMode: Bool { gates().isGroupMode }

    /// 서버 판돈 목록에 0 이 있는가(= 판돈 없이를 고를 수 있다).
    package var offersFreeStake: Bool { serverStakes?.contains(0) == true }

    package func noteServerStakes(_ stakes: [Int]?) {
        guard let stakes, !stakes.isEmpty, serverStakes != stakes else { return }
        serverStakes = stakes
    }

    // MARK: 순위 범위

    /// 순위 범위를 바꾼다. 바뀌었으면 true(부른 쪽이 순위를 다시 읽는다). 범위가 바뀌면 '켜면 보여요'는 다음 응답이 정한다.
    @discardableResult
    package func setRankQuery(_ query: DuelRankQuery) -> Bool {
        guard rankQuery != query else { return false }
        rankQuery = query
        if rankNeedOptIn { rankNeedOptIn = false }
        return true
    }

    /// 순위 요청을 하나 낸다 — 지금 범위와 차례를 적은 번호표.
    package func beginRankRequest() -> DuelRankTicket {
        rankRequestCount &+= 1
        lastRequestedRankQuery = rankQuery
        return DuelRankTicket(query: rankQuery, number: rankRequestCount)
    }

    /// 이 번호표의 응답을 화면에 앉혀도 되는가. 도는 사이 범위가 바뀌었으면(옛 범위 줄) false,
    /// 더 늦게 낸 요청이 있으면(겹쳐 도는 마작 — 순서가 뒤집혀 온 옛 응답) false.
    package func admitsRank(_ ticket: DuelRankTicket) -> Bool {
        ticket.query == rankQuery && ticket.number == rankRequestCount
    }

    /// 마지막으로 낸 요청이 지금 범위가 아니다 → 끝난 뒤 한 번 더 읽어야 한다(도는 중에 범위를 바꾼 경우).
    package var rankNeedsFollowUp: Bool {
        guard let lastRequestedRankQuery else { return false }
        return lastRequestedRankQuery != rankQuery
    }

    /// 순위 읽기 한 벌(스토어 8종의 `loadRanking` · `refreshRanking` 겉). 한 번 읽고(`pass`), 그 사이 범위가 바뀌었으면 끝난 뒤
    /// 새 범위로 한 번 더 읽는다(오목 로비 `requestSync` 의 뒤따르는 한 번과 같은 꼴). 이번 부름이 요청을 안 냈으면(도는 중 · 꺼짐 ·
    /// 세션 없음) 곧바로 돌아간다 — 도는 쪽이 끝나며 뒤따르기를 맡는다. 범위를 계속 바꾸지 않는 한 끝난다.
    package func runRankLoads(isCurrent: () -> Bool, pass: () async -> Void) async {
        while true {
            let issued = rankRequestCount
            await pass()
            guard isCurrent(), rankRequestCount != issued, rankNeedsFollowUp else { return }
        }
    }

    /// 순위 응답의 `need_opt_in`(없으면 false — legacy 서버 · legacy 본문 · 판 1 서버(§13-6 H 는 칸을 안 준다)).
    package func noteRankNeedOptIn(_ value: Bool?) {
        let next = value ?? false
        if rankNeedOptIn != next { rankNeedOptIn = next }
    }

    /// 내 대결 순위 스위치 한 쌍 — 이 세션에서 바꾼 값 > 공용 층 `my_account.rank.duel` > nil(모름).
    package var duelRankSwitch: RankSwitchPair? { changedDuelRankSwitch ?? accountRank()?.duel }

    /// `set_rank_visibility` 응답(§13-7)을 적는다. `rank.duel` 이 없으면(옛 서버) 아무것도 바꾸지 않는다.
    package func noteRankVisibility(_ response: SetRankVisibilityResponse) {
        guard response.status?.isOK == true, let duel = response.rank?.duel else { return }
        if changedDuelRankSwitch != duel { changedDuelRankSwitch = duel }
    }

    /// '전체 순위 공개를 켜면 보여요'를 그릴 때(§13-6 H). 순위 응답 모양은 그대로라 **클라가 판단한다**:
    /// 범위가 전체이고 내 대결 전체 스위치가 꺼져 있으면 참. 스위치를 모르면(nil) 서버가 준 `need_opt_in` 만 본다(더하기만).
    package var needsRankOptIn: Bool {
        if rankNeedOptIn { return true }
        guard rankQuery.scope == .global, let global = duelRankSwitch?.global else { return false }
        return !global
    }

    // MARK: 빠른 문구

    package func applyQuickPhrases(_ phrases: [DuelQuickPhrase], loaded: Bool) {
        if quickPhrases != phrases { quickPhrases = phrases }
        if loaded, !quickPhrasesLoaded { quickPhrasesLoaded = true }
    }

    // MARK: 로그아웃

    /// 로그아웃 · 계정 바뀜(스토어 8종 `reset()` 이 부른다). 서버 값을 버리고 처음으로.
    /// 읽는 길(`gates` · `accountRank`)은 배선이라 두고, 번호표 차례는 올린 채 둔다(앞 계정의 늦은 응답이 맞지 않게).
    package func reset() {
        if serverStakes != nil { serverStakes = nil }
        if rankQuery != .legacy { rankQuery = .legacy }
        if rankNeedOptIn { rankNeedOptIn = false }
        if changedDuelRankSwitch != nil { changedDuelRankSwitch = nil }
        if quickPhrases != DuelQuickPhrase.fallback { quickPhrases = DuelQuickPhrase.fallback }
        if quickPhrasesLoaded { quickPhrasesLoaded = false }
        rankRequestCount &+= 1
        lastRequestedRankQuery = nil
    }
}
