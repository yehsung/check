// 원본: 없음 — G6 디코드 덤프 대조(G §2-3 W1-d ② · C§5.2). 골든은 Tests/CheckMobileKitTests/GoldenExport/wire/GoldenExportWireDecode.swift 가 쓴다
package com.yehsung.aingcheck.core.wire

import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.core.wire.messages.MessagePageRow
import com.yehsung.aingcheck.core.wire.models.MessageHistoryReadsRow
import com.yehsung.aingcheck.core.wire.models.MessageHistoryRow
import com.yehsung.aingcheck.core.wire.models.MessageHistoryWithPokesRow
import com.yehsung.aingcheck.core.wire.models.MessageUnreadSummaryResponse
import com.yehsung.aingcheck.core.wire.models.PhoneWorkResponse
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryRow
import com.yehsung.aingcheck.core.wire.models.PushPrefs
import com.yehsung.aingcheck.testkit.dump.GoldenDump
import com.yehsung.aingcheck.testkit.dump.GoldenDumpDiff
import com.yehsung.aingcheck.testkit.dump.GoldenScrub
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.GoldenCanonical
import com.yehsung.aingcheck.testkit.golden.GoldenFile
import com.yehsung.aingcheck.testkit.golden.array
import com.yehsung.aingcheck.testkit.golden.string
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.coroutines.cancellation.CancellationException
import kotlin.test.Test
import kotlin.test.assertTrue
import kotlin.test.fail

class WireDecodeGoldenTest {
    companion object {
        /** Swift `Date` → `{"$date": 비트}`(core/wire 의 SwiftDate). */
        val dumper = GoldenDump(leaf = { v ->
            when (v) {
                is SwiftDate -> GoldenDump.date(v.timeIntervalSince1970)
                is SwiftURL -> JsonObject(mapOf("\$url" to JsonPrimitive(v.absoluteString)))
                is SwiftUUID -> JsonObject(mapOf("\$uuid" to JsonPrimitive(v.lowercased)))
                is ClientReleaseResponse -> swiftShape(v)
                is PhoneWorkResponse -> JsonObject((GoldenDump().dump(v) as JsonObject) - phoneWorkKotlinOnly)
                // 〔판 10 · WP-11〕 1:1 메시지 줄 · 명부 줄의 새 칸(can_send · from_deleted · team_ids)은 이 골든을 뽑은 Swift 에 없다 — 그것만 뺀다.
                is PokeDirectoryRow -> JsonObject((GoldenDump().dump(v) as JsonObject) - directoryKotlinOnly)
                is MessageHistoryWithPokesRow, is MessageHistoryReadsRow, is MessageHistoryRow, is MessagePageRow, is MessageUnreadSummaryResponse.Peer ->
                    JsonObject((GoldenDump().dump(v) as JsonObject) - messageRowKotlinOnly)
                // 〔판 10 · WP-18〕 알림 설정의 `team_chat` 칸(계약 §5-2 거르기 1 ◇ · checkcore §3-2 `PushPrefs.teamChat`)은 이 골든을 뽑은 Swift 에 없다.
                is PushPrefs -> JsonObject((GoldenDump().dump(v) as JsonObject) - pushPrefsKotlinOnly)
                else -> null
            }
        })

        /**
         * 〔판 10 · WP-06〕 Swift `PhoneWorkResponse` 에 없는 Kotlin 칸(`resumed` — 계약 §3-3 `work_phone_start` 〔유지+〕 · §8 #3, 이 골든을 뽑은 Swift 에는 없다).
         * Swift 덤프와 맞출 때 **이것만** 뺀다. 디코드 자체는 `PhoneWorkResumedDecodeTest` 가 잰다.
         */
        val phoneWorkKotlinOnly: Set<String> = setOf(PhoneWorkResponse::resumed.name)

        /**
         * 〔판 10 · WP-11〕 Swift `PokeDirectoryRow` 에 없는 Kotlin 칸(`team_ids` — 계약 §3-5 · G05 끝 칸). 디코드 자체는 `WP11MessageReachDecodeTest` 가 잰다.
         * (checkcore §3-7 은 맥 공용 층에도 `teamIds` 를 더한다고 적었다 — Swift 골든을 다시 뽑는 날(WP-20) 이 줄을 걷는다.)
         */
        val directoryKotlinOnly: Set<String> = setOf(PokeDirectoryRow::teamIds.name)

        /**
         * 〔판 10 · WP-18〕 Swift `PushPrefs` 에 없는 Kotlin 칸(`team_chat` — CheckCore 공용 층 0b13c60f 에는 있다). Swift 골든을 다시 뽑는 날(WP-20) 이 줄을
         * 걷는다. 디코드 · 보내기 바이트는 `AccountModelsDecodeTest.pushPrefsTeamChatMissingIsOnAndOmittedWhenUnknown` 이 잰다.
         */
        val pushPrefsKotlinOnly: Set<String> = setOf(PushPrefs::teamChat.name)

        /**
         * 〔판 10 · WP-11〕 1:1 이력 · 지난 쪽 · 요약 줄의 `can_send` · `from_deleted`(계약 §13-7 · §3-5) · 〔WP-19〕 `peer_deleted`(§13-7 G05).
         * 디코드는 `WP11MessageReachDecodeTest`.
         */
        val messageRowKotlinOnly: Set<String> = setOf(
            MessageHistoryWithPokesRow::canSend.name, MessageHistoryWithPokesRow::fromDeleted.name, MessageHistoryWithPokesRow::peerDeleted.name,
        )

        /**
         * Swift `ClientReleaseResponse` 에 없는 Kotlin 칸(서버 20261101100000 이 더 주는 셋 — 모델 주석)과 판 10 계약 칸(contract · mode · gate ·
         * features · social_login · server_bundle — CheckCore 초안 `ClientRelease` 에는 있지만 이 골든을 뽑은 Swift 에는 없다). Swift 덤프와 맞출 때 **이것만** 뺀다.
         * 칸 이름은 속성 참조라 이름을 바꾸면 컴파일이 깨진다. 칸들의 디코드 자체는 `ClientReleaseResponseDecodeTest` · `AppBootstrapDecodeTest` 가 잰다.
         */
        val clientReleaseKotlinOnly: Set<String> = setOf(
            ClientReleaseResponse::latestVersion.name, ClientReleaseResponse::downloadUrl.name, ClientReleaseResponse::updatedAt.name,
            ClientReleaseResponse::contract.name, ClientReleaseResponse::mode.name, ClientReleaseResponse::gate.name,
            ClientReleaseResponse::features.name, ClientReleaseResponse::socialLogin.name, ClientReleaseResponse::serverBundle.name,
        )

        fun swiftShape(v: ClientReleaseResponse): JsonElement = JsonObject((GoldenDump().dump(v) as JsonObject) - clientReleaseKotlinOnly)

        /** 디코드 + 정규 덤프. 던지면 null(Swift `try?` 와 같은 자리). */
        fun dumpOrNull(type: String, element: JsonElement): JsonElement? {
            val deserializer: DeserializationStrategy<*> = WireDecodeRegistry.decoders[type] ?: error("미이식 타입 $type")
            val value = try {
                SwiftJson.decode(deserializer, element)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                return null
            }
            return dumper.dump(value)
        }

        /** 골든 한 벌 대조 → 불일치 문구 목록. */
        fun check(golden: GoldenFile): List<String> {
            val problems = mutableListOf<String>()
            var variants = 0
            for (case in golden.cases) {
                val id = case.string("id")
                val type = case.string("type")
                if (type !in WireDecodeRegistry.decoders) {
                    problems += golden.failure(id, "미이식 타입 $type")
                    continue
                }
                val text = (case["json"] as? JsonPrimitive)?.content ?: RepoFiles.readText(id)
                val tree = SwiftJson.parse(text)
                val base = dumpOrNull(type, tree)
                val want = case["dump"]!!
                val got = GoldenScrub.json(base ?: JsonPrimitive("\$error"))
                if (GoldenCanonical.text(want) != GoldenCanonical.text(got)) {
                    problems += golden.failure(id, "원본 덤프가 다르다\n  Swift : ${GoldenCanonical.text(want).take(1500)}\n  Kotlin: ${GoldenCanonical.text(got).take(1500)}")
                }
                for (v in case.array("variants")) {
                    variants++
                    val o = v as JsonObject
                    val path = o.string("path")
                    val op = o.string("op")
                    val changed = WireVariant.apply(tree, path, op)
                    val r = dumpOrNull(type, changed)
                    val result: JsonElement = GoldenScrub.json(when {
                        r == null -> JsonPrimitive("error")
                        base == null -> r
                        else -> GoldenDumpDiff.diff(base, r)
                    })
                    if (GoldenCanonical.text(o["result"]!!) != GoldenCanonical.text(result)) {
                        problems += golden.failure(id, "변형 $path $op 결과가 다르다\n  Swift : ${GoldenCanonical.text(o["result"]!!).take(800)}\n  Kotlin: ${GoldenCanonical.text(result).take(800)}")
                    }
                }
            }
            println("AINGCHECK-G6 ${golden.golden} cases=${golden.cases.size} variants=$variants problems=${problems.size}")
            return problems
        }

        fun assertGolden(golden: GoldenFile) {
            val problems = check(golden)
            if (problems.isNotEmpty()) fail("G6 불일치 ${problems.size}건(처음 15):\n" + problems.take(15).joinToString("\n\n"))
        }
    }

    @Test fun chessFixtures() = assertGolden(Golden.load("wire/decode-fixtures-chess"))
    @Test fun gomokuFixtures() = assertGolden(Golden.load("wire/decode-fixtures-gomoku"))
    @Test fun messageTodoFixtures() = assertGolden(Golden.load("wire/decode-fixtures-message-todo"))
    @Test fun rummyFixtures() = assertGolden(Golden.load("wire/decode-fixtures-rummy"))
    @Test fun demoGames() = assertGolden(Golden.load("wire/decode-demo-games"))
    @Test fun demoMe() = assertGolden(Golden.load("wire/decode-demo-me"))
    @Test fun demoOther() = assertGolden(Golden.load("wire/decode-demo-other"))
    @Test fun synthetic() = assertGolden(Golden.load("wire/decode-synthetic"))

    /** 골든이 비어 있지 않고 변형이 실제로 실렸다(조용히 0건 대조로 초록이 되지 않게). */
    @Test
    fun goldensCarryCasesAndVariants() {
        val names = listOf(
            Golden.load("wire/decode-fixtures-chess"), Golden.load("wire/decode-fixtures-gomoku"),
            Golden.load("wire/decode-fixtures-message-todo"), Golden.load("wire/decode-fixtures-rummy"), Golden.load("wire/decode-demo-games"),
            Golden.load("wire/decode-demo-me"), Golden.load("wire/decode-demo-other"), Golden.load("wire/decode-synthetic"),
        )
        val cases = names.sumOf { it.cases.size }
        val variants = names.sumOf { g -> g.cases.sumOf { it.array("variants").size } }
        println("AINGCHECK-G6 total cases=$cases variants=$variants")
        // 시험 픽스처 276(아잉 큐브 서버 실출력 50 포함) + 데모(case 로 들어간 것) 170 + 합성 22 — Swift 쪽 everyFixtureIsClassified 가 모수를 잠근다.
        assertTrue(cases >= 400, "G6 case 가 너무 적다($cases)")
        assertTrue(variants >= 5000, "G6 변형이 너무 적다($variants)")
    }
}
