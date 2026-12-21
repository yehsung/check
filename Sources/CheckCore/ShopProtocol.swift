import Foundation

// MARK: - 상점 프로토콜 (v0.3.43 로봇)
//
// 서버 `character_roster_v3_robot` 가 `shop_state()` → `shop_state(p_protocol int default 0)` 로,
// `buy_character(p_id)` → `buy_character(p_id, p_protocol int default 0)` 로 바뀐다.
// 0 이면 목록에서 robot 이 **조용히 빠지고**(거절이 아니다 — 거절하면 옛 클라의 상점이 통째로 죽는다),
// robot 을 0 으로 사려 하면 `needs_update` 로 거절되고 루비는 안 깎인다.

/// 상점 RPC 가 서버에 말하는 **능력 번호**. 숫자를 고르는 자리는 이 타입 하나다.
///
/// ── 왜 번호를 상수로 박지 않는가 ──
/// `fetchShopState`·`buyCharacter` 는 맥과 폰이 **공유한다**(CheckCore). 번호를 박아 두면 그림이 아직 없는 쪽도
/// 1 을 보내고, 서버는 그걸 "너는 robot 을 그릴 수 있다"로 읽어 카드를 내려 보낸다. 그 카드는 폰에서
/// **아잉 그림**으로 뜨고(모르는 id → 아잉 접기), 사면 루비만 빠진 채 착용해도 아무 일이 안 생긴다
/// (mapC §7 ③④ 실측). 그래서 번호는 언제나 "**내가 그 캐릭터를 그릴 수 있는가**"에서 파생시킨다 —
/// 판정 자리는 `protocolVersion(drawableCharacterIDs:)` 하나뿐이고, 테스트가 그 동치를 양방향으로 못 박는다.
package nonisolated enum ShopWire {
    /// `p_protocol` 을 **안 싣는** 옛 모양과 같은 값. 서버 인자 기본값이 0 이라 `{}` 와 뜻이 완전히 같다 —
    /// 그래서 이 값일 때는 키를 아예 싣지 않는다(안 그러면 아직 안 올라간 서버에서 공짜로 404 를 한 번 맞는다).
    package static let legacyProtocol = 0

    /// robot 이 들어간 명단(서버 roster v3)을 받을 수 있는 번호.
    package static let robotProtocol = 1

    /// 이 번호를 요구하는 캐릭터. 서버 `character_prices.min_protocol = 1` 인 행과 같은 id 다.
    package static let robotCharacterID = "robot"

    /// 황금 아잉이(v0.3.54)가 든 명단 + 뽑기(`shop_state.gacha` · `gacha_pull` · `gacha_exchange`)를 받을 수 있는 번호.
    /// 서버 `character_prices.min_protocol = 2` 인 행이 aing_gold 이고, 뽑기 RPC 는 `p_protocol >= 2` 가 아니면
    /// `needs_update` 로 거절한다(루비는 안 깎인다). `shop_state` 는 2 미만이면 `gacha` 키를 아예 안 싣는다 —
    /// 그래서 이 번호가 2 가 아닌 빌드는 **뽑기 화면이 통째로 안 보인다**(클라는 `gacha` 가 없으면 숨긴다).
    package static let goldProtocol = 2

    /// 이 번호를 요구하는 캐릭터. `CharacterCatalog.goldAingID` 와 같은 값이다(서버 CHECK·가격표의 id).
    package static let goldCharacterID = CharacterCatalog.goldAingID

    /// 무지개 아잉이(v0.3.59)가 든 명단 · 확률표 · 교환표를 받을 수 있는 번호. 서버 `character_prices.min_protocol = 3` 인 행이
    /// aing_rainbow 이고, 서버는 이 번호 미만인 클라에게 그 행을 **아예 안 보인다**(목록 · 확률표 · 교환표에서 빠지고, 뽑기도 그 클라가
    /// 쓸 수 있는 행만으로 추첨한다 — 2 인 클라의 확률표는 합 98 을 100 으로 다시 나눈 소수다). 뽑기 문턱(`supportsGacha`)은 2 그대로다.
    package static let rainbowProtocol = 3

    /// 이 번호를 요구하는 캐릭터. `CharacterCatalog.rainbowAingID` 와 같은 값이다.
    package static let rainbowCharacterID = CharacterCatalog.rainbowAingID

    /// 케이크 아잉이 둘(v0.3.66 생일 선물 전용)이 든 명단과 생일 선물(`character_gift_pending` · `claim_character_gift`)을 받을 수 있는 번호.
    /// 서버 `character_prices.min_protocol = 4` 인 행이 두 케이크이고, 4 미만인 클라에게는 그 행이 **아예 안 보이며**(가진 사람은 예외 —
    /// 기존 규칙), 선물 조회는 gift 를 싣지 않고 수령은 `needs_update` 로 거절한다(아무것도 안 움직인다).
    package static let cakeProtocol = 4

    /// 이 번호를 요구하는 캐릭터 — **케이크 둘**이다(`CharacterCatalog.birthdayGiftBuiltInIDs` 와 같은 값 · 같은 순서).
    /// ★ (v0.3.74) 선물 전용 **전부**(`giftOnlyBuiltInIDs` — 이슬까지)가 아니다. 이슬을 여기 섞으면 이슬 초상이 없는 빌드(폰 1.0.16 이하)가
    ///   4 대신 3 을 말해 케이크 선물까지 잃는다(설계서 §2). 그래서 케이크 둘로 고정한다.
    package static let cakeCharacterIDs = CharacterCatalog.birthdayGiftBuiltInIDs

    /// 이슬 아잉이(v0.3.74 '술 한잔' 선물 전용)가 든 명단과 술 선물(`character_gift_pending` 의 `kind = 'drink'` · 그 수령)을 받을 수 있는 번호.
    /// 서버 `character_prices.min_protocol = 5` 인 행이 이슬이고, 5 미만인 클라에게는 그 행이 **아예 안 보이며**(가진 사람은 예외 — 기존 규칙),
    /// 선물 조회는 생일 종류만 싣고(4 — 0.3.66~0.3.73 맥 · 폰 1.0.14~ 의 행동 그대로), 술 선물 수령은 `needs_update` 로 거절한다.
    package static let isulProtocol = 5

    /// 이 번호를 요구하는 캐릭터 — 이슬 하나(`CharacterCatalog.drinkGiftBuiltInIDs` 와 같은 값).
    package static let isulCharacterIDs = CharacterCatalog.drinkGiftBuiltInIDs

    /// 빼빼로 아잉이(v0.3.77 빼빼로 데이 기간 선물 전용)가 든 명단과 빼빼로 선물(`character_gift_pending` 의 `kind = 'pepero'` · 그 수령)을
    /// 받을 수 있는 번호. 서버 `character_prices.min_protocol = 6` 인 행이 빼빼로이고, 6 미만인 클라에게는 그 행이 **아예 안 보이며**(가진
    /// 사람은 예외 — 기존 규칙), 선물 조회는 그 번호가 받을 수 있는 종류만 싣고(5 = 생일 · 술 — 0.3.74~ 맥의 행동 그대로), 빼빼로 선물 수령은
    /// `needs_update` 로 거절한다.
    /// ★ 그림(초상 · 3D 마감)이 붙기 전엔 어느 빌드도 이 번호를 말하지 않는다 — 맥 `drawableCharacterIDs` 에 빼빼로가 없으면 5 에 머문다.
    package static let peperoProtocol = 6

    /// 이 번호를 요구하는 캐릭터 — 빼빼로 하나(`CharacterCatalog.peperoGiftBuiltInIDs` 와 같은 값).
    package static let peperoCharacterIDs = CharacterCatalog.peperoGiftBuiltInIDs
    /// 흑우 아잉이(v0.3.78 조각 교환 전용)가 든 명단 · 확률표(확률 0 — 클라는 확률표에서 뺀다) · 교환표를 받을 수 있는 번호. 서버
    /// `character_prices.min_protocol = 7` 인 행이 흑우이고, 7 미만인 클라에게는 그 행이 **아예 안 보인다**(가진 사람에게도 — 서버
    /// 20261109100000 shop_state 게이트). 교환은 `gacha_exchange` 가 `needs_update` 로 거절한다.
    /// ★ 그림(초상 · 3D 마감)이 붙기 전엔 어느 빌드도 이 번호를 말하지 않는다 — 맥 `drawableCharacterIDs` 에 흑우가 없으면 6 에 머문다.
    package static let hwooProtocol = 7
    /// 이 번호를 요구하는 캐릭터 — 흑우 하나(`CharacterCatalog.shardOnlyBuiltInIDs` 와 같은 값).
    package static let hwooCharacterIDs = CharacterCatalog.shardOnlyBuiltInIDs
    /// 루비 아잉이(v0.3.78 상점 루비 1000)가 든 명단을 받고 살 수 있는 번호. 서버 `character_prices.min_protocol = 8` 인 행이 루비이고,
    /// 8 미만인 클라에게는 그 행이 **아예 안 보인다**(가진 사람에게도 — 서버 20261109110000 shop_state 게이트). 구매는 `buy_character` 가
    /// `needs_update` 로 거절한다.
    /// ★ 그림(초상 · 3D 마감 · 몸 빚기)이 붙기 전엔 어느 빌드도 이 번호를 말하지 않는다 — 맥 `drawableCharacterIDs` 에 루비가 없으면 7 에 머문다.
    package static let rubyProtocol = 8
    /// 이 번호를 요구하는 캐릭터 — 루비 하나(`CharacterCatalog.shopBuiltInIDs` 와 같은 값).
    package static let rubyCharacterIDs = CharacterCatalog.shopBuiltInIDs
    /// 개발에 찌든 아잉이가 든 명단 · 얻는 길을 받을 수 있는 번호. 서버 `character_prices.min_protocol = 9` 인 행이 개발 아잉이이고,
    /// 9 미만 클라에게는 그 행이 **아예 안 보인다**(가진 사람에게도). ★ 그림이 붙기 전엔 어느 빌드도 이 번호를 말하지 않는다.
    package static let devProtocol = 9
    /// 이 번호를 요구하는 캐릭터 — 개발 아잉이 하나(`CharacterCatalog.devBuiltInIDs`).
    package static let devCharacterIDs = CharacterCatalog.devBuiltInIDs
    /// 지역 아잉이(부산 · 서울 — 우리 센터 선물)가 든 명단과 우리 센터 선물(`region_gift_ensure` · `character_gift_pending` 의 `kind = 'region'` ·
    /// 그 수령)을 받을 수 있는 번호. 서버 `character_prices.min_protocol = 10` 인 행이 두 지역 아잉이이고, 10 미만인 클라에게는 그 행이 **아예
    /// 안 보이며**(가진 사람에게도), 지역 선물은 조회에 안 실리고 수령은 `needs_update` 다.
    /// ★ **두 센터를 다** 그릴 수 있을 때만 말한다 — 부산만 그리는 빌드가 10 을 말하면 서울 사람이 아잉 그림의 '서울 아잉이'를 받는다.
    package static let regionProtocol = 10
    /// 이 번호를 요구하는 캐릭터 — 지역 아잉이 둘(`CharacterCatalog.regionGiftBuiltInIDs`).
    package static let regionCharacterIDs = CharacterCatalog.regionGiftBuiltInIDs
    /// 산타 아잉이(크리스마스 기간 선물 전용)가 든 명단과 크리스마스 선물(`character_gift_pending` 의 `kind = 'santa'` · 그 수령)을 받을 수 있는 번호.
    /// 서버 `character_prices.min_protocol = 11` 인 행이 산타이고, 11 미만인 클라에게는 그 행이 **아예 안 보이며**(가진 사람에게도 — 빼빼로 p ≥ 6 ·
    /// 지역 p ≥ 10 과 같은 게이트), 산타 선물은 조회에 안 실리고 수령은 `needs_update` 다.
    /// ★ 그림(초상 · 3D 마감)이 붙기 전엔 어느 빌드도 이 번호를 말하지 않는다 — 맥 `drawableCharacterIDs` 에 산타가 없으면 10 에 머문다.
    ///   폰(CheckMobileKit · iOS)은 산타 그림이 없어 지금 말하는 번호 그대로다.
    package static let santaProtocol = 11
    /// 이 번호를 요구하는 캐릭터 — 산타 하나(`CharacterCatalog.santaGiftBuiltInIDs`).
    package static let santaCharacterIDs = CharacterCatalog.santaGiftBuiltInIDs
    /// 순록 아잉이(크리스마스 근무 미션 보상)가 든 명단과 이벤트 미션 받기(`event_mission_claim` — p < 12 면 `needs_update{min_protocol 12}`)를 쓸 수
    /// 있는 번호. 서버 `character_prices.min_protocol = 12` 인 행이 순록이고, 12 미만인 클라에게는 그 행이 **아예 안 보인다**(가진 사람에게도).
    /// ★ 그림(초상 · 3D 마감)이 붙기 전엔 어느 빌드도 이 번호를 말하지 않는다 — 맥 `drawableCharacterIDs` 에 순록이 없으면 11 에 머문다.
    ///   폰(CheckMobileKit · iOS)은 순록 그림이 없어 지금 말하는 번호 그대로다(맥 먼저 — 대표 #d_NIXcpCrxw7xF).
    package static let reindeerProtocol = 12
    /// 이 번호를 요구하는 캐릭터 — 순록 하나(`CharacterCatalog.eventRewardBuiltInIDs`).
    package static let reindeerCharacterIDs = CharacterCatalog.eventRewardBuiltInIDs
    /// 눈사람 아잉이(A13 — 대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기")를 **그릴 수 있다**는 예약 번호.
    /// 눈사람은 번들 그림이 없는 **원격 그림 캐릭터**라(`RemoteArtCharacters`), '그릴 수 있다'는 번들 파일이 아니라 코드 상수
    /// `remoteArtCharacterIDs` 로 정한다 — 그리는 코드(받기 · 아잉 대체 초상)를 넣은 빌드가 그릴 수 있는 목록에 더한다(`RemoteArtCharacters.drawableIDs`).
    /// 12-08 운영 서버에는 13 이상을 요구하는 행이 없어 13 을 보내도 12 와 똑같이 동작한다(계약 '지금 서버'). 다른 새 기능은 **14 부터** 쓴다.
    /// 맥은 걷는 몸(`uSnow()`)까지 들어가야 원격 목록을 더한다(그 전에는 12 에 머문다 — 공용 규칙은 그대로, 맥이 합치는 자리에서 막는다).
    package static let snowmanProtocol = 13
    /// 이 번호를 요구하는 캐릭터 — 눈사람 하나.
    package static let snowmanCharacterIDs = [RemoteArtCharacters.snowman.id]
    /// 〔12-18 · 대표 #d_r0BGZibHjzXD "일단 출시해놓고. 흭득조건은 1월 공개 예정으로 해놓자"〕 눈사람 잠긴 칸 글자('1월 공개 예정' ·
    /// '얻는 방법은 1월에 공개돼요' — `SnowmanAingShowcase`)를 **안다**는 번호. 서버 가격표 눈사람 행이 `min_protocol 14` 라 14 미만 클라에게는
    /// 칸이 아예 안 보인다 — 글자를 모르는 13 판(아이폰 1.0.25 · 1.0.26 · 안드로이드 판 14 · 15)은 그 칸을 '뽑기 전용'으로 그리기 때문이다.
    /// 글자는 코드라 이 공용 코어가 든 빌드는 늘 안다 — 13 의 조건(눈사람을 그릴 수 있다)이 서면 곧 14 다(누적 · 13 을 따로 말하는 빌드는 없다).
    package static let snowmanShowcaseProtocol = 14
    /// 〔12-21 · 대표 #d_DsRR0MIxBrlY〕 산타 보스전(`SantaBossEvent.swift`)을 **아는** 번호 — 14 의 조건 + 이 빌드에 보스전 화면이 있다.
    /// 서버 산타 행이 `min_protocol 15`(gacha_only) 라 15 미만 클라에게는 산타 칸이 아예 안 보이고, `event_boss_*` 셋은 needs_update 다.
    /// 15 를 말하면 산타 칸이 '산타 보스를 잡으면 받아요' 잠긴 칸(`CharacterCatalog.isSantaBossReward`)으로 선다. 보스전 화면이 없는
    /// 빌드(윈도 등)는 14 에 머문다 — 화면은 부르는 쪽이 `santaBossScreen` 으로 말한다(번호 계산은 누적 그대로).
    package static let santaBossProtocol = 15
    /// 이 빌드에 그리는 코드가 든 원격 그림 캐릭터(선언 — 캐시 · 망과 상관없이 늘 같다).
    package static let remoteArtCharacterIDs = RemoteArtCharacters.ids

    /// 이 빌드가 **그릴 수 있는** 캐릭터 id 들 → 서버에 말할 번호.
    ///
    /// 맥은 `CheckMascotAssets.drawableCharacterIDs`(초상·아틀라스 **파일 실재**)가, 폰은 `AingCharacterArt.knownIDs`
    /// (번들 초상이 있는 id)가 답을 안다. 둘 다 "그림이 있다"의 정본이라 그림이 번들에 들어오는 순간 이 값이 저절로
    /// 오르고, 그 전에는 저절로 낮다. 황금 아잉이가 "그릴 수 있다"의 정의는 `GoldAingArt` 가 한 곳에서 말한다
    /// (폰 = 초상 두 장, 맥 = 초상 두 장 + 3D 마감 두 장).
    ///
    /// ★ **번호는 누적이다.** 서버 게이트는 `min_protocol <= p_protocol` 이라 2 를 보내면 1 짜리(robot)도 받는다.
    ///   그래서 2 는 "aing_gold **와** robot 을 둘 다 그릴 수 있다"일 때만 보낸다 — 금 그림만 있고 robot 이 없는 번들이
    ///   2 를 보내면 robot 카드가 아잉 그림으로 팔린다(v0.3.43 이 막은 바로 그 사고). 그 번들은 0 이다
    ///   (robot 이 없으면 1 도 못 보내고, 2 를 건너뛰어 말할 수도 없다 — 보수적인 쪽으로 틀린다).
    ///   3(v0.3.59)도 같다: robot · aing_gold · aing_rainbow 를 **셋 다** 그릴 수 있을 때만. 무지개만 있고 금이 없으면 2 도 못 보내
    ///   robot 까지의 번호(1 또는 0)에 머문다 — 무지개 그림이 없는 빌드가 3 을 보내면 아잉 그림의 '무지개 아잉이'를 뽑게 된다.
    ///   4(v0.3.66)도 같다: robot · aing_gold · aing_rainbow · **두 케이크**를 전부 그릴 수 있을 때만. 케이크가 하나만 있으면 3 에 머문다 —
    ///   4 를 말하면 서버가 두 케이크를 다 선물 선택지로 내려 주므로, 그림 없는 쪽을 고른 사용자는 아잉 그림의 '케이크 아잉이'를 받는다.
    ///   케이크 둘이 다 있어도 무지개가 없으면 4 는커녕 3 도 못 보낸다(번호를 건너뛰어 말할 수 없다 — 보수적인 쪽으로 틀린다).
    ///   5(v0.3.74)도 같다: 여기까지 전부 **와** 이슬을 그릴 수 있을 때만. 이슬만 있고 케이크가 하나라도 빠지면 3 에 머문다 —
    ///   5 를 말하면 서버가 케이크 선물도 이슬 선물도 내려 주므로, 그림 없는 캐릭터를 받게 된다.
    ///   6(v0.3.77)도 같다: 여기까지 전부 **와** 빼빼로를 그릴 수 있을 때만. 빼빼로만 있고 이슬이 빠지면 4 에 머문다 —
    ///   6 을 말하면 서버가 이슬 선물도 빼빼로 선물도 내려 주므로, 그림 없는 캐릭터를 받게 된다.
    ///   7(v0.3.78)도 같다: 여기까지 전부 **와** 흑우를 그릴 수 있을 때만. 7 을 말하면 서버가 흑우 행 · 교환가를 내려 주므로, 그림이 없으면
    ///   조각 20개로 '아잉 그림의 흑우'를 바꾸게 된다.
    ///   8(v0.3.78 루비 아잉이)도 같다: 여기까지 전부 **와** 루비를 그릴 수 있을 때만. 8 을 말하면 서버가 루비 행을 내려 주므로, 그림이 없으면
    ///   루비 1000개로 '아잉 그림의 루비 아잉이'를 사게 된다.
    ///   11(산타 아잉이)도 같다: 여기까지 전부(지역 두 센터까지) **와** 산타를 그릴 수 있을 때만. 11 을 말하면 서버가 산타 행 · 크리스마스 선물을
    ///   내려 주므로, 그림이 없으면 '아잉 그림의 산타 아잉이'를 받게 된다.
    ///   12(순록 아잉이)도 같다: 여기까지 전부(산타까지) **와** 순록을 그릴 수 있을 때만. 12 를 말하면 서버가 순록 행 · 이벤트 미션 받기를 열어
    ///   주므로, 그림이 없으면 '아잉 그림의 순록 아잉이'를 받게 된다. 순록만 있고 산타가 빠지면 10 에 머문다(번호를 건너뛰어 말할 수 없다).
    ///   13(눈사람 아잉이 — 원격 그림)도 같다: 여기까지 전부(순록까지) **와** 눈사람을 그릴 수 있을 때만. 눈사람은 번들 파일이 아니라
    ///   `remoteArtCharacterIDs` 선언으로 목록에 든다(부르는 쪽이 '번들 실재 ∪ 원격 선언'을 넘긴다 — `RemoteArtCharacters.drawableIDs`).
    ///   순록 초상이 한 장 빠지면 눈사람이 있어도 11 이다.
    ///   14(눈사람 잠긴 칸 글자 — 12-18)는 글자가 코드라 눈사람을 그릴 수 있으면 곧 14 다(13 의 조건 그대로 · 13 을 따로 말하는 빌드는 없다).
    package static func protocolVersion(drawableCharacterIDs: some Sequence<String>) -> Int {
        let drawable = Set(drawableCharacterIDs)
        guard drawable.contains(robotCharacterID) else { return legacyProtocol }
        guard drawable.contains(goldCharacterID) else { return robotProtocol }
        guard drawable.contains(rainbowCharacterID) else { return goldProtocol }
        guard cakeCharacterIDs.allSatisfy(drawable.contains) else { return rainbowProtocol }
        guard isulCharacterIDs.allSatisfy(drawable.contains) else { return cakeProtocol }
        guard peperoCharacterIDs.allSatisfy(drawable.contains) else { return isulProtocol }
        guard hwooCharacterIDs.allSatisfy(drawable.contains) else { return peperoProtocol }
        guard rubyCharacterIDs.allSatisfy(drawable.contains) else { return hwooProtocol }
        guard devCharacterIDs.allSatisfy(drawable.contains) else { return rubyProtocol }
        guard regionCharacterIDs.allSatisfy(drawable.contains) else { return devProtocol }
        guard santaCharacterIDs.allSatisfy(drawable.contains) else { return regionProtocol }
        guard reindeerCharacterIDs.allSatisfy(drawable.contains) else { return santaProtocol }
        return snowmanCharacterIDs.allSatisfy(drawable.contains) ? snowmanShowcaseProtocol : reindeerProtocol
    }

    /// 보스전 화면이 든 빌드의 번호 — 14(눈사람까지 그릴 수 있음)에 닿았을 때만 15 로 오른다(건너뛰기 없음).
    package static func protocolVersion(drawableCharacterIDs: some Sequence<String>, santaBossScreen: Bool) -> Int {
        let base = protocolVersion(drawableCharacterIDs: drawableCharacterIDs)
        return santaBossScreen && base >= snowmanShowcaseProtocol ? santaBossProtocol : base
    }

    /// 이 번호로 생일 선물(케이크 아잉이)을 조회 · 수령할 수 있는가(서버 `character_gift_pending` · `claim_character_gift` 의
    /// `p_protocol >= 4` 와 같은 문턱). 판정의 권위는 서버다 — 이건 헛왕복을 줄이는 문이다.
    package static func supportsCakeGift(protocolVersion: Int) -> Bool {
        protocolVersion >= cakeProtocol
    }

    /// 이 번호로 술 한잔 선물(이슬 아잉이)을 받을 수 있는가(서버 `claim_character_gift` 의 술 선물 문턱 `p_protocol >= 5` 와 같다).
    /// 조회 자체의 문은 여전히 `supportsCakeGift`(4)다 — 4 인 빌드는 생일 선물만 받는다.
    package static func supportsDrinkGift(protocolVersion: Int) -> Bool {
        protocolVersion >= isulProtocol
    }

    /// 이 번호로 빼빼로 선물(빼빼로 아잉이)을 받을 수 있는가(서버 `claim_character_gift` 의 빼빼로 선물 문턱 `p_protocol >= 6` 와 같다).
    package static func supportsPeperoGift(protocolVersion: Int) -> Bool {
        protocolVersion >= peperoProtocol
    }

    /// 이 번호로 우리 센터 선물(지역 아잉이)을 마련 · 조회 · 수령할 수 있는가(서버 `region_gift_ensure` · `claim_character_gift` 의 문턱 10).
    package static func supportsRegionGift(protocolVersion: Int) -> Bool {
        protocolVersion >= regionProtocol
    }

    /// 이 번호로 크리스마스 선물(산타 아잉이)을 받을 수 있는가(서버 `claim_character_gift` 의 산타 선물 문턱 `p_protocol >= 11` 과 같다).
    package static func supportsSantaGift(protocolVersion: Int) -> Bool {
        protocolVersion >= santaProtocol
    }

    /// 이 번호로 뽑기를 쓸 수 있는가(서버 `gacha_pull`·`gacha_exchange` 의 `p_protocol >= 2` 와 같은 문턱).
    /// 화면을 여는 판정은 이것이 아니라 **`shop_state.gacha` 의 유무**다 — 서버가 꺼 두면 번호가 2 여도 없다.
    package static func supportsGacha(protocolVersion: Int) -> Bool {
        protocolVersion >= goldProtocol
    }
}
