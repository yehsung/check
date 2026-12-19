import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.9 — 뽑기 · 선물 팝오버 안 화면 · 탱크 1:1(문 닫힘) · 윷 · 줄 다시 엶 · 자랑하기 · 근무 구간 · 30분 잇기 · 빈 고리 · 답장하기(스위치 꺼짐) 등)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.8 → 여기).
// 대표 #d_SeXnB1Pz62z2 "이 화면대로, 답장하기까지 넣어 오늘 0.4.9 내기". 업데이트 안내 세 줄은 대표 확인 카드의 글 그대로 — 글을 바꾸려면 대표 확인부터.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\\.v0409VersionAndChangelog\\('
@Test("버전 0.4.9 / 153 · CHANGELOG 0.4.9 가 맨 위(세 줄 · 배너 폭 안 · 내부 어휘 없음 · 아직 닫힌 게임 안 적음)")
func v0409VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.9</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>153</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.9\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 뽑기 창을 닫으면 보던 화면으로 돌아와요",
                      "- 저절로 끝난 근무도 30분 안에 시작하면 이어져요",
                      "- 내 기록에서 날짜를 누르면 그날 근무 시간이 보여요"], "항목 \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0409] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    // 탱크 1:1 은 서버 문이 닫힌 채 나가고, 답장하기는 스위치가 꺼진 채 나간다 — 안내에 적지 않는다.
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "산타", "순록", "탱크", "답장"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘 · 아직 닫힌 것('\(banned)')이 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.9\n"), "0.4.9 가 맨 위 섹션이 아니다")
}
