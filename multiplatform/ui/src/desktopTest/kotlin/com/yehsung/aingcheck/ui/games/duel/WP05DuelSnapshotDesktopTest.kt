// 〔판 10 · WP-05〕 판돈 없이 스냅숏(데스크톱 배율 2) — group 판돈 시트('판돈 없이' 칸이 맨 앞) · 기다리는 방의 판돈 0 줄.
// 골든: ui/snapshots/games/duel/desktop/<장면>.png. 규칙은 BoardSnapshotDesktopTest 와 같다: ① 세 번 그려 같다 ② 골든과 같다
// (기록은 AINGCHECK_SNAPSHOT_RECORD=1, 기록 실행은 실패로 끝난다) ③ 한 군데만 다른 기준선 장면은 골든과 다르다.
// legacy 시트(3·5·10)는 기존 골든 gomoku-stake-sheet-light 가 그대로 잰다(판 10 에서 그림이 바뀌지 않았다는 증거).
package com.yehsung.aingcheck.ui.games.duel

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.GroupGates
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStoreHost
import com.yehsung.aingcheck.core.stores.rooms.DuelRoomServing
import com.yehsung.aingcheck.core.stores.rooms.DuelRoomStore
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomCall
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomsResponse
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.components.SnapshotPolicy
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameMe
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardScene
import com.yehsung.aingcheck.ui.games.gomoku.BoardScenes
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.gomoku.GomokuScreen
import com.yehsung.aingcheck.ui.games.gomoku.GomokuScreenState
import com.yehsung.aingcheck.ui.games.rooms.GamesDuelRoomsSection
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.awaitCancellation
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.test.fail

private class SnapGatedHost(base: GomokuStoreHost, override val groupGates: GroupGates) : GomokuStoreHost by base

class WP05DuelSnapshotDesktopTest {
    private val wrap: @androidx.compose.runtime.Composable (Boolean, @androidx.compose.runtime.Composable () -> Unit) -> Unit = { dark, body -> BoardTestTheme(dark) { body() } }
    private val gates = GroupGates.from("group", AppBootstrap.Features(stakeFree = true))

    private fun render(scene: BoardScene): PixelImage = DesktopSnapshots.render(scene.widthDp, scene.heightDp) { scene.content(wrap) }

    /** group 판돈 시트 — 서버 [0,3,5,10] + 문 열림. [ruby] 7 이면 10 칸이 흐리다(기준선은 100). */
    private fun groupStakeSheet(ruby: Int = 7): BoardScene {
        val rig = BoardGameRig(me = null)
        BoardScenes.seedGomokuLobby(rig, ruby)
        rig.host.rubyBalance = ruby.toLong()
        rig.gomoku.attach(SnapGatedHost(rig.host, gates))
        rig.gomoku.duelGroup.noteServerStakes(listOf(0, 3, 5, 10))
        val state = GomokuScreenState().also { it.stakeTarget = BoardScenes.gomokuUsers[0] }
        return BoardScene("games/duel", "gomoku-stake-sheet-group-light", BoardScenes.WIDTH, 900) { w ->
            androidx.compose.runtime.remember { state.stakeTarget = BoardScenes.gomokuUsers[0]; 0 }
            w(false) { GomokuScreen(rig.games, rig.gomoku, BoardGameMe.unknown, onLeave = {}, modifier = Modifier.size(BoardScenes.WIDTH.dp, 900.dp), state = state) }
        }
    }

    /** 기다리는 방 — 판돈 0 방 하나 + 판돈 5 방 하나. [firstStake] 를 바꾼 장면이 기준선이다. */
    private fun roomsScene(firstStake: Long = 0): BoardScene {
        val list = """{"status":"ok","server_now_ms":1800000000000,"door_open":true,"stakes":[0,3,5,10],"my_room":null,""" +
            """"rooms":[{"id":"room-a","game":"gomoku","stake":$firstStake,"status":"open","created_ms":1800000000000,""" +
            """"host":{"user_id":"00000000-0000-4000-8000-0000000000b2","display_name":"민트별","avatar_url":null,"character":"aing"}},""" +
            """{"id":"room-b","game":"gomoku","stake":5,"status":"open","created_ms":1800000000000,""" +
            """"host":{"user_id":"00000000-0000-4000-8000-0000000000b3","display_name":"달토끼","avatar_url":null,"character":null}}]}"""
        val response = SwiftJson.decode(DuelRoomsResponse.serializer(), list)
        val service = object : DuelRoomServing {
            override suspend fun call(call: DuelRoomCall): DuelRoomsResponse = response
            override val groupGates: GroupGates get() = gates
        }
        val store = DuelRoomStore(CoroutineScope(SupervisorJob() + Dispatchers.Unconfined), service, clockMs = { 1_800_000_000_000.0 }).also {
            it.sleep = { awaitCancellation() }
            it.rubyBalanceSource = { 100 }
        }
        // 그리기 전에 목록을 받아 둔다(렌더가 효과를 기다리지 않아도 같은 그림 — 굳은 렌더).
        kotlinx.coroutines.runBlocking { store.refresh(DuelRoomGame.gomoku) }
        return BoardScene("games/duel", "duel-rooms-stake-free-light", BoardScenes.WIDTH, 360) { w ->
            w(false) { Box(Modifier.size(BoardScenes.WIDTH.dp, 360.dp)) { GamesDuelRoomsSection(store, DuelRoomGame.gomoku) } }
        }
    }

    @Test fun groupStakeSheetLeadsWithFreeChip() { check(groupStakeSheet(), groupStakeSheet(ruby = 100)) }

    @Test fun roomRowSaysStakeFree() { check(roomsScene(), roomsScene(firstStake = 3)) }

    private fun check(scene: BoardScene, other: BoardScene) {
        val name = scene.name
        render(scene)
        val renders = List(3) { render(scene) }
        val out = DesktopSnapshots.outDir()
        for (i in 1..2) {
            val d = SnapshotCompare.diff(renders[0], renders[i])
            if (!d.identical) {
                DesktopSnapshots.writePng(renders[i], File(out, "$name-render${i + 1}.png"))
                fail("$name: 1장과 ${i + 1}장이 다르다($d) — 렌더가 굳지 않았다")
            }
        }
        val actual = renders[0]
        assertTrue(actual.distinctColors() >= 64, "$name: 색이 ${actual.distinctColors()}개뿐 — 장면이 그려지지 않았다")
        val golden = DesktopSnapshots.golden(scene.group, name)
        if (DesktopSnapshots.recording()) {
            DesktopSnapshots.writePng(actual, golden)
            fail("$name: 골든을 기록했다(${golden.path}) — 기록 실행은 실패로 끝난다. 기록 변수 없이 다시 돌려 대조한다.")
        }
        assertTrue(golden.isFile, "$name: 골든이 없다(${golden.path}) — 이 맥에서 ${SnapshotCompare.RECORD_ENV}=1 로 기록한다")
        val expected = DesktopSnapshots.readPng(golden)
        val exact = SnapshotPolicy.isRecordingHost(System.getProperty("os.name"), System.getProperty("os.arch"))
        val diff = SnapshotCompare.diff(expected, actual)
        val coarse = SnapshotCompare.coarse(expected, actual)
        println("AINGCHECK-SNAPSHOT desktop $name mode=${if (exact) "exact" else "coarse"} ${actual.width}x${actual.height} diff=$diff coarse=$coarse")
        if (!(if (exact) diff.identical else coarse.withinTolerance)) {
            DesktopSnapshots.writePng(actual, File(out, "$name-actual.png"))
            SnapshotCompare.diffImage(expected, actual)?.let { DesktopSnapshots.writePng(it, File(out, "$name-diff.png")) }
            fail("$name: 골든과 다르다($diff · $coarse) — build/aingcheck-snapshots/desktop/$name-{actual,diff}.png")
        }
        val baseline = render(other)
        assertEquals(actual.width to actual.height, baseline.width to baseline.height, "$name: 기준선 크기가 다르다")
        val negative = SnapshotCompare.diff(actual, baseline)
        assertFalse(negative.identical, "$name: 한 군데 다른 장면인데 같은 픽셀 — 비교가 내용을 못 본다")
        assertTrue(negative.differingPixels in 1 until actual.argb.size / 10, "$name: 기준선 차이 ${negative.differingPixels}px — 한 군데만 달라야 한다")
    }
}
