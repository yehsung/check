import Foundation

/// 폰 색 토큰의 **숫자**(플랫폼 무관 — macOS `swift test` 가 대비를 잰다). 색 객체는 iOS 층 `MobileTheme` 이 이 값으로 만든다.
///
/// **밤 유리 · 라벤더(12-08 새 디자인 — 대표 #d_YPZvkdjdFjHE "A 밤 유리로, 강조색은 라벤더" · #d_4ipI2nzxoLHP "이번 판에 새 디자인 전체를 넣기")**.
/// 값의 정본은 `.claude/mobile-design-1207/spec/TOKENS.md` §1(어두운) · §7(밝은 — 라벤더 안개 #d_sb6XSPfE5Za1). **한 줄 = 토큰 하나(라이트/다크 쌍)**.
/// - 어두운 바탕 #1A1C26 은 그대로(대표 #d_R6drvoxADwEk "바탕은 지금 남색 그대로" — 맥과 같은 남색). 면 · 유리 · 채움은 시안의 흰 비율을 남색 위에서 다시 잰 값.
/// - 강조 = 라벤더 #C9B8FF 한 색(단추 · 스위치 · 선택 탭 · 링크 · 진행 막대). 그 위 글자는 잉크 #17122B(흰 글자는 1.78:1 — 쓰지 않는다).
///   민트 #7BE0B5 는 '근무 중'(+ 근무 기록 잔디)에만. AI 토큰 = 강조. 배지 = 강조 칠 + `onBadge`.
/// - 글자 2 · 3 의 '흰'은 #FFFFFF 에 알파(58% · 54%) — 남색 면 · 꼬리표 위 4.5:1.
/// - 밝은 판: 바탕 #EEEAF7 · 면 #F8F6FC · 글 #241F30(순검정 · 새하얀 쓰지 않음). 주 단추는 어두운 판과 같은 #C9B8FF + 글 #33257A.
///   기준표에 없던 밝은 값은 안드로이드 판 14 가 메웠다(2차 면 #F3F0F9 · 채움 8/6% · 구분선 8% · 받은 말풍선 = 면) — 기준표가 짚은 값을
///   라벤더 안개 위에서 다시 잰 결과 위험 #BC2D33 · 대기 #935700 · 글 3 65% 로 한 단계 짙게 했다(바탕 · 꼬리표 위 4.5:1).
///   인계 `.claude/mobile-design-1207/android/stage0-tokens.md`.
/// - 안드로이드 `AingPalette`(Kotlin)가 이 파일을 읽어 토큰마다 대조한다(`AingPaletteSwiftContractTest`) — 이름 · 값을 바꾸면 두 파일과 계약 맵을 한 커밋에.
package enum MobileThemePalette {
    /// 한 색(0…1) + 불투명도. 불투명도가 1 이 아니면 색 객체도 같은 불투명도로 만들어 **아래 면에 겹쳐** 그린다(CSS rgba 와 같다).
    package struct RGB: Equatable, Sendable {
        package let r: Double
        package let g: Double
        package let b: Double
        package let alpha: Double

        package init(_ r: Double, _ g: Double, _ b: Double, alpha: Double = 1) {
            self.r = r
            self.g = g
            self.b = b
            self.alpha = alpha
        }

        package init(hex: UInt32, alpha: Double = 1) {
            self.init(Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255, alpha: alpha)
        }

        /// 0…255 정수 채널(시안 rgba(60,60,67,.74) 를 그대로 옮기기 위한 모양).
        package init(r255 r: Int, g255 g: Int, b255 b: Int, alpha: Double = 1) {
            self.init(Double(r) / 255, Double(g) / 255, Double(b) / 255, alpha: alpha)
        }

        /// 불투명한 `backdrop` 위에 겹친 결과(불투명).
        package func composited(over backdrop: RGB) -> RGB {
            let a = alpha
            return RGB(r * a + backdrop.r * (1 - a), g * a + backdrop.g * (1 - a), b * a + backdrop.b * (1 - a))
        }

        /// 같은 색, 다른 불투명도.
        package func opacity(_ value: Double) -> RGB {
            RGB(r, g, b, alpha: value)
        }

        /// WCAG 상대 휘도(불투명 색 기준 — 반투명이면 먼저 `composited(over:)`).
        package var relativeLuminance: Double {
            func channel(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
        }

        /// WCAG 대비(1…21). 반투명 색은 상대 면 위에 겹친 뒤 잰다.
        package func contrast(against other: RGB) -> Double {
            let fg = alpha < 1 ? composited(over: other) : self
            let a = fg.relativeLuminance, b = other.relativeLuminance
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }

        /// 0xRRGGBB(반올림). 위젯 표 대조용.
        package var hex: UInt32 {
            func byte(_ v: Double) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
            return (byte(r) << 16) | (byte(g) << 8) | byte(b)
        }
    }

    /// 한 토큰의 라이트·다크 값.
    package struct Pair: Equatable, Sendable {
        package let light: RGB
        package let dark: RGB

        package init(light: RGB, dark: RGB) {
            self.light = light
            self.dark = dark
        }

        /// 같은 값(라이트·다크 구분 없음 — 메달·나무판 같은 재질).
        package init(both: RGB) {
            self.init(light: both, dark: both)
        }
    }

    // MARK: 바탕 · 면 · 유리 · 선

    /// 화면 바탕(어두운 #1A1C26 그대로 — 세 기기 공용 남색 · 밝은 라벤더 안개).
    package static let background = Pair(light: RGB(hex: 0xEEEAF7), dark: RGB(hex: 0x1A1C26))
    /// 면: 카드 · 목록 묶음 · 보조 단추 · 알약 · 원 단추 · **시트 바탕** · 유리 대체(투명도 줄이기). 흰 6% 를 바탕에 겹친 불투명 값.
    package static let surface = Pair(light: RGB(hex: 0xF8F6FC), dark: RGB(hex: 0x282A33))
    /// 2차 면: 얼굴 받침 · **시트 안 묶음** · 받은 말풍선(어두운). 흰 10% 를 바탕에 겹친 불투명 값.
    package static let surface2 = Pair(light: RGB(hex: 0xF3F0F9), dark: RGB(hex: 0x31333C))
    /// 트랙 · 꼬리표 · 칩 바탕. **2차 면 위에는 꼬리표를 두지 않는다**(글 3 4.16:1).
    package static let fill = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.08), dark: RGB(hex: 0xFFFFFF, alpha: 0.08))
    /// 빈 잔디 칸 · 꺼진 단추 바탕.
    package static let fill2 = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.06), dark: RGB(hex: 0xFFFFFF, alpha: 0.06))
    /// 1pt 줄 사이 선.
    package static let separator = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.08), dark: RGB(hex: 0xFFFFFF, alpha: 0.08))
    /// 무대 유리 판만(뒤로 캐릭터가 지나가는 곳 — 흐림 7). 카드 · 단추 · 시트는 불투명 `surface`.
    package static let glass = Pair(light: RGB(r255: 248, g255: 246, b255: 252, alpha: 0.7), dark: RGB(r255: 40, g255: 42, b255: 52, alpha: 0.74))
    /// 테(면 · 유리 · 단추 · 칩) 1pt.
    package static let stroke = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.07), dark: RGB(hex: 0xFFFFFF, alpha: 0.1))
    /// 옛 이름 — 화면이 `stroke` 로 옮겨 갈 때까지 같은 값(토큰 표에는 세지 않는다).
    package static var glassLine: Pair { stroke }
    /// 안쪽 위 1pt 하이라이트.
    package static let highlight = Pair(light: RGB(hex: 0xFFFFFF, alpha: 0.9), dark: RGB(hex: 0xFFFFFF, alpha: 0.18))
    /// 게임 그림 위 딱지(흐림 없음 · 두 모드 같은 값 — 그림이 밤 톤).
    package static let glassChip = Pair(both: RGB(r255: 30, g255: 32, b255: 42, alpha: 0.72))
    /// 게임 그림 위 딱지의 강조 글 · 점('내 차례' · '신청 N' · '초대 N'). 딱지 바탕(`glassChip`)이 두 모드 같은 밤 톤이라 강조도 두 모드 같은
    /// 라벤더다 — 밝은 `accent`(#6346C4)는 이 바탕 위에서 읽히지 않았다(12-11 밝은 그림).
    package static let accentOnGlass = Pair(both: RGB(hex: 0xC9B8FF))
    /// 받은 말풍선(어두운 = 2차 면 · 밝은 = 면).
    package static let bubbleIn = Pair(light: RGB(hex: 0xF8F6FC), dark: RGB(hex: 0x31333C))

    // MARK: 글자

    package static let label = Pair(light: RGB(hex: 0x241F30), dark: RGB(hex: 0xF4F4F7))
    package static let label2 = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.68), dark: RGB(hex: 0xFFFFFF, alpha: 0.58))
    /// 3단 **기호**(꺾쇠 · 빈 원). 글자에는 쓰지 않는다.
    package static let label3 = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.4), dark: RGB(hex: 0xFFFFFF, alpha: 0.46))
    /// 3단 **글자**(개수 · 순위 번호 · 자리표시). 면 · 꼬리표 위 4.5:1.
    package static let label3Text = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.65), dark: RGB(hex: 0xFFFFFF, alpha: 0.54))

    // MARK: 뜻 색 — 이 뜻으로만 쓴다(라벤더 = 선택 · 진행 · 링크 · 주요 동작 · 민트 = 근무 중만 · 앰버 = 끊김 · 빨강 = 위험)

    /// 강조 글자 · 기호 · 선택 탭 · 링크 · 진행 막대 · 스위치 길.
    package static let accent = Pair(light: RGB(hex: 0x6346C4), dark: RGB(hex: 0xC9B8FF))
    /// 강조 채움: 주 단추 · 보낸 말풍선 · 체크 원(위 글자 `onAccentFill`). 두 모드 같은 라벤더.
    package static let accentFill = Pair(both: RGB(hex: 0xC9B8FF))
    /// 틴트: 그룹 표지 · '나' 칩 · 틴트 단추 · 내 반응.
    package static let accentTint = Pair(light: RGB(hex: 0x6346C4, alpha: 0.1), dark: RGB(hex: 0xC9B8FF, alpha: 0.14))
    /// 틴트 테 · 입력 중 테.
    package static let accentLine = Pair(light: RGB(hex: 0x6346C4, alpha: 0.3), dark: RGB(hex: 0xC9B8FF, alpha: 0.22))
    /// accentFill 위 글자 · 기호(잉크).
    package static let onAccentFill = Pair(light: RGB(hex: 0x33257A), dark: RGB(hex: 0x17122B))
    // MARK: 대화창 강조 — 〔1.0.25 출시 전 · 대표 12-12〕 어두운 모드만 1.0.24 파랑

    // 대표 원문: "채팅창 같은곳은 화이트모드면 몰라도 블랙 모드일땐 지금 배포버전 앱 처럼 파란게 디자인적으로 더 나아보이네.."
    // 대화방(1:1 · 그룹) 안 강조 다섯 벌이다 — 밝은 모드는 위 라벤더 값 그대로, 어두운 모드는 1.0.24(031f7eb6)의 파랑 값 그대로.
    // 구성은 두 모드 같고 색만 다르다(상시 규칙 #r_HxsSbcUerv2o). 안드로이드도 같은 값을 쓴다.

    /// 대화창 강조 글자 · 기호(새 글 단추 · 받은 말풍선 링크 · 안 읽음 '1' · 지난 글 더 보기 · 내 반응 · 쓰기 칸 커서).
    package static let chatAccent = Pair(light: accent.light, dark: RGB(0.33, 0.67, 1.0))
    /// 대화창 강조 채움: 보낸 말풍선 · 보내기 단추.
    package static let chatAccentFill = Pair(light: accentFill.light, dark: RGB(hex: 0x2A74DE))
    /// `chatAccentFill` 위 글자 · 기호(어두운 = 흰색 — 1.0.24 와 같다).
    package static let onChatAccentFill = Pair(light: onAccentFill.light, dark: RGB(hex: 0xFFFFFF))
    /// 대화창 틴트(내 반응 칩 · 지난 글 더 보기 알약).
    package static let chatAccentTint = Pair(light: accentTint.light, dark: RGB(0.33, 0.67, 1.0, alpha: 0.11))
    /// 대화창 틴트 테(내 반응 칩).
    package static let chatAccentLine = Pair(light: accentLine.light, dark: RGB(0.33, 0.67, 1.0, alpha: 0.38))

    /// 선택 탭 글자 · 기호 — 이름만 남긴 `accent` 별칭.
    package static let tabSelected = Pair(light: RGB(hex: 0x6346C4), dark: RGB(hex: 0xC9B8FF))
    /// 내 줄 바탕(순위 · 명단의 '나').
    package static let mineHighlight = Pair(light: RGB(hex: 0x6346C4, alpha: 0.06), dark: RGB(hex: 0xC9B8FF, alpha: 0.07))

    /// 근무 중 글자(+ 근무 기록 잔디) — 이 둘에만.
    package static let working = Pair(light: RGB(hex: 0x107449), dark: RGB(hex: 0x7BE0B5))
    /// 근무 중 점 · 링.
    package static let workingDot = Pair(light: RGB(hex: 0x2FC47E), dark: RGB(hex: 0x7BE0B5))
    package static let workingTint = Pair(light: RGB(hex: 0x2FC47E, alpha: 0.14), dark: RGB(hex: 0x7BE0B5, alpha: 0.14))
    /// 쉬는 중 · 근무 안 함 글자 = 글 2 값(색 없음). 점은 부품이 그리지 않는다.
    package static let offWork = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.68), dark: RGB(hex: 0xFFFFFF, alpha: 0.58))
    /// = 글 3 기호 값.
    package static let offWorkDot = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.4), dark: RGB(hex: 0xFFFFFF, alpha: 0.46))
    /// 연결 끊김 · 대기 글자.
    package static let pending = Pair(light: RGB(hex: 0x935700), dark: RGB(1.0, 0.72, 0.33))
    package static let pendingDot = Pair(light: RGB(hex: 0xFFA826), dark: RGB(1.0, 0.72, 0.33))
    package static let pendingTint = Pair(light: RGB(hex: 0xFFA826, alpha: 0.16), dark: RGB(1.0, 0.72, 0.33, alpha: 0.16))
    /// 위험 · 기권 · 삭제 · 나가기 확인 · 오류 한 줄에만(배지 · 차례 · 순위 · 안 읽음 금지).
    package static let danger = Pair(light: RGB(hex: 0xBC2D33), dark: RGB(1.0, 0.45, 0.46))
    /// 옅은 빨강 알약.
    package static let dangerTint = Pair(light: RGB(hex: 0xBC2D33, alpha: 0.1), dark: RGB(1.0, 0.45, 0.46, alpha: 0.1))
    /// 빨강 채움 · 사진 위 흰 글자 · 기호.
    package static let onDanger = Pair(both: RGB(hex: 0xFFFFFF))
    /// AI 토큰 잔디 · 막대 = 강조.
    package static let aiToken = Pair(light: RGB(hex: 0x6346C4), dark: RGB(hex: 0xC9B8FF))
    /// 숫자 배지 칠(= 강조). 앱 아이콘 배지는 시스템 빨강.
    package static let badge = Pair(light: RGB(hex: 0x6346C4), dark: RGB(hex: 0xC9B8FF))
    /// 배지 위 숫자(밝은 흰 · 어두운 잉크).
    package static let onBadge = Pair(light: RGB(hex: 0xFFFFFF), dark: RGB(hex: 0x17122B))
    /// 줄 · 카드 전체 · 탭 알약 눌림(위에 더한다). 단추 · 알약은 불투명도 75%.
    package static let pressedOverlay = Pair(light: RGB(hex: 0x000000, alpha: 0.04), dark: RGB(hex: 0xFFFFFF, alpha: 0.06))
    /// 막대 · 세그먼트 칠(글 아님 — 진행 · 목표 막대). 밝은 판은 라벤더 안개 위에서 보이게 한 단계 짙게(TOKENS §7).
    package static let barFill = Pair(light: RGB(hex: 0x8C74E4), dark: RGB(hex: 0xC9B8FF))
    /// 밝은 판만 그림자(`lift` — 카드 · 알약 · 탭 막대: 0/1/2 + 0/8/22 두 겹 이 색). 어두운 판은 그림자 없음(알파 0).
    package static let liftShadow = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.05), dark: RGB(hex: 0x000000, alpha: 0))
    /// 고른 탭 알약 · 세그먼트 고른 칸.
    package static let tabPill = Pair(light: RGB(hex: 0xE4DCF6), dark: RGB(hex: 0xFFFFFF, alpha: 0.12))
    /// 안 고른 탭 글자 · 기호(안드로이드 탭 막대 — 아이폰은 시스템 값).
    package static let tabInkOff = Pair(light: RGB(r255: 36, g255: 31, b255: 48, alpha: 0.62), dark: RGB(hex: 0xFFFFFF, alpha: 0.66))

    // MARK: 순위 메달(원 바탕 + 짙은 글자 — 원 안 숫자는 늘 짙다)

    package static let gold = Pair(light: RGB(hex: 0xF5B700), dark: RGB(hex: 0xFFD24A))
    package static let silver = Pair(light: RGB(hex: 0xAAB3C0), dark: RGB(hex: 0xD6DCE6))
    package static let bronze = Pair(light: RGB(hex: 0xD38445), dark: RGB(hex: 0xE0955A))
    package static let goldInk = Pair(both: RGB(hex: 0x4A3500))
    package static let silverInk = Pair(both: RGB(hex: 0x2B313A))
    package static let bronzeInk = Pair(both: RGB(hex: 0x3F1E05))
    /// 왕관 원(어제 1등) 기호 색.
    package static let crownInk = Pair(both: RGB(hex: 0x5A4100))

    // MARK: 그라디언트 — 두 곳(+ 나무판 재질 · 희귀 강조의 무지개)만

    /// '우리 팀' 게이지 전용(맥 gaugeGradient).
    package static let gaugeStops = [RGB(hex: 0x59E0A1), RGB(hex: 0x54ABFF)]
    /// 로그인 버튼 전용(맥 startGradient).
    package static let startStops = [RGB(hex: 0x52D994), RGB(hex: 0x2EAD9E)]
    /// 오목 나무판(외관과 무관).
    package static let woodStops = [RGB(hex: 0xE0BA7D), RGB(hex: 0xC99E61)]
    package static let brandNavy = RGB(hex: 0x1A1A2E)
    package static let brandLavender = RGB(hex: 0x9979E6)

    // MARK: 희귀 강조 — 뽑기 전용 내장 둘(황금 v0.3.54 · 무지개 v0.3.59 · 폰 1.0.10)
    //
    // 쓰는 자리: 뽑기 결과 줄(받침 · 테두리) · 확률 시트의 이름·확률 글자 · 조각 교환 줄의 이름 · 뽑기 전용 타일의 반짝임.
    // 판정은 3D 마감과 한 곳이다(`CharacterManifest.Finish(characterID:)`) — 색 객체는 iOS 층 `MobileTheme.rare(_:)` 가 만든다.

    /// 금빛 **글자·기호**(희귀 강조 — 황금 아잉이 이름 · 뽑기 전용 반짝임). 메달 `gold` 는 원 바탕이라 흰 카드 위 1.8:1 이고,
    /// 글자로 쓰면 라이트에서 안 보인다 — 라이트는 같은 색상(hue)에 밝기만 내려 카드·바탕 위 4.5:1 에 닿게 했다(0.58배).
    /// 다크는 메달 금과 같은 값이다(어두운 판 위에서 이미 8:1 이상). 이름 규칙은 `label3` / `label3Text` 와 같다.
    package static let goldText = Pair(light: RGB(0.53, 0.40, 0.00), dark: RGB(hex: 0xFFD24A))


    /// 무지개 일곱 빛(빨 → 보 차례). **다크 값은 맥 `GachaPalette.rainbowColors` 숫자 그대로**다 — 희귀 강조는 두 플랫폼이
    /// 한 벌이어야 하고(`MeRainbowViewTests` 가 맥 소스를 주석 걷고 글자로 대조한다), 그 일곱이 무지개 아잉이의 신원이다.
    ///
    /// **왜 금 메달처럼 `Pair` 로 가르나**(어느 모드에서나 같은 일곱으로 둘 수도 있었다): 맥 팝오버는 어두운 판 하나뿐이라
    /// 그 일곱은 어두운 바탕용 **밝은 파스텔**이다. 폰은 라이트가 있고, 그대로 쓰면 확률 시트의 이름·확률 **글자**가 사실상
    /// 안 보인다 — 흰 카드 위 파스텔 노랑 1.25:1 · 가장 진한 연보라도 2.39:1(실측). 그래서 라이트는 **색상(hue)과 채도비는
    /// 그대로 두고**(세 채널을 같은 비율로 곱했다 — 0.48~0.66배) 밝기만 각 색이 카드·바탕·2차 상자 위 4.5:1 에 닿는 선까지
    /// 내린 값이다. 일곱이라는 수와 빨 → 보 차례는 두 모드가 같다.
    /// (12-08 새 디자인 0단계: 밝은 바탕이 라벤더 안개 #EEEAF7 로 한 단 어두워져 옛 라이트 일곱이 4.25~4.39:1 로 떨어졌다 —
    /// 같은 규칙대로 세 채널을 한 비율로 한 걸음 더 내렸다(금빛 글자도). 다크는 그대로.)
    package static let rainbowStops: [Pair] = [
        Pair(light: RGB(0.61, 0.34, 0.39), dark: RGB(1.00, 0.56, 0.64)),
        Pair(light: RGB(0.54, 0.38, 0.24), dark: RGB(1.00, 0.72, 0.44)),
        Pair(light: RGB(0.46, 0.42, 0.20), dark: RGB(1.00, 0.90, 0.43)),
        Pair(light: RGB(0.28, 0.46, 0.30), dark: RGB(0.56, 0.90, 0.61)),
        Pair(light: RGB(0.28, 0.43, 0.57), dark: RGB(0.49, 0.76, 1.00)),
        Pair(light: RGB(0.41, 0.39, 0.64), dark: RGB(0.65, 0.61, 1.00)),
        Pair(light: RGB(0.53, 0.35, 0.58), dark: RGB(0.91, 0.61, 1.00)),
    ]

    /// 맥과 대조하는 **정본 일곱**(= 다크 값 — 맥이 쓰는 그 숫자).
    package static var rainbowSpectrum: [RGB] { rainbowStops.map(\.dark) }

    /// 희귀 받침(결과 줄 바탕)의 세기 — 금 14% 와 같다.
    package static let rareTintOpacity = 0.14

    // MARK: 이니셜 원 — 맥 해시 팔레트 6색의 틴트형(틴트 원 + 진한 글자)

    /// 글자 색(원 바탕은 이 색의 `avatarTintOpacity`). 순서는 맥 `CheckTheme.avatarPalette` 와 같다(파랑 · 청록 · 주황 · 분홍 · 보라 · 초록).
    package static let avatarInks: [Pair] = [
        Pair(light: RGB(hex: 0x365AC0), dark: RGB(hex: 0xA0BAFF)),
        Pair(light: RGB(hex: 0x176C67), dark: RGB(hex: 0x5DD3CB)),
        Pair(light: RGB(hex: 0x8E510C), dark: RGB(hex: 0xF5B36A)),
        Pair(light: RGB(hex: 0xA73658), dark: RGB(hex: 0xF6A0B5)),
        Pair(light: RGB(hex: 0x6F46C1), dark: RGB(hex: 0xC5ABF4)),
        Pair(light: RGB(hex: 0x206D41), dark: RGB(hex: 0x7ED9A2)),
    ]
    package static let avatarTintOpacity = (light: 0.15, dark: 0.16)

    /// 이름 → 팔레트 칸(맥 `CheckTheme.avatarColor(for:)` 와 같은 해시: 유니코드 스칼라 합 mod 6).
    package static func avatarIndex(for seed: String) -> Int {
        let sum = seed.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return abs(sum) % avatarInks.count
    }

    // MARK: 위젯

    /// 위젯 바탕(흰색 / 남색 #232633 — 앱 다크와 같은 가족).
    package static let widgetBackground = Pair(light: RGB(hex: 0xFFFFFF), dark: RGB(hex: 0x232633))

    // MARK: 대비 검사 대상

    /// 글자로 쓰이는 토큰 — 라이트·다크 모두 **카드와 바탕 위** 4.5:1(`BaseThemeTests`).
    package static let textTokens: [(name: String, pair: Pair)] = [
        ("label", label), ("label2", label2), ("label3Text", label3Text),
        ("accent", accent), ("working", working), ("offWork", offWork), ("pending", pending),
        ("danger", danger), ("aiToken", aiToken), ("chatAccent", chatAccent),
    ]

    /// 틴트 바탕 위 같은 가족 글자(칩 · 틴트 버튼) — 카드 위에 겹친 틴트에서 4.5:1.
    package static let tintedTextPairs: [(name: String, text: Pair, tint: Pair)] = [
        ("accent/accentTint", accent, accentTint),
        ("chatAccent/chatAccentTint", chatAccent, chatAccentTint),
        ("working/workingTint", working, workingTint),
        ("pending/pendingTint", pending, pendingTint),
        ("danger/dangerTint", danger, dangerTint),
    ]
}
