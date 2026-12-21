import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.11 — 산타 보스전(미션 줄 · 게임 창 · 스위치 santa_boss · 상점 번호 15) — 대표 #d_QmJ1jLpaIHAt "맥은 산타만 담아 오늘 내기")
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.10 → 여기).
// 업데이트 안내 두 줄은 대표 확인 전 초안이다 — 대표 답이 오면 이 시험과 CHANGELOG 를 같이 고친다.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\\.v0411VersionAndChangelog\\('
@Test("버전 0.4.11 / 155 · CHANGELOG 0.4.11 이 맨 위(두 줄 · 배너 폭 안 · 내부 어휘 없음)")
func v0411VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.11</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>155</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.11\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 크리스마스 산타 보스전이 열렸어요",
                      "- 산타를 잡으면 내 캐릭터가 돼요"], "항목 \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0411] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "웹뷰", "html", "santa"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘('\(banned)')가 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.11\n"), "0.4.11 이 맨 위 섹션이 아니다")
}
