import CheckCore
import Foundation

// MARK: - 기간 이벤트 미션 · 받기 — 폰 배선 (1.0.24 A01 · 크리스마스 근무 미션 → 순록 아잉이)
//
// 대표(2026-11-23 #d_NIXcpCrxw7xF) "근무 미션 · 12-14~25 · 맥 먼저" → 기능 조사 추천 11(#d_KHHsREmO0EVL)로 폰도. 맥 0.4.0
// `WorkTimerStoreEventMissions.swift` · 안드로이드 판 13(5986063c `MeStoreEventMissions.kt`)과 같은 규약:
//  ① 줄 — 도전 미션 조회(`achievements_status`)에 같이 오는 `event_missions`(서버 sort 순). **이 빌드가 그릴 수 있는 캐릭터의 줄만**
//     (`drawableCharacterIDs`) — 다음 이벤트가 새 캐릭터를 같은 키로 내면 이 빌드는 빈 초상 줄 · needs_update 만 받게 되니 거른다.
//  ② 받기 — `event_mission_claim(p_key, p_protocol)` · 번호는 능력 번호(순록 그림까지 있으면 12). 같은 키는 한 번에 하나 · 응답이 상태를
//     옮김 · 받으면 '받았어요' 한 줄 + 상점 다시 읽기(고르기 · 상점 칸이 보유로 선다). 실패 · 거절은 그 줄 부제 자리에서 말한다.
//     응답 뒤 그 줄이 사라졌으면(받기 마감 뒤 closed) 줄이 말할 수 없으니 묶음 아래 한 줄로 말한다. 받기 함수가 없는 서버면 이벤트 줄만 접는다.
//  ③ 배지 — 받을 이벤트 줄 수를 [미션] 배지에 더한다(`missionClaimableCount`).
// 판정은 서버가 한다 — 시간을 재서 [받기]를 세우지 않는다.
extension MeStore {
    /// 미션 화면 맨 위 '크리스마스 이벤트' 묶음의 줄. 서버에 도전 미션이 없거나 · 아직 모르거나 · 기간 밖이면 [].
    package var eventMissionRows: [EventMission] {
        guard achievementsAvailable, context.session.isSignedIn, let rows = achievements?.eventRows, !rows.isEmpty else { return [] }
        let drawable = Set(drawableCharacterIDs)
        return rows.filter { drawable.contains($0.characterID) }
    }

    /// 받을 이벤트 줄 수(배지에 더한다).
    package var eventMissionClaimableCount: Int { eventMissionRows.filter(\.isClaimable).count }

    package func isClaimingEventMission(_ key: String) -> Bool { eventMissionClaimsInFlight.contains(key) }
    package func eventMissionClaimFailure(_ key: String) -> String? { eventMissionClaimFailures[key] }

    /// 이벤트 미션 받기. 같은 키가 떠 있으면 요청 0건.
    package func claimEventMission(key: String) {
        guard context.session.isSignedIn, achievementsAvailable else { return }
        guard !eventMissionClaimsInFlight.contains(key) else { return }
        eventMissionClaimsInFlight.insert(key)
        let generation = context.generation
        let rubyWriteAtDeparture = context.gomokuHost.rubyWriteSerial
        let protocolNumber = shopProtocolVersion
        let service = context.service
        launch { [weak self] in
            guard let self else { return }
            defer { if generation == self.context.generation { self.eventMissionClaimsInFlight.remove(key) } }
            do {
                let response = try await self.context.withMobileSessionRetry { session in
                    try await service.eventMissionClaim(accessToken: session.accessToken, key: key, protocolNumber: protocolNumber)
                }
                guard generation == self.context.generation else { return }
                await self.applyEventMissionClaim(response, key: key, rubyWriteSerialAtDeparture: rubyWriteAtDeparture)
            } catch {
                guard generation == self.context.generation else { return }
                if AuthErrorRules.classify(error) == .cancelled { return }
                if ServerCapability.isMissingFunction(error) {
                    // 받기 함수가 없다 = 이 서버엔 이벤트가 없다 — 이벤트 줄만 접는다(누적 · 일일은 그대로).
                    self.foldEventMissions()
                    self.markEventMissionClaim(key, failure: nil)
                    return
                }
                // 실패는 그 줄이 말한다 — 버튼은 그대로 남아 다시 누르는 것이 재시도다.
                self.markEventMissionClaim(key, failure: EventMissionCopy.claimFailed)
            }
        }
    }

    /// 받기 응답 반영 — 상태를 옮기고 어휘마다 안내 · 받으면 '받았어요' + 상점 다시 읽기.
    func applyEventMissionClaim(_ response: EventMissionClaimResponse, key: String, rubyWriteSerialAtDeparture: Int? = nil) async {
        noteLocalWrite(Self.achievementClaimWriteKey)
        applyAchievementStatus(response.status, rubyWriteSerialAtDeparture: rubyWriteSerialAtDeparture)
        let failure = EventMissionCopy.claimFailure(response.outcome)
        markEventMissionClaim(key, failure: failure)
        if let failure, !eventMissionRows.contains(where: { $0.key == key }) {
            eventMissionNotice = failure
        }
        switch response.outcome {
        case .ok?:
            if let characterID = response.claimedCharacterIDs.first
                ?? response.status.eventMissions.first(where: { $0.key == key })?.characterID {
                eventMissionNotice = EventMissionCopy.received(name: MeCharacterCards.displayName(for: characterID))
            }
            await loadShop()
        case .already?:
            // 다른 기기에서 이미 받았다 — 이 폰의 상점 · 고르기가 아직 잠긴 칸일 수 있다.
            await loadShop()
        default:
            break
        }
    }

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
