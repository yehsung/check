// MARK: - 아잉 박치기 축구 — 상태 칸 표 하나(SPEC-v0.2 §5.8)
//
// 엔진 상태의 **모든 칸**을 이름 · 순서 · 종류 · 묶음으로 적은 표다. 지문 순서(§7.2) · Kotlin `LongArray` 묶기 ·
// 강제 되감기 시험(§7.3)이 모두 이 표를 읽는다(골든 `bump-soccer/state-fields`). 손으로 다시 적지 않는다.
// · `fp`      — 지문에 들어감(모든 판). 순서는 모의 `netsim.fingerprint` 32칸과 같다.
// · `fpCPU`   — 컴퓨터가 있는 판(연습 · 컴퓨터끼리)만 지문에 들어감: 난수 상태 · AI 셋 × 2 · hist 64 × 4.
// · `extra`   — 지문에 안 들어가지만 되감기 복사 · 묶기에는 들어가는 칸(자책골 수 · 마지막 골 · 마지막 걸음 사건).
//               그림용이다 — 걸음은 이 칸을 **읽지 않는다**(지문 칸이 같으면 미래도 같다. 시험 `extraFieldsNeverDriveTheFuture`).
// 판 설정(`rules` · `cpuLeft` · `cpuRight` · AI `rung`)은 판 동안 안 바뀌므로 칸이 아니다.
// 새 저장 칸을 더하고 이 표를 안 고치면 시험 `stateFieldTableCoversEveryStoredProperty` 가 빨개진다.

package struct BumpSoccerStateField: Sendable {
    package enum Group: String, Sendable {
        case fp
        case fpCPU
        case extra
    }

    package enum Kind: String, Sendable {
        /// 부호 있는 64비트 정수.
        case i64
        /// 0 / 1.
        case bool
        /// 열거 원시값(단계 문 · 끝 코드).
        case code
        /// 부호 없는 64비트(난수 상태 · 사건 비트) — 묶을 때는 같은 비트의 Int64.
        case u64
    }

    package let name: String
    package let group: Group
    package let kind: Kind
    package let read: @Sendable (BumpSoccerGame) -> Int64
    package let write: @Sendable (inout BumpSoccerGame, Int64) -> Void
}

extension BumpSoccerGame {
    /// 표 하나. 순서가 곧 지문 순서 · 묶음 순서다.
    package static let stateFields: [BumpSoccerStateField] = makeStateFields()

    /// 모든 칸 값을 표 순서로(Kotlin `LongArray` 묶기와 같은 순서).
    package func packedState() -> [Int64] { Self.stateFields.map { $0.read(self) } }

    /// 같은 판 설정의 `template` 위에 묶음 값을 되돌려 놓는다.
    package static func unpack(_ values: [Int64], into template: BumpSoccerGame) -> BumpSoccerGame {
        precondition(values.count == stateFields.count, "묶음 칸 수가 표와 다르다")
        var g = template
        for (f, v) in zip(stateFields, values) { f.write(&g, v) }
        return g
    }

    private static func makeStateFields() -> [BumpSoccerStateField] {
        typealias F = BumpSoccerStateField
        var t: [F] = []
        func i64(_ name: String, _ group: F.Group, _ r: @escaping @Sendable (BumpSoccerGame) -> Int64,
                 _ w: @escaping @Sendable (inout BumpSoccerGame, Int64) -> Void) {
            t.append(F(name: name, group: group, kind: .i64, read: r, write: w))
        }
        func flag(_ name: String, _ group: F.Group, _ r: @escaping @Sendable (BumpSoccerGame) -> Bool,
                  _ w: @escaping @Sendable (inout BumpSoccerGame, Bool) -> Void) {
            t.append(F(name: name, group: group, kind: .bool, read: { r($0) ? 1 : 0 }, write: { w(&$0, $1 != 0) }))
        }

        // ── fp: 1:1 지문 32칸(모의 netsim 순서) ──
        i64("tick", .fp, { $0.tickNo }, { $0.tickNo = $1 })
        t.append(F(name: "phase", group: .fp, kind: .code, read: { $0.phase.rawValue },
                   write: { $0.phase = BumpSoccerPhase(rawValue: $1) ?? .live }))
        i64("phaseLeft", .fp, { $0.phaseLeft }, { $0.phaseLeft = $1 })
        i64("clock", .fp, { $0.clock }, { $0.clock = $1 })
        flag("golden", .fp, { $0.golden }, { $0.golden = $1 })
        i64("goalsL", .fp, { $0.goalsL }, { $0.goalsL = $1 })
        i64("goalsR", .fp, { $0.goalsR }, { $0.goalsR = $1 })
        i64("lastTouch", .fp, { $0.lastTouch }, { $0.lastTouch = $1 })
        i64("touchSerial", .fp, { $0.touchSerial }, { $0.touchSerial = $1 })
        func bodyI(_ name: String, _ side: Int, _ r: @escaping @Sendable (BumpSoccerBody) -> Int64,
                   _ w: @escaping @Sendable (inout BumpSoccerBody, Int64) -> Void) {
            i64(name, .fp, { r(side == 0 ? $0.bodyL : $0.bodyR) },
                { g, v in if side == 0 { w(&g.bodyL, v) } else { w(&g.bodyR, v) } })
        }
        func bodyB(_ name: String, _ side: Int, _ r: @escaping @Sendable (BumpSoccerBody) -> Bool,
                   _ w: @escaping @Sendable (inout BumpSoccerBody, Bool) -> Void) {
            flag(name, .fp, { r(side == 0 ? $0.bodyL : $0.bodyR) },
                 { g, v in if side == 0 { w(&g.bodyL, v) } else { w(&g.bodyR, v) } })
        }
        for (side, tag) in [(0, "L"), (1, "R")] {
            bodyI("body\(tag).x", side, { $0.x }, { $0.x = $1 })
            bodyI("body\(tag).y", side, { $0.y }, { $0.y = $1 })
            bodyI("body\(tag).vx", side, { $0.vx }, { $0.vx = $1 })
            bodyI("body\(tag).vy", side, { $0.vy }, { $0.vy = $1 })
            bodyB("body\(tag).grounded", side, { $0.grounded }, { $0.grounded = $1 })
            bodyI("body\(tag).kickT", side, { $0.kickT }, { $0.kickT = $1 })
            bodyI("body\(tag).kickCD", side, { $0.kickCD }, { $0.kickCD = $1 })
            bodyB("body\(tag).kickHit", side, { $0.kickHit }, { $0.kickHit = $1 })
            bodyI("body\(tag).jumpBuf", side, { $0.jumpBuf }, { $0.jumpBuf = $1 })
        }
        i64("ball.x", .fp, { $0.ball.x }, { $0.ball.x = $1 })
        i64("ball.y", .fp, { $0.ball.y }, { $0.ball.y = $1 })
        i64("ball.vx", .fp, { $0.ball.vx }, { $0.ball.vx = $1 })
        i64("ball.vy", .fp, { $0.ball.vy }, { $0.ball.vy = $1 })
        t.append(F(name: "endCode", group: .fp, kind: .code, read: { $0.endCode }, write: { $0.endCode = $1 }))

        // ── fpCPU: 컴퓨터가 있는 판 ──
        t.append(F(name: "rng.state", group: .fpCPU, kind: .u64, read: { Int64(bitPattern: $0.rng.state) },
                   write: { $0.rng.state = UInt64(bitPattern: $1) }))
        func aiI(_ name: String, _ side: Int, _ r: @escaping @Sendable (BumpSoccerAI) -> Int64,
                 _ w: @escaping @Sendable (inout BumpSoccerAI, Int64) -> Void) {
            i64(name, .fpCPU, { r(side == 0 ? $0.aiL : $0.aiR) },
                { g, v in if side == 0 { w(&g.aiL, v) } else { w(&g.aiR, v) } })
        }
        for (side, tag) in [(0, "L"), (1, "R")] {
            aiI("ai\(tag).err", side, { $0.err }, { $0.err = $1 })
            aiI("ai\(tag).seenSerial", side, { $0.seenSerial }, { $0.seenSerial = $1 })
            aiI("ai\(tag).target", side, { $0.target }, { $0.target = $1 })
        }
        let parts = ["x", "y", "vx", "vy"]
        for slot in 0..<histSlots {
            for (k, part) in parts.enumerated() {
                let i = slot * 4 + k
                i64("hist[\(slot)].\(part)", .fpCPU, { $0.hist[i] }, { $0.hist[i] = $1 })
            }
        }

        // ── extra ──
        i64("ownGoalsL", .extra, { $0.ownGoalsL }, { $0.ownGoalsL = $1 })
        i64("ownGoalsR", .extra, { $0.ownGoalsR }, { $0.ownGoalsR = $1 })
        i64("lastGoalSide", .extra, { $0.lastGoalSide }, { $0.lastGoalSide = $1 })
        flag("lastGoalOwn", .extra, { $0.lastGoalOwn }, { $0.lastGoalOwn = $1 })
        t.append(F(name: "lastEvents", group: .extra, kind: .u64, read: { Int64($0.lastEvents.rawValue) },
                   write: { $0.lastEvents = BumpSoccerEvents(rawValue: UInt32(truncatingIfNeeded: $1)) }))
        return t
    }
}
