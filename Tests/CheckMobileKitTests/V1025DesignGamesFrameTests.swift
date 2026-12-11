import Testing
@testable import CheckMobileKit

/// 새 디자인 4단계 — 게임 안쪽 공통 틀(SCREENS §8 대국 머리 · 선수 카드). 아이폰 뷰는 맥 시험이 못 보니 소스를 읽어 꼴의 자리를 잰다.
@Suite("새 디자인 4단계 — 게임 안쪽 틀")
@MainActor
struct V1025DesignGamesFrameTests {
    private static let components = "Sources/CheckMobileKit/Games/GamesComponents.swift"

    @Test("선수 띠: Band 52 · radius.band · 얼굴 32 · 사이 12 · 차례 = accentLine 1.5 (옛 초록 2pt 테 없음)")
    func playerBand() throws {
        let code = try IntegrationContractTests.code(Self.components)
        #expect(code.contains("static let face: CGFloat = 32") && code.contains("static let minHeight: CGFloat = 52")
                && code.contains("static let turnLine: CGFloat = 1.5"))
        let band = try GamesChessSpectateTests.block(of: "struct GamesPlayerBand<Face: View, Name: View, Trailing: View>: View", in: code)
        #expect(band.contains("RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)") && band.contains("HStack(spacing: 12)"))
        #expect(band.contains("isTurn ? MobileTheme.accentLine : MobileTheme.stroke") && !band.contains("workingDot"),
                "차례 테가 초록이다 — 초록은 '근무 중' 뜻만(U-04)")
        #expect(band.contains("MobileTheme.type12Regular : MobileTheme.type12"))
    }

    @Test("차례 시계 글자: type17 500 고정폭 · 10초 이하 danger · 내 차례 accent · 관전 0초는 대기색")
    func turnClock() throws {
        let code = try IntegrationContractTests.code(Self.components)
        let clock = try GamesChessSpectateTests.block(of: "struct GamesTurnClockText: View", in: code)
        #expect(clock.contains(".font(MobileTheme.type17Num)") && clock.contains(".monospacedDigit()"))
        #expect(clock.contains("if seconds <= 10 { return MobileTheme.danger }") && clock.contains("return isMine ? MobileTheme.accent : MobileTheme.label"))
        let watch = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesGomokuWatch.swift")
        #expect(watch.contains("isMine: false, expired: MobileTheme.pending"), "관전 0초가 빨강이면 '졌다'로 읽힌다(맥 2026-09-30)")
    }

    @Test("오목 대국 · 관전 카드가 선수 띠를 쓴다 — 초상 32 · 이름 type15 600 · 옛 초 링 없음")
    func gomokuUsesBand() throws {
        let match = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesGomokuMatch.swift")
        let card = try GamesChessSpectateTests.block(of: "struct GamesGomokuPlayerCard: View", in: match)
        #expect(card.contains("GamesPlayerBand(isTurn: isTurn, status: subtitle)") && card.contains("size: GamesPlayerBandMetrics.face")
                && card.contains("font: MobileTheme.type15Strong") && card.contains("GamesGomokuTurnClock(store: store, isMine: isMySeat)"))
        #expect(!match.contains("GamesGomokuTurnRing") && !match.contains("Circle().trim("), "옛 초 링이 남았다")
        #expect(match.contains("GomokuPhoneText.myTurnHint(preview: previewPoint), MobileTheme.accent)"), "내 차례 줄이 초록이다(U-04)")
        let watch = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesGomokuWatch.swift")
        let row = try GamesChessSpectateTests.block(of: "private struct GamesGomokuWatchPlayerRow: View", in: watch)
        #expect(row.contains("GamesPlayerBand(isTurn: isTurn") && row.contains("mood: .plain, size: GamesPlayerBandMetrics.face"))
    }

    @Test("대국 머리: 이름 type15 600 + 부제 type12 label2")
    func navTitle() throws {
        let code = try IntegrationContractTests.code(Self.components)
        let title = try GamesChessSpectateTests.block(of: "struct GamesNavTitle<Subtitle: View>: View", in: code)
        #expect(title.contains(".font(MobileTheme.type15Strong)") && title.contains(".font(MobileTheme.type12Regular)") && !title.contains(".headline"))
    }

    @Test("체스 대국 · 관전도 선수 띠 — 시계 글자 type17(칸 바탕 없음 · 앰버 없음) · '좋음' 색 = accent")
    func chessUsesBand() throws {
        let match = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesChessMatch.swift")
        let card = try GamesChessSpectateTests.block(of: "struct GamesChessPlayerCard: View", in: match)
        #expect(card.contains("GamesPlayerBand(isTurn: isTurn, status: nil)") && card.contains("GamesChessClockLeaf(store: store, color: color, isTurn: isTurn, isMine: isMySeat)"))
        let clock = try GamesChessSpectateTests.block(of: "struct GamesChessClockLeaf: View", in: match)
        #expect(clock.contains(".font(MobileTheme.type17Num)") && !clock.contains(".background(RoundedRectangle"))
        let ink = try GamesChessSpectateTests.block(of: "enum GamesChessInk", in: match)
        #expect(ink.contains("case .good: return MobileTheme.accent") && !ink.contains("MobileTheme.working"), "체스 · 뒤집기 '좋음'이 초록이다(U-04)")
        let watch = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesChessWatch.swift")
        let row = try GamesChessSpectateTests.block(of: "private struct GamesChessWatchPlayerRow: View", in: watch)
        #expect(row.contains("GamesPlayerBand(isTurn: isTurn") && !row.contains("workingDot"))
        #expect(watch.contains("case .turn: return MobileTheme.accent"))
    }

    @Test("뒤집기 대국 · 관전도 선수 띠 — 옛 30초 링 없음 · 관전 0초 대기색 · 관전 진행 중 accent")
    func reversiUsesBand() throws {
        let match = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesReversiMatch.swift")
        let card = try GamesChessSpectateTests.block(of: "struct GamesReversiPlayerCard: View", in: match)
        #expect(card.contains("GamesPlayerBand(isTurn: isTurn, status: (subtitle, MobileTheme.label2))")
                && card.contains("GamesReversiTurnClock(store: store, turnSeconds: turnSeconds, isMine: isMySeat)"))
        #expect(!match.contains("Circle().trim(") && !match.contains("GamesReversiTurnRing"), "옛 30초 링이 남았다")
        let watch = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesReversiWatch.swift")
        let row = try GamesChessSpectateTests.block(of: "private struct GamesReversiWatchPlayerRow: View", in: watch)
        #expect(row.contains("GamesPlayerBand(isTurn: isTurn") && !watch.contains("Circle().trim("))
        #expect(watch.contains("isMine: false, expired: MobileTheme.pending") && watch.contains("case .turn: return MobileTheme.accent"))
    }
}

