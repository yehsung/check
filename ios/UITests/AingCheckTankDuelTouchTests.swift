import XCTest

/// 〔12-21〕 아잉 탱크 1:1 — **실제 손가락 터치**(누르기 · 끌기 · 쥐고 있기 · 톡)로 진짜 판 화면의 조작을 다 써서 한 판을 끝까지 한다.
///
/// 까닭: 대표 12-21 "아잉탱크 폰에서 해보니까 조작이 안돼. 움직이지가 않아 총 쏘는건 되는데" · "사람이 직접 플레이해보면 바로 겪는 버그인데 왜 못잡은거야?"
/// (상시 규칙 #r_xIFgOU2arRYq — 게임 · 조작이 바뀐 판은 세 기기에서 사람이 하듯 실제 조작으로 한 판을 끝까지 해 보고 낸다).
/// 출시 전 시험은 화면 캡처(데모 판 — 컴퓨터 둘이 엔진을 바로 돌림)와 코어 스토어 시험(`setMove` 를 바로 부름)뿐이라
/// 손가락 길(막대 → `GamesStore.setTankDuelMoves` → 코어 걸쇠)을 한 번도 지나지 않았다.
///
/// 장면: 데모 `games/tank-duel/touch`(`Demo/MobileDemoTankDuelTouchRig.swift`) — 앱의 진짜 탱크 스토어에 기기 안 판을 세우고 진짜 판 화면을 띄운다.
/// 상대는 기기 안 되감기 세션(가만히 섬). 판 위 엿보기 한 줄(`tank-touch-probe`)이 엔진 안 내 탱크 자리 · 쏜 포탄 수 · 놓은 지뢰 수 · 결과를 알려 준다.
/// 판 규칙은 실제와 같고 시간만 줄였다(본 시간 25초 · 연장 5초).
///
/// 실행(헤드리스 — 시뮬레이터 앱 창을 띄우지 않는다):
/// `xcodebuild test -project ios/AingCheck.xcodeproj -scheme AingCheck -destination 'platform=iOS Simulator,id=<기기>'
///  -only-testing:AingCheckUITests/AingCheckTankDuelTouchTests`
final class AingCheckTankDuelTouchTests: XCTestCase {
    /// 조작 띠 높이 · 막대 지름 · 띠 안쪽 여백(`GamesTankControlLayout` · `GamesTankDuelControls`).
    private static let bandHeight: CGFloat = 132
    private static let stickDiameter: CGFloat = 104
    private static let bandInset: CGFloat = 6

    override func setUp() {
        continueAfterFailure = false
    }

    private struct Probe: CustomStringConvertible {
        var fields: [String: String]
        var screen: String { fields["screen"] ?? "-" }
        var tick: Int { Int(fields["tick"] ?? "") ?? -1 }
        var x: Int? { fields["x"].flatMap(Int.init) }
        var y: Int? { fields["y"].flatMap(Int.init) }
        var shots: Int { Int(fields["shots"] ?? "") ?? 0 }
        var mines: Int { Int(fields["mines"] ?? "") ?? 0 }
        var held: Int { Int(fields["held"] ?? "") ?? 0 }
        var bits: Int { Int(fields["bits"] ?? "") ?? 0 }
        var finished: String? { fields["finished"] }
        /// 판 번호(첫 판 1 · 다시 신청 판 2 · 3 …).
        var round: Int { Int(fields["round"] ?? "") ?? 0 }
        /// 상대 기기 엔진이 보는 내 탱크 자리(화면 방향 u).
        var ox: Int? { fields["ox"].flatMap(Int.init) }
        var oy: Int? { fields["oy"].flatMap(Int.init) }
        var description: String { fields.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ") }
    }

    private func probe(_ app: XCUIApplication) -> Probe? {
        let element = app.descendants(matching: .any)["tank-touch-probe"]
        guard element.exists else { return nil }
        var fields: [String: String] = [:]
        for part in element.label.split(separator: " ") {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { fields[kv[0]] = kv[1] }
        }
        return Probe(fields: fields)
    }

    /// 결과 기록 한 줄(시험 로그에 남는다 — 출시 결재에 싣는 숫자).
    private func note(_ step: String, _ p: Probe?) {
        print("[탱크 손가락] \(step): \(p.map { "\($0)" } ?? "엿보기 없음")")
    }

    @discardableResult
    private func waitProbe(_ app: XCUIApplication, timeout: TimeInterval, _ what: String, _ ok: (Probe) -> Bool) -> Probe {
        let deadline = Date().addingTimeInterval(timeout)
        var last: Probe?
        while Date() < deadline {
            if let p = probe(app) {
                last = p
                if ok(p) { return p }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("기다림 끝: \(what) — 마지막 엿보기: \(last.map { "\($0)" } ?? "없음")")
        return last ?? Probe(fields: [:])
    }

    /// 판 화면의 조작 띠(VoiceOver 한 덩어리 — 라벨 '이 게임은 화면을 보며 해요', 높이 132).
    private func band(_ app: XCUIApplication) -> CGRect {
        let all = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "이 게임은 화면을 보며 해요"))
            .allElementsBoundByIndex
        let hit = all.first { abs($0.frame.height - Self.bandHeight) < 10 && $0.frame.width > 200 }
        XCTAssertNotNil(hit, "조작 띠를 못 찾았다(\(all.map(\.frame)))")
        return hit?.frame ?? .zero
    }

    private func point(_ app: XCUIApplication, _ p: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }

    /// 손가락을 막대 가운데 내려 (dx, dy) 끌고 `hold` 초 쥐었다가 뗀다.
    private func dragStick(_ app: XCUIApplication, center: CGPoint, dx: CGFloat, dy: CGFloat, hold: TimeInterval) {
        let from = point(app, center)
        let to = point(app, CGPoint(x: center.x + dx, y: center.y + dy))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: hold)
    }

    func testTankDuelFullRoundWithRealTouches() {
        let app = XCUIApplication()
        app.launchArguments = ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", "games/tank-duel/touch", "-AingCheckDemoQuietBanner", "YES"]
        // 화면 모드(영상 찍기 · 선택): 셸이 TEST_RUNNER_AING_TOUCH_APPEARANCE=light|dark 로 넘기면 그 모드로 띄운다. 없으면 앱 기본(다크).
        if let mode = ProcessInfo.processInfo.environment["AING_TOUCH_APPEARANCE"], !mode.isEmpty {
            app.launchArguments += ["-AingCheckDemoAppearance", mode]
        }
        app.launch()

        // 판이 섰다 — 3-2-1.
        let countdown = waitProbe(app, timeout: 60, "3-2-1") { $0.screen == "countdown" && $0.x != nil }
        let spawn = (x: countdown.x ?? 0, y: countdown.y ?? 0)
        note("3-2-1(막대 쥐기 전)", countdown)
        let rect = band(app)
        let r = Self.stickDiameter / 2
        let moveCenter = CGPoint(x: rect.minX + Self.bandInset + r, y: rect.midY)
        let aimCenter = CGPoint(x: rect.maxX - Self.bandInset - r, y: rect.midY)
        let mineCenter = CGPoint(x: rect.midX, y: rect.midY)

        // ① 3-2-1 동안 이동 막대를 위로 끌어 쥔 채 판 시작 연출(3초)을 지나 1.5초 더 — 판이 서면 위로 가야 한다.
        dragStick(app, center: moveCenter, dx: 0, dy: -r * 0.9, hold: 8.5)
        let afterHold = waitProbe(app, timeout: 5, "손가락 뗌") { $0.held == 0 }
        note("① 3-2-1 부터 위로 8.5초 쥔 뒤", afterHold)
        XCTAssertEqual(afterHold.screen, "playing", "판이 안 섰다: \(afterHold)")
        // 손가락은 화면 막대에 닿았다(GamesStore 가 위 비트를 쥐었다) — 아래 단언이 빨가면 그 누름이 코어 걸쇠에 안 닿은 것이다(bitsEver).
        XCTAssertEqual(afterHold.fields["heldEver"].flatMap(Int.init).map { $0 & 1 }, 1, "손가락이 이동 막대에 안 닿았다: \(afterHold)")
        XCTAssertGreaterThanOrEqual(spawn.y - (afterHold.y ?? spawn.y), 60,
                                    "3-2-1 부터 위로 쥐었는데 내 탱크가 위로 안 갔다: 처음 \(spawn) → \(afterHold)")

        // ② 오른쪽으로 끌어 1.5초.
        let beforeRight = waitProbe(app, timeout: 3, "멈춤") { _ in true }
        dragStick(app, center: moveCenter, dx: r * 0.9, dy: 0, hold: 1.5)
        let afterRight = waitProbe(app, timeout: 5, "손가락 뗌") { $0.held == 0 }
        note("② 오른쪽 1.5초 뒤", afterRight)
        XCTAssertGreaterThanOrEqual((afterRight.x ?? 0) - (beforeRight.x ?? 0), 60,
                                    "오른쪽으로 끌었는데 안 갔다: \(beforeRight) → \(afterRight)")

        // ③ 왼쪽 아래 대각선 1초.
        let beforeDiag = afterRight
        dragStick(app, center: moveCenter, dx: -r * 0.7, dy: r * 0.7, hold: 1.0)
        let afterDiag = waitProbe(app, timeout: 5, "손가락 뗌") { $0.held == 0 }
        note("③ 왼쪽 아래 1초 뒤", afterDiag)
        XCTAssertTrue((afterDiag.x ?? 0) < (beforeDiag.x ?? 0) || (afterDiag.y ?? 0) > (beforeDiag.y ?? 0),
                      "왼쪽 아래로 끌었는데 안 갔다: \(beforeDiag) → \(afterDiag)")

        // ④ 뗀 뒤에는 선다.
        Thread.sleep(forTimeInterval: 0.3)
        let still0 = waitProbe(app, timeout: 3, "엿보기") { _ in true }
        Thread.sleep(forTimeInterval: 1.0)
        let still1 = waitProbe(app, timeout: 3, "엿보기") { _ in true }
        note("④ 뗀 뒤 1초", still1)
        XCTAssertEqual(still0.x, still1.x, "손을 뗐는데 움직인다: \(still0) → \(still1)")
        XCTAssertEqual(still0.y, still1.y, "손을 뗐는데 움직인다: \(still0) → \(still1)")

        // ⑤ 겨눔 막대: 오른쪽 위로 끌었다 떼면 쏜다 · 톡 눌러도 쏜다.
        let shots0 = still1.shots
        dragStick(app, center: aimCenter, dx: r * 0.6, dy: -r * 0.6, hold: 0.3)
        _ = waitProbe(app, timeout: 3, "끌어 쏘기") { $0.shots > shots0 }
        Thread.sleep(forTimeInterval: 1.1)   // 다시 쏘기까지(1초에 한 발)
        let shots1 = (probe(app)?.shots ?? shots0)
        point(app, aimCenter).tap()
        note("⑤ 겨눔 끌어 쏘기 · 톡 쏘기 뒤", waitProbe(app, timeout: 3, "톡 쏘기") { $0.shots > shots1 })

        // ⑥ 지뢰 단추.
        let mines0 = probe(app)?.mines ?? 0
        point(app, mineCenter).tap()
        note("⑥ 지뢰 단추 뒤", waitProbe(app, timeout: 3, "지뢰") { $0.mines > mines0 })

        // ⑦ 판 끝까지(본 시간 25초 · 연장 5초) — 그동안도 막대를 몇 번 더 써 본다. 본 시간 끝 4초 전부터는 **막대를 쥔 채 판 끝을 넘긴다**
        //    (12-22 입력 연결 검토 ①: 쥔 채 판이 끝나면 조작 띠가 결과 단추로 바뀌어 손가락 뗌이 안 오고, 남은 쥔 값이 다음 판에 손 없이 눌렸다).
        var rounds = 0
        while let p = probe(app), p.finished == nil, rounds < 30 {
            if p.screen != "playing" { Thread.sleep(forTimeInterval: 0.5); rounds += 1; continue }
            if Self.regulationLeft(p, regulation: Self.firstRegulation) < 4 { break }
            dragStick(app, center: moveCenter, dx: rounds % 2 == 0 ? r * 0.9 : -r * 0.9, dy: 0, hold: 0.8)
            // 판이 끝나면 결과 단추(다시 신청 · 로비로)가 막대 자리에 선다 — 끌기 동안 판이 끝났으면 겨눔 자리를 누르지 않는다
            // (12-22 밝은 모드 영상 실행: 끝난 뒤 이 톡이 '로비로'를 눌러 로비로 나가 '판 끝' 기다림이 떨어졌다 · 앱은 정상).
            guard probe(app)?.screen == "playing" else { rounds += 1; continue }
            point(app, aimCenter).tap()
            rounds += 1
        }
        if let p = probe(app), p.finished == nil {
            // 본 시간 끝 + 연장(연출 1.5초 + 5초)까지 넘기도록 쥔다 — 판은 손가락이 막대 위에 있는 동안 끝난다.
            let hold = max(2, Self.regulationLeft(p, regulation: Self.firstRegulation)) + 8
            note("⑦ 막대를 쥔 채 판 끝을 넘긴다(\(String(format: "%.1f", hold))초)", p)
            dragStick(app, center: moveCenter, dx: -r * 0.9, dy: 0, hold: hold)
        }
        let done = waitProbe(app, timeout: 60, "판 끝") { $0.finished != nil }
        note("⑦ 판 끝(막대 \(rounds)번 더 · 마지막은 쥔 채 끝)", done)
        XCTAssertNotNil(done.finished, "판이 안 끝났다: \(done)")
        XCTAssertTrue(app.buttons["로비로"].waitForExistence(timeout: 10), "결과 단추 '로비로'가 안 섰다")
        let heldAtEnd = waitProbe(app, timeout: 3, "엿보기") { _ in true }
        note("⑦ 판 끝 뒤 쥔 값", heldAtEnd)

        // ⑧ 결과 카드 [다시 신청] — 같은 상대가 받아 둘째 판(준비 기다림 → 3-2-1). **막대에 손대지 않는다**: 내 탱크는 그 자리에 서 있어야 한다.
        rematch(app)
        let wait2 = waitProbe(app, timeout: 20, "둘째 판 준비 기다림") { $0.round == 2 && $0.screen == "waiting" }
        note("⑧ 둘째 판 준비 기다림(손 안 댐)", wait2)
        let count2 = waitProbe(app, timeout: 20, "둘째 판 3-2-1") { $0.round == 2 && $0.screen == "countdown" && $0.x != nil }
        let spawn2 = (x: count2.x ?? 0, y: count2.y ?? 0)
        let settled2 = waitProbe(app, timeout: 20, "둘째 판 시작 연출 뒤 1.5초") {
            $0.round == 2 && $0.screen == "playing" && $0.tick >= Self.introTicks + 90
        }
        note("⑧ 둘째 판 막대에 손 안 대고 1.5초", settled2)
        XCTAssertEqual(settled2.x, spawn2.x, "막대에 손대지 않은 [다시 신청] 판에서 내 탱크가 저절로 움직인다: \(count2) → \(settled2)")
        XCTAssertEqual(settled2.y, spawn2.y, "막대에 손대지 않은 [다시 신청] 판에서 내 탱크가 저절로 움직인다: \(count2) → \(settled2)")
        XCTAssertEqual(settled2.bits, 0, "손대지 않았는데 코어 이동 걸쇠가 눌려 있다: \(settled2)")
        XCTAssertEqual(heldAtEnd.held, 0, "쥔 채 판이 끝난 뒤 쥔 막대 값이 남았다(판 끝): \(heldAtEnd)")

        // ⑨ 둘째 판에서도 막대가 듣는다 — 위로 1.2초. 상대 기기 엔진이 보는 내 탱크(ox · oy)도 따라 움직인다.
        dragStick(app, center: moveCenter, dx: 0, dy: -r * 0.9, hold: 1.2)
        let up2 = waitProbe(app, timeout: 5, "손가락 뗌") { $0.held == 0 }
        note("⑨ 둘째 판 위로 1.2초 뒤", up2)
        XCTAssertGreaterThanOrEqual(spawn2.y - (up2.y ?? spawn2.y), 60, "둘째 판에서 위로 끌었는데 안 갔다: \(spawn2) → \(up2)")
        let seen2 = waitProbe(app, timeout: 5, "상대 화면에도 내 이동") { ($0.oy ?? spawn2.y) <= spawn2.y - 60 }
        note("⑨ 상대 기기 엔진이 본 내 탱크", seen2)
        XCTAssertLessThanOrEqual(seen2.oy ?? spawn2.y, spawn2.y - 60, "내 이동이 상대 기기 엔진에 안 갔다: \(seen2)")

        // ⑩ 둘째 판 끝 → [다시 신청] → 셋째 판 **준비 기다림에 엄지를 올려 쥔 채** 3-2-1 · 판 시작을 넘긴다(12-22 검토 ④ — 떼고 다시 대지 않는다).
        let done2 = waitProbe(app, timeout: 60, "둘째 판 끝") { $0.round == 2 && $0.finished != nil }
        note("⑩ 둘째 판 끝", done2)
        rematch(app)
        let wait3 = waitProbe(app, timeout: 20, "셋째 판 준비 기다림") { $0.round == 3 && $0.screen == "waiting" }
        note("⑩ 셋째 판 준비 기다림 — 막대를 위로 쥔다", wait3)
        // 준비 기다림(남은 4초 안쪽) + 3-2-1 앞 여유 4초 + 시작 연출 3초 + 움직임 2초.
        dragStick(app, center: moveCenter, dx: 0, dy: -r * 0.9, hold: 13)
        let held3 = waitProbe(app, timeout: 5, "손가락 뗌") { $0.held == 0 && $0.round == 3 }
        note("⑩ 셋째 판 준비 기다림부터 13초 쥔 뒤", held3)
        XCTAssertEqual(held3.screen, "playing", "셋째 판이 안 섰다: \(held3)")
        XCTAssertGreaterThanOrEqual(spawn.y - (held3.y ?? spawn.y), 60,
                                    "준비 기다림부터 막대를 쥔 채 판이 섰는데 내 탱크가 안 갔다(떼고 다시 대야 가는 고장): 처음 \(spawn) → \(held3)")
        XCTAssertLessThan(abs((held3.x ?? spawn.x) - spawn.x), 60, "위로만 쥐었는데 옆으로 갔다: \(spawn) → \(held3)")
        let seen3 = waitProbe(app, timeout: 5, "상대 화면에도 내 이동") { ($0.oy ?? spawn.y) <= spawn.y - 60 }
        note("⑩ 상대 기기 엔진이 본 내 탱크", seen3)
    }

    /// 첫 판 · 다시 신청 판 본 시간(걸음 — `MobileDemoTankDuelTouchRig` 와 같은 값) · 시작 연출(걸음).
    private static let firstRegulation = 25 * 60
    private static let introTicks = 180

    /// 본 시간 끝까지 남은 초(엿보기 걸음 기준 · 60걸음 = 1초).
    private static func regulationLeft(_ p: Probe, regulation: Int) -> Double {
        Double(introTicks + regulation - p.tick) / 60
    }

    /// 결과 카드 [다시 신청](잠금 1초가 풀릴 때까지 기다렸다 누른다).
    private func rematch(_ app: XCUIApplication) {
        let again = app.buttons["다시 신청"]
        XCTAssertTrue(again.waitForExistence(timeout: 10), "결과 단추 '다시 신청'이 안 섰다")
        let deadline = Date().addingTimeInterval(5)
        while !again.isEnabled, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertTrue(again.isEnabled, "'다시 신청'이 안 켜졌다")
        again.tap()
    }
}
