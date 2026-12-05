// 〔판 13 · F14 #d_rAvvx3UVWDZX "지금 하기"〕 대화방 · 목록의 프로필 사진(원격 사진)을 한 번 못 받으면 60초 뒤 다시 받는다(아이폰과 같은 60초).
// 예전: 앱이 사는 동안 다시 묻지 않아 그 얼굴이 계속 캐릭터 · 이니셜로 남았다. 초상 · 이모티콘(리소스 그림)은 예전처럼 다시 묻지 않는다.
package com.yehsung.aingcheck.ui.screens.session.kit

import androidx.compose.ui.graphics.ImageBitmap
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TestTimeSource

class ScreenArtPhotoRetryTest {
    @Test
    fun avatarPhotoThatFailedIsFetchedAgainAfterSixtySeconds() = runTest {
        val clock = TestTimeSource()
        var calls = 0
        val art = ScreenArt(AvatarPhotoLoader { calls += 1; if (calls == 1) null else ImageBitmap(1, 1) }, clock)
        val url = "https://example.invalid/avatars/a.jpg"
        assertNull(art.photos.get(url), "첫 받기는 실패(망 끊김)")
        clock += 30.seconds
        assertNull(art.photos.get(url))
        assertEquals(1, calls, "60초 안에 다시 물었다")
        clock += 31.seconds
        assertNotNull(art.photos.get(url), "60초가 지났는데 다시 받지 않았다 — 얼굴이 캐릭터로 남는다")
        assertEquals(2, calls)
        assertEquals(60.seconds, ScreenArt.PHOTO_RETRY_AFTER)
    }
}
