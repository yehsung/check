// 원본: Sources/CheckCore/ShopProtocol.swift @ e4995a3a(이슬 5 · 빼빼로 6 · 흑우 7 · 루비 8 · 개발 9 · 지역 10) · @ b72e9bc0(순록 12 — 판 13)
// 〔판 14 · A13〕 눈사람 13 — 원격 그림 캐릭터 규칙(안드로이드가 먼저 · A13-snowman-winter-event-contract.md '앱 몫' 1번).
package com.yehsung.aingcheck.core.rules.gacha

import com.yehsung.aingcheck.core.rules.character.CharacterCatalog
import com.yehsung.aingcheck.core.wire.character.RemoteArtCharacters

/**
 * 상점 RPC 가 서버에 말하는 **능력 번호**(K9). 번호는 언제나 "**내가 그 캐릭터를 그릴 수 있는가**"에서 파생시킨다 — 상수로 박으면
 * 그림이 없는 빌드가 그 캐릭터 카드를 받고, 그 카드는 아잉 그림으로 팔린다(v0.3.43 사고).
 * Android·Windows 의 "그릴 수 있다" = 번들에 그 id 의 초상 두 장이 실재한다(G §8-7 — 첫 판 정의는 초상만, 폰과 같다).
 */
object ShopWire {
    /** `p_protocol` 을 **안 싣는** 옛 모양과 같은 값(서버 인자 기본값 0 — `{}` 와 같은 뜻이라 키를 아예 싣지 않는다). */
    const val legacyProtocol = 0
    const val robotProtocol = 1
    const val robotCharacterID = "robot"
    /** 황금 아잉이 + 뽑기(`shop_state.gacha` · `gacha_pull` · `gacha_exchange`). 2 미만이면 서버가 gacha 키를 아예 안 싣는다. */
    const val goldProtocol = 2
    val goldCharacterID: String get() = CharacterCatalog.goldAingID
    /** 무지개 아잉이(v0.3.59) — 이 번호 미만인 클라에게 서버는 그 행을 아예 안 보인다. */
    const val rainbowProtocol = 3
    val rainbowCharacterID: String get() = CharacterCatalog.rainbowAingID
    /** 케이크 아잉이 둘(v0.3.66) + 생일 선물(`character_gift_pending` · `claim_character_gift`). */
    const val cakeProtocol = 4
    /**
     * 이 번호를 요구하는 캐릭터 — **케이크 둘**(딸기 → 초코 · `CharacterCatalog.birthdayGiftBuiltInIDs`).
     * ★ 선물 전용 **전부**(`giftOnlyBuiltInIDs` — 이슬까지)가 아니다. 이슬을 섞으면 이슬 초상이 없는 빌드가 4 대신 3 을 말해 케이크 선물까지
     *   잃는다(설계서 isul-aing/SPEC.md §2). 그래서 케이크 둘로 고정한다.
     */
    val cakeCharacterIDs: List<String> get() = CharacterCatalog.birthdayGiftBuiltInIDs

    /**
     * 이슬 아잉이(맥 0.3.74 '술 한잔' 선물 전용)가 든 명단과 술 선물(`character_gift_pending` 의 `kind = 'drink'` · 그 수령)을 받을 수 있는 번호.
     * 서버 `character_prices.min_protocol = 5` 인 행이 이슬이고, 5 미만이면 그 행이 **가진 사람에게도** 안 보이며(20261108122000 §5-2),
     * 선물 조회는 생일 종류만 싣고(4), 술 선물 수령은 `needs_update{5}` 로 거절한다.
     */
    const val isulProtocol = 5
    /** 이 번호를 요구하는 캐릭터 — 이슬 하나(`CharacterCatalog.drinkGiftBuiltInIDs`). */
    val isulCharacterIDs: List<String> get() = CharacterCatalog.drinkGiftBuiltInIDs

    /** 빼빼로 아잉이(맥 0.3.77 빼빼로 데이 선물 전용)가 든 명단과 빼빼로 선물을 받는 번호. 6 미만에게 서버는 그 행을 안 보이고 수령은 needs_update. */
    const val peperoProtocol = 6
    val peperoCharacterIDs: List<String> get() = CharacterCatalog.peperoGiftBuiltInIDs

    /** 흑우 아잉이(맥 0.3.78 조각 교환 전용) 행 · 교환표를 받는 번호. 7 미만에게 서버는 그 행을 안 보이고 교환은 needs_update. */
    const val hwooProtocol = 7
    val hwooCharacterIDs: List<String> get() = CharacterCatalog.shardOnlyBuiltInIDs

    /** 루비 아잉이(맥 0.3.78 상점 루비 1000) 행을 받고 사는 번호. 8 미만에게 서버는 그 행을 안 보이고 구매는 needs_update. */
    const val rubyProtocol = 8
    val rubyCharacterIDs: List<String> get() = CharacterCatalog.shopBuiltInIDs

    /** 개발에 찌든 아잉이(맥 0.3.81 미션 보상) 행 · 얻는 길을 받는 번호. 9 미만에게 서버는 그 행을 안 보인다. */
    const val devProtocol = 9
    val devCharacterIDs: List<String> get() = CharacterCatalog.devBuiltInIDs

    /**
     * 지역 아잉이(부산 · 서울 — 우리 센터 선물)와 그 선물을 받는 번호. **두 센터를 다** 그릴 수 있을 때만 말한다. Android 판 8 은 지역 그림을
     * 싣지 않아 9 에 머물렀다 — 판 9(아이폰 1.0.19 와 같이)부터 싣는다.
     */
    const val regionProtocol = 10
    val regionCharacterIDs: List<String> get() = CharacterCatalog.regionGiftBuiltInIDs

    /**
     * 산타 아잉이(맥 0.3.87 크리스마스 기간 선물 전용)와 크리스마스 선물을 받는 번호. 서버 `character_prices.min_protocol = 11` 인 행이 산타이고,
     * 11 미만에게는 그 행이 아예 안 보이며(가진 사람에게도) 산타 선물은 조회에 안 실리고 수령은 `needs_update` 다. 판 9 는 지역 둘 · 산타 그림을 다 실어 11.
     */
    const val santaProtocol = 11
    val santaCharacterIDs: List<String> get() = CharacterCatalog.santaGiftBuiltInIDs

    /**
     * 순록 아잉이(맥 0.4.0 크리스마스 근무 미션 보상)가 든 명단과 이벤트 미션 받기(`event_mission_claim` — p < 12 면 `needs_update{min_protocol 12}`)를
     * 쓰는 번호. 서버 `character_prices.min_protocol = 12` 인 행이 순록이고, 12 미만인 클라에게는 그 행이 **아예 안 보인다**(가진 사람에게도).
     * 판 12 까지는 순록 초상이 없어 11 — 판 13 이 초상을 싣는다(기능 조사 #d_KHHsREmO0EVL A01).
     */
    const val reindeerProtocol = 12
    val reindeerCharacterIDs: List<String> get() = CharacterCatalog.eventRewardBuiltInIDs

    /**
     * 눈사람 아잉이(A13 — 대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기")를 그릴 수 있다는 번호. 12-08 운영 서버에는
     * 13 이상을 요구하는 행이 없어 13 을 보내도 12 와 똑같이 동작한다 — 행사를 열 때 이미 나간 13 판이 앱 업데이트 없이 받는다.
     * 다른 새 기능이 능력 번호가 필요하면 **14 부터** 쓴다(13 은 '눈사람을 그릴 수 있다'로 예약).
     */
    const val snowmanProtocol = 13
    val snowmanCharacterIDs: List<String> get() = listOf(RemoteArtCharacters.snowman.id)

    /**
     * 〔판 16 · 대표 #d_r0BGZibHjzXD "일단 출시해놓고. 흭득조건은 1월 공개 예정으로 해놓자"〕 눈사람 **잠긴 칸 글자**('1월 공개 예정' ·
     * '얻는 방법은 1월에 공개돼요' — rules `SnowmanAingShowcase`)를 아는 번호. 서버 가격표의 눈사람 행은 `min_protocol 14` 라 13 이하에게는
     * 칸이 안 온다 — 13 판은 그 칸을 '뽑기 전용'으로 잘못 그리기 때문이다. 글자는 이 빌드의 코드라 13 을 말할 수 있으면(눈사람을 그릴 수 있으면)
     * 늘 14 를 말한다(누적 — 13 의 모든 것 + 이 글자).
     */
    const val snowmanShowcaseProtocol = 14

    /**
     * 〔12-21 · 대표 #d_DsRR0MIxBrlY〕 산타 보스전(rules `SantaBossEvent`)을 **아는** 번호 — 14 의 조건 + 이 빌드에 보스전 화면이 있다.
     * 서버 산타 행이 `min_protocol 15`(gacha_only) 라 15 미만 클라에게는 산타 칸이 아예 안 보이고, `event_boss_*` 셋은 needs_update 다.
     * 15 를 말하면 산타 칸이 '산타 보스를 잡으면 받아요' 잠긴 칸(`CharacterCatalog.isSantaBossReward`)으로 선다. 보스전 화면이 없는
     * 조립(Windows desktopApp)은 14 에 머문다 — 화면은 부르는 쪽이 `santaBossScreen` 으로 말한다(번호 계산은 누적 그대로 · 맥 `ShopWire.santaBossProtocol`).
     */
    const val santaBossProtocol = 15

    /**
     * 원격 그림 캐릭터(번들에 그림이 없고 Storage `game-art/<folder>/` 에서 받는다 — 지금은 눈사람 하나). 이 목록은 '이 빌드에 그 캐릭터를 그리는
     * 코드가 있다'는 선언이라, 그리는 코드를 넣은 플랫폼만 그릴 수 있는 목록에 더한다(번들 실재 목록 ∪ 이 목록 — ui `CharacterArt.drawableFor`).
     * 캐시 · 망 상태와 상관없이 늘 더한다(넣었다 뺐다 하면 번호가 12 ↔ 13 으로 흔들린다).
     */
    val remoteArtCharacterIDs: List<String> get() = RemoteArtCharacters.ids

    /**
     * 그릴 수 있는 id 들 → 서버에 말할 번호.
     * INV-ShopProtocol-c8e9aa64 이식: **번호는 누적이다** — 서버 게이트는 `min_protocol <= p_protocol` 이라 2 를 보내면 1 짜리(robot)도 받는다.
     * 그래서 앞 번호의 캐릭터를 전부 그릴 수 있을 때만 다음 번호를 말한다(건너뛰어 말할 수 없다 — 보수적인 쪽으로 틀린다). 4 는 케이크 **둘 다**,
     * 5 는 여기까지 전부 **와** 이슬(로봇 · 금 · 무지개 · 케이크 둘 · 이슬을 전부 그리는 빌드). 이슬만 있고 케이크가 하나라도 빠지면 3 에 머문다.
     * 6 · 7 · 8 · 9 · 10 · 11 · 12 도 같다 — 빼빼로 · 흑우 · 루비 · 개발 · 지역 둘 · 산타 · 순록을 차례로 다 그릴 수 있을 때만
     * (Android 판 8 은 9 · 판 9~12 는 11 · 판 13 은 12). 순록만 있고 산타가 빠지면 10 에 머문다(번호를 건너뛰어 말할 수 없다).
     * 13 은 순록까지 다 있고 눈사람도 그릴 수 있을 때만(Android 판 14 · 15) — 순록 초상이 한 장이라도 빠지면 눈사람이 있어도 11 이다.
     * 〔판 16〕 이 빌드는 눈사람 잠긴 칸 글자를 알아 13 자리에서 14 를 말한다([snowmanShowcaseProtocol]).
     */
    fun protocolVersion(drawableCharacterIDs: Iterable<String>): Int {
        val drawable = drawableCharacterIDs.toSet()
        if (robotCharacterID !in drawable) return legacyProtocol
        if (goldCharacterID !in drawable) return robotProtocol
        if (rainbowCharacterID !in drawable) return goldProtocol
        if (!cakeCharacterIDs.all { it in drawable }) return rainbowProtocol
        if (!isulCharacterIDs.all { it in drawable }) return cakeProtocol
        if (!peperoCharacterIDs.all { it in drawable }) return isulProtocol
        if (!hwooCharacterIDs.all { it in drawable }) return peperoProtocol
        if (!rubyCharacterIDs.all { it in drawable }) return hwooProtocol
        if (!devCharacterIDs.all { it in drawable }) return rubyProtocol
        if (!regionCharacterIDs.all { it in drawable }) return devProtocol
        if (!santaCharacterIDs.all { it in drawable }) return regionProtocol
        if (!reindeerCharacterIDs.all { it in drawable }) return santaProtocol
        if (!snowmanCharacterIDs.all { it in drawable }) return reindeerProtocol
        return snowmanShowcaseProtocol
    }

    /** 보스전 화면이 든 조립의 번호 — 14(눈사람까지 그릴 수 있음)에 닿았을 때만 15 로 오른다(건너뛰기 없음 · 맥 `protocolVersion(drawableCharacterIDs:santaBossScreen:)`). */
    fun protocolVersion(drawableCharacterIDs: Iterable<String>, santaBossScreen: Boolean): Int {
        val base = protocolVersion(drawableCharacterIDs)
        return if (santaBossScreen && base >= snowmanShowcaseProtocol) santaBossProtocol else base
    }

    /** 생일 선물을 조회 · 수령할 수 있는가(서버 문턱 `p_protocol >= 4`). 판정의 권위는 서버다 — 헛왕복을 줄이는 문이다. */
    fun supportsCakeGift(protocolVersion: Int): Boolean = protocolVersion >= cakeProtocol

    /**
     * 술 한잔 선물(이슬 아잉이)을 받을 수 있는가(서버 술 선물 수령 문턱 `p_protocol >= 5`). 조회 자체의 문은 여전히 [supportsCakeGift](4)다 —
     * 4 인 빌드는 생일 선물만 받는다. 이 값은 '다음 선물' 되묻기의 문이다(서버는 한 번에 하나만 내린다).
     */
    fun supportsDrinkGift(protocolVersion: Int): Boolean = protocolVersion >= isulProtocol

    /** 빼빼로 선물을 받을 수 있는가(서버 문턱 `p_protocol >= 6`). */
    fun supportsPeperoGift(protocolVersion: Int): Boolean = protocolVersion >= peperoProtocol

    /** 우리 센터 선물을 마련 · 조회 · 수령할 수 있는가(서버 문턱 10). Android 판 8 은 늘 거짓이었다 — 판 9 는 지역 그림을 싣는다. */
    fun supportsRegionGift(protocolVersion: Int): Boolean = protocolVersion >= regionProtocol

    /** 크리스마스 선물(산타 아잉이)을 받을 수 있는가(서버 수령 문턱 `p_protocol >= 11`). */
    fun supportsSantaGift(protocolVersion: Int): Boolean = protocolVersion >= santaProtocol

    /** 뽑기를 쓸 수 있는가(`p_protocol >= 2`). 화면을 여는 판정은 이것이 아니라 `shop_state.gacha` 의 유무다. */
    fun supportsGacha(protocolVersion: Int): Boolean = protocolVersion >= goldProtocol

    /**
     * 플랫폼 그림 집합 → 그릴 수 있는 id(G §8-7 ③). 초상 두 장(`<id>-neutral` · `<id>-negative`)이 다 있는 id 만.
     * Android 는 ui 의 Gradle Sync 로 실린 초상(CharacterArt.portraitIds), Windows 첫 판도 같다. 그림을 지운 빌드는 번호가 내려간다.
     */
    fun drawableCharacterIDs(portraitResourceNames: Iterable<String>): Set<String> {
        val names = portraitResourceNames.toSet()
        val ids = HashSet<String>()
        for (name in names) {
            if (!name.endsWith("-neutral")) continue
            val id = name.removeSuffix("-neutral")
            if ("$id-negative" in names) ids += id
        }
        return ids
    }
}
