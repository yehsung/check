import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 순록 아잉이 맥 가지 검토(2026-11-23) 수리의 못 — 그 결함을 잡는 시험이다(수리를 되돌리면 빨갛다 — 기준선을 같이 둔다). 네트워크 · 사용자 도메인 · 창은 안 탄다.
// `event_missions` 항목을 이 빌드가 그릴 수 있는 캐릭터인지 안 보고 다 그렸다(`achievements_status()` 는 능력 번호를 안 받아 서버가 못 거른다)
// → 그릴 수 있는 캐릭터(`drawableCharacterIDs`)의 줄만 · 레일 배지도 그 줄만.

// MARK: - ③ 이벤트 줄 거르기

@MainActor
@Suite(.serialized) struct ReindeerEventDrawableFilterTests {
    static let futureID = "aing_future_event"
    static let futureKey = "xmas2027_work20"

    /// 이 빌드에 그림이 없는 캐릭터의 이벤트 항목(다음 이벤트가 같은 키로 새 캐릭터를 내는 경우) — 채워서 [받기] 가 설 줄.
    static func futureEvent(sort: Int = 5) -> String {
        REMFixture.event(progress: 72_000, achieved: true, key: Self.futureKey, sort: sort)
            .replacingOccurrences(of: "\"\(REMFixture.reindeer)\"", with: "\"\(Self.futureID)\"")
    }

    static func status(_ events: [String]) throws -> AchievementStatus {
        try REMFixture.decode(AchievementStatus.self, REMFixture.status(events: events))
    }

    @Test("그릴 수 없는 캐릭터의 이벤트 줄은 안 선다 · 배지에도 안 센다 — 순록 줄은 그대로 · 디코드는 그 항목을 버리지 않는다(거르기는 이 빌드의 그림 명단)")
    func dropsUndrawableEventRows() throws {
        #expect(!CheckMascotAssets.drawableCharacterIDs().contains(Self.futureID), "전제: 미래 캐릭터 그림이 번들에 있다")
        let reindeerClaimable = REMFixture.event(progress: 72_000, achieved: true)
        let store = V0317ShopTests.plainStore()
        store.achievements = try Self.status([reindeerClaimable])
        let badgeReindeerOnly = store.missionClaimableCount
        #expect(store.eventMissionRows.map(\.key) == [REMFixture.key])

        let mixed = try Self.status([Self.futureEvent(), reindeerClaimable])
        #expect(mixed.eventMissions.map(\.characterID).contains(Self.futureID), "전제: 디코드가 미래 항목을 이미 버렸다 — 거르기를 못 잰다")
        #expect(mixed.eventClaimable.count == 2, "전제: 미래 항목이 받을 줄이 아니다")
        store.achievements = mixed
        #expect(store.eventMissionRows.map(\.key) == [REMFixture.key], "그릴 수 없는 캐릭터 줄이 섰다 — \(store.eventMissionRows.map(\.characterID))")
        #expect(store.missionClaimableCount == badgeReindeerOnly, "배지가 그릴 수 없는 줄을 셌다(\(store.missionClaimableCount) vs \(badgeReindeerOnly))")

        // 미래 항목만 오면 묶음 자체가 없다.
        store.achievements = try Self.status([Self.futureEvent()])
        #expect(store.eventMissionRows.isEmpty)

        // 거르기는 스토어의 그림 명단을 본다: 그 명단에 미래 캐릭터를 꽂으면 선다 · 순록을 빼면 순록 줄이 빠진다(기준선 — 배선이 살아 있다).
        store.achievements = mixed
        store.drawableCharacterIDs = WorkTimerStore.bundledDrawableCharacterIDs + [Self.futureID]
        #expect(store.eventMissionRows.map(\.key) == [Self.futureKey, REMFixture.key], "명단에 넣었는데 미래 줄이 안 선다")
        #expect(store.missionClaimableCount == badgeReindeerOnly + 1)
        store.drawableCharacterIDs = WorkTimerStore.bundledDrawableCharacterIDs.filter { $0 != REMFixture.reindeer }
        #expect(store.eventMissionRows.isEmpty, "순록 그림이 없는 빌드(능력 11)에 순록 이벤트 줄이 섰다")
    }

    @Test("미션 화면: 그릴 수 없는 캐릭터 줄은 화면에 안 넘어간다(순록 줄만) — 배선은 스토어 줄 그대로")
    func panelGetsOnlyDrawableRows() throws {
        // 늦게 답하는 스텁 호스트(이 맥 밖으로 안 나간다) 위의 세션 · 팀 있는 스토어 — 미션 화면 갈래가 서게(이벤트 시험의 스토어와 같은 꼴).
        let host = V0355WeeklyStoreTests.host("reindeer-fix-panel")
        GomokuStubProtocol.register(host: host) { _, _, _ in .init(body: "[]", delay: 600) }
        let store = V0355WeeklyStoreTests.store(host: host, label: "reindeer-fix-panel", clock: V0355Clock(REMFixture.during))
        store.isMenuPresented = true
        store.isMissionPanelVisible = true
        store.achievements = try Self.status([Self.futureEvent(), REMFixture.event(progress: 3_600, achieved: false)])
        let panel = try V0356ReviewFixTests.panelNode("MissionPanel", in: store)
        let rows = try #require(Mirror(reflecting: panel).children.first { $0.label == "eventMissions" }?.value as? [EventMission])
        #expect(rows.map(\.characterID) == [REMFixture.reindeer], "미션 화면에 넘어간 줄 \(rows.map(\.characterID))")
    }
}
