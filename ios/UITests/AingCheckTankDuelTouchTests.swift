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

        // ⑦ 판 끝까지(본 시간 25초 · 연장 5초) — 그동안도 막대를 몇 번 더 써 본다. 결과 화면 · 결과 단추가 선다.
        var rounds = 0
        while probe(app)?.finished == nil, rounds < 20 {
            if probe(app)?.screen != "playing" { Thread.sleep(forTimeInterval: 0.5); rounds += 1; continue }
            dragStick(app, center: moveCenter, dx: rounds % 2 == 0 ? r * 0.9 : -r * 0.9, dy: 0, hold: 0.8)
            // 판이 끝나면 결과 단추(다시 신청 · 로비로)가 막대 자리에 선다 — 끌기 동안 판이 끝났으면 겨눔 자리를 누르지 않는다
            // (12-22 밝은 모드 영상 실행: 끝난 뒤 이 톡이 '로비로'를 눌러 로비로 나가 '판 끝' 기다림이 떨어졌다 · 앱은 정상).
            guard probe(app)?.screen == "playing" else { rounds += 1; continue }
            point(app, aimCenter).tap()
            rounds += 1
        }
        let done = waitProbe(app, timeout: 60, "판 끝") { $0.finished != nil }
        note("⑦ 판 끝(막대 \(rounds)번 더)", done)
        XCTAssertNotNil(done.finished, "판이 안 끝났다: \(done)")
        XCTAssertTrue(app.buttons["로비로"].waitForExistence(timeout: 10), "결과 단추 '로비로'가 안 섰다")
    }
}
