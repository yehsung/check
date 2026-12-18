import CheckCore
@testable import CheckMobileKit
import Testing

/// 〔1.0.27 · 눈사람 잠긴 칸〕 캐릭터 타일 이름 — 원격 그림 캐릭터도 id 가 아니라 이름으로 선다(12-18 실제 화면 캡처에서 'aing_snowman' 이 보였다).
struct V1027SnowmanTileNameTests {
    @Test func 눈사람_타일은_id가_아니라_이름으로_선다() {
        #expect(MeCharacterName.display("aing_snowman") == "눈사람 아잉이")
    }

    @Test func 원격_그림_목록의_캐릭터는_모두_이름이_있다() {
        for entry in RemoteArtCharacters.all {
            #expect(MeCharacterName.display(entry.id) == entry.displayName)
        }
    }

    @Test func 모르는_캐릭터는_여전히_id로_선다() {
        #expect(MeCharacterName.display("aing_unknown_test") == "aing_unknown_test")
    }
}
