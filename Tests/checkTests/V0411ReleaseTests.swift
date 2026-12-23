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
@Test("CHANGELOG 0.4.11(두 줄 · 배너 폭 안 · 내부 어휘 없음) — 버전 고정 · 맨 위 단언은 0.4.12 게이트로")
func v0411VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    // 0.4.12 부터 버전 고정 · 맨 위 단언은 V0412ReleaseTests 가 든다(관행 — 0.4.11 섹션 글 단언만 남긴다).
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
}
