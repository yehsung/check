import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import CheckCore

// MARK: - 기본 아바타 = 착용 캐릭터 (2026-09-20 사용자 요청 — 맥, 작업 M)
//
// "유저들 프로필 기본값으로 장착중인 캐릭터로 뜨게 해줘. 지금은 별명의 첫글자가 들어가 있잖아. 그거 말고.
//  프로필 사진 직접 업로드한 사람은 업로드한 사진으로 뜨는거 유지하고."
//
// 사람 아바타의 우선순위(정본은 코어 `AppUserCharacterDirectory.avatar(for:photoURL:)` — 폰과 한 규칙):
//   ① 올린 사진 → ② 그 사람의 착용 캐릭터(neutral 초상 · 원형) → ③ 캐릭터를 **모를 때만** 이니셜(첫 조회 전 · 표에 없는 사람 ·
//   이 빌드가 모르는 새 캐릭터). 착용값 null 은 아잉이다. 사진을 불러오는 중이거나 실패하면 이니셜이 아니라 캐릭터로 떨어진다.
//
// 자리 규칙(2026-12-06 결재 #d_ZyQZSTg31DEm "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터" — 세 기기 공통):
//   · `CheckAvatarView` 는 **줄 얼굴 전용**이다 — 목록 · 명단 · 순위 · 대화 · 로비 · 결과 줄 · 확성기 · 홈 사람 줄. 나도 예외 없이 사진 먼저.
//   · **무대**(팝업 머리 · 메뉴바 · 게임 판 · 탁자 · 경주 띠 · 대국 중 상대 카드 · 관전 · 내 전적 · 울트라 콕)는 사진을 보지 않는다 —
//     둥근 얼굴은 `CheckStageFaceView`(아래, 사진 인자가 아예 없다), 초상 카드는 `CharacterPortrait`. 캐릭터를 모르면 아잉(판정 J6 —
//     판 자리는 비울 수 없다). 무대 파일에 이 부품이 다시 들어오면 `FaceRuleStageTests` 가 잡는다.
//
// 표(`AppUserCharacterDirectory`)는 스토어가 받고(`WorkTimerStoreAvatars.swift`), **창 루트 넷**(팝오버 · 설정 · 미니게임 · 오목)이
// `appUserAvatarCharacters(from:)` 로 이 환경값에 건다 — 호출부는 **사용자 id** 만 넘긴다. 환경값이 없는 자리(렌더 테스트가 부품만
// 그릴 때 · 미리보기)는 빈 표 = 지금처럼 이니셜이다.
//
// ★ 초상은 `CheckMascotAssets.image(for:characterID:)` 로 얻지 **않는다** — 그 함수는 모르는 id·깨진 PNG 를 아잉으로 폴백한다(내 캐릭터용
//   규칙). 여기는 **남의 사실**을 그리는 자리라, 그리지 못하면 아잉이 아니라 이니셜이다(`AppUserAvatarArt.portrait(characterID:)`).
//
// ★ 그림은 **`portrait-neutral.png` 한 장**이다(알파 상자로 조인 뒤 캐릭터당 한 번만 디코드·캐시).
//   2026-09-21 사용자 지시 "카드에 나오는 기본 그림으로 해달라"는 **크롭만 고쳐도 충족된다** — 카드 그림(아틀라스 `frontIdle` 셀)과
//   이 PNG 는 **같은 그림의 해상도 차이**다(조인 실루엣 가로/세로 실측: 여우 0.870 대 0.867 · 유령 0.984 대 0.984 ·
//   해파리 0.870 대 0.867 · 시바 0.786 대 0.785 · 다람쥐 0.729 대 0.729 — 같은 자세·같은 비, 192² 대 512 높이).
//   한때 출처를 `CharacterCardArt.image` 로 바꿨다가 **되돌렸다**(2026-09-21). 이유 셋 — 앞의 둘은 다시 쟀다
//   (`V0336AvatarArtBakeProbe.cost`, 테스트 빌드 · 3회 · 캐시 비우고 여섯 캐릭터):
//     · 첫 페인트의 메인스레드 시간 **203ms 대 23ms**(카드 그림 대 초상 — 8.7배). 아바타는 팝오버가 열리자마자 여러 개 뜬다.
//     · 상주 메모리 **아틀라스 21.5MB**(높이 516px 아틀라스 다섯 장 — 폭 1768~2444)가 새로 들어오고, 조인 그림도 4.3MB 대 0.7MB 다.
//     · 초상 디코드가 실패하면 그 함수가 **아잉으로 접어** 남의 얼굴에 아잉이 선다(이 파일의 첫 ★ 이 막는 바로 그 일).

private struct AppUserCharactersKey: EnvironmentKey {
    /// 빈 표(전원 이니셜). 창 루트가 스토어의 표를 걸기 전의 자리 · 부품만 그리는 렌더 테스트가 이 값을 본다.
    static let defaultValue = AppUserCharacterDirectory(knownIDs: [CharacterCatalog.builtInAingID])
}

extension EnvironmentValues {
    /// 사람 아바타가 찾는 캐릭터 한 표. 창 루트가 `appUserAvatarCharacters(from:)` 로 스토어의 표를 건다.
    var appUserCharacters: AppUserCharacterDirectory {
        get { self[AppUserCharactersKey.self] }
        set { self[AppUserCharactersKey.self] = newValue }
    }
}

extension View {
    /// **창 루트 한 곳에서** 부른다(팝오버 `CheckMenuView` · 설정 `CheckSettingsView` · 미니게임 `CheckMiniGameWindowView` ·
    /// 오목 `GomokuPanel`). 이 아래 모든 사람 아바타가 이 스토어의 캐릭터 한 표에서 착용 캐릭터를 찾는다.
    ///
    /// 표를 읽는 것은 작은 감싸개 뷰의 body 다 — 루트 뷰의 body 가 읽으면 표가 바뀔 때마다 팝오버 전체가 다시 평가된다.
    /// 감싸개만 다시 평가되고, 환경값이 바뀐 것을 읽는 쪽(아바타)만 다시 그려진다. `store` 가 nil 이면(스토어 없이 그리는
    /// 오목 렌더 테스트) 빈 표 = 이니셜.
    func appUserAvatarCharacters(from store: WorkTimerStore?) -> some View {
        AppUserAvatarCharactersScope(store: store, content: self)
    }
}

private struct AppUserAvatarCharactersScope<Content: View>: View {
    let store: WorkTimerStore?
    let content: Content

    var body: some View {
        content.environment(\.appUserCharacters, store?.appUserCharacters ?? AppUserCharactersKey.defaultValue)
    }
}

// 힌트 규칙(`avatar(for:photoURL:characterHint:)`)은 **코어에 있다**(`CheckCore/AppUserCharacters.swift`) — 0.3.41 에
// 여기서 올렸다. 폰 순위표가 같은 규칙을 써야 해서다(행이 실은 착용값을 표가 비었을 때 쓴다). 여기 같은 서명을 다시 두면
// 두 모듈에 겹쳐 맥 빌드가 모호해진다.

// MARK: - Avatar view

/// 원형 아바타. 사진 → 착용 캐릭터 → 이니셜 순으로 그린다(위 머리 주석). 사진은 비동기 원격 이미지를 원형으로 그리고,
/// 불러오는 중·실패면 그 사람의 캐릭터(모르면 이니셜 + 해시색)로 떨어진다.
/// 행 아바타 기준 크기는 26pt. 레티나 선명도를 위해 원본 비트맵을 그대로 고해상 보간한다.
struct CheckAvatarView: View {
    let name: String
    /// 이 사람의 사용자 id — 캐릭터 한 표에서 착용 캐릭터를 찾는 열쇠. **기본값이 없다**: 빠뜨린 호출부는 컴파일이 막는다
    /// (기본값을 두면 그 자리만 조용히 이니셜로 남는다). id 를 모르는 자리만 nil 을 **명시**한다 —
    /// 어느 자리가 nil 인지는 `V0335AvatarCharacterTests` 의 소스 계약이 센다(팀 리그 줄은 0.4.3 부터 그룹 표지 `GroupPhotoBadge`).
    let userID: String?
    var avatarURL: URL? = nil
    var size: CGFloat = 26
    /// 소속 센터("서울"/"부산"). nil 이면 배지를 안 그린다 — 기존 호출부는 기본값으로 무영향이다.
    var center: String? = nil
    /// 호출부가 이미 받은 착용값(서버 원문 — 오목 행). 표가 이 사람을 모를 때만 쓴다(`avatar(for:photoURL:characterHint:)`).
    var characterHint: String? = nil

    @Environment(\.appUserCharacters) private var characters

    var body: some View {
        AppUserAvatarFace(
            avatar: characters.avatar(for: userID, photoURL: avatarURL, characterHint: characterHint),
            name: name,
            size: size
        )
            // overlay 라서 **레이아웃 폭을 1pt 도 안 쓴다.** 이름 몫(콕찌르기 81.05pt)이 그대로인 이유가 이것이다.
            .overlay(alignment: .bottomTrailing) {
                if let center { CenterCornerBadge(label: center, avatarSize: size) }
            }
    }
}

/// 판정 결과 → 그림(얼굴 한 벌). 원형 자르기 · 테두리는 얼굴마다 같다(사진 · 캐릭터 · 이니셜이 한 목록에 섞여도 같은 원).
/// **이니셜 원은 이 뷰(와 사진 실패 폴백)에서만** 그린다 — 호출부가 `InitialAvatar` 를 직접 그리면 표를 건너뛴다.
struct AppUserAvatarFace: View {
    let avatar: AppUserAvatar
    let name: String
    let size: CGFloat

    var body: some View {
        if case .photo(let url, _) = avatar {
            RemoteAvatarView(name: name, url: url, size: size, fallback: avatar.afterPhotoFailure)
        } else {
            AppUserAvatarStill(avatar: avatar, name: name, size: size)
        }
    }
}

/// 무대 얼굴 — 게임 판 · 탁자 · 경주 띠 위 선수의 둥근 캐릭터 얼굴(12-06 결재 #d_ZyQZSTg31DEm, 머리 주석 '자리 규칙').
/// **사진 인자가 없다** — 무대 자리에 사진을 넘기는 길을 컴파일러가 막는다. 원 · 받침 · 테두리는 줄 얼굴(`CharacterAvatarFace`)과 같은 그림.
///
/// 캐릭터 고르기: ① `characterID`('나' 자리 — 이 맥에서 고른 캐릭터, 팝업 머리 · 내 카드와 같은 출처) → ② 표가 아는 그 사람의 착용값
/// (표가 이긴다) → ③ 행이 실은 착용값(`characterHint`) → ④ **아잉**(모르는 사람 · 이 빌드가 그리지 못하는 새 캐릭터 — 판정 J6).
/// 줄 얼굴과 달리 이니셜로 떨어지지 않는다(아잉 초상까지 없는 깨진 번들만 이니셜).
struct CheckStageFaceView: View {
    let name: String
    let userID: String?
    var size: CGFloat = 26
    var characterHint: String? = nil
    /// '나' 자리만 — 이 맥에서 고른 캐릭터 id(`ChessPlayerFace.characterID`). 표보다 앞선다.
    var characterID: String? = nil
    /// 화면 읽기 낱말(내 · 상대 · 선수 캐릭터 — 세 기기 같은 낱말). 부르는 자리가 꼭 정한다.
    let role: StageFaceRole
    /// 탈퇴한 사람 자리(마작 `seat.deleted`) — 캐릭터가 없으니 아잉을 세우지 않고 지금 모양(이니셜 '탈' · 흐림은 자리 카드가)
    /// 그대로 둔다(판정 J3). 읽는 말은 자리 카드의 '탈퇴' 글이 한다 — 여기서는 캐릭터 낱말을 붙이지 않는다.
    var departed: Bool = false

    @Environment(\.appUserCharacters) private var characters

    var body: some View {
        if departed {
            AppUserAvatarStill(avatar: .initials, name: name, size: size)
        } else {
            let id = Self.stageCharacterID(characters: characters, userID: userID,
                                           characterHint: characterHint, characterID: characterID)
            AppUserAvatarStill(avatar: .character(id), name: name, size: size)
                .stageFaceSpoken(role)
        }
    }

    /// 그릴 캐릭터 id(순수 — 시험이 값으로 잰다). 늘 이 빌드가 초상을 그릴 수 있는 id 거나 아잉이다.
    static func stageCharacterID(characters: AppUserCharacterDirectory, userID: String?,
                                 characterHint: String?, characterID: String?) -> String {
        if let mine = CharacterSyncDecision.normalized(characterID), AppUserAvatarArt.knownIDs.contains(mine) { return mine }
        if case .character(let id) = characters.avatar(for: userID, photoURL: nil, characterHint: characterHint),
           AppUserAvatarArt.knownIDs.contains(id) {
            return id
        }
        return ChessPlayerFace.fallbackCharacterID
    }
}

/// 판 위 캐릭터 얼굴의 화면 읽기 낱말(12-06 안드로이드 판 13 검토 — 세 기기 같은 세 낱말). 누구 얼굴이든 '내 캐릭터'로 읽히지 않게
/// 부르는 자리가 정한다: 내 자리 · 상대 · 관전하는 두 선수.
enum StageFaceRole: Equatable {
    case mine, opponent, player

    var spoken: String {
        switch self {
        case .mine: "내 캐릭터"
        case .opponent: "상대 캐릭터"
        case .player: "선수 캐릭터"
        }
    }
}

extension View {
    /// 판 위 캐릭터 얼굴(무대 부품 · 초상)을 한 덩이로 묶어 낱말 하나로 읽힌다. 그림 자체는 장식이라 따로 읽지 않는다.
    func stageFaceSpoken(_ role: StageFaceRole) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(role.spoken)
    }
}

/// 사진이 아닌 얼굴(캐릭터 · 이니셜). 사진 로딩 중·실패의 폴백도 이것을 그린다.
private struct AppUserAvatarStill: View {
    let avatar: AppUserAvatar
    let name: String
    let size: CGFloat

    var body: some View {
        if case .character(let id) = avatar, let portrait = AppUserAvatarArt.portrait(characterID: id) {
            CharacterAvatarFace(portrait: portrait, size: size)
        } else {
            // 모르는 사람 · 초상을 그릴 수 없는 캐릭터(에셋 결손) — 아잉으로 단정하지 않고 이니셜.
            InitialAvatar(name: name, size: size)
        }
    }
}

/// 다른 사람의 착용 캐릭터 얼굴 — neutral 초상을 받침 원 안에. 링·표정 변화는 없다(남의 근무 상태는 이 자리가 말하지 않는다).
///
/// ★ 캐릭터마다 여백이 다르므로(아잉 실루엣은 192² 캔버스의 세로 80%) 원본을 그대로 줄이면 크기가 들쭉날쭉하다. 그래서
///   **알파 상자로 조인 초상**(`AppUserAvatarArt.portrait`)을 `portraitBox(diameter:artSize:)` 가 준 상자에 넣는다 —
///   높이를 지름에 맞추고 폭은 원본 비대로 따라간다(가로형은 상한에 걸려 줄어든다).
/// ★ **정사각 상자 + `scaledToFit` 이 아니다.** 그러면 가로가 세로보다 넓은 아잉만 폭 기준으로 맞춰져 혼자 작아진다 —
///   폭·높이를 직접 준다(상자가 이미 원본 비라 `scaledToFit` 은 할 일이 없다).
/// ★ `Image(nsImage:)` 는 `.interpolation` 을 무시한다(`CharacterPortrait` 주석 — 2026-09-13 실측). 그래서 CGImage 로 그린다.
///   보간은 `.high` 다: 여기는 192px 짜리 조인 초상을 16~34pt(@2x 로 33~70px)에 앉히는 자리라 2.7~5.8배 축소다 —
///   이웃 보간은 픽셀을 너무 많이 버린다(메뉴바 18pt 와 같은 이유 — `CheckMascotAssets.currentCharacterIsPixelArt()` 주석).
private struct CharacterAvatarFace: View {
    let portrait: CGImage
    let size: CGFloat

    var body: some View {
        let box = AppUserAvatarArt.portraitBox(
            diameter: size,
            artSize: CGSize(width: portrait.width, height: portrait.height)
        )
        ZStack {
            Circle().fill(AppUserAvatarArt.backdrop)
            Image(decorative: portrait, scale: 1)
                .resizable()
                .interpolation(.high)
                .frame(width: box.width, height: box.height)
                .offset(y: box.offsetY)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// 사람 아바타에 그릴 캐릭터 초상(맥). 초상은 **이미 `check_check.bundle` 에 있다** — `Characters/<id>/portrait-neutral.png` 와
/// 아잉 `aing-neutral.png`(`CheckMascotAssets.portraitURL(for: .neutral, characterID:)` 가 둘 다 찾는다). 새 자원 번들을 만들지 않으므로
/// 배포 스크립트(`scripts/build-local.sh` — `check_check.bundle` 하나만 복사한다)는 고칠 것이 없다(코어 `AppUserCharacters.swift` 머리 결정).
enum AppUserAvatarArt {
    /// 원 안에 놓을 그림 상자(pt). 지름과 **원본 그림의 비**만으로 정해지는 순수 계산이다 —
    /// `portraitBox(diameter:artSize:)` 만 만든다.
    struct PortraitBox: Equatable {
        var width: CGFloat
        var height: CGFloat
        /// 위로 올리는 양(음수 = 위). **아래 끝을 원 아래 끝에 맞춘다** — 레퍼런스가 그 자리라서다.
        /// 그래도 발 가장자리는 잘린다(아래 15% 행 실측 0~38.7% · 레퍼런스 20.9%). 통째로 없어지지 않을 뿐이다.
        var offsetY: CGFloat
    }

    /// **높이 기준**: 조인 그림의 높이를 지름의 이 배로 맞춘다. 폭은 원본 비대로 따라간다.
    ///
    /// ### 레퍼런스 1.018 / 0.800 이 어디서 나왔나
    /// 기준은 조영서 님이 **프로필 사진으로 올린 그림**이다(110×130 JPG — 2026-09-21). 사진 아바타는
    /// `scaledToFill` + 원형 자르기라, 그 사진 좌표로 되짚으면 원은 **지름 110px(=사진 폭) · 중심 (55, 65)** 이다.
    /// 그 원을 기준으로 배경색과 28 이상 다른 픽셀의 상자를 재면 x 14~101 · y 8~119 —
    /// **높이 112px = 1.018 지름 · 폭 88px = 0.800 지름**, 상자 중심은 원 중심에서 0.009 지름만 위,
    /// 위 끝 −0.518 · **아래 끝 +0.500(원 아래 끝에 정확히 닿는다)**.
    ///
    /// ### 레퍼런스도 잘린다
    /// 그 원에서 실루엣의 **5.4%** 가 원 밖이다 — 위 15% 행 28.5% · **아래 15% 행 20.9%**.
    /// 그러니 "발끝이 남는다"가 아니라 **발 가장자리도 잘리되 통째로 사라지지는 않는다**가 맞다.
    /// 여섯 캐릭터 × 열한 후보를 나란히 구워 골랐다(@26pt 실측):
    /// - 옛 값(정사각 1.20 · 아래로 +0.15)은 **아래 15% 행이 여섯 다 100% 잘렸다**(전체 잘림 19.9~33.3%) — 발이 통째로 없어졌다.
    /// - 이 값(높이 1.03 · 위로 0.015)은 전체 잘림 2.2~8.7%(레퍼런스 5.4%), 아래 15% 행 0~38.7%(레퍼런스 20.9%).
    /// 1.018 이 아니라 1.03 인 이유는 26pt 에서 얼굴이 읽히려면 작은 쪽으로 기울면 안 되기 때문이다(+1.2%).
    static let artHeightFraction: CGFloat = 1.03
    /// **가로 상한**: 폭이 지름의 이 배를 넘으면 폭을 여기에 맞추고 높이를 비율대로 줄인다.
    /// 여섯 중 가로가 세로보다 넓은 **아잉(조인 164×154 — 비 1.065)만** 걸린다: 높이 1.03 이면 폭이 1.097 이 돼 팔이 좌우로 잘린다.
    /// 유령(비 0.984)은 폭 1.014 로 아슬하게 안 걸린다 — 상한을 1.01 로 낮추면 유령도 걸려 혼자 작아진다.
    static let artMaxWidthFraction: CGFloat = 1.02
    /// 그림을 **위로** 올리는 양(지름 대비). 레퍼런스처럼 **아래 끝을 원 아래 끝(+0.500)에 맞춘** 값이다 —
    /// 중심 = 0.500 − 1.03/2 = **−0.015**. (레퍼런스 자신의 중심은 −0.009 다. 높이가 1.018 이라 그만큼만 올라간다.)
    /// 옛 값은 +0.15(아래로)였고, 그것이 아래 15% 행을 통째로 잘라 먹은 범인이다.
    static let artOffsetFraction: CGFloat = -0.015
    /// 받침 원. 어두운 행 위에서 캐릭터 윤곽이 묻히지 않을 만큼만 밝다.
    static let backdrop = Color.white.opacity(0.14)

    /// 지름과 원본 비로 그림 상자를 정한다. **순수 함수** — 뷰 없이 값으로 검증한다(`V0336AvatarArtTests`).
    /// 원본 비를 모를 때(0·음수 크기)는 정사각으로 접는다 — 그림이 사라지는 것보다 낫다.
    nonisolated static func portraitBox(diameter: CGFloat, artSize: CGSize) -> PortraitBox {
        let offsetY = diameter * artOffsetFraction
        guard diameter > 0, artSize.width > 0, artSize.height > 0 else {
            let side = max(0, diameter) * artHeightFraction
            return PortraitBox(width: side, height: side, offsetY: offsetY)
        }
        var height = diameter * artHeightFraction
        var width = height * (artSize.width / artSize.height)
        let maxWidth = diameter * artMaxWidthFraction
        if width > maxWidth {
            width = maxWidth
            height = width * (artSize.height / artSize.width)
        }
        return PortraitBox(width: width, height: height, offsetY: offsetY)
    }

    /// 이 빌드가 **초상을 그릴 수 있는** 캐릭터 id(아잉 포함). 캐릭터 한 표의 '아는 캐릭터'다 — 목록에 있어도 초상이 없는 id 를
    /// '안다'고 하면 빈 그림이 선다(코어 접기 규칙). 번들 카탈로그를 한 번 훑는다.
    static let knownIDs: [String] = CheckMascotAssets.catalog.allIDs.filter { id in
        // 원격 그림 캐릭터(눈사람 아잉이)는 늘 안다 — 초상은 받아 둔 것 또는 아잉 기본 초상이라 빈 그림이 서지 않는다(남의 착용이 이니셜이 아니라
        // 눈사람 · 없으면 아잉 — 계약 '앱 몫' 2번). 여기서 초상을 묻지 않는다: 묻는 순간 앱을 켤 때마다 받기가 열린다(`SnowmanArt` 머리말 3).
        if RemoteArtCharacters.entry(id) != nil { return true }
        guard let url = CheckMascotAssets.portraitURL(for: .neutral, characterID: id) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// 알파 상자로 조인 neutral 초상. 캐릭터당 한 번만 디코드·조인한다(행은 hover·갱신마다 다시 그려진다).
    /// 초상이 없거나 깨졌으면 nil — **아잉으로 폴백하지 않는다**(호출부가 이니셜을 그린다).
    ///
    /// ★ 모르는 id 를 끊는 가드가 **따로 없는 이유**: `portraitURL(for:characterID:)` 자체가 카탈로그에 없는 id 에 nil 을 준다.
    ///   폴백이 있는 함수(`CheckMascotAssets.image(for:characterID:)` · `CharacterCardArt.image`)를 여기에 끼우면 그 순간
    ///   **남의 얼굴에 아잉이 선다** — 2026-09-21 에 한 번 그렇게 바꿨다가 되돌렸다(머리 주석 ★).
    @MainActor
    static func portrait(characterID: String) -> CGImage? {
        IsulArtRevision.observe(characterID: characterID)
        PeperoArtRevision.observe(characterID: characterID)
        SnowmanArtRevision.observe(characterID: characterID)
        if let hit = cache[characterID] { return hit }
        guard let url = CheckMascotAssets.portraitURL(for: .neutral, characterID: characterID),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let raw = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        // 황금 아잉이(v0.3.54)의 초상엔 후광이 구워져 있다(몸 0.88배 + 둘레 빛). 알파 상자로 조이면 빛까지 '몸'으로 쳐서 26pt 원에서
        // 얼굴이 18pt 로 작아진다(다른 캐릭터 19.4~23.3pt — V0336 얼굴 크기 계약 실측). 그래서 **몸 상자 + 둘레 8%** 로 잘라 다른
        // 캐릭터와 같은 눈금에 세운다 — 남는 빛은 몸 둘레 고리로 보이고, 자른 가장자리는 원이 가린다(`bodyFramed` 주석).
        // 무지개 아잉이(v0.3.59)의 초상도 같은 규약(같은 2D 몸 · 무지개 후광)이라 같이 자른다 — 희귀 마감 = 후광 구운 초상.
        // 케이크 아잉이(v0.3.66)의 초상은 같은 2D 몸(0.88배) 위에 **불투명 장식**(딸기 · 초 · 크림)을 얹었다 — 알파 상자로 조이면 장식까지 '몸'이라
        // 얼굴이 작아진다. 그래서 몸 상자(폭 · 바닥 + 몸 비)에 둘레 8% 로 잘라 아잉 변형(금 · 무지개)과 같은 눈금에 세운다(`framing`).
        let tight: CGImage
        switch framing(characterID: characterID) {
        case .tight: tight = CharacterCardArt.tightened(raw)
        case .bodyFramed: tight = CharacterCardArt.bodyFramed(raw)
        case .cakeBodyFramed: tight = CharacterCardArt.cakeBodyFramed(raw)
        }
        cache[characterID] = tight
        return tight
    }

    /// 초상을 어떻게 조이는가.
    enum Framing: Equatable, Sendable {
        /// 알파 상자(보통 캐릭터 · 아잉).
        case tight
        /// 불투명 몸 상자 + 둘레 8% — 후광을 구운 희귀 마감(황금 · 무지개).
        case bodyFramed
        /// 몸 상자(폭 · 바닥 + 몸 비) + 둘레 8% — 머리 위에 불투명 장식이 선 케이크 둘 · 이슬(병뚜껑).
        case cakeBodyFramed
    }

    /// 이 캐릭터 초상의 조이기(순수 — 시험이 같은 판정으로 기대값을 만든다).
    nonisolated static func framing(characterID: String) -> Framing {
        let finish = CharacterManifest.Finish(characterID: characterID)
        // 이슬 아잉이(v0.3.74)도 같은 2D 몸(0.88배) 위에 **불투명 병뚜껑**이 머리 위에 섰다 — 케이크와 같은 자르기(몸 상자 + 둘레 8%)로
        // 얼굴을 아잉 변형과 같은 눈금에 세운다(코어 `isCake` 는 케이크 뜻만이라 따로 묻는다 — 설계서 §2 함정).
        if finish.isCake || finish == .isul { return .cakeBodyFramed }
        // 빼빼로 아잉이(v0.3.77)는 **알파 상자**다(케이크 자르기가 아니다). 같은 2D 몸(0.88배) 앞에 몸보다 넓은 불투명 상자가, 머리 위로 막대가 섰다 —
        // 케이크 자르기는 불투명 상자 폭을 몸 폭으로 읽어 얼굴이 15% 작아진다(실측 46pt 눈금 0.2469 대 이슬 · 초코 0.2896). 알파 상자(V0336 표
        // 168×160)는 상자 옆 넘침 · 막대 높이가 케이크의 둘레 8% 와 **비슷해** 얼굴이 이슬 · 케이크보다 **3.6% 작은** 눈금에 선다(실측 0.2793 —
        // 같은 눈금은 아니다). 막대가 머리 양옆으로 솟아 머리(가운데 띠 첫 잉크)는 한 행 남짓 아래에 선다(V0336 topGap 한도를 빼빼로만 따로 둔
        // 이유). 눈금은 `V0377PeperoMac3DTests.avatarFaceMatchesTheOtherVariants`(5% 안 · 케이크 자르기 기준선 10% 넘게)가 맞댄다.
        if finish == .pepero { return .tight }
        return finish.isRare ? .bodyFramed : .tight
    }

    /// 이 캐릭터의 조인 그림을 버린다 — 다음 조회가 초상을 다시 읽는다(그림 저장소 `IsulArt` 가 새 초상을 받았을 때 — v0.3.74).
    @MainActor
    static func forget(characterID: String) {
        cache[characterID] = nil
    }

    @MainActor private static var cache: [String: CGImage] = [:]
}

/// 아바타 모서리에 얹는 소속 센터 배지. 두 글자를 그대로 적는다.
/// 캡슐 폭이 아바타 지름을 넘지 않게 잡아 이웃(이름 텍스트)과 겹치지 않는다 —
/// overlay 는 폭을 안 쓰지만 **그림은 이웃 위에 그려지므로** 넘치면 이름 첫 글자를 덮는다.
struct CenterCornerBadge: View {
    let label: String
    let avatarSize: CGFloat

    /// 글자 크기는 아바타에 비례시킨다(26pt 아바타 → 7pt). 화면마다 아바타가 22~30pt 로 달라서
    /// 고정값을 쓰면 미니게임(22pt)에서만 배지가 아바타를 잡아먹는다.
    private var fontSize: CGFloat { max(6, (avatarSize * 0.24).rounded()) }

    var body: some View {
        Text(label)
            // .rounded 는 작은 한글에서 획을 굵게 유지해 1× 에서 덜 뭉갠다.
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
            // 어두운 알약 + 흰 글자. 아바타 해시색이 무엇이든 대비가 유지된다(아바타 색은 사람마다 다르다).
            .background(Capsule().fill(Color.black.opacity(0.78)))
            .overlay(Capsule().stroke(Color.white.opacity(0.55), lineWidth: 0.5))
            // x 를 더 주면 캡슐이 아바타 오른쪽으로 나가지만, 아바타와 이름 사이 간격이 10pt 라
            // 이름 글자를 덮지는 않는다(콕찌르기 행 기준 넘침 4pt).
            .offset(x: 4, y: 2)
    }
}

// MARK: - Initial (fallback) avatar

/// 이름 이니셜 + 해시색 원형 아바타. **캐릭터를 모를 때만** 쓰는 마지막 폴백이다(사진 실패는 먼저 캐릭터로 떨어진다).
/// `AppUserAvatarStill` 이 판정 결과가 이니셜일 때 그린다 — 호출부가 직접 그리지 않는다.
struct InitialAvatar: View {
    let name: String
    var size: CGFloat = 30

    private var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "?" : String(trimmed.prefix(1))
    }

    var body: some View {
        let color = CheckTheme.avatarColor(for: name)
        Text(initial)
            .font(.system(size: size * 0.44, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                Circle().fill(
                    LinearGradient(
                        colors: [color, color.opacity(0.72)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            )
            .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
    }
}

// MARK: - Remote avatar

/// URL 기반 원형 이미지 아바타.
/// - file URL 또는 캐시 hit은 동기 로드해 스냅샷/첫 프레임에서도 즉시 표시된다.
/// - http(s) URL은 `URLSession`으로 비동기 로드하고 성공 시 `NSCache`에 저장한다.
/// - 로딩 중/실패 시에는 `fallback`(= `AppUserAvatar.afterPhotoFailure` — 그 사람의 캐릭터, 모르면 이니셜)을 그린다.
private struct RemoteAvatarView: View {
    let name: String
    let url: URL
    let size: CGFloat
    /// 불러오는 중·실패 때 그릴 얼굴. 사진이 아닌 판정(캐릭터 · 이니셜)만 온다.
    let fallback: AppUserAvatar

    @State private var loaded: NSImage?

    var body: some View {
        Group {
            if let image = loaded ?? AvatarImageCache.shared.synchronousImage(for: url) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            } else {
                AppUserAvatarStill(avatar: fallback, name: name, size: size)
            }
        }
        .task(id: url) {
            loaded = await AvatarImageCache.shared.image(for: url)
        }
    }
}

/// URL별 아바타 이미지 캐시. 동기 경로(file URL·캐시 hit)와 비동기 네트워크 로드를 함께 제공한다.
/// 내부 저장소는 `NSCache`로 스레드 세이프하다.
final class AvatarImageCache: @unchecked Sendable {
    static let shared = AvatarImageCache()

    private let cache = NSCache<NSURL, NSImage>()

    private init() {}

    func cached(_ url: URL) -> NSImage? {
        cache.object(forKey: url as NSURL)
    }

    /// 캐시 hit 또는 file URL은 즉시 이미지를 돌려준다(스냅샷/첫 프레임 대응). 그 외엔 nil.
    func synchronousImage(for url: URL) -> NSImage? {
        if let cached = cache.object(forKey: url as NSURL) {
            return cached
        }
        guard url.isFileURL, let image = NSImage(contentsOf: url) else {
            return nil
        }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }

    /// 지금 받고 있는 주소 → 그 받기(같은 주소를 여러 줄이 동시에 물어도 한 번만 받는다).
    private let inFlightLock = NSLock()
    private var inFlight: [URL: Task<NSImage?, Never>] = [:]

    /// 캐시 → file URL 동기 로드 → http(s) 비동기 로드 순으로 이미지를 얻는다. 실패 시 nil.
    ///
    /// 같은 주소의 받기는 **하나만** 띄운다(12-01 그룹 대화방 — 80명 방에서 처음 열 때 같은 사람 사진을 여러 줄이 한꺼번에 물으면
    /// 줄 수만큼 내려받던 것을 한 번으로). 받기는 부른 뷰와 떨어져 돌아 줄이 화면 밖으로 나가 취소돼도 끝까지 받아 캐시에 넣는다.
    /// 실패하면 기억하지 않는다 — 다음에 물으면 다시 받는다.
    func image(for url: URL) async -> NSImage? {
        if let image = synchronousImage(for: url) {
            return image
        }
        let task: Task<NSImage?, Never> = inFlightLock.withLock {
            if let running = inFlight[url] { return running }
            let started = Task<NSImage?, Never> { [cache] in
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      let image = NSImage(data: data) else {
                    return nil
                }
                cache.setObject(image, forKey: url as NSURL)
                return image
            }
            inFlight[url] = started
            return started
        }
        let image = await task.value
        inFlightLock.withLock {
            if inFlight[url] == task { inFlight[url] = nil }
        }
        return image
    }

    /// 지금 받고 있는 주소 수(시험용).
    var inFlightCount: Int { inFlightLock.withLock { inFlight.count } }

    /// 이미 손에 든 그림을 그 주소로 넣는다 — 렌더 시험이 운영 주소(https)를 받지 않고 '사진 있음' 그림을 그릴 때 쓴다(메모 render-tests-hit-production).
    func insert(_ image: NSImage, for url: URL) {
        cache.setObject(image, forKey: url as NSURL)
    }
}

// MARK: - Editable avatar (own row)

/// 내 행 전용 아바타. hover 시 카메라 배지를 덧씌우고, 클릭하면 이미지 파일 선택 패널을 연다.
/// 선택된 이미지는 최장변 256px JPEG로 다운스케일해 `onPick(Data)`로 전달한다.
/// 얼굴은 남의 아바타와 같은 규칙이다(사진 → 내 착용 캐릭터 → 이니셜) — 사진을 안 올렸으면 내 캐릭터가 선다.
struct EditableAvatarView: View {
    let name: String
    /// 내 사용자 id(`CheckAvatarView.userID` 와 같은 규약 — 기본값 없음).
    let userID: String?
    var avatarURL: URL? = nil
    var size: CGFloat = 26
    let onPick: (Data) -> Void

    @State private var hovering = false

    var body: some View {
        CheckAvatarView(name: name, userID: userID, avatarURL: avatarURL, size: size)
            .overlay {
                if hovering {
                    ZStack {
                        Circle().fill(Color.black.opacity(0.48))
                        Image(systemName: "camera.fill")
                            .font(.system(size: size * 0.36, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: size, height: size)
                }
            }
            .contentShape(Circle())
            .onHover { hovering = $0 }
            .onTapGesture { presentPicker() }
            .checkTooltip("아바타 변경")
    }

    // 공개 이미지 타입(png/jpeg/heic)만 허용하는 열기 패널. 취소·비이미지·로드 실패는 조용히 무시.
    private func presentPicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "선택"
        panel.message = "아바타로 사용할 이미지를 선택하세요"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // 원본 디코드+다운스케일은 무거워 메인 액터를 순간 멈출 수 있으므로 백그라운드에서 처리하고 결과만 메인에서 전달한다.
        Task { @MainActor in
            guard let data = await CheckAvatarView.decodeDownscaledJPEGData(from: url) else { return }
            onPick(data)
        }
    }
}

// MARK: - Downscale (pure)

extension CheckAvatarView {
    /// 원본 픽셀 크기를 최장변이 `maxDimension`을 넘지 않도록 종횡비를 유지해 축소한다.
    /// 최장변이 이미 `maxDimension` 이하면 원본 크기를 그대로 돌려준다(확대하지 않음).
    /// 순수 함수 — 그래픽 컨텍스트 없이 크기 계산만 하므로 단위 테스트 대상이다.
    nonisolated static func downscaledPixelSize(for source: CGSize, maxDimension: CGFloat = 256) -> CGSize {
        let longest = max(source.width, source.height)
        guard longest > maxDimension, longest > 0 else {
            return source
        }
        let scale = maxDimension / longest
        return CGSize(
            width: max(1, (source.width * scale).rounded()),
            height: max(1, (source.height * scale).rounded())
        )
    }

    /// 이미지를 최장변 256px 로 줄인 JPEG(압축 0.85) Data 로. 실패 시 nil.
    ///
    /// ── 왜 ImageIO 썸네일인가 (2026-09-21, 다른 세션의 램 스윕이 넘긴 실측) ──
    /// 옛 구현은 `NSImage.tiffRepresentation`(원본 해상도 **무압축** TIFF)을 만들고 그 Data 로 `NSBitmapImageRep` 를 하나 더 떠서
    /// **둘을 동시에** 들고 있었다. 256px 축소는 그 뒤였으므로 **피크가 원본 픽셀 수에 비례**했다 — 8064×6048 JPEG(20.7MB) 하나로
    /// 피크 307.9MB(측정), 게다가 TIFF 가 autorelease 라 함수가 돌아온 뒤에도 바로 안 내려왔다. 사진 앱에서 고른 요즘 사진 한 장이
    /// 메뉴바 앱의 메모리를 통째로 끌어올린다("앱이 램 1기가 먹는다" 제보의 두 번째 원인).
    ///
    /// ImageIO 는 축소본을 **직접** 만든다(JPEG 은 DCT 단계에서 서브샘플 디코드). 같은 입력에서 피크가 한 자릿수 MB 대로 떨어지고
    /// 결과 바이트는 사실상 같다. 폰이 이미 같은 방식이다(`MeAvatarImage.jpegData` — 규칙·옵션까지 같은 한 벌).
    ///
    /// ── 규칙(옛 구현과 같다) ──
    /// 최장변 `maxDimension` 으로 비율 유지 축소 · 원본이 더 작으면 **키우지 않는다**(`ThumbnailMaxPixelSize` 는 확대하지 않는다) ·
    /// JPEG 품질 `compression`. 크기 계산의 정본은 여전히 `downscaledPixelSize` 이고, 이 경로의 결과가 그 계산과 일치하는지는
    /// 테스트가 실제 픽셀로 되묻는다.
    ///
    /// ── EXIF 회전: 적용한다(`kCGImageSourceCreateThumbnailWithTransform: true`) ──
    /// 옛 경로도 결과적으로 적용했다 — `NSImage` 는 EXIF 방향을 반영해 그리고 `tiffRepresentation` 은 그려진 결과를 뜬다.
    /// 끄면 아이폰으로 세로로 찍은 사진이 **옆으로 누운 채** 올라간다. 폰도 같은 옵션이다.
    ///
    /// ── 투명 PNG: 흰 바탕을 **명시해서** 깐다 ──
    /// JPEG 에는 알파가 없다. 옛 `NSBitmapImageRep` 경로도 투명 자리를 흰색으로 구웠고(벤치 실측: 완전 투명·반투명 PNG 둘 다
    /// `rgb(255,255,255)`), 새 경로도 같은 결과를 내야 한다 — 그런데 `CGImageDestination` 은 알파를 어떻게 버릴지 보장하지 않으므로
    /// **우리가 흰 바탕에 한 번 그려서 고정한다**. 폰도 같은 처방이다(`MeAvatarImage.flattenedOnWhite`) — 같은 사진이 맥과 폰에서
    /// 다르게 올라가지 않게 규칙을 한 벌로 둔다.
    nonisolated static func downscaledJPEGData(from data: Data, maxDimension: CGFloat = 256, compression: CGFloat = 0.85) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return downscaledJPEGData(from: source, maxDimension: maxDimension, compression: compression)
    }

    /// 파일 URL 이미지를 백그라운드(detached)에서 줄여 JPEG Data 로. 실패 시 nil.
    /// **파일을 Data 로 먼저 읽지 않는다** — `CGImageSourceCreateWithURL` 은 필요한 만큼만 읽으므로 20MB 사진의 바이트가
    /// 통째로 메모리에 올라오지 않는다(이 경로가 실제 업로드 경로다 — `EditableAvatarView` 의 파일 선택).
    nonisolated static func decodeDownscaledJPEGData(from url: URL, maxDimension: CGFloat = 256, compression: CGFloat = 0.85) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return downscaledJPEGData(from: source, maxDimension: maxDimension, compression: compression)
        }.value
    }

    /// 두 진입로의 공통 몸통. 이미지가 없는 파일(비이미지·깨진 바이트)이면 nil.
    ///
    /// 2026-11-11: ImageIO 몸통(축소 · EXIF 방향 · 흰 바탕 · JPEG)은 코어 `ImageDownscale` 로 옮겼다 — 메시지 사진(1600px)이 **같은 몸통**을
    /// 쓴다(두 벌로 두면 한쪽만 고쳐지는 날이 온다). 규칙과 옵션은 위 주석 그대로다(옮기면서 한 글자도 안 바꿨다).
    private nonisolated static func downscaledJPEGData(
        from source: CGImageSource, maxDimension: CGFloat, compression: CGFloat
    ) -> Data? {
        ImageDownscale.downscaledJPEG(from: source, maxPixelSize: Int(maxDimension.rounded()), quality: compression)
    }
}
