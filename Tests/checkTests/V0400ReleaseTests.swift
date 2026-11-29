import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.0 — 그룹 개편 맥 큰 판 · 1:1 대결 묶음 · 근무 5분 이어 가기 · 순록 아잉이 근무 미션 · 1:1 테트리스 고침)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.3.88 → 여기).
// 대표 결정: 판 구성 · 때 #d_qJP4yhLCGl1k "켜는 날 전날(11/30) 밤에 내보내기" · 0.3.89 합침 #d_ZLwg7o1S3ufN "넷 모두 추천대로" ·
//   5분 이어 가기 #d_OQQIDcSTtqLp "넣기 — 끊긴 시간(최대 5분)도 근무로" · 순록 #d_NIXcpCrxw7xF · #d_1e2E9rCGnSpS · 테트리스 #d_867aUHLXBI4Q.
// 판 번호 142 는 서버 계약이 새 판 기준으로 잡은 값이다(server-contract §0-3 `x-aing-client: macos/142` · push kind 문 142).
// 켜는 날(12-01 07시) 전에는 서버가 legacy 라 그룹 화면이 숨는다 — 서버가 group 으로 바뀌면 앱을 다시 내지 않아도 열린다(아래 단언).
// 산타 숨김 게이트(V0387ReleaseTests.v0387SantaShipsHidden)는 12-21 지급 전까지 그대로 산다 — 업데이트 안내에 산타를 적지 않는다.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v0400VersionAndChangelog|v0400GroupScreensWaitForServer|v0388VersionAndChangelog|v0387SantaShipsHidden)\('
@Test("버전 0.4.0 / 142 · CHANGELOG 0.4.0 가 맨 위(서너 줄 · 배너 폭 안 · 내부 어휘 없음 · 산타는 안 적음)")
func v0400VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.0</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>142</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.0\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    // 배너는 앞의 4줄까지 띄운다(CHANGELOG 머리말).
    #expect((3...4).contains(items.count), "항목 \(items) — 그룹 · 5분 이어 가기 · 순록 · 테트리스")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0400] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "work_sessions"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘('\(banned)')가 있다")
    }
    #expect(items.contains { $0.contains("그룹") && $0.contains("12월 1일") }, "그룹 줄이 없다")
    #expect(items.contains { $0.contains("5분") }, "5분 이어 가기 줄이 없다")
    #expect(items.contains { $0.contains("순록 아잉이") && $0.contains("12/14") }, "순록 미션 줄이 없다")
    #expect(items.contains { $0.contains("테트리스") }, "테트리스 고침 줄이 없다")
    // 순록 미션은 알려도 되지만 산타(12-21 깜짝 선물)는 아니다.
    for secret in ["산타", "선물"] {
        #expect(!section.contains(secret), "깜짝 선물(산타)을 업데이트 안내에 적었다('\(secret)')")
    }
    #expect(changelog.range(of: "## 0.4.0")!.lowerBound < changelog.range(of: "## 0.3.88")!.lowerBound,
            "0.4.0 가 맨 위 섹션이 아니다(릴리스 스크립트가 맨 위 버전을 쓴다)")
}

@Test("릴리스 게이트: 켜는 날 전(서버 legacy · 답 없음)에는 그룹 화면 · 대화방 · 소셜 로그인 · 사람 키 근무가 모두 닫혀 있다")
func v0400GroupScreensWaitForServer() {
    // 11-30 밤 ~ 12-01 07시: 서버는 legacy 다. 첫 답 전(nil)도 legacy 로 본다 — 숨김이 기본값이다.
    for gates in [GroupGates.legacy, GroupGates(bootstrap: nil), GroupGates(bootstrap: .legacyFallback)] {
        #expect(!gates.isGroupMode)
        #expect(!gates.groupsUI, "켜는 날 전에 그룹 화면이 열린다")
        #expect(!gates.teamChat)
        #expect(!gates.socialLogin)
        #expect(!gates.stakeFree)
        #expect(!gates.personWorkKeys, "켜는 날 전 서버에 사람 키로 근무를 쓰면 끊긴다(계약 ◇41)")
        #expect(!gates.avatarFolder)
    }
}
