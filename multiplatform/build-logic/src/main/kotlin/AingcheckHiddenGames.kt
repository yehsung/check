// 숨겨 둔 두 게임(박치기 축구 · 혼자 하는 탱크)을 내는 앱에 안 싣는다 — 그림 몫. 코드 몫은 R8 이 지운다(androidApp/proguard-rules.pro).
//
// 출시 스크립트가 `-Paingcheck.leaveOutHiddenGames=true` 를 줄 때만 빠진다(기본 꺼짐 — 개발 빌드 · 시험은 그대로 싣는다).
// 탱크 칸 그림(hub-tank.webp)은 1:1 탱크가 쓰므로 여기 없다.

import org.gradle.api.Project
import org.gradle.api.provider.Provider

fun Project.aingcheckLeavesOutHiddenGames(): Provider<Boolean> =
    providers.gradleProperty("aingcheck.leaveOutHiddenGames").map { it.trim() == "true" }.orElse(false)

object AingcheckHiddenGames {
    /** 두 게임만 쓰는 그림 파일 이름(꾸러미 files/art/ 아래). */
    val artFiles: List<String> = listOf("hub-bump_soccer.webp")
}
