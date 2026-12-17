import Foundation
import Testing

// 새 디자인(밤 유리 · 라벤더 — 대표 #d_4ipI2nzxoLHP · #d_UZXsEuAZkARC) 0단계: 강조가 라벤더가 되면 강조 칠 위 흰 글 · 기호는 어두운 판
// 1.78:1 로 안 읽힌다(TOKENS §6-1 '흰 글을 강조 위에 손으로 쓴 곳'). 칠 위 글은 `onAccentFill`(accentFill 위) · `onBadge`(badge · accent 위)다.
// 아이폰 뷰는 `#if os(iOS)` 라 맥 스위트가 렌더하지 못한다 — 소스로 잰다(주석을 걷은 코드).

/// 한 줄이 흰 글 · 기호를 칠하는가(`.foregroundStyle(.white)` · `Color.white` 그대로 — 반투명 흰 `.white.opacity` 는 그림 위 표식이라 뺀다).
private func paintsWhite(_ line: String) -> Bool {
    let compact = line.filter { !$0.isWhitespace }
    return compact.contains(".foregroundStyle(.white)") || compact.contains(".foregroundStyle(Color.white)")
        || compact.contains(".foregroundColor(.white)") || compact.contains(".foregroundColor(Color.white)")
}

/// 한 줄이 강조 칠을 까는가(바탕 · 채움에 accent · accentFill · badge).
private func laysAccent(_ line: String) -> Bool {
    let compact = line.filter { !$0.isWhitespace }
    guard compact.contains(".fill(") || compact.contains(".background(") || compact.contains("with:.color(") else { return false }
    return ["MobileTheme.accent)", "MobileTheme.accent.", "MobileTheme.accentFill", "MobileTheme.badge"].contains { compact.contains($0) }
}

/// 흰 칠 줄에서 위아래 6줄 안에 강조 칠이 있는 자리(파일:줄).
private func whiteOnAccent(_ code: String, file: String) -> [String] {
    let lines = code.components(separatedBy: "\n")
    var hits: [String] = []
    for (i, line) in lines.enumerated() where paintsWhite(line) {
        let lo = max(0, i - 6), hi = min(lines.count - 1, i + 6)
        if lines[lo...hi].contains(where: laysAccent) { hits.append("\(file):\(i + 1)") }
    }
    return hits
}

@MainActor
@Suite("1.0.25 새 디자인 0단계 — 라벤더 칠 위 흰 글 없음")
struct V1025DesignInkOnAccentTests {
    @Test("아이폰 뷰 어디에도 강조 칠 위 흰 글 · 기호가 없다(기준선: 옛 꼴 견본은 잡힌다)")
    func noWhiteInkOnAccent() throws {
        // ★ 기준선 — 12-08 전 꼴(그룹 대화방 목록 안 읽은 수 · 미션 줄 타일)은 잡혀야 한다.
        let before = """
        Text("\\(row.unread)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.white)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(row.muted ? MobileTheme.label3 : MobileTheme.accentFill))
        Image(systemName: "checklist")
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(MobileTheme.accent))
        """
        #expect(whiteOnAccent(before, file: "견본").count == 2, "기준선: 옛 꼴 두 자리를 못 잡는다 — 탐지가 멀었다")

        let base = "Sources/CheckMobileKit"
        let files = try IntegrationContractTests.files(containing: [".white"], under: base)
        #expect(files.count > 20, "전제: 흰색을 쓰는 아이폰 파일을 못 읽었다(\(files.count))")
        var hits: [String] = []
        for file in files {
            hits += whiteOnAccent(try IntegrationContractTests.code(file), file: file)
        }
        #expect(hits.isEmpty, "강조 칠 위 흰 글 · 기호 — `onAccentFill`(accentFill 위) · `onBadge`(badge · accent 위)로: \(hits)")
    }
}
