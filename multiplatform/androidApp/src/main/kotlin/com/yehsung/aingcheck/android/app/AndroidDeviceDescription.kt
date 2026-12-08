// 원본: 없음 — 〔판 14 · A45 · 운영 #d_z4QSuTzlzLFN "기기 이름은 기기에 설정된 이름 그대로"〕 계약 앱 몫 2(안드로이드 몫).
// 이름 `Settings.Global.DEVICE_NAME`(API 25+ · 비면 null) · 모델 `Build.MODEL` · 판 `Build.VERSION.RELEASE`. 못 얻으면 null — 지어내지 않는다.
// 기기 이름은 사람이 정한 글이다(사람 이름이 들어갈 수 있다) — 로그 금지.
package com.yehsung.aingcheck.android.app

import android.content.Context
import android.os.Build
import android.provider.Settings
import com.yehsung.aingcheck.core.wire.models.DeviceDescription

object AndroidDeviceDescription {
    fun read(context: Context): DeviceDescription = DeviceDescription(
        name = runCatching { Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME) }.getOrNull()?.trim()?.ifEmpty { null },
        model = Build.MODEL?.trim()?.ifEmpty { null },
        osVersion = Build.VERSION.RELEASE?.trim()?.ifEmpty { null },
    )
}
