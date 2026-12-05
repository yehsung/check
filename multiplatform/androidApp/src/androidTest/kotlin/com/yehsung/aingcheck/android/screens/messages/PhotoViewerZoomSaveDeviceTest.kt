// 〔판 13 · B03 "받은 사진을 크게 볼 때 두 손가락으로 키우고 저장도 되게"〕 에뮬레이터(창 없이 띄운 것)에서 진짜 손가락 둘로 벌리고,
// 진짜 사진첩(MediaStore)에 저장한다 — 권한 창 없이. 그림은 시험이 만든 무늬(실제 사용자 사진 아님). 시험이 넣은 사진은 끝에 지운다.
// 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다(am instrument 로 돌리고 호스트가 adb pull).
package com.yehsung.aingcheck.android.screens.messages

import android.content.ContentUris
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color as AColor
import android.graphics.Paint
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pinch
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.stores.messages.MessagesPhotoLoadState
import com.yehsung.aingcheck.core.wire.messages.MessagePhotoText
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.ui.screens.messages.MessagesPhotoHooks
import com.yehsung.aingcheck.ui.screens.messages.MessagesPhotoViewer
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.ByteArrayOutputStream
import java.io.File

@RunWith(AndroidJUnit4::class)
class PhotoViewerZoomSaveDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    /** 글씨가 찍힌 캡처처럼 보이는 무늬(가로줄 · 칸) — 키우면 차이가 보이게. */
    private fun pattern(): ByteArray {
        val bmp = Bitmap.createBitmap(800, 600, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.drawColor(AColor.WHITE)
        val p = Paint().apply { color = AColor.rgb(40, 90, 200); textSize = 28f; isAntiAlias = true }
        for (row in 0 until 14) c.drawText("12월 6일 회의 메모 ${row + 1}번 줄 — 작은 글씨를 키워 읽어 보세요", 24f, 40f + row * 40f, p)
        p.color = AColor.rgb(230, 80, 60)
        c.drawRect(600f, 420f, 780f, 580f, p)
        return ByteArrayOutputStream().also { bmp.compress(Bitmap.CompressFormat.JPEG, 90, it) }.toByteArray()
    }

    private fun zoomState(): String =
        compose.onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).fetchSemanticsNode().config.getOrNull(SemanticsProperties.StateDescription).orEmpty()

    /** 시험이 넣은 사진(사진/아잉체크 폴더의 '아잉체크-' 이름) 목록. */
    private fun savedRows(): List<Uri> {
        val resolver = instrumentation.targetContext.contentResolver
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val out = ArrayList<Uri>()
        resolver.query(
            collection, arrayOf(MediaStore.Images.Media._ID),
            "${MediaStore.Images.Media.RELATIVE_PATH} = ? AND ${MediaStore.Images.Media.DISPLAY_NAME} LIKE ?",
            arrayOf("Pictures/아잉체크/", "아잉체크-%"), null,
        )?.use { cur -> while (cur.moveToNext()) out += ContentUris.withAppendedId(collection, cur.getLong(0)) }
        return out
    }

    @Test
    fun pinchZoomsAndSaveWritesToTheAlbumWithoutPermission() {
        assumeTrue("저장 단추는 안드로이드 10 이상만", Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
        val jpeg = pattern()
        val photo = MessagePhotoAttachment("6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b/0f8fad5b-d9cb-469f-a165-70867728950e.jpg", 800, 600)
        val hooks = MessagesPhotoHooks(image = { jpeg }, state = { MessagesPhotoLoadState.loaded }, request = {}, retry = {}, open = {})
        val before = savedRows().toSet()
        compose.setContent { AingTheme(dark = true) { Box(Modifier.fillMaxSize()) { MessagesPhotoViewer(photo, hooks, onClose = {}) } } }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).fetchSemanticsNodes().isNotEmpty() }
        compose.waitForIdle()
        assertEquals(MessagePhotoText.viewerZoomNormal, zoomState())
        shot("photo-viewer-1-fit")

        // 진짜 두 손가락으로 벌린다.
        compose.onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).performTouchInput {
            pinch(center - Offset(40f, 0f), center - Offset(330f, 0f), center + Offset(40f, 0f), center + Offset(330f, 0f), durationMillis = 500)
        }
        compose.waitForIdle()
        assertTrue("두 손가락으로 벌렸는데 키워지지 않았다(${zoomState()})", zoomState().endsWith("배 확대"))
        shot("photo-viewer-2-pinched")
        // 두 번 누르면 원래 크기 · 다시 두 번이면 2.5배.
        compose.onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).performTouchInput { doubleClick(center) }
        compose.waitForIdle()
        assertEquals(MessagePhotoText.viewerZoomNormal, zoomState())
        compose.onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).performTouchInput { doubleClick(center) }
        compose.waitForIdle()
        assertEquals("2.5배 확대", zoomState())

        // [저장] — 권한 창 없이 사진첩에 들어간다.
        compose.onNodeWithTag(MessagesTags.PHOTO_VIEWER_SAVE).performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithText(MessagePhotoText.viewerSaved).fetchSemanticsNodes().isNotEmpty() }
        shot("photo-viewer-3-saved")
        val added = savedRows().toSet() - before
        try {
            assertEquals("사진첩에 한 장이 들어가야 한다", 1, added.size)
            val back = instrumentation.targetContext.contentResolver.openInputStream(added.single())!!.use { it.readBytes() }
            assertTrue("저장한 사진이 받은 사진과 다르다", back.contentEquals(jpeg))
        } finally {
            // 시험이 넣은 사진만 지운다(앱이 만든 사진이라 권한 없이 지울 수 있다).
            for (uri in added) runCatching { instrumentation.targetContext.contentResolver.delete(uri, null, null) }
        }
    }

    private fun shot(name: String) {
        compose.waitForIdle()
        Thread.sleep(400)
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }
}
