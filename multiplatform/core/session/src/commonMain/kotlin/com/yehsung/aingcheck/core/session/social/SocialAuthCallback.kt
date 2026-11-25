// 계약: server-contract.md §13-6 M(복귀 aingcheck://auth/callback) · 인계 android-social-login-handoff.md §2-3(성공 `?code=` · 실패 `?error=…&error_description=…`)
// 〔판 10 WP-16〕 브라우저가 돌려준 복귀 주소 읽기(순수 — 시험이 표로 잰다). 다른 aingcheck:// 라우트(지금 · 메시지 · 대결 …)는 null 로 돌려보낸다.
package com.yehsung.aingcheck.core.session.social

/** 로그인 복귀 한 번. */
sealed interface SocialAuthCallback {
    /** 성공 — GoTrue 가 준 인증 코드(이 로그인의 verifier 와 함께 한 번만 교환한다). */
    data class Code(val code: String) : SocialAuthCallback

    /** 실패(공급자 거절 · 사용자 취소 · 서버 훅 거절). 값은 퍼센트 풀기를 마친 글자. */
    data class Failure(val error: String?, val description: String?) : SocialAuthCallback

    companion object {
        const val SCHEME: String = "aingcheck"
        const val HOST: String = "auth"
        const val PATH: String = "/callback"

        /**
         * `aingcheck://auth/callback?…`(스킴 · 호스트는 대소문자 무시 · 경로는 `/callback` 또는 `/callback/`)이면 결과, 아니면 null.
         * 값은 질의와 조각(`#…` — GoTrue 가 오류를 조각에 싣는 판이 있다) 둘 다에서 읽는다. code 가 있으면 성공, 없으면 실패(빈 복귀도 실패다).
         */
        fun parse(url: String): SocialAuthCallback? {
            val schemeEnd = url.indexOf("://")
            if (schemeEnd <= 0 || !url.substring(0, schemeEnd).equals(SCHEME, ignoreCase = true)) return null
            val rest = url.substring(schemeEnd + 3)
            val fragmentAt = rest.indexOf('#')
            val beforeFragment = if (fragmentAt >= 0) rest.substring(0, fragmentAt) else rest
            val fragment = if (fragmentAt >= 0) rest.substring(fragmentAt + 1) else ""
            val queryAt = beforeFragment.indexOf('?')
            val hierarchy = if (queryAt >= 0) beforeFragment.substring(0, queryAt) else beforeFragment
            val query = if (queryAt >= 0) beforeFragment.substring(queryAt + 1) else ""
            val slash = hierarchy.indexOf('/')
            val host = if (slash >= 0) hierarchy.substring(0, slash) else hierarchy
            val path = if (slash >= 0) hierarchy.substring(slash) else ""
            if (!host.equals(HOST, ignoreCase = true)) return null
            if (path != PATH && path != "$PATH/") return null
            val values = LinkedHashMap<String, String>()
            // 질의가 먼저다(같은 이름이 조각에도 있으면 질의 값을 쓴다).
            for (part in listOf(fragment, query)) {
                for ((name, value) in pairs(part)) values[name] = value
            }
            val code = values["code"]?.takeIf { it.isNotEmpty() }
            if (code != null) return Code(code)
            return Failure(values["error"]?.takeIf { it.isNotEmpty() }, values["error_description"]?.takeIf { it.isNotEmpty() })
        }

        private fun pairs(text: String): List<Pair<String, String>> {
            if (text.isEmpty()) return emptyList()
            return text.split('&').mapNotNull { item ->
                if (item.isEmpty()) return@mapNotNull null
                val eq = item.indexOf('=')
                val name = decode(if (eq >= 0) item.substring(0, eq) else item) ?: return@mapNotNull null
                val value = decode(if (eq >= 0) item.substring(eq + 1) else "") ?: return@mapNotNull null
                name to value
            }
        }

        /** 폼 꼴 풀기(`+` = 공백 · `%XX` = 바이트 → UTF-8). 깨진 `%` 는 null(그 쌍을 버린다). */
        internal fun decode(text: String): String? {
            val bytes = ArrayList<Byte>(text.length)
            var i = 0
            while (i < text.length) {
                val c = text[i]
                when {
                    c == '+' -> {
                        bytes += 0x20.toByte()
                        i += 1
                    }
                    c == '%' -> {
                        val hi = hexValue(text.getOrNull(i + 1)) ?: return null
                        val lo = hexValue(text.getOrNull(i + 2)) ?: return null
                        bytes += ((hi shl 4) or lo).toByte()
                        i += 3
                    }
                    else -> {
                        // 특수 글자가 아닌 한 줄기를 통째로 UTF-8 로(대리 쌍을 반으로 가르지 않게).
                        var end = i + 1
                        while (end < text.length && text[end] != '+' && text[end] != '%') end += 1
                        for (b in text.substring(i, end).encodeToByteArray()) bytes += b
                        i = end
                    }
                }
            }
            return bytes.toByteArray().decodeToString()
        }

        private fun hexValue(c: Char?): Int? = when (c) {
            null -> null
            in '0'..'9' -> c - '0'
            in 'a'..'f' -> c - 'a' + 10
            in 'A'..'F' -> c - 'A' + 10
            else -> null
        }
    }
}
