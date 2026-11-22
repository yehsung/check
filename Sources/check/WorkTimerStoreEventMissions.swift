import CheckCore
import Foundation

// MARK: - 기간 이벤트 미션 · 받기 — 맥 배선 (크리스마스 근무 미션 → 순록 아잉이)
//
// 대표(2026-11-23 #d_NIXcpCrxw7xF) "근무 미션 · 12-14~25 · 맥 먼저"(기간 안 근무 20시간이면 [받기]).
//
// 조회는 **새 RPC · 새 타이머 없이** 도전 미션 박자(`refreshAchievements`)의 `achievements_status` 응답에 같이 온다(최상위 `event_missions`
// — 코어 `EventMissions.swift`). 이 파일이 더하는 것은 셋이다:
//  ① 줄 — `eventMissionRows`(서버 sort 순). 서버에 도전 미션이 없으면(404 · PGRST202) 없다. 시작 전 · 받기 마감 뒤엔 서버가 빈 배열을 준다.
//  ② 받기 — `event_mission_claim(p_key, p_protocol)`. 개발 아잉이 받기(`claimCharacterMission`)와 **같은 규약**(같은 키는 한 번에 하나 ·
//     응답이 상태를 옮김 · 받으면 그 줄에 캐릭터 연출 + 안내줄 한 줄 + 상점 상태 다시 읽기)이되, 떠 있음 · 실패는 따로 센다
//     (`eventMissionClaimsInFlight` · `eventMissionClaimFailures`). 실패 · 거절은 어휘마다 짧은 안내를 **그 줄**에 띄운다
//     (`EventMissionCopy.claimFailure` — needs_update 는 기존 업데이트 안내 낱말). 응답 뒤 그 줄이 사라졌으면(받기 마감 뒤 closed)
//     줄이 말할 수 없으니 안내줄로 말한다.
//  ③ 배지 — 받을 이벤트 줄 수를 레일 [미션] 배지에 더한다(`missionClaimableCount`).
// 판정은 서버가 한다 — 이 파일은 시간을 재서 [받기]를 세우지 않는다.

extension MissionClaimBurst {
    /// 이벤트 줄의 자리(키마다 한 줄). 누적 · 일일 자리와 겹치지 않는다.
    static func eventTarget(key: String) -> String { "event:\(key)" }
}

extension WorkTimerStore {
    /// 미션 화면 맨 위 '크리스마스 이벤트' 묶음의 줄. 서버에 도전 미션이 없거나 · 아직 모르거나 · 기간 밖이면 [].
    /// **이 빌드가 그릴 수 있는 캐릭터(`drawableCharacterIDs` — 번들에 그림이 실재하는 것)의 줄만** 남긴다: `achievements_status()` 는 능력 번호를
    /// 받지 않아 서버가 거를 수 없다 — 다음 이벤트가 새 캐릭터(min_protocol 13 …)를 같은 `event_missions` 키로 내면 이 빌드는 날것의 id 칩 · 빈 초상
    /// 줄을 세우고 [받기] 는 needs_update 만 받는다(`character_missions` 에서 피하려고 새 키를 만든 그 함정). 레일 배지(`missionClaimableCount`)도
    /// 이 줄만 센다.
    var eventMissionRows: [EventMission] {
        guard !achievementsUnavailable, let rows = achievements?.eventRows, !rows.isEmpty else { return [] }
        let drawable = Set(drawableCharacterIDs)
        return rows.filter { drawable.contains($0.characterID) }
    }

    /// 이벤트 미션 받기 — `event_mission_claim(p_key, p_protocol)`. **같은 키가 떠 있으면 요청 0건**(nil). 번호는 이 앱의 능력 번호
    /// (`shopProtocolVersion` — 순록 그림까지 있으면 12). 발사했으면 그 Task 를 돌려준다(테스트가 기다린다).
    @discardableResult
    func claimEventMission(key: String) -> Task<Void, Never>? {
        guard session != nil, !achievementsUnavailable else { return nil }
        guard !eventMissionClaimsInFlight.contains(key) else { return nil }
        eventMissionClaimsInFlight.insert(key)
        let generation = sessionGeneration
        let protocolNumber = shopProtocolVersion
        return Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if generation == self.sessionGeneration { self.eventMissionClaimsInFlight.remove(key) }
            }
            do {
                let response = try await self.withSessionRetry { activeSession in
                    try await self.service.eventMissionClaim(accessToken: activeSession.accessToken, key: key,
                                                             protocolNumber: protocolNumber)
                }
                guard generation == self.sessionGeneration else { return }
                self.applyEventMissionClaim(response, key: key)
            } catch {
                if case .cancelled = self.classifyAuthError(error) { return }
                guard generation == self.sessionGeneration else { return }
                if let known = error as? SupabaseWorkServiceError, BlockReportRules.isMissingFunction(known) {
                    // 받기 함수가 없다 = 이 서버엔 이벤트가 없다(적용 전 창) — 이벤트 줄만 접는다(누적 · 일일은 그대로).
                    self.foldEventMissions()
                    self.markEventMissionClaim(key, failure: nil)
                    return
                }
                // 실패는 그 줄이 말한다 — 버튼은 그대로 남아 다시 누르는 것이 재시도다.
                self.markEventMissionClaim(key, failure: EventMissionCopy.claimFailed)
            }
        }
    }

    /// 받기 응답 반영(순수 상태 전이 — 네트워크 없음 · 상점 다시 읽기만 부른다). 시험이 이 한 함수로 어휘별 처리를 고정한다.
    func applyEventMissionClaim(_ response: EventMissionClaimResponse, key: String) {
        applyAchievements(response.status)
        let failure = EventMissionCopy.claimFailure(response.outcome)
        markEventMissionClaim(key, failure: failure)
        if let failure, !eventMissionRows.contains(where: { $0.key == key }) {
            // 응답 뒤 그 줄이 사라졌다(받기 마감 뒤 closed 등) — 줄이 말할 자리가 없으니 안내줄로 한 번 말한다.
            missionNotice = failure
        }
        switch response.outcome {
        case .ok?:
            let characterID = response.claimedCharacterIDs.first
                ?? response.status.eventMissions.first(where: { $0.key == key })?.characterID
            guard let characterID else { return }
            startClaimBurst(target: MissionClaimBurst.eventTarget(key: key), amount: 0, characterID: characterID)
            let name = CheckCharacter3DScene.catalog.manifest(id: characterID)?.displayName ?? characterID
            missionNotice = EventMissionCopy.received(name: name)
            // 보유는 서버가 말한다 — 상점 상태를 다시 읽어 고르기 · 상점 칸을 '보유'로 세운다.
            loadShopState()
        case .already?:
            // 다른 기기에서 이미 받았다 — 이 맥의 상점 · 고르기가 아직 잠긴 칸일 수 있다.
            loadShopState()
        default:
            break
        }
    }

    /// 이벤트 받기 실패 안내를 세우거나(`failure` 있음) 내린다(nil). 바뀔 때만 대입한다(관찰 무효화를 만들지 않게).
    private func markEventMissionClaim(_ key: String, failure: String?) {
        var next = eventMissionClaimFailures
        next[key] = failure
        if next != eventMissionClaimFailures { eventMissionClaimFailures = next }
    }

    /// 이 서버엔 이벤트 받기가 없다 — 그린 이벤트 줄 · 버튼은 거짓이니 접는다(다음 조회가 서버 사실로 다시 세운다).
    private func foldEventMissions() {
        guard var status = achievements, !status.eventMissions.isEmpty else { return }
        status.eventMissions = []
        achievements = status
    }
}
