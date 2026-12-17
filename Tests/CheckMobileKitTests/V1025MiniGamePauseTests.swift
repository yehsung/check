import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.25 새 디자인 4단계 · SCREENS §8 미니게임 정지 카드 — 떠 있는 작은 유리 + [계속 주][그만 보조] · 판 밖 글 = 앱 토큰.
/// 스크림(판을 다 가리는 불투명 바닥)은 그대로다 — 멈춰 놓고 다음 칸을 외우는 것이 이득이 되면 안 된다.
@MainActor
@Suite("1.0.25 미니게임 정지 카드 — 유리 카드 · [계속][그만] · 스크림 불투명 그대로")
struct V1025MiniGamePauseTests {
    @Test("카드 = 떠 있는 유리(모서리 24) · 글 = 앱 토큰 · [그만] 회색 보조 · 스크림은 여전히 불투명 판 색")
    func card() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMiniGamePause.swift")
        #expect(code.contains("FloatingGlassBackground(shape: RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous))"))
        #expect(code.contains("AingButton(GamesMiniGameText.resumeAction, systemImage: \"play.fill\", kind: .filled, size: .md, action: onResume)"))
        #expect(code.contains("AingButton(GamesMiniGameText.quitAction, systemImage: \"xmark\", kind: .gray, size: .md, action: onQuit)"))
        #expect(!code.contains("CheckTheme.primaryText") && !code.contains("CheckTheme.secondaryText") && !code.contains("CheckTheme.accent"))
        #expect(code.contains("CheckTheme.panel\n"), "스크림 바닥이 불투명 판 색이 아니다")
    }
}
