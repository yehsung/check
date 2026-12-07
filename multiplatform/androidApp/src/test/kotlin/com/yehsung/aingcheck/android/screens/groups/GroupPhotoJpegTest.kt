// 계약: .claude/group-photo-1206/CONTRACT.md §2-1(384 정사각 · 480KB · 품질 사다리) · HANDOFF-android 4-6 · 8절 Robolectric
// 〔판 13 · 그룹 사진〕 고른 원본 → 384×384 JPEG. 위치가 담긴 EXIF 를 싣지 않고, 투명 · 여백은 흰 바탕이며, 품질은 85 → 80 → 75 → 70.
package com.yehsung.aingcheck.android.screens.groups

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.ExifInterface
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoCrop
import com.yehsung.aingcheck.core.wire.messages.GroupPhotoPath
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.ByteArrayOutputStream
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class GroupPhotoJpegTest {
    private val white = Color.WHITE

    private fun solid(w: Int, h: Int, color: Int, config: Bitmap.Config = Bitmap.Config.ARGB_8888): Bitmap =
        Bitmap.createBitmap(w, h, config).apply { eraseColor(color) }

    private fun jpeg(b: Bitmap, q: Int = 90): ByteArray = ByteArrayOutputStream().use { b.compress(Bitmap.CompressFormat.JPEG, q, it); it.toByteArray() }

    /** JPEG 머리 표지들(SOI 뒤 SOS 앞까지) — APP1(0xE1) 이 있으면 EXIF 가 실린 것. */
    private fun markers(bytes: ByteArray): List<Int> {
        val out = mutableListOf<Int>()
        var i = 2
        while (i + 3 < bytes.size && (bytes[i].toInt() and 0xFF) == 0xFF) {
            val m = bytes[i + 1].toInt() and 0xFF
            out += m
            if (m == 0xDA) break
            val len = ((bytes[i + 2].toInt() and 0xFF) shl 8) or (bytes[i + 3].toInt() and 0xFF)
            i += 2 + len
        }
        return out
    }

    private fun near(a: Int, b: Int, tol: Int = 12): Boolean =
        listOf(Color.red(a) - Color.red(b), Color.green(a) - Color.green(b), Color.blue(a) - Color.blue(b)).all { kotlin.math.abs(it) <= tol }

    // 없으면: 서버 꼴(384 정사각)과 다른 크기가 올라가거나, 원본의 위치 · 기기 EXIF 가 공개 버킷으로 나간다.
    @Test
    fun renderIs384SquareJpegWithoutExif() {
        val src = solid(1200, 800, Color.rgb(20, 120, 220))
        val v = 300f
        val bytes = requireNotNull(GroupPhotoJpeg.render(src, GroupPhotoCrop.initial(src.width, src.height, v), v, white))
        assertTrue(bytes.size in 1..GroupPhotoPath.maxUploadBytes)
        assertArrayEquals(byteArrayOf(0xFF.toByte(), 0xD8.toByte()), bytes.copyOfRange(0, 2))
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        assertEquals(384, decoded.width)
        assertEquals(384, decoded.height)
        assertFalse("APP1(EXIF) 가 없어야 한다: ${markers(bytes).map { it.toString(16) }}", 0xE1 in markers(bytes))
        assertTrue("가득 채움 — 가운데 · 모서리 모두 원본 색", near(decoded.getPixel(2, 2), Color.rgb(20, 120, 220)) && near(decoded.getPixel(192, 192), Color.rgb(20, 120, 220)))
    }

    // 없으면: 원본에 EXIF(위치)가 있으면 그대로 따라 올라간다 — 굽기가 원본 바이트를 거치지 않는지 잰다.
    @Test
    fun exifOfTheSourceDoesNotSurvive() {
        val f = File.createTempFile("gp-exif", ".jpg")
        f.writeBytes(jpeg(solid(400, 300, Color.rgb(200, 60, 60))))
        ExifInterface(f.absolutePath).apply {
            setAttribute(ExifInterface.TAG_GPS_LATITUDE, "37/1,33/1,0/1")
            setAttribute(ExifInterface.TAG_GPS_LATITUDE_REF, "N")
            setAttribute(ExifInterface.TAG_MAKE, "TestCam")
            saveAttributes()
        }
        val withExif = f.readBytes()
        assertTrue("시험 조립: 원본에 APP1 이 있어야 한다", 0xE1 in markers(withExif))
        val bitmap = requireNotNull(GroupPhotoJpeg.decodeForCrop(withExif))
        val v = 200f
        val out = GroupPhotoJpeg.render(bitmap, GroupPhotoCrop.initial(bitmap.width, bitmap.height, v), v, white)!!
        assertFalse(0xE1 in markers(out))
    }

    // 없으면: 투명 PNG · 전체 보이기 여백이 검게 굽힌다(JPEG 은 투명이 없다).
    @Test
    fun transparentAndFitMarginsBecomeWhite() {
        val v = 300f
        val clear = solid(500, 500, Color.TRANSPARENT)
        val a = GroupPhotoJpeg.render(clear, GroupPhotoCrop.initial(500, 500, v), v, white)!!
        val da = BitmapFactory.decodeByteArray(a, 0, a.size)
        assertTrue("투명 → 흰 바탕: ${Integer.toHexString(da.getPixel(192, 192))}", near(da.getPixel(192, 192), white))
        // 전체 보이기(가로로 긴 그림) — 위아래 여백이 흰색, 가운데는 원본 색.
        val wide = solid(1000, 250, Color.rgb(10, 10, 10))
        val b = GroupPhotoJpeg.render(wide, GroupPhotoCrop.toFit(1000, 250, v), v, white)!!
        val db = BitmapFactory.decodeByteArray(b, 0, b.size)
        assertTrue("위 여백 흰색", near(db.getPixel(192, 5), white))
        assertTrue("가운데 원본", near(db.getPixel(192, 192), Color.rgb(10, 10, 10)))
        // 기준선: 바탕 색만 다르면 여백 색도 달라진다(흰색이 우연이 아님).
        val c = GroupPhotoJpeg.render(wide, GroupPhotoCrop.toFit(1000, 250, v), v, Color.rgb(255, 0, 0))!!
        val dc = BitmapFactory.decodeByteArray(c, 0, c.size)
        assertTrue(near(dc.getPixel(192, 5), Color.rgb(255, 0, 0), tol = 40))
    }

    // 없으면: 자른 자리를 무시하고 늘 가운데를 굽는다 — 왼쪽 반이 빨강 · 오른쪽 반이 파랑인 그림을 왼쪽 끝에 맞추면 빨강만 나와야 한다.
    @Test
    fun renderFollowsTheFrame() {
        val src = Bitmap.createBitmap(800, 400, Bitmap.Config.ARGB_8888)
        val canvas = android.graphics.Canvas(src)
        canvas.drawColor(Color.BLUE)
        canvas.drawRect(0f, 0f, 400f, 400f, android.graphics.Paint().apply { color = Color.RED })
        val v = 200f
        val s = GroupPhotoCrop.fill(800, 400, v)
        val left = GroupPhotoCrop.clamp(GroupPhotoCrop.Frame(s, 0f, 0f), 800, 400, v)
        val out = GroupPhotoJpeg.render(src, left, v, white)!!
        val d = BitmapFactory.decodeByteArray(out, 0, out.size)
        assertTrue("왼쪽 끝 = 빨강", near(d.getPixel(192, 192), Color.RED, tol = 30))
        val right = GroupPhotoCrop.clamp(GroupPhotoCrop.Frame(s, -10_000f, 0f), 800, 400, v)
        val out2 = GroupPhotoJpeg.render(src, right, v, white)!!
        val d2 = BitmapFactory.decodeByteArray(out2, 0, out2.size)
        assertTrue("오른쪽 끝 = 파랑(기준선: 자리만 다름)", near(d2.getPixel(192, 192), Color.BLUE, tol = 30))
    }

    // 세 기기 같은 품질 사다리 · 480KB 상한.
    @Test
    fun qualityLadderIs85To70ThenGivesUp() {
        val big = GroupPhotoPath.maxUploadBytes + 1
        assertEquals(80, GroupPhotoJpegRules.next(big, 85))
        assertEquals(75, GroupPhotoJpegRules.next(big, 80))
        assertEquals(70, GroupPhotoJpegRules.next(big, 75))
        assertNull(GroupPhotoJpegRules.next(big, 70))
        assertNull("맞으면 그만", GroupPhotoJpegRules.next(GroupPhotoPath.maxUploadBytes, 85))
        assertNull("사다리에 없는 값", GroupPhotoJpegRules.next(big, 90))
        val tried = mutableListOf<Int>()
        assertNull(GroupPhotoJpegRules.pick { tried += it; ByteArray(big) })
        assertEquals(listOf(85, 80, 75, 70), tried)
        tried.clear()
        val ok = GroupPhotoJpegRules.pick { tried += it; ByteArray(if (it >= 80) big else 1000) }
        assertEquals(1000, ok?.size)
        assertEquals(listOf(85, 80, 75), tried)
        assertNull("굽기 실패면 바로 그만", GroupPhotoJpegRules.pick { null })
    }

    // 없으면: 큰 사진(4000×3000)을 통째로 풀어 메모리가 터지거나, 작은 사진을 키워 흐려진다.
    @Test
    fun decodeCapsTheLongSideAndNeverUpscales() {
        assertEquals(2048 to 1536, GroupPhotoJpegRules.decodeSize(4000, 3000))
        assertEquals(1536 to 2048, GroupPhotoJpegRules.decodeSize(3000, 4000))
        assertEquals(640 to 480, GroupPhotoJpegRules.decodeSize(640, 480))
        assertNull(GroupPhotoJpegRules.decodeSize(0, 10))
        val bmp = requireNotNull(GroupPhotoJpeg.decodeForCrop(jpeg(solid(3000, 1000, Color.GRAY), 70)))
        assertEquals(2048, maxOf(bmp.width, bmp.height))
        assertNull("그림이 아닌 바이트", GroupPhotoJpeg.decodeForCrop("not an image".encodeToByteArray()))
        assertNull(GroupPhotoJpeg.decodeForCrop(ByteArray(0)))
    }

    // 없으면: 세로로 찍은 사진(EXIF 방향 6)이 옆으로 눕거나, 두 번 돌아 거꾸로 선다.
    @Test
    fun exifOrientationIsAppliedExactlyOnce() {
        val f = File.createTempFile("gp-rot", ".jpg")
        f.writeBytes(jpeg(solid(400, 200, Color.GRAY)))
        ExifInterface(f.absolutePath).apply {
            setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_ROTATE_90.toString())
            saveAttributes()
        }
        val bmp = GroupPhotoJpeg.decodeForCrop(f.readBytes())!!
        assertEquals("세운 뒤 세로(200×400)", 200 to 400, bmp.width to bmp.height)
    }
}
