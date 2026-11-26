// 원본: 없음 — 11-28 QA 시험 판 깃발(대표 #d_f2ORsvVLohMK "11-28에 이 Mac 에뮬레이터로 미리 해 보기").
// release 의 BuildConfig.QA_FORCE_SOCIAL 은 Gradle 속성 aingcheck.qa.forceSocial(없으면 false)에서만 오고, 그 속성은 release-android.sh qa 만 넣는다.
// 출시 스크립트가 산출물 dex 를 다시 읽어 build(Play 판)는 false · qa 는 true 를 요구한다(dex.qaForceSocial). 이 시험(호스트 = debug 변형)은 그와 별개로
// "debug·stub 은 언제나 꺼짐"과 조립 파일의 기본값·R8 보존 줄을 잰다 — defaultConfig 의 false 를 누가 true 로 바꾸면 여기서 막힌다.
package com.yehsung.aingcheck.android.app

import com.yehsung.aingcheck.android.BuildConfig
import com.yehsung.aingcheck.android.auth.SocialLoginDebugOverride
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class QaBuildFlagTest {
    private val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))

    /** `//` 줄 주석을 걷은 글자(주석 속 낱말에 속지 않게 — 기억 source-contract-tests-need-comment-stripping). */
    private fun code(rel: String): String =
        File(mp, rel).readLines().filterNot { it.trimStart().startsWith("//") || it.trimStart().startsWith("#") }.joinToString("\n")

    @Test
    fun hostVariantNeverCarriesTheQaFlag() {
        assertEquals(false, BuildConfig.QA_FORCE_SOCIAL)
        assertFalse(SocialLoginDebugOverride.qaBuild())
        assertFalse("호스트 판은 꺼진 채로 뜬다", SocialLoginDebugOverride.initiallyForced())
    }

    /** 없으면: 속성을 안 준 release(Play 판 · 게이트의 assembleRelease)가 켜진 판으로 나오거나, R8 이 필드를 지워 출시 판정이 값을 못 읽는다. */
    @Test
    fun releaseReadsTheFlagOnlyFromTheGradlePropertyAndKeepsTheField() {
        val gradle = code("androidApp/build.gradle.kts")
        assertTrue("defaultConfig(debug·stub) 는 false", gradle.contains("buildConfigField(\"boolean\", \"QA_FORCE_SOCIAL\", \"false\")"))
        assertTrue("release 는 속성 값", gradle.contains("buildConfigField(\"boolean\", \"QA_FORCE_SOCIAL\", qaForceSocial.toString())"))
        assertTrue("속성이 없으면 false", Regex("""providers\.gradleProperty\("aingcheck\.qa\.forceSocial"\)[^\n]*\n\s*null, "", "false" -> false""").containsMatchIn(gradle))
        assertTrue("켠 판만 -qa 꼬리", gradle.contains("if (qaForceSocial) versionNameSuffix = \"-qa\""))
        val r8 = code("androidApp/proguard-rules.pro")
        assertTrue("R8 이 필드를 남긴다", r8.contains("public static final boolean QA_FORCE_SOCIAL;"))
    }
}
