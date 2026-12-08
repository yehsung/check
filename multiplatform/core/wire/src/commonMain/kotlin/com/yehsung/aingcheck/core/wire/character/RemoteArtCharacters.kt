// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 안드로이드가 먼저(아이폰 · 맥이 같은 값을 옮긴다 — android-v14-a13-done.md).
// 계약: .claude/feature-survey-1206/server/A13-snowman-winter-event-contract.md '★ 12-08 대표 결정' · '지금 앱 몫' 1~6 · '그림' 절 · '앱 몫' 1번.
// 대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기".
package com.yehsung.aingcheck.core.wire.character

/**
 * **원격 그림 캐릭터** — 번들에 그림을 굽지 않고 운영 Storage(공개 버킷 `game-art`)의 `<folder>/{neutral,negative}.png` 를 받아 그린다.
 * 대표가 다듬을 그림이라 앱에 굽지 않는다(기억 assets-users-iterate-must-not-be-baked-in). 받기 전 · 404 · 실패면 아잉 기본 초상이다(빈 그림 · 이니셜 금지).
 *
 * 이 목록은 "**이 빌드에 그 캐릭터를 그리는 코드(받기 · 대체 초상)가 들어 있다**"는 선언이다 — 상점 능력 번호의 '그릴 수 있다'(번들 실재 목록 ∪ 이 목록)에
 * 캐시 · 망 상태와 상관없이 늘 들어간다(캐시 유무로 넣었다 뺐다 하면 번호가 12 ↔ 13 으로 흔들려 가진 사람의 칸이 사라졌다 나타난다).
 *
 * ★ 이 목록은 **고르기 · 상점 자리표시에 칸을 세우지 않는다**(앱 혼자 눈사람 칸 금지 — 칸은 서버가 실어 줄 때만). 그래서 `MeCharacterCards.knownIDs`
 *   (서버를 읽기 전 자리표시 · 고르기 목록의 재료)에는 넣지 않고, 이름 · 착용값 접기 · 남의 착용 그리기에만 쓴다.
 */
object RemoteArtCharacters {
    /** [id] = 서버 캐릭터 id · [displayName] = 카드 이름 · [storageFolder] = `game-art/<folder>/`(앱 캐시 자리 `check.game-art/<folder>`). */
    data class Entry(val id: String, val displayName: String, val storageFolder: String)

    /** 눈사람 아잉이(A13 — 능력 번호 13 · 얻는 길은 행사를 정할 때). */
    val snowman: Entry = Entry(id = "aing_snowman", displayName = "눈사람 아잉이", storageFolder = "snowman")

    /** 이 빌드가 그리는 원격 그림 캐릭터 전부(순서 = 표시 순서). */
    val all: List<Entry> = listOf(snowman)

    val ids: List<String> = all.map { it.id }

    /** 정확히 그 id 만(공백 · 대소문자를 봐주지 않는다 — 서버 값은 정확히 그 id 다). */
    fun entry(id: String?): Entry? = all.firstOrNull { it.id == id }

    /** Storage 그림 이름 = 표정(`neutral` · `negative` — 순록 번들 이름 `aing_reindeer-<mood>.png` 의 mood 둘과 같다). */
    val pictureNames: List<String> = listOf("neutral", "negative")

    /** 공개 주소의 경로 부분(`<projectURL>/storage/v1/object/public/` 뒤). */
    fun publicObjectPath(entry: Entry, pictureName: String): String = "game-art/${entry.storageFolder}/$pictureName.png"
}
