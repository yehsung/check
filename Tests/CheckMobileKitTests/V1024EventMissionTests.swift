import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 A01〕 크리스마스 근무 미션 → 순록 아잉이 — 맥 0.4.0 · 안드로이드 판 13(5986063c)과 같은 규약. 숫자는 서버 초안 계약 값.
@MainActor
@Suite("1.0.24 — 크리스마스 근무 미션(A01) · 순록 아잉이 · 능력 번호 12", .serialized)
struct V1024EventMissionTests {
    nonisolated static let key = ReindeerAingEvent.missionKey
    nonisolated static let reindeer = CharacterCatalog.reindeerAingID

    nonisolated static func event(progress: Int, state: String = "open", achieved: Bool, claimed: Bool = false,
                                  key: String = key, character: String = reindeer) -> String {
        """
        {"key":"\(key)","character_id":"\(character)","title":"크리스마스 근무 미션","subtitle":"12월 14일~25일에 20시간 근무하기",
         "target_seconds":72000,"progress_seconds":\(progress),"starts_at":"2026-12-14T00:00:00+09:00",
         "ends_at":"2026-12-26T00:00:00+09:00","claim_until":"2027-01-01T00:00:00+09:00","state":"\(state)",
         "achieved":\(achieved),"claimed":\(claimed),"sort":10}
        """
    }

    nonisolated static func status(_ events: [String], extra: String = "") -> String {
        let base = MeAchievementClaimTests.status()
        return String(base.dropLast()) + #","event_missions":[\#(events.joined(separator: ","))]"# + extra + "}"
    }

    static func decode(_ json: String) throws -> AchievementStatus {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(AchievementStatus.self, from: Data(json.utf8))
    }

    @Test("번호: 폰 번들이 순록까지 그리므로 12 · 순록 초상 둘이 번들에 있고 맥 원본과 같은 바이트 · 카드가 있다")
    func protocolTwelve() throws {
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: AingCharacterArt.knownIDs) == 12)
        #expect(ShopWire.reindeerProtocol == 12)
        for expression in [AingCharacterArt.Expression.neutral, .negative] {
            let phone = try #require(AingCharacterArt.portraitURL(id: Self.reindeer, expression: expression))
            let mac = IntegrationContractTests.root.appendingPathComponent("Sources/check/Resources/\(phone.lastPathComponent)")
            #expect(try Data(contentsOf: phone) == Data(contentsOf: mac), "\(phone.lastPathComponent) 가 맥 원본과 다르다")
        }
        #expect(MeCharacterCards.isKnown(Self.reindeer) && MeCharacterCards.image(id: Self.reindeer) != nil)
        #expect(MeCharacterCards.equippedID(fromServer: Self.reindeer) == Self.reindeer, "순록 착용자가 폰에서 아잉으로 접힌다")
    }

    @Test("줄 · 배지: 그릴 수 있는 캐릭터 줄만 · 받을 줄 수를 [미션] 배지에 더함 · 이벤트만 있어도 [미션] 줄이 선다 · 키 없는 옛 서버는 빈 묶음")
    func rowsAndBadge() async throws {
        let harness = await RankMeHarness(label: "v1024-event-rows") { _ in nil }
        defer { harness.tearDown() }
        let store = harness.me
        store.applyAchievementStatus(try Self.decode(Self.status([])))
        let badgeBefore = store.missionClaimableCount
        store.applyAchievementStatus(try Self.decode(Self.status([
            Self.event(progress: 75_601, achieved: true),
            Self.event(progress: 0, achieved: false, key: "future_event", character: "aing_future_event"),  // 1.0.25 부터 눈사람은 그릴 수 있다 — 모르는 id 로
        ])))
        #expect(store.eventMissionRows.map(\.key) == [Self.key], "그릴 수 없는 캐릭터의 줄이 섰다")
        #expect(store.eventMissionClaimableCount == 1)
        #expect(store.missionClaimableCount == badgeBefore + 1, "배지가 이벤트 받을 줄을 안 센다")
        #expect(store.showsMissionsRow && !store.missionsPageIsEmpty)

        store.applyAchievementStatus(try Self.decode(MeAchievementClaimTests.status()))
        #expect(store.eventMissionRows.isEmpty, "키 없는 옛 서버 응답 뒤에도 이벤트 줄이 남았다")
    }

    @Test("받기: event_mission_claim 에 키 · 번호(1.0.25 = 13) · 떠 있는 동안 다시 눌러도 하나 · ok 면 받음 + '받았어요' + 상점 다시 읽기")
    func claimOK() async throws {
        let response = Self.status([Self.event(progress: 75_601, achieved: true, claimed: true)],
                                   extra: #","status":"ok","claimed_now":[{"key":"\#(Self.key)","title":"크리스마스 근무 미션","character_id":"\#(Self.reindeer)"}]"#)
        let harness = await RankMeHarness(label: "v1024-event-claim") { request in
            switch request.rpcName {
            case "event_mission_claim": return .json(response)
            case "shop_state": return .json(#"{"ruby_balance":1000,"characters":[]}"#)
            default: return nil
            }
        }
        defer { harness.tearDown() }
        let store = harness.me
        store.applyAchievementStatus(try Self.decode(Self.status([Self.event(progress: 75_601, achieved: true)])))
        let shopBefore = harness.requests(rpc: "shop_state").count
        store.claimEventMission(key: Self.key)
        store.claimEventMission(key: Self.key)
        #expect(store.isClaimingEventMission(Self.key))
        await harness.quiesceMe()
        let sent = harness.requests(rpc: "event_mission_claim")
        #expect(sent.count == 1, "떠 있는 동안 두 번째 누름이 또 보냈다")
        let body = try #require(sent.first?.jsonBody)
        #expect(body["p_key"] as? String == Self.key && body["p_protocol"] as? Int == ShopWire.snowmanShowcaseProtocol, "\(body)")  // 1.0.27 = 14(눈사람 잠긴 칸 글자)
        #expect(store.eventMissionRows.first?.rowState == .claimed)
        #expect(store.eventMissionNotice == EventMissionCopy.received(name: MeCharacterCards.displayName(for: Self.reindeer)))
        #expect(harness.requests(rpc: "shop_state").count > shopBefore, "받은 뒤 상점을 다시 읽지 않았다(고르기 칸이 잠긴 채)")
        #expect(!store.isClaimingEventMission(Self.key))
    }

    @Test("거절 · 실패: needs_update 는 업데이트 글 · 줄이 사라진 closed 는 묶음 한 줄 · 연결 실패는 그 줄 실패 글 · 함수 없음은 이벤트 줄만 접음")
    func claimFailures() async throws {
        let needsUpdate = Self.status([Self.event(progress: 75_601, achieved: true)], extra: #","status":"needs_update","min_protocol":13"#)
        let closed = Self.status([], extra: #","status":"closed""#)
        let script = BaseLockedQueue<MobileStubResponse>([.json(needsUpdate), .json(closed), .networkFailure(), .missingFunction("event_mission_claim")])
        let harness = await RankMeHarness(label: "v1024-event-fail") { request in
            request.rpcName == "event_mission_claim" ? script.pop() : nil
        }
        defer { harness.tearDown() }
        let store = harness.me
        let open = try Self.decode(Self.status([Self.event(progress: 75_601, achieved: true)]))
        store.applyAchievementStatus(open)

        store.claimEventMission(key: Self.key)
        await harness.quiesceMe()
        #expect(store.eventMissionClaimFailure(Self.key) == EventMissionCopy.needsUpdate)

        store.claimEventMission(key: Self.key)
        await harness.quiesceMe()
        #expect(store.eventMissionRows.isEmpty && store.eventMissionNotice == EventMissionCopy.closed, "줄이 사라졌는데 말할 자리가 없다")

        store.applyAchievementStatus(open)
        store.claimEventMission(key: Self.key)
        await harness.quiesceMe()
        #expect(store.eventMissionClaimFailure(Self.key) == EventMissionCopy.claimFailed)
        #expect(store.eventMissionRows.first?.rowState == .claimable, "실패했는데 [받기]가 사라졌다(다시 누르는 것이 재시도)")

        store.claimEventMission(key: Self.key)
        await harness.quiesceMe()
        #expect(store.eventMissionRows.isEmpty && store.eventMissionClaimFailure(Self.key) == nil, "받기 함수 없는 서버에서 이벤트 줄을 접지 않았다")
        #expect(store.achievements?.sectionRows.isEmpty == false, "이벤트를 접으며 누적 줄까지 지웠다")

        store.clearMissionClaimFailures()
        #expect(store.eventMissionNotice == nil && store.eventMissionClaimFailures.isEmpty)
    }

    @Test("상점 · 고르기 잠긴 순록 칸: 아래 줄 '크리스마스 이벤트' · 누르면 기간 중엔 '근무 20시간이면 받아요', 12-26 부터 '보상이에요' · 개발 칸 글자는 그대로")
    func lockedReindeerTile() async throws {
        let during = Date(timeIntervalSince1970: 1_797_735_600)  // 2026-12-20 12:00 KST
        let harness = await RankMeHarness(label: "v1024-reindeer-tile", clockStart: during) { request in
            request.rpcName == "shop_state" ? .json(#"{"ruby_balance":1000,"characters":[]}"#) : nil
        }
        defer { harness.tearDown() }
        let store = harness.me
        await store.loadShop()  // 상점을 알아야 '안 가짐'이 선다(모르면 고르기가 서버에 맡긴다)
        #expect(store.isMissionLocked(Self.reindeer) && store.isMissionLocked(CharacterCatalog.devAingID))
        #expect(store.missionLockedCaption(Self.reindeer) == "크리스마스 이벤트")
        #expect(store.missionLockedHint(Self.reindeer) == ReindeerAingEvent.lockedHintDuring)
        #expect(store.missionLockedHint(CharacterCatalog.devAingID) == DevAingMission.lockedHint, "개발 칸 글자가 바뀌었다")
        store.selectShopItem(Self.reindeer)
        #expect(store.shopNotice == ReindeerAingEvent.lockedHintDuring && store.shopSelection == nil && store.shopGiftHintID == Self.reindeer,
                "순록 칸을 누르면 사는 줄로 고르거나 개발 아잉이 글자를 말한다")
        store.chooseCharacter(Self.reindeer)
        #expect(store.characterNotice == ReindeerAingEvent.lockedHintDuring)

        harness.clock.advance(ReindeerAingEvent.endsAt.timeIntervalSince(during))
        #expect(store.missionLockedHint(Self.reindeer) == ReindeerAingEvent.lockedHintAfter, "기간이 끝났는데 아직 '받아요'라고 한다")

        let tile = MeCharacterTileStatus.eventLocked(caption: store.missionLockedCaption(Self.reindeer), hint: ReindeerAingEvent.lockedHintAfter)
        #expect(tile.content == .locked("크리스마스 이벤트"))
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeCharacterViews.swift").filter { !$0.isWhitespace }
        #expect(views.contains("case.eventLocked(letcaption,lethint):return\"\\(name),\\(caption)—\\(hint)\""), "보이스오버가 순록 칸의 얻는 길을 안 읽는다")
        #expect(views.contains("lockedLabel=\"\\(name),잠김—\\(store.missionLockedHint(id))\""), "고르기 잠긴 칸 읽기가 개발 아잉이 글자로 고정됐다")
        #expect(views.components(separatedBy: "status=CharacterCatalog.isDevAing(id)?.missionLocked:.eventLocked(caption:store.missionLockedCaption(id),hint:store.missionLockedHint(id))").count - 1 == 2,
                "상점 · 고르기 두 칸 중 하나가 순록을 '미션 보상'으로 그린다")
    }

    @Test("보이스오버 글 · 화면 배선: 묶음은 미션 화면 맨 위 · 받기는 글자 [받기] · 계정 바꾸기 사슬이 이벤트 상태를 비운다")
    func textAndWiring() throws {
        let progress = try #require(try Self.decode(Self.status([Self.event(progress: 25_300, achieved: false)])).eventMissions.first)
        #expect(MeEventMissionText.accessibility(progress, characterName: "순록 아잉이", failure: nil)
                == "이벤트, 크리스마스 근무 미션, 7/20시간, 보상 순록 아잉이")  // 1.0.27 묶음 머리 '이벤트'(1월 대비)
        let ended = try #require(try Self.decode(Self.status([Self.event(progress: 25_300, state: "ended", achieved: false)])).eventMissions.first)
        #expect(MeEventMissionText.accessibility(ended, characterName: "순록 아잉이", failure: nil).contains("끝났어요"))

        let page = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeMissionsView.swift").filter { !$0.isWhitespace }
        #expect(page.contains("VStack(alignment:.leading,spacing:MobileTheme.rowSpacing){MeEventMissionsSection(store:store)MeDailyMissionsSection(store:store)"),
                "이벤트 묶음이 미션 화면 맨 위가 아니다")
        let row = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeEventMissionViews.swift").filter { !$0.isWhitespace }
        #expect(row.contains("store.claimEventMission(key:mission.key)"))
        #expect(row.contains(".opacity(state==.endedUnmet?0.55:1)"))
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeStore.swift").filter { !$0.isWhitespace }
        #expect(store.contains("eventMissionClaimsInFlight.removeAll()eventMissionClaimFailures=[:]eventMissionNotice=nil"))
    }
}

/// 응답 차례(잠금 — 스텁 응답기는 다른 스레드에서 부른다).
final class BaseLockedQueue<Element>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Element]
    init(_ items: [Element]) { self.items = items }
    func pop() -> Element? {
        lock.lock(); defer { lock.unlock() }
        return items.isEmpty ? nil : items.removeFirst()
    }
}
