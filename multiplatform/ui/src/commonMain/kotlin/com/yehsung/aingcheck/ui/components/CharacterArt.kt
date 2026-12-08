// 원본: Sources/CheckMobileShared/AingCharacterArt.swift @ 928d5562 (초상 이름 `<id>-<표정>` · 192px · 케이크 둘 0.3.66 · 1.0.18 새 아잉이 넷 · knownIDs = 번들에 실린 초상)
// 원본: Sources/CheckMobileKit/Components/MobileArt.swift @ 862be0f (루비·무대 그림 창구)
// 원본: Sources/CheckCore/AingSticker.swift @ 862be0f (이모티콘 그림 이름 `sticker-<rawValue>.png`)
//
// 그림 창구. 그림 파일은 **git 에 사본을 두지 않는다**(A-X18): ui 빌드의 Gradle Sync 작업이 맥 원본을 빌드 폴더로 모아
// Compose 리소스 files/ 아래에 싣는다(조정자 패치 — ui/build.gradle.kts `aingcheckSyncCharacterArt`).
//   Sources/check/Characters/<id>/{manifest.json, portrait-neutral.png, portrait-negative.png} → files/characters/<id>/…
//   Sources/check/Resources/<aing·aing_gold·aing_rainbow·aing_cake_strawberry·aing_cake_choco>-<표정>.png → files/characters/<id>/portrait-<표정>.png
//   Sources/check/Resources/aing_isul-<표정>.png(맥 0.3.74 이슬 아잉이 — 그림 갈아 끼우는 자리는 ui/build.gradle.kts `isulPortraitSource` 하나) → files/characters/aing_isul/…
//   Sources/check/Resources/aing_{hwoo,ruby,dev}-<표정>.png · Sources/CheckMobileShared/Resources/Portraits/aing_pepero-<표정>.png(폰 판 — 상자 글자 없음)
//     → files/characters/<id>/…(판 8 — 아이폰 1.0.18 의 새 아잉이 넷. 넷이 다 실려야 상점 번호 9)
//   Sources/check/Resources/aing_{busan,seoul,santa}-<표정>.png(판 9 — 지역 둘 · 산타, 아이폰 1.0.19 폰 판과 같은 바이트) → 번호 10 · 11
//   Sources/check/Resources/aing_reindeer-<표정>.png(판 13 — 순록 아잉이, 맥 0.4.0 원본 그대로) → 번호 12
//   〔판 14 · A13〕 눈사람 아잉이는 싣지 않는다 — 원격 그림 캐릭터([remote] · Storage `game-art/snowman/`). 그리는 코드가 있다는 선언으로 번호 13
//   Sources/CheckMobileKit/Resources/Art/{ruby,ruby-48,ruby-96,stage-<id>-neutral}.png    → files/art/…
//   Sources/CheckCore/Resources/Stickers/sticker-<이름>.png(0.3.62 아잉이 이모티콘)           → files/stickers/…
// 스프라이트 아틀라스(atlas.png)는 싣지 않는다 — 살아 있는 캐릭터는 구운 자산(W0-d·W5)이 맡는다.
package com.yehsung.aingcheck.ui.components

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.platform.LocalDensity
import com.yehsung.aingcheck.core.rules.gacha.ShopWire
import com.yehsung.aingcheck.core.stores.me.DrawableCharacterSource
import com.yehsung.aingcheck.ui.resources.Res
import org.jetbrains.compose.resources.ExperimentalResourceApi
import org.jetbrains.compose.resources.decodeToImageBitmap

object CharacterArt {
    /**
     * Gradle Sync 가 싣는 초상의 **원천 목록**(아잉 가족 먼저, 나머지 이름순 — Sync 규칙과 시험이 쓴다). 상점 능력 번호(K9)는 이 손 목록이
     * 아니라 **실제로 실린 파일 목록**([PORTRAIT_INDEX_PATH] → [drawableCharacterIDs])에서 파생한다.
     */
    val portraitIds: List<String> = listOf(
        "aing", "aing_gold", "aing_rainbow", "aing_cake_strawberry", "aing_cake_choco", "aing_isul",
        "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev",
        "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer",
        "fox", "ghost", "jellyfish", "robot", "shiba", "squirrel",
    )

    /**
     * 〔판 14 · A13〕 원격 그림 캐릭터 초상 창구 — 이 플랫폼이 그리는 원격 그림 캐릭터([PlatformDrawsRemoteArt] — Android 는 눈사람, 데스크톱은 없음).
     * 초상 경로 · 바이트를 묻는 모든 자리가 [portraitPath] · [readBytesOrNull] 를 지나므로 여기 한 곳에서 원격 그림(없으면 아잉 기본 초상)으로 갈라 준다.
     */
    val remote: RemoteCharacterArt = RemoteCharacterArt(if (PlatformDrawsRemoteArt) ShopWire.remoteArtCharacterIDs else emptyList())

    /**
     * 이 빌드가 **그릴 수 있는** 캐릭터 id = 번들 초상([portraitIds]) + 원격 그림([remote]). 남의 착용 그리기(`AppUserCharacterDirectory`) · 상점 칸
     * 그림([com.yehsung.aingcheck.ui.shop.MeArtPaths.isKnown])이 이 목록을 쓴다. 고르기 · 상점 **자리표시**(서버를 읽기 전)는 이 목록이 아니라
     * `MeCharacterCards.knownIDs` 다 — 눈사람 칸은 서버가 실어 줄 때만 선다.
     */
    val knownCharacterIds: List<String> get() = portraitIds + remote.ids

    /**
     * 이 플랫폼이 '술 한잔' 선물(이슬 아잉이)을 받는가 — 상점 능력 번호 5 의 문([drawableCharacterIDs]). Android(판 7) 참 · Windows v1 거짓
     * (기능 동결 — 기억 windows-v1-feature-freeze). 거짓이면 그림 재료에서 이슬을 빼 번호가 4 에 머문다: 서버가 이슬 행 · 술 선물을 싣지 않고
     * 술 선물 수령은 needs_update 라 데스크톱의 상점 · 선물 흐름이 0.3.73 그대로다. 초상 자체는 두 플랫폼 묶음에 다 실린다(남이 입은 이슬을 그린다).
     */
    val takesDrinkGift: Boolean get() = PlatformTakesDrinkGift

    /** 매니페스트가 있는 스프라이트 캐릭터(Sources/check/Characters/<id>). */
    val spriteIds: List<String> = listOf("fox", "ghost", "jellyfish", "robot", "shiba", "squirrel")

    /** 초상 경로. 원격 그림 캐릭터는 [RemoteCharacterArt.portraitPath](새 그림을 받으면 `?r=<n>` 이 붙는다 — 그림 캐시들이 새로 읽는다). */
    fun portraitPath(id: String, expression: CharacterExpression): String =
        if (remote.isRemote(id)) remote.portraitPath(id, expression) else "files/characters/$id/portrait-${expression.fileSuffix}.png"

    fun manifestPath(id: String): String = "files/characters/$id/manifest.json"

    fun rubyPath(pointSize: Float, density: Float): String = "files/art/${RubyGlyph.assetName(pointSize, density)}.png"

    fun stagePath(id: String): String = "files/art/stage-$id-neutral.png"

    /** 이모티콘 그림이 있는 맥 원본 폴더(저장소 뿌리 기준). Gradle Sync 가 이 폴더의 sticker-*.png 를 files/stickers 로 싣는다. */
    const val STICKER_SOURCE_DIR = "Sources/CheckCore/Resources/Stickers"

    /** 이모티콘 그림(이름 = Swift `AingSticker.rawValue`, 예: "joy"). 전선 토큰·판정은 W1-c 글자 규칙 몫이다. */
    fun stickerPath(name: String): String = "files/stickers/sticker-$name.png"

    /** Sync 가 실제로 실은 초상 파일 목록(한 줄에 `<id>-<표정>` — ui/build.gradle.kts `aingcheckSyncCharacterArt` 의 doLast 가 쓴다). */
    const val PORTRAIT_INDEX_PATH = "files/characters/portraits.txt"

    /**
     * 이 빌드에 실린 초상 이름들(`<id>-<표정>`). 목록을 못 읽으면 빈 목록 — 그 호출의 번호는 0(옛 모양)으로 내려간다(보수적인 쪽으로 틀린다).
     * 나 탭 스토어(`MeStore.drawableCharacterIDs`)는 빈 집합을 쥐지 않고 다음 호출에서 다시 읽는다 — 한 번의 읽기 실패가 실행 내내 뽑기·케이크
     * 선물을 숨기지 않게(W2-c 6차 검증 지적). 읽어 낸 집합은 스토어가 실행 동안 쥔다(번들은 바뀌지 않는다).
     */
    suspend fun portraitResourceNames(): List<String> =
        readBytesOrNull(PORTRAIT_INDEX_PATH)?.decodeToString()?.lines()?.map { it.trim() }?.filter { it.isNotEmpty() } ?: emptyList()

    /**
     * K9: 초상 두 장(neutral · negative)이 **다** 실린 캐릭터 → 상점 능력 번호의 재료(W1-c `ShopWire.drawableCharacterIDs`).
     * 술 한잔 선물을 안 받는 플랫폼([takesDrinkGift] 거짓 — Windows v1)은 이슬을 뺀다(번호 4 그대로).
     */
    suspend fun drawableCharacterIDs(): Set<String> = drawableFor(portraitResourceNames(), takesDrinkGift, remote.ids)

    /**
     * 초상 이름 목록 + 플랫폼 문 + 원격 그림 캐릭터 → 그릴 수 있는 id(순수 — 시험이 두 플랫폼 값을 다 잰다).
     * 〔판 14 · A13〕 그릴 수 있는 목록 = **번들 실재 목록 ∪ [remoteArt]**(캐시 · 망 상태와 상관없이 — 번호가 12 ↔ 13 으로 흔들리지 않게).
     * 단 초상 목록을 못 읽었으면(빈 번들 집합) 원격 목록만으로 채우지 않고 빈 집합이다 — 나 탭 스토어가 빈 집합을 쥐지 않고 다음 호출에서 다시
     * 읽는 규칙(W2-c 6차)이 그대로 서야 한다(눈사람 하나만 든 집합을 쥐면 그 실행 내내 번호 0).
     */
    fun drawableFor(portraitResourceNames: Iterable<String>, takesDrinkGift: Boolean, remoteArt: Iterable<String> = emptyList()): Set<String> {
        val bundled = ShopWire.drawableCharacterIDs(portraitResourceNames)
        if (bundled.isEmpty()) return emptySet()
        val ids = bundled + remoteArt
        return if (takesDrinkGift) ids else ids - ShopWire.isulCharacterIDs.toSet()
    }

    /** 나 탭 스토어(W2-c `MeStore`)에 꽂는 재료 — 조립(K11)이 넘긴다. */
    val drawableCharacterSource: DrawableCharacterSource = object : DrawableCharacterSource {
        override suspend fun drawableCharacterIDs(): Set<String> = this@CharacterArt.drawableCharacterIDs()

        /** 나 탭 스토어의 이슬 접기 문(검토 ISUL-1) — 그림 재료와 같은 플랫폼 문 [takesDrinkGift] 하나를 본다. */
        override val takesDrinkGift: Boolean get() = this@CharacterArt.takesDrinkGift
    }

    /** 리소스 바이트(없으면 null — 이 빌드에 그림이 빠졌다는 뜻이다). Android 출시 판은 PNG 가 같은 이름의 무손실 WebP 로 실린다([PackagedArt]). */
    /** 〔판 14 · A13〕 원격 그림 캐릭터의 초상이면 받아 둔 그림 → 없으면 아잉 기본 초상(같은 표정 — 빈 그림 · 이니셜 금지). */
    suspend fun readBytesOrNull(path: String): ByteArray? {
        remote.parse(path)?.let { portrait ->
            return remote.cachedBytes(portrait) ?: readPackagedOrNull(portraitPath(DEFAULT_PORTRAIT_ID, portrait.expression))
        }
        return readPackagedOrNull(path)
    }

    @OptIn(ExperimentalResourceApi::class)
    private suspend fun readPackagedOrNull(path: String): ByteArray? = PackagedArt.firstOrNull(path) { p -> runCatching { Res.readBytes(p) }.getOrNull() }

    /** 원격 그림을 아직 못 받았을 때 대신 그리는 초상(아잉). */
    const val DEFAULT_PORTRAIT_ID = "aing"

    @OptIn(ExperimentalResourceApi::class)
    suspend fun decode(path: String): ImageBitmap? = readBytesOrNull(path)?.let { runCatching { it.decodeToImageBitmap() }.getOrNull() }
}

/** 초상 그림(비동기 — 처음 한 번은 null). */
@Composable
fun rememberPortraitArt(id: String, expression: CharacterExpression): ImageBitmap? {
    val path = CharacterArt.portraitPath(id, expression)
    val art by produceState<ImageBitmap?>(null, path) { value = CharacterArt.decode(path) }
    return art
}

/** 무대 그림: 웃는 얼굴이고 무대 고해상이 있으면 420px, 아니면 초상. */
@Composable
fun rememberStageArt(id: String, expression: CharacterExpression, pointSize: Float): ImageBitmap? {
    val density = LocalDensity.current.density
    val path = if (CharacterStageMetrics.prefersStageArt(id, expression, pointSize, density)) CharacterArt.stagePath(id)
    else CharacterArt.portraitPath(id, expression)
    val art by produceState<ImageBitmap?>(null, path) { value = CharacterArt.decode(path) }
    return art
}

/** 크기에 맞는 루비 그림. */
@Composable
fun rememberRubyArt(pointSize: Float): ImageBitmap? {
    val path = CharacterArt.rubyPath(pointSize, LocalDensity.current.density)
    val art by produceState<ImageBitmap?>(null, path) { value = CharacterArt.decode(path) }
    return art
}
