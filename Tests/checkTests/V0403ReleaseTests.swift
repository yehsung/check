import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.3 — 사람 프로필 카드 · 홈 사람 줄 · 지난 대화 저절로 받기 · 못 보낸 까닭 · 프로필 사진 올리기 고침 · 그룹 사진 보기)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.2 → 여기).
// 묶음 결재: 프로필 카드 #d_ORa7uVpFoKEK · #d_8dQ72Rrka7eq · 덧붙임 #d_BkiIxCt8zPeQ · 지난 대화 저절로 #d_omR2QnNVqnc0 ·
//   거절 까닭 #d_cheSRWSmuVmk · 사진 올리기 고침 #d_G2p8Dz9grPbf · 그룹 사진 보기 #d_Wdx0CTVbxgkL. 내는 때는 따로 결재 카드로 묻는다.
// 산타 숨김 게이트(V0387ReleaseTests.v0387SantaShipsHidden)는 12-21 지급 전까지 그대로 산다 — 업데이트 안내에 산타를 적지 않는다.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v0403VersionAndChangelog|v0402VersionAndChangelog|v0400VersionAndChangelog|v0387SantaShipsHidden)\('
@Test("버전 0.4.3 / 145 · CHANGELOG 0.4.3 가 맨 위(서너 줄 · 배너 폭 안 · 내부 어휘 없음 · 산타는 안 적음)")
func v0403VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.3</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>145</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.3\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    // 배너는 앞의 4줄까지 띄운다(CHANGELOG 머리말). 사용자가 느끼는 단위로 묶어 세 줄.
    #expect((3...4).contains(items.count), "항목 \(items) — 프로필 카드 / 지난 대화 · 못 보낸 까닭 / 그룹 사진 · 사진 올리기")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0403] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "team_chat", "avatar"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘('\(banned)')가 있다")
    }
    #expect(items.contains { $0.contains("프로필 카드") }, "프로필 카드 줄이 없다")
    #expect(items.contains { $0.contains("지난 대화") && $0.contains("까닭") }, "지난 대화 저절로 · 못 보낸 까닭 줄이 없다")
    #expect(items.contains { $0.contains("그룹 사진") && $0.contains("프로필 사진") }, "그룹 사진 · 프로필 사진 올리기 줄이 없다")
    for secret in ["산타", "선물"] {
        #expect(!section.contains(secret), "깜짝 선물(산타)을 업데이트 안내에 적었다('\(secret)')")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.3\n"), "0.4.3 가 맨 위 섹션이 아니다")
}
