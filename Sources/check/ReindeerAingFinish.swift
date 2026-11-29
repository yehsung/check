import AppKit
import CheckCore
import os
import SceneKit
import simd

// MARK: - 순록 아잉이 3D 마감 (크리스마스 근무 미션 보상 · 시안 R1 — 대표 #d_NIXcpCrxw7xF "근무 미션 · 12-14~25 · 맥 먼저")
//
// 원래 아잉 메시(aing.scn) · 원래 둥근 몸매 · 지느러미 팔 그대로다(팔을 접지 않는다 — 산타와 다르다). 마감은 넷이다(틀은 산타 `SantaAingFinish`):
//  ① 디퓨즈 합성 — 무지개와 같다(`RainbowAingFinish.rainbowDiffuse`). 깜빡임 · 졸기 · 울트라로 디퓨즈가 바뀌어도 몸 셰이더가 따라온다.
//  ② 몸 셰이더 — `ReindeerAingShader`(밤색 털 · 등 짙게 · 배 털 · 밝은 주둥이 — 코 모양에 따라 목 띠 · 금 줄 / 코 불빛). 얼굴 상자 안은 β 로
//     원본(눈 · 입 · 볼)을 지킨다. 출력은 시안 렌더러와 같은 선형 식이다.
//  ③ 장식 — 뿔 둘(줄기 + 가지 둘) · 귀 둘 · 코(+ 반짝) · (R1B: 금방울 셋) · 발굽 둘 · 꼬리(`ReindeerAingDecor.decorNodeName` — `AingDecor.rootNames` 에
//     더함: 얼굴 탐색 · 클릭 · 상자 계산이 뺀다). 모양 · 색 · 굽기는 CheckCore `ReindeerAingDecor` · `ReindeerDecorBake` 한 곳(초상 생성기와 같은 조각 ·
//     같은 텍스처). 몸 자리는 이 파일의 hitTest 넷(`probe`)이 잰다.
//  ④ 표식 — 캐릭터 노드의 빈 노드 `markerName`(엔진 `currentCharacterID` 가 가른다 — 같은 메시라 종류로 못 가른다).
// ★ 코 모양은 `ReindeerAingArt.noseStyle` 한 줄이 정한다(셰이더 · 장식이 함께 바뀐다). 초상 PNG 는 생성기를 다시 돌려 굽는다.
// ★ 프레이밍: 뿔 끝(≈ 1.13)이 산타 털 방울(≈ 1.08)보다 높아 몸만 보고 선 카메라 구도(모든 아잉 변형이 같다)에서 부유 꼭대기 · 요 ±40° 의 위
//   여백이 0.015 였다(케이크 · 산타 잣대 0.02 미만). 그래서 케이크처럼 캐릭터 노드만 `framingDrop` 만큼 내려 세운다(`apply` 가 건다 — 울트라
//   교체로 남의 씬에 서도 같이 따라간다 — 내린 뒤 부유 꼭대기 위 여백 0.038 · 요 ±40° 0.032 · 쉼 아래 0.279). 울트라는 산타처럼 엔진이 순록 자세
//   (`ReactionActions.UltraRagePose.reindeer` — extent × 0.14)로 더 내려 세운다(스트레치 위 0.032 · rage 양 끝 ≥ 0.100 · 아래 ≥ 0.150).
//   값 · 실측은 `framingDrop` · 그 자세 주석과 `ReindeerAingMac3DTests.framingKeepsTheAntlersInside`.
// ★ 장식 굽기는 프로세스당 코 모양마다 한 번이고 행을 나눠 여러 코어로 굽는다 — 원본을 한 번 만들고 씬마다 `clone()` 을 붙인다(산타와 같은 길).
enum ReindeerAingFinish {
    private static let logger = Logger(subsystem: "kingcheck", category: "character")

    /// "이 캐릭터 노드는 순록 아잉이다"의 표식 노드 이름(지오메트리 없는 빈 노드 — 몸 크기 계산에 안 낀다).
    static let markerName = "check.reindeerAing"
    static let decorNodeName = ReindeerAingDecor.decorNodeName

    static func shaderModifiers(style: ReindeerNoseStyle = ReindeerAingArt.noseStyle) -> [SCNShaderModifierEntryPoint: String] {
        [.geometry: ReindeerAingShader.geometry, .fragment: ReindeerAingShader.fragment(style: style)]
    }

    // MARK: - 번들 자원 · 그릴 수 있다

    static func resourceURL(_ name: String) -> URL? {
        CheckResources.bundle.url(forResource: name, withExtension: ReindeerAingArt.resourceExtension)
    }

    static func portraitURL(for mood: CheckMascotAssets.Mood) -> URL? {
        resourceURL(mood == .neutral ? ReindeerAingArt.neutralPortraitResourceName : ReindeerAingArt.negativePortraitResourceName)
    }

    /// 이 빌드가 순록 아잉이를 그릴 수 있는가(맥 = 초상 두 장 + 밝기 맵). 산타까지 서고 순록도 서야 능력 번호 12 가 나간다.
    static func isDrawable(fileManager: FileManager = .default) -> Bool {
        ReindeerAingArt.isDrawable(on: .mac) { name in
            guard let url = resourceURL(name) else { return false }
            return fileManager.fileExists(atPath: url.path)
        }
    }

    // MARK: - 몸 자리(hitTest 넷 — 시안 crownPoint · hrHitSide · hrHitFront · surfaceHit 그대로)

    static func vec(_ v: SCNVector3) -> SIMD3<Float> { SIMD3(Float(v.x), Float(v.y), Float(v.z)) }

    /// 몸 메시 노드의 물체 좌표로 겉면을 재는 자리 넷. 초상 생성기(`scripts/make-reindeer-aing.swift`)가 같은 선분 · 같은 고르기를 쓴다.
    static func probe(_ body: SCNNode) -> ReindeerBodyProbe {
        let options: [String: Any] = [SCNHitTestOption.backFaceCulling.rawValue: false]
        return ReindeerBodyProbe(
            crown: { x, z in
                let hits = body.hitTestWithSegment(from: SCNVector3(x, 3, z), to: SCNVector3(x, -3, z), options: options)
                guard let top = hits.max(by: { $0.localCoordinates.y < $1.localCoordinates.y }) else { return nil }
                var n = simd_normalize(vec(top.localNormal))
                if n.y < 0 { n = -n }
                return (vec(top.localCoordinates), n)
            },
            side: { sign, y, z in
                let hits = body.hitTestWithSegment(from: SCNVector3(sign * 2, y, z), to: SCNVector3(0, y, z), options: options)
                return hits.max(by: { abs($0.localCoordinates.x) < abs($1.localCoordinates.x) }).map { vec($0.localCoordinates) }
            },
            front: { x, y in
                let hits = body.hitTestWithSegment(from: SCNVector3(x, y, 2), to: SCNVector3(x, y, -2), options: options)
                return hits.max(by: { $0.localCoordinates.z < $1.localCoordinates.z }).map { vec($0.localCoordinates) }
            },
            back: { y in
                let a = SIMD3<Float>(0, y, -3)
                let hits = body.hitTestWithSegment(from: SCNVector3(0, y, -3), to: SCNVector3(0, y, 3), options: options)
                guard let h = hits.min(by: { simd_distance(vec($0.localCoordinates), a) < simd_distance(vec($1.localCoordinates), a) }) else { return nil }
                let p = vec(h.localCoordinates)
                var n = simd_normalize(vec(h.localNormal))
                if simd_dot(n, a - p) < 0 { n = -n }
                return (p, n)
            })
    }

    // MARK: - 장식

    /// 조각 하나 → 노드(메시 + 몸 공간 고정 빛을 구운 텍스처 — CheckCore `ReindeerDecorBake` 한 곳).
    static func node(_ piece: ReindeerDecorPiece) -> SCNNode {
        let mesh = ReindeerDecorBake.mesh(piece)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: mesh.positions.map { SCNVector3($0.x, $0.y, $0.z) }),
                                             SCNGeometrySource(normals: mesh.normals.map { SCNVector3($0.x, $0.y, $0.z) }),
                                             SCNGeometrySource(textureCoordinates: mesh.uvs.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) })],
                                   elements: [SCNGeometryElement(indices: mesh.indices, primitiveType: .triangles)])
        var px = ReindeerDecorBake.texture(piece)
        let w = piece.texW, h = piece.texH
        let image = px.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.diffuse.wrapS = piece.closedU ? .repeat : .clamp
        material.diffuse.wrapT = .clamp
        material.diffuse.mipFilter = .linear
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.name = piece.name
        return node
    }

    private static let templateLock = NSLock()
    nonisolated(unsafe) private static var templates: [ReindeerNoseStyle: SCNNode] = [:]

    /// 순록 장식 원본(프로세스당 코 모양마다 한 번 굽고 사본을 준다). 몸 메시 노드의 물체 좌표다. 자리를 못 재면 nil(장식 없이 선다).
    static func decorNode(body: SCNNode, style: ReindeerNoseStyle = ReindeerAingArt.noseStyle) -> SCNNode? {
        templateLock.lock(); defer { templateLock.unlock() }
        if let template = templates[style] { return template.clone() }
        guard let pieces = ReindeerAingDecor.pieces(style: style, probe: probe(body)) else {
            logger.error("reindeer finish: 장식 자리를 못 쟀다 — 장식 없이 선다")
            return nil
        }
        let root = SCNNode()
        root.name = decorNodeName
        for piece in pieces { root.addChildNode(node(piece)) }
        if !Thread.isMainThread { SCNTransaction.flush() }
        templates[style] = root
        return root.clone()
    }

    // MARK: - 프레이밍

    /// 순록 캐릭터 노드를 **아래로** 내려 세우는 양(모델 단위 — 부유 · 살랑은 이 자리를 중심으로 돈다. 케이크 `CakeAingFinish.framingDrop` 과 같은 길).
    /// 값: 부유 꼭대기 · 요 0 · ±40° 에서 뿔 위 끝이 프레임 위 가장자리에서 0.02 이상 떨어지고(내리기 전 0.021 · 0.015), 쉼 자세 발굽 아래 여백은
    /// 0.2 이상 남게(내리기 전 0.29) — 시험이 렌더로 둘 다 잰다.
    static let framingDrop: Float = 0.05

    // MARK: - 씬에 입히기

    /// 이 캐릭터 노드(아잉 메시)에 순록 마감을 입힌다: 디퓨즈 합성 · 몸 셰이더 · ckShadeMap · 장식 · 표식 · 프레이밍 내림(`framingDrop`).
    /// **unlit 정규화 뒤 · 감은 눈 노드 앞에** 불러야 한다(산타와 같은 순서). 그림 · 메시가 없으면 아무것도 안 바꾸고 false
    /// (보라 아잉이 그대로 선다 — 그 빌드는 능력 번호 12 를 보내지 않는다). `style` 은 시험이 네 모양을 갈아 보는 문이다(앱은 기본값).
    @discardableResult
    static func apply(to character: SCNNode, style: ReindeerNoseStyle = ReindeerAingArt.noseStyle) -> Bool {
        guard let shade = RainbowAingFinish.shadeImage() else {
            logger.error("reindeer finish: 밝기 맵이 없다 — 보라 아잉으로 선다")
            return false
        }
        // 먼저 다 구해 두고 나서 바꾼다 — 중간에 실패하면 반쯤 입힌 캐릭터가 남지 않게.
        var targets: [(node: SCNNode, material: SCNMaterial, composite: CGImage)] = []
        character.enumerateHierarchy { node, _ in
            guard !AingDecor.isDecor(node) else { return }
            for material in node.geometry?.materials ?? [] {
                guard let contents = material.diffuse.contents,
                      CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else { continue }
                let face = contents as! CGImage
                guard face.width >= 256, let composite = RainbowAingFinish.rainbowDiffuse(for: face) else { continue }
                targets.append((node, material, composite))
            }
        }
        guard let bodyNode = targets.first?.node else {
            logger.error("reindeer finish: 얼굴 재질을 못 찾았다 — 보라 아잉으로 선다")
            return false
        }
        guard let decor = decorNode(body: bodyNode, style: style) else { return false }
        let modifiers = shaderModifiers(style: style)
        for target in targets {
            target.material.diffuse.contents = target.composite
            target.material.shaderModifiers = modifiers
            target.material.setValue(SCNMaterialProperty(contents: shade), forKey: ReindeerAingShader.shadeMapKey)
        }
        // 장식은 **몸 메시 노드**의 자식이다(hitTest 가 그 노드의 물체 좌표로 자리를 잡았다).
        bodyNode.addChildNode(decor)
        let marker = SCNNode()
        marker.name = markerName
        character.addChildNode(marker)
        character.simdPosition.y -= framingDrop
        return true
    }

    /// 이 캐릭터 노드가 순록 아잉이인가(표식).
    static func isReindeer(_ character: SCNNode?) -> Bool {
        character?.childNode(withName: markerName, recursively: false) != nil
    }
}
