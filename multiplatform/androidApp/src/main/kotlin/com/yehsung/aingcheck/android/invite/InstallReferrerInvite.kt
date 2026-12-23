// 〔판 16 · 12-18 18번 · 대표 #d_wbAexUbwOfSJ〕 초대 링크로 앱을 처음 깐 사람이 가입하자마자 그 그룹 들어가기 화면을 보게 한다 — 서버 그대로.
// 홈페이지 초대 페이지(/g/<코드>)가 앱이 없을 때 Play 주소에 `referrer=aing_invite%3D<코드>` 를 싣는다(랜딩 몫 — 인계 HANDOFF-android-18-invite-referrer.md).
// 앱은 설치 뒤 **한 번만** Play 설치 출처(Install Referrer)를 읽어 코드를 꺼내고, 이미 있는 '로그인 뒤 이어 열 초대 코드' 칸(PhoneAppModel.pendingInviteCode
// — 초대 링크를 로그인 전에 눌렀을 때와 같은 길)에 넣는다. 가입을 마치면 그 그룹 들어가기 화면이 열린다.
// 새 의존성 없음: Play 의 설치 출처 서비스(공개 AIDL — installreferrer 2.2 와 같은 서비스 · 같은 거래)를 손으로 부른다.
//   서비스 = com.android.vending / com.google.android.finsky.externalreferrer.GetInstallReferrerService · 동작 BIND_GET_INSTALL_REFERRER_SERVICE ·
//   인터페이스 IGetInstallReferrerService.getInstallReferrer(Bundle{package_name}) → Bundle{install_referrer, …} · 거래 번호 1.
// 읽기는 설치마다 한 번(성공했거나 Play 가 없어 영영 못 읽는 경우) — 업데이트로 받은 기존 사용자는 초대 열쇠가 없어 아무 일도 없다.
package com.yehsung.aingcheck.android.invite

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Bundle
import android.os.IBinder
import android.os.Parcel
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import java.net.URLDecoder

object InstallReferrerInvite {
    /** Play 주소 referrer 안의 열쇠(홈페이지와 맞춘 이름). */
    const val KEY = "aing_invite"
    const val DONE_PREF = "aing.installReferrer.read"

    const val SERVICE_PACKAGE = "com.android.vending"
    const val SERVICE_CLASS = "com.google.android.finsky.externalreferrer.GetInstallReferrerService"
    const val SERVICE_ACTION = "com.google.android.finsky.BIND_GET_INSTALL_REFERRER_SERVICE"
    const val DESCRIPTOR = "com.google.android.finsky.externalreferrer.IGetInstallReferrerService"
    const val TRANSACTION_GET = IBinder.FIRST_CALL_TRANSACTION

    /** referrer 글("aing_invite=AB12CD&utm_source=…")에서 초대 코드를 꺼낸다 — 초대 링크와 같은 모양 검사([AingRoute.safeId]). 없거나 틀리면 null. */
    fun code(referrer: String?): String? {
        val raw = referrer?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        val value = raw.split('&').firstNotNullOfOrNull { part ->
            val eq = part.indexOf('=')
            if (eq <= 0) null else part.substring(0, eq).takeIf { decode(it) == KEY }?.let { decode(part.substring(eq + 1)) }
        } ?: return null
        return AingRoute.safeId(value.trim())
    }

    private fun decode(s: String): String? = try {
        URLDecoder.decode(s, "UTF-8")
    } catch (_: IllegalArgumentException) {
        null
    }

    /** 서비스에 묻는 한 번의 거래(시험이 가짜 바인더로 잰다). */
    fun query(binder: IBinder, packageName: String): String? {
        val data = Parcel.obtain()
        val reply = Parcel.obtain()
        try {
            data.writeInterfaceToken(DESCRIPTOR)
            data.writeInt(1)
            Bundle().apply { putString("package_name", packageName) }.writeToParcel(data, 0)
            binder.transact(TRANSACTION_GET, data, reply, 0)
            reply.readException()
            if (reply.readInt() == 0) return null
            val bundle = Bundle.CREATOR.createFromParcel(reply)
            return bundle.getString("install_referrer")
        } finally {
            reply.recycle()
            data.recycle()
        }
    }
}

/**
 * 설치마다 한 번 읽는다. [onCode] 는 초대 코드가 있을 때만(메인 스레드). 서비스가 답했거나(코드가 없어도) Play 가 없어 붙지 못하면 다시 묻지 않는다.
 * 붙었다가 답 없이 끊기면 다음 실행에 다시 묻는다.
 */
class InstallReferrerReader(private val context: Context, private val prefs: KeyValueStore) {
    fun readOnce(onCode: (String) -> Unit) {
        if (prefs.getBoolean(InstallReferrerInvite.DONE_PREF) == true) return
        val intent = Intent(InstallReferrerInvite.SERVICE_ACTION)
            .setComponent(ComponentName(InstallReferrerInvite.SERVICE_PACKAGE, InstallReferrerInvite.SERVICE_CLASS))
        val connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
                val referrer = try {
                    service?.let { InstallReferrerInvite.query(it, context.packageName) }
                } catch (_: Exception) {
                    unbind(this)
                    return // 다음 실행에 다시
                }
                prefs.putBoolean(InstallReferrerInvite.DONE_PREF, true)
                unbind(this)
                InstallReferrerInvite.code(referrer)?.let(onCode)
            }

            override fun onServiceDisconnected(name: ComponentName?) = Unit

            override fun onNullBinding(name: ComponentName?) {
                prefs.putBoolean(InstallReferrerInvite.DONE_PREF, true)
                unbind(this)
            }
        }
        val bound = try {
            context.bindService(intent, connection, Context.BIND_AUTO_CREATE)
        } catch (_: SecurityException) {
            false
        }
        if (!bound) {
            // Play 가 없거나(사이드로드 · 에뮬레이터) 막혔다 — 영영 못 읽는다.
            prefs.putBoolean(InstallReferrerInvite.DONE_PREF, true)
            unbind(connection)
        }
    }

    private fun unbind(connection: ServiceConnection) {
        try {
            context.unbindService(connection)
        } catch (_: IllegalArgumentException) {
            // 붙지 않았다.
        }
    }
}
