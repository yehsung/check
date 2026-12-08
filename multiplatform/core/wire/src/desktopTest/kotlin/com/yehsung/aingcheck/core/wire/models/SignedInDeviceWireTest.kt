// 원본: 없음 — 〔판 14 · A45〕 '로그인한 기기' 와이어 · 판정(계약 A45-signed-in-devices-contract.md 12-08 의 응답 꼴 그대로).
// 계약 앱 몫 5: 새 응답 셋은 키 집합까지 박는다(모양만 재는 시험이 결과를 놓치지 않게 — 값도 함께 본다).
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SignedInDeviceWireTest {
    private fun devices(json: String) = SignedInDeviceWire.devices(SwiftJson.decode(MyDevicesResponse.serializer(), json))
    private fun remove(json: String) = SignedInDeviceWire.remove(SwiftJson.decode(DeviceRemoveResponse.serializer(), json))
    private fun describe(json: String) = SignedInDeviceWire.describe(SwiftJson.decode(DeviceDescribeResponse.serializer(), json))
    private fun keys(json: String): Set<String> = (SwiftJson.parse(json) as JsonObject).keys

    /** 계약 예(시험 DB 실제 응답 꼴) — 이 기기 아이폰 · 이름 없는 맥. 모르는 칸은 버린다. */
    private val contractExample = """{"status":"ok","devices":[
      {"device_id":"b2738650-0000-4000-8000-000000000001","platform":"ios","device_name":"iPhone","device_model":"iPhone15,2","os_version":"18.2",
       "app_version":"1.0.25","app_build":40,"last_seen_at":"2026-12-07T16:27:16.750051+00:00","registered_at":"2026-12-07T16:27:16.750051+00:00",
       "is_current":true,"push_on":true,"login":"active","new_column":1},
      {"device_id":"328eabae-0000-4000-8000-000000000002","platform":"macos","device_name":null,"device_model":null,"os_version":null,
       "app_version":"0.4.6","app_build":150,"last_seen_at":"2026-12-07T13:27:16Z","registered_at":"2026-12-01T00:00:00Z","is_current":false,"push_on":false,"login":"ended"}]}"""

    @Test
    fun myDevicesFollowsTheContract() {
        val ok = assertIs<MyDevicesOutcome.Ok>(devices(contractExample)).devices
        assertEquals(2, ok.size)
        val phone = ok[0]
        assertEquals("b2738650-0000-4000-8000-000000000001", phone.deviceID)
        assertEquals(DevicePlatform.Ios, phone.platform)
        assertEquals("iPhone", phone.name)
        assertEquals("iPhone15,2", phone.model)
        assertEquals("18.2", phone.osVersion)
        assertEquals("1.0.25", phone.appVersion)
        assertTrue(phone.isCurrent)
        assertTrue(phone.pushOn)
        assertEquals(DeviceLogin.Active, phone.login)
        assertEquals(1796660836.750051, phone.lastSeenAt!!.timeIntervalSince1970, 0.001)
        val mac = ok[1]
        assertEquals(DevicePlatform.Macos, mac.platform)
        assertNull(mac.name)
        assertNull(mac.model)
        assertFalse(mac.isCurrent)
        assertEquals(DeviceLogin.Ended, mac.login)
    }

    /** 키 집합(계약 열둘 — 설치 id · 세션 id · 토큰 칸이 늘면 시험이 안다). 요청 본문 셋의 키도 박는다. */
    @Test
    fun keySetsArePinned() {
        val row = SignedInDeviceRow.serializer().descriptor
        assertEquals(
            setOf(
                "device_id", "platform", "device_name", "device_model", "os_version", "app_version", "app_build",
                "last_seen_at", "registered_at", "is_current", "push_on", "login",
            ),
            (0 until row.elementsCount).map(row::getElementName).toSet(),
        )
        val removeKeys = DeviceRemoveResponse.serializer().descriptor.let { d -> (0 until d.elementsCount).map(d::getElementName).toSet() }
        assertEquals(setOf("status", "device_id", "push_stopped", "sign_out"), removeKeys)
        val describeKeys = DeviceDescribeResponse.serializer().descriptor.let { d -> (0 until d.elementsCount).map(d::getElementName).toSet() }
        assertEquals(setOf("status", "device_name", "device_model", "os_version"), describeKeys)
        val register = RegisterDeviceResponse.serializer().descriptor.let { d -> (0 until d.elementsCount).map(d::getElementName).toSet() }
        assertEquals(setOf("status", "device_id", "push_prefs", "reason"), register, "등록 응답은 reason 하나만 늘었다")

        val id = "11111111-2222-4333-8444-555555555555"
        assertEquals(setOf("p_installation_id"), keys(SwiftJson.encode(MyDevicesRequest.serializer(), MyDevicesRequest(id))))
        assertEquals(setOf("p_device_id", "p_installation_id"), keys(SwiftJson.encode(DeviceRemoveRequest.serializer(), DeviceRemoveRequest("d", id))))
        assertEquals(
            setOf("p_installation_id", "p_device_name", "p_device_model", "p_os_version"),
            keys(SwiftJson.encode(DeviceDescribeRequest.serializer(), DeviceDescribeRequest(id, "a", "b", "c"))),
        )
        assertEquals(
            setOf("p_installation_id", "p_device_model"),
            keys(SwiftJson.encode(DeviceDescribeRequest.serializer(), DeviceDescribeRequest(id, null, "b", null))),
            "못 얻은 칸은 키째 빠진다(서버 기본값 null)",
        )
        // 등록 거절의 까닭이 읽힌다.
        assertEquals(
            "device_removed",
            SwiftJson.decode(RegisterDeviceResponse.serializer(), """{"status":"unauthorized","reason":"device_removed"}""").reason,
        )
    }

    /** 모르는 값은 접는다: 종류 → '기기' · 로그인 → unknown · sign_out → on_next_open. device_id 없는 줄은 버린다. */
    @Test
    fun unknownValuesFold() {
        val ok = assertIs<MyDevicesOutcome.Ok>(
            devices(
                """{"status":"ok","devices":[{"device_id":"x","platform":"visionos","login":"weird"},{"device_id":"  ","platform":"ios"},
                {"platform":"android"},{"device_id":"y","platform":"ANDROID"}]}""",
            ),
        ).devices
        assertEquals(listOf("x", "y"), ok.map { it.deviceID })
        assertEquals(DevicePlatform.Other, ok[0].platform)
        assertEquals(DeviceLogin.Unknown, ok[0].login)
        assertFalse(ok[0].isCurrent)
        assertFalse(ok[0].pushOn)
        assertEquals(DevicePlatform.Android, ok[1].platform, "대소문자를 가리지 않는다")
        val spaced = assertIs<MyDevicesOutcome.Ok>(devices("""{"status":"ok","devices":[{"device_id":"z","platform":"ios","device_name":"\u00A0 아이폰 \u3000"}]}""")).devices
        assertEquals("아이폰", spaced.single().name, "받은 이름도 같은 표로 걷는다")
        assertEquals(MyDevicesOutcome.SessionEnded, devices("""{"status":"session_ended"}"""))
        assertEquals(MyDevicesOutcome.Unauthorized, devices("""{"status":"unauthorized"}"""))
        assertEquals(MyDevicesOutcome.Ok(emptyList()), devices("""{"status":"ok","devices":[]}"""))
        assertIs<MyDevicesOutcome.Unknown>(devices("""{"status":"later"}"""))

        assertEquals(DeviceRemoveOutcome.Ok(DeviceSignOut.Ended), remove("""{"status":"ok","device_id":"x","push_stopped":true,"sign_out":"ended"}"""))
        assertEquals(DeviceRemoveOutcome.Ok(DeviceSignOut.Already), remove("""{"status":"ok","sign_out":"already"}"""))
        assertEquals(DeviceRemoveOutcome.Ok(DeviceSignOut.OnNextOpen), remove("""{"status":"ok","sign_out":"on_next_open"}"""))
        assertEquals(DeviceRemoveOutcome.Ok(DeviceSignOut.OnNextOpen), remove("""{"status":"ok","sign_out":"brand_new"}"""), "모르는 값 = on_next_open")
        assertEquals(DeviceRemoveOutcome.Ok(DeviceSignOut.OnNextOpen), remove("""{"status":"ok"}"""))
        assertEquals(DeviceRemoveOutcome.IsCurrent, remove("""{"status":"is_current","device_id":"x"}"""))
        assertEquals(DeviceRemoveOutcome.NotFound, remove("""{"status":"not_found"}"""))
        assertEquals(DeviceRemoveOutcome.Invalid, remove("""{"status":"invalid"}"""))
        assertEquals(DeviceRemoveOutcome.SessionEnded, remove("""{"status":"session_ended"}"""))
        assertEquals(DeviceRemoveOutcome.Unauthorized, remove("""{"status":"unauthorized"}"""))

        assertEquals(DeviceDescribeOutcome.Ok, describe("""{"status":"ok","device_name":"a","device_model":null,"os_version":"15"}"""))
        assertEquals(DeviceDescribeOutcome.NotFound, describe("""{"status":"not_found"}"""))
        assertEquals(DeviceDescribeOutcome.Invalid, describe("""{"status":"invalid"}"""))
        assertEquals(DeviceDescribeOutcome.SessionEnded, describe("""{"status":"session_ended"}"""))
    }

    private fun device(
        platform: DevicePlatform = DevicePlatform.Android,
        name: String? = null,
        model: String? = null,
        app: String? = null,
        seen: SwiftDate? = null,
        current: Boolean = false,
        push: Boolean = false,
        login: DeviceLogin = DeviceLogin.Active,
        id: String = "d",
    ) = SignedInDevice(id, platform, name, model, null, app, seen, current, push, login)

    /** 이름이 없으면 종류 이름(앱도 짓지 않는다) · 모델이 iPad 로 시작하면 아이패드. */
    @Test
    fun titleFallsBackToKindName() {
        assertEquals("예성의 갤럭시", SignedInDeviceRules.title(device(name = "예성의 갤럭시")))
        assertEquals("아이폰", SignedInDeviceRules.title(device(DevicePlatform.Ios, model = "iPhone15,2")))
        assertEquals("아이패드", SignedInDeviceRules.title(device(DevicePlatform.Ios, model = "iPad13,4")))
        assertEquals("안드로이드 폰", SignedInDeviceRules.title(device(DevicePlatform.Android)))
        assertEquals("맥", SignedInDeviceRules.title(device(DevicePlatform.Macos)))
        assertEquals("윈도우 PC", SignedInDeviceRules.title(device(DevicePlatform.Windows)))
        assertEquals("기기", SignedInDeviceRules.title(device(DevicePlatform.Other)))
    }

    /** 한 줄 설명(빈 칸 빼기) · 표시 차례(이 기기 · 알림 받음 · 로그아웃됨) · 이 기기가 맨 앞. */
    @Test
    fun detailBadgesAndOrder() {
        val now = SwiftDate(2_000_000_000.0)
        val seen = device(model = "SM-S918N", app = "1.0.0", seen = SwiftDate(2_000_000_000.0 - 3 * 3600 - 5))
        assertEquals("SM-S918N · 앱 1.0.0", SignedInDeviceRules.detail(seen))
        assertEquals("마지막 접속 3시간 전", SignedInDeviceRules.lastSeen(seen, now))
        assertEquals("앱 0.4.6", SignedInDeviceRules.detail(device(app = "0.4.6")))
        assertEquals("", SignedInDeviceRules.detail(device()))
        assertNull(SignedInDeviceRules.lastSeen(device(), now))
        assertEquals(listOf("이 기기", "알림 받음"), SignedInDeviceRules.badges(device(current = true, push = true)))
        assertEquals(listOf("로그아웃됨"), SignedInDeviceRules.badges(device(login = DeviceLogin.Ended)))
        assertEquals(emptyList(), SignedInDeviceRules.badges(device(login = DeviceLogin.Unknown)))
        val list = listOf(device(id = "a"), device(id = "b", current = true), device(id = "c"))
        assertEquals(listOf("b", "a", "c"), SignedInDeviceRules.ordered(list).map { it.deviceID })
    }

    /** 확인 글: 맥이면 한 줄 더. 빼기 안내 셋. */
    @Test
    fun confirmAndRemovedTexts() {
        assertEquals(
            "이 기기로 가는 알림을 멈추고 로그아웃시켜요. 그 기기에서 다시 로그인하면 돌아와요.",
            SignedInDeviceRules.confirmMessage(device(DevicePlatform.Ios)),
        )
        assertEquals(
            "이 기기로 가는 알림을 멈추고 로그아웃시켜요. 그 기기에서 다시 로그인하면 돌아와요.\n그 맥이 근무 중이어도 로그아웃돼요.",
            SignedInDeviceRules.confirmMessage(device(DevicePlatform.Macos)),
        )
        assertEquals("뺐어요. 알림은 바로 멈췄고, 그 기기는 길어도 1시간 안에 로그아웃돼요.", SignedInDeviceRules.removedMessage(DeviceSignOut.Ended))
        assertEquals(
            "목록에서 지웠어요. 그 기기가 아직 로그인돼 있었다면 다음에 앱을 열 때 로그아웃돼요.",
            SignedInDeviceRules.removedMessage(DeviceSignOut.Already),
        )
        assertEquals("뺐어요. 알림은 바로 멈췄고, 그 기기는 앱을 다시 열 때 로그아웃돼요.", SignedInDeviceRules.removedMessage(DeviceSignOut.OnNextOpen))
    }

    /** 보낼 값 다듬기: 제어 글자 → 빈칸 · 앞뒤 걷기 · 상한은 코드포인트로(이모지 하나 = 1) · 비면 null. 지어내지 않는다. */
    @Test
    fun sanitizedKeepsOsValuesWithinServerRules() {
        assertEquals("내 폰", SignedInDeviceRules.sanitized("  내\t폰\n", 64))
        // 앞뒤 빈칸은 Swift `.whitespacesAndNewlines` 처럼(WireScalars 표) 걷는다 — 줄 바꿈 없는 빈칸(U+00A0) · 한글 빈칸(U+3000)도.
        assertEquals("내 폰", SignedInDeviceRules.sanitized("\u00A0내 폰\u3000", 64))
        assertNull(SignedInDeviceRules.sanitized("   \n", 64))
        assertNull(SignedInDeviceRules.sanitized(null, 64))
        val emoji = "😀".repeat(70)
        assertEquals("😀".repeat(64), SignedInDeviceRules.sanitized(emoji, 64), "코드포인트 64개")
        assertEquals("a".repeat(32), SignedInDeviceRules.sanitized("a".repeat(40), 32))
        assertEquals(
            DeviceDescription("갤럭시", "SM-S918N", "15"),
            SignedInDeviceRules.sanitized(DeviceDescription(" 갤럭시 ", "SM-S918N", "15")),
        )
    }
}
