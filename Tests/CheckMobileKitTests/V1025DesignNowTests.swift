import CoreGraphics
import CheckCore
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
        // 〔1.0.25 · §7〕 사진 없는 표지 = 라벤더 틴트 + 기본 아잉이(첫 글자 갈래 없음).
        #expect(card.contains(".fill(MobileTheme.accentTint)") && card.contains("AingCharacterArt.portraitImage(id: AingCharacterArt.defaultID, expression: .neutral)"),
                "표지가 라벤더 틴트 + 아잉이가 아니다")
        #expect(card.contains("let radius = size >= 44 ? MobileTheme.radiusSmall : size * 0.28"))
        #expect(card.contains(".frame(maxWidth: .infinity, minHeight: 44)") && card.contains("Capsule().fill(MobileTheme.surface).aingEdge(Capsule())"))
        #expect(card.contains("buttons(showsIcons: true)") && card.contains("buttons(showsIcons: false)"), "좁은 칸에서 기호를 빼는 갈래가 없다")
        #expect(card.contains(".cardSegmentRow(.single, padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))"))
        let todo = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTodoSection.swift")
        #expect(todo.contains("EdgeInsets(top: 12, leading: MobileTheme.cardPadding, bottom: 12, trailing: MobileTheme.cardPadding)"))
        #expect(todo.components(separatedBy: ".font(MobileTheme.type16)").count - 1 == 4 && !todo.contains(".font(.callout)"))
    }

    @Test("B3 · 동작 바뀜: 그룹 카드 머리 — 역할 칩 없음 · 오른쪽 = 근무 중 얼굴(다른 사람 먼저 · 나는 끝 · 최대 3) + › · 이름(▾)만 팝업, 나머지 머리 = 그룹 화면")
    func groupCardHead() throws {
        // 얼굴 차례 · 셋.
        #expect(GroupsRules.headFaces(["나", "다나", "민준", "하린"], isMe: { $0 == "나" }) == ["다나", "민준", "하린"])
        #expect(GroupsRules.headFaces(["나", "다나"], isMe: { $0 == "나" }) == ["다나", "나"])
        #expect(GroupsRules.headFaces([String](), isMe: { _ in false }).isEmpty)
        // 서버 지도: 근무를 보인 근무 중(끊김 아님)만 · 이름 줄과 같은 사람 · 나는 '나'로 끝.
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let board = try decoder.decode(GroupBoard.self, from: Data("""
        {"status":"ok","team":{"team_id":"g","week_seconds_total":0},"members":[
          {"user_id":"me","display_name":"지우","work":{"visible":true,"is_working":true}},
          {"user_id":"a","display_name":"다나","avatar_url":"https://example.com/a.png","character":"squirrel","work":{"visible":true,"is_working":true}},
          {"user_id":"b","display_name":"민준","work":{"visible":true,"is_working":true,"stale":true}},
          {"user_id":"c","display_name":"하린","work":{"visible":true,"is_working":false}}
        ]}
        """.utf8))
        let summary = try decoder.decode(GroupSummary.self, from: Data(#"{"team_id":"g","name":"주말 스터디","member_count":4}"#.utf8))
        let card = GroupsServerMapping.card(summary, board: board, myUserID: "me")
        #expect(card.workingFaces.map(\.id) == ["a", "me"], "\(card.workingFaces)")
        #expect(card.workingFaces.first?.character == "squirrel" && card.workingFaces.first?.avatarURL != nil)
        #expect(card.workingFaces.last?.name == GroupsText.meChip)
        #expect(card.workingNames == ["다나", GroupsText.meChip], "얼굴과 이름 줄이 다른 사람을 말한다")
        // 화면: 역할 칩 없음 · 얼굴 + › 가 남은 머리 폭 전부를 덮는 그룹 화면 단추 · 이름은 팝업 그대로.
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupNowViews.swift")
        let nowCard = try GamesChessSpectateTests.block(of: "struct GroupNowCard: View", in: views)
        #expect(!nowCard.contains("roleBadge"), "카드에 역할 칩이 남았다")
        #expect(nowCard.contains("GroupHeadFaces(faces: card.workingFaces)"))
        #expect(nowCard.contains(".frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)"), "머리 남은 폭이 그룹 화면 입구가 아니다")
        #expect(nowCard.components(separatedBy: "Button(action: onOpen)").count - 1 == 3, "표지 · 요약 · 얼굴+› 셋이 그룹 화면이 아니다")
        #expect(nowCard.contains("Menu {") && nowCard.contains("Button { onSelect(id) }"), "이름(▾) 팝업이 사라졌다")
        let faces = try GamesChessSpectateTests.block(of: "struct GroupHeadFaces: View", in: views)
        #expect(faces.contains("static let face: CGFloat = 32") && faces.contains("static let step: CGFloat = 22") && faces.contains(".accessibilityHidden(true)"))
    }

    @Test("B4 · 동작 바뀜: 근무 단추 아래 안내 최대 한 줄 — 알림 꺼짐 경고 → 방금 결과 → 무소속 · 근무 설명은 설정 '근무' 묶음으로")
    func workNoticeOneLine() throws {
        // 어디서 연 근무든 설명 줄 없음.
        for origin in [NowWorkOrigin.phone, .mac, .windows, .unknown] {
            #expect(NowWorkLines.notice(hasNoTeam: false, working: true, origin: origin, pushDenied: false, result: nil) == nil, "\(origin) 설명 줄이 남았다")
        }
        // ① 폰 근무 중 · 알림 꺼짐 = 경고(결과가 있어도 경고가 앞선다).
        let warn = NowWorkLines.notice(hasNoTeam: false, working: true, origin: .phone, pushDenied: true, result: NowText.workStarted)
        #expect(warn?.text == NowText.pushOffWarning && warn?.warning == true)
        // 맥 근무에는 알림 경고가 없다(확인 알림은 폰 근무만).
        #expect(NowWorkLines.notice(hasNoTeam: false, working: true, origin: .mac, pushDenied: true, result: nil) == nil)
        // ② 방금 누른 결과 ③ 무소속.
        let result = NowWorkLines.notice(hasNoTeam: true, working: false, origin: .unknown, pushDenied: false, result: NowText.startFailed)
        #expect(result?.text == NowText.startFailed && result?.warning == false)
        let lone = NowWorkLines.notice(hasNoTeam: true, working: false, origin: .unknown, pushDenied: false, result: nil)
        #expect(lone?.text == NowText.workNeedsTeam && lone?.warning == false)
        // 화면: 한 자리 · 옛 줄 함수 없음.
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift")
        let row = try GamesChessSpectateTests.block(of: "struct NowWorkControlRow: View", in: tab)
        #expect(row.components(separatedBy: "InlineNotice(").count - 1 == 1 && row.contains("NowWorkLines.notice("), "안내 자리가 하나가 아니다")
        #expect(!row.contains("phoneWorkCaption") && !row.contains("macWorkCaption") && !row.contains("pcWorkCaption") && !row.contains("ForEach("))
        // 설정 '근무' 묶음: 화면 모드 뒤 · 팀 앞 · 설명 둘(안드로이드와 같은 글).
        #expect(NowText.settingsWorkSection == "근무")
        #expect(NowText.settingsWorkFooter == ["폰에서 연 근무는 폰을 잠가도 이어지고, 앱을 오래 열지 않으면 확인 알림을 보내요",
                                               "맥 · PC에서 연 근무도 지금 탭에서 끝낼 수 있어요"])
        let settings = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeSettingsView.swift")
        let order = ["appearanceSection\n", "workSection\n", "teamSection\n"].map { settings.range(of: $0)?.lowerBound }
        #expect(order.allSatisfy { $0 != nil } && order[0]! < order[1]! && order[1]! < order[2]!, "'근무' 묶음 자리가 안드로이드와 다르다")
        let work = try GamesChessSpectateTests.block(of: "private var workSection: some View", in: settings)
        #expect(work.contains("section(NowText.settingsWorkSection)") && work.contains("ForEach(NowText.settingsWorkFooter"))
    }

    @Test("B1 · 동작 바뀜: '지금 근무 중'은 얼굴 줄 — 같은 팀 먼저 · 0명이면 절 없음 · 얼굴 누름 갈래 · 칸 사이 · 'n명 ›' 입구")
    func workingFaceRow() throws {
        func person(_ id: String, teammate: Bool) -> NowWorkingPerson {
            NowWorkingPerson(id: id, name: id, avatarURL: nil, center: nil, isTeammate: teammate, startedAt: nil, elapsedSeconds: nil, isStale: false)
        }
        let mixed = [person("o1", teammate: false), person("t1", teammate: true), person("o2", teammate: false), person("t2", teammate: true)]
        #expect(NowWorkingFaces.ordered(mixed).map(\.id) == ["t1", "t2", "o1", "o2"], "같은 팀 먼저 · 무더기 안은 스토어 차례")
        // 받았고 0명이면 절(머리까지) 없음 · 받는 중 · 못 받음은 카드 한 줄.
        #expect(!NowWorkingFaces.showsSection(state: .loaded, count: 0))
        #expect(NowWorkingFaces.showsSection(state: .loading, count: 0) && NowWorkingFaces.showsSection(state: .failed, count: 0))
        #expect(NowWorkingFaces.showsSection(state: .loaded, count: 2))
        // 얼굴 누름: 같은 팀 = 프로필(문이 열렸을 때) · 아니면 누름 없음 · 다른 팀 = 대화.
        #expect(NowWorkingFaces.tap(isTeammate: true, canOpenProfile: true) == .profile)
        #expect(NowWorkingFaces.tap(isTeammate: true, canOpenProfile: false) == .none)
        #expect(NowWorkingFaces.tap(isTeammate: false, canOpenProfile: true) == .talk && NowWorkingFaces.tap(isTeammate: false, canOpenProfile: false) == .talk)
        // 칸 사이: 다 들어가면 고르게(12 … 24) · 넘치면 12 · 한 명이면 0.
        #expect(NowWorkingFaces.gap(available: 311, count: 3) == 24)
        #expect(abs(NowWorkingFaces.gap(available: 311, count: 4) - CGFloat(71) / 3) < 0.001)
        #expect(NowWorkingFaces.gap(available: 311, count: 8) == 12)
        #expect(NowWorkingFaces.gap(available: 311, count: 1) == 0)
        #expect(NowWorkingFaces.face == 52 && NowWorkingFaces.cell == 60)
        #expect(NowWorkingFaces.countSpoken(count: 3, rosterTitle: NowText.teamRosterSeeAllInHeader) == "3명, 우리 팀 전체 보기")
        // 화면: 옛 줄(상태 · 집중 칩 · 경과 · 따로 선 [말 걸기] · 아래 설명 줄)이 첫 화면에 없다.
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift")
        for gone in ["struct NowWorkingRow", "struct NowWorkingGroup", "NowWorkingFooter", "NowText.workingEmpty", "NowText.workingFooter"] {
            #expect(!tab.contains(gone), "옛 근무 중 줄 조각이 남았다: \(gone)")
        }
        let section = try GamesChessSpectateTests.block(of: "struct NowWorkingSection: View", in: tab)
        #expect(section.contains("NowWorkingFaces.showsSection(state: state, count: people.count)"))
        #expect(section.contains("NowWorkingFacesRow(people: people, focused: focused)"))
        #expect(section.contains("store.context.router.open(.message(peerID: person.id))"), "다른 팀 얼굴이 대화를 안 연다")
        #expect(section.contains("openProfile?(PersonProfileKey(userID: person.id"), "같은 팀 얼굴이 프로필을 안 연다")
        let row = try GamesChessSpectateTests.block(of: "struct NowWorkingFacesRow: View", in: tab)
        #expect(row.contains("ScrollView(.horizontal") && row.contains("size: NowWorkingFaces.face") && row.contains(".lineLimit(1)"))
    }
}
