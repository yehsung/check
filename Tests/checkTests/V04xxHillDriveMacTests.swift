import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 언덕 드라이브 — 맥 화면(혼자 판). 대표 #d_BUsrA9tavC4Q "여덟 가지 모두 추천대로 만들기"(시안과 ★ 추천 그대로).
// 정본: `.claude/minigames-1206/hill/SPEC-v0.1.md` · 시안 `mock/mac.png`(단 '새' 딱지는 빼라 — 이 갈래 과제 원문) ·
// 지도 `.claude/minigames-1206/map/mac-minigame.md` §4.2 · §5.
//
// 엔진(HillGame)은 `HillEngineTests` 가 비트까지 잰다. 여기서 재는 것은 **맥 틀**이다:
//   A 종류 · 글자(MiniGameKind.hill · shortTitle · scoreText)
//   B 키(페달 표 · 래치 · 모니터 배선 — 소스 계약)
//   C 잎 뷰 계약(MiniGameHill.swift — 소스 계약 + 순수 도우미)
//   D 사이드바 두 칸 격자(산식 + 그림)
//   E 그림 증거(ImageRenderer — 굳힌 장만 쓴다, 첫 두 장 버림): 시작 · 달리는 중 · 넘어짐 · 결과 · 창 전체.
//     PNG 는 `CHECK_SNAPSHOT_DIR`/hill/render 에 남는다(없으면 임시 폴더) — 사람이 직접 본다.

// MARK: - 헬퍼

private func hdStrip(_ source: String) -> String {
    var output = ""
    var inBlock = false
    for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
        var rest = Substring(line)
        var kept = ""
        while !rest.isEmpty {
            if inBlock {
                guard let end = rest.range(of: "*/") else { rest = ""; break }
                rest = rest[end.upperBound...]
                inBlock = false
                continue
            }
            let lineComment = rest.range(of: "//")
            let blockComment = rest.range(of: "/*")
            if let block = blockComment, lineComment.map({ block.lowerBound < $0.lowerBound }) ?? true {
                kept += rest[rest.startIndex..<block.lowerBound]
                rest = rest[block.upperBound...]
                inBlock = true
                continue
            }
            if let comment = lineComment {
                kept += rest[rest.startIndex..<comment.lowerBound]
                rest = ""
                break
            }
            kept += rest
            rest = ""
        }
        output += kept + "\n"
    }
    return output
}

private func hdSource(_ name: String) throws -> String {
    try String(contentsOf: CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources/check/\(name)"), encoding: .utf8)
}

/// `anchor` 다음 첫 `{` 부터 짝 맞는 `}` 까지.
private func hdBlock(after anchor: String, in source: String) -> String? {
    guard let a = source.range(of: anchor), let open = source[a.upperBound...].firstIndex(of: "{") else { return nil }
    var depth = 0
    var index = open
    while index < source.endIndex {
        if source[index] == "{" { depth += 1 }
        if source[index] == "}" {
            depth -= 1
            if depth == 0 { return String(source[open...index]) }
        }
        index = source.index(after: index)
    }
    return nil
}

private func hdCount(_ needle: String, in haystack: String) -> Int {
    haystack.components(separatedBy: needle).count - 1
}

/// 서울 날짜 하나(그 날 정오).
private func hdSeoulDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// 시안과 같은 날(12월 6일)의 코스.
private let hdCourseSeed = HillCourse.seed(for: hdSeoulDate(2026, 12, 6))

// MARK: - A 종류 · 글자

@Suite("아잉 언덕 드라이브 — 종류 · 키 · 잎 뷰 · 사이드바(맥)")
struct V04xxHillDriveMacTests {
    @MainActor
    @Test("MiniGameKind.hill: 맨 뒤 · rawValue 'hill' · 이름 · 실재하는 아이콘 · 상한 = 엔진 10,000 · 맥에만(폰 목록 밖) · 접어도 거리가 남는다")
    func kindContract() {
        // 맥 0.4.6 에 여섯째 아잉 탱크가 그 뒤에 붙었다 — 언덕은 다섯째 그대로다(맨 뒤는 TankMacTests 몫).
        #expect(MiniGameKind.allCases[4] == .hill, "다섯째가 아니다 — 앞 넷의 자리 · 저장된 선택이 밀린다")
        #expect(MiniGameKind.hill.rawValue == "hill", "rawValue 는 서버 표 game 칸의 값이다(설계서 §9)")
        #expect(MiniGameKind(rawValue: "hill") == .hill)
        #expect(MiniGameKind.hill.title == "아잉 언덕 드라이브")
        #expect(MiniGameKind.hill.icon == "car.side.fill")
        #expect(NSImage(systemSymbolName: MiniGameKind.hill.icon, accessibilityDescription: nil) != nil,
                "'car.side.fill' 이 없는 SF Symbol 이다 — 사이드바 칸이 빈 타일이 된다")
        #expect(Set(MiniGameKind.allCases.map(\.icon)).count == MiniGameKind.allCases.count, "아이콘이 겹친다")
        #expect(MiniGameKind.hill.icon != MiniGameGomokuEntryButton.icon)
        #expect(MiniGameKind.hill.maxScore == HillGame.maxScore && HillGame.maxScore == 10_000, "앱 상한과 엔진 상한이 갈렸다")
        // 토큰: 끝이 정해지지 않은 판(길건너와 같다) — 판 시작에 거의 새것 · 판 도중 20분마다 갈아 끼움.
        #expect(MiniGameKind.hill.roundTokenReuseSeconds == 2 * 60)
        #expect(MiniGameKind.hill.roundTokenMidRunRefreshSeconds == 20.0 * 60)
        #expect(MiniGameKind.macCases.contains(.hill))
        // 아이폰 1.0.24 후보 가지가 페달과 같이 열었고(main 합침 12-17) 그 뒤 탱크가 붙어 언덕은 폰 목록 다섯째다(앞 넷은 제자리).
        #expect(MiniGameKind.phoneCases.firstIndex(of: .hill) == 4 && MiniGameKind.hill.isPhoneSupported,
                "폰 목록 다섯째에 언덕이 없다")
        #expect(!MiniGameKind.hill.usesCanvasDragTracker, "언덕은 끌기를 안 쓴다 — 클릭이 시작으로 안 간다")
        for key in ["→", "D", "←", "A", "가속", "브레이크"] {
            #expect(MiniGameKind.hill.controlHint.contains(key), "조작 안내에 \(key) 가 없다")
        }
        #expect(MiniGameKind.hill.controlHint == "→ · D 가속 · ← · A 브레이크", "시안 아래 띠 글자와 다르다")
        #expect(MiniGameKind.hill.controlHint != MiniGameKind.controlHint)
        #expect(MiniGameKind.hill.howToPlay.contains("커피"), "끝 조건(커피)이 설명에 없다")
        #expect(DailyMissionCopy.icon(game: "hill") == "car.side.fill", "일일 미션 줄 아이콘이 사이드바 칸과 다르다")
        #expect(CheckMiniGameWindowView.PauseState.quittingKeepsTheScore(.hill),
                "언덕이 상한 밖이다 — 정지 카드의 '간 거리가 점수로 기록돼요'가 거짓이 된다")
    }

    @Test("짧은 이름(사이드바 칸): 여섯 다(맥 0.4.6 탱크 포함) · 시안 글자 그대로 · 칸 한 줄에 맞게 짧다")
    func shortTitles() {
        #expect(MiniGameKind.allCases.map(\.shortTitle) == ["타이밍 바", "플래피 아잉", "테트리스", "길건너 아잉이", "언덕 드라이브", "아잉 탱크"])
        for kind in MiniGameKind.allCases {
            #expect(kind.shortTitle.count <= 7, "\(kind) 짧은 이름 '\(kind.shortTitle)' 이 길다")
        }
    }

    @MainActor   // `MiniGameRankRow.scoreLabel` 은 뷰의 정적 함수라 메인 액터다(없으면 Swift 6 모드에서 오류가 될 경고).
    @Test("scoreText: 언덕은 '1,985 m'(천 단위 쉼표 · 로캘 무관) · 앞 넷은 지금 글자 그대로 'N점'(쉼표 없음)")
    func scoreText() {
        #expect(MiniGameKind.hill.scoreText(1_985) == "1,985 m")
        #expect(MiniGameKind.hill.scoreText(2_410) == "2,410 m")
        #expect(MiniGameKind.hill.scoreText(0) == "0 m")
        #expect(MiniGameKind.hill.scoreText(999) == "999 m")
        #expect(MiniGameKind.hill.scoreText(10_000) == "10,000 m")
        #expect(MiniGameKind.hill.scoreText(1_000_000) == "1,000,000 m")
        #expect(MiniGameKind.groupedThousands(-1_234) == "-1,234")
        // 앞 넷 — 바뀌면 결과 카드 · 순위 행 · 머리 줄이 지금과 다른 글자를 낸다(1000점 만점이 '1,000점'이 되던 사고).
        #expect(MiniGameKind.timingBar.scoreText(1_000) == "1000점")
        #expect(MiniGameKind.flappy.scoreText(29) == "29점")
        #expect(MiniGameKind.tetris.scoreText(123_456) == "123456점")
        #expect(MiniGameKind.crossy.scoreText(5_000) == "5000점")
        // 순위 행 · 어제 1등 카드가 같은 문 하나로 단위를 고른다(종류를 모르면 옛 'N점').
        #expect(MiniGameRankRow.scoreLabel(3_402, kind: .hill) == "3,402 m")
        #expect(MiniGameRankRow.scoreLabel(977, kind: .flappy) == "977점")
        #expect(MiniGameRankRow.scoreLabel(977, kind: nil) == "977점")
    }

    // MARK: B 키

    @Test("페달 키 표: → · D 가속 · ← · A 브레이크(물리 키 자리) · 그 밖은 nil · 테트리스 · 뛰기 표는 그대로")
    func pedalKeyTable() {
        #expect(MiniGameSpaceKey.pedal(forKeyCode: 124) == .gas)
        #expect(MiniGameSpaceKey.pedal(forKeyCode: 2) == .gas)
        #expect(MiniGameSpaceKey.pedal(forKeyCode: 123) == .brake)
        #expect(MiniGameSpaceKey.pedal(forKeyCode: 0) == .brake)
        for code: UInt16 in [1, 3, 4, 5, 6, 7, 8, 9, 12, 13, 14, 36, 48, 49, 51, 53, 125, 126] {
            #expect(MiniGameSpaceKey.pedal(forKeyCode: code) == nil, "keyCode \(code) 를 페달로 받는다")
        }
        // 테트리스 표는 W·A·S·D 에 계속 nil(V0338 · V0367 이 잰 그대로) · ←→ 는 이동 그대로.
        for code: UInt16 in [13, 0, 1, 2] {
            #expect(MiniGameSpaceKey.Stroke.key(forKeyCode: code) == nil, "테트리스 표가 W·A·S·D(\(code)) 를 받기 시작했다")
        }
        #expect(MiniGameSpaceKey.Stroke.key(forKeyCode: 123) == .moveLeft && MiniGameSpaceKey.Stroke.key(forKeyCode: 124) == .moveRight)
        #expect(MiniGameSpaceKey.hopDirection(forKeyCode: 124) == .right && MiniGameSpaceKey.hopDirection(forKeyCode: 0) == .left,
                "길건너 뛰기 표가 바뀌었다")
    }

    @Test("래치: 누름은 얼어 있지 않을 때만 · 뗌은 언제나(멱등) · releaseAll 이 페달 둘도 놓는다")
    func pedalLatch() {
        typealias Stroke = MiniGameSpaceKey.PedalStroke
        var input = MiniGameInput()
        MiniGameKeyLatch.apply(Stroke(pedal: .gas, isDown: true), to: &input, isFrozen: false)
        #expect(input.gasHeld && !input.brakeHeld)
        MiniGameKeyLatch.apply(Stroke(pedal: .brake, isDown: true), to: &input, isFrozen: false)
        #expect(input.gasHeld && input.brakeHeld, "둘을 같이 밟을 수 있어야 한다(엔진이 가속 우선으로 푼다)")
        MiniGameKeyLatch.apply(Stroke(pedal: .gas, isDown: false), to: &input, isFrozen: true)
        #expect(!input.gasHeld, "얼어 있을 때 뗀 가속이 밟힌 채 남는다 — 재개하면 혼자 달린다")
        MiniGameKeyLatch.apply(Stroke(pedal: .gas, isDown: true), to: &input, isFrozen: true)
        #expect(!input.gasHeld, "얼어 있는데 가속이 밟힌다 — 스크림 뒤에서 판이 움직인다")
        MiniGameKeyLatch.apply(Stroke(pedal: .gas, isDown: false), to: &input, isFrozen: false)
        #expect(!input.gasHeld, "뗌이 멱등이 아니다")
        // 출구 ①~⑩ 은 전부 releaseAll 한 줄을 부른다(V0338TetrisMacTests 의 출구 검사) — 그 한 줄이 페달도 놓는다.
        input.gasHeld = true
        input.brakeHeld = true
        input.moveLeftHeld = true
        let actions = input.actionCount
        MiniGameKeyLatch.releaseAll(&input)
        #expect(!input.gasHeld && !input.brakeHeld && !input.moveLeftHeld, "출구에서 페달이 안 놓인다 — 다음 판이 혼자 달린다")
        #expect(input.actionCount == actions, "releaseAll 이 지나간 사건(카운터)을 건드렸다")
        // 페달 칸이 Equatable 안이다(화면이 눌림 변화를 본다).
        var pressed = MiniGameInput()
        pressed.gasHeld = true
        #expect(pressed != MiniGameInput(), "페달 칸이 Equatable 밖이다 — 잎 뷰가 눌림을 못 본다")
    }

    @MainActor
    @Test("install 이 페달 처리기를 쥐고 · remove 가 놓는다(합성 이벤트 없이 발화로)")
    func installArmsThePedalHandler() {
        final class Box { var strokes: [MiniGameSpaceKey.PedalStroke] = [] }
        let box = Box()
        defer { MiniGameSpaceKey.remove() }
        MiniGameSpaceKey.install(shouldConsume: { false }, action: {}, wantsPedals: { true }, onPedal: { box.strokes.append($0) })
        MiniGameSpaceKey.firePedalForTesting(.init(pedal: .gas, isDown: true))
        MiniGameSpaceKey.firePedalForTesting(.init(pedal: .gas, isDown: false))
        #expect(box.strokes == [.init(pedal: .gas, isDown: true), .init(pedal: .gas, isDown: false)])
        MiniGameSpaceKey.remove()
        MiniGameSpaceKey.firePedalForTesting(.init(pedal: .brake, isDown: true))
        #expect(box.strokes.count == 2, "remove 뒤에도 페달 처리기가 살아 있다")
    }

    @Test("패널 소스 계약: 페달 가지는 테트리스 가지보다 앞 · 뗌은 게이트보다 먼저 · 엄격한 게이트 · 수식키 · 반복 · wantsPedals = hill && !얼림 · 캔버스 · 정지 문구 · 단위")
    func panelWiring() throws {
        let panel = hdStrip(try hdSource("MiniGamePanel.swift"))
        let installStart = try #require(panel.range(of: "static func install(shouldConsume:"))
        let installEnd = try #require(panel.range(of: "static func remove()", range: installStart.upperBound..<panel.endIndex))
        let install = String(panel[installStart.lowerBound..<installEnd.lowerBound])
        let pedalBranch = try #require(install.range(of: "if let pedal {"), "페달 가지가 없다")
        let strokeBranch = try #require(install.range(of: "if let key = stroke {"))
        #expect(pedalBranch.lowerBound < strokeBranch.lowerBound, "페달 가지가 테트리스 가지 뒤다 — 언덕에서 ← 가 이동 표로 샌다")
        let branch = try #require(hdBlock(after: "if let pedal", in: install))
        #expect(branch.contains("strokeBelongsToGame"), "페달 가지가 엄격한 게이트를 안 쓴다 — 남의 창의 A · D 를 삼킨다")
        #expect(branch.contains("guard belongs else { return false }"), "게이트를 재고도 안 쓴다")
        #expect(!branch.contains("shouldConsume") && !branch.contains("yieldsToOtherWindow"), "페달 가지가 스페이스 게이트를 쓴다")
        #expect(branch.contains("guard !isRepeat else { return true }"), "OS 키 반복이 누름으로 다시 들어간다")
        #expect(branch.contains("guard !hasModifier else { return false }"), "⌘A 같은 단축키를 페달로 삼킨다")
        // ★★ 뗌은 게이트(`wantsPedals()`)보다 먼저 · 무조건이다.
        let release = try #require(branch.range(of: "onPedal(PedalStroke(pedal: pedal, isDown: false))"), "뗌 전달이 없다")
        let gate = try #require(branch.range(of: "} else if wantsPedals() {"), "누름 게이트가 없다")
        #expect(release.lowerBound < gate.lowerBound, "뗌이 게이트 뒤에 있다 — 얼린 채 뗀 가속이 밟힌 채 굳는다")
        let remove = try #require(hdBlock(after: "static func remove()", in: panel))
        #expect(remove.contains("armedPedal = nil"))

        let installCall = try #require(hdBlock(after: "private func installSpaceKey()", in: panel))
        #expect(installCall.contains("wantsPedals: { store.miniGameKind == .hill && !pauseState.isFrozen }"))
        #expect(installCall.contains("onPedal: { handlePedal($0) }"))
        // 다른 두 게이트 글자는 그대로다(V0367 · V0338 이 같은 글자를 잰다).
        #expect(installCall.contains("wantsHops: { store.miniGameKind == .crossy && !pauseState.isFrozen }"), "길건너 게이트가 바뀌었다")
        #expect(installCall.contains("wantsStrokes: { store.miniGameKind == .tetris && isPlaying && !pauseState.isFrozen }"),
                "테트리스 게이트가 바뀌었다")
        let handle = try #require(hdBlock(after: "private func handlePedal(", in: panel))
        #expect(handle.contains("MiniGameKeyLatch.apply(stroke, to: &next, isFrozen: pauseState.isFrozen)"))
        #expect(handle.contains("guard next != input else { return }"), "바뀐 게 없어도 input 을 다시 쓴다")
        let releaseAll = try #require(hdBlock(after: "static func releaseAll(", in: panel))
        #expect(releaseAll.contains("input.gasHeld = false") && releaseAll.contains("input.brakeHeld = false"),
                "출구 한 줄(releaseAll)이 페달을 안 놓는다")

        let canvas = try #require(hdBlock(after: "private func canvasStack(size: CGSize)", in: panel))
        #expect(canvas.contains("case .hill:") && canvas.contains("HillGameView(host: host, input: input)"))
        // 맥 0.4.6 합치기: 탱크 갈래가 정지 문구를 정적 함수(`pauseSubtitle(_ kind:)`)로 바꿨다 — 뜻(언덕 갈래 글자)은 같다.
        let subtitle = try #require(hdBlock(after: "static func pauseSubtitle(_ kind: MiniGameKind) -> String", in: panel))
        #expect(subtitle.contains("case .hill: return \"지금 그만두면 지금까지 간 거리가 점수로 기록돼요\""))
        // 머리 줄 · 순위 행 · 어제 1등이 게임 단위를 쓴다(언덕만 m).
        #expect(panel.contains("Text(\"최고 \" + store.miniGameKind.scoreText(bestScore))"), "머리 줄이 'N점' 을 박았다")
        #expect(hdCount("kind: store.miniGameKind", in: panel) >= 3, "순위 행(오늘 · 역대) · 어제 1등 카드에 종류를 안 넘긴다")
        #expect(!panel.contains("Text(\"새\")"), "'새' 딱지를 달았다 — 대표 지시로 뺀다")
    }

    // MARK: B' 굳는 길 두 개(2026-12-06 검토)

    @Test("수식키가 눌리는 순간 페달을 놓는다: ⌘ · ⌃ · ⌥ 는 놓고 ⇧ · fn · Caps Lock · 뗌(빈 깃발)은 안 놓는다")
    func modifierPressReleasesPedals() {
        typealias Key = MiniGameSpaceKey
        #expect(Key.modifierCancelsPedals([.command]), "⌘ 를 눌러도 페달이 안 놓인다 — ⌘ 동안 뗀 → 의 keyUp 이 사라지면 가속이 굳는다")
        #expect(Key.modifierCancelsPedals([.control]))
        #expect(Key.modifierCancelsPedals([.option]))
        #expect(Key.modifierCancelsPedals([.command, .shift]))
        // 게임 키로 받는 수식(⇧)과 화살표가 늘 달고 오는 깃발(fn · 숫자판)은 페달을 놓지 않는다 — 놓으면 달리다 멈춘다.
        #expect(!Key.modifierCancelsPedals([]), "수식키를 **뗄 때**(빈 깃발)도 놓는다 — 다시 밟은 페달이 ⌘ 를 뗄 때 풀린다")
        #expect(!Key.modifierCancelsPedals([.shift]))
        #expect(!Key.modifierCancelsPedals([.function, .numericPad]))
        #expect(!Key.modifierCancelsPedals([.capsLock]))
    }

    @Test("모니터 소스 계약: 수식키 사건 가지는 맨 앞(isARepeat 보다 앞) · 페달 둘을 놓고 · 삼키지 않는다")
    func monitorReleasesPedalsOnModifier() throws {
        let panel = hdStrip(try hdSource("MiniGamePanel.swift"))
        let installStart = try #require(panel.range(of: "static func install(shouldConsume:"))
        let installEnd = try #require(panel.range(of: "static func remove()", range: installStart.upperBound..<panel.endIndex))
        let install = String(panel[installStart.lowerBound..<installEnd.lowerBound])
        #expect(install.contains("matching: [.keyDown, .keyUp, .flagsChanged]"), "모니터가 수식키 사건을 안 받는다")
        let branchAt = try #require(install.range(of: "if event.type == .flagsChanged {"), "수식키 가지가 없다")
        let repeatAt = try #require(install.range(of: "event.isARepeat"))
        #expect(branchAt.lowerBound < repeatAt.lowerBound, "수식키 사건에서 isARepeat 를 읽는다 — 키 사건이 아니라 예외로 앱이 죽는다")
        let branch = try #require(hdBlock(after: "if event.type == .flagsChanged", in: install))
        #expect(branch.contains("modifierCancelsPedals(event.modifierFlags)"))
        #expect(branch.contains("onPedal(PedalStroke(pedal: .gas, isDown: false))")
                && branch.contains("onPedal(PedalStroke(pedal: .brake, isDown: false))"), "수식키가 페달 둘을 다 놓지 않는다")
        #expect(branch.contains("return event") && !branch.contains("return nil"), "수식키 사건을 삼킨다 — ⌘ 단축키가 죽는다")
        #expect(!branch.contains("onPedal(PedalStroke(pedal: .gas, isDown: true))"), "수식키가 페달을 밟는다")
    }

    @Test("출구 ⑩ 키 상실: 판이 안 도는 화면(시작 · 결과)에서도 눌림을 먼저 비운다 — 가드 앞 · 바뀐 것이 있을 때만 @State 를 쓴다")
    func resignKeyReleasesEvenWhenNotPlaying() throws {
        let panel = hdStrip(try hdSource("MiniGamePanel.swift"))
        let block = try #require(hdBlock(after: ".onChange(of: store.miniGamePauseRequestToken)", in: panel))
        let release = try #require(block.range(of: "MiniGameKeyLatch.releaseAll(&released)"),
                                   "키 상실 수신처가 판이 안 도는 화면의 눌림을 안 비운다 — 결과 화면에서 밟은 채 마우스로 남의 창을 누르면 페달이 남는다")
        let guardLine = try #require(block.range(of: "guard let next = pauseState.resigningKey(isPlaying: isPlaying) else { return }"))
        #expect(release.lowerBound < guardLine.lowerBound, "해제가 가드 뒤다 — 판이 안 돌면 가드가 먼저 돌아가 눌림이 남는다")
        #expect(block.contains("if released != input { input = released }"), "바뀐 게 없어도 @State 를 건드린다")
        // 기존 순서(카운트다운 거두기 → 해제 → 상태 → 감시)는 V0362 가 그대로 잰다 — 도는 판의 해제도 그대로 있다.
        #expect(block.contains("MiniGameKeyLatch.releaseAll(&input)"))
        // 그 순수 규칙: 결과 화면에서 밟아 둔 가속(허브 래치)은 해제 한 줄로 사라진다.
        var input = MiniGameInput()
        MiniGameKeyLatch.apply(MiniGameSpaceKey.PedalStroke(pedal: .gas, isDown: true), to: &input, isFrozen: false)
        #expect(input.gasHeld, "전제: 결과 화면(얼지 않음)에서 밟은 가속이 래치에 남는다")
        var released = input
        MiniGameKeyLatch.releaseAll(&released)
        #expect(released != input && !released.gasHeld)
    }

    // MARK: C 잎 뷰 계약

    @Test("잎 뷰 소스 계약: 프레임 상한은 주사율에서 · 정지 · 결과에서 멈춤 · 결과 한 번 기록 · 점수 알림 · 정수 걸음 · 서울 날짜 씨앗 · 금지 글자 없음")
    func leafContract() throws {
        let leaf = hdStrip(try hdSource("MiniGameHill.swift"))
        #expect(leaf.contains("MiniGameFrameRate.minimumInterval(forRefreshRate: host.refreshHz)"))
        #expect(leaf.contains("paused: !game.isPlaying || host.isPaused"), "정지 · 결과에서도 프레임 루프가 돈다")
        #expect(leaf.contains("if new == .result, old != .result { host.onFinished(game.score) }"))
        #expect(leaf.contains("host.onPlayingChanged(playing)"), "판 시작이 허브에 안 알려진다 — 라운드 토큰을 못 받는다")
        #expect(leaf.contains(".onChange(of: game.score) { _, score in host.onScoreChanged(score) }"),
                "진행 중 거리가 장부에 안 간다 — 칩 전환으로 접으면 정지 카드의 약속이 거짓이 된다")
        #expect(leaf.contains(".onChange(of: host.interruptToken)") && leaf.contains("game.interrupt()"))
        #expect(leaf.contains("game.advance(units: HillGame.units(nanoseconds: nanoseconds))"), "시간을 정수 단위로 안 넣는다(§3.1)")
        #expect(leaf.contains("HillCourse.seed(for: Date())"), "오늘 코스(서울 날짜 씨앗)를 안 깐다")
        #expect(leaf.contains("Canvas(rendersAsynchronously: false)"))
        #expect(leaf.contains("CharacterCatalog.builtInAingID"), "아잉이 고정이 아니다(착용 캐릭터로 그린다)")
        // 프로브는 가드 앞(플래피와 같은 규약).
        let tick = try #require(hdBlock(after: "private func tick(_ now: Date)", in: leaf))
        let probe = try #require(tick.range(of: "MiniGameFrameProbe.note()"))
        let guardLine = try #require(tick.range(of: "guard game.isPlaying, !host.isPaused"))
        #expect(probe.lowerBound < guardLine.lowerBound, "프로브가 가드 뒤다")
        // 정지 중에도 **뗌**은 엔진에 옮긴다(출구 ⑦ · ⑩ — 허브가 놓은 페달이 엔진에 남지 않게).
        let pedals = try #require(hdBlock(after: "private func applyPedals()", in: leaf))
        #expect(pedals.contains("if host.isPaused {") && pedals.contains("game.gasHeld && input.gasHeld"),
                "정지 중 뗀 페달이 엔진에 안 간다 — 재개하면 손을 뗀 차가 혼자 달린다")
        // 새 판이 서면 지난 판의 "커피 가득!" 을 버린다(걸음 수가 판마다 0 부터라 같은 걸음에서 다시 뜬다).
        let playing = try #require(hdBlock(after: ".onChange(of: game.isPlaying)", in: leaf))
        #expect(playing.contains("coffeePop = nil"), "새 판에 지난 판의 커피 팝이 남는다")
        let hud = try #require(hdBlock(after: "static func drawHUD(", in: leaf))
        #expect(hud.contains("showsNextCoffee(game.phase)"), "다음 커피 알약이 단계 판정을 안 쓴다 — 시작 카드 밑으로 비친다")
        for banned in ["1.0 / 60.0", "1/60", "Timer", "CACurrentMediaTime", "repeatForever", ".blur(", "addFilter", "drawLayer",
                       "MiniGameKind.controlHint"] {
            #expect(!leaf.contains(banned), "잎 뷰에 '\(banned)' 이 있다")
        }
        #expect(!leaf.contains("\"새\""), "'새' 딱지를 달았다")
    }

    @MainActor   // `HillOverlay` · `HillDrawing` 의 정적 함수를 부른다(뷰 쪽이라 메인 액터).
    @Test("잎 뷰 글자: 오늘의 코스(서울 날짜) · 결과 부제(새 기록!/최고 N m) · 단계 칩 · 끝 말풍선 · 커피 경고 깜박임 2Hz")
    func leafCopy() {
        #expect(HillOverlay.courseCaption(for: hdSeoulDate(2026, 12, 6)) == "오늘의 코스 · 12월 6일")
        // UTC 로는 아직 12월 5일인 서울 자정 넘어(00:30) — 서울 날짜를 쓴다(코스 씨앗과 같은 달력).
        #expect(HillOverlay.courseCaption(for: hdSeoulDate(2026, 12, 6, hour: 0, minute: 30)) == "오늘의 코스 · 12월 6일")
        #expect(HillCourse.seed(for: hdSeoulDate(2026, 12, 6, hour: 0, minute: 30)) == 20_261_206)
        #expect(HillOverlay.resultSubtitle(score: 1_985, best: 2_410) == "최고 2,410 m")
        #expect(HillOverlay.resultSubtitle(score: 2_411, best: 2_410) == "새 기록!")
        #expect(HillOverlay.resultSubtitle(score: 2_410, best: 2_410) == "최고 2,410 m", "같은 거리는 새 기록이 아니다")
        #expect(HillDrawing.stageName(.flat) == "평지" && HillDrawing.stageName(.hills) == "언덕" && HillDrawing.stageName(.steep) == "가파른 언덕")
        #expect(HillDrawing.nextCoffeeText(169) == "169 m")
        // 다음 커피 알약은 달리는 중 · 끝 연출에만 — 시작 카드가 알약 왼쪽을 덮어 "150 m" 가 잘려 비쳤다(2026-12-06 검토).
        #expect(!HillDrawing.showsNextCoffee(.ready), "시작 카드 밑으로 알약이 비친다")
        #expect(HillDrawing.showsNextCoffee(.running) && HillDrawing.showsNextCoffee(.over(ticksLeft: 10)))
        #expect(!HillDrawing.showsNextCoffee(.result))
        // 2Hz: 30걸음(0.25초) 켜짐 · 30걸음 꺼짐. 동작 줄이기면 깜박이지 않는다.
        #expect(HillDrawing.fuelBlinkVisible(tick: 0, reduceMotion: false))
        #expect(!HillDrawing.fuelBlinkVisible(tick: 30, reduceMotion: false))
        #expect(HillDrawing.fuelBlinkVisible(tick: 60, reduceMotion: false))
        #expect(HillDrawing.fuelBlinkVisible(tick: 30, reduceMotion: true))
        // 끝 말풍선은 끝 연출(over) 동안만.
        var game = HillGame(seed: hdCourseSeed)
        #expect(HillDrawing.endBubbleText(game) == nil)
        game.setControls(gas: true, brake: false)
        while game.phase == .running { game.step() }
        #expect(game.endReason == .crashed && HillDrawing.endBubbleText(game) == "앗!")
        while game.phase != .result { game.step() }
        #expect(HillDrawing.endBubbleText(game) == nil, "결과 카드 위에 말풍선이 남는다")
    }

    @Test("하늘 무대: 0 · 250 · 800 · 1,600 · 2,800 m 에서 다음 무대로, 30 m 동안 섞는다")
    func skyStages() {
        let stages = HillPalette.stages
        #expect(stages.count == 5)
        #expect(HillPalette.forDistance(0) == stages[0])
        #expect(HillPalette.forDistance(249) == stages[0])
        #expect(HillPalette.forDistance(250) == stages[0], "섞기 첫 걸음은 앞 무대 그대로다")
        let mid = HillPalette.forDistance(265)
        #expect(mid != stages[0] && mid != stages[1], "250~280 m 에서 섞이지 않는다")
        #expect(abs(mid.stageIndex - 0.5) < 1e-9)
        #expect(HillPalette.forDistance(280) == stages[1])
        #expect(HillPalette.forDistance(1_985) == stages[3], "1,985 m 는 밤 무대다(시안)")
        #expect(HillPalette.forDistance(2_800) == stages[3].mixed(stages[4], 0))
        #expect(HillPalette.forDistance(10_000) == stages[4])
        // 땅 색은 한낮이면 설계서 §4 의 세 색 그대로다.
        let day = stages[1]
        #expect(day.dirt == HillRGB(hex: 0x1C4A30) || abs(day.dirt.r - 28.0 / 255) < 0.01, "한낮 흙이 #1C4A30 이 아니다: \(day.dirt)")
        #expect(abs(day.grass.g - 184.0 / 255) < 0.01 && abs(day.grassLight.g - 240.0 / 255) < 0.01, "한낮 풀 · 빛이 #45B87A · #8AF0BF 가 아니다")
    }

    // MARK: D 사이드바 두 칸 격자

    @MainActor
    @Test("사이드바 격자 산식: 칸 82×42 · 간격 4(두 칸 = 줄 폭 168) · 타일 20 · 이름 10.5 · 네 줄(여덟 칸) 자리 · 혼자 하기 묶음 202 · 같이 하기 칸 202 그대로")
    func sidebarGridGeometry() {
        let layout = MiniGameWindowLayout.self
        #expect(layout.sidebarSoloColumns == 2)
        #expect(layout.sidebarSoloCellWidth == 82)
        #expect(2 * layout.sidebarSoloCellWidth + layout.sidebarRowSpacing == layout.sidebarRowWidth && layout.sidebarRowWidth == 168)
        #expect(layout.sidebarRowHeight == 42, "칸 높이(= 줄 높이)가 바뀌었다")
        #expect(layout.sidebarSoloTileSize == 20 && layout.sidebarSoloTitleSize == 10.5)
        #expect(layout.sidebarSoloGridRows == 4)
        #expect(MiniGameKind.macCases.count <= 2 * layout.sidebarSoloReservedRows,
                "혼자 하기가 여덟을 넘었다 — 격자가 줄을 늘려 같이 하기 칸이 줄어든다(대표 결정 다시)")
        #expect(layout.sidebarSoloGroupHeight == 202, "혼자 하기 묶음이 202 가 아니다 — 같이 하기 칸이 움직인다")
        #expect(layout.sidebarDuelViewportHeight == 202, "같이 하기 칸이 202 가 아니다(시안 · V0246 의 값)")
        #expect(layout.sidebarContentHeight == 442)
    }

    @MainActor
    @Test("사이드바 그림: 여섯 칸(맥 0.4.6 탱크 포함)이 두 칸 격자로 선다 · 고른 언덕 칸에 강조 · 빈 일곱째 자리는 비어 있다 · 같이 하기 머리가 옛 자리 그대로")
    func sidebarGridDraws() throws {
        let layout = MiniGameWindowLayout.self
        // 0.4.6.1: 언덕 드라이브 · 아잉 탱크를 내려(`MacGamesTakedown`) 칸은 넷 — 고른 칸은 넷째(길건너)로 잰다.
        let sidebar = MiniGameSidebar(selected: .crossy, isPlaying: false, isFrozen: false, invites: MiniGameDuelInvites(),
                                      onSelect: { _ in }, onGomoku: {}, onChess: {}, onTetrisDuel: {}, onRummy: {}, onReversi: {},
                                      onMahjong: {}, onCrossyDuel: {}, onAlkkagi: {}, clipsOverflowInsteadOfScroll: true)
            .frame(width: layout.sidebarWidth, height: layout.contentSize.height, alignment: .top)
            .background(CheckTheme.background)
        let image = try #require(CheckRenderSettle.nsImage(sidebar, scale: 2))
        let bitmap = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        hdSave(bitmap, name: "sidebar")
        #expect(bitmap.pixelsWide == Int(layout.sidebarWidth) * 2)
        let background = hdColor(bitmap, CGPoint(x: 4, y: layout.contentSize.height - 4))
        func cell(_ index: Int) -> CGRect {
            let row = index / 2, col = index % 2
            return CGRect(x: layout.sidebarPadding + CGFloat(col) * (layout.sidebarSoloCellWidth + layout.sidebarRowSpacing),
                          y: layout.contentPadding + layout.sidebarGroupTitleHeight + layout.sidebarGroupTitleSpacing
                              + CGFloat(row) * (layout.sidebarRowHeight + layout.sidebarRowSpacing),
                          width: layout.sidebarSoloCellWidth, height: layout.sidebarRowHeight)
        }
        // 보이는 칸(넷) 모두 잉크(아이콘 타일 · 이름)가 있다.
        #expect(MiniGameKind.macShownCases == [.timingBar, .flappy, .tetris, .crossy])
        for (index, kind) in MiniGameKind.macShownCases.enumerated() {
            let ink = hdInkCount(bitmap, in: cell(index), against: background)
            #expect(ink > 150, "\(kind) 칸(\(cell(index)))이 비어 있다: 잉크 \(ink)")
        }
        // 고른 칸(길건너 = 넷째 → 둘째 줄 오른쪽)의 모서리 근처 바탕은 강조색이다 — 내린 언덕 · 탱크 자리(다섯째 · 여섯째)는 바탕 그대로.
        let crossyCell = cell(3)
        let corner = hdColor(bitmap, CGPoint(x: crossyCell.minX + 8, y: crossyCell.maxY - 4))
        #expect(hdDistance(corner, background) > 12, "고른 길건너 칸에 강조 바탕이 없다: \(corner) vs \(background)")
        for empty in [4, 5, 6] {
            #expect(hdInkCount(bitmap, in: cell(empty).insetBy(dx: 2, dy: 2), against: background) == 0, "비어야 할 \(empty + 1)째 자리에 무언가 그려졌다")
        }
        // 같이 하기 머리가 옛 자리(혼자 하기 넷 줄 시절과 같은 y)에 선다.
        let duelTitle = CGRect(x: layout.sidebarPadding, y: layout.sidebarDuelGroupRect.minY,
                               width: 80, height: layout.sidebarGroupTitleHeight)
        #expect(hdInkCount(bitmap, in: duelTitle, against: background) > 40, "같이 하기 머리가 제자리에 없다")
        // 짧은 이름이 칸 안에 줄지 않고 든다(`minimumScaleFactor` 가 조용히 줄이는 것을 그림으로는 못 본다 — 자연 폭으로 잰다).
        let room = layout.sidebarSoloCellWidth - 2 * MiniGameSidebarCell.horizontalPadding
        for kind in MiniGameKind.macCases {
            let renderer = ImageRenderer(content: MiniGameSidebarCell.titleText(kind).fixedSize())
            renderer.scale = 2
            let width = try #require(renderer.nsImage).size.width
            #expect(width <= room, "'\(kind.shortTitle)' 이 \(width)pt 라 \(room)pt 칸에서 줄어든다")
        }
    }
}

// MARK: - E 그림 증거

private func hdSnapshotDirectory() -> URL {
    let base = ProcessInfo.processInfo.environment["CHECK_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots", isDirectory: true)
    return base.appendingPathComponent("hill/render", isDirectory: true)
}

private func hdSave(_ bitmap: NSBitmapImageRep, name: String) {
    let dir = hdSnapshotDirectory()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

private struct HDPixel: CustomStringConvertible {
    let r: Int, g: Int, b: Int
    var description: String { "(\(r),\(g),\(b))" }
}

/// pt 좌표(2배 그림)의 한 점 색.
private func hdColor(_ bitmap: NSBitmapImageRep, _ point: CGPoint) -> HDPixel {
    let x = min(max(Int(point.x * 2), 0), bitmap.pixelsWide - 1)
    let y = min(max(Int(point.y * 2), 0), bitmap.pixelsHigh - 1)
    let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .black
    return HDPixel(r: Int(color.redComponent * 255), g: Int(color.greenComponent * 255), b: Int(color.blueComponent * 255))
}

private func hdDistance(_ a: HDPixel, _ b: HDPixel) -> Int {
    max(abs(a.r - b.r), abs(a.g - b.g), abs(a.b - b.b))
}

/// 사각형(pt) 안에서 바탕과 채널 차가 24 넘는 픽셀 수(2배 그림 픽셀).
private func hdInkCount(_ bitmap: NSBitmapImageRep, in rect: CGRect, against background: HDPixel) -> Int {
    var count = 0
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2) - 1)
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(bitmap.pixelsHigh - 1, Int(rect.maxY * 2) - 1)
    guard x0 <= x1, y0 <= y1 else { return 0 }
    for y in y0...y1 {
        for x in x0...x1 {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            let p = HDPixel(r: Int(color.redComponent * 255), g: Int(color.greenComponent * 255), b: Int(color.blueComponent * 255))
            if hdDistance(p, background) > 24 { count += 1 }
        }
    }
    return count
}

/// 사각형(pt) 안에서 `target` 과 채널 차 `tolerance` 이하인 픽셀 수.
private func hdMatchCount(_ bitmap: NSBitmapImageRep, in rect: CGRect, target: HDPixel, tolerance: Int) -> Int {
    var count = 0
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2) - 1)
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(bitmap.pixelsHigh - 1, Int(rect.maxY * 2) - 1)
    guard x0 <= x1, y0 <= y1 else { return 0 }
    for y in y0...y1 {
        for x in x0...x1 {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            let p = HDPixel(r: Int(color.redComponent * 255), g: Int(color.greenComponent * 255), b: Int(color.blueComponent * 255))
            if hdDistance(p, target) <= tolerance { count += 1 }
        }
    }
    return count
}

/// 단순한 운전 로봇(그림 증거용 — 손맛 시험이 아니다): 땅에서는 앞이 35° 넘게 들리면 떼고, 공중에서는 기울기를 바로 세운다.
private func hdRobotStep(_ game: inout HillGame) {
    var a = game.car.a
    if a >= HillFixed.turn / 2 { a -= HillFixed.turn }
    let degrees = Double(a) * 360 / Double(HillFixed.turn)
    if game.car.airborne {
        if degrees > 12 { game.setControls(gas: false, brake: true) }
        else if degrees < -12 { game.setControls(gas: true, brake: false) }
        else { game.setControls(gas: false, brake: false) }
    } else {
        game.setControls(gas: degrees < 35, brake: false)
    }
    game.step()
}

@MainActor
private func hdCanvasBitmap(_ game: HillGame, best: Int, name: String, pop: HillCoffeePop? = nil) throws -> NSBitmapImageRep {
    let size = MiniGameWindowLayout.canvasSize
    let view = HillGameView(host: .inert(bestScore: best), input: MiniGameInput(), initialGame: game, coffeePop: pop)
        .frame(width: size.width, height: size.height)
        .background(CheckTheme.background)
    // 굳힌 장만 쓴다 — 첫 두 장은 다른 경로로 구워진다(CheckRenderSettle 머리 주석 · imagerenderer-first-two-renders-differ).
    let image = try #require(CheckRenderSettle.nsImage(view, scale: 2), "\(name) 를 못 구웠다")
    let bitmap = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
    hdSave(bitmap, name: name)
    return bitmap
}

private func hdCGImage(_ bitmap: NSBitmapImageRep) throws -> CGImage {
    try #require(bitmap.cgImage)
}

@MainActor
@Suite("아잉 언덕 드라이브 — 그림 증거(ImageRenderer)", .serialized)
struct V04xxHillDriveRenderTests {
    @Test("증거: 시작 · 달리는 중(밤 · 가파른 언덕) · 넘어짐(앗!) · 결과(최고/새 기록) — 판마다 그림이 다르고 차 · 커피 막대가 그려진다")
    func canvasStates() throws {
        defer { MiniGameSpaceKey.remove() }
        let size = MiniGameWindowLayout.canvasSize
        let projection = MiniGameProjection(container: size)

        // ① 시작 카드.
        let ready = HillGame(seed: hdCourseSeed)
        let start = try hdCanvasBitmap(ready, best: 2_410, name: "start")
        #expect(start.pixelsWide == Int(size.width) * 2 && start.pixelsHigh == Int(size.height) * 2)

        // ② 달리는 중 — 로봇으로 시안과 같은 밤 무대 1,990 m 언저리까지 간다. 넘어지면 가속만 판의 30초로 바꿔 찍는다.
        var running = HillGame(seed: hdCourseSeed)
        running.setControls(gas: true, brake: false)   // 시작 전 → 달림(첫 페달이 출발이다)
        var lastCoffee: HillCoffeePop?
        var seq = running.eventCount
        var steps = 0
        // 가는 길에 표지 셋을 찍는다: 컵이 바로 앞(2 m) · 막 주운 "커피 가득!" · 500 m 큰 깃발 바로 앞.
        var cupShot: HillGame?
        var popShot: (game: HillGame, pop: HillCoffeePop)?
        var flagShot: HillGame?
        // 밤 무대 한가운데(1,700 m — 1,600~1,630 섞기가 끝난 뒤) · 커피 경고(빨강 깜박임) 한 장.
        var nightShot: HillGame?
        var lowFuelShot: HillGame?
        while running.phase == .running, running.score < 1_990, steps < 200_000 {
            hdRobotStep(&running)
            steps += 1
            for event in running.events(after: seq) {
                if case .coffee = event.kind { lastCoffee = HillCoffeePop(serial: event.seq, tick: event.tick) }
                seq = event.seq
            }
            if cupShot == nil, running.score > 300, running.metersToNextCoffee == 2 { cupShot = running }
            if popShot == nil, let pop = lastCoffee, running.tick - pop.tick == 30 { popShot = (running, pop) }
            if flagShot == nil, running.score == 1_497 { flagShot = running }
            if nightShot == nil, running.score >= 1_700 { nightShot = running }
            if lowFuelShot == nil, running.score > 1_000, running.isFuelLow, running.tick % 60 == 0 { lowFuelShot = running }
        }
        if let lowFuelShot { _ = try hdCanvasBitmap(lowFuelShot, best: 1_985, name: "fuel-low") }
        if let cupShot {
            // 내 최고를 컵 바로 뒤에 두어 깃발도 같이 찍힌다.
            _ = try hdCanvasBitmap(cupShot, best: cupShot.score + 4, name: "cup-and-best-flag")
        }
        if let popShot { _ = try hdCanvasBitmap(popShot.game, best: 1_985, name: "coffee-pop", pop: popShot.pop) }
        if let flagShot { _ = try hdCanvasBitmap(flagShot, best: 1_985, name: "flag-500") }
        #expect(cupShot != nil && popShot != nil, "로봇이 컵 하나도 못 지났다 — 표지 그림 증거가 없다")
        print("[언덕 로봇] \(running.score) m · \(steps)걸음 · 단계 \(running.stage) · 끝 \(String(describing: running.endReason))")
        if let nightShot {
            running = nightShot
            lastCoffee = nil
        } else if running.phase != .running {
            // 로봇이 넘어졌으면 그 판의 넘어지기 직전 자세는 못 찍는다 — 가속만 판의 중간(30초)으로 바꾼다.
            running = HillGame(seed: hdCourseSeed)
            running.setControls(gas: true, brake: false)
            for _ in 0..<(30 * 120) { running.step() }
            lastCoffee = nil
        }
        // 팝은 막 주운 순간만 그린다(엔진 걸음이 팝 걸음에서 96 안).
        let pop = lastCoffee.flatMap { running.tick - $0.tick < HillOverlay.coffeePopTicks ? $0 : nil }
        let mid = try hdCanvasBitmap(running, best: 1_985, name: "running", pop: pop)

        // 차체 연보라(#C9B8FF 언저리)가 차 자리에 있다 — 카메라 고정점(146, 157) 둘레.
        let carArea = projection.rect(CGRect(x: 96, y: 107, width: 100, height: 100))
        let lavender = HDPixel(r: 0xD0, g: 0xC0, b: 0xFF)
        #expect(hdMatchCount(mid, in: carArea, target: lavender, tolerance: 40) > 200, "차체(연보라)가 차 자리에 없다")
        // 커피 막대 판(논리 10,10,118×24)에 막대 색(민트 또는 경고 빨강)이 있다.
        let bar = projection.rect(CGRect(x: 36, y: 18, width: 80, height: 8))
        let mint = hdMatchCount(mid, in: bar, target: HDPixel(r: 0x8A, g: 0xF0, b: 0xBF), tolerance: 40)
        let red = hdMatchCount(mid, in: bar, target: HDPixel(r: 0xFF, g: 0x73, b: 0x75), tolerance: 50)
        #expect(mint + red > 30, "커피 막대가 안 그려졌다(민트 \(mint) · 빨강 \(red))")

        // ③ 넘어짐 — 가속만으로 뒤집혀 끝 연출(over) 중: "앗!" 말풍선.
        var crash = HillGame(seed: hdCourseSeed)
        crash.setControls(gas: true, brake: false)
        while crash.phase == .running { crash.step() }
        for _ in 0..<40 { crash.step() }
        #expect(HillDrawing.endBubbleText(crash) == "앗!")
        let crashed = try hdCanvasBitmap(crash, best: 2_410, name: "crash")

        // ④ 결과 — 최고 2,410 m 아래로 끝난 판(부제 "최고 2,410 m") · 최고를 넘은 판(부제 "새 기록!").
        var over = crash
        while over.phase != .result { over.step() }
        let result = try hdCanvasBitmap(over, best: 2_410, name: "result")
        let record = try hdCanvasBitmap(over, best: max(0, over.score - 1), name: "result-new-record")
        print("[언덕 결과] \(MiniGameKind.hill.scoreText(over.score)) · \(HillOverlay.resultSubtitle(score: over.score, best: 2_410))")

        // 판마다 그림이 다르다(같다면 상태가 그림에 안 닿는다).
        let images = try [("start", start), ("running", mid), ("crash", crashed), ("result", result)].map { ($0.0, try hdCGImage($0.1)) }
        for i in 0..<images.count {
            for j in (i + 1)..<images.count {
                let diff = try #require(CheckRenderDiff(images[i].1, images[j].1))
                #expect(diff.looksDifferent, "\(images[i].0) 와 \(images[j].0) 가 같아 보인다: \(diff)")
            }
        }
        // 결과 카드 부제만 다른 두 장 — 카드 자리에서만 갈린다.
        let subtitleDiff = try #require(CheckRenderDiff(try hdCGImage(result), try hdCGImage(record)))
        #expect(subtitleDiff.looksDifferent, "'새 기록!' 과 '최고 N m' 이 같은 그림이다: \(subtitleDiff)")
    }

    @Test("같은 판 · 같은 입력이면 같은 그림(굳힌 장끼리) — 그림이 시계 · 난수에 안 기댄다")
    func sameInputSameImage() throws {
        defer { MiniGameSpaceKey.remove() }
        var game = HillGame(seed: hdCourseSeed)
        game.setControls(gas: true, brake: false)
        for _ in 0..<(12 * 120) { game.step() }
        let a = try hdCanvasBitmap(game, best: 0, name: "same-a")
        let b = try hdCanvasBitmap(game, best: 0, name: "same-b")
        let diff = try #require(CheckRenderDiff(try hdCGImage(a), try hdCGImage(b)))
        #expect(diff.looksSame, "같은 판인데 그림이 다르다: \(diff)")
        // ★ 기준선이 다르다: 한 걸음 뒤의 판은 다른 그림이다(같은 입력이라 영원히 초록인 비교가 아니다).
        var later = game
        for _ in 0..<60 { later.step() }
        let c = try hdCanvasBitmap(later, best: 0, name: "same-c")
        let moved = try #require(CheckRenderDiff(try hdCGImage(a), try hdCGImage(c)))
        #expect(moved.looksDifferent, "0.5초 뒤 판이 같은 그림이다 — 그림이 판을 안 따라간다: \(moved)")
    }

    @Test("순위 행: 종류가 그림의 점수 글자까지 간다('m' 과 '점' 이 다른 그림) · 만점 '10,000 m' 가 점수 칸(66pt)에 줄지 않고 든다")
    func rankRowDrawsTheUnit() throws {
        defer { MiniGameSpaceKey.remove() }
        let entry = MiniGameBoardEntry(userID: "u1", name: "지윤", avatarURL: nil, bestScore: 2_871,
                                       bestAt: Date(timeIntervalSince1970: 1_788_800_000), plays: 3)
        func row(_ kind: MiniGameKind?) throws -> CGImage {
            let view = MiniGameRankRow(rank: 1, entry: entry, kind: kind)
                .frame(width: 314, height: MiniGameWindowLayout.rowHeight)
                .background(CheckTheme.background)
            let image = try #require(CheckRenderSettle.nsImage(view, scale: 2))
            return try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        }
        let hill = try row(.hill)
        let hillAgain = try row(.hill)
        let old = try row(nil)
        // 기준선부터: 같은 행은 같은 그림이다(아래 '다르다' 가 렌더 흔들림이 아니라 글자 차이임을 보증한다).
        #expect(try #require(CheckRenderDiff(hill, hillAgain)).looksSame)
        #expect(try #require(CheckRenderDiff(hill, old)).looksDifferent, "종류를 넘겨도 순위 행 점수 글자가 그대로다('2871점')")
        // 만점 글자의 자연 폭이 점수 칸 안이다(`minimumScaleFactor` 가 조용히 줄이는 것은 그림으로 못 본다).
        let label = Text(MiniGameRankRow.scoreLabel(10_000, kind: .hill)).font(.caption.weight(.bold)).monospacedDigit().fixedSize()
        let renderer = ImageRenderer(content: label)
        renderer.scale = 2
        let width = try #require(renderer.nsImage).size.width
        #expect(width <= MiniGameRankRow.scoreWidth, "'10,000 m' 이 \(width)pt 라 \(MiniGameRankRow.scoreWidth)pt 칸에서 줄어든다")
    }

    @Test("창 전체: 언덕을 고른 미니게임 창 — 사이드바 격자 · 머리 줄 'm' · 순위 'm' · 어제 1등 'm'")
    func windowWithHillSelected() throws {
        defer { MiniGameSpaceKey.remove() }
        let store = hdWindowStore()
        let size = MiniGameWindowLayout.contentSize
        let view = CheckMiniGameWindowView(store: store, clipsOverflowInsteadOfScroll: true)
            .background(CheckTheme.background)
        let image = try #require(CheckRenderSettle.nsImage(view, scale: 2))
        let bitmap = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        hdSave(bitmap, name: "window")
        #expect(bitmap.pixelsWide == Int(size.width) * 2 && bitmap.pixelsHigh == Int(size.height) * 2)
        #expect(store.miniGameKind == .hill)
    }
}

private let hdMe = "00000000-0000-0000-0000-000000000002"

@MainActor
private func hdWindowStore(function: String = #function) -> WorkTimerStore {
    let home = CheckTestScratch.directory("hill-token", function: function)
    let tokens = TokenUsageStore(defaults: CheckTestScratch.defaults("hill-token", function: function),
                                 homeDirectory: home.appendingPathComponent("home", isDirectory: true),
                                 cacheURL: home.appendingPathComponent("cache.json", isDirectory: false))
    let store = WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
                               defaults: CheckTestScratch.defaults("hill-store", function: function),
                               tokenUsage: tokens)
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    store.isMenuPresented = true
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: hdMe)
    store.displayNow = now
    store.teamMembers = (0..<8).map { i in
        TeamMemberStatus(id: "aaaaaaaa-0000-0000-0000-\(String(format: "%012d", i))", name: "멤버\(i)", status: .offWork,
                         updatedAt: nil, currentSessionStartedAt: nil, weeklyDurationSeconds: 3_600)
    }
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamName = "아잉팀"
    store.isMiniGamePanelVisible = true
    store.miniGameKind = .hill
    store.raiseMiniGameBest(.hill, to: 1_985)
    let rows: [(String, String, Int)] = [("u1", "지윤", 2_871), ("u2", "민서", 2_410), (hdMe, "콩떡", 1_985), ("u4", "하준", 1_560),
                                         ("u5", "도윤", 1_322), ("u6", "서아", 1_048), ("u7", "예준", 911), ("u8", "수아", 760)]
    store.miniGameBoard = rows.enumerated().map { index, row in
        MiniGameBoardEntry(userID: row.0, name: row.1, avatarURL: nil, bestScore: row.2,
                           bestAt: Date(timeIntervalSince1970: 1_788_800_000 + Double(index) * 60), plays: index + 1)
    }
    store.miniGameBoardLoaded = true
    store.miniGameYesterdayWinner = MiniGameWinner(day: "2026-12-05", userID: "u9", name: "하린", avatarURL: nil, score: 3_402, awarded: true)
    return store
}
