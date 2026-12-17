import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 기본 아바타 = 착용 캐릭터(SPEC 작업 M · 2026-09-20 사용자 요청) — 맥.
//
// "유저들 프로필 기본값으로 장착중인 캐릭터로 뜨게 해줘. 지금은 별명의 첫글자가 들어가 있잖아. 그거 말고.
//  프로필 사진 직접 업로드한 사람은 업로드한 사진으로 뜨는거 유지하고."
//
// 규칙(정본은 코어 `AppUserCharacterDirectory` — 폰과 한 벌): 사진 → 착용 캐릭터(null = 아잉) → **모를 때만** 이니셜.
// 모르는 캐릭터 id 는 이니셜 · 서버에 함수가 없으면(404) 조용히 빈 표 = 이니셜 · 로그아웃하면 표를 비운다 · 내 칸은 이 맥의 착용 선택.
// 여기서는 맥의 배선을 잰다: 스토어(언제 묻고 언제 비우는가) · 창 루트 환경값 · 호출부 id(소스 계약) · 그림(픽셀).
//
// 네트워크는 `MessageReadStubProtocol`(호스트별 스크립트 · 요청 기록)을 쓴다. 스크립트하지 않은 RPC 는 200 `[]` 다.
// ★ 사용자 id·이름은 전부 합성이다(퍼블릭 저장소).

private let avMe = MessageReadFixture.me
private let avFox = "00000000-0000-4000-8000-00000335f001"
private let avPlain = "00000000-0000-4000-8000-00000335f002"
private let avPhoto = "00000000-0000-4000-8000-00000335f003"
private let avFuture = "00000000-0000-4000-8000-00000335f004"
private let avStranger = "00000000-0000-4000-8000-00000335f005"
private let avNextUser = "00000000-0000-4000-8000-00000335f006"
private let avRPC = "app_user_characters"

/// 나(null) · 여우 · 안 고른 사람(null) · 사진을 올린 유령 · 이 빌드가 모르는 새 캐릭터.
private let avRowsJSON = """
[{"user_id":"\(avMe)","character":null},
 {"user_id":"\(avFox)","character":"fox"},
 {"user_id":"\(avPlain)","character":null},
 {"user_id":"\(avPhoto)","character":"ghost"},
 {"user_id":"\(avFuture)","character":"dragon"}]
"""

/// 스토어 하나(고유 호스트 · 고유 착용 선택 도메인 · 전용 방송 · 손으로 돌리는 시계).
@MainActor
private func avStore(
    _ label: String,
    handler: @escaping MessageReadStubProtocol.Handler
) -> (store: WorkTimerStore, host: String, clock: AvatarTestClock) {
    let (store, host) = makeMessageReadStore("avatar-\(label)", handler: handler)
    // 착용 선택은 테스트마다 따로 — 전역(.standard)을 흔들면 같은 순간 아잉 픽셀을 재는 병렬 스위트가 빨개진다.
    store.characterDefaults = GomokuTestDefaults.make("v0335-avatar-local")
    store.characterSync.broadcast = CharacterSelectionBroadcast()
    let clock = AvatarTestClock()
    store.clock = { clock.now }
    return (store, host, clock)
}

@MainActor
private final class AvatarTestClock {
    var now = MessageReadFixture.now
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

@MainActor
private func avSelect(_ id: String, in store: WorkTimerStore) {
    let selection = CharacterSelection(defaults: store.characterDefaults, catalog: CheckCharacter3DScene.catalog)
    #expect(CheckCharacterPicker.choose(id, selection: selection, broadcast: store.characterSync.broadcast))
}

@MainActor
private func avFetches(_ host: String) -> Int {
    MessageReadStubProtocol.count(host: host, rpc: avRPC)
}

// MARK: - 스토어

@MainActor
@Suite(.serialized) struct V0335AvatarCharacterStoreTests {
    @Test(.gomokuDefaultsCleanup)
    func 로그인_직후_한_번_받는다_사진_캐릭터_이니셜_순_null은_아잉_모르는_id는_이니셜_사진_실패는_캐릭터() async throws {
        let (store, host, _) = avStore("prio") { call, _ in
            call.rpc == avRPC ? MessageReadStubProtocol.Reply(body: avRowsJSON) : nil
        }
        await store.refreshAppUserCharacters()?.value
        let call = try #require(MessageReadStubProtocol.calls(host: host, rpc: avRPC).first)
        #expect(call.method == "POST" && call.body == "{}", "인자 없는 RPC 본문은 {} 다")

        let directory = store.appUserCharacters
        let photoURL = try #require(URL(string: "https://x.invalid/ghost.jpg"))
        // ① 사진이 있으면 사진 — 실패하면 그 사람의 캐릭터로 떨어진다(이니셜이 아니다).
        let withPhoto = directory.avatar(for: avPhoto, photoURL: photoURL, characterHint: nil)
        #expect(withPhoto == .photo(photoURL, fallbackCharacterID: "ghost"))
        #expect(withPhoto.afterPhotoFailure == .character("ghost"))
        // ② 사진이 없으면 착용 캐릭터. 안 고른 사람(null)은 아잉이다.
        #expect(directory.avatar(for: avFox, photoURL: nil, characterHint: nil) == .character("fox"))
        #expect(directory.avatar(for: avPlain, photoURL: nil, characterHint: nil) == .character("aing"))
        // ③ 모를 때만 이니셜: 이 빌드가 모르는 새 캐릭터(아잉으로 단정하지 않는다) · 표에 없는 사람 · id 없음.
        #expect(directory.avatar(for: avFuture, photoURL: nil, characterHint: nil) == .initials)
        #expect(directory.avatar(for: avStranger, photoURL: nil, characterHint: nil) == .initials)
        #expect(directory.avatar(for: nil, photoURL: nil, characterHint: nil) == .initials)
        #expect(directory.avatar(for: avFuture, photoURL: photoURL, characterHint: nil).afterPhotoFailure == .initials)
        // 대문자로 넘긴 id 도 같은 사람이다.
        #expect(directory.characterID(for: avFox.uppercased()) == "fox")
        // 맥이 '안다'고 하는 캐릭터 = 번들에 neutral 초상이 **실제로 있는** id — 빈 원이 서지 않는다.
        // v0.3.54: 황금 아잉이는 카탈로그 **내장** 항목이라 초상 파일보다 먼저 목록에 든다. 기준선은 소스 트리의 금 초상
        // 파일이다 — 파일이 있으면 맥도 그 초상을 찾아야 하고(못 찾으면 빨강 = 초상 조회 배선이 빠졌다), 없으면 금만 빠진다.
        // v0.3.59: 무지개 아잉이도 같은 규칙(내장 · 기준선은 소스 트리의 무지개 초상 파일).
        let goldPortraits = V0354CoreArtBaseline.macGoldPortraitsInSourceTree
        let rainbowPortraits = V0359RainbowBaseline.macRainbowPortraitsInSourceTree
        // v0.3.66: 케이크 둘(내장)도 같은 규칙 — 기준선은 소스 트리의 그 케이크 초상 파일이다.
        let cakePortraits = CharacterCatalog.birthdayGiftBuiltInIDs.filter(V0366CakeCoreTests.macCakePortraitsInSourceTree).count
        let drawableCatalog = CheckMascotAssets.catalog.allIDs.filter {
            (!CharacterCatalog.isGoldAing($0) || goldPortraits) && (!CharacterCatalog.isRainbowAing($0) || rainbowPortraits)
                && (!CharacterCatalog.isCakeAing($0) || V0366CakeCoreTests.macCakePortraitsInSourceTree($0))
                // v0.3.74: 이슬(내장)도 같은 규칙 — 기준선은 소스 트리의 이슬 초상 파일이다(그림 갈래 전엔 없다 → 이니셜).
                && (!CharacterCatalog.isIsulAing($0) || V0374IsulCoreTests.macIsulPortraitsInSourceTree)
                // v0.3.77: 빼빼로(내장)도 같은 규칙 — 그림 갈래 전엔 초상이 없다 → 이니셜.
                && (!CharacterCatalog.isPeperoAing($0) || V0377PeperoCoreTests.macPeperoPortraitsInSourceTree)
                // v0.3.78: 흑우(내장)도 같은 규칙 — 기준선은 소스 트리의 흑우 초상(생성기 결과를 커밋한다).
                && (!CharacterCatalog.isHwooAing($0) || V0378HwooCoreTests.macHwooPortraitsInSourceTree)
                // v0.3.78: 루비(내장)도 같은 규칙 — 기준선은 소스 트리의 루비 초상(생성기 결과를 커밋한다).
                && (!CharacterCatalog.isRubyAing($0) || V0378RubyCoreTests.macRubyPortraitsInSourceTree)
                && (!CharacterCatalog.isDevAing($0) || V0381DevAingCoreTests.macDevPortraitsInSourceTree)
                && (!CharacterCatalog.isBusanAing($0) || RegionAingCoreTests.macBusanPortraitsInSourceTree)
                && (!CharacterCatalog.isSeoulAing($0) || RegionAingCoreTests.macSeoulPortraitsInSourceTree)
                && (!CharacterCatalog.isSantaAing($0) || SantaAingCoreTests.macSantaPortraitsInSourceTree)
                && (!CharacterCatalog.isReindeerAing($0) || ReindeerAingCoreTests.macReindeerPortraitsInSourceTree)
        }
        #expect(Set(AppUserAvatarArt.knownIDs) == Set(drawableCatalog), "번들 카탈로그에 초상 없는 캐릭터가 섞였다")
        #expect(directory.knownIDs == Set(AppUserAvatarArt.knownIDs))
        // v0.3.74: 이슬도 소스 트리에 초상이 있으면 하나 더(초상 조회가 그림 저장소 `IsulArt` 를 탄다 — 3D 갈래).
        let isulPortraits = V0374IsulCoreTests.macIsulPortraitsInSourceTree ? 1 : 0
        // v0.3.77: 빼빼로도 소스 트리에 초상이 있으면 하나 더(그림 갈래 전엔 0).
        let peperoPortraits = V0377PeperoCoreTests.macPeperoPortraitsInSourceTree ? 1 : 0
        // v0.3.78: 흑우도 소스 트리에 초상이 있으면 하나 더.
        let hwooPortraits = V0378HwooCoreTests.macHwooPortraitsInSourceTree ? 1 : 0
        let rubyPortraits = V0378RubyCoreTests.macRubyPortraitsInSourceTree ? 1 : 0
        let devPortraits = V0381DevAingCoreTests.macDevPortraitsInSourceTree ? 1 : 0
        let busanPortraits = RegionAingCoreTests.macBusanPortraitsInSourceTree ? 1 : 0
        let seoulPortraits = RegionAingCoreTests.macSeoulPortraitsInSourceTree ? 1 : 0
        let santaPortraits = SantaAingCoreTests.macSantaPortraitsInSourceTree ? 1 : 0
        let reindeerPortraits = ReindeerAingCoreTests.macReindeerPortraitsInSourceTree ? 1 : 0
        #expect(AppUserAvatarArt.knownIDs.count == 7 + (goldPortraits ? 1 : 0) + (rainbowPortraits ? 1 : 0) + cakePortraits + isulPortraits
                    + peperoPortraits + hwooPortraits + rubyPortraits + devPortraits + busanPortraits + seoulPortraits + santaPortraits + reindeerPortraits
                    // 맥 0.4.6: 원격 그림 캐릭터(눈사람 아잉이)는 초상을 묻지 않고 늘 안다(`AppUserAvatarArt.knownIDs` — 받아 둔 초상 또는 아잉 초상).
                    + RemoteArtCharacters.ids.count
                    && AppUserAvatarArt.knownIDs.contains("aing"),
                Comment(rawValue: "아는 캐릭터 \(AppUserAvatarArt.knownIDs) · 금 초상 \(goldPortraits) · 무지개 초상 \(rainbowPortraits)"))
        // 로봇(2026-10-05)은 **폴더만 넣어** 들어온 일곱 번째다 — 카탈로그가 번들 폴더를 실제로 훑는다는 증거다.
        #expect(AppUserAvatarArt.knownIDs.contains("robot"), "로봇이 아는 캐릭터에 없다 — Characters/robot 이 번들에 안 실렸다")
        for id in AppUserAvatarArt.knownIDs {
            #expect(AppUserAvatarArt.portrait(characterID: id) != nil, "\(id) neutral 초상을 못 그린다")
        }
        // 모르는 id 의 초상은 nil — 아잉으로 폴백하지 않는다(그 폴백은 내 캐릭터용 규칙이다).
        #expect(AppUserAvatarArt.portrait(characterID: "dragon") == nil)
        #expect(avFetches(host) == 1)
    }

    @Test(.gomokuDefaultsCleanup)
    func 서버에_함수가_없으면_조용히_빈_표_남은_이니셜_세션_그대로_다음_열기에_캐릭터로() async throws {
        let (store, host, clock) = avStore("404") { call, index in
            guard call.rpc == avRPC else { return nil }
            return index == 0 ? MessageReadFixture.missingFunction(avRPC) : MessageReadStubProtocol.Reply(body: avRowsJSON)
        }
        let before = store.syncMessage
        await store.refreshAppUserCharacters()?.value
        #expect(store.appUserCharacters.characterID(for: avFox) == nil, "404 에 남의 캐릭터가 섰다")
        #expect(store.appUserCharacters.avatar(for: avFox, photoURL: nil, characterHint: nil) == .initials)
        #expect(store.appUserCharacters.count <= 1, "404 인데 표에 남이 들어 있다(내 칸만 허용)")
        #expect(store.session != nil, "404 가 세션을 건드렸다")
        #expect(store.syncMessage == before, "404 가 오류 문구를 올렸다")

        // 서버가 함수를 얻은 뒤: 60초가 지나 팝오버를 열면 다시 묻고 캐릭터가 선다(앱 재시작 없이).
        clock.advance(WorkTimerStore.appUserCharactersRefreshSeconds)
        store.setMenuPresented(true)
        await messageReadWait { avFetches(host) == 2 && store.appUserCharactersInflightSerial == nil }
        #expect(store.appUserCharacters.avatar(for: avFox, photoURL: nil, characterHint: nil) == .character("fox"))
        store.setMenuPresented(false)
    }

    @Test(.gomokuDefaultsCleanup)
    func 갱신은_로그인_직후_한_번과_팝오버_열기의_60초_스로틀뿐_실패도_시도로_센다_실패는_가진_표를_둔다() async throws {
        let (store, host, clock) = avStore("throttle") { call, index in
            guard call.rpc == avRPC else { return nil }
            if index == 1 { return MessageReadStubProtocol.Reply(status: 503, body: #"{"message":"unavailable"}"#) }
            return MessageReadStubProtocol.Reply(body: avRowsJSON)
        }
        await store.refreshAppUserCharacters()?.value
        let loaded = store.appUserCharacters
        #expect(loaded.count == 5)

        // 60초 안의 여닫기 — 다시 묻지 않는다(무료 플랜 — 폴링 금지).
        #expect(store.refreshAppUserCharactersIfStale() == nil)
        clock.advance(WorkTimerStore.appUserCharactersRefreshSeconds - 1)
        #expect(store.refreshAppUserCharactersIfStale() == nil)
        #expect(avFetches(host) == 1)

        // 60초: 다시 묻는다 — 이번엔 5xx. 가진 표를 그대로 둔다(모든 아바타가 이니셜로 깜빡이지 않게).
        clock.advance(1)
        await store.refreshAppUserCharactersIfStale()?.value
        #expect(avFetches(host) == 2)
        #expect(store.appUserCharacters == loaded, "일시 장애가 표를 비웠다")
        #expect(store.session != nil)

        // 실패도 시도다: 곧바로 다시 열어도 묻지 않는다. 60초 뒤에만.
        #expect(store.refreshAppUserCharactersIfStale() == nil)
        clock.advance(WorkTimerStore.appUserCharactersRefreshSeconds)
        await store.refreshAppUserCharactersIfStale()?.value
        #expect(avFetches(host) == 3)
        #expect(store.appUserCharacters == loaded)
    }

    @Test(.gomokuDefaultsCleanup)
    func 떠_있는_조회_위에는_또_쏘지_않는다_로그인_직후_경로도() async throws {
        let gate = MessageReadStubGate()
        defer { gate.open() }
        let (store, host, clock) = avStore("overlap") { call, _ in
            call.rpc == avRPC ? MessageReadStubProtocol.Reply(body: avRowsJSON, gate: gate) : nil
        }
        let first = store.refreshAppUserCharacters()
        #expect(first != nil)
        await messageReadWait { avFetches(host) == 1 }
        clock.advance(WorkTimerStore.appUserCharactersRefreshSeconds * 2)
        #expect(store.refreshAppUserCharacters() == nil, "떠 있는 조회 위에 또 쐈다")
        #expect(store.refreshAppUserCharactersIfStale() == nil, "떠 있는 조회 위에 또 쐈다")
        gate.open()
        await first?.value
        #expect(avFetches(host) == 1)
        #expect(store.appUserCharacters.characterID(for: avFox) == "fox")
    }

    @Test(.gomokuDefaultsCleanup)
    func 표는_통째로_갈아_끼운다_다음_조회에서_빠진_사람은_이니셜로() async throws {
        let (store, _, clock) = avStore("replace") { call, index in
            guard call.rpc == avRPC else { return nil }
            return index == 0
                ? MessageReadStubProtocol.Reply(body: avRowsJSON)
                : MessageReadStubProtocol.Reply(body: #"[{"user_id":"\#(avFox)","character":"shiba"}]"#)
        }
        await store.refreshAppUserCharacters()?.value
        #expect(store.appUserCharacters.characterID(for: avPhoto) == "ghost")
        clock.advance(WorkTimerStore.appUserCharactersRefreshSeconds)
        await store.refreshAppUserCharactersIfStale()?.value
        #expect(store.appUserCharacters.characterID(for: avFox) == "shiba", "바꿔 입은 캐릭터가 반영되지 않았다")
        #expect(store.appUserCharacters.characterID(for: avPhoto) == nil, "숨김 격리 밖으로 옮겨진 사람의 옛 캐릭터가 남았다")
    }

    // MARK: 로그아웃

    @Test(.gomokuDefaultsCleanup)
    func 로그아웃하면_표를_비운다_떠_있던_조회가_늦게_와도_다시_채우지_않고_다음_계정은_자기_표만_본다() async throws {
        let gate = MessageReadStubGate()
        defer { gate.open() }
        let (store, host, clock) = avStore("signout") { call, index in
            guard call.rpc == avRPC else { return nil }
            switch index {
            case 0: return MessageReadStubProtocol.Reply(body: avRowsJSON)
            case 1: return MessageReadStubProtocol.Reply(body: avRowsJSON, gate: gate)
            default:
                return MessageReadStubProtocol.Reply(
                    body: #"[{"user_id":"\#(avNextUser)","character":"squirrel"},{"user_id":"\#(avPlain)","character":"jellyfish"}]"#)
            }
        }
        avSelect("fox", in: store)
        await store.refreshAppUserCharacters()?.value
        #expect(store.appUserCharacters.count == 5)
        #expect(store.appUserCharacters.characterID(for: avMe) == "fox", "내 칸이 이 맥의 착용 선택이 아니다")

        // 60초 뒤 갱신이 떠 있는 채(붙잡음) 로그아웃.
        clock.advance(WorkTimerStore.appUserCharactersRefreshSeconds)
        let late = store.refreshAppUserCharactersIfStale()
        await messageReadWait { avFetches(host) == 2 }
        store.clearPersistedSession()
        #expect(store.session == nil)
        #expect(store.appUserCharacters.isEmpty, "로그아웃했는데 앞 계정의 표가 남았다")
        #expect(store.appUserCharactersLastAttemptAt == nil)
        #expect(store.appUserCharactersInflightSerial == nil)

        // 앞 계정의 늦은 응답: 버린다.
        gate.open()
        await late?.value
        #expect(store.appUserCharacters.isEmpty, "로그아웃 뒤 도착한 앞 계정의 표가 다시 채워졌다")

        // 다음 계정: 로그인 직후 자기 표를 받고, 앞 계정의 칸(나 · 여우)은 따라오지 않는다.
        store.session = SupabaseSession(accessToken: "next-token", refreshToken: nil, userID: avNextUser)
        avSelect("ghost", in: store)
        await store.refreshAppUserCharacters()?.value
        let directory = store.appUserCharacters
        #expect(directory.count == 2)
        // 이 맥의 착용 선택이 내 칸이다(서버 squirrel 보다 이긴다 — 메뉴바·헤더와 같은 캐릭터).
        #expect(directory.characterID(for: avNextUser) == "ghost")
        #expect(directory.characterID(for: avPlain) == "jellyfish")
        #expect(directory.characterID(for: avMe) == nil, "앞 계정의 내 칸이 다음 계정 표에 남았다")
        #expect(directory.characterID(for: avFox) == nil)
    }

    @Test(.gomokuDefaultsCleanup)
    func 취소가_닿지_않은_늦은_응답_창_앞_계정의_표를_쓰지_않고_다음_계정_조회의_진행_표시도_건드리지_않는다() async throws {
        let gate = MessageReadStubGate()
        defer { gate.open() }
        let (store, host, clock) = avStore("late-window") { call, index in
            guard call.rpc == avRPC else { return nil }
            if index >= 2 {
                return MessageReadStubProtocol.Reply(body: #"[{"user_id":"\#(avNextUser)","character":"squirrel"}]"#, gate: gate)
            }
            return MessageReadStubProtocol.Reply(body: avRowsJSON)
        }
        await store.refreshAppUserCharacters()?.value
        // 앞 계정의 조회가 떠난 순간의 순번·세대를 찍는다(응답은 정상으로 끝난다).
        clock.advance(WorkTimerStore.appUserCharactersRefreshSeconds)
        let departed = store.refreshAppUserCharactersIfStale()
        let departedSerial = store.appUserCharactersSerial
        let departedGeneration = store.sessionGeneration
        await departed?.value
        let lateRows = [AppUserCharacterRow(userId: avFox, character: "fox"), AppUserCharacterRow(userId: avNextUser, character: "ghost")]

        // 로그아웃이 먼저 돌았다 — 그 뒤 메인 액터에 도착한 앞 계정의 응답은 버린다.
        store.clearPersistedSession()
        store.finishAppUserCharacters(lateRows, serial: departedSerial, generation: departedGeneration)
        #expect(store.appUserCharacters.isEmpty, "로그아웃 뒤 앞 계정의 표가 들어왔다")

        // 다음 계정의 조회가 떠 있는 동안 앞 조회의 끝이 와도 진행 표시를 풀지 않는다.
        store.session = SupabaseSession(accessToken: "next-token", refreshToken: nil, userID: avNextUser)
        let next = store.refreshAppUserCharacters()
        await messageReadWait { avFetches(host) == 3 }
        #expect(store.appUserCharactersInflightSerial != nil)
        store.finishAppUserCharacters(nil, serial: departedSerial, generation: departedGeneration)
        store.finishAppUserCharacters(lateRows, serial: departedSerial, generation: departedGeneration)
        #expect(store.appUserCharactersInflightSerial != nil, "앞 계정 조회의 끝이 다음 계정 조회의 진행 표시를 풀었다")
        #expect(store.appUserCharacters.characterID(for: avFox) == nil, "앞 계정의 표가 다음 계정 화면에 들어왔다")

        gate.open()
        await next?.value
        #expect(store.appUserCharactersInflightSerial == nil)
        #expect(store.appUserCharacters.characterID(for: avFox) == nil)
        // 서버는 squirrel 이라지만 내 칸은 이 맥의 착용 선택(여기선 기본 = 아잉)이다.
        #expect(store.appUserCharacters.characterID(for: avNextUser) == "aing")
    }

    // MARK: 내 착용

    @Test(.gomokuDefaultsCleanup)
    func 내가_캐릭터를_바꾸면_내_칸은_즉시_저장_전에_떠난_조회가_옛_값으로_늦게_와도_되돌리지_않는다() async throws {
        let gate = MessageReadStubGate()
        defer { gate.open() }
        let (store, host, clock) = avStore("equip") { call, index in
            if call.rpc == avRPC {
                // 서버는 아직 나를 null(아잉)이라고 답한다.
                return index == 0
                    ? MessageReadStubProtocol.Reply(body: avRowsJSON)
                    : MessageReadStubProtocol.Reply(body: avRowsJSON, gate: gate)
            }
            if call.rpc == "set_character" { return MessageReadStubProtocol.Reply(body: #"{"status":"ok"}"#) }
            return nil
        }
        await store.refreshAppUserCharacters()?.value
        #expect(store.appUserCharacters.characterID(for: avMe) == "aing")

        // 표 조회가 떠 있는 채 시바를 입는다(선택기 = choose → onChosen(pushSelectedCharacter) 한 동기 구간).
        clock.advance(WorkTimerStore.appUserCharactersRefreshSeconds)
        let inflight = store.refreshAppUserCharactersIfStale()
        await messageReadWait { avFetches(host) == 2 }
        avSelect("shiba", in: store)
        store.pushSelectedCharacter(announcesFailure: true)
        #expect(store.appUserCharacters.characterID(for: avMe) == "shiba", "착용 직후 내 칸이 그대로다")
        #expect(avFetches(host) == 2, "내 칸을 고치려고 표 전체를 다시 물었다")

        gate.open()
        await inflight?.value
        #expect(store.appUserCharacters.characterID(for: avMe) == "shiba", "저장 전에 떠난 조회가 방금 입은 캐릭터를 아잉으로 되돌렸다")
        #expect(store.appUserCharacters.characterID(for: avFox) == "fox", "남의 칸은 새 표 그대로")

        // 서버가 not_owned 로 거절해 아잉으로 되돌리면 내 칸도 즉시 아잉.
        store.revertCharacterToDefault()
        #expect(store.appUserCharacters.characterID(for: avMe) == "aing")
    }

    @Test(.gomokuDefaultsCleanup)
    func 폰에서_바꾼_캐릭터를_따르면_내_칸도_같은_캐릭터로() async throws {
        let (store, _, _) = avStore("adopt") { call, _ in
            if call.rpc == avRPC { return MessageReadStubProtocol.Reply(body: avRowsJSON) }
            if call.path == "/rest/v1/profiles", call.url.query?.contains("character") == true {
                return MessageReadStubProtocol.Reply(body: #"[{"character":"jellyfish"}]"#)
            }
            return nil
        }
        store.defaults.set(true, forKey: CharacterSyncDecision.migrationDefaultsKey)
        await store.refreshAppUserCharacters()?.value
        #expect(store.appUserCharacters.characterID(for: avMe) == "aing")
        await store.syncEquippedCharacterFromServer(reason: .signIn)?.value
        #expect(CharacterSelection(defaults: store.characterDefaults, catalog: CheckCharacter3DScene.catalog).selectedID == "jellyfish")
        #expect(store.appUserCharacters.characterID(for: avMe) == "jellyfish", "메뉴바는 해파리인데 내 아바타는 아잉이다")
    }
}

// MARK: - 판정(맥의 힌트 규칙)

@Suite struct V0335AvatarCharacterRuleTests {
    @Test func 오목_행의_착용값은_표가_그_사람을_모를_때만_아는_캐릭터일_때만_쓴다() throws {
        let directory = AppUserCharacterDirectory(
            knownIDs: ["aing", "fox", "ghost", "jellyfish", "shiba", "squirrel"],
            rows: [AppUserCharacterRow(userId: avFox, character: "fox"),
                   AppUserCharacterRow(userId: avPlain, character: nil)]
        )
        let photo = try #require(URL(string: "https://x.invalid/p.jpg"))
        // 표가 아는 사람은 표가 이긴다(팝오버와 오목 창이 같은 사람을 다른 캐릭터로 그리지 않게).
        #expect(directory.avatar(for: avFox, photoURL: nil, characterHint: "ghost") == .character("fox"))
        #expect(directory.avatar(for: avPlain, photoURL: nil, characterHint: "ghost") == .character("aing"))
        // 표가 모르는 사람: 아는 캐릭터 힌트면 그 캐릭터(공백은 걷는다).
        #expect(directory.avatar(for: avStranger, photoURL: nil, characterHint: "jellyfish") == .character("jellyfish"))
        #expect(directory.avatar(for: avStranger, photoURL: nil, characterHint: " shiba ") == .character("shiba"))
        #expect(directory.avatar(for: avStranger, photoURL: photo, characterHint: "jellyfish")
                == .photo(photo, fallbackCharacterID: "jellyfish"))
        // nil 은 아잉으로 접지 않는다('안 골랐다'와 '칸을 안 실었다'를 못 가른다) · 모르는 id 도 이니셜.
        #expect(directory.avatar(for: avStranger, photoURL: nil, characterHint: nil) == .initials)
        #expect(directory.avatar(for: avStranger, photoURL: nil, characterHint: "   ") == .initials)
        #expect(directory.avatar(for: avStranger, photoURL: nil, characterHint: "dragon") == .initials)
        #expect(directory.avatar(for: avStranger, photoURL: photo, characterHint: "dragon")
                == .photo(photo, fallbackCharacterID: nil))
    }
}

// MARK: - 화면 배선(소스 계약 — 주석을 걷어내고 본다)

@Suite struct V0335AvatarCharacterSourceTests {
    /// `Sources/check` 에서 `name(` 호출 전부(선언·다른 이름의 일부 제외) — (파일, 호출 본문). 공백은 한 칸으로 접혀 있다.
    static func calls(of name: String) throws -> [(file: String, text: String)] {
        var out: [(file: String, text: String)] = []
        for (file, code) in try V0325TooltipTests.strippedSources() {
            let chars = Array(code)
            let needle = Array(name + "(")
            var i = 0
            while i + needle.count <= chars.count {
                guard Array(chars[i..<(i + needle.count)]) == needle else { i += 1; continue }
                let before = i > 0 ? chars[i - 1] : " "
                if before.isLetter || before.isNumber || before == "_" || before == "." { i += 1; continue }
                var depth = 0
                var j = i + needle.count - 1
                while j < chars.count {
                    if chars[j] == "(" { depth += 1 }
                    if chars[j] == ")" { depth -= 1; if depth == 0 { break } }
                    j += 1
                }
                out.append((file: file, text: String(chars[i...min(j, chars.count - 1)])))
                i = j
            }
        }
        return out.sorted { $0.file < $1.file }
    }

    @Test func 모든_사람_아바타_호출부가_사용자_id를_넘긴다() throws {
        let avatars = try Self.calls(of: "CheckAvatarView")
        // 19 호출부 + EditableAvatarView 안의 1(0.3.41 에 오목 순위 행이 하나 늘었다).
        // 0.3.44: 체스 창이 다섯 자리를 더했다(로비 상대 줄 · 받은/보낸 신청 · 순위 행 · 지금 대결 중). 줄면 호출부가
        // 사라졌거나 검사가 헛돈다 — **새 창을 더하면 이 숫자도 같이 올린다**(안 올리면 '지우는 것'이 초록으로 가는 길이 된다).
        // 0.3.60: 1:1 테트리스 창이 여섯 자리를 더했다(로비 상대 줄 · 받은 신청 · 순위 행 · 지금 대결 중 둘 · 대결 상대 카드).
        // 0.3.69: 아잉 큐브 창이 일곱 자리를 더했다(아래 `rummy` 필터가 자리마다 그 사람 id 와 착용값을 되묻는다).
        // 2026-10-30: 확성기 배너 카드가 한 자리를 더했다(보낸 사람 얼굴). 31 + 7 + 1.
        // 아잉 뒤집기 창이 다섯 자리를 더했다(로비 상대 줄 · 순위 행 · 지금 대결 중 둘 · 받은 신청). 39 + 5 — 아래 `reversi` 필터가
        // 자리마다 그 사람 id 와 착용값을 되묻는다.
        // 아잉 마작 창이 다섯 자리를 더했다(로비 사람 줄 · 순위 행 · 초대/공개 방 카드 방장 · 탁자 자리 · 판 결과 줄). 44 + 5 — 아래
        // `mahjong` 필터가 자리마다 그 사람 id 와 착용값을 되묻는다.
        // 1:1 길건너 창이 여섯 자리를 더했다(로비 상대 줄 · 순위 행 · 받은 신청 · 경주 띠 나/상대 · 결과 카드 상대). 49 + 6 — 아래
        // `crossyDuel` 필터가 자리마다 그 사람 id 와 착용값을 되묻는다(CD/SPEC.md §9.5 #23).
        // 1:1 알까기 v2 로비가 다섯 자리를 더했다(상대 줄 · 순위 행 · 지금 대결 중 둘 · 받은 신청 — AlkkagiPanelLobby.swift,
        // alkkagi/v2 SPEC §5.3). 55 + 5 — 판 · 결과 · 관전 카드는 공용 `BoardGamePlayerCard` 를 쓴다.
        // 1:1 대기방 로비(여섯 게임 공용 부품)가 한 자리를 더했다(방 줄의 방장 얼굴 — DuelRoomsLobby.swift). 60 + 1 — 아래
        // `duelRooms` 필터가 방장 id 와 착용값을 되묻는다(방 id 로 대신 그리면 남의 캐릭터가 선다).
        // 지난 확성기 페이지(2026-11-11)가 한 자리를 더했다(줄마다 보낸 사람 얼굴 — CheckMegaphoneFeedPanel.swift). 61 + 1 — 아래
        // `megaphoneFeed` 필터가 보낸 사람 id · 사진을 되묻는다(서버 줄에 착용값이 없어 캐릭터는 팝오버 루트의 표가 정한다).
        // 그룹 화면(그룹 개편 M4 — CheckGroupScreens.swift)이 두 자리를 더했다(받은 가입 요청 줄 · 그룹원 관리 줄). 62 + 2 — 아래
        // `groupScreens` 필터가 자리마다 그 사람 id 와 착용값을 되묻는다(요청 줄은 그룹 밖 사람이라 별명 · 캐릭터만 온다, 계약 §13-6 I).
        // 그룹 대화방(그룹 개편 M4 화면 2 — CheckGroupChatView.swift)이 한 자리를 더했다(글 줄의 보낸 사람 얼굴). 64 + 1 — 아래
        // `groupChat` 필터가 보낸 사람 id · 사진 · 착용값을 되묻는다(탈퇴한 사람 글은 from 이 null 이라 id 도 nil — 이니셜만).
        // 사람 프로필 카드(2026-12-05 — CheckPersonProfileCard.swift)가 한 자리를 더했다(카드 머리 얼굴). 65 + 1 — 아래
        // `profileCard` 필터가 그 사람 id · 착용값을 되묻는다.
        // 0.4.3 그룹 사진 보기(2026-12-06): 팀 리그 줄이 사람 얼굴(CheckAvatarView, userID: nil)에서 그룹 표지(`GroupPhotoBadge`)로 옮겼다. 66 − 1.
        // 0.4.4 얼굴 규칙(2026-12-06 결재 #d_ZyQZSTg31DEm "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터"): 판 위 자리 여섯
        // (테트리스 상대 열 · 큐브/마작 자리 카드 · 길건너 띠 나/상대 · 대국 중 상대 카드)을 무대 부품으로 옮겼다. 65 − 6 = 59.
        // 위 '결과 카드 상대'는 실제로 대국 중 상대 카드였다. 무대 부품 호출은 `FaceRuleStageTests` 가 따로 센다(게임을 더하는 팀과
        // 이 숫자가 병합 때 부딪히지 않게 — 게임 창이 로비 줄을 더하면 이 숫자만 올린다).
        // 맥 0.4.5 그룹 대화방 '@이름' 고르기 목록(CheckGroupChatMentionViews.swift)이 한 자리를 더했다(고르기 줄의 그룹원 얼굴). 59 + 1.
        // 맥 0.4.5 설정 창(왼쪽 목차): 목차 머리 '나' 줄 · 프로필 칸 사진 줄이 내 얼굴을 그린다. 60 + 2 = 62.
        // 맥 0.4.6 언덕 드라이브 1:1 창 로비(HillDuelPanel.swift)가 세 자리를 더했다(신청할 사람 줄 · 받은 신청 · 보낸 신청). 62 + 3 = 65 — 판 무대 ·
        // 결과는 얼굴 규칙(12-06)대로 캐릭터(HillDuelCharacterFace)라 이 셈에 없다. 아래 `hillDuel` 필터가 자리마다 그 사람 id · 착용값을 되묻는다.
        // 아잉 박치기 축구 1:1 로비 칸(BumpSoccerDuelPanel.swift)이 세 자리를 더했다(신청할 사람 줄 · 받은 신청 · 보낸 신청). 65 + 3 — 판 무대 ·
        // 옆 카드는 얼굴 규칙(12-06)대로 캐릭터라 이 셈에 없다. 아래 `bumpSoccerDuel` 필터가 자리마다 그 사람 id · 착용값을 되묻는다.
        // 맥 0.4.6 그룹 대화방 반응 '누른 사람' 카드(CheckChatReactionViews.swift)가 한 자리를 더했다(줄마다 누른 사람 얼굴). 68 + 1 — 아래
        // `reactionPeople` 필터가 그 사람 id · 사진 · 착용값을 되묻는다.
        // 맥 0.4.7 대기창 공용 부품(DuelLobbyKit.swift — DuelLobbyFace)이 한 자리를 더했다(대기창 줄 얼굴 한 곳 — 윷 · 줄다리기 대기창이 먼저 쓴다).
        // 69 + 1 — 아래 `lobbyKit` 필터가 그 사람 id · 사진 · 착용값을 되묻는다.
        // 아잉 뒤집기 대기창이 같은 얼굴로 옮기며 로비 다섯 자리(상대 줄 · 순위 행 · 대결 줄 두 사람 · 받은 신청 카드)를 덜었다(67 − 5 = 62).
        // 1:1 길건너 대기창이 같은 얼굴로 옮기며 로비 세 자리(상대 줄 · 순위 행 · 받은 신청 카드)를 덜었다(62 − 3 = 59).
        // 맥 0.4.7 대기창 한 모양(#d_OXH1glyynva3): 체스(다섯 자리) · 알까기(다섯 자리) 대기창 얼굴이 공용 `DuelLobbyFace`
        // (DuelLobbyKit.swift — CheckAvatarView 한 자리)로 옮겼다. 69 − 5 − 5 + 1 = 60. 아래 `duelLobbyKit` 필터가 공용 얼굴이 받은 id ·
        // 사진 · 착용값을 그대로 넘기는지 되묻고, 게임마다 얼굴이 그 사람 id · 착용값을 넘기는지는 그 게임 시험이 되묻는다
        // (알까기 `V03xxAlkkagiPanelRenderTests.copyAndSourceContracts`). 다음 게임 대기창이 옮겨 오면 이 숫자를 같이 내린다.
        // 언덕 드라이브 1:1 대기창(세 자리 — 상대 줄 · 받은 신청 · 보낸 신청)도 공용 `DuelLobbyFace` 로 옮겼다. 60 − 3 = 57 — 자리마다
        // 그 사람 id · 착용값을 넘기는지는 `V0407HillLobbyRenderTests.facesPassIdAndCharacter` 가 되묻는다.
        // 아잉 박치기 축구 대기창(세 자리 — 상대 줄 · 받은 신청 · 보낸 신청)도 공용 `DuelLobbyFace` 로 옮겼다. 57 − 3 = 54 — 자리마다
        // 그 사람 id · 착용값을 넘기는지는 `V0407BumpSoccerLobbyRenderTests.facesPassIdAndCharacter` 가 되묻는다.
        // 맥 0.4.7 대기창 한 모양: 공용 부품(DuelLobbyKit.swift `DuelLobbyFace`)이 한 자리를 더했다(69 + 1). 1:1 테트리스 대기창이
        // 로비 얼굴 다섯 자리(상대 줄 · 받은 신청 · 순위 행 · 지금 대결 중 둘)를 그 공용 얼굴로 옮겼다 — 70 − 5 = 65. 옮긴 자리는
        // `tetrisLobbyFace` 한 곳이 그 사람 id · 사진 · 착용값을 넘긴다(아래 `userID:` 검사는 공용 얼굴의 한 자리가 받는다).
        // 아잉 마작 대기창이 로비 얼굴 세 자리(사람 줄 · 순위 행 · 초대/공개 방 방장)를 공용 얼굴로 옮겼다 — 65 − 3 = 62
        // (`mahjongLobbyFace` · `mahjongMyFace` 한 곳 — V0407MahjongLobbyRenderTests 가 자리마다 되묻는다).
        // 아잉 큐브 대기창이 로비 얼굴 다섯 자리(사람 줄 · 순위 행 · 탁자 의자 · 초대/공개 방 카드 방장 · 그 카드의 앉은 사람)를 공용 얼굴로
        // 옮겼다 — 62 − 5 = 57(`rummyLobbyFace` · `rummyMyFace` 한 곳 — V0407RummyLobbyRenderTests 가 자리마다 되묻는다).
        #expect(avatars.count == 30, "CheckAvatarView( 호출 \(avatars.count)곳: \(avatars.map(\.file))")
        let lobbyKit = avatars.filter { $0.file == "DuelLobbyKit.swift" }
        #expect(lobbyKit.count == 1, "\(lobbyKit.map(\.text))")
        #expect(lobbyKit.allSatisfy { $0.text.contains("userID: userID") && $0.text.contains("avatarURL: avatarURL")
            && $0.text.contains("characterHint: characterHint") }, "대기창 줄 얼굴이 그 사람 id · 사진 · 착용값을 안 넘긴다")
        let reactionPeople = avatars.filter { $0.file == "CheckChatReactionViews.swift" }
        #expect(reactionPeople.count == 1, "\(reactionPeople.map(\.text))")
        #expect(reactionPeople.first.map { $0.text.contains("userID: person.userId") && $0.text.contains("avatarURL: person.avatarUrl")
            && $0.text.contains("characterHint: person.character") } == true, "누른 사람 줄이 그 사람 id · 사진 · 착용값을 안 넘긴다")
        let settingsFaces = avatars.filter { $0.file == "CheckSettingsChrome.swift" || $0.file == "CheckSettingsView.swift" }
        #expect(settingsFaces.count == 2, "\(settingsFaces.map(\.text))")
        #expect(settingsFaces.allSatisfy { $0.text.contains("userID: store.session?.userID") && $0.text.contains("avatarURL: store.settingsMyAvatarURL") },
                "설정 창의 내 얼굴이 내 id · 사진을 안 넘긴다")
        // 박치기 축구 1:1 대기창 얼굴은 0.4.7 부터 공용 `DuelLobbyFace`(위 `duelLobbyKit`) — 이 파일이 직접 그리는 자리는 없다.
        let bumpSoccerDuel = avatars.filter { $0.file == "BumpSoccerDuelPanel.swift" || $0.file == "BumpSoccerPanel.swift" }
        #expect(bumpSoccerDuel.isEmpty, "\(bumpSoccerDuel.map(\.text))")
        let profileCard = avatars.filter { $0.file == "CheckPersonProfileCard.swift" }
        #expect(profileCard.count == 1, "\(profileCard.map(\.text))")
        #expect(profileCard.first.map { $0.text.contains("userID: card.userID") && $0.text.contains("characterHint: card.characterHint") } == true,
                "프로필 카드가 그 사람 id · 착용값을 안 넘긴다")
        // 언덕 1:1 대기창 얼굴은 0.4.7 부터 공용 `DuelLobbyFace`(위 `duelLobbyKit`) — 이 파일이 직접 그리는 자리는 없다.
        let hillDuel = avatars.filter { $0.file == "HillDuelPanel.swift" }
        #expect(hillDuel.isEmpty, "\(hillDuel.map(\.text))")
        let groupChat = avatars.filter { $0.file == "CheckGroupChatView.swift" }
        #expect(groupChat.count == 1, "\(groupChat.map(\.text))")
        // F16(12-08): 탈퇴한 보낸 사람은 `DeletedPersonFace` 가 열쇠 · 사진 · 착용값을 비운다('탈' 이니셜 원) — 그 밖에는 그 사람 id · 착용값 그대로.
        #expect(groupChat.first.map { $0.text.contains("userID: DeletedPersonFace.lookupUserID(message.from?.userId,")
                    && $0.text.contains("characterHint: deleted ? nil : message.from?.character") } == true,
                "대화방 글 줄이 보낸 사람 id · 착용값을 안 넘긴다")
        let groupScreens = avatars.filter { $0.file == "CheckGroupScreens.swift" }
        #expect(groupScreens.count == 2, "\(groupScreens.map(\.text))")
        #expect(groupScreens.contains { $0.text.contains("userID: request.user?.userId") && $0.text.contains("characterHint: request.user?.character") },
                "가입 요청 줄이 그 사람 id · 착용값을 안 넘긴다")
        #expect(groupScreens.contains { $0.text.contains("userID: member.userId") && $0.text.contains("characterHint: member.character") },
                "그룹원 관리 줄이 그 사람 id · 착용값을 안 넘긴다")
        for call in avatars {
            #expect(call.text.contains("userID:"), "\(call.file): \(call.text) — 사용자 id 없이 그리면 그 자리만 이니셜로 남는다")
        }
        let nils = avatars.filter { $0.text.contains("userID: nil") }
        #expect(nils.isEmpty, "사람 자리에 userID: nil 이 있다: \(nils.map(\.text))")

        // 자리마다 **그 사람의** id 다(엉뚱한 칸을 넘기면 남의 캐릭터가 선다).
        let expected: [(String, String)] = [
            // F16(12-08): 1:1 머리 · 받은 말풍선 얼굴은 탈퇴한 상대면 `DeletedPersonFace` 가 열쇠를 비운다 — 그 밖에는 그 사람 id 그대로.
            ("CheckMessageView.swift", "userID: DeletedPersonFace.lookupUserID(store.selectedMessagePeerID,"),
            ("CheckMessageView.swift", "userID: DeletedPersonFace.lookupUserID(entry.peerUserID,"),
            ("CheckBlockReportViews.swift", "userID: person.userID"),
            ("MiniGamePanel.swift", "userID: winner.userID"),
            ("MiniGamePanel.swift", "userID: entry.userID"),
            ("CheckReportAdminView.swift", "userID: report.reporterID"),
            ("CheckReportAdminView.swift", "userID: report.targetID"),
            ("CheckFeedbackView.swift", "userID: report.userID"),
            ("CheckMenuView.swift", "userID: message.fromUserID, avatarURL: message.fromAvatarURL"),
            ("CheckComponents.swift", "userID: userID"),
            ("CheckAvatarView.swift", "userID: userID"),
        ]
        for (file, needle) in expected {
            #expect(avatars.contains { $0.file == file && $0.text.contains(needle) }, "\(file) 에 \(needle) 가 없다")
        }
        // 순위판(토큰)과 콕 찌르기 목록 — 같은 모양 둘.
        #expect(avatars.filter { $0.file == "CheckMenuView.swift" && $0.text.contains("userID: entry.userID") }.count == 2)
        // 오목 세 자리(0.4.7): 관전 열의 보낸 신청 · 받은 신청 카드 · 결과 머리. 대기창 줄(상대 · 받은/보낸 신청 · 대결 · 순위)은 0.4.7 부터
        // 공용 대기창 얼굴(`DuelLobbyFace` — DuelLobbyKit.swift 의 한 자리)을 오목 얼굴 `GomokuLobbyFace` 하나로 지난다. 6 − 3.
        // 행이 이미 받은 착용값도 함께 넘긴다.
        let gomoku = avatars.filter { $0.file == "GomokuPanel.swift" }
        #expect(gomoku.count == 3, "\(gomoku.map(\.text))")
        for call in gomoku {
            #expect(call.text.contains("characterHint:"), "오목 \(call.text) 가 행의 착용값을 버린다")
        }
        #expect(gomoku.filter { $0.text.contains("userID: invite.peer.id") && $0.text.contains("characterHint: invite.peer.characterID") }.count == 2)
        #expect(gomoku.filter { $0.text.contains("userID: match.opponent.id") && $0.text.contains("characterHint: match.opponent.characterID") }.count == 1)
        // 대기창 줄 — 오목 얼굴이 그 사람의 id · 사진 · 착용값을 공용 얼굴에 넘기고, 순위 행도 그 얼굴을 쓴다(착용 캐릭터를 버리고 이니셜만
        // 그려도 초록이 되지 않게 자리마다 되묻는다).
        let gomokuLobbyFace = try Self.calls(of: "DuelLobbyFace").filter { $0.file == "GomokuPanel.swift" }
        #expect(gomokuLobbyFace.count == 1 && gomokuLobbyFace.allSatisfy {
            $0.text.contains("userID: user.id") && $0.text.contains("avatarURL: user.avatarURL") && $0.text.contains("characterHint: user.characterID")
        }, "오목 대기창 얼굴이 그 사람 id · 사진 · 착용값을 안 넘긴다: \(gomokuLobbyFace.map(\.text))")
        let gomokuRows = try Self.calls(of: "GomokuLobbyFace").filter { $0.file == "GomokuPanel.swift" }.map(\.text)
        for row in ["user: user,", "user: invite.peer", "user: live.a,", "user: live.b,", "user: entry.user"] {
            #expect(gomokuRows.contains { $0.contains(row) }, "오목 대기창 줄이 그 줄의 사람을 얼굴에 안 넘긴다: \(row) — \(gomokuRows)")
        }

        // 아잉 큐브: 결과 줄 한 자리(판 자리는 0.4.4 얼굴 규칙으로 무대 부품 — `FaceRuleStageTests`). 0.4.7 대기창의 다섯 자리(사람 줄 ·
        // 순위 행 · 탁자 자리 줄(옛 의자) · 받은 초대/공개 탁자 방장 · 앉은 사람)는 공용 얼굴(`DuelLobbyFace`)로 옮겼다 — 아래에서 그 배선을
        // 자리마다 되묻는다(한 자리가 남의 id 나 착용값 없이 그려도 초록이 되지 않게).
        let rummy = avatars.filter { $0.file.hasPrefix("Rummy") }
        #expect(rummy.count == 1, "\(rummy.map(\.text))")
        for call in rummy {
            #expect(call.text.contains("characterHint:"), "아잉 큐브 \(call.text) 가 행의 착용값을 버린다")
        }
        #expect(rummy.contains { $0.file == "RummyPanelResult.swift" && $0.text.contains("userID: seat.userId.uuidString.lowercased()")
                                 && $0.text.contains("characterHint: seat.character") }, "RummyPanelResult.swift 에 id · 착용값 짝이 없다")
        let lobbyCode = try #require(try V0325TooltipTests.strippedSources()["RummyPanelLobby.swift"])
        let rummyFaces: [(String, String)] = [
            ("userID: user.id.uuidString.lowercased(),", "characterHint: user.character,"),
            ("userID: row.id.uuidString.lowercased(),", "characterHint: row.character)"),
            ("userID: host?.id.uuidString.lowercased(),", "characterHint: host?.character)"),
            ("userID: seat.userId.uuidString.lowercased(),", "characterHint: seat.character)"),
        ]
        for (id, hint) in rummyFaces {
            #expect(lobbyCode.contains(id) && lobbyCode.contains(hint), "아잉 큐브 대기창 얼굴에 \(id) · \(hint) 짝이 없다")
        }
        // 탁자 자리 줄의 id 는 그 자리 사람의 것이다(나 = 세션 id, 남 = 자리 user_id) — 엉뚱한 칸을 넘기면 남의 캐릭터가 선다.
        let roomCode = try #require(try V0325TooltipTests.strippedSources()["RummyPanelRoom.swift"])
        #expect(roomCode.contains("rummyMyFace(me, userID: scene.myUserID, server: line.seat)"))
        #expect(roomCode.contains("rummyLobbyFace(seat: seat)"))

        // 아잉 뒤집기(0.4.7): 대기창 줄(상대 · 받은/보낸 신청 · 대결 두 사람 · 순위)은 공용 대기창 얼굴(`DuelLobbyFace` — DuelLobbyKit.swift 의
        // 한 자리)을 뒤집기 얼굴 `ReversiLobbyFace` 하나로 지난다 — `CheckAvatarView(` 직접 호출은 0 이다(판 · 관전 카드는 캐릭터 초상).
        // 숫자만 내리면 한 줄이 남의 id 나 착용값 없이 그려도 초록이라, 얼굴이 그 사람의 id · 사진 · 착용값을 넘기는지와 줄마다 그 줄의
        // 사람을 얼굴에 넘기는지를 되묻는다.
        let reversi = avatars.filter { $0.file.hasPrefix("Reversi") }
        #expect(reversi.isEmpty, "\(reversi.map(\.text))")
        let reversiLobbyFace = try Self.calls(of: "DuelLobbyFace").filter { $0.file == "ReversiPanelLobby.swift" }
        #expect(reversiLobbyFace.count == 1 && reversiLobbyFace.allSatisfy {
            $0.text.contains("userID: user.id") && $0.text.contains("avatarURL: user.avatarURL") && $0.text.contains("characterHint: user.characterID")
        }, "뒤집기 대기창 얼굴이 그 사람 id · 사진 · 착용값을 안 넘긴다: \(reversiLobbyFace.map(\.text))")
        let reversiRows = try Self.calls(of: "ReversiLobbyFace").filter { $0.file == "ReversiPanelLobby.swift" }.map(\.text)
        for row in ["user: user,", "user: invite.peer", "user: outgoing.peer", "user: live.a,", "user: live.b,", "user: entry.user"] {
            #expect(reversiRows.contains { $0.contains(row) }, "뒤집기 대기창 줄이 그 줄의 사람을 얼굴에 안 넘긴다: \(row) — \(reversiRows)")
        }

        // 아잉 마작 한 자리: 판 결과 줄(탁자 자리는 0.4.4 무대 부품). 0.4.7 대기창의 사람 줄 · 순위 행 · 초대/공개 방 방장 · 내 방 자리는
        // 공용 얼굴(`DuelLobbyFace`)을 부르는 `mahjongLobbyFace` 한 곳으로 옮겼다 — 그 자리마다의 id · 착용값은
        // `V0407MahjongLobbyRenderTests.lobbyFacesCarryTheirOwnPerson` 가 되묻는다.
        let mahjong = avatars.filter { $0.file.hasPrefix("Mahjong") }
        #expect(mahjong.count == 1, "\(mahjong.map(\.text))")
        let mahjongIDs: [(String, String, String)] = [
            ("MahjongPanelResult.swift", "userID: seat.user?.userId,", "characterHint: seat.user?.character"),
        ]
        for (file, id, hint) in mahjongIDs {
            #expect(mahjong.contains { $0.file == file && $0.text.contains(id) && $0.text.contains(hint) }, "\(file) 에 \(id) · \(hint) 짝이 없다")
        }
        // 1:1 길건너(0.4.7): 대기창 줄(상대 · 받은/보낸 신청 · 순위)은 공용 대기창 얼굴(`DuelLobbyFace`)을 길건너 얼굴 `CrossyDuelLobbyFace`
        // 하나로 지난다 — `CheckAvatarView(` 직접 호출은 0 이다(경주 띠 둘 · 대국 중 상대 카드는 0.4.4 무대 부품). 숫자만 내리면 한 줄이
        // 남의 id 나 착용값 없이 그려도 초록이라, 얼굴이 그 사람의 id · 사진 · 착용값을 넘기는지와 줄마다 그 줄의 사람을 얼굴에 넘기는지를 되묻는다.
        let crossyDuel = avatars.filter { $0.file.hasPrefix("CrossyDuel") }
        #expect(crossyDuel.isEmpty, "\(crossyDuel.map(\.text))")
        let crossyLobbyFace = try Self.calls(of: "DuelLobbyFace").filter { $0.file == "CrossyDuelPanelLobby.swift" }
        #expect(crossyLobbyFace.count == 1 && crossyLobbyFace.allSatisfy {
            $0.text.contains("userID: user.id") && $0.text.contains("avatarURL: user.avatarURL") && $0.text.contains("characterHint: user.characterID")
        }, "길건너 대기창 얼굴이 그 사람 id · 사진 · 착용값을 안 넘긴다: \(crossyLobbyFace.map(\.text))")
        let crossyRows = try Self.calls(of: "CrossyDuelLobbyFace").filter { $0.file == "CrossyDuelPanelLobby.swift" }.map(\.text)
        for row in ["user: user,", "user: invite.peer", "user: entry.user"] {
            #expect(crossyRows.contains { $0.contains(row) }, "길건너 대기창 줄이 그 줄의 사람을 얼굴에 안 넘긴다: \(row) — \(crossyRows)")
        }
        // 1:1 대기방 한 자리: 방 줄의 방장 얼굴 — 방장 id · 방장 착용값(방 id 로 대신하지 않는다).
        let duelRooms = avatars.filter { $0.file == "DuelRoomsLobby.swift" }
        #expect(duelRooms.count == 1, "\(duelRooms.map(\.text))")
        #expect(duelRooms.allSatisfy { $0.text.contains("userID: room.host?.userID,") && $0.text.contains("characterHint: room.host?.character")
            && !$0.text.contains("room.id") }, "\(duelRooms.map(\.text))")
        // 지난 확성기 한 자리: 줄의 보낸 사람 — 그 사람 id · 사진(서버 `sender_id` · `sender_avatar_url`. 착용값 칸은 서버에 없다).
        let megaphoneFeed = avatars.filter { $0.file == "CheckMegaphoneFeedPanel.swift" }
        #expect(megaphoneFeed.count == 1, "\(megaphoneFeed.map(\.text))")
        #expect(megaphoneFeed.allSatisfy { $0.text.contains("userID: item.senderID,") && $0.text.contains("avatarURL: item.senderAvatarURL,") },
                "\(megaphoneFeed.map(\.text))")

        // 내 프로필 편집(EditableAvatarView)도 같은 규칙 · 팀원 행은 그 팀원의 id 를 싣는다.
        let editable = try Self.calls(of: "EditableAvatarView")
        #expect(editable.count == 1 && editable.allSatisfy { $0.text.contains("userID: userID") }, "\(editable)")
        let memberRows = try Self.calls(of: "TeamMemberRow").filter { $0.file == "CheckMenuView.swift" }
        #expect(memberRows.contains { $0.text.contains("userID: member.id") }, "팀원 행이 id 를 안 넘긴다")
    }

    /// 사진 → 캐릭터 순서는 **사진을 넘겨야** 선다. 사진을 빠뜨린 사람 자리는 사진을 올린 사람도 그 자리에서만 캐릭터(대개 아잉)로
    /// 세운다 — 이니셜 시절엔 '정보 없음'으로 읽혔지만 이제는 **틀린 얼굴**이다(2026-09-20 검증: 콕 찌르기 '최근 받은 메시지' 줄).
    /// 사진 칸이 없던 유일한 자리(사람이 아닌 팀 리그 줄)는 0.4.3 부터 그룹 표지(`GroupPhotoBadge`)다 — 이제 빠진 곳이 없다.
    @Test func 사람_아바타_호출부는_전부_사진도_넘긴다() throws {
        let avatars = try Self.calls(of: "CheckAvatarView")
        let withoutPhoto = avatars.filter { !$0.text.contains("avatarURL:") }
        #expect(withoutPhoto.isEmpty, "사진을 안 넘기는 사람 자리: \(withoutPhoto.map { "\($0.file): \($0.text)" })")
        // 받은 메시지 줄의 사진은 **그 메시지를 보낸 사람의** 사진이다(take_pokes 행의 from_avatar_url 을 나른 칸).
        let strip = avatars.filter { $0.file == "CheckMenuView.swift" && $0.text.contains("message.") }
        #expect(strip.map(\.text) == ["CheckAvatarView(name: message.fromName, userID: message.fromUserID, avatarURL: message.fromAvatarURL, size: 22)"],
                "\(strip.map(\.text))")
    }

    @Test func 이니셜_원은_얼굴_한_벌에서만_그리고_남의_초상은_아잉_폴백_경로를_타지_않는다() throws {
        let sources = try V0325TooltipTests.strippedSources()
        let initials = sources.filter { $0.value.contains("InitialAvatar(") }.map(\.key)
        #expect(initials == ["CheckAvatarView.swift"], "표를 건너뛰고 이니셜을 직접 그리는 자리: \(initials)")
        let avatar = try #require(sources["CheckAvatarView.swift"])
        #expect(V0325TooltipTests.count("InitialAvatar(name: name, size: size)", in: avatar) == 1, "이니셜 원은 AppUserAvatarStill 한 곳에서만")
        #expect(avatar.contains("AppUserAvatarStill(avatar: fallback, name: name, size: size)"), "사진 실패가 캐릭터로 떨어지지 않는다")
        #expect(avatar.contains("fallback: avatar.afterPhotoFailure"))
        #expect(avatar.contains("characters.avatar(for: userID, photoURL: avatarURL, characterHint: characterHint)"))
        #expect(avatar.contains("CheckMascotAssets.portraitURL(for: .neutral, characterID: characterID)"), "남의 캐릭터 얼굴은 neutral 초상")
        #expect(!avatar.contains("CheckMascotAssets.image("), "아잉으로 폴백하는 내 캐릭터 경로를 남의 아바타가 탄다")
        // 2026-09-21: 한때 `CharacterCardArt.image(characterID:)`(카드 그림)로 바꿨다가 되돌렸다 — 그 함수는 초상 디코드가
        // 실패하면 아잉으로 접는다. 되돌림이 다시 풀리면 여기서 잡힌다(근거는 `V0336AvatarArtTests` 머리 주석).
        #expect(!avatar.contains("CharacterCardArt.image("), "남의 아바타가 아잉으로 접는 카드 그림 함수를 탄다")
        #expect(avatar.contains("Image(decorative: portrait, scale: 1)"), "Image(nsImage:) 는 보간 지정을 무시한다")
    }

    @Test func 창_루트_넷이_표를_걸고_스토어는_로그인_직후와_팝오버_열기에만_묻고_로그아웃에서_비운다() throws {
        let sources = try V0325TooltipTests.strippedSources()
        // 창 루트 넷 — 툴팁 레이어 바로 뒤(같은 자리 · 같은 수).
        let roots = sources.compactMap { name, code -> String? in
            let n = V0325TooltipTests.count(".appUserAvatarCharacters(from:", in: code)
            return n > 0 ? "\(name):\(n)" : nil
        }.sorted()
        // 아잉 마작 창(MahjongPanel)이 열째 루트다(MJ/SPEC.md §4.6 #23 — 툴팁 레이어 짝은 V0325).
        // 1:1 길건너 창(CrossyDuelPanel)이 열한째 루트다(CD/SPEC.md §9.5 #23).
        // 1:1 알까기 창(AlkkagiOnlinePanel)이 열두째 루트다(alkkagi/v2 SPEC §5.1 — 툴팁 레이어 짝은 V0325).
        // 줄다리기 · 윷놀이 창(새 로비 12-11)이 열셋 · 열넷째 루트다 — 창 콘트롤러가 패널을 `configure(store:safety:)` 로 감싼다(로비 줄 남의 얼굴).
        #expect(roots == ["AlkkagiOnlinePanel.swift:1", "CheckMegaphoneBannerWindow.swift:1", "CheckMenuView.swift:1", "CheckSettingsView.swift:1",
                          "CheckTugWindow.swift:1", "CheckYutWindow.swift:1", "ChessPanel.swift:1",
                          "CrossyDuelPanel.swift:1", "GomokuPanel.swift:1", "MahjongPanel.swift:1", "MiniGamePanel.swift:1",
                          "ReversiPanel.swift:1", "RummyPanel.swift:1", "TetrisDuelPanel.swift:1"],
                "\(roots)")
        // 1:1 길건너 창도 같은 짝 · 창이 패널을 safety 배선으로 담는다(빠지면 로비·경주 띠·신청의 남의 얼굴이 이니셜로 떨어진다).
        #expect(sources["CrossyDuelPanel.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: safety)") == true)
        #expect(sources["CheckCrossyDuelWindow.swift"]?.contains("CrossyDuelPanel(store: crossyDuel, me: me, safety: safety)") == true)
        // 1:1 알까기 창도 같은 짝 · 창이 패널을 safety 배선으로 담고 앱이 소유자를 safety 로 넘긴다(빠지면 로비 얼굴이 이니셜로 떨어진다).
        #expect(sources["AlkkagiOnlinePanel.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: safety)") == true)
        #expect(sources["CheckAlkkagiWindow.swift"]?.contains("AlkkagiOnlinePanel(store: onlineStore, safety: safety)") == true)
        #expect(sources["CheckApp.swift"]?.contains("CheckAlkkagiWindowController.shared.configure(store: alkkagi, safety: store)") == true)
        #expect(sources["CheckApp.swift"]?.contains("CheckCrossyDuelWindowController.shared.configure(store: store.crossyDuel, me:") == true)
        // 아잉 뒤집기 창도 같은 짝 · 창이 패널을 safety 배선으로 담는다(빠지면 로비·순위·신청의 남의 얼굴이 이니셜로 떨어진다).
        #expect(sources["ReversiPanel.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: safety)") == true)
        #expect(sources["CheckReversiWindow.swift"]?.contains("ReversiPanel(store: reversi, me: me, safety: safety)") == true)
        #expect(sources["CheckApp.swift"]?.contains("CheckReversiWindowController.shared.configure(store: store.reversi, me:") == true)
        // 아잉 큐브 창(v0.3.69)도 같은 짝 · 창이 패널을 safety 배선으로 담는다(빠지면 탁자·결과의 남의 얼굴이 이니셜로 떨어진다).
        #expect(sources["RummyPanel.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: safety)") == true)
        #expect(sources["CheckRummyWindow.swift"]?.contains("RummyPanel(store: rummy, me: me, safety: safety)") == true)
        #expect(sources["CheckApp.swift"]?.contains("CheckRummyWindowController.shared.configure(store: store.rummy, me:") == true)
        // 확성기 배너 창(2026-10-30)도 표를 건다 — 빠지면 보낸 사람 얼굴이 이니셜로 떨어진다. 말풍선이 없는 창이라([닫기] 만)
        // 레이어 짝은 없다(V0325 레이어 목록에서도 빠져 있다).
        #expect(sources["CheckMegaphoneBannerWindow.swift"]?.contains(".clipped() .appUserAvatarCharacters(from: store)") == true)
        #expect(sources["CheckMenuView.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: store)") == true)
        #expect(sources["CheckSettingsView.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: store)") == true)
        #expect(sources["MiniGamePanel.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: store)") == true)
        #expect(sources["GomokuPanel.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: safety)") == true)
        // 체스 창도 같은 짝이다(v0.3.44) — 빠지면 체스 로비·순위·신청의 남의 얼굴이 전부 이니셜로 떨어진다.
        #expect(sources["ChessPanel.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: safety)") == true)
        #expect(sources["CheckChessWindow.swift"]?.contains("ChessPanel(store: chess, me: me, safety: safety)") == true)
        // 1:1 테트리스 창도 같은 짝이다(v0.3.60).
        #expect(sources["TetrisDuelPanel.swift"]?.contains(".checkTooltipLayer() .appUserAvatarCharacters(from: safety)") == true)
        #expect(sources["CheckTetrisDuelWindow.swift"]?.contains("TetrisDuelPanel(store: tetris, me: me, safety: safety)") == true)
        // 앱은 오목 창에 앱 스토어를 `safety` 로 넘긴다 — 그게 빠지면 오목 창의 표가 비어 전원 행 힌트·이니셜뿐이다.
        #expect(sources["CheckApp.swift"]?.contains("}, safety: store)") == true)
        #expect(sources["CheckGomokuWindow.swift"]?.contains("GomokuPanel(store: gomoku, me: me, safety: safety)") == true)

        let auth = try #require(sources["WorkTimerStoreAuth.swift"])
        // 로그인 직후 한 번 — 저장 세션 활성화 · 로그인 마무리 · 가입 마무리.
        #expect(V0325TooltipTests.count("refreshAppUserCharacters()", in: auth) == 3)
        #expect(auth.contains("syncEquippedCharacterFromServer(reason: .launch) refreshAppUserCharacters()"))
        #expect(auth.contains("syncEquippedCharacterFromServer(reason: .signIn) refreshAppUserCharacters()"))
        // 내 칸 — 로컬 선택이 바뀌는 문 셋(이 맥에서 고르기 · 서버값 따르기 · not_owned 되돌리기).
        #expect(V0325TooltipTests.count("noteMyEquippedCharacter()", in: auth) == 3)
        #expect(auth.contains("characterSync.noteLocalWrite() noteMyEquippedCharacter()"))

        let store = try #require(sources["WorkTimerStore.swift"])
        #expect(store.contains("refreshEquippedCharacterIfStale() refreshAppUserCharactersIfStale()"), "팝오버 열기의 60초 스로틀")
        #expect(V0325TooltipTests.count("refreshAppUserCharactersIfStale()", in: store) == 1, "갱신 시점이 팝오버 열기 말고 더 생겼다")
        #expect(store.contains("clearBlockReportState() clearAppUserCharacters()"), "로그아웃에서 비우기")
        // 새 폴링을 만들지 않는다: 이 기능의 파일에 타이머·잠이 없고, 다른 파일이 이 조회를 부르지 않는다.
        let avatars = try #require(sources["WorkTimerStoreAvatars.swift"])
        #expect(!avatars.contains("Timer.") && !avatars.contains("Timer(") && !avatars.contains("Task.sleep")
                && !avatars.contains("asyncAfter"))
        let callers = sources.filter { name, code in
            name != "WorkTimerStoreAvatars.swift" && code.contains("refreshAppUserCharacters")
        }.map(\.key).sorted()
        #expect(callers == ["WorkTimerStore.swift", "WorkTimerStoreAuth.swift"], "\(callers)")
    }
}

// MARK: - 그림(픽셀)

@MainActor
@Suite struct V0335AvatarCharacterRenderTests {
    /// 26pt 아바타 하나를 @2x(52px)로 굽는다. 배경은 단색(패널) — 그라디언트면 같은 그림끼리도 배경이 달라진다.
    static func bitmap(_ view: some View) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view.fixedSize().background(CheckTheme.panel))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { throw AvatarRenderError.failed }
        return rep
    }

    /// 두 그림의 평균 채널 차(0~255). 같은 뷰를 두 번 구우면 디더로 ±1~2 흔들린다 — 같음은 < 3, 다름은 > 20 으로 가른다.
    static func meanDifference(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Double {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return 255 }
        var total = 0.0
        var count = 0
        for y in 0..<a.pixelsHigh {
            for x in 0..<a.pixelsWide {
                guard let p = a.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                      let q = b.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                total += abs(p.redComponent - q.redComponent) + abs(p.greenComponent - q.greenComponent)
                    + abs(p.blueComponent - q.blueComponent)
                count += 3
            }
        }
        return count == 0 ? 255 : total / Double(count) * 255
    }

    /// 원 안(가운데 지름 80%) 픽셀 중 조건을 만족하는 비율.
    static func share(_ rep: NSBitmapImageRep, where match: (Double, Double, Double) -> Bool) -> Double {
        let cx = Double(rep.pixelsWide) / 2, cy = Double(rep.pixelsHigh) / 2
        let radius = Double(min(rep.pixelsWide, rep.pixelsHigh)) / 2 * 0.8
        var hits = 0, total = 0
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                let dx = Double(x) + 0.5 - cx, dy = Double(y) + 0.5 - cy
                guard dx * dx + dy * dy <= radius * radius,
                      let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                total += 1
                if match(c.redComponent * 255, c.greenComponent * 255, c.blueComponent * 255) { hits += 1 }
            }
        }
        return total == 0 ? 0 : Double(hits) / Double(total)
    }

    static let directory = AppUserCharacterDirectory(
        knownIDs: AppUserAvatarArt.knownIDs,
        rows: [AppUserCharacterRow(userId: avFox, character: "fox"),
               AppUserCharacterRow(userId: avPlain, character: nil),
               AppUserCharacterRow(userId: avFuture, character: "dragon")]
    )

    static func avatar(_ userID: String?, photo: URL? = nil, hint: String? = nil, size: CGFloat = 26,
                       directory: AppUserCharacterDirectory? = directory) -> some View {
        // 이름은 해시색이 파랑인 합성 이름이다(이니셜 원이 여우의 주황과 겹치지 않게).
        CheckAvatarView(name: "민수", userID: userID, avatarURL: photo, size: size, characterHint: hint)
            .environment(\.appUserCharacters, directory ?? AppUserCharacterDirectory(knownIDs: AppUserAvatarArt.knownIDs))
    }

    /// 원 안(지름 80%)에서 받침색과 확연히 다른 픽셀의 비율 = 캐릭터가 원을 덮는 정도. 받침색은 같은 크기의 받침 원만 구워 잰다.
    static func coverage(_ rep: NSBitmapImageRep, size: CGFloat) throws -> Double {
        let plate = try bitmap(Circle().fill(AppUserAvatarArt.backdrop).frame(width: size, height: size))
        guard let bg = plate.colorAt(x: plate.pixelsWide / 2, y: plate.pixelsHigh / 2)?.usingColorSpace(.deviceRGB) else {
            throw AvatarRenderError.failed
        }
        let (br, bgc, bb) = (bg.redComponent * 255, bg.greenComponent * 255, bg.blueComponent * 255)
        return share(rep) { r, g, b in abs(r - br) + abs(g - bgc) + abs(b - bb) > 60 }
    }

    /// 여우 기준 하한. 2026-09-20 실측(여우 16·22·26·34pt): 120% 초상 0.901~0.921 · 원 안에 통째로 넣는 84% 0.763~0.778.
    /// (다른 캐릭터는 여백이 달라 84% 에서도 0.9 에 닿는 것이 있어 여우로 잰다 — 알파 상자 대비 몸이 가장 작은 쪽이다.)
    static let minimumCoverage = 0.85

    static func isOrange(_ r: Double, _ g: Double, _ b: Double) -> Bool { r > 170 && g > 50 && g < 160 && b < 110 && r - g > 60 }
    static func isLavender(_ r: Double, _ g: Double, _ b: Double) -> Bool { b > 170 && r > 120 && b > g + 25 && r > g }

    @Test func 작은_아바타에_착용_캐릭터가_그려지고_사진이_실패하면_이니셜이_아니라_캐릭터다() throws {
        let initials = try Self.bitmap(Self.avatar(avFox, directory: nil))
        let fox = try Self.bitmap(Self.avatar(avFox))
        #expect(fox.pixelsWide == 52 && fox.pixelsHigh == 52, "26pt @2x 가 아니다: \(fox.pixelsWide)×\(fox.pixelsHigh)")
        // 여우의 주황이 원을 채운다(얼굴이 원 가운데) — 파란 이니셜 원에는 주황이 없다.
        let foxOrange = Self.share(fox, where: Self.isOrange)
        #expect(foxOrange > 0.2, "26pt 여우 아바타에 주황이 \(foxOrange) 뿐이다 — 캐릭터가 안 그려졌거나 너무 작다")
        #expect(Self.share(initials, where: Self.isOrange) < 0.02)
        // 26pt 에서 얼굴이 읽히려면 캐릭터가 원을 **채워야** 한다(초상 중심) — 전신을 원 안에 통째로 넣으면 받침만 보인다.
        let coverage = try Self.coverage(fox, size: 26)
        #expect(coverage > Self.minimumCoverage, "26pt 여우가 원의 \(coverage) 만 덮는다 — 초상이 작아 얼굴이 안 읽힌다")
        #expect(Self.meanDifference(fox, initials) > 20, "캐릭터를 아는데 이니셜이 섰다")

        // 사진 로딩 실패(없는 파일) → 이니셜이 아니라 그 사람의 캐릭터 — 사진 없는 여우와 같은 그림.
        let missing = URL(fileURLWithPath: NSTemporaryDirectory() + "v0335-no-such-avatar-\(UUID().uuidString).png")
        let photoFailed = try Self.bitmap(Self.avatar(avFox, photo: missing))
        #expect(Self.meanDifference(photoFailed, fox) < 3, "사진 실패가 캐릭터로 떨어지지 않는다")

        // 사진이 있으면 사진이다(캐릭터를 알아도) — 번들의 아잉 초상 파일을 '사진'으로 준다.
        let photoFile = try #require(CheckMascotAssets.url(for: .negative))
        let withPhoto = try Self.bitmap(Self.avatar(avFox, photo: photoFile))
        #expect(Self.meanDifference(withPhoto, fox) > 20, "올린 사진 대신 캐릭터가 섰다")
        #expect(Self.share(withPhoto, where: Self.isOrange) < 0.05)

        // 안 고른 사람(null) = 아잉 — 라벤더가 원을 채운다.
        let aing = try Self.bitmap(Self.avatar(avPlain))
        #expect(Self.share(aing, where: Self.isLavender) > 0.2, "null 인 사람이 아잉으로 안 섰다")
        #expect(Self.meanDifference(aing, fox) > 20)
    }

    /// 콕 찌르기 '최근 받은 메시지' 줄의 아바타(22pt)만 잘라 굽는다 — 서버 행(take_pokes) → 스토어의 옮김
    /// (`freshReceivedMessages`, drain 이 말풍선 큐에 넣는 그 함수) → 줄. 보낸 사람은 표에서 여우다.
    static func receiptAvatar(fromAvatarUrl: String?) throws -> NSBitmapImageRep {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let row = TakenPokeRow(id: "m-receipt", fromUser: avFox, fromDisplayName: "민수", fromAvatarUrl: fromAvatarUrl,
                               createdEpoch: Int(now.timeIntervalSince1970) - 10, kind: "message", body: "밥?")
        guard let message = WorkTimerStore.freshReceivedMessages(rows: [row], now: now).first else {
            throw AvatarRenderError.failed
        }
        let strip = try bitmap(
            PokeMessageReceiptStrip(message: message, now: now)
                .frame(width: 320)
                .environment(\.appUserCharacters, directory)
        )
        // 줄 높이 34pt · 가로 여백 10pt · 가운데 22pt 원 → @2x 로 (20, 12) 에서 44×44.
        guard strip.pixelsHigh == 68 else { throw AvatarRenderError.failed }
        let rect = CGRect(x: 20, y: (strip.pixelsHigh - 44) / 2, width: 44, height: 44)
        guard let crop = strip.cgImage?.cropping(to: rect) else { throw AvatarRenderError.failed }
        return NSBitmapImageRep(cgImage: crop)
    }

    /// 2026-09-20 검증(medium): 이 줄만 사진을 몰라 사진을 올린 사람도 여기서만 캐릭터(대개 아잉)로 섰다 — 바로 아래 목록 행에는
    /// 같은 사람이 사진으로 선다. 서버 행은 사진을 싣는데(from_avatar_url) 스토어가 받은 메시지로 옮길 때 버렸다.
    @Test func 받은_메시지_줄은_보낸_사람이_올린_사진을_그리고_사진이_없을_때만_캐릭터다() throws {
        // 기준선: 사진이 없으면 보낸 사람의 캐릭터(여우) — 자르는 자리가 맞고 표가 이 줄까지 닿는다는 증거이기도 하다.
        let fox = try Self.receiptAvatar(fromAvatarUrl: nil)
        #expect(Self.share(fox, where: Self.isOrange) > 0.2, "받은 메시지 줄에 보낸 사람(여우)의 캐릭터가 안 섰다")
        // 사진을 올린 사람 — 번들의 아잉 초상 파일을 '사진'으로 준다(라벤더 · 주황 없음).
        let photoFile = try #require(CheckMascotAssets.url(for: .negative))
        let photo = try Self.receiptAvatar(fromAvatarUrl: photoFile.absoluteString)
        #expect(Self.share(photo, where: Self.isOrange) < 0.05, "사진을 올린 사람이 받은 메시지 줄에서만 캐릭터로 선다")
        #expect(Self.meanDifference(photo, fox) > 20, "받은 메시지 줄이 보낸 사람의 사진을 버린다")

        // 옮김 자체(순수): 행의 사진 → 받은 메시지의 사진 · 없거나 URL 이 아니면 nil(캐릭터로 그린다).
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        func carried(_ url: String?) -> URL?? {
            WorkTimerStore.freshReceivedMessages(rows: [
                TakenPokeRow(id: "m", fromUser: avFox, fromDisplayName: "민수", fromAvatarUrl: url,
                             createdEpoch: Int(now.timeIntervalSince1970) - 10, kind: "message", body: "밥?")
            ], now: now).first.map(\.fromAvatarURL)
        }
        #expect(carried(photoFile.absoluteString) == .some(photoFile))
        #expect(carried(nil) == .some(nil))
        #expect(carried("") == .some(nil))
    }

    @Test func 모르는_캐릭터와_표에_없는_사람은_이니셜_그대로다() throws {
        let initials = try Self.bitmap(Self.avatar(avStranger, directory: nil))
        let future = try Self.bitmap(Self.avatar(avFuture))
        let stranger = try Self.bitmap(Self.avatar(avStranger))
        #expect(Self.meanDifference(future, initials) < 3, "모르는 캐릭터를 아잉(또는 다른 그림)으로 그렸다")
        #expect(Self.meanDifference(stranger, initials) < 3)
        #expect(Self.share(future, where: Self.isLavender) < 0.05, "모르는 캐릭터를 아잉으로 단정했다")
        // 표가 모르는 사람이라도 행이 실은 착용값(오목)이 아는 캐릭터면 그 캐릭터.
        let hinted = try Self.bitmap(Self.avatar(avStranger, hint: "fox"))
        #expect(Self.share(hinted, where: Self.isOrange) > 0.2)
    }

    @Test(.gomokuDefaultsCleanup) func 창_루트의_감싸개가_스토어의_표를_아바타까지_흘리고_내_편집_아바타도_같은_규칙이다() throws {
        let (store, _) = makeMessageReadStore("avatar-scope")
        store.characterDefaults = GomokuTestDefaults.make("v0335-avatar-scope")
        var table = AppUserCharacterDirectory(knownIDs: AppUserAvatarArt.knownIDs)
        table.replace(with: [AppUserCharacterRow(userId: avFox, character: "fox"), AppUserCharacterRow(userId: avMe, character: "fox")])
        store.appUserCharacters = table
        let direct = try Self.bitmap(Self.avatar(avFox))
        let scoped = try Self.bitmap(
            CheckAvatarView(name: "민수", userID: avFox, size: 26).appUserAvatarCharacters(from: store))
        #expect(Self.meanDifference(scoped, direct) < 3, "감싸개가 스토어의 표를 흘리지 않는다")
        let noStore = try Self.bitmap(
            CheckAvatarView(name: "민수", userID: avFox, size: 26).appUserAvatarCharacters(from: nil))
        #expect(Self.share(noStore, where: Self.isOrange) < 0.02, "스토어 없는 루트가 표를 지어냈다")
        // 내 행(사진 없음) — 편집 아바타도 내 캐릭터로 선다.
        let mine = try Self.bitmap(
            EditableAvatarView(name: "민수", userID: avMe, size: 26, onPick: { _ in }).appUserAvatarCharacters(from: store))
        #expect(Self.meanDifference(mine, direct) < 3, "내 편집 아바타가 캐릭터를 건너뛴다")
    }

    @Test(arguments: [CGFloat(16), 22, 30, 34])
    func 여러_크기에서도_캐릭터가_원을_채운다(size: CGFloat) throws {
        let fox = try Self.bitmap(Self.avatar(avFox, size: size))
        #expect(fox.pixelsWide == Int(size * 2))
        #expect(Self.share(fox, where: Self.isOrange) > 0.2, "\(size)pt 여우가 작거나 안 그려졌다")
        let coverage = try Self.coverage(fox, size: size)
        #expect(coverage > Self.minimumCoverage, "\(size)pt 여우가 원의 \(coverage) 만 덮는다")
    }
}

private enum AvatarRenderError: Error {
    case failed
}
