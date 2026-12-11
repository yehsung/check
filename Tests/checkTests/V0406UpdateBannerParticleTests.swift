import Foundation
import Testing
@testable import CheckCore

// 〔맥 0.4.6 · 12-12〕 메뉴 위 업데이트 배너 "새 버전 v0.4.7가 나왔어요" — 버전 끝 숫자 소리에 맞춰 '이/가'를 고른다
// (0 영 · 1 일 · 3 삼 · 6 육 · 7 칠 · 8 팔 = '이'). 조사 규칙은 공용 코어 `KoreanParticle`(시험은 GroupGameBlocksCoreTests).

@Suite("업데이트 배너 — 버전 뒤 조사")
struct V0406UpdateBannerParticleTests {
    @Test("배너 글은 버전 끝소리로 '이/가'를 고른다 — 'v0.4.7이' · 'v0.4.2가'")
    func bannerUsesSubjectParticle() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/check/CheckMenuView.swift")
        let code = try String(contentsOf: url, encoding: .utf8)
        #expect(code.contains("\"새 버전 \\(versionText)\\(KoreanParticle.subject(versionText)) 나왔어요\""))
        #expect(!code.contains("\\(versionText)가 나왔어요"), "늘 '가'를 붙이던 옛 글")
        #expect("새 버전 v0.4.7\(KoreanParticle.subject("v0.4.7")) 나왔어요" == "새 버전 v0.4.7이 나왔어요")
        #expect("새 버전 v0.4.9\(KoreanParticle.subject("v0.4.9")) 나왔어요" == "새 버전 v0.4.9가 나왔어요")
    }
}
