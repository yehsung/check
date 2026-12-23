// 〔12-22 · 입력 연결 검토 웹 4번〕 산타 보스전 게임 파일은 세 기기가 같은 바이트다(맥 · 아이폰 · 안드로이드 번들).
// 웹 머리 없는 시험(santa-web-test.js — 손가락 · 단추 · 결과 화면 0.9초 · 빈 띠 끌기)과 입력 연결 검토가 잰 파일이 이 sha256 이다.
// 웹 파일을 바꾸면 버그 개선이 알려 주는 새 sha256 으로 이 값을 같이 바꾼다 — 다른 파일이 몰래 들어오면 빨강.
package com.yehsung.aingcheck.android.screens.games.santa

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.security.MessageDigest

class SantaBossAssetTest {
    private val file = File("src/main/assets/santa-boss.html")

    @Test
    fun bundledGameIsTheReviewedFile() {
        assertTrue("게임 파일이 없다: ${file.absolutePath}", file.isFile)
        val sha = MessageDigest.getInstance("SHA-256").digest(file.readBytes()).joinToString("") { "%02x".format(it) }
        assertEquals("세 기기 같은 게임 파일(12-23 폰 왼쪽 조작 원 · 던지기는 버튼으로만 · 단계 바뀔 때 방패 판)", REVIEWED_SHA256, sha)
    }

    @Test
    fun gameTalksToThisAppBridge() {
        val html = file.readText()
        assertTrue("웹 → 앱 통로 이름", html.contains("window.SantaAndroid&&window.SantaAndroid.post"))
        assertTrue("앱 → 웹 받는 곳", html.contains("window.SantaBoss={onHost"))
        assertTrue("외부 요청 없음(그림 내장)", !Regex("""(src|href)\s*=\s*["']https?://""").containsMatchIn(html))
    }

    private companion object {
        const val REVIEWED_SHA256 = "39a2add4b4f02d56dd1c83c0d0599600d913a7467513c7cfe2ac508152354427"
    }
}
