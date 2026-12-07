// 〔판 14 · B44〕 진짜 기기 망으로 어댑터를 잰다: 비행기 모드를 켜면 '끊김'이, 끄면 '이어짐'이 메인 스레드로 온다.
// 에뮬레이터 전용(시험 기기의 비행기 모드를 잠깐 켠다 — 끝나면 반드시 끈다). 바깥 서버에는 닿지 않는다(망 능력만 본다).
package com.yehsung.aingcheck.android.network

import android.os.Looper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit

@RunWith(AndroidJUnit4::class)
class AndroidNetworkMonitorDeviceTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    private fun shell(command: String) {
        instrumentation.uiAutomation.executeShellCommand(command).use { fd ->
            android.os.ParcelFileDescriptor.AutoCloseInputStream(fd).use { it.readBytes() }
        }
    }

    @After
    fun airplaneOff() {
        shell("cmd connectivity airplane-mode disable")
    }

    private fun waitUntil(timeoutSeconds: Long, condition: () -> Boolean) {
        val end = System.nanoTime() + TimeUnit.SECONDS.toNanos(timeoutSeconds)
        while (!condition()) {
            if (System.nanoTime() > end) return
            Thread.sleep(100)
        }
    }

    // 없으면: 망이 끊겨도 앱이 모르거나(한 줄이 안 뜬다), 돌아와도 모른다(바로 다시 붙지 않는다).
    @Test
    fun airplaneModeReportsOfflineThenOnlineOnTheMainThread() {
        val reports = CopyOnWriteArrayList<Boolean>()
        var offMain = false
        instrumentation.runOnMainSync {
            AndroidNetworkMonitor(instrumentation.targetContext) { online ->
                if (Looper.myLooper() != Looper.getMainLooper()) offMain = true
                reports.add(online)
            }.start()
        }
        waitUntil(10) { reports.isNotEmpty() }
        assertEquals("시작할 때 지금 망을 한 번 알린다(이어짐)", true, reports.firstOrNull())
        shell("cmd connectivity airplane-mode enable")
        waitUntil(20) { reports.lastOrNull() == false }
        assertEquals("비행기 모드 → 끊김", false, reports.lastOrNull())
        shell("cmd connectivity airplane-mode disable")
        waitUntil(30) { reports.lastOrNull() == true }
        assertEquals("비행기 모드 끔 → 이어짐", true, reports.lastOrNull())
        assertTrue("알림은 메인 스레드로", !offMain)
    }
}
