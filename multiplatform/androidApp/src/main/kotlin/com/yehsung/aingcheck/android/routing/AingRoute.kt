// 원본: Sources/CheckMobileShared/AingRoute.swift @ ios-1011(988609b) — E§4.6 딥링크
// Android 판 차이(E§6.1): 체스 신청 푸시를 처리하므로 체스 라우트(chess/lobby · chess/invite/<id> · chess/match[/<id>])를
// 오목과 같은 꼴로 더했다. 아이폰은 1.0.20 부터 `chess/invite/<판>` 하나를 같은 글자로 받는다(로비 · 판 글자는 아직 안드로이드에만).
//
// 규칙(Swift 그대로)
// - 모르는 모양은 null 이다. 조용히 "지금" 탭으로 접지 않는다(푸시 페이로드가 틀렸다는 사실을 호출부가 알아야 한다).
// - `parse(route.url) == route` 가 모든 값에서 성립한다(AingRouteTest 가 못 박는다).
// - 경로에 실리는 id 는 영문·숫자·`-`·`_` 1~64자만 받는다(`..`·공백·퍼센트 인코딩된 제어 문자는 거절).
// - 미니게임 열거는 W2-e 의 미니게임 종류와 **같이** 넓힌다(한쪽만 넓히면 오배달 — Swift 머리말). 아래 `when` 에 else 를 두지 않는다.
//
// android.net.Uri 를 쓰지 않는다 — JVM 단위 시험이 그대로 닿게 순수 Kotlin 으로 푼다.
//
// 〔판 10 · WP-13〕 그룹 · 초대 · 대결 신청 라우트(계약 §13 ◇38 · §5-2 · §9 앱 열기 파일 · WBS WP-13).
// - 초대 링크: `https://aing-check.vercel.app/g/<코드>`(App Links — 끝 `/`·질의·조각은 무시) 와 `aingcheck://g/<코드>`(아이폰 ios-1020-restructure
//   AingRoute.groupInvite 와 같은 글자). 다른 호스트 · http · 다른 경로는 null. 코드는 모양(safeId)만 보고, 정규화는 조립 변환이 한다(RouteTargets).
// - 그룹 글자: `teams` · `team/<id>` · `team/<id>/chat` · `team/<id>/requests`.
// - 대결 받은 신청: `<게임>/invite/<id>`(tetris · reversi · crossy · alkkagi · rummy · mahjong — 체스는 위 `chess/invite/<id>` 가 같은 글자다).
//   `games/tetris` · `games/crossy` 는 솔로 미니게임 링크라 대결로 쓰지 않는다(GamesStore.routeStep 머리말).
// 〔판 10 · WP-18 검토 — 아이폰 맞춤〕 아이폰 1.0.20(ios-1020-restructure c2688c76 AingRoute.swift)이 위 그룹 · 대결 글자를 **같은 글자로** 실었다
//   (`chess/invite/<판>` 포함 — 아이폰은 `.duelInvite(.chess, …)`, 안드로이드는 판 9 부터 있던 [ChessInvite]). 푸시가 여는 글자도 두 기기가 같다:
//   가입 결과 승인 = `team/<id>` · 거절(또는 approved 없음) = `teams`. 안드로이드만의 글자(`teams/find` · `team/<id>/now`)는 두지 않는다 —
//   가입 결과 알림을 눌렀을 때 지금 탭에서 고르기 · 공개 찾기로 여는 것은 글자가 아니라 알림 표식([RouteRequest.joinResult])으로 가른다.
package com.yehsung.aingcheck.android.routing

/** 탭 다섯 개. 순서가 곧 탭 막대 순서다(AingTab.swift). */
enum class AingTab(val title: String) {
    NOW("지금"),
    MESSAGES("메시지"),
    RANKINGS("순위"),
    GAMES("게임"),
    ME("나"),
}

/** 폰 앱의 딥링크(`aingcheck://…`) ↔ 화면. 푸시·위젯·딥링크가 모두 이 값 하나로 화면을 연다. */
sealed interface AingRoute {
    data object Now : AingRoute
    data object Messages : AingRoute
    data class Message(val peerId: String) : AingRoute
    data class Rankings(val board: RankingsBoard) : AingRoute
    data object Games : AingRoute
    data class MiniGame(val game: AingMiniGame) : AingRoute
    data object GomokuLobby : AingRoute
    data class GomokuInvite(val matchId: String) : AingRoute
    /** null = 지금 진행 중인 판. */
    data class GomokuMatch(val matchId: String?) : AingRoute
    data object ChessLobby : AingRoute
    data class ChessInvite(val matchId: String) : AingRoute
    /** null = 지금 진행 중인 판. */
    data class ChessMatch(val matchId: String?) : AingRoute
    data object Me : AingRoute
    data object Shop : AingRoute
    /** null = 제보 목록. */
    data class Feedback(val reportId: String?) : AingRoute
    data object Settings : AingRoute

    /** 〔WP-13〕 그룹 초대 링크(`/g/<코드>` — DV-14). 코드는 링크 글자 그대로(모양만 본 값). 로그아웃이어도 버리지 않는다(앱 모델이 로그인 뒤 연다). */
    data class GroupInvite(val code: String) : AingRoute

    /** 〔WP-13〕 내 그룹 목록(`teams`). */
    data object Groups : AingRoute

    /** 〔WP-13〕 그룹 상세(`team/<id>`). */
    data class Group(val teamId: String) : AingRoute

    /** 〔WP-13〕 그룹 대화방(`team/<id>/chat` — 메시지 탭). */
    data class TeamChat(val teamId: String) : AingRoute

    /** 〔WP-13〕 받은 가입 요청(`team/<id>/requests` — 그룹장 · 부그룹장 푸시 `team_join_request`). */
    data class GroupRequests(val teamId: String) : AingRoute

    /** 〔WP-13〕 대결 받은 신청(`<게임>/invite/<id>` — 푸시 `*_invite`, 계약 §5-2). 그 게임 한 화면(로비)을 연다. */
    data class DuelInvite(val game: AingDuelGame, val inviteId: String) : AingRoute

    /** 이 화면이 속한 탭. */
    val tab: AingTab
        get() = when (this) {
            Now, is GroupInvite, Groups, is Group, is GroupRequests -> AingTab.NOW
            Messages, is Message, is TeamChat -> AingTab.MESSAGES
            is Rankings -> AingTab.RANKINGS
            Games, is MiniGame, GomokuLobby, is GomokuInvite, is GomokuMatch,
            ChessLobby, is ChessInvite, is ChessMatch, is DuelInvite -> AingTab.GAMES
            Me, Shop, is Feedback, Settings -> AingTab.ME
        }

    /** 정규 URL(`aingcheck://host/path`). */
    val url: String
        get() {
            val segments: List<String> = when (this) {
                Now -> listOf("now")
                Messages -> listOf("messages")
                is Message -> listOf("message", peerId)
                is Rankings -> listOf("rankings", board.raw)
                Games -> listOf("games")
                is MiniGame -> listOf("games", game.raw)
                GomokuLobby -> listOf("gomoku", "lobby")
                is GomokuInvite -> listOf("gomoku", "invite", matchId)
                is GomokuMatch -> listOf("gomoku", "match") + listOfNotNull(matchId)
                ChessLobby -> listOf("chess", "lobby")
                is ChessInvite -> listOf("chess", "invite", matchId)
                is ChessMatch -> listOf("chess", "match") + listOfNotNull(matchId)
                Me -> listOf("me")
                Shop -> listOf("me", "shop")
                is Feedback -> listOf("feedback") + listOfNotNull(reportId)
                Settings -> listOf("me", "settings")
                is GroupInvite -> listOf("g", code)
                Groups -> listOf("teams")
                is Group -> listOf("team", teamId)
                is TeamChat -> listOf("team", teamId, "chat")
                is GroupRequests -> listOf("team", teamId, "requests")
                is DuelInvite -> listOf(game.raw, "invite", inviteId)
            }
            val path = if (segments.size > 1) "/" + segments.drop(1).joinToString("/") else ""
            return "$SCHEME://${segments[0]}$path"
        }

    companion object {
        const val SCHEME = "aingcheck"

        /**
         * 〔WP-13 · 판 16〕 초대 링크를 받는 랜딩 호스트(계약 §13 ◇38 — 앱은 서버가 준 `link` 를 그대로 쓰고 주소를 짓지 않는다). 매니페스트 App Links
         * 필터(autoVerify · pathPrefix [INVITE_PATH_PREFIX])의 호스트 줄과 같은 목록이다(MergedManifestTest 가 이 값으로 잰다). 바뀌면 매니페스트와 같이(A-24).
         * 12-17 새 주소 aing-check.com(#d_LCBeItklxsfC)을 더했고, 옛 주소는 이미 보낸 링크 때문에 남긴다. www 는 넣지 않는다(바깥 주소로 308 —
         * App Links 확인은 넘기기를 따라가지 않는다). 두 호스트 모두 같은 assetlinks.json 이 200 이어야 안드로이드 11 이하에서도 확인이 산다.
         */
        val INVITE_HOSTS: List<String> = listOf("aing-check.vercel.app", "aing-check.com")
        const val INVITE_PATH_PREFIX = "/g/"

        /** `aingcheck://…` 또는 초대 링크(`https://aing-check.com/g/<코드>` · 옛 `https://aing-check.vercel.app/g/<코드>`) 문자열 → 값. 다른 스킴·모르는 모양이면 null. */
        fun parse(url: String): AingRoute? {
            inviteLink(url)?.let { return it }
            val colon = url.indexOf(':')
            if (colon <= 0 || !url.substring(0, colon).equals(SCHEME, ignoreCase = true)) return null
            var rest = url.substring(colon + 1)
            // 질의·조각은 경로가 아니다(Swift URL.host/path 와 같게).
            rest = rest.substringBefore('#').substringBefore('?')
            val segments = mutableListOf<String>()
            if (rest.startsWith("//")) {
                val afterSlashes = rest.substring(2)
                val authority = afterSlashes.substringBefore('/')
                val host = hostOf(authority)?.let { percentDecode(it) } ?: return null
                if (host.isNotEmpty()) segments += host
                rest = afterSlashes.substring(authority.length)
            }
            val path = percentDecode(rest) ?: return null
            segments += path.split('/')
            return parseSegments(segments)
        }

        /**
         * 〔WP-13 · 판 16〕 `https://aing-check.com/g/<코드>` · `https://aing-check.vercel.app/g/<코드>`(호스트 대소문자 무시 · 끝 `/`·질의·조각 무시 · 포트 무시) → [GroupInvite].
         * https 가 아니거나 · 다른 호스트 · `/g/<코드>` 한 토막이 아니면 null(아이폰 AingRoute.inviteRoute 와 같은 판정).
         */
        private fun inviteLink(url: String): AingRoute? {
            val colon = url.indexOf(':')
            if (colon <= 0 || !url.substring(0, colon).equals("https", ignoreCase = true)) return null
            val rest = url.substring(colon + 1).substringBefore('#').substringBefore('?')
            if (!rest.startsWith("//")) return null
            val afterSlashes = rest.substring(2)
            val authority = afterSlashes.substringBefore('/')
            val host = hostOf(authority) ?: return null
            if (INVITE_HOSTS.none { host.equals(it, ignoreCase = true) }) return null
            val path = percentDecode(afterSlashes.substring(authority.length)) ?: return null
            val parts = path.split('/').filter { it.isNotEmpty() }
            if (parts.size != 2 || parts[0].lowercase() != "g") return null
            return safeId(parts[1])?.let { GroupInvite(it) }
        }

        /** 데모·시험 표기(`messages/<peer>` · `games/gomoku/lobby` · `me/feedback`)도 같은 해석을 지난다. */
        fun parsePath(path: String): AingRoute? = parseSegments(path.split('/'))

        private fun parseSegments(raw: List<String>): AingRoute? {
            // Swift `.whitespaces` = 탭 + 유니코드 공백 구분자(Zs).
            val s = raw.map { seg -> seg.trim { it == '\t' || Character.getType(it) == Character.SPACE_SEPARATOR.toInt() } }
                .filter { it.isNotEmpty() }.toMutableList()
            // 데모 표기 games/gomoku/… · games/chess/… 는 gomoku/… · chess/… 와 같다.
            if (s.size >= 2 && s[0].lowercase() == "games" && s[1].lowercase() in setOf("gomoku", "chess")) s.removeAt(0)
            val head = s.firstOrNull()?.lowercase() ?: return null
            val rest = s.drop(1)
            return when (head) {
                "now" -> if (rest.isEmpty()) Now else null
                "messages", "message" -> when (rest.size) {
                    0 -> if (head == "messages") Messages else null
                    1 -> safeId(rest[0])?.let { Message(it) }
                    else -> null
                }
                "rankings" -> when (rest.size) {
                    0 -> Rankings(RankingsBoard.LEAGUE)
                    1 -> RankingsBoard.fromRaw(rest[0])?.let { Rankings(it) }
                    else -> null
                }
                "games" -> when (rest.size) {
                    0 -> Games
                    1 -> AingMiniGame.fromRaw(rest[0])?.let { MiniGame(it) }
                    else -> null
                }
                "gomoku" -> boardGame(rest, lobby = GomokuLobby, invite = ::GomokuInvite, match = ::GomokuMatch)
                "chess" -> boardGame(rest, lobby = ChessLobby, invite = ::ChessInvite, match = ::ChessMatch)
                "me" -> when (rest.size) {
                    0 -> Me
                    1 -> when (rest[0].lowercase()) {
                        "shop" -> Shop
                        "settings" -> Settings
                        "feedback" -> Feedback(null)
                        else -> null
                    }
                    else -> null
                }
                "feedback" -> when (rest.size) {
                    0 -> Feedback(null)
                    1 -> safeId(rest[0])?.let { Feedback(it) }
                    else -> null
                }
                "g" -> if (rest.size == 1) safeId(rest[0])?.let { GroupInvite(it) } else null
                "teams" -> if (rest.isEmpty()) Groups else null
                "team" -> team(rest)
                else -> AingDuelGame.fromRaw(head)?.let { game -> duelInvite(game, rest) }
            }
        }

        /** `team/<id>` · `team/<id>/chat` · `team/<id>/requests`. 그 밖(`team` 홀로 · 모르는 꼬리)은 null. */
        private fun team(rest: List<String>): AingRoute? {
            val id = rest.firstOrNull()?.let(::safeId) ?: return null
            return when (rest.size) {
                1 -> Group(id)
                2 -> when (rest[1].lowercase()) {
                    "chat" -> TeamChat(id)
                    "requests" -> GroupRequests(id)
                    else -> null
                }
                else -> null
            }
        }

        /** `<게임>/invite/<id>` 만. 로비 · 판 글자는 아직 없다(대결 화면은 입구 하나 — 받은 신청은 로비 카드가 보인다). */
        private fun duelInvite(game: AingDuelGame, rest: List<String>): AingRoute? =
            if (rest.size == 2 && rest[0].lowercase() == "invite") safeId(rest[1])?.let { DuelInvite(game, it) } else null

        private fun boardGame(
            rest: List<String>,
            lobby: AingRoute,
            invite: (String) -> AingRoute,
            match: (String?) -> AingRoute,
        ): AingRoute? = when (rest.size) {
            0 -> lobby
            1 -> when (rest[0].lowercase()) {
                "lobby" -> lobby
                "match" -> match(null)
                else -> null
            }
            2 -> safeId(rest[1])?.let { id ->
                when (rest[0].lowercase()) {
                    "invite" -> invite(id)
                    "match" -> match(id)
                    else -> null
                }
            }
            else -> null
        }

        /** 경로의 id: 영문·숫자·`-`·`_`, 1~64자(Swift AingRoute.safeID — 다듬기·소문자화 없음). */
        fun safeId(raw: String): String? {
            if (raw.isEmpty() || raw.length > 64) return null
            return if (raw.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' || it == '_' }) raw else null
        }

        /** userinfo·포트를 걷어 낸 호스트. 포트 자리가 숫자가 아니면 null(모양이 틀렸다). */
        private fun hostOf(authority: String): String? {
            val noUser = authority.substringAfterLast('@')
            val portAt = noUser.lastIndexOf(':')
            if (portAt < 0) return noUser
            val port = noUser.substring(portAt + 1)
            return if (port.all { it in '0'..'9' }) noUser.substring(0, portAt) else null
        }

        /** `%XX` 를 UTF-8 로 푼다(Swift `path(percentEncoded: false)`). 모양이 틀린 퍼센트면 null. */
        private fun percentDecode(text: String): String? {
            if ('%' !in text) return text
            val bytes = java.io.ByteArrayOutputStream()
            var i = 0
            while (i < text.length) {
                val c = text[i]
                if (c == '%') {
                    if (i + 2 >= text.length) return null
                    val hex = text.substring(i + 1, i + 3).toIntOrNull(16) ?: return null
                    bytes.write(hex)
                    i += 3
                } else {
                    bytes.write(c.toString().toByteArray(Charsets.UTF_8))
                    i++
                }
            }
            return bytes.toByteArray().toString(Charsets.UTF_8)
        }
    }
}

enum class RankingsBoard(val raw: String) {
    LEAGUE("league"),
    TOKENS("tokens"),
    MINIGAME("minigame");

    companion object {
        fun fromRaw(raw: String): RankingsBoard? = entries.firstOrNull { it.raw == raw.lowercase() }
    }
}

/**
 * 〔WP-13〕 받은 신청 라우트(`aingcheck://<raw>/invite/<id>`)가 있는 대결 여섯(계약 §5-2 새 푸시 kind 여섯 — 오목 · 체스는 자기 라우트가 있다).
 * 글자는 WBS WP-13 목록 그대로(`crossy` = 1:1 길건너 — 솔로 길건너는 `games/crossy`).
 */
enum class AingDuelGame(val raw: String) {
    TETRIS("tetris"),
    REVERSI("reversi"),
    CROSSY("crossy"),
    ALKKAGI("alkkagi"),
    RUMMY("rummy"),
    MAHJONG("mahjong");

    companion object {
        fun fromRaw(raw: String): AingDuelGame? = entries.firstOrNull { it.raw == raw.lowercase() }
    }
}

/**
 * 딥링크가 여는 미니게임(`aingcheck://games/<raw>`).
 * ⚠️ W2-e 의 미니게임 종류와 언제나 같이 넓힌다(AingRoute.swift 머리말 — 한쪽만 넓히면 모르는 값이 다른 게임으로 오배달).
 */
enum class AingMiniGame(val raw: String) {
    TIMING("timing"),
    FLAPPY("flappy"),
    TETRIS("tetris"),
    CROSSY("crossy"),

    /** 아잉 언덕 드라이브(2026-12-06) — `aingcheck://games/hill`. 서버 rawValue 와 같은 글자. */
    HILL("hill");

    companion object {
        fun fromRaw(raw: String): AingMiniGame? = entries.firstOrNull { it.raw == raw.lowercase() }
    }
}
