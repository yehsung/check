import Foundation
import Testing

/// 〔12-01 강제 종료 조사 · 대표 #d_MfFHz70FxB6l "연결하지 않고 코드로만 찾아 주세요"〕 방향 전환 실패 콜백의 격리.
///
/// `GamesRummyOrientationLock.apply` 는 `@MainActor` 다. 그 안에서 `UIWindowScene.requestGeometryUpdate(_:errorHandler:)` 에
/// 그냥 `{ error in … }` 을 넘기면, SDK 의 errorHandler 블록에 Sendable 표시가 없어 클로저가 메인 액터에 묶이고 Swift 6 이
/// 클로저 머리에 실행자 검사(`swift_task_isCurrentExecutor` → `dispatch_assert_queue`)를 넣는다.
/// SpringBoard 가 요청을 거절하면(앱이 막 앞에서 물러나는 중 — 콜드 실행 1~2초 안에 홈 · 앱 전환 · 잠금) UIKit 은 그 콜백을
/// BaseBoard 응답 큐(배경)에서 부른다 → 검사가 걸려 EXC_BREAKPOINT 로 앱이 죽는다. 요청은 실행 · 복귀마다 앱 루트 드라이버가 보내므로
/// 큐브를 안 하는 사람도 모두 해당한다(11-01 61d75d8c · 1.0.16 build 28 부터 실렸다 · wf1 `trigger-ios-orientation.md`).
/// `@Sendable` 클로저는 격리를 물려받지 않아 검사가 없다(어느 큐에서 불려도 로그만 남긴다).
///
/// iOS 뷰 코드는 `#if os(iOS)` 라 맥 스위트가 컴파일하지 않는다 — 그래서 소스 계약으로 잰다(주석은 걷어 내고 본다).
/// 컴파일 증거는 `ios/scripts/build-sim.sh` 가 따로 낸다(`@Sendable` 클로저가 메인 액터 상태를 만지면 Swift 6 이 빌드를 막는다).
@Suite("1.0.21 이후 — 방향 전환 실패 콜백은 메인 액터에 묶이지 않는다")
struct V1021OrientationIsolationTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    /// 폰 앱 · 위젯 확장에 실리는 소스 전부.
    static let phoneFolders = [
        "Sources/CheckMobileKit", "Sources/CheckCore", "Sources/CheckMobileShared", "Sources/CheckWidgetsKit", "ios/App", "ios/Widgets",
    ]

    /// `requestGeometryUpdate(` 부르는 자리 하나의 실패 콜백 모양.
    enum Handler: Equatable {
        /// 콜백을 넘기지 않는다(`errorHandler: nil` 또는 생략).
        case none
        /// 클로저 리터럴 — 여는 `{` 바로 뒤의 글자(공백 정리).
        case closure(head: String)
        /// 클로저 리터럴이 아닌 무엇(함수 이름 등) — 격리를 글자로 판정할 수 없다.
        case other(String)
    }

    @Test("큐브 방향 잠금: requestGeometryUpdate 의 실패 콜백이 @Sendable 이다 — 메인 액터에 묶이면 배경 큐 응답에 앱이 죽는다")
    func rummyOrientationErrorHandlerIsSendable() throws {
        let code = try Self.code("Sources/CheckMobileKit/Games/GamesRummyOrientation.swift")
        let handlers = Self.geometryHandlers(in: code)
        #expect(handlers.count == 1, "방향 잠금의 requestGeometryUpdate 호출이 \(handlers.count)곳이다 — 1곳이어야 한다(공허한 초록 방지)")
        for handler in handlers {
            guard case .closure(let head) = handler else {
                Issue.record("실패 콜백이 클로저 리터럴이 아니다(\(handler)) — 격리를 확인할 수 없다")
                continue
            }
            #expect(head.hasPrefix("@Sendable"),
                    "실패 콜백이 `{ @Sendable error in … }` 가 아니다(지금: `{ \(head.prefix(40))`) — @MainActor 문맥에서 만든 클로저는 메인 액터에 묶이고, SpringBoard 거절 답이 배경 큐에서 오면 dispatch_assert_queue 로 앱이 죽는다")
        }
    }

    @Test("폰 소스 전체: requestGeometryUpdate 를 부르는 모든 자리의 실패 콜백은 @Sendable 클로저이거나 없다")
    func everyGeometryRequestHandlerIsSendable() throws {
        var scanned = 0
        var sites = 0
        for folder in Self.phoneFolders {
            let base = Self.root.appendingPathComponent(folder)
            guard let enumerator = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                scanned += 1
                let code = stripComments(try String(contentsOf: url, encoding: .utf8))
                for handler in Self.geometryHandlers(in: code) {
                    sites += 1
                    switch handler {
                    case .none:
                        break
                    case .closure(let head):
                        #expect(head.hasPrefix("@Sendable"),
                                "\(folder)/…/\(url.lastPathComponent): requestGeometryUpdate 실패 콜백이 @Sendable 이 아니다 — UIKit 이 배경 큐에서 부르면 앱이 죽는다")
                    case .other(let text):
                        Issue.record("\(url.lastPathComponent): requestGeometryUpdate 실패 콜백이 클로저 리터럴이 아니다(\(text)) — `{ @Sendable error in … }` 로 넘겨라")
                    }
                }
            }
        }
        #expect(scanned >= 100, "훑은 파일이 \(scanned)개뿐이다 — 경로가 틀렸다(공허한 초록 방지)")
        #expect(sites >= 1, "requestGeometryUpdate 호출을 하나도 못 찾았다 — 찾는 글자가 틀렸다(공허한 초록 방지)")
    }

    @Test("판정기 자체: 옛 모양은 빨강 · 고친 모양 · nil · 이름표 붙은 콜백을 가른다")
    func parserSeparatesShapes() {
        let old = "scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in\n    logger.error(\"x\")\n}"
        let fixed = "scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { @Sendable error in\n    logger.error(\"x\")\n}"
        let labeled = "scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask), errorHandler: { @Sendable _ in })"
        let labeledOld = "scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask), errorHandler: { error in })"
        let none = "scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))\nlet x = 1"
        let nilHandler = "scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask), errorHandler: nil)"
        let named = "scene.requestGeometryUpdate(prefs, errorHandler: Self.log)"
        #expect(Self.geometryHandlers(in: old) == [.closure(head: "error in\n    logger.error(\"x\")\n}")])
        #expect(Self.isSendable(Self.geometryHandlers(in: old)) == false, "옛 모양(1.0.16~1.0.21)은 빨강이어야 한다")
        #expect(Self.isSendable(Self.geometryHandlers(in: fixed)) == true)
        #expect(Self.isSendable(Self.geometryHandlers(in: labeled)) == true)
        #expect(Self.isSendable(Self.geometryHandlers(in: labeledOld)) == false)
        #expect(Self.geometryHandlers(in: none) == [.none])
        #expect(Self.geometryHandlers(in: nilHandler) == [.none])
        #expect(Self.geometryHandlers(in: named) == [.other("Self.log")])
    }

    // MARK: - 도우미

    /// 호출 하나짜리 목록의 판정: 클로저면 @Sendable 인가, 아니면 nil.
    static func isSendable(_ handlers: [Handler]) -> Bool? {
        guard handlers.count == 1, case .closure(let head) = handlers[0] else { return nil }
        return head.hasPrefix("@Sendable")
    }

    static func code(_ relative: String) throws -> String {
        stripComments(try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8))
    }

    /// 주석을 걷어 낸 코드에서 `requestGeometryUpdate(` 호출마다 실패 콜백 모양을 돌려준다.
    /// 괄호 짝은 문자열 리터럴 안의 괄호를 세지 않는다. 콜백은 `errorHandler:` 이름표 인자이거나 닫는 괄호 뒤 꼬리 클로저다.
    static func geometryHandlers(in code: String) -> [Handler] {
        let chars = Array(code)
        let needle = Array("requestGeometryUpdate(")
        var result: [Handler] = []
        var i = 0
        while i + needle.count <= chars.count {
            guard Array(chars[i..<(i + needle.count)]) == needle else { i += 1; continue }
            let open = i + needle.count - 1
            var depth = 0, inString = false, escaped = false
            var close = open
            var j = open
            while j < chars.count {
                let c = chars[j]
                if inString {
                    if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { inString = false }
                } else if c == "\"" {
                    inString = true
                } else if c == "(" {
                    depth += 1
                } else if c == ")" {
                    depth -= 1
                    if depth == 0 { close = j; break }
                }
                j += 1
            }
            let arguments = String(chars[(open + 1)..<max(open + 1, close)])
            if let label = arguments.range(of: "errorHandler:") {
                let value = arguments[label.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if value.hasPrefix("nil") {
                    result.append(.none)
                } else if value.hasPrefix("{") {
                    result.append(.closure(head: String(String(value.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))))
                } else {
                    result.append(.other(value))
                }
            } else {
                let tail = String(chars[min(close + 1, chars.count)...]).drop(while: \.isWhitespace)
                if tail.hasPrefix("{") {
                    result.append(.closure(head: String(String(tail.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))))
                } else {
                    result.append(.none)
                }
            }
            i = close + 1
        }
        return result
    }
}
