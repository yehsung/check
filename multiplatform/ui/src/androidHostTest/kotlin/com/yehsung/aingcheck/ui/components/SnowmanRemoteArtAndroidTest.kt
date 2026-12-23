// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 Android 문(원격 그림 캐릭터를 그리는 플랫폼)에서: 번호 13 · APK 에 눈사람 그림 없음 ·
// Storage 그림을 아직 못 받았을 때(지금 — 404) 눈사람 자리는 아잉 기본 초상(빈 그림 · 물음표 · 이니셜이 아니다) · 상점에 서버가 준 잠긴 칸.
// Robolectric NATIVE 그래픽 · 에뮬레이터 · 창 없음 · 망 0(받기 창구를 넣지 않는다 — 앱 시작의 installRemoteCharacterArt 는 시험 프로세스에서 안 돈다).
package com.yehsung.aingcheck.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.gacha.ShopWire
import com.yehsung.aingcheck.core.stores.me.MeCharacterCards
import com.yehsung.aingcheck.ui.shop.MeArtPaths
import com.yehsung.aingcheck.ui.shop.MeCharacterArt
import com.yehsung.aingcheck.ui.shop.MeScene
import com.yehsung.aingcheck.ui.shop.MeScreenFixtures
import com.yehsung.aingcheck.ui.shop.MeShopContent
import com.yehsung.aingcheck.ui.shop.loadedMeStore
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w400dp-h1700dp-xhdpi")
@OptIn(ExperimentalTestApi::class)
class SnowmanRemoteArtAndroidTest {
    private val snowman = "aing_snowman"

    @Test
    fun androidDrawsTheSnowmanFromRemoteArtNotFromTheApkAndSaysThirteen() {
        assertEquals(listOf(snowman), CharacterArt.remote.ids)
        assertFalse("눈사람 그림은 APK 에 굽지 않는다", snowman in CharacterArt.portraitIds)
        val shipped = runBlocking { CharacterArt.portraitResourceNames() }
        assertTrue("실린 초상 목록에 눈사람 파일이 없다: $shipped", shipped.none { it.startsWith(snowman) })
        assertTrue(snowman in CharacterArt.knownCharacterIds)
        assertTrue("상점 칸 · 고르기 칸이 눈사람을 그린다(물음표 자리표시가 아니다)", MeArtPaths.isKnown(snowman))
        val drawable = runBlocking { CharacterArt.drawableCharacterIDs() }
        assertTrue("$drawable", snowman in drawable)
        assertEquals(ShopWire.snowmanShowcaseProtocol, ShopWire.protocolVersion(drawable))
        assertFalse("앱 혼자 칸을 세우는 자리표시 재료에는 없다", snowman in MeCharacterCards.knownIDs(CharacterArt.takesDrinkGift))
    }

    @Test
    fun beforeAnyPictureArrivesTheSnowmanIsDrawnWithAingsOwnPortrait() {
        for (e in CharacterExpression.entries) {
            val aing = requireNotNull(runBlocking { CharacterArt.readBytesOrNull(CharacterArt.portraitPath("aing", e)) }) { "아잉 초상 ${e.name}" }
            val snow = runBlocking { CharacterArt.readBytesOrNull(CharacterArt.portraitPath(snowman, e)) }
            assertArrayEquals("${e.name}: 받은 그림이 없으면 아잉 기본 초상(같은 표정)", aing, snow)
        }
        val snow = render { MeCharacterArt(snowman, 96.dp) }
        val aing = render { MeCharacterArt("aing", 96.dp) }
        val unknown = render { MeCharacterArt("aing_brand_new", 96.dp) }
        assertTrue("아잉 초상이 그려졌다(색 ${aing.distinctColors()})", aing.distinctColors() >= 64)
        assertTrue("눈사람 칸 = 아잉 기본 초상: ${SnapshotCompare.diff(aing, snow)}", SnapshotCompare.diff(aing, snow).identical)
        assertFalse("모르는 캐릭터(물음표 자리표시)와는 다르다", SnapshotCompare.diff(unknown, snow).identical)
    }

    /** 행사를 연 뒤 서버가 눈사람 칸을 실어 준 상점(그림은 아직 안 올림 — 404). 칸 이름은 '눈사람 아잉이', 그림은 아잉. 확인용 그림을 남긴다(골든 아님). */
    @Test
    fun aServerSentLockedCellShowsTheNameAndTheAingFallback() {
        val shop = Json.parseToJsonElement(MeScreenFixtures.shopState).jsonObject
        val row = Json.parseToJsonElement("""{"id":"$snowman","price":2009,"owned":false,"gacha_only":true,"gift_only":false}""")
        val withSnowman = JsonObject(shop + ("characters" to JsonArray(shop.getValue("characters").jsonArray + row))).toString()
        val drawable = MeScreenFixtures.androidPortraits + setOf(
            "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer", snowman,
        )
        val store = loadedMeStore(MeScene(shopState = withSnowman), drawable = drawable)
        assertEquals(snowman, store.shopCharacters.last().id)
        val image = render(height = 1400) { MeShopContent(store, {}, {}, {}, {}, scrolls = false) }
        AndroidSnapshots.writePng(image, File(AndroidSnapshots.outDir(), "a13-shop-snowman-locked.png"))
        runComposeUiTest {
            setContent { frame(1400) { MeShopContent(store, {}, {}, {}, {}, scrolls = false) } }
            waitForIdle()
            onNodeWithText("눈사람 아잉이", useUnmergedTree = true).assertExists()
        }
    }

    @Composable
    private fun frame(height: Int, content: @Composable () -> Unit) {
        AingTheme(dark = false) { Box(Modifier.size(400.dp, height.dp).background(AingTheme.colors.background)) { content() } }
    }

    /** 그림 창구(ResourceMeArt — 앱과 같은 길)의 비동기 읽기가 끝날 때까지 기다려 찍는다. */
    private fun render(height: Int = 0, content: @Composable () -> Unit): PixelImage {
        var out: PixelImage? = null
        runComposeUiTest {
            setContent {
                Box(Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).testTag(TAG)) {
                    if (height > 0) frame(height, content) else AingTheme(dark = false) { content() }
                }
            }
            out = settle()
        }
        return requireNotNull(out)
    }

    private fun ComposeUiTest.settle(): PixelImage {
        var last: PixelImage? = null
        var stable = 0
        repeat(40) {
            waitForIdle()
            Thread.sleep(50)
            val now = AndroidSnapshots.pixels(onNodeWithTag(TAG).captureToImage())
            stable = if (last != null && SnapshotCompare.diff(last!!, now).identical) stable + 1 else 0
            last = now
            // 그림이 아직 안 섰으면(빈 칸 — 색 몇 개) 더 기다린다. 물음표 자리표시도 색이 몇십 개는 된다.
            if (stable >= 3 && (now.distinctColors() >= 16 || it >= 30)) return now
        }
        return requireNotNull(last)
    }

    private companion object {
        const val TAG = "a13-snowman"
    }
}
