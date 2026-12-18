import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 출시 전 · 대표 12-12 #91CB89B7〕 두 폰 마지막 확인 자료를 보고 고칠 점 셋.
/// ① 기권 확인 = 판 위 가운데 상자(안드로이드 옛 `BoardConfirmCard` 와 같은 값) — B5 '확인 창은 모두 아래 확인 시트로'를 기권에서만 바꿈.
/// ② 남은 아래 확인 시트 간격(안드로이드 `handoff/android-ceo-fixes-1212.md` ② 와 같은 값).
/// ③ 대화방 강조색 — 어두운 모드만 1.0.24(031f7eb6) 파랑, 밝은 모드는 라벤더 그대로.
/// 화면은 `#if os(iOS)` 라 맥 스위트가 못 그린다 — 값은 소스 계약(주석 걷고)으로, 색은 팔레트로 잰다.
@MainActor
@Suite("1.0.25 출시 전 · 대표 고칠 점 셋(12-12)")
struct V1025CeoFixes1212Tests {
    private static func code(_ path: String) throws -> String {
        try IntegrationContractTests.code("Sources/CheckMobileKit/" + path)
    }

    // MARK: ① 기권 확인 = 판 위 가운데 상자

    /// 기권 확인이 있는 판 화면 전부(안드로이드와 같은 곳 — 윷 · 줄다리기는 손대지 않는다).
    static let resignSites: [(path: String, flag: String, call: String)] = [
        ("Games/GamesGomokuMatch.swift", "$showsResignConfirm", "await gomoku.resign()"),
        ("Games/GamesChessMatch.swift", "$confirmsResign", "await store.resign()"),
        ("Games/GamesChessAIViews.swift", "$showsResignConfirm", "await store.resign()"),
        ("Games/GamesReversiMatch.swift", "$confirmsResign", "await reversi.resign()"),
        ("Games/GamesTetrisDuelMatch.swift", "$confirmsResign", "await tetris.resign()"),
        ("Games/GamesAlkkagiMatch.swift", "$confirmingResign", "await alkkagi.resign()"),
        ("Games/GamesCrossyDuelMatch.swift", "$confirmingResign", "await duel.resign()"),
        ("Games/GamesSoccerScreen.swift", "$confirmingResign", "await duel.resign()"),
        ("Games/GamesHillDuelScreen.swift", "$confirmingResign", "await duel.resign()"),
    ]

    @Test("기권 확인 아홉 곳이 모두 판 위 가운데 상자다 — 아래 시트 · 시스템 창이 아니다, RPC 는 상자의 확인 안에서만")
    func resignUsesCenterBox() throws {
        for site in Self.resignSites {
            let source = try Self.code(site.path)
            let block = try GamesChessSpectateTests.block(of: ".aingCenterConfirm(isPresented: \(site.flag))", in: source)
            #expect(block.contains("AingCenterConfirm(") || block.contains("GamesSoccerResignConfirm("), "\(site.path): 가운데 상자가 아니다")
            #expect(!source.contains(".sheet(isPresented: \(site.flag))"), "\(site.path): 기권 확인이 아직 아래 시트다")
            #expect(!source.contains(".confirmationDialog(") && !source.contains(".alert("), "\(site.path): 시스템 확인 창이 남았다")
            if site.path != "Games/GamesSoccerScreen.swift" {
                #expect(block.contains(site.call), "\(site.path): 확인 안에서 기권하지 않는다")
                #expect(!block.contains("destructive: false"), "\(site.path): 기권이 위험 단추가 아니다")
            }
        }
        let soccer = try GamesChessSpectateTests.block(of: "struct GamesSoccerResignConfirm: View", in: try Self.code("Games/GamesSoccerScreen.swift"))
        #expect(soccer.contains("AingCenterConfirm(") && soccer.contains("title: GamesSoccerText.resignTitle")
                && soccer.contains("confirmTitle: BumpSoccerDuelText.resign") && soccer.contains("cancelTitle: BumpSoccerDuelText.cancel"))
    }

    @Test("게임 나가기(마작 · 큐브)는 아래 확인 시트 그대로 · 윷 · 줄다리기 새 화면도 아래 확인 시트")
    func otherConfirmsStaySheets() throws {
        #expect(try Self.code("Games/GamesMahjongTable.swift").contains(".sheet(isPresented: $confirmingLeave)"))
        #expect(try Self.code("Games/GamesRummyScreen.swift").contains(".sheet(isPresented: exitPromptBinding)"))
        // 〔12-18〕 윷 · 줄다리기 새 화면(72a047cf5 합침)은 옛 confirmationDialog 대신 아래 확인 시트를 쓴다.
        #expect(try Self.code("Games/GamesTugMatch.swift").contains(".sheet(isPresented: $confirmingResign)"))
        #expect(try Self.code("Games/GamesYutMatch.swift").contains(".sheet(isPresented: $confirmLeave)"))
    }

    @Test("가운데 상자 값 = 안드로이드 옛 상자: 막 32% · 모서리 28 · 최대 폭 420 · 바깥 24 · 안쪽 24 · 사이 12 · 설명 → 단추 28")
    func centerBoxMetrics() throws {
        typealias M = AingCenterConfirmMetrics
        #expect(M.scrimOpacity == 0.32 && M.cornerRadius == 28 && M.maxWidth == 420)
        #expect(M.outerMargin == 24 && M.padding == 24 && M.gap == 12)
        #expect(M.gap + M.buttonsExtraTop == 28, "설명 → 첫 단추가 28 이 아니다")
        let box = try GamesChessSpectateTests.block(of: "package struct AingCenterConfirm: View", in: try Self.code("Components/AingCenterConfirm.swift"))
        let order = ["Text(title)", ".accessibilityAddTraits(.isHeader)", "Text(message)", "AingButton(confirmTitle", "AingButton(cancelTitle, kind: .gray"]
            .map { box.range(of: $0)?.lowerBound }
        #expect(order.allSatisfy { $0 != nil }, "상자 조각이 빠졌다")
        #expect(zip(order, order.dropFirst()).allSatisfy { $0.0! < $0.1! }, "읽는 차례가 제목 → 설명 → 확인 → 취소가 아니다")
        #expect(box.contains("VStack(alignment: .leading, spacing: Metrics.gap)") && box.contains(".font(MobileTheme.type17)")
                && box.contains(".font(MobileTheme.type15)"), "글이 왼쪽 17 / 15 가 아니다")
        #expect(box.contains(".fill(MobileTheme.surface)") && box.contains(".accessibilityAction(.escape, onCancel)"))
        let presenter = try Self.code("Components/AingCenterConfirm.swift")
        #expect(presenter.contains(".fullScreenCover(isPresented: $coverUp)") && presenter.contains(".presentationBackground(.clear)"),
                "막이 내비 머리까지 덮지 않는다(화면 안 덮개)")
        #expect(presenter.contains("still.disablesAnimations = true"), "덮개가 아래에서 미끄러져 올라온다")
        #expect(presenter.contains(".onTapGesture(perform: onScrimTap)") && presenter.contains("onScrimTap: { isPresented = false }"),
                "막을 눌러 닫히지 않는다")
    }

    // MARK: ② 아래 확인 시트 간격

    @Test("아래 확인 시트 간격 = 안드로이드: 손잡이 아래 → 제목 30(위 40) · 제목 → 설명 8 · 설명 → 단추 24 · 단추 사이 10 · 아래 20 · 좌우 20")
    func confirmSheetSpacing() throws {
        typealias M = AingConfirmSheetMetrics
        #expect(M.top == 40 && M.titleToMessage == 8 && M.textToButtons == 24 && M.buttonGap == 10 && M.bottom == 20 && M.side == 20)
        let body = try GamesChessSpectateTests.block(of: "package struct AingConfirmSheet: View", in: try Self.code("Components/SheetChrome.swift"))
        #expect(body.contains(".padding(.top, Metrics.titleToMessage)") && body.contains("VStack(spacing: Metrics.buttonGap)")
                && body.contains(".padding(.top, Metrics.textToButtons)") && body.contains(".padding(.top, Metrics.top)")
                && body.contains(".padding(.bottom, Metrics.bottom)") && body.contains(".padding(.horizontal, Metrics.side)"))
        #expect(!body.contains(".padding(.top, MobileTheme.space3)"), "옛 위 12(손잡이에 붙은 제목)가 남았다")
    }

    // MARK: ③ 대화방 강조색

    @Test("대화창 강조: 어두운 모드 = 1.0.24 파랑(#54ABFF · #2A74DE · 흰 글 · 11% · 38%), 밝은 모드 = 라벤더 그대로")
    func chatAccentValues() {
        let blue = MobileThemePalette.RGB(0.33, 0.67, 1.0)
        #expect(MobileThemePalette.chatAccent.dark == blue)
        #expect(MobileThemePalette.chatAccentFill.dark == MobileThemePalette.RGB(hex: 0x2A74DE))
        #expect(MobileThemePalette.onChatAccentFill.dark == MobileThemePalette.RGB(hex: 0xFFFFFF))
        #expect(MobileThemePalette.chatAccentTint.dark == MobileThemePalette.RGB(0.33, 0.67, 1.0, alpha: 0.11))
        #expect(MobileThemePalette.chatAccentLine.dark == MobileThemePalette.RGB(0.33, 0.67, 1.0, alpha: 0.38))
        #expect(MobileThemePalette.chatAccent.light == MobileThemePalette.accent.light)
        #expect(MobileThemePalette.chatAccentFill.light == MobileThemePalette.accentFill.light)
        #expect(MobileThemePalette.onChatAccentFill.light == MobileThemePalette.onAccentFill.light)
        #expect(MobileThemePalette.chatAccentTint.light == MobileThemePalette.accentTint.light)
        #expect(MobileThemePalette.chatAccentLine.light == MobileThemePalette.accentLine.light)
        // 앱 나머지는 라벤더 그대로(어두운 강조가 파랑으로 새지 않았다).
        #expect(MobileThemePalette.accentFill.dark == MobileThemePalette.RGB(hex: 0xC9B8FF))
        // 보낸 말풍선 글 4.5:1 · 받은 말풍선 링크 4.5:1(두 모드).
        for pair in [MobileThemePalette.onChatAccentFill] {
            #expect(pair.light.contrast(against: MobileThemePalette.chatAccentFill.light) >= 4.5)
            #expect(pair.dark.contrast(against: MobileThemePalette.chatAccentFill.dark) >= 4.5)
        }
        #expect(MobileThemePalette.chatAccent.dark.contrast(against: MobileThemePalette.bubbleIn.dark) >= 4.5)
        #expect(MobileThemePalette.chatAccent.light.contrast(against: MobileThemePalette.bubbleIn.light) >= 4.5)
    }

    @Test("대화방 두 곳(1:1 · 그룹)이 대화창 강조를 쓴다 — 말풍선 · 보내기 · 새 글 · 반응 · 방에서 뜬 시트 단추")
    func chatRoomsUseChatAccent() throws {
        let conversation = try Self.code("Messages/MessagesConversationView.swift")
        #expect(conversation.contains(".fill(isMine ? MobileTheme.chatAccentFill : MobileTheme.bubbleIn)"))
        let composer = try Self.code("Messages/MessagesComposerView.swift")
        #expect(composer.contains(".background(Circle().fill(sendLooksEnabled ? MobileTheme.chatAccentFill : MobileTheme.fill))")
                && composer.contains(".foregroundStyle(sendLooksEnabled ? MobileTheme.onChatAccentFill : MobileTheme.label3)"))
        let group = try Self.code("Groups/GroupChatViews.swift")
        #expect(group.contains(".foregroundStyle(canSend ? MobileTheme.onChatAccentFill : MobileTheme.label3)"))
        #expect(try Self.code("Messages/ChatNewMessagesButton.swift").contains(".foregroundStyle(MobileTheme.chatAccent)"))
        // 방 뿌리에 건 환경 — 방 안과 방에서 뜬 시트의 공용 단추가 대화창 강조를 따른다.
        #expect(group.contains("GroupChatRoomView(groups: groups, router: router, groupID: groupID, now: now, messageStore: messages)\n                .hidesTabBar(for: .conversation)\n                .aingChatAccent()"))
        #expect(try Self.code("Messages/MessagesTab.swift").contains(".pushedBarFollowsAppScheme()\n                        .aingChatAccent()"))
        let buttons = try Self.code("Components/AingButtons.swift")
        #expect(buttons.contains("case .filled: return chatAccent ? MobileTheme.onChatAccentFill : MobileTheme.onAccentFill"))
        #expect(buttons.contains("@Entry package var aingChatAccent: Bool = false"), "기본은 라벤더여야 한다(대화방 밖은 그대로)")
        // 대화 목록은 라벤더 그대로(대표 #d_tepjUMjI01IF — 대화 목록 · 확성기 · 알림 배너는 라벤더로 둔다).
        #expect(!(try Self.code("Messages/MessagesTab.swift")).contains("MobileTheme.chatAccent"))
    }

    @Test("게임 안 대화 서랍도 대화창 강조 — 내 말풍선 · 그 위 글 · 보내기 · 서랍 강조(대표 #d_tepjUMjI01IF), 옛 강조 토큰이 남지 않는다")
    func gameChatDrawerUsesChatAccent() throws {
        let drawer = try Self.code("Games/GamesGomokuChat.swift")
        #expect(drawer.contains(".fill(message.isMine ? MobileTheme.chatAccentFill : MobileTheme.fill)"))
        #expect(drawer.contains(".foregroundStyle(message.isMine ? MobileTheme.onChatAccentFill : MobileTheme.label)"))
        #expect(drawer.contains(".background(Circle().fill(MobileTheme.chatAccentFill))") && drawer.contains(".foregroundStyle(MobileTheme.onChatAccentFill)"))
        #expect(drawer.contains(".foregroundStyle(MobileTheme.chatAccent)"))
        for old in ["MobileTheme.accent)", "MobileTheme.accentFill", "MobileTheme.onAccentFill", "MobileTheme.accent "] {
            #expect(!drawer.contains(old), "서랍에 옛 강조(\(old))가 남았다")
        }
        // 확성기 · 위 알림 배너는 라벤더 그대로.
        #expect(!(try Self.code("Messages/MessagesMegaphoneFeedView.swift")).contains("chatAccent"))
        #expect(!(try Self.code("Messages/MessageBannerOverlay.swift")).contains("chatAccent"))
    }
}
