// 원본: 없음 — 〔판 14 · A13〕 원격 그림 캐릭터(눈사람)를 그리는 코드를 넣은 플랫폼인가(플랫폼 문 하나). Android 참 · Windows v1 거짓(기능 동결).
package com.yehsung.aingcheck.ui.components

/**
 * 이 플랫폼이 원격 그림 캐릭터(Storage `game-art/<folder>/` 초상 — 지금은 눈사람)를 그리는가 — [CharacterArt.remote] 가 읽는 단 한 곳.
 * 거짓이면 원격 목록이 비어 '그릴 수 있는 캐릭터'에 눈사람이 들지 않는다(데스크톱 번호는 어차피 4 — 누적 번호라 13 에 닿지 않는다).
 */
internal expect val PlatformDrawsRemoteArt: Boolean
