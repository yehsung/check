import Testing
@testable import CheckMobileKit

/// B14(#d_9hEwOpsxynWy · 동작 인계 behavior-1208 §2) — 게임 결과 = 판 위 유리 덮개 하나 + 접기 + 화면 아래 고정 [로비로][다시].
/// 글 · 루비 값 · 다시 흐름은 게임마다 그대로. 아이폰 뷰는 맥 시험이 못 보니 소스를 읽어 자리를 잰다.
@Suite("1.0.25 B14 — 결과 덮개")
@MainActor
struct V1025ResultOverlayTests {
    private static let overlay = "Sources/CheckMobileKit/Games/GamesResultOverlay.swift"

    @Test("문구: 접기 · 펼치기 · [로비로]는 오목 로비 단추와 같은 글")
    func texts() {
        #expect(GamesResultText.fold == "결과 접기")
        #expect(GamesResultText.backToLobby == GomokuPhoneText.backToLobby)
        #expect(GamesResultText.rubyAccessibility("+5") == "루비 +5")
        #expect(!GamesResultText.foldHint.isEmpty && !GamesResultText.expandHint.isEmpty)
    }

    @Test("덮개: radius.card 유리 · 캐릭터 56 · 제목 type26(이김 accent) · 까닭 type13 label2 · 접기 ⌄ 30 원 · 접히면 알약(⌃)")
    func overlayShape() throws {
        let code = try IntegrationContractTests.code(Self.overlay)
        let view = try GamesChessSpectateTests.block(of: "struct GamesResultOverlay<Portrait: View, Extra: View>: View", in: code)
        #expect(view.contains("RoundedRectangle(cornerRadius: MobileTheme.radiusCard, style: .continuous)")
                && view.contains(".background(FloatingGlassBackground(shape: shape))"))
        #expect(view.contains(".aingType26()") && view.contains("tone == .won ? MobileTheme.accent : MobileTheme.label"))
        #expect(view.contains(".font(MobileTheme.type13)") && view.contains(".foregroundStyle(MobileTheme.label2)"))
        #expect(view.contains("if isFolded {") && view.contains("foldedPill") && view.contains("isFolded = false") && view.contains("chevron.up"))
        #expect(code.contains("static let portrait: CGFloat = 56") && code.contains("static let foldCircle: CGFloat = 30"))
        let fold = try GamesChessSpectateTests.block(of: "private struct GamesResultFoldButton: View", in: code)
        #expect(fold.contains("isFolded = true") && fold.contains("chevron.down") && fold.contains("AingButtonMetrics.minimumTarget"))
        let ruby = try GamesChessSpectateTests.block(of: "struct GamesResultRubyDelta: View", in: code)
        #expect(ruby.contains("delta > 0 ? MobileTheme.accent : (delta < 0 ? MobileTheme.label2 : MobileTheme.label)") && !ruby.contains("danger"),
                "루비 증감 색: + accent / − label2(SCREENS §8)")
    }

    @Test("아래 단추 줄: [로비로] 회색 50 + [다시] 주 50 · 한 줄에 안 들면 위아래([다시] 위)")
    func actions() throws {
        let code = try IntegrationContractTests.code(Self.overlay)
        let bar = try GamesChessSpectateTests.block(of: "struct GamesResultActions: View", in: code)
        #expect(bar.contains("kind: .gray, size: .lg, fillsWidth: true") && bar.contains("kind: .filled, size: .lg, fillsWidth: fillsWidth"))
        #expect(bar.contains("ViewThatFits(in: .horizontal)"))
        let bottom = try GamesChessSpectateTests.block(of: "struct GamesBottomBar<Content: View>: View", in: code)
        #expect(bottom.contains(".background(MobileTheme.background)"), "아래 막대가 비친다 — 스크롤한 판이 단추 글자와 겹친다")
    }

    @Test("오목 결과: 덮개 + 아래 고정 단추 줄 — 로비 · 다시 흐름 · 막힘 조건은 옛 결과 카드 그대로 · 새 판이면 다시 펼침")
    func gomokuWiring() throws {
        let match = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesGomokuMatch.swift")
        let result = try GamesChessSpectateTests.block(of: "struct GamesGomokuResult: View", in: match)
        #expect(result.contains("GamesResultOverlay(title: GomokuPhoneText.outcomeTitle(match.outcome), tone: tone,")
                && result.contains("reason: chrome.endReason(match.endReason, outcome: match.outcome), ruby: ruby,"))
        #expect(result.contains("GamesBottomBar {") && result.contains("GamesResultActions(againTitle: gomoku.isSwitchedOff ? nil : chrome.rematchTitle, againDisabled: gomoku.isBusy || gomoku.outgoing != nil,")
                && result.contains("onLobby: { gomoku.backToLobby() }, onAgain: rematch)"))
        #expect(result.contains("gomoku.restartAIMatch()") && result.contains("Task { await gomoku.rematch() }"))
        #expect(result.contains(".onChange(of: match.id) { _, _ in isFolded = false }"))
        #expect(result.contains("expression: tone == .lost ? .negative : .neutral"), "덮개 캐릭터가 결과 표정을 모른다")
        #expect(!result.contains("InsetGroup {"), "옛 결과 카드가 남았다")
    }

    @Test("체스 결과: 판 위 덮개(판 접근성 요소 바깥) · 옛 판 위 결과 카드 없음 · 끝나면 같은 아래 막대 [로비로](+ 로봇 [다시 두기])")
    func chessWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesChessMatch.swift")
        #expect(!code.contains("GamesChessResultCard"), "옛 판 위 결과 카드가 남았다")
        let board = try GamesChessSpectateTests.block(of: "private func board(match: ChessMatchState, chrome: GamesChessMatchChrome, visible: CGSize) -> some View", in: code)
        let ignore = try #require(board.range(of: ".accessibilityElement(children: .ignore)"))
        let cover = try #require(board.range(of: "resultOverlay(result, match: match)"))
        #expect(ignore.upperBound < cover.lowerBound, "덮개가 판 접근성 요소(.ignore) 안쪽에 있다 — 덮개 글 · 접기 단추가 읽히지 않는다")
        #expect(code.contains("note: result.rubyNote, isFolded: $resultFolded)") && code.contains("ruby: result.showsRubyDelta ? (result.rubyDelta, result.rubyDeltaText) : nil,"))
        #expect(code.contains("GamesResultActions(againTitle: showsPlayAgain && !store.isSwitchedOff ? GamesChessText.playAgain : nil,")
                && code.contains("onLobby: { store.backToLobby() }, onAgain: { store.restartAIMatch() })"))
        #expect(code.contains("GamesBottomBar {") && code.contains("resultFolded = false"))
    }

    @Test("뒤집기 결과: 판 위 덮개 — 점수 줄 · 환불/기록 없음 한 줄 그대로 · 옛 결과 카드 없음 · 같은 아래 막대")
    func reversiWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesReversiMatch.swift")
        #expect(!code.contains("GamesReversiResultCard"), "옛 판 위 결과 카드가 남았다")
        #expect(code.contains("highlight: result.scoreLine, note: result.rubyNote, isFolded: $resultFolded)"))
        #expect(code.contains("GamesResultActions(againTitle: showsPlayAgain && !reversi.isSwitchedOff ? ReversiPhoneText.aiRematch : nil,")
                && code.contains("onLobby: { reversi.backToLobby() }, onAgain: { reversi.restartAIMatch() })"))
        #expect(code.contains("GamesBottomBar {") && code.contains("resultFolded = false") && !code.contains("MobileTheme.hairline"))
    }

    @Test("1:1 테트리스 결과: 판 상자 위 덮개(판 접근성 요소 바깥) · 판을 어둡게 덮지 않음 · 조작 줄 자리에 [로비로] · 옛 결과 카드 없음")
    func tetrisDuelWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesTetrisDuelMatch.swift")
        #expect(!code.contains("private func resultCard(") && !code.contains("Color.black.opacity(0.35)"))
        let box = try GamesChessSpectateTests.block(of: "private func boardBox(chrome: GamesTetrisDuelChrome) -> some View", in: code)
        #expect(box.contains("GamesResultOverlay(title: result.title, tone: tone,") && box.contains("ruby: result.showsRuby ? (result.rubyDelta, result.rubyDeltaText) : nil,"))
        #expect(code.contains("GamesResultActions(againTitle: nil, lobbyTitle: TetrisPhoneText.backToLobby,") && code.contains("onLobby: { tetris.backToLobby() })"))
        #expect(code.contains("resultFolded = false"))
    }

    @Test("알까기 결과: 판 위 덮개 · 옛 결과 카드 없음 · 끝나면 같은 아래 막대 [로비로] · 판돈 0 판 루비 칸 없음")
    func alkkagiWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesAlkkagiMatch.swift")
        #expect(!code.contains("GamesAlkkagiResultCard"), "옛 결과 카드가 남았다")
        #expect(code.contains("resultOverlay(alkkagi: alkkagi, state: state, me: me)") && code.contains("guard let delta = alkkagi.rubyDelta, (state.stake ?? 1) > 0 else { return nil }"))
        #expect(code.contains("GamesResultActions(againTitle: nil, lobbyTitle: AlkkagiPhoneText.backToLobby, onLobby: { alkkagi.backToLobby() })"))
        #expect(code.contains("GamesBottomBar {") && !code.contains(".background(.bar)") && code.contains(".onChange(of: state.id) { _, _ in resultFolded = false }"))
    }

    @Test("1:1 길건너 결과: 판 접근성 요소 바깥 덮개(옛 카드는 안쪽이라 보이스오버가 못 읽었다) · 최종 점수 줄 · 아래 [로비로]")
    func crossyDuelWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesCrossyDuelMatch.swift")
        #expect(!code.contains("GamesCrossyDuelResultCard"), "옛 결과 카드가 남았다")
        let ignore = try #require(code.range(of: ".accessibilityElement(children: .ignore)"))
        let cover = try #require(code.range(of: "resultOverlay(duel: duel, match: match)"))
        #expect(ignore.upperBound < cover.lowerBound, "덮개가 판 접근성 요소 안쪽이다")
        #expect(code.contains("ruby: match.stake > 0 ? (delta, CrossyDuelPhoneText.rubyLine(delta)) : nil,") && code.contains("highlight: score, isFolded: $resultFolded)"))
        #expect(code.contains("GamesResultActions(againTitle: nil, lobbyTitle: CrossyDuelPhoneText.backToLobby, onLobby: { duel.backToLobby() })"))
    }

    @Test("큐브 결과: 판이 가로뿐이라 세로 등수 화면 맨 위에 같은 모양 카드(접기 없음) · [최종 판]은 카드 안 · 아래 고정 [나가기][한 판 더] · 등수 줄 내 줄 칠")
    func rummyWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesRummyResult.swift")
        let overlay = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesResultOverlay.swift")
        #expect(overlay.contains("var foldable: Bool = true") && overlay.contains("if foldable {"))
        #expect(code.contains("isFolded: .constant(false), foldable: false)") && code.contains("ruby: net.map { ($0, GamesRummyText.net($0)) },"))
        #expect(code.contains("GamesResultActions(againTitle: rummy.isSwitchedOff ? nil : GamesRummyText.playAgain,") && code.contains("onLobby: { rummy.dismissResult() },"))
        #expect(code.contains("return GamesBottomBar {") && !code.contains("InsetGroup"))
        #expect(code.contains("isMe ? MobileTheme.mineHighlight : Color.clear") && !code.contains("MobileTheme.gold.opacity(0.12)"))
        #expect(!code.contains("MobileTheme.working"), "U-04: 루비 + 는 accent")
    }

    @Test("마작 결과: 판 위 가로 덮개(머리 왼쪽 · 순위 줄 넷 오른쪽) · 손패 자리 아래 단추 줄 · 옛 판 결과 패널 없음 · 연습/무효 판 루비 없음")
    func mahjongWiring() throws {
        let result = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMahjongResult.swift")
        let table = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMahjongTable.swift")
        #expect(!result.contains("GamesMahjongMatchResultCard") && !table.contains("GamesMahjongMatchResultCard"), "옛 판 결과 패널이 남았다")
        #expect(result.contains("let showsRuby = !mahjong.isPractice && payload.match?.isVoid != true"))
        #expect(result.contains("isFolded: $isFolded, wide: true)") && result.contains("GamesResultRankLine(rank: GamesMahjongText.rank(seat.finalRank)"))
        #expect(result.contains("lobbyTitle: GamesMahjongText.practiceEnd,") && result.contains("onLobby: { store.mahjongDismissedMatchID = payload.match?.id },"))
        #expect(table.contains("GamesMahjongResultCover(store: store, payload: payload, isFolded: $resultFolded)")
                && table.contains(".offset(x: layout.hand.minX, y: layout.hand.minY)") && table.contains("resultFolded = false"))
    }

    @Test("데모 games/mahjong/result: 끝난 4인 판 상태가 풀린다(나 3등)")
    func mahjongDemoPayload() throws {
        let payload = try #require(MobileDemoMahjongResult.payload())
        #expect(payload.match?.matchStatus == .finished && payload.mySeat == 2 && payload.seats?.count == 4)
    }
}

