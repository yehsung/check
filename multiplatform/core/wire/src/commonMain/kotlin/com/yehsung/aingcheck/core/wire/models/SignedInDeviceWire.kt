// 원본: 없음 — 〔판 14 · A45 · 대표 #d_hcXXBBWI5Dn7 '지금 하기' · 운영 들어감 #d_z4QSuTzlzLFN(12-08 07:44, "기기 이름은 기기에 설정된 이름 그대로")〕
// '로그인한 기기' 목록 · 원격으로 빼기 · 기기 이름 적기. 안드로이드가 먼저 세운다 — 아이폰 · 맥은 `android-v14-a45-done.md` 를 따른다.
// 계약: .claude/feature-survey-1206/server/A45-signed-in-devices-contract.md(12-08 검토 반영판).
//
// 서버 RPC 셋: my_devices(p_installation_id) · device_remove(p_device_id, p_installation_id) · device_describe(p_installation_id, 이름, 모델, 판).
// 스위치 없음. 되돌린 서버만 404(PGRST202) → 설정의 '로그인한 기기' 메뉴를 숨긴다.
// 기기 이름은 사람이 정한 글이다(사람 이름이 들어갈 수 있다) — 로그 · print 금지.
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.text.WireScalars
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

object SignedInDeviceWire {
    const val myDevicesPath = "/rest/v1/rpc/my_devices"
    const val removePath = "/rest/v1/rpc/device_remove"
    const val describePath = "/rest/v1/rpc/device_describe"

    /** 서버 길이 상한(계약 device_describe) — 이름 · 모델 1~64자, 운영체제 판 1~32자(코드포인트). */
    const val nameMax = 64
    const val modelMax = 64
    const val osMax = 32

    fun devices(response: MyDevicesResponse): MyDevicesOutcome = when (response.status) {
        "ok" -> MyDevicesOutcome.Ok(response.devices.orEmpty().mapNotNull(::device))
        "session_ended" -> MyDevicesOutcome.SessionEnded
        "unauthorized" -> MyDevicesOutcome.Unauthorized
        else -> MyDevicesOutcome.Unknown(response.status)
    }

    fun remove(response: DeviceRemoveResponse): DeviceRemoveOutcome = when (response.status) {
        "ok" -> DeviceRemoveOutcome.Ok(DeviceSignOut.of(response.signOut))
        "is_current" -> DeviceRemoveOutcome.IsCurrent
        "not_found" -> DeviceRemoveOutcome.NotFound
        "invalid" -> DeviceRemoveOutcome.Invalid
        "session_ended" -> DeviceRemoveOutcome.SessionEnded
        "unauthorized" -> DeviceRemoveOutcome.Unauthorized
        else -> DeviceRemoveOutcome.Unknown(response.status)
    }

    fun describe(response: DeviceDescribeResponse): DeviceDescribeOutcome = when (response.status) {
        "ok" -> DeviceDescribeOutcome.Ok
        "not_found" -> DeviceDescribeOutcome.NotFound
        "invalid" -> DeviceDescribeOutcome.Invalid
        "session_ended" -> DeviceDescribeOutcome.SessionEnded
        "unauthorized" -> DeviceDescribeOutcome.Unauthorized
        else -> DeviceDescribeOutcome.Unknown(response.status)
    }

    /** 줄 하나 — `device_id` 가 없으면 버린다(뺄 수 없는 줄). 모르는 종류 · 로그인 값은 접는다. */
    fun device(row: SignedInDeviceRow): SignedInDevice? {
        val id = row.deviceId?.let(WireScalars::trimWhitespace)?.ifEmpty { null } ?: return null
        return SignedInDevice(
            deviceID = id,
            platform = DevicePlatform.of(row.platform),
            name = row.deviceName?.let(WireScalars::trimWhitespace)?.ifEmpty { null },
            model = row.deviceModel?.let(WireScalars::trimWhitespace)?.ifEmpty { null },
            osVersion = row.osVersion?.let(WireScalars::trimWhitespace)?.ifEmpty { null },
            appVersion = row.appVersion?.let(WireScalars::trimWhitespace)?.ifEmpty { null },
            lastSeenAt = row.lastSeenAt?.let(SwiftISO8601::parse),
            isCurrent = row.isCurrent == true,
            pushOn = row.pushOn == true,
            login = DeviceLogin.of(row.login),
        )
    }
}

/** 기기 종류. 모르는 값은 [Other]('기기')로 접는다(나중에 늘 수 있다). */
enum class DevicePlatform(val rawValue: String?) {
    Ios("ios"), Android("android"), Macos("macos"), Windows("windows"), Other(null);

    companion object {
        fun of(raw: String?): DevicePlatform = entries.firstOrNull { it.rawValue != null && it.rawValue == raw?.let(WireScalars::trimWhitespace)?.lowercase() } ?: Other
    }
}

/** 그 줄에 적힌 로그인 — 모르는 값은 [Unknown]. */
enum class DeviceLogin { Active, Ended, Unknown;
    companion object {
        fun of(raw: String?): DeviceLogin = when (raw) { "active" -> Active; "ended" -> Ended; else -> Unknown }
    }
}

/** 빼기 뒤 그 기기의 로그인이 어떻게 되나 — 세 값 밖은 [OnNextOpen] 처럼 보인다(계약). */
enum class DeviceSignOut { Ended, Already, OnNextOpen;
    companion object {
        fun of(raw: String?): DeviceSignOut = when (raw) { "ended" -> Ended; "already" -> Already; else -> OnNextOpen }
    }
}

data class SignedInDevice(
    val deviceID: String,
    val platform: DevicePlatform,
    val name: String?,
    val model: String?,
    val osVersion: String?,
    val appVersion: String?,
    val lastSeenAt: SwiftDate?,
    val isCurrent: Boolean,
    val pushOn: Boolean,
    val login: DeviceLogin,
)

sealed interface MyDevicesOutcome {
    data class Ok(val devices: List<SignedInDevice>) : MyDevicesOutcome
    data object SessionEnded : MyDevicesOutcome
    data object Unauthorized : MyDevicesOutcome
    data class Unknown(val status: String?) : MyDevicesOutcome
}

sealed interface DeviceRemoveOutcome {
    data class Ok(val signOut: DeviceSignOut) : DeviceRemoveOutcome
    /** 지금 이 기기 — 서버는 아무것도 안 했다. 앱은 로그아웃 흐름으로. */
    data object IsCurrent : DeviceRemoveOutcome
    data object NotFound : DeviceRemoveOutcome
    data object Invalid : DeviceRemoveOutcome
    data object SessionEnded : DeviceRemoveOutcome
    data object Unauthorized : DeviceRemoveOutcome
    data class Unknown(val status: String?) : DeviceRemoveOutcome
}

sealed interface DeviceDescribeOutcome {
    data object Ok : DeviceDescribeOutcome
    data object NotFound : DeviceDescribeOutcome
    data object Invalid : DeviceDescribeOutcome
    data object SessionEnded : DeviceDescribeOutcome
    data object Unauthorized : DeviceDescribeOutcome
    data class Unknown(val status: String?) : DeviceDescribeOutcome
}

/** 운영체제가 준 기기 값 셋(앱 조립이 넣는다 — 지어내지 않는다: 못 얻으면 null). */
data class DeviceDescription(val name: String?, val model: String?, val osVersion: String?)

/** 보이는 판정(순수 — 세 기기 같은 규칙). */
object SignedInDeviceRules {
    /** 이 기기 줄이 맨 앞, 나머지는 서버 차례 그대로(마지막 접속 최근 순). */
    fun ordered(devices: List<SignedInDevice>): List<SignedInDevice> = devices.filter { it.isCurrent } + devices.filterNot { it.isCurrent }

    /** 종류 이름 — 모델이 `iPad` 로 시작하면 아이패드. */
    fun kindName(device: SignedInDevice): String = when (device.platform) {
        DevicePlatform.Ios -> if (device.model?.startsWith("iPad") == true) "아이패드" else "아이폰"
        DevicePlatform.Android -> "안드로이드 폰"
        DevicePlatform.Macos -> "맥"
        DevicePlatform.Windows -> "윈도우 PC"
        DevicePlatform.Other -> "기기"
    }

    /** 줄 제목 — 운영체제가 준 이름, 없으면 종류 이름(앱도 이름을 짓지 않는다). */
    fun title(device: SignedInDevice): String = device.name ?: kindName(device)

    /** 이름 아래 첫 줄: 모델 · 앱 판(빈 칸은 뺀다). 예: `SM-S918N · 앱 1.0.0`. */
    fun detail(device: SignedInDevice): String = listOfNotNull(device.model, device.appVersion?.let { "앱 $it" }).joinToString(" · ")

    /** 둘째 줄: `마지막 접속 3시간 전`(시각이 없으면 null — 줄째 뺀다). 한 줄에 붙이면 좁은 폰에서 '마지막 / 접속'으로 갈라져 따로 둔다. */
    fun lastSeen(device: SignedInDevice, now: SwiftDate): String? = device.lastSeenAt?.let { "마지막 접속 ${FeedbackText.ageText(it, now)}" }

    /** 줄의 표시(차례 고정): 이 기기 · 알림 받음 · 로그아웃됨. */
    fun badges(device: SignedInDevice): List<String> = listOfNotNull(
        SignedInDeviceText.thisDevice.takeIf { device.isCurrent },
        SignedInDeviceText.pushOn.takeIf { device.pushOn },
        SignedInDeviceText.loggedOut.takeIf { device.login == DeviceLogin.Ended },
    )

    /** 빼기 확인 글 — 맥이면 한 줄을 더한다(근무 중이어도 로그아웃). */
    fun confirmMessage(device: SignedInDevice): String =
        if (device.platform == DevicePlatform.Macos) SignedInDeviceText.confirmBody + "\n" + SignedInDeviceText.confirmMacLine else SignedInDeviceText.confirmBody

    fun removedMessage(signOut: DeviceSignOut): String = when (signOut) {
        DeviceSignOut.Ended -> SignedInDeviceText.removedEnded
        DeviceSignOut.Already -> SignedInDeviceText.removedAlready
        DeviceSignOut.OnNextOpen -> SignedInDeviceText.removedOnNextOpen
    }

    /**
     * 서버에 보낼 값으로 다듬기 — 앞뒤 공백을 걷고 제어 글자(줄바꿈 · 탭 등)를 빈칸으로, 상한을 넘으면 앞에서 자른다(코드포인트).
     * 비면 null(서버도 빈 글자 = null). 값을 지어내지 않는다 — 운영체제가 준 글자 안에서만 다듬는다.
     */
    fun sanitized(raw: String?, max: Int): String? {
        val cleaned = raw?.map { if (it.isISOControl()) ' ' else it }?.joinToString("")?.let(WireScalars::trimWhitespace) ?: return null
        if (cleaned.isEmpty()) return null
        val out = StringBuilder()
        var count = 0
        var i = 0
        while (i < cleaned.length && count < max) {
            val step = if (cleaned[i].isHighSurrogate() && i + 1 < cleaned.length && cleaned[i + 1].isLowSurrogate()) 2 else 1
            out.append(cleaned, i, i + step)
            i += step
            count += 1
        }
        return WireScalars.trimWhitespace(out.toString()).ifEmpty { null }
    }

    fun sanitized(description: DeviceDescription): DeviceDescription = DeviceDescription(
        name = sanitized(description.name, SignedInDeviceWire.nameMax),
        model = sanitized(description.model, SignedInDeviceWire.modelMax),
        osVersion = sanitized(description.osVersion, SignedInDeviceWire.osMax),
    )
}

/** 화면 글(세 기기 같은 글 — 계약 '앱 몫 3 · 4'). */
object SignedInDeviceText {
    const val menuTitle = "로그인한 기기"
    fun menuCount(n: Int): String = "${n}대"
    const val screenTitle = "로그인한 기기"
    const val footer = "빼면 그 기기로 가는 알림이 바로 멈추고, 그 기기는 로그아웃돼요."
    const val thisDevice = "이 기기"
    const val pushOn = "알림 받음"
    const val loggedOut = "로그아웃됨"
    const val remove = "빼기"
    const val removing = "빼는 중…"
    const val signOut = "로그아웃"
    const val confirmTitle = "이 기기를 뺄까요?"
    const val confirmBody = "이 기기로 가는 알림을 멈추고 로그아웃시켜요. 그 기기에서 다시 로그인하면 돌아와요."
    const val confirmMacLine = "그 맥이 근무 중이어도 로그아웃돼요."
    const val confirmAction = "빼기"
    const val cancel = "취소"
    const val removedEnded = "뺐어요. 알림은 바로 멈췄고, 그 기기는 길어도 1시간 안에 로그아웃돼요."
    const val removedAlready = "목록에서 지웠어요. 그 기기가 아직 로그인돼 있었다면 다음에 앱을 열 때 로그아웃돼요."
    const val removedOnNextOpen = "뺐어요. 알림은 바로 멈췄고, 그 기기는 앱을 다시 열 때 로그아웃돼요."
    const val notFound = "이미 빠진 기기예요. 목록을 새로 불러왔어요."
    const val removeFailed = "기기를 빼지 못했어요. 잠시 뒤 다시 해 주세요."
    const val loadFailed = "기기 목록을 불러오지 못했어요."
    const val empty = "로그인한 기기가 없어요."
}

@Serializable
data class MyDevicesRequest(@SerialName("p_installation_id") val installationId: String)

@Serializable
data class DeviceRemoveRequest(@SerialName("p_device_id") val deviceId: String, @SerialName("p_installation_id") val installationId: String)

/** null 칸은 키가 빠진다(SwiftJson) — 서버는 세 값을 모두 덮어쓰고 보내지 않은 칸은 null 로 둔다(계약). */
@Serializable
data class DeviceDescribeRequest(
    @SerialName("p_installation_id") val installationId: String,
    @SerialName("p_device_name") val deviceName: String?,
    @SerialName("p_device_model") val deviceModel: String?,
    @SerialName("p_os_version") val osVersion: String?,
)

@Serializable
data class MyDevicesResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("devices") val devices: List<SignedInDeviceRow>? = null,
)

@Serializable
data class SignedInDeviceRow(
    @SerialName("device_id") val deviceId: String? = null,
    @SerialName("platform") val platform: String? = null,
    @SerialName("device_name") val deviceName: String? = null,
    @SerialName("device_model") val deviceModel: String? = null,
    @SerialName("os_version") val osVersion: String? = null,
    @SerialName("app_version") val appVersion: String? = null,
    @SerialName("app_build") val appBuild: Long? = null,
    @SerialName("last_seen_at") val lastSeenAt: String? = null,
    @SerialName("registered_at") val registeredAt: String? = null,
    @SerialName("is_current") val isCurrent: Boolean? = null,
    @SerialName("push_on") val pushOn: Boolean? = null,
    @SerialName("login") val login: String? = null,
)

@Serializable
data class DeviceRemoveResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("device_id") val deviceId: String? = null,
    @SerialName("push_stopped") val pushStopped: Boolean? = null,
    @SerialName("sign_out") val signOut: String? = null,
)

@Serializable
data class DeviceDescribeResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("device_name") val deviceName: String? = null,
    @SerialName("device_model") val deviceModel: String? = null,
    @SerialName("os_version") val osVersion: String? = null,
)
