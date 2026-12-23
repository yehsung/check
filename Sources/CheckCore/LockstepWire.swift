import Foundation

// MARK: - 되감기 입력 장(frame) 부호화 v1 · v2 — 실시간 1:1 공용(아잉 박치기 축구 v1 · 아잉 탱크 1:1 v2)
//
// v2(12-18, 탱크 1:1): 글자 모양 · 규칙은 v1 과 같고 `"v":2` 이며 **갈래 0 값이 0…8191**(이동 4비트 + 겨눔 8비트 + 겨눔 유효 1비트)이다.
// 갈래 1 은 v1 과 같이 0…3. `ls:tank_duel:` 토픽에서만 쓴다 — 축구 장은 v1 그대로라 이미 나간 앱은 영향이 없다.
// 골든: `contract/golden/tank-duel/wire.json`.
//
// 정본: `.claude/minigames-1206/soccer/v2/NET.md` §3.6 · 비트 기준 `soccer/v2/wire/wire_codec.py`(파이썬 참조).
// 골든: `contract/golden/bump-soccer/wire.json`(글자 ↔ 값 · 버리는 장). 안드로이드는 이 파일과 골든만 보고 옮긴다.
//
//   {"v":1,"s":<자리 0|1>,"q":<장 번호>,"c":<지금 걸음>,"m":<앞섬×10 정수>,"e":<받은 상대 q, 없으면 -1>,"h":<그 뒤 ms 정수>,
//    "a":[<갈래0 받은 끝>,<갈래1 받은 끝>],"g":[[<시작0>,<끝0>,"<RLE>"],[<시작1>,<끝1>,"<드문>"]],"k":[<체크포인트 걸음>,"<지문 16진 16자>"]}
//
// · 글자는 이 순서 · 사이 띄움 없음 · ASCII 만(파이썬 `json.dumps(separators=(',', ':'), ensure_ascii=True)` 와 같은 바이트).
// · 갈래 0(누르고 있기): 값 0…3. RLE = `값` 또는 `값x길이`(길이 ≥ 2)를 쉼표로. 예 "2x6,0x3,1x11".
// · 갈래 1(새 누름): 값 0…3. 드문 = 0 아닌 칸만 `칸차:값`(칸차는 시작에서 0부터, 오름차순). 나머지는 0. 예 "17:1".
// · 빈 갈래: 끝 = 시작 − 1, 내용 "".
// · 한 갈래 최대 128칸. 넘치면 **오래된 것부터** 128칸만 싣는다(받는 쪽 이어진 끝이 늘 앞으로 가게).
// · `k` 는 새 체크포인트 뒤 세 장에만 싣는다(세션 몫).
//
// ── 받는 쪽: 조용히 맞추지 않는다 ─────────────────────────────────────────────────────────────
// 아래 중 하나라도 어기면 장 전체를 버리고 까닭을 돌려준다(`LockstepWireRejection`). 정직한 부호기는 이런 장을 만들지 않는다.
// · `v` 가 1 이 아님 · 필수 칸이 없거나 정수가 아님(1.0 · true · "1" 모두 정수 아님) · 칸 값 범위 밖
// · 갈래 길이(끝 − 시작 + 1)가 0…128 밖 · RLE 를 풀어 낸 길이가 그 길이와 다름 · 드문 칸차가 범위 밖 · 오름차순 아님 · 값 0
// · 토큰 글자가 규칙 밖(숫자는 `0`…`9` 만 — 부호 · 앞 0 · 빈 토큰 · 띄움 없음)
// · `k` 지문이 소문자 16진 16자가 아님
// 모르는 칸은 버리지 않고 무시한다(뒷날 칸을 더해도 옛 앱이 장을 읽는다).

/// 갈래 하나의 이어진 입력 칸. `start` 걸음부터 `values.count` 칸.
package struct LockstepWireRun: Equatable, Hashable, Sendable {
    package var start: Int64
    package var values: [UInt16]

    package init(start: Int64, values: [UInt16]) {
        self.start = start
        self.values = values
    }

    /// 끝 걸음(빈 갈래면 start − 1).
    package var end: Int64 { start + Int64(values.count) - 1 }
}

/// 1초 체크포인트(확정 걸음 c 뒤 상태 지문).
package struct LockstepCheckpoint: Equatable, Hashable, Sendable {
    package var tick: Int64
    package var fingerprint: UInt64

    package init(tick: Int64, fingerprint: UInt64) {
        self.tick = tick
        self.fingerprint = fingerprint
    }
}

/// 입력 장 하나(풀린 값). 갈래는 늘 둘 — 뜻은 게임이 정한다(축구: 0 = 좌·우, 1 = 점프·차기).
package struct LockstepWireFrame: Equatable, Hashable, Sendable {
    /// 장 판 번호(`v`) — v1(축구). 받는 쪽은 1 · 2 만 읽고, 세션은 자기 판과 다른 장을 버린다.
    package static let version: Int64 = 1
    /// 넓은 장(탱크 1:1 — 갈래 0 값 0…8191).
    package static let wideVersion: Int64 = 2
    /// broadcast 이벤트 이름(서버 `state.frames.event`).
    package static let event = "in"
    /// 한 갈래 최대 칸.
    package static let maxValues = 128

    /// 보낸 자리(`s`, 0 L · 1 R).
    package var side: Int64
    /// 장 번호(`q`, 1부터).
    package var seq: Int64
    /// 보낸 기기의 지금 걸음(`c`).
    package var cur: Int64
    /// 앞섬 × 10(`m`, 정수 — 반올림은 세션이 한다).
    package var lead10: Int64
    /// 마지막으로 받은 상대 장 번호(`e`, 없으면 −1).
    package var echo: Int64
    /// 그 장을 받은 뒤 지난 ms(`h`, 왕복 재기).
    package var holdMs: Int64
    /// 갈래별 받은 상대 입력의 이어진 끝(`a`).
    package var acks: [Int64]
    /// 갈래 0 · 1(`g`).
    package var held: LockstepWireRun
    package var edge: LockstepWireRun
    /// 체크포인트(`k`, 없으면 nil).
    package var checkpoint: LockstepCheckpoint?
    /// 이 장의 판(`v`, 1 · 2).
    package var wireVersion: Int64

    package init(side: Int64, seq: Int64, cur: Int64, lead10: Int64, echo: Int64, holdMs: Int64, acks: [Int64],
                 held: LockstepWireRun, edge: LockstepWireRun, checkpoint: LockstepCheckpoint? = nil,
                 wireVersion: Int64 = LockstepWireFrame.version) {
        self.wireVersion = wireVersion
        self.side = side
        self.seq = seq
        self.cur = cur
        self.lead10 = lead10
        self.echo = echo
        self.holdMs = holdMs
        self.acks = acks
        self.held = held
        self.edge = edge
        self.checkpoint = checkpoint
    }
}

/// 장을 버린 까닭(로그 · 시험용 — 화면에는 안 보인다).
package enum LockstepWireRejection: String, Error, Equatable, Hashable, Sendable {
    /// JSON 이 아니거나 객체가 아님.
    case notObject
    /// `v` 가 1 · 2 가 아님.
    case version
    /// 필수 칸이 없거나 정수 · 모양이 틀림.
    case field
    /// 칸 값이 범위 밖(자리 · 장 번호 · 걸음 · 받은 끝 · 메아리 · 체크포인트 걸음).
    case range
    /// 갈래 길이가 0…128 밖이거나 시작이 1보다 작음.
    case runLength
    /// RLE 글자가 규칙 밖이거나 풀어 낸 길이가 다름.
    case rle
    /// 드문 글자가 규칙 밖(칸차 범위 · 오름차순 · 값).
    case sparse
    /// 지문이 소문자 16진 16자가 아님.
    case checkpoint
}

package enum LockstepWire {
    /// 칸 값 상한(2비트) — v1 두 갈래 · v2 갈래 1.
    package static let maxValue: UInt16 = 3
    /// v2 갈래 0 값 상한(13비트).
    package static let wideHeldMax: UInt16 = 8_191

    /// 장 판의 갈래 0 상한(모르는 판은 v1 값).
    package static func heldMax(version: Int64) -> UInt16 { version == LockstepWireFrame.wideVersion ? wideHeldMax : maxValue }
    /// 정수 칸의 크기 상한(±2^40 — 걸음 · 장 번호가 닿을 수 없는 크기. JSON 정밀도 2^53 안).
    package static let magnitudeLimit: Int64 = 1 << 40

    // MARK: 쓰기

    /// 장 → 글자(정본 바이트). 갈래가 128칸을 넘으면 오래된 것부터 128칸만 싣는다(파이썬 `clip_oldest_first`).
    package static func encode(_ frame: LockstepWireFrame) -> String {
        let held = clipped(frame.held)
        let edge = clipped(frame.edge)
        precondition(frame.acks.count == 2, "받은 끝은 갈래마다 하나 — 둘")
        var out = "{\"v\":\(frame.wireVersion),\"s\":\(frame.side),\"q\":\(frame.seq),\"c\":\(frame.cur),\"m\":\(frame.lead10),"
        out += "\"e\":\(frame.echo),\"h\":\(frame.holdMs),\"a\":[\(frame.acks[0]),\(frame.acks[1])],"
        out += "\"g\":[[\(held.start),\(held.end),\"\(rle(held.values))\"],[\(edge.start),\(edge.end),\"\(sparse(edge.values))\"]]"
        if let k = frame.checkpoint {
            out += ",\"k\":[\(k.tick),\"\(hex16(k.fingerprint))\"]"
        }
        out += "}"
        return out
    }

    /// 장 → broadcast 본문 객체(소켓이 Phoenix 봉투에 싣는 모양). 글자 `encode` 와 같은 값이다(키 순서만 JSON 직렬화기가 정함).
    package static func payload(_ frame: LockstepWireFrame) -> [String: Any] {
        let held = clipped(frame.held)
        let edge = clipped(frame.edge)
        var p: [String: Any] = [
            "v": frame.wireVersion, "s": frame.side, "q": frame.seq, "c": frame.cur, "m": frame.lead10, "e": frame.echo,
            "h": frame.holdMs, "a": frame.acks,
            "g": [[held.start, held.end, rle(held.values)] as [Any], [edge.start, edge.end, sparse(edge.values)] as [Any]],
        ]
        if let k = frame.checkpoint { p["k"] = [k.tick, hex16(k.fingerprint)] as [Any] }
        return p
    }

    package static func clipped(_ run: LockstepWireRun) -> LockstepWireRun {
        guard run.values.count > LockstepWireFrame.maxValues else { return run }
        return LockstepWireRun(start: run.start, values: Array(run.values.prefix(LockstepWireFrame.maxValues)))
    }

    /// 같은 값 이어짐 묶기: `값` 또는 `값x길이`(길이 ≥ 2).
    package static func rle(_ values: [UInt16]) -> String {
        var parts: [String] = []
        var i = 0
        while i < values.count {
            var j = i
            while j + 1 < values.count && values[j + 1] == values[i] { j += 1 }
            let n = j - i + 1
            parts.append(n == 1 ? "\(values[i])" : "\(values[i])x\(n)")
            i = j + 1
        }
        return parts.joined(separator: ",")
    }

    /// 0 아닌 칸만 `칸차:값`.
    package static func sparse(_ values: [UInt16]) -> String {
        var parts: [String] = []
        for (i, v) in values.enumerated() where v != 0 { parts.append("\(i):\(v)") }
        return parts.joined(separator: ",")
    }

    /// 64비트 → 소문자 16진 16자.
    package static func hex16(_ v: UInt64) -> String {
        let s = String(v, radix: 16)
        return String(repeating: "0", count: 16 - s.count) + s
    }

    // MARK: 읽기

    /// 글자 → 장. 규칙 밖이면 까닭. `wireVersion` 은 이 채널이 받는 장 판(축구 1 · 탱크 2) — 다른 판은 `.version` 으로 버린다.
    package static func decode(text: String, wireVersion: Int64 = LockstepWireFrame.version) -> Result<LockstepWireFrame, LockstepWireRejection> {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .failure(.notObject) }
        return decode(payload: object, wireVersion: wireVersion)
    }

    /// broadcast 본문 객체 → 장(소켓 길). `decode(text:)` 도 이 함수를 거친다 — 두 길이 같은 검사를 쓴다.
    package static func decode(payload p: [String: Any],
                               wireVersion: Int64 = LockstepWireFrame.version) -> Result<LockstepWireFrame, LockstepWireRejection> {
        guard let v = int(p["v"]) else { return .failure(p["v"] == nil ? .field : .version) }
        guard v == wireVersion, v == LockstepWireFrame.version || v == LockstepWireFrame.wideVersion else { return .failure(.version) }
        guard let s = int(p["s"]), let q = int(p["q"]), let c = int(p["c"]), let m = int(p["m"]), let e = int(p["e"]),
              let h = int(p["h"]), let a = p["a"] as? [Any], a.count == 2, let a0 = int(a[0]), let a1 = int(a[1]),
              let g = p["g"] as? [Any], g.count == 2, let g0 = g[0] as? [Any], let g1 = g[1] as? [Any],
              g0.count == 3, g1.count == 3,
              let s0 = int(g0[0]), let e0 = int(g0[1]), let c0 = g0[2] as? String,
              let s1 = int(g1[0]), let e1 = int(g1[1]), let c1 = g1[2] as? String
        else { return .failure(.field) }
        guard s == 0 || s == 1, q >= 0, c >= 0, e >= -1, h >= 0, a0 >= 0, a1 >= 0 else { return .failure(.range) }
        guard let n0 = runLength(start: s0, end: e0), let n1 = runLength(start: s1, end: e1) else { return .failure(.runLength) }
        guard let v0 = unrle(c0, count: n0, maxValue: heldMax(version: v)) else { return .failure(.rle) }
        guard let v1 = unsparse(c1, count: n1) else { return .failure(.sparse) }
        var checkpoint: LockstepCheckpoint?
        if let kAny = p["k"] {
            guard let k = kAny as? [Any], k.count == 2, let kt = int(k[0]), let ks = k[1] as? String else { return .failure(.field) }
            guard kt >= 1 else { return .failure(.range) }
            guard let fp = parseHex16(ks) else { return .failure(.checkpoint) }
            checkpoint = LockstepCheckpoint(tick: kt, fingerprint: fp)
        }
        return .success(LockstepWireFrame(side: s, seq: q, cur: c, lead10: m, echo: e, holdMs: h, acks: [a0, a1],
                                          held: LockstepWireRun(start: s0, values: v0), edge: LockstepWireRun(start: s1, values: v1),
                                          checkpoint: checkpoint, wireVersion: v))
    }

    /// 길이 0…128 · 시작 ≥ 1.
    private static func runLength(start: Int64, end: Int64) -> Int? {
        guard start >= 1 else { return nil }
        let n = end - start + 1
        guard n >= 0 && n <= Int64(LockstepWireFrame.maxValues) else { return nil }
        return Int(n)
    }

    /// JSON 정수 하나. 소수 · 참거짓 · 글자 · 크기 상한 밖은 nil.
    package static func int(_ any: Any?) -> Int64? {
        guard let n = any as? NSNumber else { return nil }
        if CFGetTypeID(n as CFTypeRef) == CFBooleanGetTypeID() { return nil }
        if CFNumberIsFloatType(n as CFNumber) {
            return nil
        }
        let value = n.int64Value
        guard n == NSNumber(value: value), abs(value) <= magnitudeLimit else { return nil }
        return value
    }

    /// 앞 0 · 부호 없는 10진 숫자(0 하나는 됨).
    private static func digits(_ s: Substring) -> Int64? {
        guard !s.isEmpty, s.count <= 6, s.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return nil }
        if s.count > 1 && s.first == "0" { return nil }
        return Int64(s)
    }

    /// RLE 풀기. 토큰 = 값(0…maxValue — v1 은 한 자리 0…3) 또는 `값x길이`(길이 ≥ 2). 풀어 낸 길이가 count 와 달라도 nil.
    package static func unrle(_ s: String, count: Int, maxValue: UInt16 = LockstepWire.maxValue) -> [UInt16]? {
        var out: [UInt16] = []
        out.reserveCapacity(count)
        if !s.isEmpty {
            for tok in s.split(separator: ",", omittingEmptySubsequences: false) {
                let parts = tok.split(separator: "x", omittingEmptySubsequences: false)
                guard parts.count == 1 || parts.count == 2, let v = digits(parts[0]), v <= Int64(maxValue) else { return nil }
                var n: Int64 = 1
                if parts.count == 2 {
                    guard let c = digits(parts[1]), c >= 2 else { return nil }
                    n = c
                }
                guard out.count + Int(n) <= count else { return nil }
                out += Array(repeating: UInt16(v), count: Int(n))
            }
        }
        return out.count == count ? out : nil
    }

    /// 드문 풀기. 토큰 = `칸차:값`, 칸차 0…count−1 오름차순, 값 1…3.
    package static func unsparse(_ s: String, count: Int) -> [UInt16]? {
        var out = Array(repeating: UInt16(0), count: count)
        guard !s.isEmpty else { return out }
        var last: Int64 = -1
        for tok in s.split(separator: ",", omittingEmptySubsequences: false) {
            let parts = tok.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, let i = digits(parts[0]), let v = digits(parts[1]),
                  i > last, i < Int64(count), v >= 1, v <= Int64(maxValue) else { return nil }
            out[Int(i)] = UInt16(v)
            last = i
        }
        return out
    }

    /// 소문자 16진 16자 → 64비트.
    package static func parseHex16(_ s: String) -> UInt64? {
        guard s.utf8.count == 16, s.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }) else { return nil }
        return UInt64(s, radix: 16)
    }
}
