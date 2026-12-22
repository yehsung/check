import AuthenticationServices
import Foundation
import ObjectiveC
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.11 · 종합 검토 12-22 ALERT-mac-login〕 구글 · 애플 로그인 창(로그인 · 가입 · 계정 삭제 다시 확인이 함께 쓰는 `WebAuthSessionPresenter`)의
// **진짜 완료 처리기**를 메인 밖에서 부른다. 맥의 시스템은 이 처리기를 받은 자리(메인 아님)에서 바로 부른다 — 처리기가 메인 격리로 추론되면
// 들머리의 실행 자리 검사에 걸려 앱이 통째로 꺼진다(고침: `@Sendable`).
//  · 창은 안 뜬다: `ASWebAuthenticationSession` 의 init 은 그대로 부르되 넘어온 처리기를 붙잡고, start · cancel 은 아무것도 안 한다.
//  · 꺼짐이 시험 전체를 죽이지 않게, 그리고 바꿔 끼운 것이 다른 시험에 새지 않게 **따로 띄운 프로세스**(exit test)에서 돈다.
@Suite struct WebAuthSessionOffMainTests {
    @Test("창 닫기: 처리기가 메인 밖에서 불려도 안 꺼지고 취소로 끝난다")
    func closingTheWindowOffMain() async {
        await #expect(processExitsWith: .success) {
            await SystemLoginWindow.expect(callback: nil, error: ASWebAuthenticationSessionError(.canceledLogin)) { result in
                guard case .failure(let error) = result else { return false }
                return error is CancellationError
            }
        }
    }

    @Test("마치기: 처리기가 메인 밖에서 불려도 안 꺼지고 콜백 주소를 돌려준다")
    func finishingLoginOffMain() async {
        await #expect(processExitsWith: .success) {
            let callback = URL(string: "aingcheck://login?code=abc")!
            await SystemLoginWindow.expect(callback: callback, error: nil) { result in
                guard case .success(let url) = result else { return false }
                return url == callback
            }
        }
    }

    @Test("오류: 처리기가 메인 밖에서 불려도 안 꺼지고 그 오류로 끝난다")
    func failingLoginOffMain() async {
        await #expect(processExitsWith: .success) {
            await SystemLoginWindow.expect(callback: nil, error: URLError(.notConnectedToInternet)) { result in
                guard case .failure(let error) = result else { return false }
                return (error as? URLError)?.code == .notConnectedToInternet
            }
        }
    }
}

/// 시스템 로그인 창 대신 — 따로 띄운 시험 프로세스 안에서만 쓴다(되돌리지 않는다).
private enum SystemLoginWindow {
    typealias Handler = @convention(block) (NSURL?, NSError?) -> Void
    typealias Initializer = @convention(c) (UnsafeMutableRawPointer, Selector, NSURL, NSString?, @escaping Handler) -> UnsafeMutableRawPointer?

    nonisolated(unsafe) static var originalInit: Initializer?
    nonisolated(unsafe) static var captured: Handler?

    static func install() {
        let type: AnyClass = ASWebAuthenticationSession.self
        let initializer = class_getInstanceMethod(type, NSSelectorFromString("initWithURL:callbackURLScheme:completionHandler:"))!
        originalInit = unsafeBitCast(method_getImplementation(initializer), to: Initializer.self)
        let capture: Initializer = { object, selector, url, scheme, handler in
            SystemLoginWindow.captured = handler
            return SystemLoginWindow.originalInit!(object, selector, url, scheme, handler)
        }
        method_setImplementation(initializer, unsafeBitCast(capture, to: IMP.self))
        let start: @convention(block) (AnyObject) -> Bool = { _ in true }
        method_setImplementation(class_getInstanceMethod(type, NSSelectorFromString("start"))!, imp_implementationWithBlock(start))
        let cancel: @convention(block) (AnyObject) -> Void = { _ in }
        method_setImplementation(class_getInstanceMethod(type, NSSelectorFromString("cancel"))!, imp_implementationWithBlock(cancel))
    }

    /// 진짜 `WebAuthSessionPresenter` 로 창을 열고, 시스템처럼 메인 밖에서 처리기를 부른 뒤 기다리던 쪽이 받은 답을 본다.
    /// 처리기가 안 붙잡히면(시스템 init 이름이 바뀜 등) 여기서 실패한다 — 아무것도 안 부르고 초록이 되지 않게.
    @MainActor
    static func expect(callback: URL?, error: (any Error)?, _ matches: (Result<URL, any Error>) -> Bool) async {
        install()
        let presenter = WebAuthSessionPresenter()
        let login = Task { @MainActor in
            try await presenter.authenticate(url: URL(string: "https://example.invalid/authorize")!,
                                             callbackScheme: "aingcheck", ephemeral: false)
        }
        while captured == nil, !Task.isCancelled { await Task.yield() }
        nonisolated(unsafe) let handler = captured!
        let nsURL = callback as NSURL?
        let nsError = error as NSError?
        DispatchQueue.global().async {
            precondition(!Thread.isMainThread)
            handler(nsURL, nsError)
        }
        let result = await login.result
        #expect(matches(result))
    }
}
