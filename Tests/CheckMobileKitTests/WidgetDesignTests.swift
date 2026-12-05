import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit
@testable import CheckWidgetsKit

/// w15 위젯 재디자인(시안 B 위젯 보드): 위젯 색 표 추가분 · 앱 부품과 같은 규칙(기분 · 이니셜) · 칸 배치 수 · 문구 조립 · 갤러리 예시 ·
/// 렌더링 모드 소스 계약(주석을 걷어내고 본다).
@MainActor
@Suite struct WidgetDesignTests {
    nonisolated static let now = MobileClock.demoInstant // 2026-09-17 14:05 KST(목)

    // MARK: - 색 · 규칙이 앱과 같다

    @Test("위젯 색 표 추가분(3단 글자·기호 · 구분선 · 받침 · 점 · 채움 · 이니셜 6색)은 앱 토큰을 위젯 바탕에 겹친 값과 같다")
    func paletteAdditionsMatchApp() {
        func same(_ widget: AingWidgetPalette.Pair, _ app: MobileThemePalette.Pair, _ name: String) {
            let backdrop = MobileThemePalette.widgetBackground
            for (hex, rgb, base) in [(widget.light, app.light, backdrop.light), (widget.dark, app.dark, backdrop.dark)] {
                let expected = rgb.alpha < 1 ? rgb.composited(over: base) : rgb
                let c = AingWidgetPalette.components(hex)
                let delta = max(abs(c.r - expected.r), abs(c.g - expected.g), abs(c.b - expected.b))
                #expect(delta <= 0.5 / 255 + 1e-9, "\(name) 이 앱 토큰과 다르다(\(String(hex, radix: 16)))")
            }
        }
        same(AingWidgetPalette.tertiaryText, MobileThemePalette.label3Text, "tertiaryText")
        same(AingWidgetPalette.tertiarySymbol, MobileThemePalette.label3, "tertiarySymbol")
        same(AingWidgetPalette.separator, MobileThemePalette.separator, "separator")
        same(AingWidgetPalette.surface2, MobileThemePalette.surface2, "surface2")
        same(AingWidgetPalette.workingDot, MobileThemePalette.workingDot, "workingDot")
        same(AingWidgetPalette.offWorkDot, MobileThemePalette.offWorkDot, "offWorkDot")
        same(AingWidgetPalette.pendingDot, MobileThemePalette.pendingDot, "pendingDot")
        same(AingWidgetPalette.accentFill, MobileThemePalette.accentFill, "accentFill")
        // v0.3.46 — AI 리밋 숫자가 90% 를 넘었을 때의 글자색(바는 열 색을 쥐므로 단계는 글자가 말한다).
        same(AingWidgetPalette.danger, MobileThemePalette.danger, "danger")
        #expect(AingWidgetPalette.avatarInks.count == MobileThemePalette.avatarInks.count)
        for (index, pair) in zip(AingWidgetPalette.avatarInks, MobileThemePalette.avatarInks).enumerated() {
            same(pair.0, pair.1, "avatarInks[\(index)]")
        }
        #expect(AingWidgetPalette.avatarTintOpacity == MobileThemePalette.avatarTintOpacity)
        #expect(AingWidgetPalette.workingTintOpacity == MobileThemePalette.workingTint.light.alpha)
        #expect(AingWidgetPalette.pendingTintOpacity == MobileThemePalette.pendingTint.light.alpha)
    }

    @Test("원색 위젯 글자 대비: 1·2·3단 글자와 뜻 글자(근무 · 끊김 · 안 함 · 파랑)는 위젯 바탕에서 4.5:1 이상")
    func widgetTextContrast() {
        let texts: [(String, AingWidgetPalette.Pair)] = [
            ("primary", AingWidgetPalette.primaryText), ("secondary", AingWidgetPalette.secondaryText),
            ("tertiaryText", AingWidgetPalette.tertiaryText), ("working", AingWidgetPalette.working),
            ("pending", AingWidgetPalette.pending), ("offWork", AingWidgetPalette.offWork), ("accent", AingWidgetPalette.accent),
            ("danger", AingWidgetPalette.danger),
        ]
        for (name, pair) in texts {
            for (fg, bg) in [(pair.light, AingWidgetPalette.background.light), (pair.dark, AingWidgetPalette.background.dark)] {
                let ratio = MobileThemePalette.RGB(hex: fg).contrast(against: MobileThemePalette.RGB(hex: bg))
                #expect(ratio >= 4.5, "\(name) \(String(fg, radix: 16)) 대비 \(ratio)")
            }
        }
        // 틴트·투명 위계: 보조 글자는 시안 62%보다 올렸다(투명 라이트 유리 위에서 읽히지 않았다) · 트랙은 채움보다 옅다.
        #expect(AingWidgetPalette.Accented.secondaryText >= 0.78)
        #expect(AingWidgetPalette.Accented.track < 1 && AingWidgetPalette.Accented.symbol < AingWidgetPalette.Accented.secondaryText)
    }

    @Test("초상 기분 · 링 두께 · 이니셜 글자 · 색 칸은 앱 부품(CharacterMood · InitialAvatar)과 같은 규칙")
    func rulesMirrorAppComponents() {
        for state in WidgetSnapshot.WorkState.allCases {
            #expect(AingWidgetMood(state).rawValue == CharacterMood(state).rawValue)
        }
        for mood in AingWidgetMood.allCases {
            #expect(CharacterMood(rawValue: mood.rawValue)?.expression == mood.expression)
        }
        for diameter in [20.0, 30, 40, 52, 58, 72, 96, 140] {
            #expect(AingWidgetMood.ringWidth(diameter: diameter) == Double(CharacterMood.ringWidth(diameter: CGFloat(diameter))))
        }
        #expect(AingWidgetMood.ringGap == Double(CharacterMood.ringGap))
        // 이니셜 글자: 앞뒤 공백을 걷은 첫 글자 · 비면 "?"(앱 `InitialAvatar.initial(of:)` — iOS 층이라 규칙 값으로 잰다).
        let letters = ["민트": "민", "  보리": "보", "": "?", "   ": "?", "Lime": "L", "😀웃음": "😀"]
        for (name, letter) in letters {
            #expect(AingWidgetInitial.letter(of: name) == letter)
        }
        for name in ["민트", "보리", "라임", "모래", "코랄", "하늘", "가나다라마바사아자차카타", "Lime"] {
            #expect(AingWidgetInitial.paletteIndex(for: name) == MobileThemePalette.avatarIndex(for: name))
        }
    }

    // MARK: - 칸 배치 · 문구

    @Test("칸 배치: 근무 S 얼굴 3 · M 2열×3행 · 할 일 M 3줄(34pt) · L 5줄(46pt ≥ 44)")
    func layoutNumbers() {
        #expect(AingWidgetLayout.workingSmallFaces == 3)
        #expect(AingWidgetLayout.workingMediumCells == 6 && AingWidgetLayout.workingMediumColumns == 2)
        #expect(AingWidgetLayout.todoRowsMedium == 3 && AingWidgetLayout.todoRowsLarge == 5)
        #expect(AingWidgetLayout.todoRowHeightMedium == 34)
        #expect(AingWidgetLayout.todoRowHeightLarge >= 44)
        #expect(AingWidgetLayout.todoSeparatorInset == 32)
        #expect(AingWidgetLayout.workingMediumColumnWidth == 84)
        // 402pt 기기 중형(349.7pt) 사람 칸: 두 글자 이름 + 경과 시간(24 + 7 + 28 + 7 + 26)이 들어간다.
        let cell = (349.7 - 32 - AingWidgetLayout.workingMediumColumnWidth - 14 - 14 - 12) / 2
        #expect(cell >= 24 + 7 + 28 + 7 + 26, "사람 칸이 \(cell)pt 로 좁아 이름이 접힌다")
        // L 5줄이 393pt 기기 칸(354 − 여백 32)에 머리(≈44) · 아래 줄(≈16)과 함께 들어간다.
        #expect(44 + Double(AingWidgetLayout.todoRowsLarge) * AingWidgetLayout.todoRowHeightLarge + 16 <= 354 - 32)
    }

    @Test("내 오늘 문구: 상태 줄 3갈래 · 세는 값·신선한 값은 '오늘 누적' · 한 시간 넘게 낡은 멈춘 값만 'N시간 전 기준' · 이번 주 한 줄")
    func myTodayTexts() {
        let working = AingWidgetMe(me: .init(working: true, sessionStartedAt: Self.now.addingTimeInterval(-600), todaySeconds: 18_600, weekSeconds: 89_280, goalHours: 40, status: .working), generatedAt: Self.now, at: Self.now.addingTimeInterval(7_300))
        #expect(working.stateTitle == "근무 중" && working.mood == .working)
        #expect(working.stateSubtitle(generatedAt: Self.now, now: Self.now.addingTimeInterval(7_300)) == "오늘 누적", "세는 값은 늘 지금 값이다")

        let lost = AingWidgetMe(me: .init(working: true, sessionStartedAt: nil, todaySeconds: 18_600, weekSeconds: 89_280, goalHours: 40, status: .disconnected), generatedAt: Self.now, at: Self.now.addingTimeInterval(120))
        #expect(lost.stateTitle == "연결 끊김" && lost.mood == .lost && lost.mood.expression == .neutral)
        #expect(lost.stateSubtitle(generatedAt: Self.now, now: Self.now.addingTimeInterval(120)) == "오늘 누적")

        let idleMe = WidgetSnapshot.Me(working: false, sessionStartedAt: nil, todaySeconds: 18_600, weekSeconds: 89_280, goalHours: 40, status: .off)
        let stale = AingWidgetMe(me: idleMe, generatedAt: Self.now, at: Self.now.addingTimeInterval(7_300))
        #expect(stale.stateTitle == "근무 안 함" && stale.mood == .off && stale.mood.expression == .negative)
        #expect(stale.stateSubtitle(generatedAt: Self.now, now: Self.now.addingTimeInterval(7_300)) == "2시간 전 기준")
        #expect(AingWidgetMe(me: idleMe, generatedAt: Self.now, at: Self.now.addingTimeInterval(3_599)).stateSubtitle(generatedAt: Self.now, now: Self.now.addingTimeInterval(3_599)) == "오늘 누적")
        #expect(AingWidgetText.weekLine(stale.weekCaption) == "이번 주 24.8/40시간" && stale.percent == 62)

        // 옛 스냅샷(상태 칸 없음)은 working 깃발로.
        let legacy = AingWidgetMe(me: .init(working: true, sessionStartedAt: nil, todaySeconds: 1, weekSeconds: 1, goalHours: 40), generatedAt: Self.now, at: Self.now)
        #expect(legacy.status == .working && legacy.stateTitle == "근무 중")
    }

    @Test("지금 근무 중 문구: 이름 줄 · '우리 팀 3 · 외 3명' · 우리 팀은 경과 시간 · 다른 팀은 센터 · M 은 열 먼저(왼쪽 열 우리 팀)")
    func workingTexts() {
        let people = AingWidgetSamples.snapshot(now: Self.now).working
        let small = AingWidgetWorking(people, limit: AingWidgetLayout.workingSmallFaces)
        #expect(small.namesLine == "민트 · 보리 · 라임")
        #expect(small.smallFooter == "우리 팀 3 · 외 3명")
        #expect(small.teammateCount == 3 && small.otherCount == 3)

        let medium = AingWidgetWorking(people, limit: AingWidgetLayout.workingMediumCells)
        let columns = medium.columns(rows: AingWidgetLayout.workingMediumRows)
        #expect(columns.map { $0.map { $0.name } } == [["민트", "보리", "라임"], ["모래", "코랄", "하늘"]])
        #expect(AingWidgetWorking.detail(people[0], now: Self.now) == "4:10")
        #expect(AingWidgetWorking.detail(people[3], now: Self.now) == "서울")
        #expect(AingWidgetWorking.detail(people[5], now: Self.now) == nil, "센터 모르는 다른 팀은 빈칸")
        #expect(AingWidgetFormat.elapsedClock(from: Self.now.addingTimeInterval(60), to: Self.now) == "0:00", "시계 차 미래 시작")

        #expect(AingWidgetWorking([], limit: 3).smallFooter == nil)
        let othersOnly = AingWidgetWorking([.init(name: "코랄", center: nil, teammate: false, startedAt: nil)], limit: 3)
        #expect(othersOnly.smallFooter == nil && othersOnly.otherCount == 1)
        let crowd = AingWidgetWorking((0..<5).map { .init(name: "o\($0)", center: nil, teammate: false, startedAt: nil) }, limit: 3)
        #expect(crowd.smallFooter == "외 2명")
        #expect(AingWidgetWorking(people, limit: 4).columns(rows: 3).map(\.count) == [3, 1])
    }

    @Test("할 일 문구: M 머리 '남은 4개 · 외 2개' · L '9월 17일 목 · 5개 중 1개 완료' · L 아래 줄 · 이월 배지 회색 문구")
    func todoTexts() {
        let previews = AingWidgetSamples.snapshot(now: Self.now).todosPreview
        let medium = AingWidgetTodos(previews, limit: AingWidgetLayout.todoRowsMedium)
        #expect(medium.mediumTrailing == "남은 4개 · 외 2개")
        let large = AingWidgetTodos(previews, limit: AingWidgetLayout.todoRowsLarge)
        #expect(large.largeSubtitle(at: Self.now) == "9월 17일 목 · 5개 중 1개 완료")
        #expect(large.largeFooter(ago: "2분 전") == "2분 전" && large.hiddenCount == 0)
        let overflow = AingWidgetTodos(previews + [.init(id: "x", title: "여섯째", isCompleted: false)], limit: AingWidgetLayout.todoRowsLarge)
        #expect(overflow.largeFooter(ago: "방금") == "외 1개 · 방금")
        #expect(AingWidgetTodos([], limit: 3).mediumTrailing == "남은 0개")
        #expect(large.rows.compactMap(AingWidgetTodos.carryBadge) == ["어제", "3일 전", "9일 전"])
        // KST 날짜 경계: 목요일 23:59 KST 와 금요일 00:00 KST.
        let midnight = TeamWeeklyGoal.koreanDayStart(for: Self.now).addingTimeInterval(86_400)
        #expect(AingWidgetFormat.dayLabel(midnight.addingTimeInterval(-60)) == "9월 17일 목")
        #expect(AingWidgetFormat.dayLabel(midnight) == "9월 18일 금")
    }

    @Test("갤러리 예시 = 시안 장면: 착용 여우 · 근무 중 · 6명(우리 팀 3) · 할 일 5개 중 1개 완료 · 루비 없음")
    func gallerySampleMatchesDesign() throws {
        let sample = AingWidgetSamples.snapshot(now: Self.now)
        #expect(sample.resolvedCharacterID == "fox")
        let me = try #require(sample.me as WidgetSnapshot.Me?)
        #expect(me.resolvedStatus == .working && me.goalHours == 40)
        #expect(sample.working.count == 6 && sample.working.filter { $0.teammate }.count == 3)
        #expect(sample.todosPreview.count == 5 && sample.todosPreview.filter { $0.isCompleted }.count == 1)
        // 스냅샷 코덱 왕복(갤러리 예시도 실제 파일 모양으로 읽힌다).
        let data = try WidgetSnapshotCodec.encode(sample)
        let decoded = try #require(WidgetSnapshotCodec.decode(data))
        #expect(decoded.resolvedCharacterID == "fox" && decoded.me?.status == WidgetSnapshot.WorkState.working)
    }

    // MARK: - 소스 계약(주석을 걷어내고 본다)

    @Test("렌더링 모드: 모드 분기 · 채움만 widgetAccentable · 초상 widgetAccentedRenderingMode · 목표 링(trim) 없음 · 경고 기호 없음 · 루비 없음")
    func renderingModeContract() throws {
        let views = try IntegrationContractTests.code("Sources/CheckWidgetsKit/Widgets/AingWidgets.swift")
        let parts = try IntegrationContractTests.code("Sources/CheckWidgetsKit/Widgets/AingWidgetParts.swift")
        // v0.3.45 「AI 리밋」 위젯은 별 파일이다 — **금지 목록(링 게이지 · 경고 기호)은 이 파일에도 걸어야** 한다.
        // 안 걸면 새 위젯이 계약 밖에서 자란다(같은 모드 함정을 다시 만든다).
        let limits = try IntegrationContractTests.code("Sources/CheckWidgetsKit/Widgets/AingLimitsWidget.swift")
        // v0.3.47 P2 부터 리밋 위젯의 **머리 줄**은 플랫폼 무관 파일이다(맥 스위트가 그림으로 굽는다) — 금지 목록은 거기에도 건다.
        let headerLine = try IntegrationContractTests.code("Sources/CheckWidgetsKit/AingWidgetLimitsHeader.swift")
        let both = views + parts + limits + headerLine
        #expect(both.contains("widgetRenderingMode"), "렌더링 모드 분기가 없다")
        #expect(parts.contains("widgetAccentedRenderingMode("), "초상이 틴트·투명에서 원색으로 남는다")
        #expect(parts.components(separatedBy: ".widgetAccentable()").count >= 4, "막대 채움 · 점 · 체크에 widgetAccentable 이 없다")
        #expect(!both.contains("trim(from:"), "틴트에서 꽉 찬 원으로 보이던 목표 링이 돌아왔다")
        #expect(!both.contains("exclamationmark"), "로그아웃 칸에 경고 기호")
        #expect(views.contains("AingWidgetBar("), "이번 주 막대가 없다")
        let rubies = try IntegrationContractTests.files(containing: ["Ruby", "ruby", "diamond"], under: "Sources/CheckWidgetsKit")
        #expect(rubies.isEmpty, "위젯에 루비를 넣지 않는다: \(rubies)")
        // 이월 배지 앰버 · '우리 팀' 초록 라벨 금지(색은 뜻으로만): 화면 파일이 뜻 색을 직접 칠하지 않는다 — 상태 색은 `AingWidgetInk` 를 거친다.
        #expect(!views.contains("AingWidgetColors.pending") && !views.contains("AingWidgetColors.working"))
        #expect(views.contains("containerBackground(for: .widget)") && views.contains("AingWidgetColors.background"))
        // 큰 글자(위젯 상한 xxLarge)에서 잘리지 않게: 한 줄이 안 들어가면 덜 중요한 조각을 빼는 갈래가 있다 — 이번 주 줄 · 근무 중 S 아래 줄 · M 사람 칸.
        // 〔1.0.24 · F10〕 이번 주 줄은 목표 있음 · 없음(그룹 없이 혼자 근무) 두 벌이라 넷.
        #expect(views.components(separatedBy: "ViewThatFits(in: .horizontal)").count == 5, "말줄임 대신 조각을 빼는 갈래가 넷이어야 한다")
        for hint in ["signedOutWorkingHint", "signedOutTodoHint"] {
            #expect(views.contains("AingWidgetText.\(hint)"), "로그아웃 칸이 위젯 종류를 말하지 않는다(\(hint))")
        }
        // 「AI 리밋」 위젯(v0.3.45)도 같은 계약을 진다: 모드 분기 · 막대만 · 틴트에서 로고 실루엣(색으로만 가르지 않는다) ·
        // 바탕 · 큰 글자 상한 · 조각 빼기 한 갈래 · 두 빈 상태를 섞지 않는다.
        #expect(limits.contains("widgetRenderingMode"), "리밋 위젯에 렌더링 모드 분기가 없다")
        #expect(limits.contains("AingWidgetLimitBar("), "리밋을 막대로 그리지 않는다")
        #expect(limits.contains("AIProviderMark(") && limits.contains("AIProviderTile("),
                "틴트 모드에서 로고 실루엣으로 갈라지지 않는다 — 색을 버리는 모드에서 세 줄이 똑같아진다")
        #expect(limits.contains("containerBackground(for: .widget)") && limits.contains("AingWidgetColors.background"))
        #expect(limits.contains("dynamicTypeSize(...DynamicTypeSize.xxLarge)"), "리밋 위젯이 큰 글자 상한을 안 건다")
        // ★ 큰 글자에서 **잘리지 않는다**. 다른 위젯은 조각을 빼는 `ViewThatFits` 로 피하지만, 리밋은 고정폭
        //   격자라(열 머리와 숫자 칸의 오른쪽 끝이 맞아야 한다) 조각을 뺄 수 없다 — 대신 **줄여서 넣는다**.
        //   말줄임은 이 자리에서 숫자 자릿수 오독이므로 어느 쪽이든 금지다.
        #expect(limits.components(separatedBy: "minimumScaleFactor(").count - 1 >= 3,
                "이름·숫자·열 머리 가운데 큰 글자에서 잘릴 자리가 있다")
        // ★ 말줄임 금지는 **격자**(제공자 이름 칸 · 숫자 칸 · 열 머리)에 걸린다 — 거기서 말줄임은 자릿수 오독이다.
        //   v0.3.47 이 더한 **머리 줄의 맥 이름** 하나만 예외이고, 근거가 둘이다:
        //   ① 세로 자리가 없다 — 이름을 둘째 줄로 내리면 가장 좁은 기기(329×155)의 줄 높이가 마크 하한과
        //      0.2pt 차가 되어 글자를 조금 키운 사람에게서 깨진다(실측은 `AingWidgetLimitsMediumBudget`).
        //   ② 잘리는 것은 **이름뿐**이고 겹침 꼬리 `(A1B2)` 는 `fixedSize` 로 남는다(v0.3.47 P2). 같은 이름의 맥
        //      두 대에서 앞부분은 두 맥에 글자 그대로 같으므로 "잘린 앞부분도 그 맥을 가리킨다"는 **거짓**이었다 —
        //      가르는 글자는 꼬리뿐이고, 그 꼬리를 말줄임이 먹지 못하게 한 것이 이 예외의 조건이다.
        //   그래서 "없다"가 아니라 **"머리 줄의 이름에 딱 하나"** 로 잰다 — 격자나 꼬리로 번지는 날 여기서 빨개진다.
        //   (머리 줄은 플랫폼 무관 파일 `AingWidgetLimitsHeader.swift` 에 있고, 위젯은 그 뷰를 부르기만 한다.)
        #expect(!limits.contains("truncationMode"),
                "말줄임이 위젯 격자에 생겼다 — 격자에서 말줄임은 자릿수 오독이다(머리 줄의 이름은 머리 줄 파일에 있다)")
        #expect(headerLine.components(separatedBy: "truncationMode").count - 1 == 1,
                "머리 줄에 말줄임이 이름 말고 또 있다")
        let nameStart = try #require(headerLine.range(of: "Text(device.name)"), "대조: 머리 줄의 이름 글자를 못 찾았다")
        let tailStart = try #require(headerLine.range(of: "Text(tail)"), "대조: 머리 줄의 꼬리 글자를 못 찾았다")
        #expect(nameStart.lowerBound < tailStart.lowerBound
                && headerLine[nameStart.lowerBound..<tailStart.lowerBound].contains("truncationMode"),
                "그 하나가 이름에 걸려 있지 않다 — 꼬리나 다른 자리가 잘린다")
        let headerStart = try #require(limits.range(of: "private func header("), "대조: 머리 함수를 못 찾았다")
        let headerStop = try #require(limits.range(of: "private var columnHeaderRow"), "대조: 머리 구간의 끝을 못 찾았다")
        #expect(limits[headerStart.lowerBound..<headerStop.lowerBound].contains("AingWidgetLimitsHeaderLine("),
                "위젯 머리가 맥 스위트가 굽는 그 머리 줄을 쓰지 않는다")
        // 창은 **칸별로** 꺼낸다(`row.display(window)`). 뷰가 `fiveHour ?? weekly` 로 값만 집으면 '어느 창을
        // 세우나' 선택이 되살아나고, 그 선택이 틀리면 주간 8% 가 5시간 27% 옆에서 같은 창으로 읽힌다.
        //
        // ★ **구간을 잘라서 잰다.** "파일 어디든 한 번 나오면 된다"로 재면 커버리지 구멍이다(뮤테이션 M7 실측).
        #expect(limits.contains("row.display(window)"), "뷰가 창별 칸 규칙을 쓰지 않는다")
        #expect(!limits.contains("row.fiveHour") && !limits.contains("row.weekly"), "뷰가 창을 직접 집는다")
        for (name, start, end) in [
            // 구간 표지는 **코드**여야 한다 — 주석은 `code(_:)` 가 걷어낸다(MARK 로 잡으려다 빨갰다).
            ("줄(두 칸이 나란히)", "private func providerRow(", "private func nameColumn("),
            ("칸(바 + 숫자)", "private func cell(", "private func tokenBlock("),
        ] {
            let from = try #require(limits.range(of: start), "대조: \(name) 구간을 못 찾았다")
            let to = try #require(limits.range(of: end), "대조: \(name) 구간의 끝을 못 찾았다")
            let body = limits[from.lowerBound..<to.lowerBound]
            switch name {
            case "줄(두 칸이 나란히)":
                #expect(body.contains("cell(row, .fiveHour") && body.contains("cell(row, .weekly"),
                        "한 줄에 두 칸이 나란히 서지 않는다 — 세로로 쌓은 옛 문법이다")
            default:
                #expect(body.contains("AILimitColumnText.absentValueText"),
                        "없는 창의 칸이 `없음` 으로 비지 않는다 — `—`(판정 불가)로 그리면 고장으로 읽힌다")
            }
        }
        for state in ["limitsNoProviders", "limitsNoData"] {
            #expect(limits.contains("AingWidgetText.\(state)"), "빈 상태 둘을 가리지 않는다(\(state))")
        }
        // 토큰 축을 리밋 막대에 섞지 않는다 — 토큰에는 분모가 없다(잔디 농도 눈금은 한도가 아니다).
        let tokenBar = limits.range(of: "limitsTokenTitle").map { limits[$0.lowerBound...].prefix(600) } ?? ""
        #expect(!tokenBar.contains("AingWidgetBar("), "토큰 수를 리밋처럼 막대로 그렸다(분모가 없는 값이다)")
    }
}
