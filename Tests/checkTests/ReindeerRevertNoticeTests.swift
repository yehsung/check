import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 순록 아잉이 맥 가지 검토(2026-11-23) 수리의 못 — 그 결함을 잡는 시험이다(수리를 되돌리면 빨갛다 — 기준선을 같이 둔다). 네트워크 · 사용자 도메인 · 창은 안 탄다.
// not_owned 되돌림이 미션 보상(순록 · 개발)에 '상점에서 살 수 있어요'라고 말했다(판매하지 않으니 거짓) → 얻는 길을 말한다(순록은 날짜로 갈린다).

@MainActor
@Suite(.serialized) struct ReindeerRevertNoticeTests {
    static let reindeer = ReindeerShopBarTests.reindeer
    static let dev = ReindeerShopBarTests.dev
    static let during = ReindeerShopBarTests.during
    static let after = ReindeerShopBarTests.after

    static func shopRows() -> [ShopCharacterRow] { ReindeerShopBarTests.shopRows() }

    @Test("되돌림 문구: 미션 보상(순록 기간 중 · 끝난 뒤 · 개발)은 '상점에서 살 수 있어요'가 아니라 얻는 길 · 선물 · 뽑기 · 상점 캐릭터는 그대로(기준선)")
    func revertNoticeSpeaksTheMissionPath() {
        let rows = Self.shopRows()
        #expect(WorkTimerStore.revertNotice(for: Self.reindeer, rows: rows, now: Self.during)
                == "아직 없는 캐릭터라 기본으로 돌아갔어요 — " + ReindeerAingEvent.lockedHintDuring)
        #expect(WorkTimerStore.revertNotice(for: Self.reindeer, rows: rows, now: Self.after)
                == "아직 없는 캐릭터라 기본으로 돌아갔어요 — " + ReindeerAingEvent.lockedHintAfter)
        #expect(WorkTimerStore.revertNotice(for: Self.dev, rows: rows, now: Self.during)
                == "아직 없는 캐릭터라 기본으로 돌아갔어요 — " + DevAingMission.lockedHint)
        // 서버 행이 아직 없어도(12-14 아침 적용 전) 내장 id 로 가른다.
        #expect(WorkTimerStore.revertNotice(for: Self.reindeer, rows: [], now: Self.during).hasSuffix(ReindeerAingEvent.lockedHintDuring))
        for id in [Self.reindeer, Self.dev] {
            #expect(!WorkTimerStore.revertNotice(for: id, rows: rows, now: Self.during).contains("상점에서 살 수 있어요"), "\(id)")
        }
        // 기준선 — 다른 갈래는 그대로.
        #expect(WorkTimerStore.revertNotice(for: CharacterCatalog.goldAingID, rows: []) == WorkTimerStore.gachaOnlyRevertNotice)
        #expect(WorkTimerStore.revertNotice(for: CharacterCatalog.cakeChocoAingID, rows: []) == WorkTimerStore.giftOnlyRevertNotice)
        #expect(WorkTimerStore.revertNotice(for: "fox", rows: []) == WorkTimerStore.notOwnedRevertNotice)
    }

    @Test("되돌림 실제 길: 순록을 입은 채 set_character 가 not_owned → 아잉으로 되돌리고 스토어 시계의 얻는 길을 말한다(기간 중 · 끝난 뒤)")
    func notOwnedRevertPath() async throws {
        for (label, now, expected) in [("during", Self.during, ReindeerAingEvent.lockedHintDuring), ("after", Self.after, ReindeerAingEvent.lockedHintAfter)] {
            let host = "reindeer-revert-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
            TokenBoardURLProtocol.setResponse(#"{"status":"not_owned","id":"aing_reindeer"}"#, forHost: host)
            let store = V0317ShopTests.stubStore(host: host, function: #function + label)
            store.clock = { now }
            store.characterDefaults.set(Self.reindeer, forKey: CharacterSelection.defaultsKey)
            let selection = CharacterSelection(defaults: store.characterDefaults, catalog: CheckCharacter3DScene.catalog)
            #expect(selection.selectedID == Self.reindeer, "준비 실패 — 기준선이 아잉이면 이 시험은 공허하다")
            store.syncMessage = "시작값"
            await store.pushCharacter(Self.reindeer, announcesFailure: false)
            #expect(selection.selectedID == CharacterCatalog.builtInAingID, "not_owned 인데 순록 그대로다")
            #expect(store.syncMessage == "아직 없는 캐릭터라 기본으로 돌아갔어요 — " + expected, "\(label): '\(store.syncMessage)'")
        }
    }
}
