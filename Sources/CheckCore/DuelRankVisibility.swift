// 대결 순위 스위치 한 쌍(계약 §3-1 `set_rank_visibility(p_board text, p_scope text, p_on bool)` · §1-8 `duel_rank_group`(기본 참) ·
// `duel_rank_global`(기본 거짓) · 결정 RK-02 "1:1 대결 순위 8종에도 같은 두 스위치").
//
// 대결 갈래(`p_board:'duel'`)만 둔다 — 토큰 · 미니게임 갈래는 공용 설정 몫이다. 스위치는 게임마다 따로 두지 않고 8종 공통 한 쌍이다.
// 응답은 `{status, …현재 값}` — 값 칸 이름이 계약에 아직 안 박혀서(◇) 프로필 열 이름(`duel_rank_group` · `duel_rank_global`)과
// 짧은 이름(`group` · `global`)을 둘 다 읽는다. 아무것도 없으면 nil — 부른 쪽은 보낸 값을 믿지 말고 다음 조회를 기다린다.
import Foundation

package nonisolated enum DuelRankVisibilityStatus: String, Equatable, Sendable {
    case ok, invalid, unauthorized, suspended
    case notEnabled = "not_enabled"
    case unknown
}

/// `{p_board:'duel', p_scope, p_on}`.
package nonisolated struct DuelRankVisibilityRequest: Encodable, Equatable, Sendable {
    package let scope: DuelRankScope
    package let on: Bool

    package init(scope: DuelRankScope, on: Bool) {
        self.scope = scope
        self.on = on
    }

    private enum CodingKeys: String, CodingKey { case board = "p_board", scope = "p_scope", on = "p_on" }

    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode("duel", forKey: .board)
        try c.encode(scope.rawValue, forKey: .scope)
        try c.encode(on, forKey: .on)
    }
}

package nonisolated struct DuelRankVisibilityResponse: Decodable, Equatable, Sendable {
    package var status: DuelRankVisibilityStatus
    /// 그룹 순위에 보임(지금 값). nil = 응답에 없음.
    package var group: Bool?
    /// 전체 순위 공개(지금 값). nil = 응답에 없음.
    package var global: Bool?

    package init(status: DuelRankVisibilityStatus, group: Bool? = nil, global: Bool? = nil) {
        self.status = status
        self.group = group
        self.global = global
    }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: DuelLooseKey.self)
        func bool(_ names: [String]) -> Bool? {
            for name in names {
                let key = DuelLooseKey(stringValue: name)
                if c.contains(key) { return (try? c.decodeIfPresent(Bool.self, forKey: key)) ?? nil }
            }
            return nil
        }
        let raw = (try? c.decodeIfPresent(String.self, forKey: DuelLooseKey(stringValue: "status"))) ?? nil
        status = DuelRankVisibilityStatus(rawValue: raw ?? "") ?? .unknown
        group = bool(["duel_rank_group", "duelRankGroup", "group"])
        global = bool(["duel_rank_global", "duelRankGlobal", "global"])
    }
}

extension SupabaseWorkService {
    /// 대결 순위 스위치 하나 바꾸기(쓰기 — 교착 재시도 한 번).
    package func setDuelRankVisibility(scope: DuelRankScope, on: Bool, accessToken: String) async throws
        -> DuelRankVisibilityResponse {
        try await duelRPC("set_rank_visibility", body: DuelRankVisibilityRequest(scope: scope, on: on),
                          accessToken: accessToken, retriesDeadlockOnce: true)
    }
}

/// 운영 배선 한 번(세션 복구 포함). 실패는 throw — 화면이 스위치를 되돌린다.
package nonisolated enum DuelRankVisibility {
    /// 서버에 함수가 없으면(PGRST202) `.databaseSchemaMissing` 을 그대로 던진다(legacy 서버 — 스위치를 감춘다).
    @MainActor
    package static func set(scope: DuelRankScope, on: Bool, host: any GomokuStoreHost) async throws
        -> DuelRankVisibilityResponse {
        guard let userID = host.session?.userID else { throw CancellationError() }
        let generation = host.sessionGeneration
        let service = host.service
        let response = try await host.withSessionRetry { session in
            guard host.sessionGeneration == generation, session.userID == userID else { throw CancellationError() }
            return try await service.setDuelRankVisibility(scope: scope, on: on, accessToken: session.accessToken)
        }
        guard host.sessionGeneration == generation, host.session?.userID == userID else { throw CancellationError() }
        return response
    }
}
