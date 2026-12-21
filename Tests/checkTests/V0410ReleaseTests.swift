import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.10 — 혼자 언덕 묘기 코스(스위치 hill_stunt) · 토큰 캐시 접기 · 토큰 폴더 훑기(세션 배치만) · 옛 컴파일러 빌드 고침)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.9 → 여기).
// 업데이트 안내 두 줄은 대표 확인 카드 전 초안이다 — 대표 답이 오면 이 시험과 CHANGELOG 를 같이 고친다.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\\.v0410VersionAndChangelog\\('
@Test("버전 0.4.10 / 154 · CHANGELOG 0.4.10 이 맨 위(두 줄 · 배너 폭 안 · 내부 어휘 없음)")
func v0410VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.10</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>154</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.10\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 언덕 드라이브가 점프대 묘기 코스로 바뀌었어요",
                      "- 토큰 기록을 더 빠르고 가볍게 읽어요"], "항목 \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0410] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "캐시", "jsonl", "hill"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘('\(banned)')가 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.10\n"), "0.4.10 이 맨 위 섹션이 아니다")
}
