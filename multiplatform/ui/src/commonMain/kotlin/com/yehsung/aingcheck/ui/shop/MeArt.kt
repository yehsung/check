// 원본: Sources/CheckMobileKit/Components/MobileArt.swift @ 3bd04bd (루비 · 초상 · 무대 그림 창구)
// 원본: Sources/CheckCore/GachaMachine/GachaMachineModel.swift @ 3bd04bd (GachaMachineArtBundle — 기계 그림 다섯 장)
//
// 상점 · 뽑기 · 미션 화면의 그림 창구. 화면은 경로(Compose 리소스 files/…)로 그림을 묻고, 창구가 풀어 준다.
//  - 앱: [ResourceMeArt] — CharacterArt(Res, Gradle Sync 로 실린 맥 원본)에서 풀고 프로세스 안에 쥔다.
//  - 시험: 같은 경로를 저장소 원본 PNG 로 곧바로 주는 창구를 [LocalMeArt] 로 꽂는다(스냅숏이 첫 장부터 그림을 갖는다 — 비동기 0).
// 기계 그림(files/gacha/…)은 ui Gradle Sync 패치(조정자 — patches/0001)가 싣는다. 그 전 빌드는 null 이라 기계가 벡터로 그린다.
package com.yehsung.aingcheck.ui.shop

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.platform.LocalDensity
import com.yehsung.aingcheck.ui.components.CharacterArt
import com.yehsung.aingcheck.ui.components.CharacterExpression
import com.yehsung.aingcheck.ui.gacha.machine.GachaMachineArt

/** 그림 창구. [peek] 은 이미 풀어 둔 것(없으면 null — 바로 답한다), [load] 는 풀어서 준다(없으면 null — 이 빌드에 그림이 없다). */
interface MeArtSource {
    fun peek(path: String): ImageBitmap?
    suspend fun load(path: String): ImageBitmap?
}

/** 앱 창구: Compose 리소스에서 풀고 쥔다(같은 경로는 한 번만 푼다). */
object ResourceMeArt : MeArtSource {
    private val cache = HashMap<String, ImageBitmap>()
    private val missing = HashSet<String>()

    override fun peek(path: String): ImageBitmap? = cache[path]

    override suspend fun load(path: String): ImageBitmap? {
        cache[path]?.let { return it }
        if (path in missing) return null
        val image = CharacterArt.decode(path)
        if (image != null) cache[path] = image else missing += path
        return image
    }
}

val LocalMeArt = staticCompositionLocalOf<MeArtSource> { ResourceMeArt }

/**
 * 경로 하나의 그림(처음 한 번은 null 일 수 있다 — 시험 창구는 바로 준다).
 * 〔판 13 고침〕 그림 칸은 **경로마다 새로** 쥔다. 전에는 `produceState` 의 값 칸이 경로를 열쇠로 갖지 않아(produceState 는 첫 값만 쓰고 칸을
 * 다시 만들지 않는다), 같은 자리에 다른 캐릭터가 들어오면 앞 캐릭터 그림이 남았고 `value == null` 일 때만 읽어 끝내 바뀌지 않았다 — 상점 격자가
 * 서버 목록을 받기 전(이 플랫폼이 아는 순서: 아잉 · 황금 · …)과 받은 뒤 자리가 달라지면 '순록 아잉이' 칸에 황금 아잉이 그림이 섰다(에뮬레이터 12-06).
 * 사고 나서 가진 것이 앞으로 옮겨 갈 때도 같다.
 */
@Composable
fun rememberMeArt(path: String): ImageBitmap? {
    val source = LocalMeArt.current
    val image = remember(path, source) { mutableStateOf(source.peek(path)) }
    LaunchedEffect(image) { if (image.value == null) image.value = source.load(path) }
    return image.value
}

object MeArtPaths {
    fun portrait(id: String, expression: CharacterExpression = CharacterExpression.Neutral): String = CharacterArt.portraitPath(id, expression)
    fun ruby(pointSize: Float, density: Float): String = CharacterArt.rubyPath(pointSize, density)
    fun machine(name: String): String = GachaMachineArt.resourcePath(name)

    /**
     * 이 빌드가 초상을 그리는 캐릭터(모르는 id 는 그림을 지어내지 않는다 — 자리표시). 〔판 14 · A13〕 원격 그림 캐릭터(눈사람)도 든다 — 받은 그림이
     * 없으면 아잉 기본 초상([CharacterArt.readBytesOrNull]).
     */
    fun isKnown(id: String): Boolean = id in CharacterArt.knownCharacterIds
}

@Composable
fun rememberPortrait(id: String, expression: CharacterExpression = CharacterExpression.Neutral): ImageBitmap? =
    if (MeArtPaths.isKnown(id)) rememberMeArt(MeArtPaths.portrait(id, expression)) else null

@Composable
fun rememberRuby(pointSize: Float): ImageBitmap? = rememberMeArt(MeArtPaths.ruby(pointSize, LocalDensity.current.density))

/** 기계 그림 다섯 장(빠진 칸은 null — 벡터로 그린다). */
@Composable
fun rememberMachineArt(): GachaMachineArt {
    val names = GachaMachineArt.resourceNames
    val body = rememberMeArt(MeArtPaths.machine(names[0]))
    val knob = rememberMeArt(MeArtPaths.machine(names[1]))
    val capsule = rememberMeArt(MeArtPaths.machine(names[2]))
    val gold = rememberMeArt(MeArtPaths.machine(names[3]))
    val cap = rememberMeArt(MeArtPaths.machine(names[4]))
    return GachaMachineArt(body, knob, capsule, gold, cap)
}
