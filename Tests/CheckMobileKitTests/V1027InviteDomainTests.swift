import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.27 — 새 홈페이지 주소 aing-check.com 의 초대 링크도 앱으로 연다(대표 #d_LCBeItklxsfC).
/// 판정 표는 안드로이드 판 16(xplat/c-v16-next c41fe3154 `AingRoute.kt`)과 같다.
@Suite("1.0.27 초대 링크 새 주소 — aing-check.com · 옛 주소 그대로 · 안드로이드 판 16 과 같은 판정 표")
struct V1027InviteDomainTests {
    private func route(_ s: String) -> AingRoute? { AingRoute(url: URL(string: s)!) }

    @Test("받는다: 두 주소의 /g/<코드> · 대소문자 · 끝 / · 쿼리 · :443 무시")
    func accepts() {
        for s in [
            "https://aing-check.com/g/K7Q2M9XA",
            "https://aing-check.vercel.app/g/K7Q2M9XA",
            "https://AING-CHECK.COM/g/K7Q2M9XA",
            "https://aing-check.com/G/K7Q2M9XA",
            "https://aing-check.com/g/K7Q2M9XA/",
            "https://aing-check.com/g/K7Q2M9XA?utm=kakao",
            "https://aing-check.com:443/g/K7Q2M9XA",
            "https://aing-check.vercel.app:443/g/K7Q2M9XA",
        ] {
            #expect(route(s) == .groupInvite(code: "K7Q2M9XA"), "받아야 한다: \(s)")
        }
    }

    @Test("거절한다: http · www(308 만) · 꼬리 붙인 가짜 · 비슷한 이름 · 다른 포트 · 코드 없음 · 두 토막 · 다른 경로")
    func rejects() {
        for s in [
            "http://aing-check.com/g/K7Q2M9XA",
            "https://www.aing-check.com/g/K7Q2M9XA",
            "https://aing-check.com.evil.example/g/K7Q2M9XA",
            "https://evil-aing-check.com/g/K7Q2M9XA",
            "https://aing-check.co/g/K7Q2M9XA",
            "https://aing-check.com:8443/g/K7Q2M9XA",
            "https://aing-check.com/g",
            "https://aing-check.com/g/",
            "https://aing-check.com/g/K7Q2M9XA/extra",
            "https://aing-check.com/x/K7Q2M9XA",
            "https://aing-check.com/privacy",
        ] {
            #expect(route(s) == nil, "거절해야 한다: \(s)")
        }
    }

    @Test("받는 주소 표 = 연결 도메인(entitlements · project.yml) 두 줄 — www 는 없다")
    func hostsMatchAssociatedDomains() throws {
        #expect(AingRoute.inviteHosts == ["aing-check.vercel.app", "aing-check.com"])
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let ent = try String(contentsOf: root.appendingPathComponent("ios/App/AingCheck.entitlements"), encoding: .utf8)
        let yml = try String(contentsOf: root.appendingPathComponent("ios/project.yml"), encoding: .utf8)
        for host in AingRoute.inviteHosts {
            #expect(ent.contains("<string>applinks:\(host)</string>"), "entitlements 에 applinks:\(host) 가 없다")
            #expect(yml.contains("- applinks:\(host)"), "project.yml 에 applinks:\(host) 가 없다")
        }
        #expect(!ent.contains("applinks:www.") && !yml.contains("applinks:www."), "www 는 넣지 않는다(308 만 한다)")
    }
}
