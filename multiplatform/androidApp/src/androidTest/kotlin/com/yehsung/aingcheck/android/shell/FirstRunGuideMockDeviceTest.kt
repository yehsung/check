// 〔판 14 · A04 · #d_GUFyANmhdr3D〕 처음 쓰는 사람 첫 안내 시안 두 모양(넘기는 네 장 · 한 장 목록)을 앱 안 그림 · 글꼴 그대로 찍는다(대표께 먼저 보이는 그림).
// 그림은 알림 켜기 설명 시트와 같은 공급(settingscommon.LocalScreenArt 기본 = 앱 리소스), 온보딩 문과 같은 안전 영역 안쪽에 그린다. 운영 호출 없음(기기 스텁).
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.ui.screens.session.FirstRunGuideList
import com.yehsung.aingcheck.ui.screens.session.FirstRunGuidePages
import com.yehsung.aingcheck.ui.screens.session.FirstRunGuideTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class FirstRunGuideMockDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun pagesLight() = pages(dark = false, prefix = "a04-A")

    @Test
    fun pagesDark() = pages(dark = true, prefix = "a04-A-dark")

    @Test
    fun listLight() = list(dark = false, name = "a04-B-list")

    @Test
    fun listDark() = list(dark = true, name = "a04-B-list-dark")

    private fun pages(dark: Boolean, prefix: String) {
        var page by mutableIntStateOf(0)
        host(dark) { FirstRunGuidePages(page, onNext = { page += 1 }, onSkip = {}, onAllow = {}, onLater = {}) }
        repeat(4) { i ->
            settle()
            shot("$prefix-${i + 1}")
            if (i < 3) compose.onNodeWithTag(FirstRunGuideTags.NEXT).performClick()
        }
    }

    private fun list(dark: Boolean, name: String) {
        host(dark) { FirstRunGuideList(onAllow = {}, onLater = {}) }
        settle()
        shot(name)
    }

    private fun host(dark: Boolean, content: @androidx.compose.runtime.Composable () -> Unit) {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true)
        app = a
        compose.setContent {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).windowInsetsPadding(WindowInsets.safeDrawing)) { content() }
                }
            }
        }
    }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(800)
        compose.waitForIdle()
    }

    private fun shot(name: String) {
        compose.waitForIdle()
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }
}
