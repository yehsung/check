// 원본: Sources/CheckMobileKit/Me/MeSettingsView.swift @ 3bd04bd (설정 화면 — onAppear/onDisappear · scenePhase active 에서 권한 다시 읽기 · 로그아웃 확인 · 처리방침 열기 · 공유)
//
// 설정 껍데기(Android). 공용 화면(ui …/screens/settingscommon SettingsScreen)에 Android 몫을 꽂는다: 알림 절(두 겹 스위치 — AndroidNotificationSettings),
// 〔판 22〕 알림 · 순위 공개 · 화면 모드는 안쪽 화면(이 파일 위쪽 셋)이다.
// 링크 열기(ACTION_VIEW), 공유 시트(ACTION_SEND), 로그아웃 확인(아래 확인 시트 ConfirmSheet — 새 디자인 4단계 §10), POST_NOTIFICATIONS 요청(ActivityResult).
// 화면 모드는 AppearanceStore(셸이 AingTheme 에 건다 — assembly.md). 계정 삭제는 [openAccountDeletion] 으로 화면만 연다(삭제를 부르지 않는다).
package com.yehsung.aingcheck.android.screens.settings

import com.yehsung.aingcheck.android.screens.me.MeSubpageFrame
import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.settingsDidAppear
import com.yehsung.aingcheck.core.stores.me.settingsDidDisappear
import com.yehsung.aingcheck.core.stores.me.signOut
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.ui.screens.settingscommon.AppearanceStore
import com.yehsung.aingcheck.core.stores.messages.loadBlocks
import com.yehsung.aingcheck.ui.screens.settingscommon.AppearanceScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.AppearanceText
import com.yehsung.aingcheck.ui.screens.settingscommon.NotificationSettingsScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.RankVisibilityScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsActions
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsScreen

/** 런타임 알림 권한을 한 번이라도 물었는가(설정 저장소 한 칸 — 기기 값, 로그아웃과 무관). */
object NotificationAskRecord {
    const val KEY = "aingcheck.push.permissionAsked"
    fun asked(store: KeyValueStore): Boolean = store.getBoolean(KEY) == true
    fun markAsked(store: KeyValueStore) = store.putBoolean(KEY, true)
}

/** 알림 상태(권한 · 채널 · 서버 선호값)를 읽는 모델. 보일 때마다(설정 앱에서 돌아옴 포함) 권한 · 채널을 다시 읽는다 — Swift `scenePhase == .active`. */
@Composable
private fun rememberNotificationSettings(store: MeStore, push: PushPrefsSaves, prefs: KeyValueStore, launch: () -> Unit = {}): AndroidNotificationSettings {
    val context = LocalContext.current
    val model = remember(store, push) {
        AndroidNotificationSettings(
            context = context,
            saves = push,
            launchPermissionRequest = launch,
            everAsked = { NotificationAskRecord.asked(prefs) },
            teamChatOpen = store.context.serverGate.chatOpen,
        )
    }
    // 〔WP-18〕 대화방 문이 열리고 닫힐 때(켜는 날 · 되돌리는 날 · app_bootstrap) '그룹 대화방' 토글을 따라 세운다.
    LaunchedEffect(model, store) { store.context.serverGate.stateFlow.collect { model.teamChatOpen = it.chatOpen } }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, model) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_RESUME) model.refreshSystemState() }
        lifecycle.addObserver(observer)
        model.refreshSystemState()
        onDispose { lifecycle.removeObserver(observer) }
    }
    return model
}

/**
 * 〔판 22 · 설정 줄이기〕 설정 › 알림. 권한 묻기 결과를 받는 자리도 여기다 — 첫 화면에 두면 [알림 켜기]를 눌러도 이 화면이 안 바뀐다.
 * 저장 실패 글은 이 화면을 떠나도 지우지 않는다(설정 묶음을 떠날 때 [SettingsRouteScreen] 이 걷는다).
 */
@Composable
fun NotificationSettingsRouteScreen(store: MeStore, push: PushPrefsSaves, prefs: KeyValueStore, modifier: Modifier = Modifier, onBack: (() -> Unit)? = null) {
    var model: AndroidNotificationSettings? = null
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { model?.onPermissionResult() }
    val settings = rememberNotificationSettings(store, push, prefs) {
        NotificationAskRecord.markAsked(prefs)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
    }
    model = settings
    MeSubpageFrame(MeText.pushSection, onBack, modifier) { m -> NotificationSettingsScreen(settings, m) }
}

/** 〔판 22〕 설정 › 순위 공개. 값은 설정 첫 화면이 읽어 둔다 — 그 화면을 거치지 않고 되살아났으면(앱이 정리됐다 돌아옴) 여기서 읽는다. */
@Composable
fun RankVisibilityRouteScreen(store: MeStore, modifier: Modifier = Modifier, onBack: (() -> Unit)? = null) {
    LaunchedEffect(store) { if (!store.tokenUsagePublicLoaded && !store.isLoadingSettings) store.settingsDidAppear() }
    MeSubpageFrame(MeText.rankSection, onBack, modifier) { m -> RankVisibilityScreen(store, m) }
}

/** 〔판 22〕 설정 › 화면 모드. */
@Composable
fun AppearanceRouteScreen(appearance: AppearanceStore, modifier: Modifier = Modifier, onBack: (() -> Unit)? = null) =
    MeSubpageFrame(AppearanceText.section, onBack, modifier) { m -> AppearanceScreen(appearance, m) }

/** 설정 첫 화면에서 안쪽으로 가는 길(셸이 목적지로 잇는다). */
class SettingsInnerPages(
    val notifications: () -> Unit = {},
    val rankVisibility: () -> Unit = {},
    val appearance: () -> Unit = {},
    /** 그룹 화면의 [초대]와 같은 시트. */
    val invite: (String) -> Unit = {},
)

/**
 * @param push 알림 종류 저장 줄(화면보다 오래 산다 — 조립이 세션 자리에 하나 만든다. 문은 기본 SessionPushSettingsPort ·
 *   조립이 W2-f 푸시 조정자로 바꿔 끼운다). 화면 자리(rememberCoroutineScope)에서 돌리면 설정을 떠날 때 저장이 취소된다(8차 검증).
 * @param prefs 비밀 아닌 설정 저장소(권한을 물었는지 기록).
 * @param messages 〔판 10 · WP-17〕 '집중 모드' 스위치의 주인(메시지 스토어 — 값 · set_focus_mode). null 이면 줄이 없다(셸 시험 조립).
 */
@Composable
fun SettingsRouteScreen(
    store: MeStore,
    appearance: AppearanceStore,
    push: PushPrefsSaves,
    prefs: KeyValueStore,
    openBlockedPeople: () -> Unit,
    openAccountDeletion: () -> Unit,
    modifier: Modifier = Modifier,
    messages: MessagesStore? = null,
    /** 〔판 14 · A45〕 '로그인한 기기' 화면 열기. */
    openSignedInDevices: () -> Unit = {},
    /** 〔판 14 · A48〕 '내 주간 목표' 화면 열기. */
    openWeeklyGoal: () -> Unit = {},
    openFocusSchedule: () -> Unit = {},
    /** 〔판 22〕 알림 · 순위 공개 · 화면 모드 · 초대 시트. */
    inner: SettingsInnerPages = SettingsInnerPages(),
    /** 〔판 16 · 9번〕 근무 중이면 로그아웃 때 근무도 끝낼지 묻는다(없으면 예전 확인만). */
    signOutGuard: SignOutWorkGuard? = null,
    onBack: (() -> Unit)? = null,
) {
    val context = LocalContext.current
    var confirmingSignOut by rememberSaveable { mutableStateOf(false) }
    // 안쪽 화면(알림 · 순위 공개 …)으로 들어간 것은 설정을 떠난 것이 아니다 — 방금 뜬 저장 실패 글을 지우지 않는다.
    var openedInner by rememberSaveable { mutableStateOf(false) }
    val model = rememberNotificationSettings(store, push, prefs)
    DisposableEffect(store, messages) {
        fun clearNotices() {
            store.settingsDidDisappear()
            model.clearNotice()
            messages?.focusSettingsDidDisappear()
        }
        // 안쪽에서 돌아온 것이 아니면 지난 실패 글을 걷고 시작한다(안쪽에서 다른 탭으로 바로 나간 때까지).
        if (!openedInner) clearNotices()
        openedInner = false
        store.settingsDidAppear()
        // 〔WP-17〕 '집중 모드' 스위치가 지금 값으로 서게 한 번 묻는다(메시지 화면이 안 떠 있으면 메시지 스토어는 묻지 않는다) · 차단한 사람 수.
        messages?.focusSettingsDidAppear()
        messages?.loadBlocks()
        onDispose { if (!openedInner) clearNotices() }
    }

    // 바깥 매개변수를 다른 이름으로 잡는다 — 익명 객체 안의 같은 이름 호출은 읽는 사람에게 자기 멤버 호출(재귀)로 보인다.
    // Kotlin 은 지역 이름(매개변수)을 먼저 풀어 실제로는 재귀가 아니다(결함 심기로 같은 이름으로 되돌려도 시험 초록 — 동치 확인). 읽기 쉬우라고 가른다.
    val goBlockedPeople = openBlockedPeople
    val goAccountDeletion = openAccountDeletion
    val goSignedInDevices = openSignedInDevices
    val goWeeklyGoal = openWeeklyGoal
    val goFocusSchedule = openFocusSchedule
    val actions = remember(store) {
        object : SettingsActions {
            private fun enter(open: () -> Unit) {
                openedInner = true
                open()
            }
            override fun openBlockedPeople() = enter(goBlockedPeople)
            override fun openAccountDeletion() = enter(goAccountDeletion)
            override fun openSignedInDevices() = enter(goSignedInDevices)
            override fun openWeeklyGoal() = enter(goWeeklyGoal)
            override fun openFocusSchedule() = enter(goFocusSchedule)
            override fun openNotifications() = enter(inner.notifications)
            override fun openRankVisibility() = enter(inner.rankVisibility)
            override fun openAppearance() = enter(inner.appearance)
            // 시트라 이 화면이 그대로 뒤에 서 있다 — 떠난 것이 아니니 적지 않는다.
            override fun openInvite(teamID: String) = inner.invite(teamID)
            override fun confirmSignOut() {
                confirmingSignOut = true
            }
            override fun openUrl(url: String) {
                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            override fun share(text: String) {
                val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
        }
    }

    MeSubpageFrame(MeText.settingsTitle, onBack, modifier) { m ->
        SettingsScreen(
            store, appearance, actions, m, notifications = model, showsTermsRow = true, showsCenterRow = true,
            focus = messages,
        )
    }

    if (confirmingSignOut) SignOutConfirm(store, signOutGuard, onClose = { confirmingSignOut = false })
}
