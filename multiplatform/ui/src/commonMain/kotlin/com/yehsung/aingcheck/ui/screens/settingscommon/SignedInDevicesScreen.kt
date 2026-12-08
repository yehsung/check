// 원본: 없음 — 〔판 14 · A45 · #d_hcXXBBWI5Dn7 · 운영 #d_z4QSuTzlzLFN〕 설정 > '로그인한 기기'(안드로이드가 먼저 — 아이폰 · 맥은 android-v14-a45-done.md).
//
// 줄마다: 종류 아이콘 · 이름(없으면 종류 이름) · 모델 · 앱 판 · 마지막 접속 · 표시(이 기기 · 알림 받음 · 로그아웃됨).
// 이 기기 줄은 [로그아웃](지금 로그아웃 확인 흐름 그대로), 다른 줄은 [빼기] → 확인 → device_remove → 안내 한 줄 → 목록 다시 읽기.
// 목록 · 빼기는 나 탭 스토어가 쥔다(MeStoreSignedInDevices). 어두운 · 밝은 모드는 색만 다르다(대표 상시 규칙 #r_HxsSbcUerv2o).
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.loadSignedInDevices
import com.yehsung.aingcheck.core.stores.me.orderedSignedInDevices
import com.yehsung.aingcheck.core.stores.me.removeSignedInDevice
import com.yehsung.aingcheck.core.stores.me.signedInDevicesDidAppear
import com.yehsung.aingcheck.core.stores.me.signedInDevicesDidDisappear
import com.yehsung.aingcheck.core.wire.models.DevicePlatform
import com.yehsung.aingcheck.core.wire.models.SignedInDevice
import com.yehsung.aingcheck.core.wire.models.SignedInDeviceRules
import com.yehsung.aingcheck.core.wire.models.SignedInDeviceText
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch

object SignedInDevicesTags {
    /** 설정의 메뉴 줄. */
    const val MENU_ROW = "settings-signed-in-devices"
    const val LIST = "signed-in-devices-list"
    const val NOTICE = "signed-in-devices-notice"
    const val SIGN_OUT = "signed-in-device-sign-out"
    const val CONFIRM = "signed-in-device-remove-confirm"
    fun row(deviceID: String) = "signed-in-device:$deviceID"
    fun remove(deviceID: String) = "signed-in-device-remove:$deviceID"
}

/** 목록이 비었을 때 카드 안 모양. */
enum class SignedInDevicesEmptyCard { Loading, Failed, Empty }

object SignedInDevicesScreenRules {
    /** 종류 아이콘 — 폰(아이폰 · 아이패드 · 안드로이드 · 모름)과 컴퓨터(맥 · 윈도우) 둘. */
    fun icon(platform: DevicePlatform): AppIcon = when (platform) {
        DevicePlatform.Macos, DevicePlatform.Windows -> AppIcon.DesktopWindows
        DevicePlatform.Ios, DevicePlatform.Android, DevicePlatform.Other -> AppIcon.Smartphone
    }

    fun emptyCard(loading: Boolean, failed: Boolean, loaded: Boolean): SignedInDevicesEmptyCard = when {
        loading && !loaded -> SignedInDevicesEmptyCard.Loading
        failed && !loaded -> SignedInDevicesEmptyCard.Failed
        loaded -> SignedInDevicesEmptyCard.Empty
        else -> SignedInDevicesEmptyCard.Loading
    }

    /** 아이콘 원 지름 · 줄 구분선 시작(안쪽 여백 16 + 원 36 + 사이 12). */
    const val ICON_CIRCLE = 36
    const val DIVIDER_LEADING = 16 + ICON_CIRCLE + 12
}

/**
 * @param confirmSignOut 이 기기 줄의 [로그아웃] — 설정의 로그아웃 확인 대화상자와 같은 길(껍데기가 띄운다).
 */
@Composable
fun SignedInDevicesScreen(store: MeStore, confirmSignOut: () -> Unit, modifier: Modifier = Modifier, scrollable: Boolean = true) {
    val colors = AingTheme.colors
    var pendingID by rememberSaveable { mutableStateOf<String?>(null) }
    DisposableEffect(store) {
        store.signedInDevicesDidAppear()
        onDispose { store.signedInDevicesDidDisappear() }
    }
    val scope = rememberCoroutineScope()
    val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
    Column(
        modifier.fillMaxWidth().background(colors.background).then(scroll).padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        Text(
            SignedInDeviceText.footer,
            style = MaterialTheme.typography.bodySmall,
            color = colors.label2,
            modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
        )
        store.signedInDevicesNotice?.let {
            InlineNotice(it.text, if (it.isError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(SignedInDevicesTags.NOTICE))
        }
        val devices = store.orderedSignedInDevices
        if (devices.isEmpty()) {
            AingCard {
                when (SignedInDevicesScreenRules.emptyCard(store.signedInDevicesLoading, store.signedInDevicesLoadFailed, store.signedInDevices != null)) {
                    SignedInDevicesEmptyCard.Loading -> LoadingRow(MeText.loading)
                    SignedInDevicesEmptyCard.Failed -> LoadFailureRow(SignedInDeviceText.loadFailed, MeText.retry, isRetrying = store.signedInDevicesLoading) {
                        scope.launch { store.loadSignedInDevices() }
                    }
                    SignedInDevicesEmptyCard.Empty -> EmptyStateView(AppIcon.Smartphone, SignedInDeviceText.empty, null)
                }
            }
        } else {
            InsetGroup(Modifier.testTag(SignedInDevicesTags.LIST)) {
                devices.forEachIndexed { index, device ->
                    DeviceRow(
                        store = store,
                        device = device,
                        isLast = index == devices.lastIndex,
                        onSignOut = confirmSignOut,
                        onRemove = { pendingID = device.deviceID },
                    )
                }
            }
        }
    }

    val pending = pendingID?.let { id -> store.signedInDevices?.firstOrNull { it.deviceID == id && !it.isCurrent } }
    if (pending != null) {
        ModalPresenceMark()
        AlertDialog(
            onDismissRequest = { pendingID = null },
            title = { Text(SignedInDeviceText.confirmTitle) },
            text = { Text(SignedInDeviceRules.confirmMessage(pending)) },
            confirmButton = {
                TextButton(onClick = {
                    pendingID = null
                    store.removeSignedInDevice(pending.deviceID)
                }, modifier = Modifier.testTag(SignedInDevicesTags.CONFIRM)) { Text(SignedInDeviceText.confirmAction, color = colors.danger) }
            },
            dismissButton = { TextButton(onClick = { pendingID = null }) { Text(SignedInDeviceText.cancel) } },
        )
    }
}

/** 한 줄: 아이콘 원 · 이름 · 한 줄 설명 · 표시 칩 · 오른쪽 단추(이 기기 = 로그아웃 · 다른 기기 = 빼기). */
@Composable
private fun DeviceRow(store: MeStore, device: SignedInDevice, isLast: Boolean, onSignOut: () -> Unit, onRemove: () -> Unit) {
    val colors = AingTheme.colors
    val now = store.context.clock.now()
    GroupRow(
        divider = if (isLast) RowDivider.None else RowDivider.Inset(SignedInDevicesScreenRules.DIVIDER_LEADING.dp),
        minHeight = AingDimens.rowHeightTwoLine,
        modifier = Modifier.testTag(SignedInDevicesTags.row(device.deviceID)),
    ) {
        Box(
            Modifier.size(SignedInDevicesScreenRules.ICON_CIRCLE.dp).background(colors.accent.copy(alpha = 0.14f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            AingIcon(SignedInDevicesScreenRules.icon(device.platform), contentDescription = null, size = 20.dp, tint = colors.accent)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(SignedInDeviceRules.title(device), style = MaterialTheme.typography.bodyLarge, color = colors.label, maxLines = 1)
            val detail = SignedInDeviceRules.detail(device)
            if (detail.isNotEmpty()) Text(detail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            SignedInDeviceRules.lastSeen(device, now)?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2) }
            val badges = SignedInDeviceRules.badges(device)
            if (badges.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(AingDimens.space1), modifier = Modifier.padding(top = 2.dp)) {
                    badges.forEach { badge ->
                        val tint = when (badge) {
                            SignedInDeviceText.thisDevice -> colors.accent
                            SignedInDeviceText.loggedOut -> colors.label2
                            else -> colors.working
                        }
                        AingChipLabel(badge, tint)
                    }
                }
            }
        }
        Spacer(Modifier.width(AingDimens.space2))
        if (device.isCurrent) {
            AingButton(
                SignedInDeviceText.signOut,
                AingButtonKind.Gray,
                onClick = onSignOut,
                small = true,
                enabled = !store.isSigningOut,
                modifier = Modifier.testTag(SignedInDevicesTags.SIGN_OUT),
            )
        } else {
            val busy = store.signedInDeviceRemoving == device.deviceID
            AingButton(
                SignedInDeviceText.remove,
                AingButtonKind.Danger,
                onClick = onRemove,
                small = true,
                busy = busy,
                enabled = store.signedInDeviceRemoving == null,
                modifier = Modifier.testTag(SignedInDevicesTags.remove(device.deviceID)),
            )
        }
    }
}
