// 〔판 14 · B44〕 기본 망 → 이어짐 판정: 기본 망이 있고 인터넷 능력이 있으면 이어짐. '확인됨'은 보지 않는다(VPN 등에서 멀쩡한데 '연결 끊김'이 뜨지 않게).
package com.yehsung.aingcheck.android.network

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AndroidNetworkRulesTest {
    // 없으면: 비행기 모드 · 인터넷 없는 망에서 한 줄이 안 뜨거나, 멀쩡한 망에서 뜬다.
    @Test
    fun defaultNetworkWithInternetIsOnline() {
        assertTrue(AndroidNetworkRules.online(hasDefaultNetwork = true, hasInternet = true))
        assertFalse("기본 망이 없다(비행기 모드 · 모두 꺼짐)", AndroidNetworkRules.online(hasDefaultNetwork = false, hasInternet = true))
        assertFalse("인터넷 능력이 없는 망", AndroidNetworkRules.online(hasDefaultNetwork = true, hasInternet = false))
        assertFalse("능력을 못 읽음 = 기본 망 없음", AndroidNetworkRules.online(null))
    }
}
