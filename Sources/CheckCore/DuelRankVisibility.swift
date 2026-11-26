// 대결 순위 스위치 한 쌍(계약 §3-1 `set_rank_visibility(p_board text, p_scope text, p_on bool)` · §1-8 `duel_rank_group`(기본 참) ·
// `duel_rank_global`(기본 거짓) · 결정 RK-02 "1:1 대결 순위 8종에도 같은 두 스위치").
//
// 대결 갈래(`p_board:'duel'`)만 둔다 — 토큰 · 미니게임 갈래는 공용 설정 몫이다. 스위치는 게임마다 따로 두지 않고 8종 공통 한 쌍이다.
// 요청 · 응답 모양은 **공용 층 모델 그대로**다(`SetRankVisibilityRequest` · `SetRankVisibilityResponse` · `RankVisibility` ·
// `RankSwitchPair` · `RankScope` · `RankBoardKind` — Group/AccountModels.swift · Group/ServerTypes.swift). 응답은 계약 §13-7
// `{status, rank:{token:{group,global}, minigame:{…}, duel:{…}}}` — 대결 쪽은 `rank.duel` 만 읽는다. 대결 쪽 사본 타입은 두지 않는다.
import Foundation

extension SupabaseWorkService {
    /// 대결 순위 스위치 하나 바꾸기(쓰기 — 교착 재시도 한 번). 본문 `{p_board:'duel', p_scope, p_on}`.
    package func setDuelRankVisibility(scope: RankScope, on: Bool, accessToken: String) async throws
        -> SetRankVisibilityResponse {
        try await duelRPC("set_rank_visibility",
                          body: SetRankVisibilityRequest(pBoard: .duel, pScope: scope, pOn: on),
                          accessToken: accessToken, retriesDeadlockOnce: true)
    }
}

/// 운영 배선 한 번(세션 복구 포함). 실패는 throw — 화면이 스위치를 되돌린다.
package nonisolated enum DuelRankVisibility {
    /// 서버에 함수가 없으면(PGRST202) `.databaseSchemaMissing` 을 그대로 던진다(legacy 서버 — 스위치를 감춘다).
    /// 성공하면 응답의 `rank.duel` 을 스토어들의 `duelGroup` 에 적는다(같은 host 의 8종이 같은 스위치를 본다).
    @MainActor
    package static func set(scope: RankScope, on: Bool, host: any GomokuStoreHost,
                            noting states: [DuelGroupState] = []) async throws -> SetRankVisibilityResponse {
        guard let userID = host.session?.userID else { throw CancellationError() }
        let generation = host.sessionGeneration
        let service = host.service
        let response = try await host.withSessionRetry { session in
            guard host.sessionGeneration == generation, session.userID == userID else { throw CancellationError() }
            return try await service.setDuelRankVisibility(scope: scope, on: on, accessToken: session.accessToken)
        }
        guard host.sessionGeneration == generation, host.session?.userID == userID else { throw CancellationError() }
        for state in states { state.noteRankVisibility(response) }
        return response
    }
}
