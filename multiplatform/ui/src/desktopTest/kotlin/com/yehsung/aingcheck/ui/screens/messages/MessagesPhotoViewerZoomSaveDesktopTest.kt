// 〔판 13 · B03 "받은 사진을 크게 볼 때 두 손가락으로 키우고 저장도 되게" — 대표 #d_KHHsREmO0EVL "추천한 11가지부터 하기"〕
// 크게 보기(1:1 · 그룹 대화방이 같이 쓴다): 두 손가락으로 키우기 · 두 번 눌러 키우기/되돌리기 · TalkBack 동작 · [저장](저장 길이 있을 때만) · 결과 한 줄.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pinch
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.stores.messages.MessagesPhotoLoadState
import com.yehsung.aingcheck.core.wire.messages.MessagePhotoText
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CompletableDeferred
import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import javax.imageio.ImageIO
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class MessagesPhotoViewerZoomSaveDesktopTest {
    private val photo = MessagePhotoAttachment("6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b/0f8fad5b-d9cb-469f-a165-70867728950e.jpg", 800, 600)
    private val png = ByteArrayOutputStream().also { ImageIO.write(BufferedImage(80, 60, BufferedImage.TYPE_INT_RGB), "png", it) }.toByteArray()
    private val hooks = MessagesPhotoHooks(image = { png }, state = { MessagesPhotoLoadState.loaded }, request = {}, retry = {}, open = {})

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun androidx.compose.ui.test.ComposeUiTest.zoomState(): String =
        onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).fetchSemanticsNode().config.getOrNull(SemanticsProperties.StateDescription).orEmpty()

    // 없으면(판 9 크게 보기): 그림은 화면 맞춤 그대로 — 두 손가락으로 벌려도 '원래 크기'에 머문다.
    @Test
    fun pinchAndDoubleTapZoomAndTalkBackActions() = runComposeUiTest {
        setContent { AingTheme(dark = false) { MessagesPhotoViewer(photo, hooks, saver = null, onClose = {}) } }
        waitForIdle()
        assertEquals(MessagePhotoText.viewerZoomNormal, zoomState())
        // 두 손가락으로 벌린다.
        onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).performTouchInput {
            pinch(center - Offset(20f, 0f), center - Offset(150f, 0f), center + Offset(20f, 0f), center + Offset(150f, 0f), durationMillis = 400)
        }
        waitForIdle()
        assertTrue(zoomState().endsWith("배 확대"), "두 손가락으로 벌렸는데 키워지지 않았다: ${zoomState()}")
        // 두 번 누르면 원래 크기로 → 다시 두 번 누르면 2.5배.
        onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).performTouchInput { doubleClick(center) }
        waitForIdle()
        assertEquals(MessagePhotoText.viewerZoomNormal, zoomState())
        onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).performTouchInput { doubleClick(center) }
        waitForIdle()
        assertEquals("2.5배 확대", zoomState())
        // TalkBack 동작: [원래 크기로] · [확대].
        val actions = onNodeWithTag(MessagesTags.PHOTO_VIEWER_IMAGE).fetchSemanticsNode().config[SemanticsActions.CustomActions]
        assertEquals(listOf(MessagePhotoText.viewerZoomIn, MessagePhotoText.viewerZoomReset), actions.map { it.label })
        runOnUiThread { actions.single { it.label == MessagePhotoText.viewerZoomReset }.action() }
        waitForIdle()
        assertEquals(MessagePhotoText.viewerZoomNormal, zoomState())
        runOnUiThread { actions.single { it.label == MessagePhotoText.viewerZoomIn }.action() }
        waitForIdle()
        assertEquals("1.5배 확대", zoomState())
        // 저장 길이 없는 기기(Windows · 안드로이드 9 이하) — [저장]이 없다.
        assertEquals(0, onAllNodes(androidx.compose.ui.test.hasTestTag(MessagesTags.PHOTO_VIEWER_SAVE)).fetchSemanticsNodes().size)
    }

    // 없으면(판 9): 크게 보기에 [저장]이 없어 받은 사진을 남길 길이 없다.
    @Test
    fun saveSendsTheSameBytesAndTellsTheResult() = runComposeUiTest {
        val saved = mutableListOf<ByteArray>()
        var answer = CompletableDeferred<Boolean>()
        val saver = PhotoSaver { jpeg -> saved += jpeg; answer.await() }
        setContent { AingTheme(dark = false) { MessagesPhotoViewer(photo, hooks, saver = saver, onClose = {}) } }
        waitForIdle()
        onNodeWithText(MessagePhotoText.viewerSave).assertExists()
        onNodeWithTag(MessagesTags.PHOTO_VIEWER_SAVE).performClick()
        waitForIdle()
        assertEquals(1, saved.size)
        assertTrue(saved.single().contentEquals(png), "받은 사진 바이트 그대로 저장해야 한다")
        // 저장하는 동안에는 다시 눌러도 한 번 더 저장하지 않는다.
        onNodeWithTag(MessagesTags.PHOTO_VIEWER_SAVE).performClick()
        waitForIdle()
        assertEquals(1, saved.size)
        answer.complete(true)
        waitUntil(timeoutMillis = 5_000) { onAllNodes(androidx.compose.ui.test.hasText(MessagePhotoText.viewerSaved)).fetchSemanticsNodes().isNotEmpty() }
        // 실패면 맥과 같은 글.
        answer = CompletableDeferred<Boolean>()
        onNodeWithTag(MessagesTags.PHOTO_VIEWER_SAVE).performClick()
        waitForIdle()
        answer.complete(false)
        waitUntil(timeoutMillis = 5_000) { onAllNodes(androidx.compose.ui.test.hasText(MessagePhotoText.viewerSaveFailed)).fetchSemanticsNodes().isNotEmpty() }
        assertEquals(2, saved.size)
    }
}
