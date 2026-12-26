// 프로세스 시작점: 그릇 만들기 · 알림 채널(그룹 셋은 그룹 문이 열릴 때) · 폰 앱 모델 시작(수명 · 푸시 다리 · 망 지켜보기 · 세션 복원) · Firebase 판정(release 조립 지점에서만 초기화).
// 네트워크·디스크 큰 일을 여기서 하지 않는다(위젯·FCM 콜드 스타트의 짧은 창).
package com.yehsung.aingcheck.android.app

import android.app.Application
import androidx.lifecycle.ProcessLifecycleOwner
import com.yehsung.aingcheck.android.network.AndroidNetworkMonitor
import com.yehsung.aingcheck.android.push.NotificationChannels
import com.yehsung.aingcheck.android.push.PushBridge
import com.yehsung.aingcheck.core.foundation.platform.LogLevel
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

class AingApplication : Application() {
    lateinit var container: AppContainer
        private set

    /** 이번 프로세스의 Firebase 판정(시험이 읽는다). */
    var firebaseDecision: FirebaseDecision = FirebaseDecision.SKIP_NOT_RELEASE
        private set

    override fun onCreate() {
        super.onCreate()
        val c = AppContainer(this)
        container = c
        NotificationChannels.ensure(this)
        c.lifecycle.addListener { c.visibleRoute.setForeground(it) }
        // 폰 앱 모델(K11 — W2-f §2): 시험 프로세스는 세션을 시작하지 않는다(망 0 — 시험은 스텁 서버의 앱 모델을 따로 만든다, C§4 #17).
        if (!c.runningTests.isRunningTests) startPhone(c)
        c.lifecycle.attach(ProcessLifecycleOwner.get().lifecycle)

        val settings = FirebaseConfigSource.settings()
        val decision = FirebaseBootstrap.decide(AppVariant.kind, settings, c.runningTests.isRunningTests)
        firebaseDecision = decision
        val initialized = FirebaseBootstrap.apply(this, decision, settings)
        c.logger.log(LogLevel.INFO, TAG, "variant=${AppVariant.kind} firebase=$decision initialized=$initialized")
    }

    /** 수명(ON_START/ON_STOP 만 — E§5.1) · 푸시 다리(패치 0001) · client_release → 세션 복원(한 번). */
    private fun startPhone(c: AppContainer) {
        val phone = c.phone
        c.installWidgetRuntime()
        c.installRemoteCharacterArt()
        c.lifecycle.addListener { foreground -> if (foreground) phone.sceneDidBecomeActive() else phone.sceneDidEnterBackground() }
        c.pushSystem.onToken = phone.push::didReceivePushToken
        c.pushSystem.onTokenFailure = phone.push::didFailToRegister
        phone.push.attach(c.pushSystem)
        PushBridge.start(
            c.mainScope, c.pushInbox, deliver = { content -> phone.push.didReceive(content) }, token = phone.push::didReceivePushToken,
            post = { spec -> c.notificationPoster.post(spec) },
        )
        // 〔다듬기 3 · DV-09〕 그룹 알림 채널 셋은 그룹 화면 문이 처음 열릴 때 만든다(시작할 때 만들면 legacy 시스템 설정에 '그룹'이 보인다).
        c.mainScope.launch {
            NotificationChannels.followGroupGate(phone.context.serverGate.stateFlow.map { it.groupsOpen }) { NotificationChannels.ensureGroup(this@AingApplication) }
        }
        // 〔판 14 · B44〕 망 지켜보기 — 끊기면 모든 화면 위 한 줄, 돌아오면 실시간 · 지금 탭을 바로 다시.
        // 끊겨서 못 받은 대화 사진도 그때 화면에 보이는 것만 한 번 더 받는다(앞으로 올 때는 두 스토어의 appDidBecomeActive 가 한다).
        phone.connectivity.addReturnListener {
            phone.messages.retryInterruptedPhotos()
            phone.teamChat.retryInterruptedPhotos()
        }
        AndroidNetworkMonitor(this, phone.connectivity::networkDidChange).start()
        // 〔판 16 · 12-18 4번〕 읽은 대화 · 지난 근무 확인 알림을 저절로 지운다.
        com.yehsung.aingcheck.android.push.NotificationSweeper(this, phone, c.lifecycle, c.mainScope).start()
        phone.start()
        // 〔판 16 · 12-18 18번〕 초대 링크로 처음 깐 사람 — 설치 출처의 초대 코드를 '로그인 뒤 이어 열 초대' 칸에(초대 링크를 누른 것과 같은 길).
        com.yehsung.aingcheck.android.invite.InstallReferrerReader(this, c.keyValueStore).readOnce { code ->
            com.yehsung.aingcheck.android.routing.RouteTargets.target(com.yehsung.aingcheck.android.routing.AingRoute.GroupInvite(code))
                ?.let(phone::handleOpenRoute)
        }
    }

    private companion object {
        const val TAG = "AingApp"
    }
}
