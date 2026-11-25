// 백스택 항목 → 목적지 값(라우트로 되돌릴 수 있는 것만). VisibleRoute(푸시 숨김)가 쓴다.
package com.yehsung.aingcheck.android.nav

import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.toRoute

object CurrentDest {
    fun of(entry: NavBackStackEntry): Any? {
        val d = entry.destination
        return when {
            d.hasRoute<Dest.NowHome>() -> Dest.NowHome
            d.hasRoute<Dest.MessagesList>() -> Dest.MessagesList
            d.hasRoute<Dest.Conversation>() -> entry.toRoute<Dest.Conversation>()
            d.hasRoute<Dest.RankingsHome>() -> entry.toRoute<Dest.RankingsHome>()
            d.hasRoute<Dest.GamesHome>() -> Dest.GamesHome
            d.hasRoute<Dest.MiniGame>() -> entry.toRoute<Dest.MiniGame>()
            d.hasRoute<Dest.Gomoku>() -> entry.toRoute<Dest.Gomoku>()
            d.hasRoute<Dest.Chess>() -> entry.toRoute<Dest.Chess>()
            d.hasRoute<Dest.Reversi>() -> Dest.Reversi
            d.hasRoute<Dest.MeHome>() -> Dest.MeHome
            d.hasRoute<Dest.Shop>() -> Dest.Shop
            d.hasRoute<Dest.Feedback>() -> entry.toRoute<Dest.Feedback>()
            d.hasRoute<Dest.Settings>() -> Dest.Settings
            // 〔판 10 · WP-13〕 그룹 라우트가 된 목적지(보고 있는 대화방 — 대화방 푸시 숨김 · 들어가기 시트 · 상세 · 요청 · 목록).
            d.hasRoute<Dest.TeamChat>() -> entry.toRoute<Dest.TeamChat>()
            d.hasRoute<Dest.GroupJoin>() -> entry.toRoute<Dest.GroupJoin>()
            d.hasRoute<Dest.Groups>() -> Dest.Groups
            d.hasRoute<Dest.GroupDetail>() -> entry.toRoute<Dest.GroupDetail>()
            d.hasRoute<Dest.GroupRequests>() -> entry.toRoute<Dest.GroupRequests>()
            // 〔WP-18〕 가입 거절 푸시가 여는 공개 그룹 찾기.
            d.hasRoute<Dest.GroupFind>() -> Dest.GroupFind
            else -> null
        }
    }
}
