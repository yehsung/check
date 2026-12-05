// 판 13 고침 — 상점 격자 칸이 다른 캐릭터로 바뀌면 그림도 바뀐다(에뮬레이터 12-06: 서버 목록을 받기 전 그 자리에 있던 황금 아잉이 그림이
// '순록 아잉이' 칸에 남았다). rememberMeArt 의 그림 칸이 경로를 열쇠로 쥐는지 잰다.
package com.yehsung.aingcheck.ui.shop

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.runComposeUiTest
import kotlin.test.Test
import kotlin.test.assertSame

@OptIn(ExperimentalTestApi::class)
class MeArtSlotReuseDesktopTest {
    /** 이미 풀어 둔 것이 없는 창구(앱의 첫 읽기와 같다) — 경로마다 다른 그림을 준다. */
    private class Source(val images: Map<String, ImageBitmap>) : MeArtSource {
        override fun peek(path: String): ImageBitmap? = null
        override suspend fun load(path: String): ImageBitmap? = images[path]
    }

    // 없으면: 같은 자리에서 경로가 바뀌어도 앞 경로의 그림이 그대로 남는다(값이 null 이 아니라 다시 읽지 않는다).
    @Test
    fun aSlotThatChangesCharacterShowsTheNewPicture() = runComposeUiTest {
        val gold = ImageBitmap(1, 1)
        val reindeer = ImageBitmap(2, 2)
        val source = Source(mapOf("gold.png" to gold, "reindeer.png" to reindeer))
        var path by mutableStateOf("gold.png")
        var shown: ImageBitmap? = null
        setContent { CompositionLocalProvider(LocalMeArt provides source) { shown = rememberMeArt(path) } }
        waitUntil(timeoutMillis = 5_000) { shown != null }
        assertSame(gold, shown, "처음 경로의 그림")

        path = "reindeer.png"
        waitForIdle()
        waitUntil(timeoutMillis = 5_000) { shown !== gold }
        assertSame(reindeer, shown, "같은 자리에 들어온 새 캐릭터의 그림")
    }
}
