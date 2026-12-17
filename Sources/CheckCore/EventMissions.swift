import Foundation

// MARK: - 기간 이벤트 미션(크리스마스 근무 미션 → 순록 아잉이) — 맥 먼저
//
// 대표(2026-11-23 #d_NIXcpCrxw7xF) '순록 아잉이 이벤트를 어떻게·언제·어디에 낼까요?' → "근무 미션 · 12-14~25 · 맥 먼저"
// (기간 안 근무 20시간이면 [받기]. 12-10쯤 맥 0.3.89, 12-14 시작).
//
// 서버 정본은 저장소 밖 초안 `xmas-aing/reindeer-server/reindeer_aing_event.sql`(적용 때 `<번호>_reindeer_aing_event.sql`). 요점만:
//   · `achievements_status()` 응답(과 모든 받기 응답)에 **새 최상위 키** `event_missions`(배열)가 붙는다. `character_missions` 에 넣지
//     않는다 — 옛 맥 0.3.81~0.3.88 · 폰 1.0.18 · 안드로이드 v8 이 그 키를 줄로 그린다(새 키는 옛 앱이 버린다).
//   · 항목: {key, character_id, title, subtitle, target_seconds, progress_seconds, starts_at, ends_at, claim_until,
//            state: "open"|"ended", achieved, claimed, sort}. 시각은 KST 고정 오프셋 ISO-8601("2026-12-14T00:00:00+09:00").
//     보이는 때는 starts_at ≤ 지금 < claim_until 뿐이다(시작 전 · 받기 마감 뒤엔 빈 배열). ends_at 뒤에는 state 'ended' · 진행 멈춤.
//   · 받기 `event_mission_claim(p_key, p_protocol)` — 응답 = 상태 모양 + `status`(achievement_character_claim 과 같은 낱말 +
//     not_open · closed) · `claimed_now:[{key, title, character_id}]` · (needs_update 면) `min_protocol`.
//
// ── 이 파일이 지키는 것(`Achievements.swift` 와 같은 규약) ──
// ① 디코드가 통째로 죽지 않는다 — 칸이 없거나 모양이 틀린 항목은 그 항목만 버린다(키 · 캐릭터 · 제목 · 목표가 없으면 그릴 수 없다).
//    키가 없는 옛 서버는 빈 목록이다.
// ② "받았다"는 서버가 말한다 — 클라가 시간을 재서 [받기]를 세우지 않는다(`achieved && !claimed` 만). 받음은 늦게 온 옛 응답에 되돌아가지
//    않는다(`AchievementStatus.merged(over:)`).
// ③ 화면 문구(제목 · 부제)는 서버 글자다. 진행 숫자("N/20시간") · 끝남 · 실패 안내만 여기(`EventMissionCopy`)에 있다.

/// 이벤트 미션 한 줄(`event_missions[]` 항목 하나).
package struct EventMission: Equatable, Sendable, Identifiable {
    /// 서버 `state` — 기간 중(open) · 기간 끝(ended, 받기 마감 전까지 항목이 남는다 · 진행은 멈춘 값).
    package enum Phase: String, Equatable, Sendable {
        case open
        case ended
    }

    /// 줄이 그리는 상태(다섯 그림 중 넷 — '끝남 · 채움'은 `.claimable` 그대로다: 받기 마감 전이니 [받기]가 선다).
    package enum RowState: Equatable, Sendable {
        /// 기간 중 · 아직 못 채웠다 — 진행 막대 · "N/20시간".
        case inProgress
        /// 채웠고 아직 안 받았다 — [받기 + 초상](기간 중이든 끝났든).
        case claimable
        /// 받았다 — "✓ 받음".
        case claimed
        /// 기간이 끝났는데 못 채웠다 — 흐리게 '끝났어요'(받기 없음).
        case endedUnmet
    }

    package let key: String
    /// 보상 캐릭터 id(지금은 `aing_reindeer`).
    package let characterID: String
    package let title: String
    /// 부제(비어 있을 수 있다).
    package let subtitle: String
    /// 목표 초(1 이상).
    package let targetSeconds: Int
    /// 진행 초(0 이상 — 목표를 넘을 수 있다: 서버는 자르지 않는다).
    package let progressSeconds: Int
    package let startsAt: Date?
    package let endsAt: Date?
    package let claimUntil: Date?
    package let phase: Phase
    /// 채웠다. **받았으면 언제나 참이다.**
    package let achieved: Bool
    package let claimed: Bool
    /// 화면 순서(작을수록 위). 없으면 맨 뒤.
    package let sort: Int

    package var id: String { key }

    package init(key: String, characterID: String, title: String, subtitle: String = "", targetSeconds: Int,
                 progressSeconds: Int = 0, startsAt: Date? = nil, endsAt: Date? = nil, claimUntil: Date? = nil,
                 phase: Phase = .open, achieved: Bool = false, claimed: Bool = false, sort: Int = Int.max) {
        self.key = key
        self.characterID = characterID
        self.title = title
        self.subtitle = subtitle
        self.targetSeconds = max(1, targetSeconds)
        self.progressSeconds = max(0, progressSeconds)
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.claimUntil = claimUntil
        self.phase = phase
        self.achieved = achieved || claimed
        self.claimed = claimed
        self.sort = sort
    }

    /// [받기]가 서는 줄 — 채웠고 아직 안 받았다(기간이 끝났어도 항목이 보이는 동안은 받기 마감 전이다).
    package var isClaimable: Bool { achieved && !claimed }

    package var isEnded: Bool { phase == .ended }

    package var rowState: RowState {
        if claimed { return .claimed }
        if achieved { return .claimable }
        return isEnded ? .endedUnmet : .inProgress
    }

    /// 진행 막대 채움 0…1. 채웠으면 1.
    package var fraction: Double {
        achieved ? 1 : min(1, max(0, Double(progressSeconds) / Double(targetSeconds)))
    }

    /// 목표 시간(시간 단위 — 올림: 72000초 = 20). 화면이 목표를 실제보다 작게 말하지 않게.
    package var targetHours: Int { max(1, (targetSeconds + 3_599) / 3_600) }

    /// 진행 시간(시간 단위 — 내림 · 목표에서 자른다: 19시간 59분은 19, 채웠다고 말하지 않는다).
    package var progressHours: Int { min(targetHours, progressSeconds / 3_600) }

    /// 받은 것으로 굳힌 사본(`AchievementStatus.merged(over:)`).
    package func markedClaimed() -> EventMission {
        EventMission(key: key, characterID: characterID, title: title, subtitle: subtitle, targetSeconds: targetSeconds,
                     progressSeconds: max(progressSeconds, targetSeconds), startsAt: startsAt, endsAt: endsAt, claimUntil: claimUntil,
                     phase: phase, achieved: true, claimed: true, sort: sort)
    }
}

// MARK: - 문구(순수 — 맥이 쓴다. 폰 · 안드로이드는 이 이벤트를 안 받는다)

package enum EventMissionCopy {
    /// 미션 화면 맨 위 묶음 머리. 〔12-18〕 1월 행사 대비 '크리스마스 이벤트' → '이벤트'(대표 #d_r0BGZibHjzXD · 세 기기 같은 글).
    /// 순록 잠긴 칸 글자 '크리스마스 이벤트'(`ReindeerAingEvent.lockedCaption`)는 그대로다.
    package static let sectionTitle = "이벤트"
    /// 기간이 끝났는데 못 채운 줄의 오른쪽 글자(진행 숫자 자리).
    package static let endedMark = "끝났어요"

    /// 진행 숫자("7/20시간").
    package static func count(_ mission: EventMission) -> String { "\(mission.progressHours)/\(mission.targetHours)시간" }

    /// 받기 성공 한 줄(미션 화면 안내줄 — 개발 아잉이와 같은 문장).
    package static func received(name: String) -> String { DevAingMission.received(name: name) }

    // ── 받기 실패 · 거절 안내(그 줄의 부제 자리 — 140pt 남짓이라 짧게) ──
    /// 네트워크 · 5xx · 해석 실패 · 모르는 어휘 — 누적 줄과 같은 문장(다시 누르는 것이 재시도).
    package static let claimFailed = AchievementNoticeText.claimFailedRow
    /// 능력 번호가 모자란다(`needs_update`) — 기존 업데이트 안내 낱말 그대로.
    package static let needsUpdate = RummyNoticeText.updateRequired
    /// 아직 이벤트 전(`not_open`).
    package static let notOpen = "아직 이벤트 전이에요"
    /// 받기 마감 뒤(`closed`).
    package static let closed = "받기 기간이 끝났어요"
    /// 목표 미달(`not_met`).
    package static let notMet = "아직 다 못 채웠어요"
    /// 서버가 모르는 키(`unknown_key`).
    package static let unknownKey = "지금은 받을 수 없어요"

    /// 받기 응답의 결과 → 그 줄에 띄울 안내. nil = 실패가 아니다(받음 · 이미 받음 · 숨김 — 줄은 응답 모양 그대로 맞춰진다).
    /// 어휘가 없거나 모르는 낱말이면(`outcome == nil`) 실패 문장이다 — 이 버튼은 아무것도 못 받았다.
    package static func claimFailure(_ outcome: EventMissionClaimResponse.Outcome?) -> String? {
        switch outcome {
        case .ok?, .already?, .hidden?: return nil
        case .needsUpdate?: return needsUpdate
        case .notOpen?: return notOpen
        case .closed?: return closed
        case .notMet?: return notMet
        case .unknownKey?: return unknownKey
        case nil: return claimFailed
        }
    }
}

// MARK: - 서비스

/// `event_mission_claim(p_key, p_protocol)` 본문. 키 둘을 **언제나** 싣는다 — 서버가 능력 번호로 그림 없는 클라를 거른다
/// (`needs_update` — 순록은 12). 인코더가 `.convertToSnakeCase` 라 `pKey` → `p_key` · `pProtocol` → `p_protocol`.
package struct EventMissionClaimRequest: Encodable, Equatable, Sendable {
    package let pKey: String
    package let pProtocol: Int

    package init(key: String, protocolNumber: Int) {
        pKey = key
        pProtocol = protocolNumber
    }
}

/// `event_mission_claim` 응답 — 상태 모양(`AchievementStatus` — `event_missions` 포함) + 이 호출의 결과(`status`) · 받은 캐릭터.
package struct EventMissionClaimResponse: Decodable, Equatable, Sendable {
    /// 서버 결과 어휘(`status`) — `achievement_character_claim` 의 낱말 + `not_open` · `closed`.
    package enum Outcome: String, Equatable, Sendable, CaseIterable {
        /// 이번에 받았다.
        case ok
        /// 이미 받았다(또는 다른 길로 가졌다) — 오류가 아니다.
        case already
        /// 아직 못 채웠다.
        case notMet = "not_met"
        /// 숨김 계정 — 달성하지 않는다.
        case hidden
        case unknownKey = "unknown_key"
        /// 이 클라의 능력 번호로는 그 캐릭터를 못 그린다(`min_protocol` 이 같이 온다).
        case needsUpdate = "needs_update"
        /// 아직 이벤트 시작 전.
        case notOpen = "not_open"
        /// 받기 마감 뒤.
        case closed
    }

    package var status: AchievementStatus
    /// nil = 모르는 어휘 · 칸 없음.
    package var outcome: Outcome?
    /// 이 호출이 실제로 준 캐릭터(`claimed_now[].character_id`).
    package var claimedCharacterIDs: [String]
    /// `needs_update` 면 서버가 요구한 능력 번호. 그 밖엔 nil.
    package var minProtocol: Int?

    package init(status: AchievementStatus, outcome: Outcome?, claimedCharacterIDs: [String] = [], minProtocol: Int? = nil) {
        self.status = status
        self.outcome = outcome
        self.claimedCharacterIDs = claimedCharacterIDs
        self.minProtocol = minProtocol
    }

    private enum CodingKeys: String, CodingKey { case status, claimedNow, minProtocol }
    private struct ClaimedCharacter: Decodable {
        let characterId: String?
        init(from decoder: Decoder) throws {
            characterId = (try? decoder.container(keyedBy: Key.self))?.achievementLossy(String.self, forKey: .characterId)
        }
        enum Key: String, CodingKey { case characterId }
    }

    package init(from decoder: Decoder) throws {
        let state = try AchievementStatus(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(status: state,
                  outcome: c.achievementLossy(String.self, forKey: .status).flatMap(Outcome.init(rawValue:)),
                  claimedCharacterIDs: (c.achievementLossyList(ClaimedCharacter.self, forKey: .claimedNow) ?? [])
                    .compactMap(\.characterId).filter { !$0.isEmpty },
                  minProtocol: c.achievementLossyInt(forKey: .minProtocol))
    }
}

extension SupabaseWorkService {
    package nonisolated static let eventMissionClaimPath = "/rest/v1/rpc/event_mission_claim"

    /// 이벤트 미션 받기. `event_mission_claim(p_key, p_protocol)` — 응답은 상태 모양 + 결과 어휘 + 받은 캐릭터.
    /// 함수가 없는 서버(적용 전 — PGRST202)는 `.databaseSchemaMissing` 으로 throw 한다 — 그런 서버는 `event_missions` 도 안 줘서 버튼이 없다.
    package func eventMissionClaim(accessToken: String, key: String, protocolNumber: Int) async throws -> EventMissionClaimResponse {
        let data = try await send(
            path: Self.eventMissionClaimPath,
            method: "POST",
            body: EventMissionClaimRequest(key: key, protocolNumber: protocolNumber),
            accessToken: accessToken,
            prefer: nil
        )
        return try decoder.decode(EventMissionClaimResponse.self, from: data)
    }
}

// MARK: - 관대한 디코드(모듈 안 — `AchievementStatus.init(from:)` 이 쓴다)

/// 이벤트 미션 한 항목. 키 · 캐릭터 · 제목 · 목표(1 이상)가 없으면 nil — 그 항목만 버린다(날것의 키나 0 목표를 그리지 않는다).
/// 받음 · 달성 칸이 없거나 모양이 틀리면 **아니다**(받았다고 그리면 안 준 캐릭터를 준 것처럼, 채웠다고 그리면 서버가 안 줄 [받기]를 세운다).
struct AchievementLossyEventMission: Decodable {
    let mission: EventMission?

    enum CodingKeys: String, CodingKey {
        case key, characterId, title, subtitle, targetSeconds, progressSeconds, startsAt, endsAt, claimUntil, state, achieved, claimed, sort
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self),
              let key = c.achievementLossy(String.self, forKey: .key), !key.isEmpty,
              let characterID = c.achievementLossy(String.self, forKey: .characterId), !characterID.isEmpty,
              let title = c.achievementLossy(String.self, forKey: .title)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty,
              let target = c.achievementLossyInt(forKey: .targetSeconds), target > 0
        else {
            mission = nil
            return
        }
        mission = EventMission(
            key: key,
            characterID: characterID,
            title: title,
            subtitle: c.achievementLossy(String.self, forKey: .subtitle)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            targetSeconds: target,
            progressSeconds: c.achievementLossyInt(forKey: .progressSeconds) ?? 0,
            startsAt: Self.date(c.achievementLossy(String.self, forKey: .startsAt)),
            endsAt: Self.date(c.achievementLossy(String.self, forKey: .endsAt)),
            claimUntil: Self.date(c.achievementLossy(String.self, forKey: .claimUntil)),
            // 'ended' 만 끝이다. 칸이 없거나 모르는 낱말이면 기간 중으로 읽는다(서버가 기간 밖이면 항목 자체를 안 준다).
            phase: c.achievementLossy(String.self, forKey: .state).flatMap(EventMission.Phase.init(rawValue:)) ?? .open,
            achieved: c.achievementLossy(Bool.self, forKey: .achieved) ?? false,
            claimed: c.achievementLossy(Bool.self, forKey: .claimed) ?? false,
            sort: c.achievementLossyInt(forKey: .sort) ?? Int.max
        )
    }

    /// "+09:00" ISO-8601(소수 없음 · 있음 둘 다). `ISO8601DateFormatter` 는 Sendable 이 아니라 부를 때마다 만든다(항목 하나에 셋 — 드물다).
    static func date(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let parsed = plain.date(from: raw) { return parsed }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: raw)
    }
}
