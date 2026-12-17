import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.8 — 맥 화면 셋째 판: 상점 소모품 · 울트라 여러 장 · 미션 › · 처음 켜기 · 배너 ··· 두 줄 · 덜어 내기)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.7 → 여기).
// 대표 #d_qA06igoyKrQe "이 화면대로, 0.4.7이 하루 문제없으면 내일(12-18) 0.4.8로 내기".
// 업데이트 안내 세 줄은 대표 #d_1YGCEmjLnbcw "이 세 줄 그대로 쓰기" — 글을 바꾸려면 대표 확인부터.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.v0408VersionAndChangelog\('
@Test("버전 0.4.8 / 152 · CHANGELOG 0.4.8 이 맨 위(세 줄 · 배너 폭 안 · 내부 어휘 없음)")
func v0408VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.8</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>152</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.8\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 상점 · 미션 · 처음 화면을 더 보기 쉽게 다듬었어요",
                      "- 미션 옆 ›를 누르면 바로 그 일을 하러 가요",
                      "- 울트라를 여러 장 한 번에 살 수 있어요"], "항목 \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0408] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "산타", "선물", "순록", "윷", "줄다리기"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘 · 닫힌 게임('\(banned)')이 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.8\n"), "0.4.8 이 맨 위 섹션이 아니다")
}
