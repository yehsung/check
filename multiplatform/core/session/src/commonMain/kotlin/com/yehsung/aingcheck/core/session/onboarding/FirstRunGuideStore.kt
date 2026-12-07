// 원본: 없음 — 〔판 14 · A04 · 대표 #d_L1GVZpIsbMRG "넘기는 네 장으로 넣기"〕 처음 쓰는 사람 첫 안내를 **이 기기에서 새로 가입한 계정에게 한 번만** 띄운다.
// 적는 곳 둘: 이메일 가입이 세션을 넘기기 직전(SignUpStore.adopt) · 구글·애플 첫 로그인의 별명 단계를 마친 때(ProfileCompletionStore).
// 지우는 곳 하나: 안내를 끝냈을 때([알림 켜기] · [나중에] · [건너뛰기]). 이미 있던 계정(다른 기기에서 가입 · 예전 가입)은 적히지 않으니 보지 않는다.
// 로그아웃해도 남긴다(계정별 기기 값 — 끝내지 않고 나갔다가 같은 계정으로 돌아오면 그때 본다). 다른 계정으로 들어오면 id 가 달라 안 뜬다.
package com.yehsung.aingcheck.core.session.onboarding

import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** 첫 안내를 띄울지(순수 — 시험이 잰다). */
object FirstRunGuideRules {
    /** 기기 값 이름(값 = 방금 이 기기에서 가입한 계정 id — 한 칸이라 마지막 가입만 남는다). */
    const val STORE_KEY: String = "aingcheck.onboarding.firstRunGuidePending"

    /** 지금 계정이 이 기기에서 가입하고 아직 안내를 끝내지 않았다. 계정 id 는 대소문자를 가리지 않는다(서버 uuid 표기). */
    fun pending(stored: String?, accountID: String?): Boolean =
        accountID != null && stored != null && stored.isNotEmpty() && stored.equals(accountID, ignoreCase = true)
}

class FirstRunGuideStore(private val prefs: KeyValueStore) {
    private val _pendingUser = MutableStateFlow(prefs.getString(FirstRunGuideRules.STORE_KEY)?.takeIf { it.isNotEmpty() })

    /** 안내를 기다리는 계정 id(없으면 null). 셸의 온보딩 문이 모은다. */
    val pendingUserFlow: StateFlow<String?> = _pendingUser.asStateFlow()

    fun isPending(accountID: String?): Boolean = FirstRunGuideRules.pending(_pendingUser.value, accountID)

    /** 이 기기에서 방금 새 계정이 생겼다(이메일 가입 · 소셜 첫 로그인의 별명 마침). */
    fun markNewAccount(userID: String) {
        if (userID.isEmpty()) return
        prefs.putString(FirstRunGuideRules.STORE_KEY, userID)
        _pendingUser.value = userID
    }

    /** 안내를 끝냈다 — 그 계정의 표만 지운다(다른 계정 표는 둔다 — 끝낸 사람이 아니다). */
    fun finish(accountID: String?) {
        if (!isPending(accountID)) return
        prefs.remove(FirstRunGuideRules.STORE_KEY)
        _pendingUser.value = null
    }
}
