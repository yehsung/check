import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.1 — 그룹 대화방을 나갈 때 앱이 꺼지던 문제 하나만)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.0 → 여기).
// 대표 결정 #d_gnRNxF6Pog8J "이 고침 하나만 담아 0.4.1을 오늘 바로 내기 (새 버전 알림만)" — 강제 업데이트(min_build)는 올리지 않는다.
// 고침 자체의 시험은 GroupChatCloseCrashTests(뒤로 · 다른 패널 · 허브 — 고치기 전 코드에서 Index out of range 로 죽던 길).
// 산타 숨김 게이트(V0387ReleaseTests.v0387SantaShipsHidden)는 12-21 지급 전까지 그대로 산다 — 업데이트 안내에 산타를 적지 않는다.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v0401VersionAndChangelog|v0400VersionAndChangelog|v0400GroupScreensWaitForServer|v0387SantaShipsHidden)\('
@Test("버전 0.4.1 / 143 · CHANGELOG 0.4.1 가 맨 위(한 줄 · 배너 폭 안 · 내부 어휘 없음 · 산타는 안 적음)")
func v0401VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.1</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>143</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.1\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items.count == 1, "항목 \(items) — 대화방 꺼짐 고침 한 줄")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0401] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "index", "크래시"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘('\(banned)')가 있다")
    }
    #expect(items.contains { $0.contains("대화방") && $0.contains("꺼지") }, "대화방 꺼짐 고침 줄이 없다")
    for secret in ["산타", "선물"] {
        #expect(!section.contains(secret), "깜짝 선물(산타)을 업데이트 안내에 적었다('\(secret)')")
    }
    #expect(changelog.range(of: "## 0.4.1")!.lowerBound < changelog.range(of: "## 0.4.0")!.lowerBound,
            "0.4.1 가 맨 위 섹션이 아니다(릴리스 스크립트가 맨 위 버전을 쓴다)")
}
