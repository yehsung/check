import AppKit
import CheckCore
import os
import SceneKit
import simd

// MARK: - 눈사람 아잉이 3D 마감 (A13 — 원격 그림 캐릭터, 시안 U12 '눈사람')
//
// 대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기". 정본 `.claude/feature-survey-1206/android/android-v14-a13-done.md`
// §5 · 5번: "맥은 걷는 몸(시안 U12 셰이더 `uSnow()`)이 그 빌드에 들어가야 원격 목록에 넣는다". 이 파일이 그 걷는 몸이다.
//
// 눈사람은 아잉과 **같은 메시**(aing.scn)다. 마감은 셋이다(틀은 흑우 `HwooAingFinish` 와 같다 — 장식 노드가 없다):
//
//  ① 디퓨즈 합성 — 무지개 · 흑우와 **같다**(`isGoldSkin(원본) ? aing_rainbow-shade.png : 원본`, 무지개 캐시 `RainbowAingFinish.rainbowDiffuse`).
//  ② 몸 셰이더 — `SnowBody.shaderModifiers`(geometry 는 흑우와 같은 식 + fragment) + 셰이더 인자 `ckShadeMap`. 무늬는 시안 `uSnow()` 그대로:
//     흰 몸(0xFBFCFF) + 넓고 약한 윤 · 하늘빛 테(hrSheen 0.35 · 0.05 · gloss 60 · 0xBFD6FF · 0.15) + 빨간 니트 목도리(ribbonWrap — 목 둘레 띠 +
//     오른쪽 앞으로 늘어진 끝, 지느러미 팔 뿌리에서 또렷이 끊는다) + 작은 하늘빛 눈송이(얼굴 둘레는 비운다). 얼굴 상자 안은 β 로 원본(눈 · 입 · 볼)을 지킨다.
//     출력은 시안 렌더러와 같은 선형 식(`ckLin + β · (ckCol − ckSL)` — 순록과 같은 꼴, 잔점 지우기는 없다).
//  ③ 표식 — 캐릭터 노드에 빈 노드 `markerName`(엔진 `currentCharacterID` 가 아잉과 가른다 — 같은 메시라 종류로 못 가른다).
//
// 초상은 번들에 **없다** — Storage `game-art/snowman/{neutral,negative}.png` 를 받아 쓰고, 받기 전 · 404 · 실패면 아잉 기본 초상이다(`SnowmanArt`).
// 무대 그림 · 장식 · 프레이밍 내림은 없다(장식이 없어 몸 상자 그대로 — 울트라 자세도 기본).
enum SnowmanAingFinish {
    private static let logger = Logger(subsystem: "kingcheck", category: "character")

    /// 캐릭터 id(공용 `RemoteArtCharacters.snowman` — 정확히 `aing_snowman`).
    static let characterID = RemoteArtCharacters.snowman.id

    /// 이 id 가 눈사람 아잉이인가(정확히 그 id 만 — 공백 · 대소문자를 봐주지 않는다).
    static func isSnowmanID(_ id: String?) -> Bool {
        id == characterID
    }

    /// 맥 카탈로그에 넣는 매니페스트(3D — 아잉 메시 + 이 마감). 코어 내장(`CharacterCatalog.builtIns`)에는 넣지 않는다:
    /// 내장 열은 세 기기가 같이 쓰고, 아이폰 · 안드로이드는 3D 몸 없이 초상만 그리므로 맥 카탈로그에만 둔다(`CharacterCatalog.load` 맥 쪽).
    static let manifest = CharacterManifest(id: characterID, displayName: RemoteArtCharacters.snowman.displayName, kind: .scene3D)

    /// "이 캐릭터 노드는 눈사람이다"의 표식 노드 이름(지오메트리 없는 빈 노드 — 몸 크기 계산에 안 낀다).
    static let markerName = "check.snowmanAing"

    /// 눈사람 몸 셰이더 — 시안 `uSnow()`(`~/.claude/projects/-Users-yesung-check/aing-later-drafts/renderer/parts-r5.swift.txt`) 그대로.
    enum SnowBody {
        static let bodyTop = 0.848950
        static let bodyHeight = 1.695736
        static let skinYRef = 0.56530
        static let shadeMapKey = "ckShadeMap"

        // 색(sRGB 16진) — 시안 U12.
        static let body = 0xFBFCFF          // 흰 몸
        static let rim = 0xBFD6FF           // 가장자리 하늘빛 테
        static let scarf = 0xE53950         // 빨간 니트 목도리
        static let scarfDeep = 0x8E1426     // 목도리 가장자리(두께감)
        static let scarfHi = 0xFFD0D6       // 목도리 반짝
        static let flake = 0xA8C8FF         // 눈송이

        /// 목도리(시안 ribbonWrap 인자 — 정수리 0 → 바닥 1 의 t · 반폭 t · 늘어진 끝 반폭 · 끝의 x).
        static let scarfBelt = 0.50
        static let scarfHalf = 0.045
        static let scarfTailHalf = 0.040
        static let scarfTailX = 0.20

        static func f1(_ v: Double) -> String { String(format: "%.5f", v) }
        static func f3v(_ v: SIMD3<Double>) -> String { String(format: "float3(%.5f, %.5f, %.5f)", v.x, v.y, v.z) }
        static func toLinear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        static func linear(_ hex: Int) -> SIMD3<Double> {
            SIMD3(toLinear(Double((hex >> 16) & 255) / 255), toLinear(Double((hex >> 8) & 255) / 255), toLinear(Double(hex & 255) / 255))
        }
        static func f3(_ hex: Int) -> String { f3v(linear(hex)) }

        /// geometry 단계 — 흑우와 같은 식(무늬 좌표 ckVP · 법선 ckVN(몸 감싸는 타원체) · 시선 ckVE). 정점은 옮기지 않는다.
        static let geometry = HwooAingFinish.HwooBody.geometry

        /// 흰 몸 + 윤(시안 `"ckBase = …; ckShadeMix = 1.0;" + hrSheen(0.35, 0.05, gloss: 60, rim: 0xBFD6FF, rimK: 0.15)`).
        static let snowBody = """
        // 눈사람 흰 몸
        ckBase = \(f3(body));
        ckShadeMix = 1.0;
        {
            float3 L = normalize(float3(-0.38, 0.55, 0.74));
            float s1 = pow(max(dot(ckVn, L), 0.0), 60.00000);
            float s2 = pow(max(dot(ckVn, L), 0.0), 8.0);
            float hiF = 1.0 - 0.85 * ckFace;
            ckAdd += float3(0.95, 0.95, 1.0) * (s1 * 0.35000 + s2 * 0.05000) * hiF;
            ckAdd += \(f3(rim)) * pow(1.0 - ckNV, 3.0) * 0.15000;
        }

        """

        /// 빨간 니트 목도리(시안 ribbonWrap(belt: 0.50, half: 0.045, vHalf: 0.040, vx: 0.20) — 목 둘레 띠 + 오른쪽 앞으로 늘어진 끝).
        static let scarfWrap = """
        // 목도리
        {
            float rbYq = (ckP.y + 0.06) / 0.832;
            float rbRb = 0.73 * sqrt(max(1.0 - rbYq * rbYq, 0.0));
            float rbSide = smoothstep(0.95, 1.15, abs(ckTh)) * (1.0 - smoothstep(2.00, 2.20, abs(ckTh)));
            float rbAx = ckR - rbRb;
            float rbAa = max(fwidth(rbAx), 1e-4);
            float rbArm = 1.0 - smoothstep(0.028 - rbAa, 0.028 + rbAa, rbAx) * rbSide;
            float rbD1 = abs(ckT - \(f1(scarfBelt))) * \(f1(bodyHeight)) - \(f1(scarfHalf * bodyHeight));
            float rbD2 = abs(ckP.x - (\(f1(scarfTailX)))) - \(f1(scarfTailHalf));
            float rbGate = max(1.0 - smoothstep(-0.07, -0.015, ckP.z), smoothstep(\(f1(scarfBelt - 0.004)), \(f1(scarfBelt + 0.004)), ckT));
            float rbA1 = max(fwidth(rbD1), 1e-4), rbA2 = max(fwidth(rbD2), 1e-4);
            float rbC1 = (1.0 - smoothstep(-rbA1, rbA1, rbD1)) * rbArm;
            float rbC2 = (1.0 - smoothstep(-rbA2, rbA2, rbD2)) * rbGate * rbArm;
            float rbCov = max(rbC1, rbC2);
            float rbSh = max((1.0 - smoothstep(0.0, 0.024, rbD1)) * step(0.0, rbD1) * rbArm,
                             (1.0 - smoothstep(0.0, 0.024, rbD2)) * step(0.0, rbD2) * rbGate * rbArm);
            ckBase *= 1.0 - 0.32 * rbSh * (1.0 - rbCov);
            float rbIn = (rbC1 >= rbC2) ? -rbD1 : -rbD2;
            float3 rbCol = mix(\(f3(scarfDeep)), \(f3(scarf)), smoothstep(0.0, 0.016, rbIn));
            rbCol = mix(rbCol, \(f3(scarf)) * 1.35 + 0.02, (1.0 - smoothstep(0.0025, 0.0055, abs(rbIn - 0.020))) * 0.55);
            float rbUnder = rbC2 * (1.0 - rbC1) * (1.0 - smoothstep(0.0, 0.035, rbD1));
            rbCol *= 1.0 - 0.40 * rbUnder;
            ckBase = mix(ckBase, rbCol, rbCov);
            ckAdd *= 1.0 - rbCov;
            ckShadeMix = mix(ckShadeMix, 0.85, rbCov);
            float3 rbL = normalize(float3(-0.38, 0.55, 0.74));
            float rbG1 = pow(max(dot(ckVn, rbL), 0.0), 34.0), rbG2 = pow(max(dot(ckVn, rbL), 0.0), 6.0);
            ckAdd += \(f3(scarfHi)) * rbCov * (rbG1 * 0.55 + rbG2 * 0.10 + pow(1.0 - ckNV, 3.0) * 0.14);
        }

        """

        /// 작은 눈송이(물체 좌표 격자 12칸마다 열둘에 하나꼴 · 얼굴 둘레는 비운다).
        static let snowflakes = """
        // 눈송이
        {
            float3 q = ckP * 12.0;
            float h = fract(sin(dot(floor(q), float3(127.1, 311.7, 74.7))) * 43758.5453);
            float d = length(fract(q) - 0.5);
            float flake = step(0.88, h) * (1.0 - smoothstep(0.05, 0.10, d)) * (1.0 - ckFace);
            ckBase = mix(ckBase, \(f3(flake)), flake * 0.8);
        }

        """

        /// 무늬 전부(시안 순서 그대로).
        static let pattern = snowBody + scarfWrap + snowflakes

        /// 몸 출력 — 시안 렌더러와 같은 선형 식(얼굴 상자 안은 β 로 원본을 지킨다).
        static let bodyOutput = """
        float3 ckCol = ckBase * mix(1.0, ckShade, ckShadeMix) + ckAdd;
        bool ckInFace = ckP.z > 0.30 && abs(ckP.x) < 0.58 && ckP.y > 0.08 && ckP.y < 0.62;
        float ckB = ckInFace ? ckBeta : 1.0;
        float3 ckOut = ckLin + ckB * (ckCol - ckSL);
        _output.color = float4(clamp(ckOut, float3(0.0), float3(1.0)), 1.0);
        """

        /// fragment 수정자 — 흑우 `HwooBody.fragment` 머리(디퓨즈 P · 피부 S · 피부 비율 β · 물체 좌표 값들)에 둘레각 ckTh · 수평 반지름 ckR 를 더했다
        /// (목도리가 지느러미 팔 뿌리를 가르는 데 쓴다 — 순록 목 띠와 같은 값).
        static let fragment = """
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
        \(pattern)
        \(bodyOutput)
        """

        static let shaderModifiers: [SCNShaderModifierEntryPoint: String] = [.geometry: geometry, .fragment: fragment]
    }

    // MARK: - 씬에 입히기

    /// 이 캐릭터 노드(아잉 메시)에 눈사람 마감을 입힌다: 얼굴 디퓨즈를 밝기 맵으로 합성하고(무지개 · 흑우와 같은 그림 · 같은 캐시), 그 재질에
    /// 몸 셰이더를 걸고 셰이더 인자(ckShadeMap)를 묶고, 표식을 단다. **unlit 정규화 뒤 · 감은 눈 노드 앞에** 불러야 한다(흑우와 같은 순서).
    /// 밝기 맵 · 얼굴 재질이 없으면 아무것도 바꾸지 않고 false(보라 아잉이 그대로 선다).
    @discardableResult
    static func apply(to character: SCNNode) -> Bool {
        guard let shade = RainbowAingFinish.shadeImage() else {
            logger.error("snowman finish: 밝기 맵이 없다 — 보라 아잉으로 선다")
            return false
        }
        var faces: [(material: SCNMaterial, composite: CGImage)] = []
        character.enumerateHierarchy { node, _ in
            guard !AingDecor.isDecor(node) else { return }
            for material in node.geometry?.materials ?? [] {
                guard let contents = material.diffuse.contents,
                      CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else { continue }
                let face = contents as! CGImage
                guard face.width >= 256, let composite = RainbowAingFinish.rainbowDiffuse(for: face) else { continue }
                faces.append((material, composite))
            }
        }
        guard !faces.isEmpty else {
            logger.error("snowman finish: 얼굴 재질을 못 찾았다 — 보라 아잉으로 선다")
            return false
        }
        for face in faces {
            face.material.diffuse.contents = face.composite
            face.material.shaderModifiers = SnowBody.shaderModifiers
            face.material.setValue(SCNMaterialProperty(contents: shade), forKey: SnowBody.shadeMapKey)
        }
        let marker = SCNNode()
        marker.name = markerName
        character.addChildNode(marker)
        return true
    }

    /// 이 캐릭터 노드가 눈사람인가(표식).
    static func isSnowman(_ character: SCNNode?) -> Bool {
        character?.childNode(withName: markerName, recursively: false) != nil
    }
}
