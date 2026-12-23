import Foundation
import simd

// MARK: - 순록 아잉이 — 크리스마스 근무 미션 보상 캐릭터 (시안 R1 '순록 아잉이')
//
// 대표(2026-11-23 #d_NIXcpCrxw7xF) '순록 아잉이 이벤트를 어떻게·언제·어디에 낼까요?' → "근무 미션 · 12-14~25 · 맥 먼저"(기간 안 근무 20시간이면
// [받기]. 12-10쯤 맥 0.3.89, 12-14 시작). 얻는 길은 판매 · 뽑기 · 선물이 아니라 **이벤트 보상**이다 — 개발에 찌든 아잉이의 '미션 보상'과 같은 꼴
// (서버 가격표 행은 aing_dev 행을 본떠 `gacha_only = true` 로 판매 · 뽑기 · 교환을 막고, 소유는 `acquired_via = 'event'`). 이벤트 미션 화면 · 받기는
// 이 파일의 몫이 아니다(다음 단계 — 서버 `achievements_status().event_missions` · `event_mission_claim`).
// 이름 · 코 카드(#d_1e2E9rCGnSpS)는 답 대기 — 이름은 '순록 아잉이', 코는 네 모양(`ReindeerNoseStyle`)을 `ReindeerAingArt.noseStyle` 한 줄로 고른다
// (기본 R1B — 추천안: 밤색 코 + 목의 빨간 띠 · 금방울 셋).
// 그림 R1(대표가 고른 순록): 원래 둥근 아잉 몸매 · 지느러미 팔 그대로(몸을 빚거나 팔을 접지 않는다 — 산타와 다르다) — 밤색 털 몸(등 쪽 짙게) ·
//   둥근 배 털 · 밝은 주둥이 · 두 갈래 뿔 · 늘어진 귀(안 분홍) · 발굽 · 솜꼬리. 코 네 모양은 1123 대안 시안(R1 · R1B · R1P · R1N)의 값 그대로다.
// 시안 렌더러(저장소 밖 `~/.claude/projects/-Users-yesung-check/xmas-aing/` 의 순록 시안 — 1123 대안판 parts 파일의 rdFur · rdBib · rdMuzzle ·
//   rdNoseGlow · rdClean · ribbonWrap · rdAntlers · rdEars · rdNose · rdJingleBell · rdHooves · rdTail)의 식을 앱 몸 셰이더 · 장식(`ReindeerAingFinish`)과
//   초상 생성기(`scripts/make-reindeer-aing.swift`)가 같은 값으로 쓴다.
// ★ 원작 캐릭터 이름(상표)은 저장소 어디에도 쓰지 않는다 — 노드 이름도 `check.reindeer.*` 다(`ReindeerAingTrademarkTests` 가 잰다).
// 이 파일은 Foundation · simd 만 쓴다 — 생성기가 이 파일만 같이 컴파일한다.

/// 순록 아잉이 id · 이름 · 그림 파일 이름 · 코 모양 · "그릴 수 있다"의 판정. **파일 이름 · 코 모양을 적는 곳은 여기 하나다.**
package nonisolated enum ReindeerAingArt {
    /// 서버 CHECK · 가격표(미션 보상 행 — `gacha_only = true` · `min_protocol = 12` · 정렬 2008) · 소유(`acquired_via = 'event'`)의 id 와 같다.
    package static let characterID = "aing_reindeer"
    /// 표시 이름 — 한 곳(이름 카드 #d_1e2E9rCGnSpS 답 대기 — 지금 값은 '순록 아잉이').
    package static let displayName = "순록 아잉이"
    package static let resourceExtension = "png"

    /// ★ 코 모양 — 이 값 하나로 맥 3D(몸 셰이더 · 장식)와 근무 시계 자리(R1B 면 목 띠 · 방울을 피해 몸 아래 — `CheckOverlayCharacterView.timerVerticalFraction`)가
    ///   함께 바뀐다. 기본 R1B(추천안 — 카드 #d_1e2E9rCGnSpS 답 대기). **카드 답으로 바꿀 때 할 일은 셋이다**(한 줄로 안 끝난다):
    ///   ① 이 상수를 바꾼다.
    ///   ② 초상 PNG 두 장(`aing_reindeer-{neutral,negative}.png`)은 구운 그림이라 저절로 안 바뀐다 — 생성기(`scripts/make-reindeer-aing.swift` —
    ///      이 값을 읽는다 · 사용법은 그 파일 머리말)를 다시 돌려 새로 굽는다(`ReindeerAingMac3DTests.portraitMatchesTheNoseStyle` 가 초상 설명 글
    ///      'nose=…' 과 이 값이 갈리면 빨갛다).
    ///   ③ 시험의 기본값 못(`ReindeerAingCoreTests.noseStyles` 첫 줄 `#expect(noseStyle == …)`)을 새 값으로 바꾼다 — 실수로 바뀌는 것을 막는 못이다.
    ///   초상 알파 상자(`V0336PortraitBoxTests.artSizes` 의 150×171)는 네 모양이 같아 안 고친다(2026-11-23 생성기로 네 모양을 구워 α>8 상자를 잼).
    ///   절차는 저장소 밖 `xmas-aing/reindeer-mac/NOTES.md` 에도 적었다.
    package static let noseStyle: ReindeerNoseStyle = .brownWithBells

    /// 초상(192×192). 이름 규칙은 `<id>-<표정>`.
    package static let neutralPortraitResourceName = "\(characterID)-neutral"
    package static let negativePortraitResourceName = "\(characterID)-negative"
    package static var portraitResourceNames: [String] { [neutralPortraitResourceName, negativePortraitResourceName] }

    /// 맥 3D 마감 재료 — 무지개와 같이 쓰는 라벤더 밝기 맵(디퓨즈 합성 · 셰이더 인자 ckShadeMap). 뿔 · 귀 · 코 · 방울 · 발굽 · 꼬리는 코드가 만든다.
    package static let shadeResourceName = "aing_rainbow-shade"
    package static var finishResourceNames: [String] { [shadeResourceName] }

    package enum Platform: Sendable { case mac, phone }

    package static func requiredResourceNames(for platform: Platform) -> [String] {
        switch platform {
        case .mac: return portraitResourceNames + finishResourceNames
        case .phone: return portraitResourceNames
        }
    }

    /// 이 빌드가 순록 아잉이를 그릴 수 있는가 — 필요한 그림이 **전부** 있을 때만. 능력 번호 12(`ShopWire.reindeerProtocol`)의 재료다.
    package static func isDrawable(on platform: Platform, resourceExists: (String) -> Bool) -> Bool {
        requiredResourceNames(for: platform).allSatisfy(resourceExists)
    }
}

// MARK: - 코 네 모양

/// 코 네 모양(이름 · 코 카드 #d_1e2E9rCGnSpS 의 안). 몸 · 뿔 · 귀 · 발굽 · 꼬리 · 배 털 · 주둥이는 넷 다 시안 R1 그대로다.
/// 고르는 곳은 `ReindeerAingArt.noseStyle` 한 줄 — 셰이더(`ReindeerAingShader.fragment(style:)`)와 장식(`ReindeerAingDecor.pieces(style:probe:)`)이
/// 이 값 하나로 갈린다.
package nonisolated enum ReindeerNoseStyle: String, CaseIterable, Sendable {
    /// R1 — 빨간 코 + 코 둘레 불빛.
    case red
    /// R1B(기본 · 추천안) — 밤색 코(불빛 없음) + 목의 빨간 띠 · 금 줄 둘 + 금방울 셋(빨간색은 목의 띠와 방울로).
    case brownWithBells
    /// R1P — 분홍 코(볼과 같은 결) + 옅은 분홍 불빛.
    case pink
    /// R1N — 밤색 코(불빛 · 띠 없음).
    case brown

    /// 시안 이름표(R1 · R1B · R1P · R1N) — 카드 · 생성기 로그가 같은 이름으로 말한다.
    package var draftLabel: String {
        switch self {
        case .red: return "R1"
        case .brownWithBells: return "R1B"
        case .pink: return "R1P"
        case .brown: return "R1N"
        }
    }

    package init?(draftLabel: String) {
        guard let hit = Self.allCases.first(where: { $0.draftLabel == draftLabel }) else { return nil }
        self = hit
    }

    /// 코 공 색(sRGB 16진) — 앞(밝은 쪽) · 아래(짙은 쪽).
    package var noseColor: Int {
        switch self {
        case .red: return 0xE5212F
        case .brownWithBells, .brown: return 0x5A3426
        case .pink: return 0xF58CA8
        }
    }

    package var noseDeep: Int {
        switch self {
        case .red: return 0x9C0D1C
        case .brownWithBells, .brown: return 0x2E1A12
        case .pink: return 0xC85A7C
        }
    }

    /// 코 둘레 피부에 번지는 불빛(시안 rdNoseGlow) — 없으면 nil.
    package struct Glow: Sendable, Equatable {
        package var color: Int
        package var k: Double
        package var radius: Double
    }

    package var glow: Glow? {
        switch self {
        case .red: return Glow(color: 0xFF4A3D, k: 0.42, radius: 0.18)
        case .pink: return Glow(color: 0xFF9DB5, k: 0.18, radius: 0.14)
        case .brownWithBells, .brown: return nil
        }
    }

    /// 목의 빨간 띠 · 금 줄 둘(셰이더) + 금방울 셋(장식)이 있는가 — R1B 만.
    package var hasCollarBells: Bool { self == .brownWithBells }
}

// MARK: - 몸 셰이더(시안 R1)

/// 순록 몸 셰이더. 틀(β 얼굴 지키기 · 타원체 법선 · 선형 출력)은 산타 아잉이와 같고 몸 모양은 그대로다(geometry 는 정점을 옮기지 않는다).
/// 무늬 순서는 시안 그대로: 털 몸(등 짙게 · 윤) → 배 털 → (R1B: 목 띠 · 금 줄 둘) → 주둥이 → (R1 · R1P: 코 불빛) → 잔점 지우기.
package nonisolated enum ReindeerAingShader {
    package static let bodyTop = 0.848950
    package static let bodyHeight = 1.695736
    package static let ellipsoid = SIMD3<Double>(0.6084, 0.7191, 0.5329)
    package static let skinYRef = 0.56530
    package static let shadeMapKey = "ckShadeMap"

    // 색(sRGB 16진) — 시안 R1.
    package static let fur = 0xA86F48          // 밤색 털
    package static let furBack = 0x83532F      // 등 쪽 짙은 밤색
    package static let furRim = 0xE9B98C       // 가장자리 따뜻한 테
    package static let bib = 0xF6E8D2          // 배 털
    package static let muzzle = 0xE9D2B4       // 밝은 주둥이

    /// 코 높이(앞면 y) — 장식 코와 코 불빛이 같은 값을 쓴다.
    package static let noseY = 0.356

    /// R1B 목 띠(정수리 0 → 바닥 1 의 t · 반폭 t)와 금 줄 둘.
    package static let collar = (t: 0.535, half: 0.032, color: 0xC8202F, deep: 0x7A0A16, hi: 0xFFD6D6)
    package static let collarGold = (t: [0.503, 0.567], half: 0.0055, color: 0xF2C14E, deep: 0xB58A20, hi: 0xFFF2C8)

    static func f1(_ v: Double) -> String { String(format: "%.5f", v) }
    static func f3v(_ v: SIMD3<Double>) -> String { String(format: "float3(%.5f, %.5f, %.5f)", v.x, v.y, v.z) }
    static func toLinear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    package static func linear(_ hex: Int) -> SIMD3<Double> {
        SIMD3(toLinear(Double((hex >> 16) & 255) / 255), toLinear(Double((hex >> 8) & 255) / 255), toLinear(Double(hex & 255) / 255))
    }
    static func f3(_ hex: Int) -> String { f3v(linear(hex)) }

    /// geometry 단계: 무늬 좌표 ckVP · 법선 ckVN(몸 감싸는 타원체)만 넘긴다 — 정점은 옮기지 않는다(개발 아잉이와 같은 꼴).
    package static let geometry = """
    #pragma varyings
    float3 ckVP;
    float2 ckUV;
    float3 ckVN;
    float3 ckVE;
    #pragma body
    out.ckVP = _geometry.position.xyz;
    out.ckVE = (scn_node.modelViewTransform * float4(_geometry.position.xyz, 1.0)).xyz;
    out.ckUV = _geometry.texcoords[0];
    float3 ckG = (_geometry.position.xyz - float3(0.0, 0.001, 0.0)) / (\(f3v(ellipsoid)) * \(f3v(ellipsoid)));
    out.ckVN = (scn_node.normalTransform * float4(ckG, 0.0)).xyz;
    """

    /// 순록 털 몸: 밤색 + 등 쪽 짙게 + 윤(좁은 반짝 · 넓은 윤 · 따뜻한 테 — 시안 rdFur(back:) + hrSheen(0.50, 0.06, gloss 70, rimK 0.14)).
    static let furBody = """
    // 순록 털 몸
    ckBase = \(f3(fur));
    ckShadeMix = 1.0;
    {
        float bk = (1.0 - smoothstep(-0.34, 0.06, ckP.z)) * (1.0 - smoothstep(0.78, 0.96, ckT));
        ckBase = mix(ckBase, \(f3(furBack)), bk * 0.85);
    }
    {
        float3 L = normalize(float3(-0.38, 0.55, 0.74));
        float s1 = pow(max(dot(ckVn, L), 0.0), \(f1(70)));
        float s2 = pow(max(dot(ckVn, L), 0.0), 8.0);
        float hiF = 1.0 - 0.85 * ckFace;
        ckAdd += float3(0.95, 0.95, 1.0) * (s1 * \(f1(0.50)) + s2 * \(f1(0.06))) * hiF;
        ckAdd += \(f3(furRim)) * pow(1.0 - ckNV, 3.0) * \(f1(0.14));
    }

    """

    /// 배 털(앞 배 · 가장자리가 몽글한 털 뭉치 물결 — 시안 rdBib 기본값).
    static let bibPatch = """
    // 배 털
    {
        float bx = ckP.x / \(f1(0.38));
        float by = (ckP.y - (\(f1(-0.40)))) / \(f1(0.40));
        float ba = atan2(by, bx);
        float br = sqrt(bx * bx + by * by);
        float edge = 1.0 + \(f1(0.05)) * pow(abs(cos(ba * \(f1(8)))), 0.6);
        float aa = max(fwidth(br), 1e-4);
        float bk = (1.0 - smoothstep(edge - aa, edge + aa, br)) * smoothstep(0.0, 0.15, ckP.z);
        ckBase = mix(ckBase, \(f3(bib)), bk);
        ckAdd *= 1.0 - 0.35 * bk;
    }

    """

    /// 밝은 주둥이(입 · 코 둘레 둥근 밝은 털 — 시안 rdMuzzle 기본값).
    static let muzzlePatch = """
    // 밝은 주둥이
    {
        float mx = ckP.x / \(f1(0.24));
        float my = (ckP.y - \(f1(0.285))) / \(f1(0.15));
        float md = mx * mx + my * my;
        float aa = max(fwidth(md), 1e-4);
        float mk = (1.0 - smoothstep(1.0 - aa * 2.0, 1.0 + aa * 2.0, md)) * smoothstep(0.15, 0.35, ckP.z);
        ckBase = mix(ckBase, \(f3(muzzle)), mk);
    }

    """

    /// 몸에 번지는 코 불빛(코 둘레 피부만 붉게 — 시안 rdNoseGlow).
    static func noseGlow(_ glow: ReindeerNoseStyle.Glow) -> String {
        """
        // 코 불빛
        {
            float d = length(float2(ckP.x * 0.9, ckP.y - \(f1(noseY))));
            float g = 1.0 - smoothstep(0.0, \(f1(glow.radius)), d);
            g *= smoothstep(0.10, 0.30, ckP.z);
            ckAdd += \(f3(glow.color)) * g * g * \(f1(glow.k));
        }

        """
    }

    /// 몸을 두르는 띠 한 줄(시안 ribbonWrap(vHalf: −1) — 세로 띠 없음 · 지느러미 팔 뿌리에서 또렷이 끊는다).
    static func ribbon(belt tB: Double, half: Double, color: Int, deep: Int, hi: Int) -> String {
        let vHalf = -1.0, vx = 0.0
        return """
        // 목 띠
        {
            float rbYq = (ckP.y + 0.06) / 0.832;
            float rbRb = 0.73 * sqrt(max(1.0 - rbYq * rbYq, 0.0));
            float rbSide = smoothstep(0.95, 1.15, abs(ckTh)) * (1.0 - smoothstep(2.00, 2.20, abs(ckTh)));
            float rbAx = ckR - rbRb;
            float rbAa = max(fwidth(rbAx), 1e-4);
            float rbArm = 1.0 - smoothstep(0.028 - rbAa, 0.028 + rbAa, rbAx) * rbSide;
            float rbD1 = abs(ckT - \(f1(tB))) * \(f1(bodyHeight)) - \(f1(half * bodyHeight));
            float rbD2 = abs(ckP.x - (\(f1(vx)))) - \(f1(vHalf));
            float rbGate = max(1.0 - smoothstep(-0.07, -0.015, ckP.z), smoothstep(\(f1(tB - 0.004)), \(f1(tB + 0.004)), ckT));
            float rbA1 = max(fwidth(rbD1), 1e-4), rbA2 = max(fwidth(rbD2), 1e-4);
            float rbC1 = (1.0 - smoothstep(-rbA1, rbA1, rbD1)) * rbArm;
            float rbC2 = (1.0 - smoothstep(-rbA2, rbA2, rbD2)) * rbGate * rbArm;
            float rbCov = max(rbC1, rbC2);
            float rbSh = max((1.0 - smoothstep(0.0, 0.024, rbD1)) * step(0.0, rbD1) * rbArm,
                             (1.0 - smoothstep(0.0, 0.024, rbD2)) * step(0.0, rbD2) * rbGate * rbArm);
            ckBase *= 1.0 - 0.32 * rbSh * (1.0 - rbCov);
            float rbIn = (rbC1 >= rbC2) ? -rbD1 : -rbD2;
            float3 rbCol = mix(\(f3(deep)), \(f3(color)), smoothstep(0.0, 0.016, rbIn));
            rbCol = mix(rbCol, \(f3(color)) * 1.35 + 0.02, (1.0 - smoothstep(0.0025, 0.0055, abs(rbIn - 0.020))) * 0.55);
            float rbUnder = rbC2 * (1.0 - rbC1) * (1.0 - smoothstep(0.0, 0.035, rbD1));
            rbCol *= 1.0 - 0.40 * rbUnder;
            ckBase = mix(ckBase, rbCol, rbCov);
            ckAdd *= 1.0 - rbCov;
            ckShadeMix = mix(ckShadeMix, 0.85, rbCov);
            float3 rbL = normalize(float3(-0.38, 0.55, 0.74));
            float rbG1 = pow(max(dot(ckVn, rbL), 0.0), 34.0), rbG2 = pow(max(dot(ckVn, rbL), 0.0), 6.0);
            ckAdd += \(f3(hi)) * rbCov * (rbG1 * 0.55 + rbG2 * 0.10 + pow(1.0 - ckNV, 3.0) * 0.14);
        }

        """
    }

    /// R1B 목 띠: 빨간 띠 + 위 · 아래 금 줄.
    static var collarBand: String {
        ribbon(belt: collar.t, half: collar.half, color: collar.color, deep: collar.deep, hi: collar.hi)
            + collarGold.t.map { ribbon(belt: $0, half: collarGold.half, color: collarGold.color, deep: collarGold.deep, hi: collarGold.hi) }.joined()
    }

    /// 잔점 지우기(시안 rdClean): 얼굴 칸 밖은 바탕 텍스처의 작은 얼룩 없이 몸색만 쓴다(출력 단계의 ckDrop).
    static let clean = """
    // 바탕 얼룩 지우기(얼굴 칸 밖)
    ckKeepTex = 0.0;

    """

    /// 무늬 전부(시안 순서 그대로 — 코 모양이 띠 · 불빛을 가른다).
    package static func pattern(style: ReindeerNoseStyle) -> String {
        furBody + bibPatch + (style.hasCollarBells ? collarBand : "") + muzzlePatch + (style.glow.map(noseGlow) ?? "") + clean
    }

    /// 몸 출력 — 시안 렌더러와 같은 선형 식: 얼굴 상자 안은 β 로 원본(눈 · 입 · 볼)을 지키고, 상자 밖은 잔점 없이 몸색(`ckKeepTex` 0).
    /// `faceOff` = 얼굴 상자를 끈다(초상 생성기의 '얼굴 없는 몸').
    package static func bodyOutput(faceOff: Bool = false) -> String {
        """
        float3 ckCol = ckBase * mix(1.0, ckShade, ckShadeMix) + ckAdd;
        bool ckInFace = \(faceOff ? "false" : "ckP.z > 0.30 && abs(ckP.x) < 0.58 && ckP.y > 0.08 && ckP.y < 0.62");
        float ckB = ckInFace ? ckBeta : 1.0;
        float ckDrop = (1.0 - ckKeepTex) * (ckInFace ? 0.0 : 1.0);
        float3 ckOut = ckLin + ckB * (ckCol - ckSL) - ckDrop * (ckLin - ckSL);
        _output.color = float4(clamp(ckOut, float3(0.0), float3(1.0)), 1.0);
        """
    }

    package static func fragment(style: ReindeerNoseStyle = ReindeerAingArt.noseStyle, faceOff: Bool = false) -> String {
        """
        #pragma arguments
        texture2d<float> ckShadeMap;
        #pragma varyings
        float3 ckVP;
        float2 ckUV;
        float3 ckVN;
        float3 ckVE;
        #pragma body
        constexpr sampler ckSmp(coord::normalized, filter::linear, mip_filter::linear, address::repeat);
        float3 ckLin = clamp(_surface.diffuse.rgb, float3(0.0), float3(1.0));
        float3 ckSL = clamp(ckShadeMap.sample(ckSmp, in.ckUV).rgb, float3(0.0), float3(1.0));
        float3 ckPe = 255.0 * select(1.055 * pow(ckLin, float3(1.0 / 2.4)) - 0.055, ckLin * 12.92, ckLin <= float3(0.0031308));
        float3 ckSe = 255.0 * select(1.055 * pow(ckSL, float3(1.0 / 2.4)) - 0.055, ckSL * 12.92, ckSL <= float3(0.0031308));
        float3 ckDv = ckPe - ckSe;
        float3 ckKs = float3(245.62, 172.26, 200.68) - ckSe;
        float ckAk = dot(ckDv, ckKs) / max(1e-6, dot(ckKs, ckKs));
        float ckRes = length(ckDv - clamp(ckAk, 0.0, 1.0) * ckKs);
        float3 ckAd = ckDv / min(-ckSe, float3(-1e-3));
        float3 ckAb = ckDv / max(float3(255.0) - ckSe, float3(1e-3));
        float3 ckAc = select(ckAb, ckAd, ckDv < float3(0.0));
        float ckCover = clamp(max(ckAc.r, max(ckAc.g, ckAc.b)), 0.0, 1.0);
        float3 ckF = ckSe + ckDv / max(ckCover, 1e-3);
        float ckFY = dot(ckF, float3(0.299, 0.587, 0.114)) / 255.0;
        float ckFm = min(ckF.r, min(ckF.g, ckF.b)) / 255.0;
        float ckTrust = max(1.0 - smoothstep(0.19, 0.25, ckFY), smoothstep(0.88, 0.95, ckFm));
        float ckOld = clamp(1.0 - length(ckDv) / 80.0, 0.0, 1.0);
        float ckBeta = (ckRes <= 20.0 && ckAk > -0.1 && ckAk < 1.1) ? 1.0 - clamp(ckAk, 0.0, 1.0) : mix(ckOld, 1.0 - ckCover, ckTrust);
        float ckShade = clamp(dot(ckSL, float3(0.2126, 0.7152, 0.0722)) / \(f1(skinYRef)), 0.40, 1.45);
        float3 ckP = in.ckVP;
        float3 ckVn = normalize(in.ckVN);
        float3 ckEye = normalize(-in.ckVE);
        float ckNV = min(abs(dot(ckVn, ckEye)), 1.0);
        float ckT = (\(f1(bodyTop)) - ckP.y) / \(f1(bodyHeight));
        float ckTh = atan2(ckP.x, ckP.z);
        float ckR = length(ckP.xz);
        float ckFx = ckP.x / 0.60;
        float ckFy = (ckP.y - 0.34) / 0.30;
        float ckFace = (1.0 - smoothstep(0.85, 1.15, ckFx * ckFx + ckFy * ckFy)) * smoothstep(0.05, 0.25, ckP.z);
        float3 ckBase = float3(1.0);
        float3 ckAdd = float3(0.0);
        float ckShadeMix = 1.0;
        float ckKeepTex = 1.0;
        \(pattern(style: style))
        \(bodyOutput(faceOff: faceOff))
        """
    }
}

// MARK: - 장식(뿔 · 귀 · 코 · 방울 · 발굽 · 꼬리)

/// 장식 조각의 구운 빛 모양(시안 `Look` — 앰비언트 · 반짝 세기 · 반짝 좁기 · 감싸기 · 가장자리 테 · 반짝 색).
package nonisolated struct ReindeerDecorLook: Sendable, Equatable {
    package var ambient: Double
    package var spec: Double
    package var gloss: Double
    package var wrap: Double
    package var rim: Double
    /// 반짝 색(선형) — 코 · 방울은 따뜻한 흰빛.
    package var tint: SIMD3<Double>

    package init(ambient: Double, spec: Double, gloss: Double, wrap: Double, rim: Double, tint: SIMD3<Double> = SIMD3(1, 1, 1)) {
        self.ambient = ambient
        self.spec = spec
        self.gloss = gloss
        self.wrap = wrap
        self.rim = rim
        self.tint = tint
    }
}

/// 장식 조각 하나의 모양 · 색(순수 — 맥 마감과 초상 생성기가 같은 조각 · 같은 굽기로 노드를 만든다). 좌표는 몸 메시 노드의 물체 좌표다.
/// 닫힘(pos · albedo)은 값만 잡은 순수 함수라 여러 코어 굽기(`ReindeerDecorBake.texture`)에서 같이 읽어도 안전하다(`@unchecked Sendable`).
package nonisolated struct ReindeerDecorPiece: @unchecked Sendable {
    package let name: String
    package let nu: Int
    package let nv: Int
    package let closedU: Bool
    package let texW: Int
    package let texH: Int
    /// (u, v) → 물체 좌표 점.
    package let pos: (Float, Float) -> SIMD3<Float>
    /// (u, v) → 선형 색.
    package let albedo: (Double, Double) -> SIMD3<Double>
    package let look: ReindeerDecorLook
}

/// 몸 메시 겉면을 재는 자리 넷(맥은 `SCNNode.hitTestWithSegment`, 시험은 타원체 식 — 장식 자리 식은 여기 한 곳).
package nonisolated struct ReindeerBodyProbe {
    /// 몸 윗면 (x, z) 의 겉 점과 바깥(위) 법선(시안 crownPoint — 위에서 아래로 쏜 선의 가장 높은 맞힘).
    package var crown: (Float, Float) -> (SIMD3<Float>, SIMD3<Float>)?
    /// 몸 옆면 (sign 쪽 바깥, y, z) 의 겉 점(시안 hrHitSide — (sign·2, y, z) → (0, y, z) 의 가장 바깥 맞힘).
    package var side: (Float, Float, Float) -> SIMD3<Float>?
    /// 몸 앞면 (x, y) 의 겉 점(시안 hrHitFront — 가장 앞 맞힘).
    package var front: (Float, Float) -> SIMD3<Float>?
    /// 몸 뒷면 높이 y 의 겉 점과 바깥(뒤) 법선(시안 surfaceHit((0, y, −3) → (0, y, 3)) — 뒤에서 처음 닿는 곳).
    package var back: (Float) -> (SIMD3<Float>, SIMD3<Float>)?

    package init(crown: @escaping (Float, Float) -> (SIMD3<Float>, SIMD3<Float>)?, side: @escaping (Float, Float, Float) -> SIMD3<Float>?,
                 front: @escaping (Float, Float) -> SIMD3<Float>?, back: @escaping (Float) -> (SIMD3<Float>, SIMD3<Float>)?) {
        self.crown = crown
        self.side = side
        self.front = front
        self.back = back
    }
}

/// 순록 장식 — 시안의 rdAntlers · rdEars · rdNose · rdJingleBell · rdHooves · rdTail 그대로(이름만 `check.reindeer.*`).
package nonisolated enum ReindeerAingDecor {
    /// 장식 루트 노드 이름(얼굴 탐색 · 몸 클릭 · 상자 계산이 뺀다 — 맥 `AingDecor.rootNames`).
    package static let decorNodeName = "check.reindeerDecor"
    package static let namePrefix = "check.reindeer."

    // 뿔(시안 RdAntler 기본값) — 정수리 (±x, z) 에서 바깥 위로 굽은 줄기 + 안쪽 위로 솟은 가지 둘.
    package static let antlerX: Float = 0.24
    package static let antlerZ: Float = -0.03
    package static let antlerScale: Float = 1.08
    package static let antlerRootRadius: Float = 0.043
    package static let antlerColor = 0xCB9B69
    package static let antlerTip = 0xF2E1C4
    static let antlerLean: Float = 0.22
    static let antlerLook = ReindeerDecorLook(ambient: 0.62, spec: 0.45, gloss: 32, wrap: 0.45, rim: 0.18)
    // 귀(시안 rdEars — 1.15 배 · 옆 아래로 17°).
    package static let earY: Float = 0.50
    package static let earZ: Float = 0.05
    static let earLength: Float = 0.2415, earWidth: Float = 0.106, earThick: Float = 0.030, earLift: Float = -0.30
    package static let earInner = 0xF3B4A8
    // 코(시안 rdNose — 얼굴 가운데 · 눈과 입 사이).
    package static let noseY = Float(ReindeerAingShader.noseY)
    package static let noseRadius: Float = 0.063
    // 금방울 셋(시안 rdJingleBell — 목 띠 아래 가운데 · 양옆).
    package static let bells: [(x: Float, y: Float, r: Float, name: String)] = [(0, -0.135, 0.082, "bellC"), (0.25, -0.118, 0.066, "bellR"),
                                                                               (-0.25, -0.118, 0.066, "bellL")]
    package static let bellColor = 0xF0BE3E
    // 발굽 둘(시안 rdHooves 기본값) · 꼬리(시안 rdTail 기본값).
    package static let hoofColor = 0x4B3024
    static let hoofX: Float = 0.23, hoofY: Float = -0.80, hoofZ: Float = 0.30
    package static let tailY: Float = -0.36
    package static let tailColor = 0xF6EEDF

    // MARK: 도우미(시안 rgFrame · rdBlob · hrTube · rgCap · rgOut)

    /// 자기 좌표 틀: 원점 o · x 축 = xAxis · z 는 zRef 쪽(직교화) · y = z × x.
    static func frame(_ o: SIMD3<Float>, x xAxis: SIMD3<Float>, zRef: SIMD3<Float>) -> simd_float4x4 {
        let x = simd_normalize(xAxis)
        let z = simd_normalize(zRef - x * simd_dot(zRef, x))
        let y = simd_cross(z, x)
        return simd_float4x4(columns: (SIMD4(x, 0), SIMD4(y, 0), SIMD4(z, 0), SIMD4(o, 1)))
    }

    static func apply(_ m: simd_float4x4, _ p: SIMD3<Float>) -> SIMD3<Float> {
        let q = m * SIMD4<Float>(p.x, p.y, p.z, 1)
        return SIMD3(q.x, q.y, q.z)
    }

    static func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * min(max(t, 0), 1) }

    static func smooth(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = min(max((x - e0) / (e1 - e0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func lin(_ hex: Int) -> SIMD3<Double> { ReindeerAingShader.linear(hex) }

    /// 몸 겉면 법선(대략 — 몸 가운데에서 바깥, 시안 rgOut).
    static func out(_ p: SIMD3<Float>) -> SIMD3<Float> { simd_normalize(p - SIMD3<Float>(0, -0.04, 0)) }

    /// 관 끝을 둥글게 닫는 반지름(끝 `end` 몫 — 시안 rgCap).
    static func cap(_ v: Float, _ r: Float, end: Float = 0.10) -> Float {
        v > 1 - end ? r * (max(0, 1 - pow((v - (1 - end)) / end, 2))).squareRoot() : r
    }

    static func bezier(_ p0: SIMD2<Float>, _ p1: SIMD2<Float>, _ p2: SIMD2<Float>, _ p3: SIMD2<Float>, _ t: Float) -> SIMD2<Float> {
        let a = 1 - t
        return a * a * a * p0 + 3 * a * a * t * p1 + 3 * a * t * t * p2 + t * t * t * p3
    }

    /// 바깥을 보는 (초)타원체 조각(시안 rdBlob). albedo 는 자기 단위 좌표(−1…1)를 받는다.
    static func blob(_ name: String, frame: simd_float4x4 = matrix_identity_float4x4, c: SIMD3<Float>, r: SIMD3<Float>,
                     rot: simd_quatf = simd_quatf(angle: 0, axis: SIMD3(0, 1, 0)), e: Float = 1, look: ReindeerDecorLook,
                     nu: Int = 64, nv: Int = 40, tex: Int = 256, albedo: @escaping (SIMD3<Float>) -> SIMD3<Double>) -> ReindeerDecorPiece {
        func C(_ w: Float) -> Float { let c = cos(w); return (c < 0 ? -1 : 1) * pow(abs(c), e) }
        func S(_ w: Float) -> Float { let s = sin(w); return (s < 0 ? -1 : 1) * pow(abs(s), e) }
        let local: (Float, Float) -> SIMD3<Float> = { u, v in
            let eta = -Float.pi / 2 + Float.pi * v, om = Float.pi - 2 * Float.pi * u
            return SIMD3(C(eta) * C(om), S(eta), C(eta) * S(om))
        }
        let m3 = simd_float3x3(rot)
        return ReindeerDecorPiece(name: namePrefix + name, nu: nu, nv: nv, closedU: true, texW: tex, texH: tex,
                                  pos: { u, v in apply(frame, c + m3 * (local(u, v) * r)) },
                                  albedo: { u, v in albedo(local(Float(u), Float(v))) }, look: look)
    }

    /// 중심선 c · 반지름 r 의 관 위 점(시안 hrTube — 기준 축 (0, 0, 1)).
    static func tubeSurface(_ c: @escaping (Float) -> SIMD3<Float>, _ r: @escaping (Float) -> Float) -> (Float, Float) -> SIMD3<Float> {
        { u, v in
            let e: Float = 1e-3
            let va = max(v - e, 0), vb = min(v + e, 1)
            var t = c(vb) - c(va)
            if simd_length(t) < 1e-8 { t = SIMD3(0, 1, 0) }
            t = simd_normalize(t)
            var a = simd_cross(t, SIMD3<Float>(0, 0, 1))
            if simd_length(a) < 1e-4 { a = simd_cross(t, SIMD3<Float>(1, 0, 0)) }
            a = simd_normalize(a)
            let b = simd_cross(t, a)
            let ang = 2 * Float.pi * u
            return c(v) + r(v) * (cos(ang) * a + sin(ang) * b)
        }
    }

    /// 관 조각(시안 rgTube — 둘레 28 · 텍스처 64×256).
    static func tube(_ name: String, frame: simd_float4x4 = matrix_identity_float4x4, path: @escaping (Float) -> SIMD3<Float>,
                     rad: @escaping (Float) -> Float, look: ReindeerDecorLook, nu: Int = 28, nv: Int = 64,
                     albedo: @escaping (Double, Double) -> SIMD3<Double>) -> ReindeerDecorPiece {
        ReindeerDecorPiece(name: namePrefix + name, nu: nu, nv: nv, closedU: true, texW: 64, texH: 256,
                           pos: tubeSurface({ v in apply(frame, path(v)) }, rad), albedo: albedo, look: look)
    }

    // MARK: 조각

    /// 뿔 한 짝(몸에서 자라난 갈래 뿔 — 시안 rdAntlers(RdAntler())): 줄기(위 바깥으로 솟다가 바깥으로 눕고 끝이 다시 위로) + 안쪽 위로 솟은 가지 둘.
    /// `crown` · `normal` = 몸 윗면 (side × antlerX, antlerZ) 의 겉 점과 바깥 법선. side = +1 오른쪽 · −1 왼쪽.
    package static func antler(side: Float, crown p: SIMD3<Float>, normal n: SIMD3<Float>) -> [ReindeerDecorPiece] {
        let tag = side > 0 ? "R" : "L"
        let start = p - n * 0.035
        let O = simd_normalize(SIMD3<Float>(side, 0, -0.18))           // 바깥(살짝 뒤)
        let U = simd_normalize(SIMD3<Float>(0, 1, -antlerLean))        // 위(살짝 뒤로 젖힘)
        let s = antlerScale
        func W(_ q: SIMD2<Float>) -> SIMD3<Float> { start + O * q.x + U * q.y }
        let P0 = SIMD2<Float>(0, 0), P1 = SIMD2<Float>(0.10, 0.13) * s, P2 = SIMD2<Float>(0.27, 0.15) * s, P3 = SIMD2<Float>(0.31, 0.37) * s
        let beam: (Float) -> SIMD2<Float> = { v in bezier(P0, P1, P2, P3, v) }
        let cb = lin(antlerColor), ct = lin(antlerTip)
        // k: 0 = 뿌리 … 1 = 끝.
        let shade: (Double) -> SIMD3<Double> = { k in mix(cb, ct, smooth(0.10, 1.0, k)) }
        let r0 = antlerRootRadius * s
        var pieces = [tube("antlerBeam" + tag, path: { v in W(beam(v)) }, rad: { v in cap(v, r0 * (1.15 - 0.55 * v), end: 0.07) },
                           look: antlerLook, nv: 90) { _, v in shade(v) }]
        let tines: [(t: Float, dir: SIMD2<Float>, length: Float)] = [(0.38, SIMD2(-0.18, 1), 0.16), (0.70, SIMD2(-0.02, 1), 0.13)]
        for (k, tine) in tines.enumerated() {
            let root = beam(tine.t)
            let dir = simd_normalize(tine.dir)
            let L = tine.length * s
            let rr = r0 * (1.15 - 0.55 * tine.t) * 0.78
            pieces.append(tube("antlerTine\(k)" + tag, path: { v in
                // 살짝 바깥으로 휘며 솟는다.
                W(root - dir * (rr * 0.6) + dir * (L * v) + SIMD2<Float>(0.025 * v * v, 0) * s)
            }, rad: { v in cap(v, rr * (1.0 - 0.40 * v), end: 0.16) }, look: antlerLook, nv: 48) { _, v in shade(Double(tine.t) * 0.5 + v * 0.5) })
        }
        return pieces
    }

    /// 귀 한 짝(뿔 아래 옆으로 · 살짝 아래로 늘어짐 — 시안 rdEar): 겉은 털색, 앞을 보는 안쪽 면은 분홍. `root` = 몸 옆면 (sign, earY, earZ) 의 겉 점.
    package static func ear(sign: Float, root: SIMD3<Float>) -> ReindeerDecorPiece {
        let dir = simd_normalize(SIMD3<Float>(sign * cos(earLift), sin(earLift), 0.22))
        let sideAxis = simd_normalize(simd_cross(dir, SIMD3<Float>(0, 0, 1)))
        let nrm = -simd_normalize(simd_cross(sideAxis, dir))
        let length = earLength, width = earWidth, thick = earThick
        let co = lin(ReindeerAingShader.fur), ci = lin(earInner)
        return ReindeerDecorPiece(name: namePrefix + "ear" + (sign > 0 ? "R" : "L"), nu: 48, nv: 48, closedU: true, texW: 128, texH: 128,
                                  pos: { u, v in
                                      let a = 2 * Float.pi * u
                                      let prof = sin(Float.pi * min(max(v, 0.0001), 0.9999))
                                      let w = width * pow(prof, 0.65) * (1 - 0.20 * v)
                                      let t = thick * pow(prof, 0.65)
                                      return root + dir * (length * v - 0.03) + sideAxis * (w * cos(a)) + nrm * (t * sin(a))
                                  },
                                  albedo: { u, v in
                                      let a = 2 * Double.pi * u
                                      // 앞을 보는 면은 sin(a) < 0 쪽(감김을 바로잡은 시안 그대로).
                                      let k = smooth(0.15, 0.45, -sin(a)) * (1 - smooth(0.55, 0.80, abs(cos(a)))) * smooth(0.12, 0.25, v)
                                          * (1 - smooth(0.78, 0.90, v))
                                      return co + (ci - co) * k
                                  },
                                  look: ReindeerDecorLook(ambient: 0.64, spec: 0.22, gloss: 20, wrap: 0.45, rim: 0.15))
    }

    /// 코(얼굴 가운데 · 눈과 입 사이 — 시안 rdNose): 윤 나는 공 + 작은 흰 반짝. 색은 코 모양이 정한다. `root` = 몸 앞면 (0, noseY) 의 겉 점.
    package static func nose(style: ReindeerNoseStyle, root p: SIMD3<Float>) -> [ReindeerDecorPiece] {
        let r = noseRadius
        let n = out(p)
        let c = p + n * (r * 0.45)
        let base = lin(style.noseColor), deep = lin(style.noseDeep)
        let ball = blob("nose", c: c, r: SIMD3(r * 1.15, r * 0.95, r * 0.88),
                        look: ReindeerDecorLook(ambient: 0.74, spec: 0.95, gloss: 60, wrap: 0.35, rim: 0.30, tint: lin(0xFFEAEA)), nu: 72, nv: 48) { q in
            mix(base, deep, Double(max(-q.y, 0)) * 0.55)
        }
        let hi = blob("noseHi", c: c + n * (r * 0.66) + SIMD3(-r * 0.36, r * 0.40, 0), r: SIMD3(r * 0.28, r * 0.20, r * 0.10),
                      look: ReindeerDecorLook(ambient: 1.0, spec: 0, gloss: 4, wrap: 1, rim: 0)) { _ in SIMD3(1, 0.97, 0.97) }
        return [ball, hi]
    }

    /// 금방울 하나(둥근 방울: 금 공 + 가로 이음선 + 아래 갈라진 틈 + 위 고리 — 시안 rdJingleBell). `root` = 몸 앞면 (x, y) 의 겉 점.
    package static func bell(root p: SIMD3<Float>, r: Float, name: String) -> [ReindeerDecorPiece] {
        let n = out(p)
        let c = p + n * (r * 0.70)
        let g = lin(bellColor), dk = lin(0x6A4508), seam = lin(bellColor) * 0.72
        let look = ReindeerDecorLook(ambient: 0.50, spec: 0.95, gloss: 46, wrap: 0.35, rim: 0.28, tint: lin(0xFFF2C8))
        // 공의 '앞' = 몸 바깥(n).
        let f = frame(c, x: simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), n)), zRef: n)
        let ball = blob(name, frame: f, c: .zero, r: SIMD3(repeating: r), look: look, nu: 56, nv: 40) { q in
            if abs(q.y) < 0.05 { return seam }
            if q.z > 0.15 && abs(q.y + 0.42) < 0.075 && abs(q.x) < 0.62 { return dk }
            if q.z > 0.15 && simd_length(SIMD2<Float>(abs(q.x) - 0.62, q.y + 0.42)) < 0.13 { return dk }
            return g
        }
        let loop = tube(name + "Loop", frame: f, path: { v in
            let a = Float.pi * (0.15 + 0.70 * v)
            return SIMD3(0, r * 0.92 + r * 0.32 * sin(a), r * 0.32 * cos(a) - r * 0.10)
        }, rad: { _ in r * 0.12 }, look: look) { _, _ in g }
        return [ball, loop]
    }

    /// 발굽 둘(몸 아래 앞 · 둥근 발굽 + 가운데 갈라진 선 — 시안 rdHooves).
    package static func hooves() -> [ReindeerDecorPiece] {
        [Float(1), -1].map { side in
            let f = frame(SIMD3(side * hoofX, hoofY, hoofZ), x: SIMD3(side * 0.22, 0, 1), zRef: SIMD3(0, 1, 0))
            let c = lin(hoofColor), d = lin(hoofColor) * 0.55
            return blob("hoof" + (side > 0 ? "R" : "L"), frame: f, c: .zero, r: SIMD3(0.120, 0.105, 0.065),
                        look: ReindeerDecorLook(ambient: 0.60, spec: 0.55, gloss: 40, wrap: 0.40, rim: 0.15)) { q in
                (q.x > 0.15 && abs(q.y) < 0.075 && q.z > -0.4) ? d : c
            }
        }
    }

    /// 짧은 꼬리(엉덩이 뒤 · 솜뭉치처럼 위로 살짝 들림 — 시안 rdTail). `root` · `normal` = 몸 뒷면 높이 tailY 의 겉 점과 바깥(뒤) 법선.
    package static func tail(root p: SIMD3<Float>, normal n: SIMD3<Float>) -> ReindeerDecorPiece {
        let c = lin(tailColor)
        return blob("tail", c: p + n * 0.045 + SIMD3(0, 0.03, 0), r: SIMD3(0.105, 0.125, 0.085),
                    rot: simd_quatf(angle: 0.45, axis: SIMD3(1, 0, 0)),
                    look: ReindeerDecorLook(ambient: 0.70, spec: 0.20, gloss: 14, wrap: 0.55, rim: 0.12)) { _ in c }
    }

    /// 장식 전부(시안 순서 — 뿔 오른쪽 · 왼쪽 → 귀 둘 → 코 · 반짝 → (R1B: 금방울 셋) → 발굽 둘 → 꼬리). 몸 자리를 하나라도 못 재면 nil(장식 없이 선다).
    package static func pieces(style: ReindeerNoseStyle = ReindeerAingArt.noseStyle, probe: ReindeerBodyProbe) -> [ReindeerDecorPiece]? {
        var out: [ReindeerDecorPiece] = []
        for side in [Float(1), -1] {
            guard let crown = probe.crown(side * antlerX, antlerZ) else { return nil }
            out += antler(side: side, crown: crown.0, normal: crown.1)
        }
        for sign in [Float(1), -1] {
            guard let root = probe.side(sign, earY, earZ) else { return nil }
            out.append(ear(sign: sign, root: root))
        }
        guard let noseRoot = probe.front(0, noseY) else { return nil }
        out += nose(style: style, root: noseRoot)
        if style.hasCollarBells {
            for b in bells {
                guard let root = probe.front(b.x, b.y) else { return nil }
                out += bell(root: root, r: b.r, name: b.name)
            }
        }
        out += hooves()
        guard let back = probe.back(tailY) else { return nil }
        out.append(tail(root: back.0, normal: back.1))
        return out
    }

    /// 장식 조각 이름(순서 그대로) — 시험 · 맥 마감이 같은 목록을 본다.
    package static func pieceNames(style: ReindeerNoseStyle) -> [String] {
        let antlers = ["R", "L"].flatMap { ["antlerBeam\($0)", "antlerTine0\($0)", "antlerTine1\($0)"] }
        let bellNames = style.hasCollarBells ? bells.flatMap { [$0.name, $0.name + "Loop"] } : []
        return (antlers + ["earR", "earL", "nose", "noseHi"] + bellNames + ["hoofR", "hoofL", "tail"]).map { namePrefix + $0 }
    }
}

// MARK: - 장식 굽기(메시 · 빛을 구운 텍스처) — 맥 마감과 초상 생성기가 같은 값을 쓴다

/// 장식 조각 → 삼각형 메시와 몸 공간 고정 빛을 구운 텍스처(시안 `pieceNode` · `lit` 그대로 — 위 · 앞 · 살짝 왼쪽 주광 + 오른쪽 보조 반짝 + 가장자리 테).
package nonisolated enum ReindeerDecorBake {
    static let keyLight = simd_normalize(SIMD3<Double>(-0.30, 0.85, 0.45))
    static let viewLight = simd_normalize(SIMD3<Double>(0, 0.30, 1))
    static let fillLight = simd_normalize(SIMD3<Double>(0.70, 0.25, 0.65))

    /// 선형 색 하나에 빛을 굽는다(반짝 · 테는 `look.tint` 로 물든다).
    package static func lit(_ albedo: SIMD3<Double>, _ n: SIMD3<Double>, _ look: ReindeerDecorLook) -> SIMD3<Double> {
        let ndl = simd_dot(n, keyLight)
        let diff = min(max((ndl + look.wrap) / (1 + look.wrap), 0), 1)
        let ao = 1 - 0.22 * max(-n.y, 0)
        var c = albedo * (look.ambient + (1 - look.ambient) * diff) * ao
        let h = simd_normalize(keyLight + viewLight)
        c += look.tint * (pow(max(simd_dot(n, h), 0), look.gloss) * look.spec)
        let h2 = simd_normalize(fillLight + viewLight)
        c += look.tint * (pow(max(simd_dot(n, h2), 0), look.gloss * 1.4) * look.spec * 0.35)
        if look.rim > 0 {
            // 식을 둘로 나눴다 — 옛 컴파일러(GitHub 맥 러너 Xcode 26.6 릴리스 빌드)가 한 줄 식의 타입 검사를 시간 안에 못 끝냈다.
            // 연산 순서는 그대로다((색) × (테 세기)) — 구운 값이 한 비트도 안 바뀐다.
            let rimColor: SIMD3<Double> = albedo * 1.8 + look.tint * 0.15
            let rimAmount: Double = pow(1 - max(simd_dot(n, viewLight), 0), 3) * look.rim
            c += rimColor * rimAmount
        }
        return simd_clamp(c, .zero, SIMD3(repeating: 1))
    }

    /// 곡면 법선(u · v 편미분의 외적 — 극점은 조금 비켜 잰다).
    package static func normal(_ piece: ReindeerDecorPiece, _ u: Float, _ v: Float) -> SIMD3<Float> {
        func at(_ vv: Float) -> SIMD3<Float> {
            let e: Float = 1e-3
            let u0 = piece.closedU ? u - e : max(u - e, 0), u1 = piece.closedU ? u + e : min(u + e, 1)
            let v0 = max(vv - e, 0), v1 = min(vv + e, 1)
            return simd_cross(piece.pos(u1, vv) - piece.pos(u0, vv), piece.pos(u, v1) - piece.pos(u, v0))
        }
        var n = at(v)
        var nudge: Float = 0.004
        while simd_length(n) < 1e-9 && nudge < 0.1 {
            n = at(v < 0.5 ? v + nudge : v - nudge)
            nudge *= 2
        }
        return simd_length(n) < 1e-12 ? SIMD3(0, 1, 0) : simd_normalize(n)
    }

    /// 격자 메시(정점 (nu+1)(nv+1) · 삼각형 2·nu·nv).
    package struct Mesh: Sendable {
        package var positions: [SIMD3<Float>]
        package var normals: [SIMD3<Float>]
        package var uvs: [SIMD2<Float>]
        package var indices: [UInt32]
    }

    package static func mesh(_ piece: ReindeerDecorPiece) -> Mesh {
        var m = Mesh(positions: [], normals: [], uvs: [], indices: [])
        for j in 0...piece.nv { for i in 0...piece.nu {
            let u = Float(i) / Float(piece.nu), v = Float(j) / Float(piece.nv)
            m.positions.append(piece.pos(u, v))
            m.normals.append(normal(piece, u, v))
            m.uvs.append(SIMD2(u, v))
        } }
        let row = UInt32(piece.nu + 1)
        for j in 0..<UInt32(piece.nv) { for i in 0..<UInt32(piece.nu) {
            let a = j * row + i, b = a + 1, c = a + row, d = c + 1
            m.indices += [a, b, c, b, d, c]
        } }
        return m
    }

    static func srgbByte(_ v: Double) -> UInt8 {
        let c = min(max(v, 0), 1)
        let s = c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
        return UInt8(max(0, min(255, (s * 255).rounded())))
    }

    /// 텍스처(texW × texH RGBA · sRGB · 불투명, 위 행부터) — 텍셀마다 albedo 2×2 표본 평균에 그 자리 법선의 빛을 굽는다. 행을 나눠 여러 코어로 굽는다.
    package static func texture(_ piece: ReindeerDecorPiece) -> [UInt8] {
        let w = piece.texW, h = piece.texH
        let rows = ReindeerRowBuffer(height: h)
        DispatchQueue.concurrentPerform(iterations: h) { y in
            var line = [UInt8](repeating: 255, count: w * 4)
            for x in 0..<w {
                var acc = SIMD3<Double>(0, 0, 0)
                for sy in 0..<2 { for sx in 0..<2 {
                    let u = (Double(x) + 0.25 + 0.5 * Double(sx)) / Double(w), v = (Double(y) + 0.25 + 0.5 * Double(sy)) / Double(h)
                    acc += piece.albedo(u, v)
                } }
                let u = Float((Double(x) + 0.5) / Double(w)), v = Float((Double(y) + 0.5) / Double(h))
                let nf = normal(piece, u, v)
                let c = lit(acc / 4, simd_normalize(SIMD3<Double>(Double(nf.x), Double(nf.y), Double(nf.z))), piece.look)
                line[x * 4] = srgbByte(c.x); line[x * 4 + 1] = srgbByte(c.y); line[x * 4 + 2] = srgbByte(c.z)
            }
            rows.set(y, line)
        }
        return rows.joined()
    }
}

/// 행 단위 굽기 결과를 모으는 자리(여러 코어가 다른 행을 쓴다 — 잠금으로만 지킨다).
private final class ReindeerRowBuffer: @unchecked Sendable {
    private var rows: [[UInt8]]
    private let lock = NSLock()

    init(height: Int) {
        rows = Array(repeating: [], count: height)
    }

    func set(_ y: Int, _ line: [UInt8]) {
        lock.lock(); rows[y] = line; lock.unlock()
    }

    func joined() -> [UInt8] {
        lock.lock(); defer { lock.unlock() }
        return rows.flatMap { $0 }
    }
}

// MARK: - 얻는 길 — 크리스마스 근무 미션(이벤트 보상)

/// 순록 아잉이를 얻는 크리스마스 근무 미션의 계약 값 · 잠긴 칸 글자(순수 — 맥 · 폰이 같은 글자를 쓴다). 서버 정본은 이벤트 미션
/// (`achievements_status().event_missions` · `event_mission_claim(p_key, p_protocol)` — 저장소 밖 초안 `reindeer_aing_event.sql`)이고,
/// 미션 화면 줄 · 받기는 `EventMissions.swift`(코어) · `CheckEventMissionRows.swift`(맥)다.
/// 여기는 상점 · 고르기의 잠긴 칸이 **판매로 읽히지 않게** 하는 글자와 날짜만 둔다(생성기가 이 파일만 같이 컴파일한다 — Foundation 만).
package enum ReindeerAingEvent {
    /// 서버 이벤트 미션 키.
    package static let missionKey = "xmas2026_work20"
    /// 상점 · 고르기 잠긴 칸의 아래 줄(자물쇠 옆).
    package static let lockedCaption = "크리스마스 이벤트"
    /// 기간 중(2026-12-14 ~ 12-25 KST) 잠긴 칸을 눌렀을 때 · 말풍선 — 얻는 길.
    package static let lockedHintDuring = "12/14~12/25 근무 20시간이면 받아요"
    /// 기간이 끝난 뒤(2026-12-26 00:00 KST ~) — 이제 얻는 길이 없다. 무엇의 보상이었는지만 말한다.
    package static let lockedHintAfter = "2026 크리스마스 이벤트 보상이에요"

    /// 기간 시작 2026-12-14 00:00 KST(포함) — 서버 정의표 `starts_at` 과 같은 순간.
    package static let startsAt = Date(timeIntervalSince1970: 1_797_174_000)
    /// 기간 끝 2026-12-26 00:00 KST(제외) — 서버 `ends_at`. 이 순간부터 잠긴 칸 글자가 '보상이에요'로 바뀐다.
    package static let endsAt = Date(timeIntervalSince1970: 1_798_210_800)
    /// 받기 마감 2027-01-01 00:00 KST(제외) — 서버 `claim_until`(그 뒤엔 미션 줄이 사라진다).
    package static let claimUntil = Date(timeIntervalSince1970: 1_798_729_200)

    /// 잠긴 칸의 얻는 길 — 날짜로 고른다(기간 끝 전 = 기간 중 글자). 서버 행이 12-14 아침에 생기므로 그 전에는 칸 자체가 없다.
    package static func lockedHint(now: Date = Date()) -> String {
        now < endsAt ? lockedHintDuring : lockedHintAfter
    }
}
