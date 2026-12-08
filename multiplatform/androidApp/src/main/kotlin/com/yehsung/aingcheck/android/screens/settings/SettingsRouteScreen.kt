// 원본: Sources/CheckMobileKit/Me/MeSettingsView.swift @ 3bd04bd (설정 화면 — onAppear/onDisappear · scenePhase active 에서 권한 다시 읽기 · 로그아웃 확인 · 처리방침 열기 · 공유)
//
// 설정 껍데기(Android). 공용 화면(ui …/screens/settingscommon SettingsScreen)에 Android 몫을 꽂는다: 알림 절(두 겹 스위치 — AndroidNotificationSettings),
// 링크 열기(ACTION_VIEW), 공유 시트(ACTION_SEND), 로그아웃 확인 대화상자(M3 AlertDialog), POST_NOTIFICATIONS 요청(ActivityResult).
// 화면 모드는 AppearanceStore(셸이 AingTheme 에 건다 — assembly.md). 계정 삭제는 [openAccountDeletion] 으로 화면만 연다(삭제를 부르지 않는다).
package com.yehsung.aingcheck.android.screens.settings

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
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
import com.yehsung.aingcheck.ui.screens.settingscommon.NotificationSettingsSection
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsActions
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsScreen
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import kotlinx.coroutines.launch

/** 런타임 알림 권한을 한 번이라도 물었는가(설정 저장소 한 칸 — 기기 값, 로그아웃과 무관). */
object NotificationAskRecord {
    const val KEY = "aingcheck.push.permissionAsked"
    fun asked(store: KeyValueStore): Boolean = store.getBoolean(KEY) == true
    fun markAsked(store: KeyValueStore) = store.putBoolean(KEY, true)
}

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
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var confirmingSignOut by rememberSaveable { mutableStateOf(false) }
    var notifications: AndroidNotificationSettings? = null
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        notifications?.onPermissionResult()
    }
    val model = remember(store, push) {
        AndroidNotificationSettings(
            context = context,
            saves = push,
            launchPermissionRequest = {
                NotificationAskRecord.markAsked(prefs)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
            },
            everAsked = { NotificationAskRecord.asked(prefs) },
            teamChatOpen = store.context.serverGate.chatOpen,
        )
    }
    notifications = model
    // 〔WP-18〕 대화방 문이 열리고 닫힐 때(켜는 날 · 되돌리는 날 · app_bootstrap) '그룹 대화방' 토글을 따라 세운다.
    LaunchedEffect(model, store) { store.context.serverGate.stateFlow.collect { model.teamChatOpen = it.chatOpen } }

    // 보일 때마다(설정 앱에서 돌아옴 포함) 권한·채널을 다시 읽는다 — Swift `scenePhase == .active → refreshAuthorization`.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, model) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_RESUME) model.refreshSystemState() }
        lifecycle.addObserver(observer)
        model.refreshSystemState()
        onDispose { lifecycle.removeObserver(observer) }
    }
    DisposableEffect(store) {
        store.settingsDidAppear()
        onDispose {
            store.settingsDidDisappear()
            model.clearNotice()
        }
    }
    // 〔WP-17〕 '집중 모드' 스위치가 지금 값으로 서게 한 번 묻는다(메시지 화면이 안 떠 있으면 메시지 스토어는 묻지 않는다) · 떠나면 실패 문구를 걷는다.
    DisposableEffect(messages) {
        messages?.focusSettingsDidAppear()
        onDispose { messages?.focusSettingsDidDisappear() }
    }

    // 바깥 매개변수를 다른 이름으로 잡는다 — 익명 객체 안의 같은 이름 호출은 읽는 사람에게 자기 멤버 호출(재귀)로 보인다.
    // Kotlin 은 지역 이름(매개변수)을 먼저 풀어 실제로는 재귀가 아니다(결함 심기로 같은 이름으로 되돌려도 시험 초록 — 동치 확인). 읽기 쉬우라고 가른다.
    val goBlockedPeople = openBlockedPeople
    val goAccountDeletion = openAccountDeletion
    val goSignedInDevices = openSignedInDevices
    val goWeeklyGoal = openWeeklyGoal
    val actions = remember(store) {
        object : SettingsActions {
            override fun openBlockedPeople() = goBlockedPeople()
            override fun openAccountDeletion() = goAccountDeletion()
            override fun openSignedInDevices() = goSignedInDevices()
            override fun openWeeklyGoal() = goWeeklyGoal()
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

    SettingsScreen(
        store, appearance, actions, modifier, notifications = { NotificationSettingsSection(model) }, showsTermsRow = true, showsCenterRow = true,
        focus = messages,
    )

    if (confirmingSignOut) {
        ModalPresenceMark()
        AlertDialog(
            onDismissRequest = { confirmingSignOut = false },
            title = { Text(MeText.signOutConfirmTitle) },
            text = { Text(MeText.signOutConfirmMessage) },
            confirmButton = {
                TextButton(onClick = {
                    confirmingSignOut = false
                    scope.launch { store.signOut() }
                }) { Text(MeText.signOut) }
            },
            dismissButton = { TextButton(onClick = { confirmingSignOut = false }) { Text(SettingsText.signOutCancel) } },
        )
    }
}
