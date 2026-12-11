import CoreGraphics
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔새 디자인 2단계 · 지금 탭(아이폰)〕 SCREENS §2 · COMPONENTS C18 · 안드로이드 stage2a-now.md '아이폰이 같이 맞출 값'.
/// 자리 값(무대 · 머리 칸)은 안드로이드 `StagePlacement` · `StageSlotGeometry` · `NowHeaderLayout` 과 같은 수여야 한다.
@MainActor
@Suite("새 디자인 2단계 — 지금 탭: 무대 자리 · 머리 칸 · 카드 구성")
struct V1025DesignNowTests {
    @Test("무대 자리 — 보이는 머리 카드 위 88.4 · 몸 아래 끝 카드 위 끝 +48 · 몸 왼쪽 끝 카드 오른쪽에서 162.6(안드로이드와 같은 값)")
    func stageGeometry() {
        let now = StagePlacement.now
        #expect(now.artSize == 170 && now.centerFromEnd == 90 && now.top == 30)
        #expect(StagePlacement.me.centerFromEnd == 136 && StagePlacement.me.top == 32)
        #expect(abs(StageSlotGeometry.artTopInCard(now) - (48 - 170 * 173 / 192)) < 0.001)
        #expect(abs(StageSlotGeometry.artTopInCard(now) - -105.18) < 0.01)
        #expect(abs(StageSlotGeometry.headAboveCard(now) - 88.36) < 0.01, "머리가 시안 88 자리가 아니다")
        #expect(abs(StageSlotGeometry.bodyLeftFromEnd(now) - 162.6) < 0.01)
        // 머리 칸 62 + 카드 위 여백 30 = 92 ≥ 88.4 — 머리가 화면 위 끝(목록 첫 자리)에 잘리지 않는다.
        #expect(NowHeaderLayout.height + now.top >= StageSlotGeometry.headAboveCard(now))
        // 날짜 글 오른쪽 끝 = 옆 16 + 몸 162.6 + 8.
        #expect(abs(NowHeaderLayout.textTrailing - 186.6) < 0.01)
        #expect(NowHeaderLayout.top == 12)
    }

    @Test("배선(소스) — 큰 제목 없음 · 머리 칸 + 무대 한 행 · [집중] 카드 첫 줄 · 그림은 1초 시계 밖 · 근무 시작/종료 주 단추 lg")
    func wiring() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift")
        #expect(tab.contains(".tabRootHeaderChrome()"), "시스템 큰 제목 막대가 남았다(C11 길 (가))")
        #expect(tab.contains(".navigationTitle(NowText.title)"), "하위 화면 뒤로 단추 글자가 사라졌다")
        #expect(!tab.contains("navigationSubtitle") && !tab.contains("onScrollGeometryChange"), "접히는 부제가 남았다")
        #expect(!tab.contains("ToolbarItem("))
        // 맨 위 안내 → 머리 칸 → 무대(안내가 머리 칸 아래로 끼면 캐릭터가 가린다).
        let update = try #require(tab.range(of: "if store.showsUpdateNotice {"))
        let status = try #require(tab.range(of: "NowStatusSection(store: store, header: NowTab.expandedSubtitle(store: store)"))
        #expect(update.lowerBound < status.lowerBound)
        let section = try #require(tab.range(of: "struct NowStatusSection: View {"))
        let sectionEnd = try #require(tab.range(of: "private var firstLine: some View {", range: section.upperBound..<tab.endIndex))
        let body = String(tab[section.upperBound..<sectionEnd.lowerBound])
        let header = try #require(body.range(of: "NowDateHeader(text: header)", options: .backwards))
        let stage = try #require(body.range(of: "CharacterStageCard(.now) {"))
        let timeline = try #require(body.range(of: "TimelineView(.periodic(from: .now, by: 1))"))
        let portrait = try #require(body.range(of: "CharacterPortrait(id: characterID, mood: mood, size: StagePlacement.now.artSize, framed: false)"))
        #expect(header.lowerBound < stage.lowerBound && stage.lowerBound < portrait.lowerBound && portrait.lowerBound < timeline.lowerBound,
                "캐릭터가 1초 시계 안으로 들어갔거나 머리 칸이 무대 뒤에 있다")
        #expect(body.contains("let mood = store.displayedMood"), "무대 표정이 탭 막대 '나' 와 다른 출처다")
        #expect(body.contains("NowWorkControlRow(store: store, onStop: { isConfirmingStop = true })\n                                .padding(.top, 18)"))
        #expect(tab.contains("NowText.workStop, systemImage: \"stop.fill\", kind: .filled, size: .lg, fillsWidth: true,"), "근무 종료가 주 단추 lg 가 아니다")
        #expect(tab.contains("NowText.workStart, systemImage: \"play.fill\", kind: .filled, size: .lg, fillsWidth: true,"))
        #expect(!tab.contains("CharacterPortrait(id: characterID, mood: mood, size: 54)"), "옛 초상 54 가 남았다")
        // 카드 몸: 타이머 54 · 막대는 라벤더 하나(달성도 민트 금지) · % accent.
        #expect(tab.contains(".aingTimer54()") && !tab.contains(".scaledFont(size: 48"))
        #expect(tab.contains("ProgressBar(card.progress, style: .accent)") && !tab.contains("style: card.isGoalComplete ? .done : .accent"))
        #expect(tab.contains(".foregroundStyle(MobileTheme.accent)\n            .fixedSize()"), "% 가 라벤더가 아니다")
        // 근무 글(C17): 쉼은 점 없이 label2.
        #expect(tab.contains("WorkingLabel(card.stateText, color: NowStatusCard.stateColor(card), dot: card.isWorking)"))
        #expect(tab.contains("guard card.isWorking else { return MobileTheme.label2 }"))
        // 무대 판: 불투명 surface + 결 테 · 캐릭터 뒤 · 손 안 받음 · 말 숨김.
        let kit = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/CharacterStage.swift")
        #expect(kit.contains(".background { shape.fill(MobileTheme.surface).aingEdge(shape) }"))
        #expect(kit.contains(".accessibilityHidden(true)") && kit.contains(".allowsHitTesting(false)"))
        let fill = try #require(kit.range(of: ".background { shape.fill(MobileTheme.surface)"))
        let character = try #require(kit.range(of: ".background(alignment: .topTrailing) {"))
        #expect(fill.lowerBound < character.lowerBound, "캐릭터가 카드 위에 그려진다(카드가 몸을 가려야 한다)")
        #expect(!kit.contains("colorScheme"), "두 모드가 다른 구성이 됐다(#r_HxsSbcUerv2o)")
    }

    @Test("그룹 카드 · 할 일 — 표지 라벤더 틴트 · 보조 단추 44 · 줄 50 · 글 16")
    func groupAndTodo() throws {
        let card = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupNowViews.swift")
        #expect(card.contains(".fill(MobileTheme.accentTint)") && card.contains(".foregroundStyle(MobileTheme.accent))"), "표지가 채운 파랑 + 흰 글이다")
        #expect(card.contains("let radius = size >= 44 ? MobileTheme.radiusSmall : size * 0.28"))
        #expect(card.contains(".frame(maxWidth: .infinity, minHeight: 44)") && card.contains("Capsule().fill(MobileTheme.surface).aingEdge(Capsule())"))
        #expect(card.contains("buttons(showsIcons: true)") && card.contains("buttons(showsIcons: false)"), "좁은 칸에서 기호를 빼는 갈래가 없다")
        #expect(card.contains(".cardSegmentRow(.single, padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))"))
        let todo = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTodoSection.swift")
        #expect(todo.contains("EdgeInsets(top: 12, leading: MobileTheme.cardPadding, bottom: 12, trailing: MobileTheme.cardPadding)"))
        #expect(todo.components(separatedBy: ".font(MobileTheme.type16)").count - 1 == 4 && !todo.contains(".font(.callout)"))
    }
}
