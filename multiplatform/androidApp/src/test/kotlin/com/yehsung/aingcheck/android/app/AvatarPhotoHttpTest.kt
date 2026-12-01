// 〔다음 판 · 그룹 대화방 얼굴〕 프로필 사진 읽개가 큰 옛 사진을 줄여 읽는다(캐시 한 칸이 수 MB 를 먹지 않게 — 80명 방 스크롤).
// 256px 로 올린 사진은 그대로 읽고, 긴 변이 512px 를 넘는 사진만 2의 거듭제곱으로 줄인다.
package com.yehsung.aingcheck.android.app

import android.graphics.Bitmap
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.ByteArrayOutputStream

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class AvatarPhotoHttpTest {
    // 없으면: 256px 사진까지 줄여 흐려지거나, 4000px 사진이 원본 그대로 캐시에 들어가 한 칸이 48MB 가 된다.
    @Test
    fun sampleSizeKeepsLongSideWithinLimit() {
        assertEquals(1, AvatarPhotoHttp.sampleSize(256, 256))
        assertEquals(1, AvatarPhotoHttp.sampleSize(512, 300))
        assertEquals(2, AvatarPhotoHttp.sampleSize(513, 300))
        assertEquals(2, AvatarPhotoHttp.sampleSize(300, 1024))
        assertEquals(4, AvatarPhotoHttp.sampleSize(1025, 10))
        assertEquals(8, AvatarPhotoHttp.sampleSize(4000, 3000))
    }

    // 없으면: 줄여 읽기가 실제 디코드에 걸리지 않거나, 깨진 바이트가 예외로 터진다(캐릭터 → 이니셜로 떨어져야 한다).
    @Test
    fun decodeBoundedShrinksLargeAndKeepsSmall() {
        val large = requireNotNull(AvatarPhotoHttp.decodeBounded(png(2048, 1536)))
        assertTrue("긴 변 ${large.width}", maxOf(large.width, large.height) <= AvatarPhotoHttp.MAX_SIDE)
        assertEquals(512, large.width)
        val small = requireNotNull(AvatarPhotoHttp.decodeBounded(png(256, 256)))
        assertEquals(256, small.width)
        assertNull(AvatarPhotoHttp.decodeBounded(byteArrayOf(1, 2, 3)))
    }

    private fun png(w: Int, h: Int): ByteArray {
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(0xFF3B82F6.toInt())
        return ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    }
}
