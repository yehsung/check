// 원본: 없음 — 〔판 14 · B44 · 대표 #d_xxaXcoQz8DFj〕 안드로이드 망 지켜보기. 기기의 **기본 망**(앱의 소켓이 실제로 타는 망) 하나만 본다 —
// 기본 망이 있고 인터넷 능력이 있으면 이어짐, 기본 망이 사라지거나(비행기 모드 · 와이파이 · 데이터 모두 꺼짐) 인터넷 능력이 빠지면 끊김.
// '확인됨'(VALIDATED)은 보지 않는다 — VPN · 일부 망에서 확인이 늦거나 오지 않아 멀쩡한데 '연결 끊김'을 띄우는 것이 못 잡는 것보다 나쁘다.
// 콜백은 메인 스레드 핸들러로 받아 폰 연결 칸(PhoneConnectivity)에 넘긴다(판단 · 한 줄 기다림은 그쪽).
package com.yehsung.aingcheck.android.network

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper

/** 능력 → 이어짐(순수 — 시험이 잰다). */
object AndroidNetworkRules {
    /** 기본 망이 있고([hasDefaultNetwork]) 인터넷 능력이 있다. */
    fun online(hasDefaultNetwork: Boolean, hasInternet: Boolean): Boolean = hasDefaultNetwork && hasInternet

    fun online(caps: NetworkCapabilities?): Boolean =
        online(caps != null, caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true)
}

/**
 * 프로세스 동안 한 번 [start] 한다(앱 시작 — 시험 프로세스는 붙이지 않는다). 시작할 때 지금 기본 망을 한 번 읽어 알리고(망이 없으면 콜백이 오지 않는다),
 * 그 뒤로는 기본 망 콜백이 바뀔 때마다 알린다. [report] 는 메인 스레드에서 불린다.
 */
class AndroidNetworkMonitor(context: Context, private val report: (Boolean) -> Unit) {
    private val manager = context.getSystemService(ConnectivityManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var started = false

    /** 지금 기본 망(콜백이 메인에서 오므로 메인에서만 읽고 쓴다). 갈아탈 때 늦게 온 옛 망의 onLost 를 '끊김'으로 읽지 않으려고 쥔다. */
    private var current: Network? = null

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onCapabilitiesChanged(network: Network, networkCapabilities: NetworkCapabilities) {
            current = network
            post(AndroidNetworkRules.online(networkCapabilities))
        }

        override fun onLost(network: Network) {
            if (current != null && current != network) return
            current = null
            post(false)
        }

        override fun onUnavailable() {
            post(false)
        }
    }

    fun start() {
        val m = manager ?: return
        if (started) return
        started = true
        val active = m.activeNetwork
        current = active
        report(AndroidNetworkRules.online(active?.let { m.getNetworkCapabilities(it) }))
        runCatching { m.registerDefaultNetworkCallback(callback, main) }
    }

    // 콜백은 메인 핸들러로 등록해 이미 메인이다 — 혹시 다른 스레드면 옮긴다.
    private fun post(online: Boolean) {
        if (Looper.myLooper() == Looper.getMainLooper()) report(online) else main.post { report(online) }
    }
}
