import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.7 — 업데이트 뒤 근무 이어 가기 · 게임 끄고 켜기 스위치 · 윷 · 줄 새 화면(문은 닫힌 채))
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.6.1 → 여기).
// 대표 #d_0Ftw10P3xmMe(이어 가기 + 스위치 한 판) · #d_N3SndJHjKRhW(윷 · 줄 새 화면, 문 닫힘) · #d_1F9DLPoeLLvH "이 화면으로 오늘 바로 내기"
// (업데이트 안내 두 줄도 그 카드 글 그대로).
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.v0407VersionAndChangelog\('
@Test("버전 0.4.7 / 151 · CHANGELOG 0.4.7 이 맨 위(대표가 본 두 줄 · 배너 폭 안 · 내부 어휘 없음 · 닫힌 윷 · 줄 안 적음)")
func v0407VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.7</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>151</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.7\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 근무 중에 업데이트해도 근무가 끊기지 않고 이어져요", "- 쉬는 중인 게임은 목록에서 잠시 빠져요"], "항목 \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0407] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "산타", "선물", "순록", "윷", "줄다리기"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘 · 닫힌 게임('\(banned)')이 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.7\n"), "0.4.7 이 맨 위 섹션이 아니다")
}
