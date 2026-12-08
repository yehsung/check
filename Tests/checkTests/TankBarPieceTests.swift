// 아잉 탱크 — 막대 벽(K) 조각 규칙 시험. 기준값 contract/golden/tank/bars.json 은 GoldenExportTank.barsDoc 이 내고,
// 파이썬 참조(.claude/minigames-1206/tank/bars-1208/gen_bars_golden.py — 지도 글자만 봄)와 같은지 대조했다. 안드로이드도 같은 파일로 잰다.
import Foundation
import Testing
@testable import CheckCore

@Suite("아잉 탱크 — 막대 벽 조각(끝 · 가운데 · 세로 돌림 · 거울)")
struct TankBarPieceTests {
    /// 골든 tank/bars(K1 꼴 — 생성기 GoldenExportTank.barsDoc). 칸 "bars" = "칸:조각 칸:조각 …".
    private struct Golden: Decodable {
        struct Case: Decodable { let id: String; let number: Int; let bars: String }
        let golden: String
        let cases: [Case]
    }

    private func golden() throws -> Golden {
        let url = CheckCoreSourceLayout.repoRoot.appendingPathComponent("contract/golden/tank/bars.json")
        return try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    }

    @Test("20판 막대 칸마다 조각 = 골든(맥 생성기 바이트 · 파이썬 참조와 같음)")
    func matchesGolden() throws {
        let g = try golden()
        #expect(g.golden == "tank/bars" && g.cases.count == TankStages.count)
        for def in TankStages.all {
            let layout = try #require(def.parse(), "판 \(def.number) 지도")
            let mine = layout.cells.indices.compactMap { c in TankBarRule.piece(cells: layout.cells, at: c).map { "\(c):\($0.code)" } }
            let want = try #require(g.cases.first { $0.id == "stage-\(def.number)" })
            #expect(want.number == def.number)
            #expect(mine.joined(separator: " ") == want.bars, "판 \(def.number) 막대 조각")
        }
    }

    @Test("지금 20판: 가로 67칸 · 세로 16칸 · 외톨이 없음 — 끝은 막대마다 둘")
    func counts() throws {
        var counts: [String: Int] = [:]
        for c in try golden().cases {
            for item in c.bars.split(separator: " ") { counts[String(item.split(separator: ":")[1]), default: 0] += 1 }
        }
        #expect(counts == ["end-h": 25, "end-h-flip": 25, "mid-h": 17, "end-v": 6, "end-v-flip": 6, "mid-v": 4])
        #expect(counts["single"] == nil)
    }

    private func cells(_ rows: [String]) -> [Int] {
        var out = [Int](repeating: 0, count: TankConst.cellCount)
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch == "K" { out[y * TankConst.cols + x] = 2 }
        }
        return out
    }

    @Test("가로 세 칸: 왼쪽 끝 그대로 · 가운데 · 오른쪽 끝 좌우 거울 — 이어지는 면만 넓힌다")
    func horizontalRun() throws {
        let c = cells(["", ".KKK"])
        let a = try #require(TankBarRule.piece(cells: c, at: 14)), b = try #require(TankBarRule.piece(cells: c, at: 15)),
            z = try #require(TankBarRule.piece(cells: c, at: 16))
        #expect([a.code, b.code, z.code] == ["end-h", "mid-h", "end-h-flip"])
        // 왼쪽 끝: 그림 오른쪽(잘린 면)만 이웃과 이어진다. 오른쪽 끝은 거울이라 그림 오른쪽이 화면 왼쪽 이웃과 이어진다.
        #expect(!a.joinsImageLeft && a.joinsImageRight)
        #expect(b.joinsImageLeft && b.joinsImageRight)
        #expect(!z.joinsImageLeft && z.joinsImageRight)
        #expect(TankBarRule.piece(cells: c, at: 13) == nil)
    }

    @Test("세로 두 칸: 위쪽 끝(시계 방향 90°) · 아래쪽 끝(상하 거울)")
    func verticalRun() throws {
        let c = cells(["", "..K", "..K"])
        let top = try #require(TankBarRule.piece(cells: c, at: 15)), bottom = try #require(TankBarRule.piece(cells: c, at: 28))
        #expect(top.code == "end-v" && bottom.code == "end-v-flip")
        // 돌린 그림의 왼쪽 = 화면 위. 위쪽 끝은 아래(그림 오른쪽)만, 아래쪽 끝은 거울이라 그림 오른쪽 = 화면 위가 이어진다.
        #expect(!top.joinsImageLeft && top.joinsImageRight)
        #expect(!bottom.joinsImageLeft && bottom.joinsImageRight)
    }

    @Test("외톨이 K 는 한 칸 블록 · 꺾인 칸은 가로로 본다 · 판 가장자리 밖은 이웃이 아니다")
    func edges() throws {
        #expect(TankBarRule.piece(cells: cells(["K"]), at: 0)?.code == "single")
        let corner = cells(["KK", "K."])
        #expect(TankBarRule.piece(cells: corner, at: 0)?.code == "end-h")
        #expect(TankBarRule.piece(cells: corner, at: 13)?.code == "end-v-flip")
        // 오른쪽 끝 칸(x = 12)과 다음 줄 첫 칸(x = 0)은 이웃이 아니다.
        let wrap = cells(["............K", "K"])
        #expect(TankBarRule.piece(cells: wrap, at: 12)?.code == "single")
        #expect(TankBarRule.piece(cells: wrap, at: 13)?.code == "single")
    }
}
