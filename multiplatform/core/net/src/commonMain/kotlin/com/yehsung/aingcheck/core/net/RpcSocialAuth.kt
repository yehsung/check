// 계약: server-contract.md §3-1(GoTrue `/authorize?provider=google|apple` + `token?grant_type=pkce` · Edge `account-delete-apple`) · §9 '구글·애플' ·
//       §13-5(새 가입은 켜는 날부터 소셜로만) · §13-6 M(안드로이드 = 구글·애플 모두 브라우저 PKCE · 복귀 aingcheck://auth/callback · 기기 id_token 없음) ·
//       §13-1 #4·#5 · ◇40 · 공용 층 restructure/mac-int:Sources/CheckCore/Group/SocialAuth.swift(`socialAuthorizeURL` · `PKCE` · `exchangePKCE`) ·
//       모바일 개발 인계 android-social-login-handoff.md §2
//
// 〔판 10 WP-16〕 구글·애플 로그인의 망 쪽 한 벌: 로그인 주소 만들기 · PKCE(verifier · challenge) · 토큰 교환 · 애플 연결 끊기(계정 삭제 직전).
// 받은 세션은 비밀번호 로그인과 같은 [SupabaseSession] 이라 저장 · 갱신은 지금 길(세션 스토어 adoptSignedInSession)을 그대로 탄다.
// GoTrue · Edge 함수는 문지기 밖이라 `x-aing-client` 를 싣지 않는다(서비스가 `/rest/v1/` 에만 싣는다 — §13-1 #1b).
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.core.wire.models.PKCEGrantRequest
import com.yehsung.aingcheck.core.wire.models.PKCEGrantResponse
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.io.encoding.Base64
import kotlin.io.encoding.ExperimentalEncodingApi

/** 소셜 공급자(CheckCore `SocialProvider` 와 같은 글자). */
enum class SocialProvider(val rawValue: String) {
    GOOGLE("google"),
    APPLE("apple"),
    ;

    companion object {
        /** `my_account.providers` 의 낱말 → 공급자(email · 모르는 낱말은 null). 대소문자는 서버가 소문자로 준다 — 그대로 견준다. */
        fun fromRaw(raw: String?): SocialProvider? = entries.firstOrNull { it.rawValue == raw }
    }
}

/** 소셜 로그인 경로 · 복귀 주소. */
object SocialAuthPaths {
    const val authorize: String = "/auth/v1/authorize"
    const val token: String = "/auth/v1/token"

    /** 애플 가입자 삭제 때 애플 연결 끊기(Edge 함수 — 계약 §3-1 ◇ · G06). 안드로이드는 애플 코드가 없어 `{}` 만 싣는다 — [AppleRevokeResult]. */
    const val accountDeleteApple: String = "/functions/v1/account-delete-apple"

    /** 안드로이드 복귀 주소(GoTrue 허용 목록에 **이 글자 그대로** — 인계 §3 · §13-6 M). 아이폰 구글도 같은 주소를 쓴다. */
    const val androidRedirect: String = "aingcheck://auth/callback"

    /** 〔서버 G11 · 계약 §13-7 11-26 줄〕 계정 삭제 다시 확인이 다른 계정으로 들어왔을 때 그 새 세션 토큰으로 부르는 RPC(인자 없음 · authenticated). */
    const val discardReauthAccount: String = "/rest/v1/rpc/discard_reauth_account"
}

/**
 * 〔대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기" · 권고안 social-reauth-delete-limits.md ①〕 계정 삭제 다시 확인 주소.
 * 구글은 로그인 주소 뒤에 `prompt=select_account` 를 붙인다(GoTrue `/authorize` 가 모르는 칸을 구글에 넘긴다 — 계정 고르기 화면이 늘 떠서 다른 ID 로
 * 잘못 넘어가는 일도 준다). 이미 `prompt` 가 있으면 빼고 다시 붙인다(두 번 붙지 않는다 — 아이폰 `reauthAuthorizeURL` 과 같다). 애플은 주소를 바꾸지 않는다.
 * 평소 로그인 주소([socialAuthorizeURL])는 그대로다 — 이 함수는 다시 확인만 부른다.
 */
object SocialReauthURL {
    const val promptSelectAccount: String = "prompt=select_account"

    fun forProvider(provider: SocialProvider, authorizeURL: String): String = when (provider) {
        SocialProvider.GOOGLE -> withSelectAccount(authorizeURL)
        SocialProvider.APPLE -> authorizeURL
    }

    /** 질의의 `prompt=…` 를 모두 빼고 끝에 `prompt=select_account` 하나를 붙인다(조각 `#…` 은 뒤에 그대로 둔다). */
    fun withSelectAccount(url: String): String {
        val hashAt = url.indexOf('#')
        val beforeHash = if (hashAt >= 0) url.substring(0, hashAt) else url
        val fragment = if (hashAt >= 0) url.substring(hashAt) else ""
        val queryAt = beforeHash.indexOf('?')
        val base = if (queryAt >= 0) beforeHash.substring(0, queryAt) else beforeHash
        val kept = if (queryAt >= 0) {
            beforeHash.substring(queryAt + 1).split('&').filter { it.isNotEmpty() && it.substringBefore('=') != "prompt" }
        } else {
            emptyList()
        }
        return base + "?" + (kept + promptSelectAccount).joinToString("&") + fragment
    }
}

/** `discard_reauth_account` 한 번의 답(아이폰 `MobileReauthDiscardResult` 와 같은 세 갈래). **흐름을 바꾸는 값은 없다** — 기록 · 시험용. */
enum class ReauthDiscardResult {
    /** `{status:'discarded'}` — 다시 확인이 방금 만든 빈 계정을 서버가 지웠다. */
    DISCARDED,

    /** `{status:'kept', reason}` — 지우지 않았다(오래된 계정 · 메일이 붙음 · 가입을 마침 · 흔적 있음 · 사용자 없음). */
    KEPT,

    /** 그 밖(`unauthorized` · 모르는 답 · 404 함수 없음 · 망 실패 — 부르는 쪽이 접는다). */
    FAILED,
}

/**
 * `POST /rest/v1/rpc/discard_reauth_account` `{}`(서버 G11 — 운영 미적용 초안 `20261128101100_g1_11_discard_untouched_social.sql`).
 * [accessToken] 은 **다시 확인이 다른 계정으로 들어온 그 새 세션의 토큰**이다(지금 앱 세션 토큰이면 내 계정이 대상이 된다). `/rest/v1/` 라 판 머리글
 * (`x-aing-client`)은 서비스가 싣는다. 2xx 본문의 `status` 만 읽는다. HTTP · 전송 실패는 던진다(세션 스토어가 [ReauthDiscardResult.FAILED] 로 접는다).
 * 지울지는 서버가 다시 본다(15분 안에 생김 ∧ 구글 · 애플뿐 ∧ 가입 단계 안 끝냄 ∧ 흔적 없음) — 앱 실수로 진짜 계정이 지워지지 않는다.
 */
suspend fun SupabaseWorkService.discardReauthAccount(accessToken: String): ReauthDiscardResult {
    val data = send(SocialAuthPaths.discardReauthAccount, "POST", emptyList(), groupLayerEmptyBody(), accessToken, null)
    return ReauthDiscardBody.result(data)
}

/** 답 본문 `{"status":"discarded"|"kept"|"unauthorized", …}` 읽기. */
object ReauthDiscardBody {
    fun result(body: ByteArray): ReauthDiscardResult {
        val root = try {
            Json.parseToJsonElement(body.decodeToString()) as? JsonObject
        } catch (e: Exception) {
            null
        } ?: return ReauthDiscardResult.FAILED
        val status = (root["status"] as? JsonPrimitive)?.takeIf { it.isString }?.content
        return when (status) {
            "discarded" -> ReauthDiscardResult.DISCARDED
            "kept" -> ReauthDiscardResult.KEPT
            else -> ReauthDiscardResult.FAILED
        }
    }
}

/**
 * PKCE(S256 — RFC 7636). 로그인 한 번마다 새 verifier: 무작위 32바이트 → base64url(패딩 없음) 43자. challenge = base64url(SHA-256(verifier UTF-8)).
 * 무작위 바이트는 **부르는 쪽이 플랫폼 CSPRNG 로 만들어 넘긴다**(Android `SecureRandom` — 이 모듈은 플랫폼 난수를 고르지 않는다, 시험은 고정 바이트).
 */
object PKCE {
    const val VERIFIER_BYTES: Int = 32

    /** 32바이트 → verifier(43자). 길이가 다르면 던진다(짧은 verifier 는 GoTrue 가 받지 않는다 — 조용히 약한 값을 만들지 않는다). */
    fun verifier(randomBytes: ByteArray): String {
        require(randomBytes.size == VERIFIER_BYTES) { "PKCE verifier 는 ${VERIFIER_BYTES}바이트여야 한다(${randomBytes.size})" }
        return base64URL(randomBytes)
    }

    fun challenge(verifier: String): String = base64URL(PkceSha256.digest(verifier.encodeToByteArray()))

    /** 표준 base64 → `+`→`-` · `/`→`_` · `=` 빼기(CheckCore `PKCE.base64URL` 과 같은 세 단계). */
    @OptIn(ExperimentalEncodingApi::class)
    fun base64URL(bytes: ByteArray): String = Base64.Default.encode(bytes).replace("+", "-").replace("/", "_").replace("=", "")
}

/**
 * 브라우저로 열 GoTrue 로그인 주소(구글·애플 공용). 질의 이름 · 차례 · `s256` 소문자까지 CheckCore `socialAuthorizeURL` 과 같다.
 * 값은 RFC 3986 비예약 글자만 두고 모두 `%XX`(대문자)로 싼다 — 복귀 주소는 `aingcheck%3A%2F%2Fauth%2Fcallback` 이 된다(인계 §2 글자 그대로).
 * 〔WP-16 검토〕 CheckCore 는 `URLComponents.queryItems` 라 `:` · `/` 를 싸지 않는다(`redirect_to=aingcheck://auth/callback` — 11-26 실측). 바이트는 다르나
 * GoTrue 는 질의를 풀어(Go `url.Query`) 같은 `aingcheck://auth/callback` 로 허용 목록과 견주므로 둘 다 받는다 — 여기는 인계 글자를 따른다.
 * 주소 앞부분은 서비스의 [SupabaseWorkService.projectURL](조립의 생성 구성 한 곳)이다 — 여기서 프로젝트 주소를 박지 않는다.
 */
fun SupabaseWorkService.socialAuthorizeURL(provider: SocialProvider, redirectTo: String, codeChallenge: String): String =
    projectURL + SocialAuthPaths.authorize +
        "?provider=" + SocialAuthQuery.encode(provider.rawValue) +
        "&redirect_to=" + SocialAuthQuery.encode(redirectTo) +
        "&code_challenge=" + SocialAuthQuery.encode(codeChallenge) +
        "&code_challenge_method=s256"

/** 토큰 교환 결과: 세션 + 메일(애플 '메일 가리기'도 정상 값 · 없을 수 있다 — 로그인 칸 기억용). */
data class SocialSignInGrant(val session: SupabaseSession, val email: String?)

/**
 * 브라우저가 돌려준 code + 이 로그인의 verifier → 세션. `POST /auth/v1/token?grant_type=pkce` · 머리글 apikey(anon) · 본문
 * `{"auth_code":…,"code_verifier":…}`. 실패는 비밀번호 로그인과 같은 분류로 던진다(4xx = 치명 · 5xx·429·전송 = 일시).
 */
suspend fun SupabaseWorkService.exchangePKCE(authCode: String, codeVerifier: String): SocialSignInGrant {
    val data = send(
        SocialAuthPaths.token, "POST", listOf("grant_type" to "pkce"),
        encode(PKCEGrantRequest.serializer(), PKCEGrantRequest(authCode, codeVerifier)), accessToken = null, prefer = null,
    )
    val r = decode(PKCEGrantResponse.serializer(), data)
    return SocialSignInGrant(SupabaseSession(r.accessToken, r.refreshToken, r.user.id), r.user.email?.takeIf { it.isNotEmpty() })
}

/**
 * 애플 연결 끊기 결과(서버 초안 `server-drafts/edge/account-delete-apple/README.md` 의 응답 표 — 계약 §3-1 ◇ '확인 못 함' · WBS Q-20 열림).
 * **삭제를 막는 값은 없다**: 함수는 `authorization_code`(애플이 준 코드)를 요구하는데, 안드로이드 브라우저 PKCE 에서는 애플 코드를 GoTrue 가 자기
 * 콜백에서 써 버려 앱이 받을 수 없다(인계 §1 — 애플 Return URL 은 https 만). 그래서 철회는 최선 노력이고 삭제는 `delete_my_account` 가 한다
 * (함수 주석: '철회가 안 되면 … 앱이 delete_my_account 를 부를지 정한다'). 철회를 삭제의 조건으로 두면 함수가 올라간 날부터 애플 계정은
 * 안드로이드에서 영영 못 지운다(Play 계정 삭제 정책).
 */
enum class AppleRevokeResult {
    /** 2xx + `"deleted":true` — 함수가 철회하고 탈퇴(`account__delete`)까지 마쳤다. `delete_my_account` 를 다시 부르지 않는다. */
    DELETED,

    /** 2xx(지웠다는 표시 없음) — 철회만 됐다. `delete_my_account` 로 마저 지운다. */
    REVOKED,

    /** 404 — 함수가 아직 없다(G06 전). `delete_my_account` 로 그대로 간다. */
    NOT_DEPLOYED,

    /**
     * 그 밖(400 `invalid` — 애플 코드가 없다 · 409 `not_apple` · 401 · 5xx `not_configured`·`delete_failed` …). 철회는 못 했다 —
     * `delete_my_account` 로 그대로 간다(토큰이 거절됐으면 그 RPC 가 같은 이유로 실패를 돌려준다).
     */
    NOT_REVOKED,
}

/**
 * Edge `account-delete-apple`(애플 가입자 삭제 직전 — 애플 토큰 철회). [accessToken] 은 **삭제 직전 다시 확인으로 받은 새 토큰**이다.
 * 안드로이드는 애플 `authorization_code` 가 없어 `{}` 만 싣는다(코드 · 토큰을 지어 싣지 않는다). HTTP 상태는 던지지 않고 [AppleRevokeResult] 로
 * 접는다 — 전송 실패만 던진다(부르는 쪽이 최선 노력으로 삼킨다).
 * 〔WP-20 다시 뽑기 3〕 [authorizationCode] · [clientID] 는 아이폰 1.0.20 `revokeAppleBeforeDeletion(accessToken:authorizationCode:clientID:)` 의 자리다 —
 * 둘 다 있을 때만 `{"authorization_code":…,"client_id":…}` 를 싣는다(아이폰과 같은 바이트 — 요청 골든이 잠근다). 앱은 넘기지 않는다(코드가 없다 — 기본 `{}`).
 */
suspend fun SupabaseWorkService.revokeAppleBeforeDeletion(
    accessToken: String,
    authorizationCode: String? = null,
    clientID: String? = null,
): AppleRevokeResult {
    val body = if (authorizationCode != null && clientID != null) {
        encode(JsonObject(mapOf("authorization_code" to JsonPrimitive(authorizationCode), "client_id" to JsonPrimitive(clientID))))
    } else {
        "{}".encodeToByteArray()
    }
    val response = rawRequest(SocialAuthPaths.accountDeleteApple, "POST", emptyList(), body, "application/json", accessToken, null, emptyMap())
    return when (response.statusCode) {
        in 200..299 -> if (AppleRevokeBody.saysDeleted(response.body)) AppleRevokeResult.DELETED else AppleRevokeResult.REVOKED
        404 -> AppleRevokeResult.NOT_DEPLOYED
        else -> AppleRevokeResult.NOT_REVOKED
    }
}

/** 함수 응답 본문 읽기(초안 README: 200 `{"status":"ok","apple_revoked":true,"deleted":true}`). JSON bool `true` 만 '지웠다'로 본다. */
internal object AppleRevokeBody {
    fun saysDeleted(body: ByteArray): Boolean {
        val root = try {
            Json.parseToJsonElement(body.decodeToString()) as? JsonObject
        } catch (e: Exception) {
            null
        } ?: return false
        val flag = root["deleted"] as? JsonPrimitive ?: return false
        return !flag.isString && flag.content == "true"
    }
}

/**
 * 로그인 수단 목록을 access token 에서 읽는다(GoTrue JWT `app_metadata.providers` — 서명 검증 없이 **읽기만**). `my_account` 가 없는 서버
 * (legacy 묶음 전)에서만 쓰는 대비 값이다 — 정본은 `my_account.providers`. 못 읽으면 null(모름 = 지금처럼 비밀번호 길).
 */
object SocialAccountProviders {
    fun fromAccessToken(accessToken: String): List<String>? {
        val parts = accessToken.split('.')
        if (parts.size < 2) return null
        val payload = JWTClaims.base64URLDecode(parts[1]) ?: return null
        val root = try {
            Json.parseToJsonElement(payload.decodeToString()) as? JsonObject
        } catch (e: Exception) {
            null
        } ?: return null
        val meta = root["app_metadata"] as? JsonObject ?: return null
        val list = meta["providers"] as? JsonArray ?: return null
        return list.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }
    }

    /** 비밀번호로 다시 확인할 수 없는 계정인가 — 목록을 알고 · 'email' 이 없고 · 소셜 공급자가 하나는 있다. */
    fun isSocialOnly(providers: List<String>?): Boolean =
        providers != null && "email" !in providers && providers.any { SocialProvider.fromRaw(it) != null }

    /** 삭제 재로그인에 쓸 공급자 — 애플이 있으면 애플(삭제 때 애플 연결도 끊어야 한다), 없으면 구글. */
    fun reauthProvider(providers: List<String>?): SocialProvider? {
        val known = providers.orEmpty().mapNotNull(SocialProvider::fromRaw)
        return if (SocialProvider.APPLE in known) SocialProvider.APPLE else known.firstOrNull()
    }
}

/** 질의 값 싸기(RFC 3986 비예약 `A-Z a-z 0-9 - . _ ~` 만 그대로 · 나머지는 UTF-8 바이트마다 `%XX` 대문자). 플랫폼 글자 판정을 쓰지 않는다. */
internal object SocialAuthQuery {
    private const val HEX = "0123456789ABCDEF"

    fun encode(value: String): String {
        val out = StringBuilder()
        for (b in value.encodeToByteArray()) {
            val c = b.toInt() and 0xff
            val unreserved = c in 0x41..0x5A || c in 0x61..0x7A || c in 0x30..0x39 || c == 0x2D || c == 0x2E || c == 0x5F || c == 0x7E
            if (unreserved) {
                out.append(c.toChar())
            } else {
                out.append('%').append(HEX[c shr 4]).append(HEX[c and 0x0f])
            }
        }
        return out.toString()
    }
}

/**
 * SHA-256(순수 Kotlin — 플랫폼 MessageDigest 없이 JVM · ART 같은 값). core/rules `ailimit.Sha256` 과 같은 계산이다 — net 은 rules 에 기대지 않아
 * 이 자리에 따로 둔다(PKCE 시험이 RFC 7636 부록 B 값으로 잰다).
 */
internal object PkceSha256 {
    private val K: IntArray = longArrayOf(
        0x428a2f98L, 0x71374491L, 0xb5c0fbcfL, 0xe9b5dba5L, 0x3956c25bL, 0x59f111f1L, 0x923f82a4L, 0xab1c5ed5L,
        0xd807aa98L, 0x12835b01L, 0x243185beL, 0x550c7dc3L, 0x72be5d74L, 0x80deb1feL, 0x9bdc06a7L, 0xc19bf174L,
        0xe49b69c1L, 0xefbe4786L, 0x0fc19dc6L, 0x240ca1ccL, 0x2de92c6fL, 0x4a7484aaL, 0x5cb0a9dcL, 0x76f988daL,
        0x983e5152L, 0xa831c66dL, 0xb00327c8L, 0xbf597fc7L, 0xc6e00bf3L, 0xd5a79147L, 0x06ca6351L, 0x14292967L,
        0x27b70a85L, 0x2e1b2138L, 0x4d2c6dfcL, 0x53380d13L, 0x650a7354L, 0x766a0abbL, 0x81c2c92eL, 0x92722c85L,
        0xa2bfe8a1L, 0xa81a664bL, 0xc24b8b70L, 0xc76c51a3L, 0xd192e819L, 0xd6990624L, 0xf40e3585L, 0x106aa070L,
        0x19a4c116L, 0x1e376c08L, 0x2748774cL, 0x34b0bcb5L, 0x391c0cb3L, 0x4ed8aa4aL, 0x5b9cca4fL, 0x682e6ff3L,
        0x748f82eeL, 0x78a5636fL, 0x84c87814L, 0x8cc70208L, 0x90befffaL, 0xa4506cebL, 0xbef9a3f7L, 0xc67178f2L,
    ).map { it.toInt() }.toIntArray()

    fun digest(input: ByteArray): ByteArray {
        val h = longArrayOf(0x6a09e667L, 0xbb67ae85L, 0x3c6ef372L, 0xa54ff53aL, 0x510e527fL, 0x9b05688cL, 0x1f83d9abL, 0x5be0cd19L)
            .map { it.toInt() }.toIntArray()
        val bitLength = input.size.toLong() * 8
        val padded = ByteArray(((input.size + 9 + 63) / 64) * 64)
        input.copyInto(padded)
        padded[input.size] = 0x80.toByte()
        for (i in 0 until 8) padded[padded.size - 1 - i] = (bitLength ushr (8 * i)).toByte()
        val w = IntArray(64)
        for (block in padded.indices step 64) {
            for (t in 0 until 16) {
                val o = block + t * 4
                w[t] = ((padded[o].toInt() and 0xff) shl 24) or ((padded[o + 1].toInt() and 0xff) shl 16) or
                    ((padded[o + 2].toInt() and 0xff) shl 8) or (padded[o + 3].toInt() and 0xff)
            }
            for (t in 16 until 64) {
                val s0 = w[t - 15].rotateRight(7) xor w[t - 15].rotateRight(18) xor (w[t - 15] ushr 3)
                val s1 = w[t - 2].rotateRight(17) xor w[t - 2].rotateRight(19) xor (w[t - 2] ushr 10)
                w[t] = w[t - 16] + s0 + w[t - 7] + s1
            }
            var a = h[0]; var b = h[1]; var c = h[2]; var d = h[3]; var e = h[4]; var f = h[5]; var g = h[6]; var hh = h[7]
            for (t in 0 until 64) {
                val s1 = e.rotateRight(6) xor e.rotateRight(11) xor e.rotateRight(25)
                val ch = (e and f) xor (e.inv() and g)
                val temp1 = hh + s1 + ch + K[t] + w[t]
                val s0 = a.rotateRight(2) xor a.rotateRight(13) xor a.rotateRight(22)
                val maj = (a and b) xor (a and c) xor (b and c)
                val temp2 = s0 + maj
                hh = g; g = f; f = e; e = d + temp1; d = c; c = b; b = a; a = temp1 + temp2
            }
            h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh
        }
        val out = ByteArray(32)
        for (i in 0 until 8) for (j in 0 until 4) out[i * 4 + j] = (h[i] ushr (24 - 8 * j)).toByte()
        return out
    }
}
