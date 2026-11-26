import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 대결 묶음 — 대결 화면의 **내 얼굴**(오목 · 체스(테트리스 · 길건너 · 알까기 · 큐브 · 마작이 같이 씀) · 아잉 뒤집기).
//  · 그룹 없는 개인은 팀 명단이 없다(GR-02). 명단의 내 줄만 보던 옛 길은 이름 '나' · 사진 없음으로 떨어졌다.
//    지금은 스토어의 내 칸(`myPersonCard` — 명단 → 그룹 현황 → 로그인 별명)을 읽는다(인계 HANDOFF-mac-int-1126 '게임 추가').
//  · 캐릭터는 이 맥에서 고른 캐릭터 — 스토어의 `characterDefaults`(앱에선 `.standard`)를 읽어, 시험이 사용자 설정을 건드리지 않는다.
//  · legacy 팀원은 지금처럼 명단의 내 줄 이름.

private typealias F = GroupScreensFixture

@Suite(.serialized)
@MainActor
struct DuelMyFaceGroupTests {
    /// 기본 캐릭터(aing)가 아닌 캐릭터 하나를 이 스토어의 캐릭터 설정에 고른다 — '기본 얼굴로 떨어짐'과 구별되게.
    private func pickNonDefaultCharacter(_ store: WorkTimerStore, _ label: String, function: String = #function) -> String {
        store.characterDefaults = CheckTestScratch.defaults("duel-face-character-" + label, function: function)
        let catalog = CheckCharacter3DScene.catalog
        let id = catalog.allIDs.first { $0 != GomokuPlayerFace.fallbackCharacterID } ?? GomokuPlayerFace.fallbackCharacterID
        #expect(id != GomokuPlayerFace.fallbackCharacterID, "카탈로그에 기본 말고 다른 캐릭터가 없다(기준선)")
        #expect(CharacterSelection(defaults: store.characterDefaults, catalog: catalog).select(id), "캐릭터를 못 골랐다(기준선)")
        return id
    }

    @Test("group 모드 개인(그룹 없음) — 내 얼굴이 로그인 별명 · 내가 고른 캐릭터(세 얼굴 모두)")
    func personalFaceUsesMyCardAndMyCharacter() {
        let store = groupScreenStore("duel-face-personal")
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([]))
        store.displayName = "혼자별"
        let character = pickNonDefaultCharacter(store, "personal")

        // 기준선: 정말로 명단이 없는 개인이다(옛 길이면 '나'로 떨어지는 자리).
        #expect(store.isPersonal)
        #expect(!store.teamMembers.contains { $0.id == F.me }, "명단에 내 줄이 있다 — 개인 경우가 아니다")

        let gomoku = GomokuPlayerFace.me(from: store)
        #expect(gomoku.name == "혼자별", "오목 내 얼굴 이름이 기본('나')으로 떨어졌다")
        #expect(gomoku.characterID == character, "오목 내 얼굴이 내가 고른 캐릭터가 아니다")
        #expect(gomoku != GomokuPlayerFace.fallback)

        let chess = ChessPlayerFace.me(from: store)
        #expect(chess.name == "혼자별", "체스 계열 내 얼굴 이름이 기본('나')으로 떨어졌다")
        #expect(chess.characterID == character)

        let reversi = ReversiPlayerFace.me(from: store)
        #expect(reversi.name == "혼자별", "아잉 뒤집기 내 얼굴 이름이 기본('나')으로 떨어졌다")
        #expect(reversi.characterID == character)
        #expect(reversi.userID == F.me.lowercased(), "순위표 내 줄 칠하기 id 가 빠졌다")
    }

    @Test("legacy 팀원 — 지금처럼 명단의 내 줄 이름 · 내가 고른 캐릭터")
    func legacyTeamFaceKeepsRosterName() {
        let store = groupScreenStore("duel-face-legacy", bootstrap: F.bootstrap(mode: "legacy", groupsUI: false))
        defer { groupScreenStopLoops(store) }
        store.displayName = "로그인별명"
        store.currentTeamID = F.teamA
        store.teamMembers = [TeamMemberStatus(id: F.me, name: "명단이름", status: .offWork, updatedAt: nil,
                                              currentSessionStartedAt: nil)]
        let character = pickNonDefaultCharacter(store, "legacy")
        #expect(!store.isGroupMode, "legacy 기준선이 group 모드다")

        #expect(GomokuPlayerFace.me(from: store).name == "명단이름", "legacy 팀원 이름이 명단의 내 줄이 아니다")
        #expect(ChessPlayerFace.me(from: store).name == "명단이름")
        #expect(ReversiPlayerFace.me(from: store).name == "명단이름")
        #expect(GomokuPlayerFace.me(from: store).characterID == character)
    }

    @Test("로그아웃 — 지금처럼 기본 얼굴 이름('나')")
    func signedOutFaceFallsBackToMe() {
        let store = groupScreenStore("duel-face-signed-out")
        defer { groupScreenStopLoops(store) }
        store.session = nil
        store.displayName = "남은별명"
        #expect(GomokuPlayerFace.me(from: store).name == "나")
        #expect(ChessPlayerFace.me(from: store).name == "나")
        #expect(ReversiPlayerFace.me(from: store).name == "나")
    }
}
