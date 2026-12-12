#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 언덕 드라이브 1:1 폰 화면(유령 경주 — 대표 #d_BUsrA9tavC4Q · 계약 CONTRACT-hill-duel.md · 맥 0e7a0174 와 같은 코어 `HillDuelStore`).
// 로비(받은 신청 · 보낸 신청 · 대기방 · 신청할 사람 · 내 전적 · 이기는 법 · 순위) → 판(준비 · 3-2-1 · 달리기 · 넘어짐 · 판정) → 결과.
// 상태 · 판정 · 보고 · 방송은 전부 코어다. 이 파일은 그리기(그림은 `GamesHillDuelDrawing` — 플랫폼 없는 파일)와 손짓만 한다.
// 얼굴 규칙(12-06): 로비 · 신청 줄 · 순위는 **사진**(`PersonAvatar`), 판 무대는 **캐릭터**(`GamesHillDuelCharacterFace`).
struct GamesHillDuelScreen: View {
    let store: GamesStore
    @State private var stakeTarget: HillDuelUserRow?

    var body: some View {
        let duel = store.hillDuel
        Group {
            if duel.match == nil {
                lobby
            } else {
                GamesHillDuelMatchScreen(store: store)
            }
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(GamesHillDuelText.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.hillDuelScreenDidAppear() }
        .onDisappear { store.hillDuelScreenDidDisappear() }
        .sheet(item: $stakeTarget) { user in
            GamesHillDuelStakeSheet(store: store, target: user)
        }
    }

    private var lobby: some View {
        let duel = store.hillDuel
        let blockedBy = store.hillDuelEntryBlock
        return ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                Text(GamesHillDuelText.lobbyCaption)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                if let notice = duel.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                if let blockedBy, let line = ChessPhoneText.entryBlockHint(playing: blockedBy.text, blocked: .hillDuel) {
                    InlineNotice(text: line, kind: .info)
                }
                if duel.updateRequired {
                    InlineNotice(text: HillDuelNoticeText.updateRequired, kind: .error)
                }
                // 받은 신청 · 보낸 신청은 60초를 산다 — 남은 초를 1초마다 다시 쓴다.
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    invites(blockedBy: blockedBy)
                }
                // 1:1 대기방(맥과 같은 코어 `DuelRoomStore` — 게임 id `hill_duel`). 시간이 흐르는 신청 바로 아래 · 사람 목록 위.
                GamesDuelRoomsSection(store: store.context.duelRooms, game: .hillDuel, parentSpaced: true)
                SectionHeader(GamesHillDuelText.usersTitle)
                InsetGroup { users(blockedBy: blockedBy) }
                SectionHeader(GamesHillDuelText.recordTitle)
                InsetGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(GamesHillDuelText.record(wins: duel.lobby?.me?.wins, losses: duel.lobby?.me?.losses,
                                                      draws: duel.lobby?.me?.draws, rank: duel.ranking?.me?.rank))
                            .font(.headline)
                            .monospacedDigit()
                        Text(HillDuelNoticeText.howToHeading)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(MobileTheme.label2)
                        ForEach(GamesHillDuelText.howLines, id: \.self) { line in
                            Text("· " + line)
                                .font(.footnote)
                                .foregroundStyle(MobileTheme.label2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MobileTheme.cardPadding)
                }
                GamesHillDuelRankingSection(store: store)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable {
            await duel.refreshDoor(force: true)
            await duel.refreshLobby()
        }
    }

    @ViewBuilder
    private func invites(blockedBy: GamesBusyGame?) -> some View {
        let duel = store.hillDuel
        let nowMs = duel.estimatedServerNowMs
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            let incoming = duel.visibleInvites
            if !incoming.isEmpty {
                SectionHeader(HillDuelNoticeText.incomingHeading)
                ForEach(incoming) { row in
                    let canAccept = blockedBy == nil && !duel.isWorking && !duel.updateRequired
                        && (store.rubyBalance.map { $0 >= row.stake } ?? true)
                    GamesHillDuelInviteCard(
                        row: row, serverNowMs: nowMs, canAccept: canAccept, isWorking: duel.isWorking,
                        avatar: PersonAvatar(name: HillDuelNoticeText.displayName(row.from?.displayName), colorSeed: row.from?.id ?? row.matchId,
                                             url: row.from?.avatarUrl.flatMap(URL.init(string:)), userID: row.from?.id, size: 44,
                                             characterHint: row.from?.character),
                        onAccept: { Task { await duel.respond(matchID: row.matchId, accept: true) } },
                        onDecline: { Task { await duel.respond(matchID: row.matchId, accept: false) } },
                        blockReason: duel.inviteBlockReason(row.matchId))
                }
            }
            if let out = duel.outgoing {
                SectionHeader(HillDuelNoticeText.outgoingHeading)
                GamesHillDuelOutgoingRow(
                    row: out, serverNowMs: nowMs, isWorking: duel.isWorking,
                    avatar: PersonAvatar(name: HillDuelNoticeText.displayName(out.to?.displayName), colorSeed: out.to?.id ?? out.matchId,
                                         url: out.to?.avatarUrl.flatMap(URL.init(string:)), userID: out.to?.id, size: 36,
                                         characterHint: out.to?.character),
                    onCancel: { Task { await duel.cancelChallenge() } })
            }
        }
    }

    @ViewBuilder
    private func users(blockedBy: GamesBusyGame?) -> some View {
        let duel = store.hillDuel
        let users = duel.visibleUsers
        if users.isEmpty, duel.lobbyLoadFailed {
            // 카드 안 한 절의 조회 실패 — 공용 부품(경고 한 줄 + [다시 시도] 44pt · `MobileLoadText` 한 문구).
            LoadFailureRow(HillDuelNoticeText.checkConnection, isRetrying: duel.isWorking) {
                Task { await duel.refreshLobby() }
            }
        } else if users.isEmpty {
            Text(duel.lobby == nil ? GamesHillDuelText.loadingUsers : HillDuelNoticeText.noPeople)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MobileTheme.cardPadding)
        } else {
            ForEach(Array(users.enumerated()), id: \.element.id) { offset, user in
                let enabled = user.canBeChallenged && blockedBy == nil && duel.outgoing == nil && !duel.isWorking
                    && !duel.updateRequired && duel.match == nil
                GroupRow(divider: offset == users.count - 1 ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 56) {
                    // 〔GGL §6-1〕 몸통은 플랫폼 없는 한 줄(흐림 0.55 · '이 게임 못 함' — 맥 렌더 시험이 같은 함수를 그린다).
                    GamesHillDuelUserLine(
                        user: user,
                        avatar: PersonAvatar(name: user.name, colorSeed: user.id, status: user.isWorking == true ? .working : nil,
                                             url: user.avatarUrl.flatMap(URL.init(string:)), userID: user.id, size: 36,
                                             characterHint: user.character),
                        name: PersonName(user.name),
                        action: AingButton(HillDuelNoticeText.challenge, kind: enabled ? .tinted : .gray, size: .sm) {
                            stakeTarget = user
                        }
                        .disabled(!enabled)
                        .fixedSize())
                }
            }
        }
    }
}

/// 판 화면(준비 · 3-2-1 · 달리기 · 넘어짐 · 판정 · 결과). 매 프레임(TimelineView) 엔진 · 유령을 지금으로 밀고 한 장을 그린다.
struct GamesHillDuelMatchScreen: View {
    let store: GamesStore
    @State private var confirmingResign = false
    @Environment(\.scenePhase) private var scenePhase

    /// 내 막대 점 = 내가 입은 캐릭터(얼굴 규칙 — 판 무대는 캐릭터). 모르면 아잉이.
    private var myCharacter: String? {
        guard let me = store.context.links.me, me.equippedLoaded else { return nil }
        return me.equippedCharacterID
    }

    var body: some View {
        let duel = store.hillDuel
        // 끝난 판은 그림이 멈춰 있다 — 매 화면 주사(120Hz)로 다시 그리지 않는다(결과 카드 · 받은 신청은 관찰 값으로 바뀐다).
        let finished = duel.match?.isFinished ?? false
        GeometryReader { geo in
            let width = max(0, geo.size.width - MobileTheme.sideMargin * 2)
            TimelineView(.animation(paused: finished)) { _ in
                // 손가락이 쥔 페달을 코어가 듣기 시작했으면(3-2-1) 다시 건넨다(`syncHillDuelPedals` — 준비 기다림 중 누름은 코어가 버렸다).
                let _ = store.syncHillDuelPedals()
                let model = GamesHillDuelMatchModel.make(duel, now: duel.uptime(), myCharacter: myCharacter)
                GamesHillDuelMatchColumn(
                    model: model, width: width,
                    onPedal: { pedal, pressed in store.setHillDuelPedal(pedal, pressed: pressed) },
                    onRelease: { store.releaseHillDuelPedals() },
                    onBack: { duel.backToLobby() }
                ) {
                    if model.shot.screen == .finished {
                        rematchInvites
                    }
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.top, 4)
            }
        }
        .hidesTabBar(for: .miniGamePlay)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let match = duel.match, !match.isFinished, !match.otherDevice {
                    Button(GamesHillDuelText.resign) { confirmingResign = true }
                        // 내 판이 끝나 결과를 기다리는 동안(결승 · 커피 끝 · 3분)은 끈다 — 누르면 상대 승으로 닫힌다(맥과 같은 문).
                        .disabled(duel.isWorking || duel.snapshot(at: duel.uptime()).waitingForResult)
                }
            }
        }
        // 〔1.0.25 출시 전 · 대표 12-12〕 기권 확인 = 판 위 가운데 상자(`AingCenterConfirm`). 문구 · 결과 그대로.
        .aingCenterConfirm(isPresented: $confirmingResign) {
            AingCenterConfirm(
                title: GamesHillDuelText.resignWarning(stake: duel.match?.stake),
                confirmTitle: GamesHillDuelText.confirmResign,
                cancelTitle: GamesHillDuelText.keepPlaying,
                onConfirm: {
                    confirmingResign = false
                    Task { await duel.resign() }
                },
                onCancel: { confirmingResign = false }
            )
        }
        // 페달 굳음 막기: 앱이 비활성으로 가면(전화 · 제어 센터 · 앱 전환기) 손가락의 놓음이 안 올 수 있다 — 여기서도 놓는다
        // (앱 모델 `sceneWillResignActive` 와 짝 — 둘 중 하나만 와도 풀린다).
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.releaseHillDuelPedals() }
        }
    }

    /// 결과를 보는 동안 온 받은 신청(다시 하기). 탭 막대가 숨은 판 화면이라 여기 없으면 로비로 나가기 전엔 안 보인다 — 수락하면 코어가
    /// 새 판으로 바꿔 이 화면이 그대로 준비 · 3-2-1 로 넘어간다. 남은 초는 1초마다 다시 쓴다(위 그림 시계는 끝난 판에서 멈춘다).
    @ViewBuilder
    private var rematchInvites: some View {
        let duel = store.hillDuel
        // 한 장만(가장 먼저 온 것) — 두 장이면 작은 폰에서 결과 카드보다 판 그림이 낮아진다. 나머지는 로비의 받은 신청에 있다.
        let incoming = Array(duel.visibleInvites.prefix(1))
        if !incoming.isEmpty {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let nowMs = duel.estimatedServerNowMs
                let blockedBy = store.hillDuelEntryBlock
                // 머리 글 없이 카드만(카드 제목이 '…님의 신청') — 작은 폰에서 결과 카드가 든 판 그림 칸을 덜 줄인다.
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(incoming) { row in
                        let canAccept = blockedBy == nil && !duel.isWorking && !duel.updateRequired
                            && (store.rubyBalance.map { $0 >= row.stake } ?? true)
                        GamesHillDuelInviteCard(
                            row: row, serverNowMs: nowMs, canAccept: canAccept, isWorking: duel.isWorking,
                            avatar: PersonAvatar(name: HillDuelNoticeText.displayName(row.from?.displayName),
                                                 colorSeed: row.from?.id ?? row.matchId,
                                                 url: row.from?.avatarUrl.flatMap(URL.init(string:)), userID: row.from?.id, size: 44,
                                                 characterHint: row.from?.character),
                            onAccept: { Task { await duel.respond(matchID: row.matchId, accept: true) } },
                            onDecline: { Task { await duel.respond(matchID: row.matchId, accept: false) } },
                            blockReason: duel.inviteBlockReason(row.matchId))
                    }
                }
            }
        }
    }
}

/// 판돈 고르기(서버 값 — 3 · 5 · 10, 그룹 모드면 0 도) → 신청. 잔액이 모자라는 칸은 흐리다(서버도 막는다).
struct GamesHillDuelStakeSheet: View {
    let store: GamesStore
    let target: HillDuelUserRow

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Int?

    var body: some View {
        let duel = store.hillDuel
        let balance = store.rubyBalance
        VStack(spacing: 0) {
            SheetHeader(HillDuelNoticeText.stakeHeading, subtitle: GamesHillDuelText.stakePromptTitle(name: target.name),
                        onClose: { dismiss() })
            VStack(alignment: .leading, spacing: MobileTheme.space4) {
                HStack(spacing: 10) {
                    ForEach(duel.stakes, id: \.self) { stake in
                        let affordable = stake <= 0 || (balance.map { $0 >= stake } ?? true)
                        Button { selected = stake } label: {
                            VStack(spacing: 4) {
                                if stake <= 0 {
                                    Text(HillDuelNoticeText.noStake).font(.title3.weight(.bold))
                                } else {
                                    HStack(spacing: 3) {
                                        RubyIcon(size: 16)
                                        Text("\(stake)").font(.title3.weight(.bold)).monospacedDigit()
                                    }
                                    Text(GamesHillDuelText.winLine(stake))
                                        .font(.caption)
                                        .foregroundStyle(MobileTheme.label2)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 72)
                            .background(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
                                .fill(selected == stake ? MobileTheme.accentTint : MobileTheme.surface))
                            .overlay(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
                                .strokeBorder(selected == stake ? MobileTheme.accent : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .disabled(!affordable)
                        .opacity(affordable ? 1 : 0.45)
                        .accessibilityLabel(Text(stake <= 0 ? HillDuelNoticeText.noStake : "판돈 \(stake)"))
                    }
                }
                if let balance, duel.stakes.contains(where: { $0 > 0 && balance < $0 }) {
                    Text(CheckCoreShared.shortfallNotice(need: nil, have: nil))
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                }
                Spacer(minLength: 0)
            }
            .padding(MobileTheme.sideMargin)
            AingButton(selected.map { GamesHillDuelText.challengeWithStake($0) } ?? GamesHillDuelText.stakePromptCaption,
                       kind: .filled, size: .lg, fillsWidth: true) {
                guard let stake = selected else { return }
                dismiss()
                duel.selectedStake = stake
                Task { await duel.challenge(userID: target.id) }
            }
            .disabled(selected == nil || store.hillDuelEntryBlock != nil || duel.isWorking)
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.bottom, MobileTheme.space4)
        }
        .presentationDetents([.medium])
    }
}

/// 순위(승점 = 승 − 패) — 맥과 같은 서버(`hill_duel_ranking`). 얼굴은 사진(목록이다).
struct GamesHillDuelRankingSection: View {
    let store: GamesStore

    var body: some View {
        let duel = store.hillDuel
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            SectionHeader(GamesHillDuelText.rankTitle, trailing: .text(GamesHillDuelText.rankHelp))
            InsetGroup {
                let rows = Array((duel.ranking?.rows ?? []).prefix(20))
                if !rows.isEmpty {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { offset, entry in
                        let name = HillDuelNoticeText.displayName(entry.displayName)
                        GroupRow(divider: offset == rows.count - 1 ? .none : .inset(MobileTheme.cardPadding), minHeight: 48) {
                            Text("\(entry.rank)")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                                .frame(width: 28)
                            PersonAvatar(name: name, colorSeed: entry.id, url: entry.avatarUrl.flatMap(URL.init(string:)),
                                         userID: entry.id, size: 28, characterHint: entry.character)
                            PersonName(name)
                            Spacer(minLength: 8)
                            Text(GamesHillDuelText.points(entry.points))
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(MobileTheme.label2)
                        }
                    }
                } else {
                    Text(duel.ranking == nil ? GamesHillDuelText.rankLoading : HillDuelNoticeText.rankingEmpty)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(MobileTheme.cardPadding)
                }
            }
        }
        .task { await duel.loadRanking() }
    }
}
#endif
