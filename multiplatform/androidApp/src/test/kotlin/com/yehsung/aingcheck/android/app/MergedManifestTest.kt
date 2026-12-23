// W1-g 완료 기준 ②⑥ · §8-12(E-U16 launchMode): **병합 매니페스트**를 읽어 단언한다(라이브러리가 더한 것까지 본다).
// 자리: 앱 APK 에 들어가는 debug 병합 매니페스트(processDebugMainManifest 출력 — 호스트 시험 매니페스트의 입력이라 시험 전에 늘 있다).
// 호스트 시험용 매니페스트(test_config.properties 의 android_merged_manifest)는 쓰지 않는다: androidx.test·Roborazzi 가 시험 전용
// Activity·REORDER_TASKS 를 더해 앱의 실제 모양이 아니다(실측). 자리를 못 찾으면 빨강이다(건너뛰지 않는다).
package com.yehsung.aingcheck.android.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import java.util.Properties
import javax.xml.parsers.DocumentBuilderFactory

class MergedManifestTest {
    private val ns = "http://schemas.android.com/apk/res/android"

    private val manifest: Element by lazy {
        // 시험 작업의 작업 디렉터리 = 모듈 디렉터리(Gradle 기본). 기준선으로 같은 자리의 호스트 시험 매니페스트도 있어야 한다.
        val props = Properties().apply {
            val stream = MergedManifestTest::class.java.classLoader!!.getResourceAsStream("com/android/tools/test_config.properties")
            assertNotNull("test_config.properties 가 없다 — isIncludeAndroidResources 가 꺼졌다", stream)
            stream!!.use { load(it) }
        }
        assertTrue(File(props.getProperty("android_merged_manifest")).isFile)
        val file = File(APP_MERGED_MANIFEST)
        assertTrue("앱 병합 매니페스트가 없다: ${file.absolutePath}", file.isFile)
        DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }.newDocumentBuilder().parse(file).documentElement
    }

    private companion object {
        const val APP_MERGED_MANIFEST = "build/intermediates/merged_manifest/debug/processDebugMainManifest/AndroidManifest.xml"
    }

    private fun Element.children(tag: String): List<Element> {
        val list = getElementsByTagName(tag)
        return (0 until list.length).map { list.item(it) as Element }
    }

    private fun Element.a(name: String): String? = getAttributeNS(ns, name).takeIf { hasAttributeNS(ns, name) }

    private val application get() = manifest.children("application").single()

    private fun component(tag: String, name: String): Element =
        application.children(tag).firstOrNull { it.a("name") == name } ?: throw AssertionError("$tag $name 이 병합 매니페스트에 없다")

    @Test
    fun permissionsAreExactlyTheAllowList() {
        val permissions = manifest.children("uses-permission").mapNotNull { it.a("name") }.toSet()
        assertEquals(
            "권한 허용 목록(E§9.8)과 다르다",
            setOf(
                "android.permission.INTERNET",
                "android.permission.ACCESS_NETWORK_STATE",
                "android.permission.POST_NOTIFICATIONS",
                "android.permission.VIBRATE",
                "android.permission.WAKE_LOCK",
                "com.google.android.c2dm.permission.RECEIVE",
                "android.permission.RECEIVE_BOOT_COMPLETED",
                "com.yehsung.aingcheck.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
                // 11-27 계정 삭제 다시 확인 전 기기 잠금 확인(BiometricPrompt · API 30+ — 대표 #d_HTFKRoLs8AMI).
                "android.permission.USE_BIOMETRIC",
                // 〔판 16 · 12-18 18번 · #d_wbAexUbwOfSJ〕 초대 링크로 처음 깐 사람의 초대 코드(Play 설치 출처 · 정상 등급).
                "com.google.android.finsky.permission.BIND_GET_INSTALL_REFERRER_SERVICE",
            ),
            permissions,
        )
        assertFalse("광고 ID 권한이 있다", permissions.any { it.endsWith(".AD_ID") })
        assertTrue(manifest.children("uses-permission-sdk-23").isEmpty())
    }

    @Test
    fun backupIsOffAndCleartextIsOff() {
        assertEquals("false", application.a("allowBackup"))
        // fullBackupContent=false 는 Android 11 이하 Auto Backup 을 끈다. Android 12+ 클라우드 백업·기기 이전은 데이터 추출 규칙 파일과
        // noBackupFilesDir 가 보증한다.
        assertEquals("false", application.a("fullBackupContent"))
        // Android 12+ 규칙 파일: 클라우드 백업·기기 이전 둘 다 모든 도메인을 뺀다.
        assertEquals("@xml/data_extraction_rules", application.a("dataExtractionRules"))
        val rules = DocumentBuilderFactory.newInstance().newDocumentBuilder()
            .parse(File("src/main/res/xml/data_extraction_rules.xml")).documentElement
        val domains = setOf("root", "file", "database", "sharedpref", "external", "device_root", "device_file", "device_database", "device_sharedpref")
        for (section in listOf("cloud-backup", "device-transfer")) {
            val node = rules.children(section).single()
            assertTrue("$section 에 include 가 있다", node.children("include").isEmpty())
            assertEquals("$section 이 모든 도메인을 빼지 않는다", domains, node.children("exclude").filter { it.getAttribute("path") == "." }.map { it.getAttribute("domain") }.toSet())
        }
        assertEquals("false", application.a("usesCleartextTraffic"))
        // 네트워크 보안 설정이 평문을 다시 여는 길을 두지 않는다.
        assertEquals(null, application.a("networkSecurityConfig"))
        assertEquals("com.yehsung.aingcheck.android.app.AingApplication", application.a("name"))
    }

    @Test
    fun singleLauncherActivityIsSingleTaskWithDeepLinks() {
        val main = component("activity", "com.yehsung.aingcheck.android.shell.MainActivity")
        // E-U16: 딥링크 → 프로세스 죽음 → 런처 아이콘에서 인스턴스가 하나 더 쌓이지 않게.
        assertEquals("singleTask", main.a("launchMode"))
        // 구성 변경으로 Activity 를 다시 만들면 화면 수명이 끊긴다: 방향 답이 세로로 뒤집히고 · 끝난 판의 결과가 접히고 · 미니게임 판이 끝나고 · 화면 꺼짐 방지가 죽은 창에 남는다.
        val changes = main.a("configChanges").orEmpty().split("|").toSet()
        assertTrue("방향 · 크기 구성 변경을 직접 받아야 한다: $changes", changes.containsAll(setOf("orientation", "screenSize", "smallestScreenSize", "screenLayout")))
        assertTrue(
            "다크 모드 · 글꼴 · 화면 크기 · 언어 · 키보드 변경도 직접 받아야 한다: $changes",
            changes.containsAll(setOf("uiMode", "density", "fontScale", "fontWeightAdjustment", "locale", "layoutDirection", "keyboard", "keyboardHidden", "navigation")),
        )
        // 방향의 주인은 RummyOrientationDriver 하나다 — 매니페스트가 묶으면 런타임 값과 어긋난다.
        assertEquals(null, main.a("screenOrientation"))
        assertEquals("true", main.a("exported"))
        val filters = main.children("intent-filter")
        val actions = filters.map { f -> f.children("action").mapNotNull { it.a("name") }.toSet() }
        assertTrue(actions.any { "android.intent.action.MAIN" in it })
        // 〔판 10 · WP-13〕 VIEW 필터는 둘이다: 커스텀 스킴(aingcheck://) 하나 + 초대 링크 App Links 하나(appLinksVerifyOnlyTheInviteHost).
        val views = filters.filter { f -> f.children("action").any { it.a("name") == "android.intent.action.VIEW" } }
        assertEquals(2, views.size)
        val view = views.single { f -> f.children("data").any { it.a("scheme") == "aingcheck" } }
        assertEquals(listOf("aingcheck"), view.children("data").mapNotNull { it.a("scheme") })
        assertEquals("커스텀 스킴은 확인할 호스트가 없다", null, view.a("autoVerify"))
        assertEquals(
            setOf("android.intent.category.DEFAULT", "android.intent.category.BROWSABLE"),
            view.children("category").mapNotNull { it.a("name") }.toSet(),
        )
        // 런처 진입은 이 Activity 하나뿐이다.
        val launchers = application.children("activity").filter { act ->
            act.children("category").any { it.a("name") == "android.intent.category.LAUNCHER" }
        }.mapNotNull { it.a("name") }
        assertEquals(listOf("com.yehsung.aingcheck.android.shell.MainActivity"), launchers)
    }

    /**
     * 〔판 10 · WP-13〕 초대 링크 App Links(계약 §13 ◇38 · §9 · A-24): autoVerify · https 하나 · 호스트 둘(= AingRoute.INVITE_HOSTS, 판 16에 aing-check.com 더함 — 앱이 받는 글자와
     * 확인 파일을 올리는 호스트가 같아야 한다) · 경로 `/g/` 만. 다른 경로 꼴(path · pathPattern · pathSuffix)이나 http 가 끼면 랜딩의 다른 페이지까지 앱이 가로챈다.
     */
    @Test
    fun appLinksVerifyOnlyTheInviteHost() {
        val main = component("activity", "com.yehsung.aingcheck.android.shell.MainActivity")
        val links = main.children("intent-filter").filter { f -> f.children("data").any { it.a("scheme") == "https" } }
        assertEquals(1, links.size)
        val link = links.single()
        assertEquals("true", link.a("autoVerify"))
        assertEquals(setOf("android.intent.action.VIEW"), link.children("action").mapNotNull { it.a("name") }.toSet())
        assertEquals(
            setOf("android.intent.category.DEFAULT", "android.intent.category.BROWSABLE"),
            link.children("category").mapNotNull { it.a("name") }.toSet(),
        )
        val data = link.children("data")
        assertEquals(listOf("https"), data.mapNotNull { it.a("scheme") })
        assertEquals(com.yehsung.aingcheck.android.routing.AingRoute.INVITE_HOSTS, data.mapNotNull { it.a("host") })
        // 판 16: 새 주소를 더하고 옛 주소는 남긴다(이미 보낸 링크). www·다른 호스트는 없다.
        assertEquals(listOf("aing-check.vercel.app", "aing-check.com"), data.mapNotNull { it.a("host") })
        assertEquals(listOf(com.yehsung.aingcheck.android.routing.AingRoute.INVITE_PATH_PREFIX), data.mapNotNull { it.a("pathPrefix") })
        assertEquals(listOf("/g/"), data.mapNotNull { it.a("pathPrefix") })
        for (other in listOf("path", "pathPattern", "pathSuffix", "pathAdvancedPattern", "port", "mimeType")) {
            assertTrue("App Links 필터에 $other 가 있다", data.none { it.a(other) != null })
        }
        // 다른 어떤 필터도 https · http 를 받지 않는다(이 필터 하나만 웹 주소를 연다).
        val web = application.children("intent-filter").filter { f -> f.children("data").any { it.a("scheme") == "http" || it.a("scheme") == "https" } }
        assertEquals(1, web.size)
    }

    /**
     * 〔판 10 WP-16〕 구글·애플 로그인 복귀 `aingcheck://auth/callback` 을 MainActivity 가 받는다(브라우저가 BROWSABLE 로 부른다). 지금 `aingcheck` 스킴
     * filter(호스트 · 경로 없음)가 이미 받으므로 따로 filter 를 두지 않는다 — 그 filter 를 좁히거나(호스트를 박아) 지우면 빨강이다.
     * 판 13(WP-13)이 https 앱 링크 filter 를 더해도 이 시험은 그대로다(VIEW filter 중 하나가 맞으면 된다).
     */
    @Test
    fun socialAuthCallbackReachesMainActivity() {
        val main = component("activity", "com.yehsung.aingcheck.android.shell.MainActivity")
        val catches = main.children("intent-filter").any { f ->
            val view = f.children("action").any { it.a("name") == "android.intent.action.VIEW" }
            val categories = f.children("category").mapNotNull { it.a("name") }.toSet()
            val data = f.children("data")
            val schemes = data.mapNotNull { it.a("scheme") }.toSet()
            val hosts = data.mapNotNull { it.a("host") }.toSet()
            val paths = data.mapNotNull { it.a("path") ?: it.a("pathPrefix") }.toSet()
            view && "android.intent.category.BROWSABLE" in categories && "android.intent.category.DEFAULT" in categories &&
                "aingcheck" in schemes && (hosts.isEmpty() || "auth" in hosts) && (paths.isEmpty() || paths.any { "/callback".startsWith(it) })
        }
        assertTrue("aingcheck://auth/callback 을 받는 VIEW · BROWSABLE filter 가 없다", catches)
    }

    @Test
    fun firebaseNeverAutoInitializes() {
        val providers = application.children("provider").mapNotNull { it.a("name") }
        assertFalse("FirebaseInitProvider 가 남아 있다(자동 초기화)", "com.google.firebase.provider.FirebaseInitProvider" in providers)
        val autoInit = application.children("meta-data").firstOrNull { it.a("name") == "firebase_messaging_auto_init_enabled" }
        assertEquals("false", autoInit?.a("value"))
        val service = component("service", "com.yehsung.aingcheck.android.push.AingMessagingService")
        assertEquals("false", service.a("exported"))
        assertTrue(service.children("action").any { it.a("name") == "com.google.firebase.MESSAGING_EVENT" })
    }
    /**
     * 판 7 말풍선 바로 고르기의 [번역](검토 F1): 고르기 메뉴의 [번역]은 Compose 가 PROCESS_TEXT 앱을 **앱 안에서** 묻는 길
     * (foundation ProcessTextApi23Impl → PackageManager.queryIntentActivities(PROCESS_TEXT · text/plain, 0))로만 온다. targetSdk 30 이상은
     * 패키지 공개 범위가 그 조회 결과에서 번역 앱(Google 번역 · 파파고 등)을 지우므로, 매니페스트 꼭대기 <queries> 에 이 intent 하나를 연다.
     * 넓은 QUERY_ALL_PACKAGES 는 쓰지 않는다(권한 허용 목록 그대로 — 위 permissionsAreExactlyTheAllowList).
     */
    @Test
    fun processTextAppsAreVisibleToTheSelectionMenu() {
        val top = manifest.children("queries").filter { it.parentNode === manifest }
        val processText = top.flatMap { it.children("intent") }.filter { i ->
            i.children("action").any { it.a("name") == "android.intent.action.PROCESS_TEXT" }
        }
        assertEquals("매니페스트 꼭대기 <queries> 에 PROCESS_TEXT intent 가 하나가 아니다 — 고르기 메뉴에 [번역]이 안 뜬다", 1, processText.size)
        assertEquals(listOf("text/plain"), processText.single().children("data").mapNotNull { it.a("mimeType") })
        assertTrue("PROCESS_TEXT 말고 다른 앱 공개 범위를 열었다", top.all { q -> q.children("package").isEmpty() && q.children("provider").isEmpty() })
    }

    /**
     * 〔11-27 · 대표 #d_HTFKRoLs8AMI〕 계정 삭제 다시 확인이 저장된 로그인을 쓰지 않는 Custom Tab(Chrome 136+)을 열 수 있는지 보려면(EphemeralCustomTabs.inventory)
     * targetSdk 30+ 에서 브라우저가 보여야 한다 — 꼭대기 <queries> 에 https VIEW(BROWSABLE) · Custom Tabs 서비스 intent 둘. 패키지 이름 줄은 두지 않는다
     * (위 processTextAppsAreVisibleToTheSelectionMenu 가 package · provider 줄 0 을 잰다).
     * 없으면: Chrome 이 깔려 있어도 안 보여 늘 잠금 확인 → 일반 브라우저 길로만 간다(저장된 로그인을 쓰지 않는 창이 한 번도 안 열린다).
     */
    @Test
    fun reauthBrowsersAreVisibleWithoutPackageNames() {
        val intents = manifest.children("queries").filter { it.parentNode === manifest }.flatMap { it.children("intent") }
        val view = intents.filter { i -> i.children("action").any { it.a("name") == "android.intent.action.VIEW" } }
        assertEquals(1, view.size)
        assertEquals(listOf("android.intent.category.BROWSABLE"), view.single().children("category").mapNotNull { it.a("name") })
        assertEquals(listOf("https"), view.single().children("data").mapNotNull { it.a("scheme") })
        assertEquals(
            1,
            intents.count { i -> i.children("action").any { it.a("name") == "android.support.customtabs.action.CustomTabsService" } },
        )
        // 〔A06 둘째 판〕 + 대화 말풍선 길게 누르기 [번역]이 찾는 시스템 번역 동작(TRANSLATE — ChatTranslateIntent) 하나.
        assertEquals(1, intents.count { i -> i.children("action").any { it.a("name") == "android.intent.action.TRANSLATE" } })
        assertEquals("앱 공개 범위 intent 는 PROCESS_TEXT · https VIEW · Custom Tabs · TRANSLATE 넷뿐", 4, intents.size)
    }

    private val widgetStrings: Map<String, String> by lazy {
        val root = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File("src/main/res/values/aing_widget_strings.xml")).documentElement
        root.children("string").associate { it.getAttribute("name") to it.textContent }
    }

    /** W3-b 위젯 4종(조정자 패치 0001): kind 표의 수신자가 다 선언됐고(exported · APPWIDGET_UPDATE) 각자 제 위젯 정보 XML 을 가리킨다. */
    @Test
    fun widgetReceiversMatchTheKindTable() {
        for (kind in com.yehsung.aingcheck.android.widget.AingWidgetKind.entries) {
            val receiver = component("receiver", kind.receiverClassName)
            assertEquals("${kind.kind} 수신자가 시스템 갱신을 못 받는다", "true", receiver.a("exported"))
            assertTrue(receiver.children("action").any { it.a("name") == "android.appwidget.action.APPWIDGET_UPDATE" })
            val meta = receiver.children("meta-data").single { it.a("name") == "android.appwidget.provider" }
            assertEquals("@xml/${kind.providerInfoName}", meta.a("resource"))
            val info = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }.newDocumentBuilder()
                .parse(File("src/main/res/xml/${kind.providerInfoName}.xml")).documentElement
            assertEquals("appwidget-provider", info.tagName)
            assertEquals("@layout/glance_default_loading_layout", info.a("initialLayout"))
            assertEquals("0", info.a("updatePeriodMillis"))
            // 갤러리 글자 = kind 표 글자(= iOS 원문 — AingWidgetKindTest).
            val key = kind.providerInfoName
            assertEquals(kind.galleryName, widgetStrings["${key}_name"])
            assertEquals(kind.galleryDescription, widgetStrings["${key}_description"])
            assertEquals("@string/${key}_description", info.a("description"))
            assertEquals("@string/${key}_name", receiver.a("label"))
        }
        val widgetReceivers = application.children("receiver").filter { r -> r.children("meta-data").any { it.a("name") == "android.appwidget.provider" } }
        assertEquals("위젯 수신자는 넷뿐이다", 4, widgetReceivers.size)
    }
}
