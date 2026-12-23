// 〔판 16 · 12-18 18번 · #d_wbAexUbwOfSJ〕 초대 링크로 처음 깐 사람 — Play 설치 출처의 'aing_invite=<코드>' 를 한 번 읽어 초대 칸에.
package com.yehsung.aingcheck.android.invite

import android.content.ComponentName
import android.content.Context
import android.os.Binder
import android.os.Bundle
import android.os.Parcel
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class InstallReferrerInviteTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()

    @Test
    fun theInviteCodeComesOutOfTheReferrer() {
        assertEquals("AB12cd", InstallReferrerInvite.code("aing_invite=AB12cd"))
        assertEquals("AB12cd", InstallReferrerInvite.code("utm_source=web&aing_invite=AB12cd&utm_medium=invite"))
        assertEquals("AB12cd", InstallReferrerInvite.code("aing_invite%3DAB12cd".let { java.net.URLDecoder.decode(it, "UTF-8") }))
        assertNull("Play 기본 referrer", InstallReferrerInvite.code("utm_source=google-play&utm_medium=organic"))
        assertNull(InstallReferrerInvite.code(null))
        assertNull(InstallReferrerInvite.code("aing_invite="))
        assertNull("모양이 틀린 코드는 버린다(초대 링크와 같은 검사)", InstallReferrerInvite.code("aing_invite=../../x"))
        assertNull(InstallReferrerInvite.code("aing_invite=" + "a".repeat(65)))
    }

    /** Play 서비스 흉내 — 거래 번호 · 인터페이스 이름 · 요청 묶음을 확인하고 referrer 를 돌려준다. */
    private class FakeReferrerService(private val referrer: String?) : Binder() {
        var asked: String? = null
        override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
            assertEquals(InstallReferrerInvite.TRANSACTION_GET, code)
            data.enforceInterface(InstallReferrerInvite.DESCRIPTOR)
            assertEquals(1, data.readInt())
            asked = Bundle.CREATOR.createFromParcel(data).getString("package_name")
            reply!!.writeNoException()
            reply.writeInt(1)
            Bundle().apply { putString("install_referrer", referrer) }.writeToParcel(reply, 0)
            return true
        }
    }

    @Test
    fun theServiceExchangeMatchesTheLibrary() {
        val service = FakeReferrerService("aing_invite=XY99")
        assertEquals("aing_invite=XY99", InstallReferrerInvite.query(service, "com.yehsung.aingcheck"))
        assertEquals("com.yehsung.aingcheck", service.asked)
    }

    private class Prefs : KeyValueStore {
        val map = mutableMapOf<String, Any>()
        override fun getString(key: String): String? = map[key] as? String
        override fun putString(key: String, value: String) { map[key] = value }
        override fun getBoolean(key: String): Boolean? = map[key] as? Boolean
        override fun putBoolean(key: String, value: Boolean) { map[key] = value }
        override fun getLong(key: String): Long? = map[key] as? Long
        override fun putLong(key: String, value: Long) { map[key] = value }
        override fun remove(key: String) { map.remove(key) }
    }

    @Test
    fun readsOncePerInstall() {
        val prefs = Prefs()
        val service = FakeReferrerService("aing_invite=XY99")
        shadowOf(context as android.app.Application).setComponentNameAndServiceForBindService(
            ComponentName(InstallReferrerInvite.SERVICE_PACKAGE, InstallReferrerInvite.SERVICE_CLASS), service,
        )
        val codes = mutableListOf<String>()
        InstallReferrerReader(context, prefs).readOnce { codes += it }
        org.robolectric.shadows.ShadowLooper.idleMainLooper()
        assertEquals(listOf("XY99"), codes)
        assertTrue(prefs.getBoolean(InstallReferrerInvite.DONE_PREF) == true)
        InstallReferrerReader(context, prefs).readOnce { codes += it }
        org.robolectric.shadows.ShadowLooper.idleMainLooper()
        assertEquals("두 번째 실행은 묻지 않는다", listOf("XY99"), codes)
    }
}
