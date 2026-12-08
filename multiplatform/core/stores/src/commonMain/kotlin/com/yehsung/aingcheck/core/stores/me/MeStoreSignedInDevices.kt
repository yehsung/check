// 원본: 없음 — 〔판 14 · A45 · 대표 #d_hcXXBBWI5Dn7 '지금 하기' · 운영 #d_z4QSuTzlzLFN(12-08 07:44)〕 설정 > '로그인한 기기'(안드로이드가 먼저).
// 계약: .claude/feature-survey-1206/server/A45-signed-in-devices-contract.md '앱 몫'. 아이폰 · 맥은 android-v14-a45-done.md 를 따른다.
//
//  ① 설정을 열 때 · 기기 화면을 열 때 my_devices(이 기기 설치 id) 한 번. 받은 적이 없으면(null) 설정 메뉴를 숨긴다 — 되돌린 서버(404 · PGRST202)도 숨김.
//  ② 다른 기기만 뺀다(이 기기 줄은 화면이 '로그아웃'을 단다 — 지금 로그아웃 흐름). 빼면 안내 한 줄 · 목록 다시 읽기.
//  ③ 서버가 이 기기의 로그인이 끝났다고 하면(session_ended) 보통 로그아웃 길로 끝낸다(SessionStore.endSessionByServer — 계약 앱 몫 4).
// 기기 이름은 사람이 정한 글이다 — 로그 · print 금지.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMyDevices
import com.yehsung.aingcheck.core.net.removeDevice
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.DeviceRemoveOutcome
import com.yehsung.aingcheck.core.wire.models.MyDevicesOutcome
import com.yehsung.aingcheck.core.wire.models.SignedInDevice
import com.yehsung.aingcheck.core.wire.models.SignedInDeviceRules
import com.yehsung.aingcheck.core.wire.models.SignedInDeviceText

/** 빼기 결과 한 줄 — [isError] 면 실패 색. */
data class SignedInDevicesNotice(val text: String, val isError: Boolean)

/** 설정에 '로그인한 기기' 줄을 보이는가 — 목록을 한 번이라도 받았고 서버에 함수가 있을 때만. */
val MeStore.showsSignedInDevicesMenu: Boolean get() = !signedInDevicesMissing && signedInDevices != null

/** 설정 줄 오른쪽 개수("N대") — 모르면 null. */
val MeStore.signedInDeviceCountText: String? get() = signedInDevices?.size?.let(SignedInDeviceText::menuCount)

/** 화면에 그릴 차례(이 기기가 맨 앞). */
val MeStore.orderedSignedInDevices: List<SignedInDevice> get() = SignedInDeviceRules.ordered(signedInDevices.orEmpty())

fun MeStore.signedInDevicesDidAppear() {
    if (!context.sessionStore.isSignedIn) return
    launch { loadSignedInDevices() }
}

fun MeStore.signedInDevicesDidDisappear() {
    signedInDevicesNotice = null
}

/** [빼기] 확인 뒤(화면이 확인 대화상자를 띄운 다음) 부른다. 빼는 중이면 무시. */
fun MeStore.removeSignedInDevice(deviceID: String) {
    if (signedInDeviceRemoving != null || !context.sessionStore.isSignedIn) return
    launch { performRemoveSignedInDevice(deviceID) }
}

/** my_devices 한 번. 늦게 온 옛 응답이 새 목록을 덮지 않게 차례 번호를 쓴다. 실패면 서 있던 목록을 둔다. */
suspend fun MeStore.loadSignedInDevices() {
    val session = context.sessionStore
    if (!session.isSignedIn) return
    // 설치 id 를 확인 못 하면 부르지 않는다(지어낸 id 로 '이 기기'를 가리지 않는다 — 등록과 같은 규칙).
    val installationID = session.currentInstallationID() ?: run {
        signedInDevicesLoadFailed = true
        return
    }
    val generation = context.generation
    val service = context.service
    val serial = nextSerial("signedInDevices")
    signedInDevicesLoading = true
    try {
        val outcome = try {
            context.withSessionRetry { s -> service.fetchMyDevices(s.accessToken, installationID) }
        } catch (e: Throwable) {
            if (generation != context.generation || !isCurrent("signedInDevices", serial)) return
            if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
            if (isMissingDeviceRpc(e)) {
                signedInDevicesMissing = true
                signedInDevices = null
            } else {
                signedInDevicesLoadFailed = true
            }
            return
        }
        if (generation != context.generation || !isCurrent("signedInDevices", serial)) return
        when (outcome) {
            is MyDevicesOutcome.Ok -> {
                signedInDevicesMissing = false
                signedInDevicesLoadFailed = false
                if (signedInDevices != outcome.devices) signedInDevices = outcome.devices
            }
            MyDevicesOutcome.SessionEnded -> session.endSessionByServer(removedElsewhere = false, expectedGeneration = generation)
            MyDevicesOutcome.Unauthorized, is MyDevicesOutcome.Unknown -> signedInDevicesLoadFailed = true
        }
    } finally {
        if (generation == context.generation && isCurrent("signedInDevices", serial)) signedInDevicesLoading = false
    }
}

private suspend fun MeStore.performRemoveSignedInDevice(deviceID: String) {
    val session = context.sessionStore
    val installationID = session.currentInstallationID() ?: run {
        signedInDevicesNotice = SignedInDevicesNotice(SignedInDeviceText.removeFailed, isError = true)
        return
    }
    val generation = context.generation
    val service = context.service
    signedInDeviceRemoving = deviceID
    signedInDevicesNotice = null
    var reload = false
    try {
        val outcome = try {
            context.withSessionRetry { s -> service.removeDevice(s.accessToken, deviceID, installationID) }
        } catch (e: Throwable) {
            if (generation != context.generation) return
            if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
            if (isMissingDeviceRpc(e)) {
                // 되돌린 서버 — 메뉴째 숨긴다(화면은 빈 자리에 머물지 않게 목록을 비운다).
                signedInDevicesMissing = true
                signedInDevices = null
            } else {
                signedInDevicesNotice = SignedInDevicesNotice(SignedInDeviceText.removeFailed, isError = true)
            }
            return
        }
        if (generation != context.generation) return
        when (outcome) {
            is DeviceRemoveOutcome.Ok -> {
                // 서버 순서를 기다리지 않고 그 줄을 바로 걷는다(같은 로그인의 옛 줄은 다시 읽기로 함께 사라진다).
                nextSerial("signedInDevices")
                signedInDevices = signedInDevices?.filterNot { it.deviceID == deviceID }
                signedInDevicesNotice = SignedInDevicesNotice(SignedInDeviceRules.removedMessage(outcome.signOut), isError = false)
                reload = true
            }
            DeviceRemoveOutcome.NotFound -> {
                signedInDevicesNotice = SignedInDevicesNotice(SignedInDeviceText.notFound, isError = false)
                reload = true
            }
            // 이 기기 줄이었다 — 서버는 아무것도 안 했다. 화면은 이 기기 줄에 '로그아웃'만 달므로 여기 오면 목록이 낡은 것이다.
            DeviceRemoveOutcome.IsCurrent -> reload = true
            DeviceRemoveOutcome.SessionEnded -> {
                session.endSessionByServer(removedElsewhere = false, expectedGeneration = generation)
                return
            }
            DeviceRemoveOutcome.Invalid, DeviceRemoveOutcome.Unauthorized, is DeviceRemoveOutcome.Unknown ->
                signedInDevicesNotice = SignedInDevicesNotice(SignedInDeviceText.removeFailed, isError = true)
        }
    } finally {
        if (generation == context.generation) signedInDeviceRemoving = null
    }
    if (reload) loadSignedInDevices()
}

/** "이 서버에는 그 함수가 없다"(되돌림) — 404 · PGRST202. */
private fun isMissingDeviceRpc(e: Throwable): Boolean = when (e) {
    SupabaseWorkServiceError.DatabaseSchemaMissing -> true
    is SupabaseWorkServiceError.InvalidResponse -> e.statusCode == 404
    else -> false
}
