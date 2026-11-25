import Foundation

// 모든 PostgREST 요청 머리글 `x-aing-client: <platform>/<build>`(계약 §0-3 · §7-3 A 문지기 · 설계 §2-1).
// 켜는 날부터 문지기가 '머리글 없는 비브라우저 요청'을 기본으로 막는다 — 빠뜨린 요청(위젯·확장·백그라운드 포함)은 426 이다.
// 붙이는 곳은 `SupabaseWorkService.authorizedRequest` **한 곳**이다(SupabaseWorkHTTP.swift).

/// 서버 어휘의 플랫폼 이름(계약 §0-3 · `client_release(p_platform)` · `app_bootstrap(p_platform)`).
package enum ClientPlatform: String, Codable, Sendable, CaseIterable {
    case macos
    case ios
    case android

    /// 이 바이너리의 플랫폼. 안드로이드는 Kotlin 쪽이 'android' 를 직접 적는다.
    /// ⚠️ 폰 스토어 시험(CheckMobileKitTests)은 맥에서 돌아 여기가 `.macos` 다 — 폰 전용 호출은 플랫폼을 직접 넘긴다.
    package static var current: ClientPlatform {
        #if os(macOS)
        return .macos
        #else
        return .ios
        #endif
    }
}

/// `x-aing-client` 한 줄의 재료. 빌드를 모르면(개발 빌드·시험 호스트) **만들지 않는다**(nil → 머리글 안 실음) —
/// `AppVersionReport.fromInfoDictionary` 의 '모르면 침묵' 규칙과 같다. 아이폰 `MobileAppInfo` 의 '모르면 1' 은 여기 쓰지 않는다
/// (틀린 판 번호를 실으면 문지기가 멀쩡한 앱을 옛 판으로 막는다).
package struct AingClientIdentity: Equatable, Sendable {
    package static let headerName = "x-aing-client"

    package let platform: ClientPlatform
    package let build: Int
    /// CFBundleShortVersionString("0.4.0"). 머리글에는 싣지 않는다 — `app_bootstrap(p_version)` 에만 쓴다. 모르면 빈 글자.
    package let version: String

    package init(platform: ClientPlatform, build: Int, version: String = "") {
        self.platform = platform
        self.build = build
        self.version = version
    }

    package var headerValue: String { "\(platform.rawValue)/\(build)" }

    /// Info.plist 딕셔너리 → 정체. 빌드 판독은 `AppVersionReport.fromInfoDictionary` 를 그대로 쓴다(문자열·숫자 둘 다 · 0 이하 = 모름).
    /// 위젯 확장은 확장 자기 번들(CFBundleVersion = 앱과 같은 $(CURRENT_PROJECT_VERSION), ios/project.yml)을 읽는다.
    package static func from(info: [String: Any]?, platform: ClientPlatform = .current) -> AingClientIdentity? {
        guard let report = AppVersionReport.fromInfoDictionary(info) else { return nil }
        return AingClientIdentity(platform: platform, build: report.build, version: report.version)
    }

    /// 이 프로세스의 정체(앱 본체 · 위젯 확장 각자의 `Bundle.main`). 서비스 init 의 기본값이다.
    ///
    /// **시험 실행이면 nil**(머리글 안 실음). 시험 러너의 `Bundle.main` 은 앱이 아니라 xctest 도구라 엉뚱한 빌드 번호를
    /// 들고 있고, 그 값이 요청 골든(안드로이드가 맞추는 Swift 생성기의 requests.json)에 섞이면 판마다 골든이 흔들린다
    /// (check 개발 요청 11-26). 머리글을 재는 시험은 서비스에 정체를 **직접 주입**한다.
    package static func current(bundle: Bundle = .main) -> AingClientIdentity? {
        if bundle == .main, CheckPanelVisibility.isRunningTests { return nil }
        return from(info: bundle.infoDictionary)
    }

    /// 머리글을 실을 요청인가 — **projectURL 과 같은 호스트일 때만**(GitHub·AI 리밋 같은 남의 서버에는 판 번호를 보내지 않는다).
    package static func shouldAttach(to url: URL, projectURL: URL) -> Bool {
        guard let host = url.host?.lowercased(), let project = projectURL.host?.lowercased() else { return false }
        return host == project
    }
}
