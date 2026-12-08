// 원본: 없음 — 〔판 14 · A45 · #d_hcXXBBWI5Dn7 · 운영 #d_z4QSuTzlzLFN〕 '로그인한 기기' RPC 셋. 계약: A45-signed-in-devices-contract.md(12-08).
// 머리글 · 로그인 토큰은 다른 RPC 와 같다. 되돌린 서버는 PGRST202(함수 없음) → 부르는 쪽이 메뉴를 숨긴다.
// 기기 이름은 사람이 정한 글이다 — 로그 금지.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.DeviceDescribeOutcome
import com.yehsung.aingcheck.core.wire.models.DeviceDescribeRequest
import com.yehsung.aingcheck.core.wire.models.DeviceDescribeResponse
import com.yehsung.aingcheck.core.wire.models.DeviceDescription
import com.yehsung.aingcheck.core.wire.models.DeviceRemoveOutcome
import com.yehsung.aingcheck.core.wire.models.DeviceRemoveRequest
import com.yehsung.aingcheck.core.wire.models.DeviceRemoveResponse
import com.yehsung.aingcheck.core.wire.models.MyDevicesOutcome
import com.yehsung.aingcheck.core.wire.models.MyDevicesRequest
import com.yehsung.aingcheck.core.wire.models.MyDevicesResponse
import com.yehsung.aingcheck.core.wire.models.SignedInDeviceWire

/** 내 기기 목록(이 기기 설치 id 를 꼭 보낸다 — '이 기기' 판정). */
suspend fun SupabaseWorkService.fetchMyDevices(accessToken: String, installationID: String): MyDevicesOutcome {
    val body = encode(MyDevicesRequest.serializer(), MyDevicesRequest(installationID))
    val data = send(SignedInDeviceWire.myDevicesPath, "POST", emptyList(), body, accessToken, null)
    return SignedInDeviceWire.devices(decode(MyDevicesResponse.serializer(), data))
}

/** 다른 기기 하나를 원격으로 뺀다(알림 등록을 지우고 그 기기의 로그인 세션을 끊는다). 이 기기는 서버가 `is_current` 로 거절한다. */
suspend fun SupabaseWorkService.removeDevice(accessToken: String, deviceID: String, installationID: String): DeviceRemoveOutcome {
    val body = encode(DeviceRemoveRequest.serializer(), DeviceRemoveRequest(deviceID, installationID))
    val data = send(SignedInDeviceWire.removePath, "POST", emptyList(), body, accessToken, null)
    return SignedInDeviceWire.remove(decode(DeviceRemoveResponse.serializer(), data))
}

/** 이 기기의 이름 · 모델 · 운영체제 판을 적는다(등록 `ok` 뒤). 세 값 모두 덮어쓴다. */
suspend fun SupabaseWorkService.describeDevice(accessToken: String, installationID: String, description: DeviceDescription): DeviceDescribeOutcome {
    val body = encode(
        DeviceDescribeRequest.serializer(),
        DeviceDescribeRequest(installationID, description.name, description.model, description.osVersion),
    )
    val data = send(SignedInDeviceWire.describePath, "POST", emptyList(), body, accessToken, null)
    return SignedInDeviceWire.describe(decode(DeviceDescribeResponse.serializer(), data))
}
