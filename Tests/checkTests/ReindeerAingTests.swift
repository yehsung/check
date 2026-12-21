import AppKit
import SceneKit
import Testing
@testable import check
@testable import CheckCore

// 순록 아잉이(크리스마스 근무 미션 보상 — 대표 #d_NIXcpCrxw7xF "근무 미션 · 12-14~25 · 맥 먼저").
//  ① 코어: 내장 열넷째 · 마감 .reindeer · 미션 보상(이벤트 — 판매 · 뽑기 · 선물 아님) · 능력 번호 12 는 산타까지 다 그리고 순록도 그릴 때만
//     (판정 자리는 `ShopWire.protocolVersion` 하나 — 순록 그림이 없으면 11) · 코 네 모양(상수 한 줄) · 셰이더 글자 · 장식 조각 · 장식 굽기.
//  ② 상점 · 고르기: 서버 행(gacha_only 표식)은 뽑기 전용 · 판매로 읽히지 않는다 · 잠긴 칸 '미션 보상' — 글자는 개발 아잉이 것이 아니다 ·
//     서버 행이 없으면 고르기에 안 선다(12-14 아침 서버 적용 전).
//  ③ 맥 3D: 실제 앱 씬에 순록 마감(무지개 합성 디퓨즈 + 순록 셰이더 + ckShadeMap + 장식 + 표식) · 렌더(이마 밤색 · 배 털 · 코 · 방울 · 목 띠 ·
//     발굽) · 코 네 모양 갈아 끼우기 · 엔진 교체 왕복 · 그릴 수 있다(번들 → 12) · 초상의 코 모양 = 상수 · 프레이밍(부유 · 울트라 순록 자세).
//  ④ 상표: 원작 캐릭터 이름(한 · 영)이 Sources · Tests · scripts · CHANGELOG 어디에도 없다.
// 증거 PNG: `CHECK_REINDEER_AING_EVIDENCE_DIR=<폴더>` — 정면 · 3/4 · 뒤 · 감은 눈 · 울트라(아잉과 나란히) · 코 네 모양.

@Suite struct ReindeerAingCoreTests {
    static let id = "aing_reindeer"

    static var macReindeerPortraitsInSourceTree: Bool {
        ReindeerAingArt.portraitResourceNames.allSatisfy(V0354CoreArtBaseline.macResourceExists)
    }
    /// 순록 그림이 다 소스 트리에 있는가 — 능력 번호 12 의 기준선(누적 사슬 시험이 이 값을 읽는다).
    static var macReindeerArtInSourceTree: Bool {
        ReindeerAingArt.requiredResourceNames(for: .mac).allSatisfy(V0354CoreArtBaseline.macResourceExists)
    }

    @Test("카탈로그: 순록 아잉이는 내장 열넷째(맨 끝) · 마감 .reindeer · 미션 보상(이벤트) · 선물 · 희귀 · 뽑기 · 조각 · 지역 · 산타 아님")
    func catalog() {
        #expect(CharacterCatalog.builtIns.last?.id == Self.id)
        #expect(CharacterCatalog.builtIns.count == 14)
        #expect(Array(CharacterCatalog.builtIns.map(\.id).suffix(2)) == ["aing_santa", Self.id], "산타(열셋째) 바로 뒤")
        #expect(CharacterCatalog.reindeerAingID == Self.id && ReindeerAingArt.characterID == Self.id)
        #expect(CharacterCatalog.builtInReindeerAing.displayName == "순록 아잉이" && ReindeerAingArt.displayName == "순록 아잉이")
        #expect(CharacterCatalog.builtInReindeerAing.kind == .scene3D)
        #expect(CharacterCatalog(entries: []).manifest(id: Self.id)?.kind == .scene3D)
        #expect(CharacterManifest.Finish(characterID: Self.id) == .reindeer)
        #expect(!CharacterManifest.Finish.reindeer.isRare && !CharacterManifest.Finish.reindeer.isCake)
        #expect(CharacterCatalog.isReindeerAing(Self.id))
        for near in ["aing_reindeer ", "AING_REINDEER", "reindeer", "aing_santa", "", nil] as [String?] {
            #expect(!CharacterCatalog.isReindeerAing(near), "\(String(describing: near))")
        }
        // 얻는 길: 미션 보상(이벤트) — 판매 · 뽑기 · 조각 · 선물이 아니다.
        #expect(CharacterCatalog.isMissionRewardBuiltIn(Self.id) && CharacterCatalog.isEventRewardBuiltIn(Self.id))
        #expect(!CharacterCatalog.isEventRewardBuiltIn(CharacterCatalog.devAingID) && CharacterCatalog.isMissionRewardBuiltIn(CharacterCatalog.devAingID),
                "개발 아잉이는 도전 미션(이벤트 아님) — 미션 보상은 그대로")
        #expect(!CharacterCatalog.isGiftOnlyBuiltIn(Self.id) && CharacterCatalog.giftKind(ofBuiltIn: Self.id) == nil)
        #expect(!CharacterCatalog.isGachaOnlyBuiltIn(Self.id) && !CharacterCatalog.isShardOnlyBuiltIn(Self.id))
        #expect(!CharacterCatalog.isRegionAing(Self.id) && !CharacterCatalog.isSantaAing(Self.id) && !CharacterCatalog.isDevAing(Self.id))
        #expect(CharacterCatalog.eventRewardBuiltInIDs == [Self.id])
        for list in [CharacterCatalog.birthdayGiftBuiltInIDs, CharacterCatalog.drinkGiftBuiltInIDs, CharacterCatalog.peperoGiftBuiltInIDs,
                     CharacterCatalog.regionGiftBuiltInIDs, CharacterCatalog.santaGiftBuiltInIDs, CharacterCatalog.giftOnlyBuiltInIDs,
                     CharacterCatalog.gachaOnlyBuiltInIDs, CharacterCatalog.shopBuiltInIDs, CharacterCatalog.devBuiltInIDs] {
            #expect(!list.contains(Self.id), "\(list)")
        }
        // 미션 보상은 개발 · 산타(12-21 산타 보스전 보상) · 순록 셋이다(내장 열을 거른 것과 같다).
        #expect(CharacterCatalog.builtIns.map(\.id).filter(CharacterCatalog.isMissionRewardBuiltIn)
                == [CharacterCatalog.devAingID, CharacterCatalog.santaAingID, Self.id])
    }

    @Test("능력 번호: 산타까지 + 순록 → 12 · 순록이 없으면 11 · 순록만 있고 산타가 빠지면 10(누적) · 순록만 → 0 · 폰 모양은 9 그대로")
    func protocolTwelve() {
        let upToSanta = ["robot", "aing_gold", "aing_rainbow", "aing_cake_strawberry", "aing_cake_choco", "aing_isul", "aing_pepero", "aing_hwoo",
                         "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa"]
        #expect(ShopWire.reindeerProtocol == 12)
        #expect(ShopWire.reindeerCharacterIDs == [Self.id])
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: upToSanta) == 11)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: upToSanta + [Self.id]) == 12)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: upToSanta.filter { $0 != "aing_santa" } + [Self.id]) == 10,
                "산타가 빠지면 순록이 있어도 12 는 커녕 11 도 못 보낸다")
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: upToSanta.filter { $0 != "aing_seoul" } + [Self.id]) == 9)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: [Self.id]) == 0)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: CharacterCatalog.builtIns.map(\.id) + ["robot"]) == ShopWire.reindeerProtocol)
        #expect(ShopWire.supportsSantaGift(protocolVersion: 12) && ShopWire.supportsRegionGift(protocolVersion: 12), "번호는 누적이다")
        // 폰(순록 · 산타 · 지역 그림이 없다)은 지금 말하는 번호 그대로다 — 개발 아잉이까지 9.
        let phoneLike = upToSanta.filter { !CharacterCatalog.isRegionAing($0) && !CharacterCatalog.isSantaAing($0) }
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: phoneLike) == ShopWire.devProtocol)
    }

    @Test("그릴 수 있다(코어): 맥 = 초상 둘 + 밝기 맵 · 폰 = 초상 둘 · 하나만 빠져도 못 그린다")
    func drawableDefinition() {
        #expect(ReindeerAingArt.requiredResourceNames(for: .mac) == ["aing_reindeer-neutral", "aing_reindeer-negative", "aing_rainbow-shade"])
        #expect(ReindeerAingArt.requiredResourceNames(for: .phone) == ["aing_reindeer-neutral", "aing_reindeer-negative"])
        #expect(ReindeerAingArt.isDrawable(on: .mac) { _ in true })
        for missing in ReindeerAingArt.requiredResourceNames(for: .mac) {
            #expect(!ReindeerAingArt.isDrawable(on: .mac) { $0 != missing }, "\(missing) 가 빠져도 그린다고 한다")
        }
        #expect(Self.macReindeerArtInSourceTree, "순록 그림이 소스 트리에 없다 — scripts/make-reindeer-aing.swift 를 돌려라")
    }

    /// 타원체(몸 상자에 맞춘 식)로 몸 겉면을 재는 시험용 자리 — 앱은 hitTest 로 잰다(맥 3D 시험이 그 길을 잰다).
    static var sampleProbe: ReindeerBodyProbe { ReindeerBodyProbe(
        crown: { x, z in
            let e = SIMD3<Float>(0.73, 0.849, 0.69)
            let q = 1 - (x * x) / (e.x * e.x) - (z * z) / (e.z * e.z)
            let y = e.y * q.squareRoot()
            let p = SIMD3(x, y, z)
            return (p, simd_normalize(p / (e * e)))
        },
        side: { sign, y, z in SIMD3(sign * 0.62, y, z) },
        front: { x, y in
            let e = SIMD3<Float>(0.73, 0.849, 0.69)
            return SIMD3(x, y, e.z * (1 - (x * x) / (e.x * e.x) - (y * y) / (e.y * e.y)).squareRoot())
        },
        back: { y in (SIMD3(0, y, -0.50), SIMD3(0, 0, -1)) }) }

    static func pieces(_ style: ReindeerNoseStyle = ReindeerAingArt.noseStyle) throws -> [ReindeerDecorPiece] {
        try #require(ReindeerAingDecor.pieces(style: style, probe: sampleProbe))
    }

    static func srgb(_ c: SIMD3<Double>) -> SIMD3<Double> {
        func e(_ v: Double) -> Double { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
        return SIMD3(e(c.x), e(c.y), e(c.z))
    }

    @Test("코 네 모양: 상수 한 줄(기본 R1B) · 이름표 R1 · R1B · R1P · R1N · 코 색 · 불빛은 R1 · R1P 만 · 목 띠 · 방울은 R1B 만 — 셰이더와 장식이 같은 값으로 갈린다")
    func noseStyles() throws {
        #expect(ReindeerAingArt.noseStyle == .brownWithBells,
                "기본은 R1B(추천안) — 카드 #d_1e2E9rCGnSpS 답으로 바꿀 때는 셋: ① ReindeerAingArt.noseStyle ② scripts/make-reindeer-aing.swift 다시 돌려 초상 두 장 굽기 ③ 이 줄의 기대값")
        #expect(ReindeerNoseStyle.allCases.map(\.draftLabel) == ["R1", "R1B", "R1P", "R1N"])
        for style in ReindeerNoseStyle.allCases { #expect(ReindeerNoseStyle(draftLabel: style.draftLabel) == style) }
        #expect(ReindeerNoseStyle(draftLabel: "R2") == nil)
        #expect(ReindeerNoseStyle.red.noseColor == 0xE5212F && ReindeerNoseStyle.red.noseDeep == 0x9C0D1C)
        #expect(ReindeerNoseStyle.brownWithBells.noseColor == 0x5A3426 && ReindeerNoseStyle.brown.noseColor == 0x5A3426)
        #expect(ReindeerNoseStyle.pink.noseColor == 0xF58CA8 && ReindeerNoseStyle.pink.noseDeep == 0xC85A7C)
        #expect(ReindeerNoseStyle.red.glow == .init(color: 0xFF4A3D, k: 0.42, radius: 0.18))
        #expect(ReindeerNoseStyle.pink.glow == .init(color: 0xFF9DB5, k: 0.18, radius: 0.14))
        #expect(ReindeerNoseStyle.brownWithBells.glow == nil && ReindeerNoseStyle.brown.glow == nil)
        #expect(ReindeerNoseStyle.allCases.filter(\.hasCollarBells) == [.brownWithBells])
        for style in ReindeerNoseStyle.allCases {
            let f = ReindeerAingShader.fragment(style: style)
            #expect(f.contains("// 코 불빛") == (style.glow != nil), "\(style): 코 불빛")
            #expect(f.components(separatedBy: "// 목 띠").count - 1 == (style.hasCollarBells ? 3 : 0), "\(style): 목 띠 셋(빨강 + 금 줄 둘)")
            // 몸은 넷 다 같다.
            for needle in ["// 순록 털 몸", "// 배 털", "// 밝은 주둥이", "ckKeepTex = 0.0;"] { #expect(f.contains(needle), "\(style): \(needle)") }
            let pieces = try Self.pieces(style)
            #expect(pieces.map(\.name) == ReindeerAingDecor.pieceNames(style: style), "\(style): 조각 이름")
            #expect(pieces.contains { $0.name == "check.reindeer.bellC" } == style.hasCollarBells)
            let nose = Self.srgb(try #require(pieces.first { $0.name == "check.reindeer.nose" }).albedo(0.5, 0.5))
            switch style {
            case .red: #expect(nose.x > 0.8 && nose.y < 0.3, "빨간 코가 아니다(\(nose))")
            case .pink: #expect(nose.x > 0.9 && nose.y > 0.4 && nose.z > 0.5, "분홍 코가 아니다(\(nose))")
            case .brown, .brownWithBells: #expect(nose.max() < 0.4 && nose.x > nose.z, "밤색 코가 아니다(\(nose))")
            }
        }
        // 상수 한 줄이 앱 셰이더 · 장식의 기본값이다.
        #expect(ReindeerAingShader.fragment() == ReindeerAingShader.fragment(style: ReindeerAingArt.noseStyle))
        #expect(ReindeerAingDecor.pieces(probe: Self.sampleProbe)?.map(\.name) == ReindeerAingDecor.pieceNames(style: ReindeerAingArt.noseStyle))
        // 시안 값: 목 띠(t 0.535 · 반폭 0.032) · 금 줄 둘(0.503 · 0.567 · 반폭 0.0055) · 금방울 셋.
        #expect(ReindeerAingShader.collar.t == 0.535 && ReindeerAingShader.collar.half == 0.032 && ReindeerAingShader.collar.color == 0xC8202F)
        #expect(ReindeerAingShader.collarGold.t == [0.503, 0.567] && ReindeerAingShader.collarGold.half == 0.0055)
        #expect(ReindeerAingDecor.bells.map(\.name) == ["bellC", "bellR", "bellL"] && ReindeerAingDecor.bells.map(\.r) == [0.082, 0.066, 0.066])
    }

    @Test("셰이더 글자: 정점은 안 옮긴다 · 털 몸(등 짙게) · 배 털 · 주둥이 · 잔점 지우기 · 얼굴은 β 로 지킨다 · 덮개 칠 · 홍조 없음")
    func shaderText() {
        let g = ReindeerAingShader.geometry
        #expect(g.contains("out.ckVP = _geometry.position.xyz;") && !g.contains("_geometry.position.xyz ="), "정점을 옮기면 안 된다(팔 접기 없음)")
        let f = ReindeerAingShader.fragment()
        for needle in ["ckKeepTex = 0.0;", "float ckDrop", "ckInFace ? ckBeta : 1.0", "ckShadeMap", "float ckTh = atan2(ckP.x, ckP.z);",
                       "smoothstep(-0.34, 0.06, ckP.z)", "float ckR = length(ckP.xz);"] {
            #expect(f.contains(needle), "fragment: \(needle) 가 없다")
        }
        #expect(!f.contains("ckLid") && !f.contains("ckFlush"), "덮개 칠 · 홍조는 쓰지 않는다(시안 R1)")
        #expect(ReindeerAingShader.fragment(faceOff: true).contains("bool ckInFace = false"))
        #expect(ReindeerAingShader.fur == 0xA86F48 && ReindeerAingShader.furBack == 0x83532F && ReindeerAingShader.bib == 0xF6E8D2
                && ReindeerAingShader.muzzle == 0xE9D2B4)
        #expect(ReindeerAingDecor.decorNodeName == "check.reindeerDecor")
    }

    @Test("장식 조각: 뿔 둘(정수리 위 · 바깥으로) · 귀 둘(옆 · 안 분홍) · 코(앞) · 방울 셋(금 · 목 띠 아래) · 발굽 둘(아래 앞 · 짙은 밤색) · 꼬리(뒤) — 이름 · 자리 · 색")
    func decorPieces() throws {
        let pieces = try Self.pieces(.brownWithBells)
        #expect(pieces.map(\.name) == ["check.reindeer.antlerBeamR", "check.reindeer.antlerTine0R", "check.reindeer.antlerTine1R",
                                       "check.reindeer.antlerBeamL", "check.reindeer.antlerTine0L", "check.reindeer.antlerTine1L",
                                       "check.reindeer.earR", "check.reindeer.earL", "check.reindeer.nose", "check.reindeer.noseHi",
                                       "check.reindeer.bellC", "check.reindeer.bellCLoop", "check.reindeer.bellR", "check.reindeer.bellRLoop",
                                       "check.reindeer.bellL", "check.reindeer.bellLLoop", "check.reindeer.hoofR", "check.reindeer.hoofL",
                                       "check.reindeer.tail"])
        #expect(try Self.pieces(.brown).count == 13 && pieces.count == 19)
        let byName = Dictionary(uniqueKeysWithValues: pieces.map { ($0.name, $0) })
        func at(_ n: String, _ u: Float = 0.5, _ v: Float = 0.5) -> SIMD3<Float> { byName["check.reindeer." + n]!.pos(u, v) }
        // 뿔: 줄기 끝(v = 1)은 정수리 위로 솟아 바깥에 있다 · 좌우 대칭.
        let tipR = (at("antlerBeamR", 0, 1) + at("antlerBeamR", 0.5, 1)) / 2, tipL = (at("antlerBeamL", 0, 1) + at("antlerBeamL", 0.5, 1)) / 2
        #expect(tipR.y > 1.0 && tipR.y < 1.25 && tipR.x > 0.4, "오른 뿔 끝 \(tipR)")
        #expect(abs(tipR.x + tipL.x) < 1e-4 && abs(tipR.y - tipL.y) < 1e-4, "뿔이 대칭이 아니다(\(tipR) · \(tipL))")
        #expect(at("earR").x > 0.6 && at("earL").x < -0.6, "귀는 몸 옆 바깥")
        #expect(at("nose", 0.25, 0.5).z > 0.5 && abs(at("nose", 0.25, 0.5).x) < 0.01, "코 앞 끝 \(at("nose", 0.25, 0.5))")
        for b in ["bellC", "bellR", "bellL"] { #expect(at(b).y < -0.05 && at(b).y > -0.25 && at(b).z > 0.4, "\(b) 는 목 띠 아래 앞(\(at(b)))") }
        for hoof in ["hoofR", "hoofL"] { #expect(at(hoof).y < -0.75 && at(hoof).z > 0.2, "\(hoof) 은 몸 아래 앞") }
        #expect(at("tail").z < -0.5, "꼬리는 뒤")
        let bell = Self.srgb(byName["check.reindeer.bellR"]!.albedo(0.5, 0.25))
        #expect(bell.x > 0.8 && bell.y > 0.6 && bell.z < 0.4, "방울이 금빛이 아니다(\(bell))")
        let hoof = Self.srgb(byName["check.reindeer.hoofR"]!.albedo(0.5, 0.5))
        #expect(hoof.max() < 0.35, "발굽이 짙은 밤색이 아니다(\(hoof))")
        let tail = Self.srgb(byName["check.reindeer.tail"]!.albedo(0.5, 0.5))
        #expect(tail.min() > 0.85, "꼬리가 솜빛이 아니다(\(tail))")
        // 귀: 바깥은 털색 · 앞을 보는 안쪽은 분홍.
        let ear = byName["check.reindeer.earR"]!
        let outer = Self.srgb(ear.albedo(0.25, 0.5)), inner = Self.srgb(ear.albedo(0.75, 0.5))
        #expect(abs(outer.x - 0xA8 / 255.0) < 0.02 && inner.x > 0.9 && inner.y > 0.6, "귀 겉 \(outer) · 안 \(inner)")
        // 뿔: 뿌리 짙은 베이지 → 끝 밝은 크림.
        let beam = byName["check.reindeer.antlerBeamR"]!
        #expect(Self.srgb(beam.albedo(0.5, 0.98)).min() > Self.srgb(beam.albedo(0.5, 0.02)).min() + 0.15, "뿔 끝이 뿌리보다 밝지 않다")
    }

    @Test("장식 굽기: 격자 메시 수 · 바깥 법선 · 텍스처 크기 · 불투명 · 결정적 · 빛이 구워진다(위 > 아래) · 반짝은 tint 로 물든다")
    func decorBake() throws {
        let pieces = try Self.pieces(.brownWithBells)
        var texels = 0
        let started = Date()
        for piece in pieces {
            let mesh = ReindeerDecorBake.mesh(piece)
            #expect(mesh.positions.count == (piece.nu + 1) * (piece.nv + 1) && mesh.normals.count == mesh.positions.count)
            #expect(mesh.indices.count == 6 * piece.nu * piece.nv)
            let tex = ReindeerDecorBake.texture(piece)
            #expect(tex.count == piece.texW * piece.texH * 4)
            #expect(stride(from: 3, to: tex.count, by: 4).allSatisfy { tex[$0] == 255 }, "\(piece.name): 불투명이 아니다")
            texels += piece.texW * piece.texH
        }
        print(String(format: "[reindeer-aing] 장식 %d 조각 · 텍셀 %d · 메시+굽기 %.0f ms(이 빌드 설정)", pieces.count, texels, Date().timeIntervalSince(started) * 1000))
        // 바깥 법선: 코 공 가운데에서 표면으로 — 법선이 같은 쪽(시안 rdBlob 은 둘레를 뒤집어 바깥을 본다).
        let nose = try #require(pieces.first { $0.name == "check.reindeer.nose" })
        let center = (nose.pos(0.5, 0.0) + nose.pos(0.5, 1.0)) / 2
        for (u, v) in [(0.1, 0.5), (0.4, 0.3), (0.8, 0.7)] as [(Float, Float)] {
            #expect(simd_dot(ReindeerDecorBake.normal(nose, u, v), nose.pos(u, v) - center) > 0, "코 법선이 안을 본다")
        }
        #expect(ReindeerDecorBake.texture(nose) == ReindeerDecorBake.texture(nose), "굽기가 결정적이지 않다")
        let look = ReindeerDecorLook(ambient: 0.6, spec: 0, gloss: 10, wrap: 0.4, rim: 0)
        #expect(ReindeerDecorBake.lit(SIMD3(repeating: 0.5), SIMD3(0, 1, 0), look).x > ReindeerDecorBake.lit(SIMD3(repeating: 0.5), SIMD3(0, -1, 0), look).x)
        let tinted = ReindeerDecorLook(ambient: 0.5, spec: 1, gloss: 4, wrap: 0, rim: 0, tint: SIMD3(1, 0.5, 0))
        let hot = ReindeerDecorBake.lit(SIMD3(repeating: 0.1), simd_normalize(SIMD3(-0.15, 0.6, 0.75)), tinted)
        #expect(hot.x > hot.z + 0.2, "반짝이 tint 로 물들지 않았다(\(hot))")
    }
}

// MARK: - 상점 · 고르기 — 미션 보상(이벤트)으로 읽힌다

@Suite struct ReindeerAingShopTests {
    static let id = ReindeerAingCoreTests.id
    /// 서버 가격표 행(개발 아잉이 행을 본뜸 — gacha_only 로 판매 · 뽑기 · 교환을 막는다 · 선물 아님 · 정렬 2008).
    static let row = ShopCharacterRow(id: id, price: 2008, owned: false, gachaOnly: true, giftOnly: false)

    @Test("상점 줄: 서버 gacha_only 표식이 있어도 뽑기 전용이 아니다 · 못 산다 · 선물 아님 · 미션 보상")
    func shopRow() {
        #expect(Self.row.isMissionReward && !Self.row.isGachaOnly && !Self.row.isGiftOnly && !Self.row.isPurchasable)
        // 표식이 빠진 응답(옛 모양)이 와도 못 산다 — id 로 안다.
        let bare = ShopCharacterRow(id: Self.id, price: 2008)
        #expect(!bare.isPurchasable && !bare.isGachaOnly && bare.isMissionReward)
        #expect(!WorkTimerStore.isGachaOnly(Self.id, rows: [Self.row]) && !WorkTimerStore.isGiftOnly(Self.id, rows: [Self.row]))
        #expect(!WorkTimerStore.isGachaOnly(Self.id, rows: []))
    }

    @Test("잠긴 칸: 안 가지면 '크리스마스 이벤트' 잠긴 칸 · 가지면 보유 칸 · 글자는 근무 20시간(개발 아잉이의 '누적 근무 100시간'이 아니다)")
    func lockedCell() {
        #expect(ShopCardLine.of(id: Self.id, owned: false, rows: [Self.row]) == .missionLocked)
        #expect(ShopCardLine.of(id: Self.id, owned: true, rows: [Self.row]) == .price)
        // 기간 중 한 순간(2026-12-20 12:00 KST)으로 고정 — 날짜 경계는 `ReindeerEventLockedCopyTests` 가 잰다.
        let during = Date(timeIntervalSince1970: 1_797_735_600)
        let caption = CharacterCatalog.missionRewardLockedCaption(Self.id)
        let hint = CharacterCatalog.missionRewardLockedHint(Self.id, now: during)
        #expect(caption == ReindeerAingEvent.lockedCaption && caption == "크리스마스 이벤트")
        #expect(hint == ReindeerAingEvent.lockedHint(now: during) && hint == "12/14~12/25 근무 20시간이면 받아요")
        #expect(hint.contains("20시간") && !hint.contains("100시간"), "\(hint)")
        #expect(!hint.contains("루비") && !hint.contains("구매") && !hint.contains("뽑기"), "판매 · 뽑기로 읽히는 말이 섞였다 — \(hint)")
        #expect(ShopCardLine.missionLocked.tooltip(name: "순록 아잉이", owned: false, missionHint: hint) == "순록 아잉이 — \(hint)")
        #expect(ShopCardLine.missionLocked.accessibilityLabel(name: "순록 아잉이", owned: false, missionCaption: caption, missionHint: hint)
                == "순록 아잉이 잠김, \(caption) — \(hint)")
        #expect(CheckCharacterPanel.lockedLabel(Self.id, name: "순록 아잉이", now: during) == "순록 아잉이 잠김 — \(hint)")
        // 개발 아잉이 글자는 그대로다.
        #expect(CharacterCatalog.missionRewardLockedHint(CharacterCatalog.devAingID) == DevAingMission.lockedHint)
        #expect(CharacterCatalog.missionRewardLockedCaption(CharacterCatalog.devAingID) == DevAingMission.lockedCaption)
        #expect(CheckCharacterPanel.lockedLabel("aing_dev", name: "개발에 찌든 아잉이") == "개발에 찌든 아잉이 잠김 — \(DevAingMission.lockedHint)")
        #expect(ReindeerAingEvent.missionKey == "xmas2026_work20")
    }

    @Test("고르기: 서버가 순록 행을 싣기 전(12-14 아침 서버 적용 전 · 번호 12 미만)엔 안 선다 · 행이 오거나 가졌거나 입었으면 선다")
    func pickerListing() {
        for loaded in [true, false] {
            #expect(!WorkTimerStore.isCharacterListed(Self.id, shopLoaded: loaded, gachaAvailable: true, owned: [], rows: []),
                    "서버 행 없이 잠긴 순록 카드가 섰다(shopLoaded \(loaded))")
        }
        #expect(WorkTimerStore.isCharacterListed(Self.id, shopLoaded: true, gachaAvailable: false, owned: [], rows: [Self.row]))
        #expect(WorkTimerStore.isCharacterListed(Self.id, shopLoaded: true, gachaAvailable: false, owned: [Self.id], rows: []))
        #expect(WorkTimerStore.isCharacterListed(Self.id, shopLoaded: false, gachaAvailable: false, owned: [], rows: [], wearing: Self.id))
        // 개발 아잉이 규칙은 그대로.
        #expect(!WorkTimerStore.isCharacterListed(CharacterCatalog.devAingID, shopLoaded: true, gachaAvailable: true, owned: [], rows: []))
    }
}

// MARK: - 맥 3D

@MainActor @Suite struct ReindeerAingMac3DTests {
    static let reindeer = CharacterCatalog.builtInReindeerAing
    static let appSize = CGSize(width: 280, height: 340)
    nonisolated static let evidenceDirectory = ProcessInfo.processInfo.environment["CHECK_REINDEER_AING_EVIDENCE_DIR"]

    @Test("씬: 몸 = 무지개 합성 + 순록 셰이더(상수 코 모양) + ckShadeMap · 정점 그대로(칸 하나) · 장식(장식 판정) · 표식 — 다른 아잉 변형엔 없다")
    func finishIsApplied() throws {
        let scene = try V0354GoldAing3DTests.scene(Self.reindeer)
        let character = try V0354GoldAing3DTests.character(scene)
        let material = try V0359Rainbow3DTests.faceMaterial(scene)
        #expect(material.shaderModifiers?[.fragment] == ReindeerAingShader.fragment(), "순록 셰이더가 안 걸렸다")
        #expect(material.shaderModifiers?[.geometry] == ReindeerAingShader.geometry)
        let face = try #require(SleepEyeExplore.cgImage(from: material.diffuse.contents))
        #expect(RainbowAingFinish.lavenderOriginal(ofRainbowFace: face) != nil)
        let shade = try #require(material.value(forKey: ReindeerAingShader.shadeMapKey) as? SCNMaterialProperty)
        #expect(SleepEyeExplore.cgImage(from: shade.contents) === RainbowAingFinish.shadeImage())
        // 몸 모양은 그대로 — 텍스처 좌표 칸은 원래 하나(산타처럼 굽기 칸을 더하지 않는다).
        #expect(try V0381DevAingMac3DTests.bodyGeometry(scene).sources(for: .texcoord).count == 1)
        #expect(ReindeerAingFinish.isReindeer(character))
        let decor = try #require(scene.rootNode.childNode(withName: ReindeerAingFinish.decorNodeName, recursively: true))
        #expect(decor.childNodes.map(\.name) == ReindeerAingDecor.pieceNames(style: ReindeerAingArt.noseStyle))
        #expect(decor.childNodes.allSatisfy(AingDecor.isDecor))
        #expect(AingDecor.rootNames.contains(ReindeerAingFinish.decorNodeName))
        for other in [CharacterCatalog.builtInAing, CharacterCatalog.builtInDevAing, CharacterCatalog.builtInSantaAing] {
            let s = try V0354GoldAing3DTests.scene(other)
            #expect(!ReindeerAingFinish.isReindeer(try V0354GoldAing3DTests.character(s)), "\(other.id) 에 순록 표식")
            #expect(s.rootNode.childNode(withName: ReindeerAingFinish.decorNodeName, recursively: true) == nil, "\(other.id) 에 순록 장식")
        }
    }

    /// 앱 씬 렌더 + 물체 좌표 → 화소 투영.
    @MainActor struct Shot {
        let px: [UInt8]
        let width: Int
        let height: CGFloat
        let renderer: SCNRenderer
        let character: SCNNode

        func oklch(_ local: SCNVector3) -> (L: Double, C: Double, h: Double) {
            let p = renderer.projectPoint(character.convertPosition(local, to: nil))
            let c = V0359Rainbow3DTests.averageColor(px, width: width, at: (Int(p.x.rounded()), Int((height - p.y).rounded())), radius: 1)
            return V0359RainbowArtTests.oklch(c.0, c.1, c.2)
        }
    }

    static func shot(_ scene: SCNScene, modifiers: [SCNShaderModifierEntryPoint: String]?? = nil) throws -> Shot {
        let image = try V0359Rainbow3DTests.render(scene, size: appSize, modifiers: modifiers)
        let character = try V0354GoldAing3DTests.character(scene)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene
        renderer.pointOfView = V0354GoldAing3DTests.cameraNode(scene)
        _ = renderer.snapshot(atTime: 0, with: appSize, antialiasingMode: .none)
        return Shot(px: V0354GoldAingArtTests.rgba(image), width: image.width, height: appSize.height, renderer: renderer, character: character)
    }

    /// 장식 없는 아잉 몸(장식이 몸 자리를 가리기 전 — 앱 마감과 같은 메시).
    static func plainBody() throws -> SCNNode {
        try V0354GoldAing3DTests.character(try V0354GoldAing3DTests.scene(CharacterCatalog.builtInAing))
    }

    /// 몸 앞면 점(앱 마감과 같은 선분의 hitTest).
    static func front(_ body: SCNNode, _ x: Float, _ y: Float) throws -> SCNVector3 {
        let p = try #require(ReindeerAingFinish.probe(body).front(x, y))
        return SCNVector3(p.x, p.y, p.z)
    }

    @Test("렌더: 이마 밤색 · 배 털 크림 · 코 밤색(R1B) · 목 띠 빨강 · 방울 금빛 · 발굽 짙은 밤색 · 뿔 크림 — 셰이더 없으면 이마가 보라")
    func rendersReindeer() throws {
        let scene = try V0354GoldAing3DTests.scene(Self.reindeer)
        let shot = try Self.shot(scene)
        let plainBody = try Self.plainBody()
        let pieces = try #require(ReindeerAingDecor.pieces(style: ReindeerAingArt.noseStyle, probe: ReindeerAingFinish.probe(plainBody)))
        func center(_ name: String, v: Float = 0.5) throws -> SCNVector3 {
            let piece = try #require(pieces.first { $0.name == "check.reindeer." + name })
            let c = (piece.pos(0, v) + piece.pos(0.5, v)) / 2
            return SCNVector3(c.x, c.y, c.z)
        }
        let forehead = shot.oklch(try Self.front(plainBody, 0, 0.72))
        let belly = shot.oklch(try Self.front(plainBody, 0, -0.50))
        let collar = shot.oklch(try Self.front(plainBody, 0.42, -0.058))
        let noseP = try #require(pieces.first { $0.name == "check.reindeer.nose" }).pos(0.25, 0.55)
        let nose = shot.oklch(SCNVector3(noseP.x, noseP.y, noseP.z))
        let bell = shot.oklch(try center("bellC", v: 0.65))
        let hoofP = try #require(pieces.first { $0.name == "check.reindeer.hoofR" }).pos(0.5, 0.5)
        let hoof = shot.oklch(SCNVector3(hoofP.x, hoofP.y, hoofP.z))
        let antler = shot.oklch(try center("antlerBeamR", v: 0.5))
        print(String(format: "[reindeer-aing] 이마 L %.2f C %.3f h %.0f° · 배 L %.2f C %.3f · 목 띠 C %.3f h %.0f° · 코 L %.2f · 방울 C %.3f h %.0f° · 발굽 L %.2f · 뿔 L %.2f C %.3f",
                     forehead.L, forehead.C, forehead.h, belly.L, belly.C, collar.C, collar.h, nose.L, bell.C, bell.h, hoof.L, antler.L, antler.C))
        #expect(forehead.C > 0.05 && V0359RainbowArtTests.hueDistance(forehead.h, 55) < 30, "이마가 밤색 털이 아니다(\(forehead))")
        #expect(belly.L > 0.70 && belly.L > forehead.L && belly.C < 0.07, "배가 크림빛 털이 아니다(\(belly))")
        #expect(collar.C > 0.12 && V0359RainbowArtTests.hueDistance(collar.h, 25) < 25, "목 띠가 빨강이 아니다(\(collar))")
        #expect(nose.L < 0.50 && nose.L < forehead.L, "코가 밤색이 아니다(\(nose))")
        #expect(bell.C > 0.08 && V0359RainbowArtTests.hueDistance(bell.h, 85) < 30, "방울이 금빛이 아니다(\(bell))")
        #expect(hoof.L < 0.45, "발굽이 짙은 밤색이 아니다(\(hoof))")
        #expect(antler.L > 0.65 && antler.L > forehead.L + 0.1, "뿔이 크림빛이 아니다(\(antler))")
        let plain = try Self.shot(scene, modifiers: .some(nil))
        let plainForehead = plain.oklch(try Self.front(plainBody, 0, 0.72))
        #expect(V0359RainbowArtTests.hueDistance(plainForehead.h, 55) > 60, "기준선: 셰이더 없는 이마가 이미 밤색이다(\(plainForehead))")
        if Self.evidenceDirectory != nil { try Self.write(try V0359Rainbow3DTests.render(scene, size: Self.appSize), "reindeer-front-app-size.png") }
    }

    @Test("코 네 모양: 맥 마감이 모양마다 셰이더 · 장식을 갈아 끼운다(같은 메시 · 같은 몸) — 방울은 R1B 만 · 렌더한 코 색이 갈린다")
    func noseStylesSwitchOnMac() throws {
        var noseHues: [ReindeerNoseStyle: (L: Double, C: Double, h: Double)] = [:]
        let plainBody = try Self.plainBody()
        for style in ReindeerNoseStyle.allCases {
            let scene = try V0354GoldAing3DTests.scene(CharacterCatalog.builtInAing)
            let character = try V0354GoldAing3DTests.character(scene)
            #expect(ReindeerAingFinish.apply(to: character, style: style), "\(style) 를 못 입혔다")
            let material = try V0359Rainbow3DTests.faceMaterial(scene)
            #expect(material.shaderModifiers?[.fragment] == ReindeerAingShader.fragment(style: style))
            let decor = try #require(scene.rootNode.childNode(withName: ReindeerAingFinish.decorNodeName, recursively: true))
            #expect(decor.childNodes.map(\.name) == ReindeerAingDecor.pieceNames(style: style), "\(style) 장식")
            let nose = try #require(ReindeerAingDecor.pieces(style: style, probe: ReindeerAingFinish.probe(plainBody))?.first { $0.name == "check.reindeer.nose" })
            let p = nose.pos(0.25, 0.55)
            noseHues[style] = try Self.shot(scene).oklch(SCNVector3(p.x, p.y, p.z))
            if Self.evidenceDirectory != nil { try Self.write(try V0359Rainbow3DTests.render(scene, size: CGSize(width: 560, height: 680)), "reindeer-nose-\(style.draftLabel).png") }
        }
        let red = try #require(noseHues[.red]), pink = try #require(noseHues[.pink]), brown = try #require(noseHues[.brown])
        print("[reindeer-aing] 코 렌더 \(noseHues.map { "\($0.key.draftLabel) L \(String(format: "%.2f", $0.value.L)) C \(String(format: "%.3f", $0.value.C)) h \(Int($0.value.h))" })")
        #expect(red.C > 0.15 && V0359RainbowArtTests.hueDistance(red.h, 25) < 25, "R1 코가 빨강이 아니다(\(red))")
        #expect(pink.L > red.L && V0359RainbowArtTests.hueDistance(pink.h, 0) < 35, "R1P 코가 분홍이 아니다(\(pink))")
        #expect(brown.L < red.L && brown.C < red.C, "R1N 코가 밤색이 아니다(\(brown))")
    }

    @Test("엔진은 순록 아잉이를 가른다 — 아잉 → 순록 교체(울트라 경로)에 셰이더 · 장식 · 표식이 따라오고 원복하면 사라진다")
    func engineSwaps() throws {
        let engine = ReactionEngine()
        let scene = try V0354GoldAing3DTests.scene(CharacterCatalog.builtInAing)
        engine.attach(node: try V0354GoldAing3DTests.wrapper(scene), sceneRoot: scene.rootNode, view: nil)
        let stashed = try #require(engine.swapCharacter(to: Self.reindeer, in: scene))
        #expect(engine.currentCharacterID == CharacterCatalog.reindeerAingID, "\(engine.currentCharacterID)")
        #expect(scene.rootNode.childNode(withName: ReindeerAingFinish.decorNodeName, recursively: true) != nil)
        #expect(try V0359Rainbow3DTests.faceMaterial(scene).shaderModifiers?[.fragment] == ReindeerAingShader.fragment())
        #expect(engine.restoreCharacterNode(stashed))
        #expect(engine.currentCharacterID == CharacterCatalog.builtInAingID)
        #expect(scene.rootNode.childNode(withName: ReindeerAingFinish.decorNodeName, recursively: true) == nil)
    }

    @Test("그릴 수 있다: 번들 그대로 순록이 든다 → 능력 번호 12 · 순록이 빠지면 11 · 초상 URL · 192²")
    func drawable() throws {
        let drawable = CheckMascotAssets.drawableCharacterIDs()
        #expect(drawable.contains(CharacterCatalog.reindeerAingID), "\(drawable)")
        #expect(ReindeerAingFinish.isDrawable())
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable) == ShopWire.reindeerProtocol)
        // 맥 상점은 순록 위에 눈사람(원격 그림 캐릭터 — 걷는 몸이 든 빌드)까지 합쳐 13 을 싣는다(`SnowmanAingMacTests.protocolThirteen`).
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: WorkTimerStore.bundledDrawableCharacterIDs) == ShopWire.snowmanShowcaseProtocol)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable.filter { $0 != CharacterCatalog.reindeerAingID }) == ShopWire.santaProtocol)
        #expect(V0317ShopTests.plainStore().shopProtocolVersion >= ShopWire.reindeerProtocol, "맥 상점이 순록 번호(12)에 못 닿는다")
        #expect(CheckMascotAssets.catalog.portraitURL(for: CharacterCatalog.reindeerAingID, mood: .neutral)?.lastPathComponent == "aing_reindeer-neutral.png")
        #expect(CheckMascotAssets.catalog.portraitURL(for: CharacterCatalog.reindeerAingID, mood: .negative)?.lastPathComponent == "aing_reindeer-negative.png")
        #expect(CheckMascotAssets.image(for: .neutral, characterID: CharacterCatalog.reindeerAingID)?.size.width == 192)
        #expect(CheckMascotAssets.image(for: .negative, characterID: CharacterCatalog.reindeerAingID)?.size.width == 192)
    }

    /// 초상은 구운 그림이다 — 코 상수를 바꾸고 생성기를 안 돌리면 3D 와 초상의 코가 갈린다. 생성기가 PNG 설명 글에 구운 코 모양을 남긴다.
    @Test("초상의 코 모양 = 상수(생성기가 남긴 설명 글) · 두 장 다 · 192² · R1B 면 방울 금빛 화소가 있다")
    func portraitMatchesTheNoseStyle() throws {
        let resources = CheckCoreSourceLayout.macDirectory.appendingPathComponent("Resources", isDirectory: true)
        for name in ReindeerAingArt.portraitResourceNames {
            let data = try Data(contentsOf: resources.appendingPathComponent(name + ".png"))
            // 설명 글은 XMP 의 `<rdf:li …>aing_reindeer nose=R1B</rdf:li>` 로 남는다 — 뒤의 '<' 까지 맞대야 R1 이 R1B 에 먹히지 않는다.
            let note = "\(ReindeerAingArt.characterID) nose=\(ReindeerAingArt.noseStyle.draftLabel)<"
            #expect(data.range(of: Data(note.utf8)) != nil,
                    "\(name).png 가 코 모양 \(ReindeerAingArt.noseStyle.draftLabel) 로 구워지지 않았다 — scripts/make-reindeer-aing.swift 를 다시 돌려라")
            for other in ReindeerNoseStyle.allCases where other != ReindeerAingArt.noseStyle {
                #expect(data.range(of: Data("\(ReindeerAingArt.characterID) nose=\(other.draftLabel)<".utf8)) == nil, "\(name).png 에 \(other.draftLabel) 표시")
            }
        }
        let image = try #require(CheckMascotAssets.image(for: .neutral, characterID: CharacterCatalog.reindeerAingID)?
            .cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(image.width == 192 && image.height == 192)
        let px = V0354GoldAingArtTests.rgba(image)
        var gold = 0, red = 0
        for i in stride(from: 0, to: px.count, by: 4) where px[i + 3] > 250 {
            let (r, g, b) = (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
            if r > 200 && g > 150 && b < 110 && r - b > 120 { gold += 1 }
            if r > 170 && g < 70 && b < 80 { red += 1 }
        }
        print("[reindeer-aing] 초상 금빛 화소 \(gold) · 빨강 화소 \(red)")
        #expect((gold > 40) == ReindeerAingArt.noseStyle.hasCollarBells, "방울(금빛 \(gold))이 코 모양과 갈렸다")
    }

    // MARK: 프레이밍 — 뿔이 산타 털 방울보다 높다

    @Test("프레이밍: 부유 꼭대기(요 0 · ±40°)에서 뿔이 프레임 안(위 ≥ 0.02 — 노드를 내려 세움 · 내리기 전엔 모자람) · 울트라는 엔진이 순록 자세(내려 세움)를 골라 rage 양 끝 · 임팩트 스트레치에서도 위 ≥ 0.02 · 아래 ≥ 0.1 — 기본 자세면 스트레치에서 뿔이 잘린다(기준선)")
    func framingKeepsTheAntlersInside() throws {
        // ① 부유(쉼 · 꼭대기 +0.07) — 케이크 · 빼빼로 · 산타와 같은 잣대(위 ≥ 0.02). 케이크처럼 노드를 `framingDrop` 만큼 내려 세웠다.
        let aingUp = try Self.frame(CharacterCatalog.builtInAing, float: true, yawDegrees: 0)
        var undroppedTop = 1.0
        for yaw in [0.0, 40.0, -40.0] {
            let up = try Self.frame(Self.reindeer, float: true, yawDegrees: yaw)
            let rest = try Self.frame(Self.reindeer, float: false, yawDegrees: yaw)
            let undropped = try Self.frame(Self.reindeer, float: true, undo: true, yawDegrees: yaw)
            undroppedTop = min(undroppedTop, undropped.top)
            print(String(format: "[reindeer-aing] 부유 요 %.0f°: 꼭대기 위 %.3f(내리기 전 %.3f) · 쉼 아래 %.3f", yaw, up.top, undropped.top, rest.bottom))
            #expect(up.top >= 0.02, "요 \(yaw)°: 부유 꼭대기에서 뿔 위 여유 \(up.top) — 잘린다")
            #expect(rest.bottom >= 0.2, "요 \(yaw)°: 쉼 자세 발굽 아래 여유 \(rest.bottom)")
        }
        // 기준선: 내리지 않으면 요 ±40° 부유 꼭대기에서 위 여백이 잣대(0.02) 밑이다 — 아니면 내림이 필요 없어졌거나 잣대가 틀렸다.
        #expect(undroppedTop < 0.02, "기준선: 내리지 않은 순록도 여유가 있다(\(undroppedTop))")
        #expect(abs(aingUp.top - 0.124) < 0.006, "아잉 구도가 바뀌었다(\(aingUp.top))")
        let restScene = try V0354GoldAing3DTests.scene(Self.reindeer)
        #expect(abs(try V0354GoldAing3DTests.character(restScene).simdPosition.y + ReindeerAingFinish.framingDrop) < 1e-6, "프레이밍 내림이 안 걸렸다")

        // ② 울트라 — 엔진이 순록에 순록 자세를 고른다(기울기 · 흔들림은 기본 그대로, 내려 세우기만 더한다). 다른 캐릭터 자세는 그대로.
        let scene = try V0354GoldAing3DTests.scene(Self.reindeer)
        let wrapper = try V0354GoldAing3DTests.wrapper(scene)
        let engine = ReactionEngine()
        engine.attach(node: wrapper, sceneRoot: scene.rootNode, view: nil)
        #expect(engine.currentCharacterID == CharacterCatalog.reindeerAingID && engine.ultraRagePose == .reindeer, "엔진이 순록 자세를 안 고른다 — \(engine.ultraRagePose)")
        let pose = ReactionActions.UltraRagePose.reindeer, standard = ReactionActions.UltraRagePose.standard
        #expect(pose.tiltX == standard.tiltX && pose.rollZ == standard.rollZ && pose.lift == standard.lift && pose.drop > 0,
                "순록 자세는 기본 기울기 · 흔들림에 내려 세우기만 더한다 — \(pose)")
        for (other, expected) in [(CharacterCatalog.builtInAing, ReactionActions.UltraRagePose.standard), (CharacterCatalog.builtInSantaAing, .santa),
                                  (CharacterCatalog.builtInDevAing, .standard)] {
            let s = try V0354GoldAing3DTests.scene(other)
            let e = ReactionEngine()
            e.attach(node: try V0354GoldAing3DTests.wrapper(s), sceneRoot: s.rootNode, view: nil)
            #expect(e.ultraRagePose == expected, "\(other.id) 의 격발 자세가 바뀌었다 — \(e.ultraRagePose)")
        }
        #expect(pose != .santa && pose.drop > ReactionActions.UltraRagePose.santa.drop, "뿔은 털 방울보다 높다 — 산타보다 더 내려 세운다")
        #expect(abs(ReactionActions.ultraPoked(extent: 1.921, pose: .reindeer).duration - 5.0) < 0.001)

        let (lo, hi) = AingDecor.bodyBoundingBox(of: wrapper)
        let extent = CGFloat(max(hi.x - lo.x, max(hi.y - lo.y, hi.z - lo.z)))
        var shots: [String: V0377PeperoReviewFixTests.Shot] = [:]
        for (label, p) in [("reindeer", pose), ("standard", standard)] {
            for (name, euler, scale, position) in V0377PeperoReviewFixTests.ragePoses(p, extent: extent) {
                wrapper.eulerAngles = euler
                wrapper.scale = scale
                wrapper.position = position
                for size in [CGSize(width: 280, height: 340), CGSize(width: 945, height: 945)] {
                    let image = try V0359Rainbow3DTests.render(scene, size: size)
                    let s = V0377PeperoReviewFixTests.shot(image)
                    shots["\(label)-\(name)-\(Int(size.width))"] = s
                    print(String(format: "[reindeer-aing] 울트라 %@ %@ %d: 위 %.3f · 아래 %.3f", label, name, Int(size.width), s.top, s.bottom))
                    if Self.evidenceDirectory != nil { try Self.write(image, "reindeer-ultra-\(label)-\(name)-\(Int(size.width)).png") }
                }
            }
        }
        wrapper.eulerAngles = SCNVector3(0, 0, 0)
        wrapper.scale = SCNVector3(1, 1, 1)
        wrapper.position = SCNVector3(0, 0, 0)
        for size in [280, 945] {
            for name in ["plus", "minus", "stretch"] {
                let s = try #require(shots["reindeer-\(name)-\(size)"])
                #expect(s.top >= 0.02, "순록 격발 \(name) \(size): 위 여백 \(s.top) — 뿔이 프레임 위로 잘린다")
                #expect(s.bottom >= 0.1, "순록 격발 \(name) \(size): 아래 여백 \(s.bottom) — 발굽이 프레임 아래로 나간다")
            }
            // 기준선: 기본 자세면 임팩트 스트레치에서 뿔이 위 가장자리에 닿는다 — 안 닿으면 위 재기가 눈이 멀었거나 내려 세우기가 필요 없어졌다.
            let undropped = try #require(shots["standard-stretch-\(size)"])
            #expect(undropped.top < 0.005, "기준선: 기본 자세 스트레치 \(size) 위 여백 \(undropped.top) — 잘림을 못 잰다")
        }
    }

    /// 앱 구도(280×340)에서 알파 > 8 상자의 위 · 아래 여유(프레임 높이 비율 — `V0366CakeMac3DTests.frame` 과 같은 잣대). `float` = 부유 꼭대기(+0.07),
    /// `undo` = 프레이밍 내림을 되돌린 자리(기준선).
    static func frame(_ manifest: CharacterManifest, float: Bool, undo: Bool = false, yawDegrees: Double) throws -> V0366CakeMac3DTests.Frame {
        let scene = try V0354GoldAing3DTests.scene(manifest)
        let character = try V0354GoldAing3DTests.character(scene)
        try V0355GoldHaloYawTests.facing(scene).eulerAngles = SCNVector3(0, CGFloat(yawDegrees * .pi / 180), 0)
        if float { character.simdPosition.y += 0.07 }
        if undo { character.simdPosition.y += ReindeerAingFinish.framingDrop }
        let box = try #require(V0366CakeMac3DTests.alphaBox(try V0359Rainbow3DTests.render(scene, size: appSize)))
        return V0366CakeMac3DTests.Frame(top: Double(box.y0) / appSize.height, bottom: 1 - Double(box.y1 + 1) / appSize.height)
    }

    static func write(_ image: CGImage, _ name: String) throws {
        let dir = URL(fileURLWithPath: try #require(Self.evidenceDirectory))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: dir.appendingPathComponent(name))
    }

    @Test("증거: 정면 · 3/4 · 뒤 · 감은 눈 · 울트라(아잉 나란히)", .enabled(if: evidenceDirectory != nil))
    func writeEvidence() throws {
        let big = CGSize(width: 560, height: 680)
        for (tag, manifest) in [("reindeer", Self.reindeer), ("aing", CharacterCatalog.builtInAing)] {
            let scene = try V0354GoldAing3DTests.scene(manifest)
            try Self.write(try V0359Rainbow3DTests.render(scene, size: big), "\(tag)-1-front.png")
            let facing = try V0355GoldHaloYawTests.facing(scene)
            facing.eulerAngles = SCNVector3(0, CGFloat(35.0 * .pi / 180), 0)
            try Self.write(try V0359Rainbow3DTests.render(scene, size: big), "\(tag)-2-three-quarter.png")
            facing.eulerAngles = SCNVector3(0, CGFloat.pi, 0)
            try Self.write(try V0359Rainbow3DTests.render(scene, size: big), "\(tag)-3-back.png")
            facing.eulerAngles = SCNVector3(0, 0, 0)
            let material = try V0359Rainbow3DTests.faceMaterial(scene)
            let face = try #require(SleepEyeExplore.cgImage(from: material.diffuse.contents))
            let closed = try #require(CheckCharacter3DScene.makeClosedEyesImage(faceImage: face, geometry: try V0381DevAingMac3DTests.bodyGeometry(scene),
                                                                               character: try V0354GoldAing3DTests.character(scene)))
            material.diffuse.contents = closed
            for (name, _) in CheckCharacter3DScene.closedEyeAnchors { scene.rootNode.childNode(withName: name, recursively: true)?.isHidden = false }
            try Self.write(try V0359Rainbow3DTests.render(scene, size: big), "\(tag)-4-closed-eyes.png")
            let engine = ReactionEngine()
            let from = try V0354GoldAing3DTests.scene(tag == "aing" ? Self.reindeer : CharacterCatalog.builtInAing)
            engine.attach(node: try V0354GoldAing3DTests.wrapper(from), sceneRoot: from.rootNode, view: nil)
            _ = try #require(engine.swapCharacter(to: manifest, in: from))
            try Self.write(try V0359Rainbow3DTests.render(from, size: big), "\(tag)-5-ultra-swap.png")
        }
    }
}

// MARK: - 상표 — 원작 캐릭터 이름을 쓰지 않는다

@Suite struct ReindeerAingTrademarkTests {
    /// 찾는 낱말(한 · 영 — 원작 순록 캐릭터 이름). 이 파일에도 그 글자가 없게 코드 포인트 · 뒤집은 글자로 만든다.
    static let banned: [String] = [
        String(String.UnicodeScalarView([UInt32(0xB8E8), 0xB3CC, 0xD504].compactMap { Unicode.Scalar($0) })),
        String("hplodur".reversed()),
        String("flodur".reversed()),
    ]

    @Test("낱말 셋이 제대로 만들어졌다(한 글자 셋 · 영 일곱 · 여섯)")
    func bannedWordsAreBuilt() {
        #expect(Self.banned.map(\.count) == [3, 7, 6])
        #expect(Self.banned[1].hasPrefix("r") && Self.banned[2].hasSuffix("f"))
    }

    @Test("원작 캐릭터 이름(한 · 영, 대소문자 무관)이 Sources · Tests · scripts · CHANGELOG 어디에도 없다 · 순록 노드 이름은 check.reindeer.*")
    func noTrademarkedNameInTheRepository() throws {
        let root = CheckCoreSourceLayout.repoRoot
        let textExtensions: Set<String> = ["swift", "md", "json", "sql", "sh", "py", "txt", "strings", "plist", "metal", "js", "ts", "tsx"]
        var scanned = 0
        var hits: [String] = []
        for dir in ["Sources", "Tests", "scripts"] {
            let base = root.appendingPathComponent(dir, isDirectory: true)
            guard let walker = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            for case let url as URL in walker where textExtensions.contains(url.pathExtension.lowercased()) {
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                scanned += 1
                let lower = text.lowercased()
                for word in Self.banned where lower.contains(word) { hits.append(url.path.replacingOccurrences(of: root.path + "/", with: "")) }
            }
        }
        if let changelog = try? String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8) {
            scanned += 1
            for word in Self.banned where changelog.lowercased().contains(word) { hits.append("CHANGELOG.md") }
        }
        print("[reindeer-aing] 상표 낱말 검사: 파일 \(scanned) 개")
        #expect(scanned > 500, "검사한 파일이 \(scanned) 개뿐 — 저장소 뿌리를 잘못 잡았다")
        #expect(hits.isEmpty, "원작 캐릭터 이름이 나왔다: \(Set(hits).sorted())")
        // 이름 · 노드: 표시 이름과 장식 이름은 순록 낱말만 쓴다.
        for style in ReindeerNoseStyle.allCases {
            #expect(ReindeerAingDecor.pieceNames(style: style).allSatisfy { $0.hasPrefix("check.reindeer.") })
        }
        #expect(ReindeerAingFinish.markerName == "check.reindeerAing" && ReindeerAingDecor.decorNodeName == "check.reindeerDecor")
        for word in Self.banned {
            #expect(!ReindeerAingArt.displayName.lowercased().contains(word) && !ReindeerAingEvent.lockedHintDuring.lowercased().contains(word)
                    && !ReindeerAingEvent.lockedHintAfter.lowercased().contains(word) && !EventMissionCopy.sectionTitle.lowercased().contains(word))
        }
    }
}
