import Foundation

// 판 정보 · 화면 문 · 막기 판정(순수) · 426 걸쇠 · '함수 없음' 판정(설계 정본 checkcore-group-layer.md §1-2 · §2-2 · §2-3).
// 세 기기(맥·아이폰·안드로이드)가 **같은 규칙**을 쓴다 — 판정은 여기 순수 함수 한 곳이다.

// MARK: - client_release (CheckMobileKit/Session/MobileDeviceService.swift 에서 옮김)

/// `client_release(p_platform)` 응답(anon·허용 경로). 지금 칸 + 계약 판 1 이 더하는 `contract`·`mode`·`gate`.
/// 옛 이름 `ClientReleaseResponse` 는 typealias 로 남긴다(아이폰 호출 자리 무수정).
package struct ClientRelease: Decodable, Equatable, Sendable {
    /// **String 그대로 둔다** — 아이폰 `MobileSessionStore.launch()` 가 `release.status == "ok"` 로 비교한다(무수정 호환).
    package var status: String?
    package var platform: String?
    package var minBuild: Int?
    package var latestBuild: Int?
    package var notes: String?
    package var latestVersion: String?
    package var downloadUrl: String?
    package var updatedAt: ServerInstant?
    /// 계약 판(판 1 = 1). 없으면 옛 서버(0).
    package var contract: Int?
    /// anon 이라 **일반 쪽 모드**다. 로그인 뒤에는 `app_bootstrap.mode` 가 이긴다(계약 §13-2 ◇42).
    package var mode: ServerMode?
    package var gate: GateMode?
    /// 운영에 올라간 서버 묶음(G00=0 … G09=9, 계약 §13-2 ◇41). 없으면 옛 서버.
    package var serverBundle: Int?
    /// 로그인 전 문(계약 §13-2 ◇42 — `app_bootstrap.features` 와 같은 칸). 옛 서버엔 없다.
    package var features: ClientReleaseFeatures?
    /// 칸 이름이 정해지기 전 초안의 자리(옛 초안 호환). `features.social_login` 이 이긴다.
    package var socialLogin: Bool?

    package init(status: String? = nil, platform: String? = nil, minBuild: Int? = nil, latestBuild: Int? = nil,
                 notes: String? = nil) {
        self.status = status
        self.platform = platform
        self.minBuild = minBuild
        self.latestBuild = latestBuild
        self.notes = notes
    }

    package var socialLoginEnabled: Bool { features?.socialLogin ?? socialLogin ?? false }
    package var rpcStatus: RPCStatus? { status.map(RPCStatus.init(rawValue:)) }
}

/// `client_release.features`(로그인 전) — `app_bootstrap.features` 와 같은 칸(계약 §13-2 ◇42). 없는 칸은 false 로 본다.
package struct ClientReleaseFeatures: Decodable, Equatable, Sendable {
    package var groupsUi: Bool?
    package var teamChat: Bool?
    package var globalRank: Bool?
    package var socialLogin: Bool?
    package var stakeFree: Bool?
    package var personWork: Bool?
    package var avatarFolder: Bool?
}

/// 옛 이름(아이폰 `MobileSessionStore` 가 씀).
package typealias ClientReleaseResponse = ClientRelease

package struct ClientReleaseRequest: Encodable, Sendable {
    package let pPlatform: String
    package init(pPlatform: String) { self.pPlatform = pPlatform }
}

// MARK: - app_bootstrap

/// `app_bootstrap(p_platform, p_build, p_version)` 응답(auth, 허용 경로 아님). **모든 칸이 옵셔널** — 판 1 안에서도 칸이 늘고,
/// 함수가 없는 서버(G00 전)에서는 `AppBootstrap.legacyFallback` 을 쓴다(= 지금 화면).
package struct AppBootstrap: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var contract: Int?
    package var mode: ServerMode?
    package var gate: GateMode?
    package var switchAt: ServerInstant?
    /// 운영에 올라간 서버 묶음(G00=0 … G09=9, 계약 §13-2 ◇41).
    package var serverBundle: Int?
    package var release: Release?
    package var features: Features?
    package var me: Me?
    package var limits: Limits?

    package struct Release: Decodable, Equatable, Sendable {
        package var minBuild: Int?
        package var latestBuild: Int?
        package var latestVersion: String?
        package var downloadUrl: String?
        /// 지금 약관 판 글자(예 "2026-12-01"). **계약에 없음** — 질문 Q23 의 제안 칸.
        package var termsVersion: String?

        package init(minBuild: Int? = nil, latestBuild: Int? = nil, latestVersion: String? = nil,
                     downloadUrl: String? = nil, termsVersion: String? = nil) {
            self.minBuild = minBuild
            self.latestBuild = latestBuild
            self.latestVersion = latestVersion
            self.downloadUrl = downloadUrl
            self.termsVersion = termsVersion
        }
    }

    /// 화면 문. **모르는 키는 버리고, 없는 키는 false**(→ `GroupGates`).
    package struct Features: Decodable, Equatable, Sendable {
        package var groupsUi: Bool?
        package var teamChat: Bool?
        package var globalRank: Bool?
        package var socialLogin: Bool?
        package var stakeFree: Bool?
        /// 사람 키 근무 쓰기(G02 = server_bundle ≥ 2) 적용 여부(계약 §13-2 ◇41). **없거나 false 면 지금처럼 팀 키로 쓴다** —
        /// G02 가 옛 키 유일 색인을 남기므로 팀 키는 언제나 안전하다(11-29 맥 판이 G02 전 서버를 만나도 근무가 안 끊김).
        package var personWork: Bool?
        /// 아바타 `<uid>/<무작위>.jpg` 경로 정책(G01 = server_bundle ≥ 1) 여부(◇41). 없거나 false 면 지금 경로.
        package var avatarFolder: Bool?
        /// 그룹 대화방 굵게 · 제목 스위치(계약 `MARKDOWN-SWITCH-contract.md` · 대표 #d_CJxxRfAyalfw). **참일 때만** 켠다 —
        /// 없음 · null · boolean 아닌 값은 모두 nil(꺼짐)이고, 이 칸 하나 때문에 부트 전체가 못 읽히는 일은 없다(아래 init).
        package var chatGroupFormat: Bool?
        /// 그룹 사진 바꾸기(키 `team_photo` — 그룹 사진 계약 §2-5). 서버 값이 이미 `group 모드 ∧ server_bundle ≥ N ∧
        /// app_config.team_photo_enabled` 다. **없거나 false 면 바꾸기 입구를 숨긴다**(보기는 이 값과 상관없다).
        /// chatGroupFormat 과 같이 너그럽게 읽는다(아래 init) — boolean 이 아니면 꺼짐, 부트 전체를 버리지 않는다.
        package var teamPhoto: Bool?
        /// 〔12-06 A46〕 그룹장 · 부그룹장 대화방 글 가리기(키 `team_chat_hide` — 서버 값이 이미 group 모드일 때만 참). 없거나 false 면 메뉴를 숨긴다.
        /// chatGroupFormat 과 같이 너그럽게 읽는다 — boolean 이 아니면 꺼짐, 부트 전체를 버리지 않는다.
        package var teamChatHide: Bool?
        /// 〔GGL · 1.0.25 / 맥 0.4.6〕 그룹장 · 부그룹장이 고른 게임 잠그기(키 `team_game_blocks` — CONTRACT-GGL §1). 서버 값이 이미
        /// group 모드일 때만 참이다. 없음 · boolean 아님 · 부트 실패 = 꺼짐(새 칸 · 거절 · 자물쇠 없음). 너그럽게 읽는다(아래 init).
        package var teamGameBlocks: Bool?
        /// 대화 이모지 반응(키 `chat_reactions` — REACTIONS-HIDE-contract §0 · 서버 값이 이미 group 모드 ∧ 스위치 켬). 없거나 false 면
        /// 누르기 · 고르개 · 누른 사람 입구를 숨긴다(받은 칩은 그린다). 너그럽게 읽는다(아래 init).
        package var chatReactions: Bool?
        /// 〔A06 · 1.0.27〕 보낸 글 10분 안 지우기(키 `chat_unsend` — A06 계약 §1 · 서버 값이 이미 group 모드 ∧ `app_config.chat_unsend_on`).
        /// 없거나 false 면 [지우기]를 숨긴다(지운 글 자리표는 이 값과 상관없이 그린다). 너그럽게 읽는다(아래 init).
        package var chatUnsend: Bool?
        /// 〔답장 · CONTRACT-reply-server §0〕 메시지에 답장하기(키 `chat_reply` — 서버 값이 이미 group 모드 ∧ `app_config.chat_reply_on`).
        /// 없거나 false 면 [답장] 메뉴 · 띠를 숨긴다(받은 답장 말풍선은 이 값과 상관없이 그린다). 너그럽게 읽는다(아래 init).
        package var chatReply: Bool?

        package init(groupsUi: Bool? = nil, teamChat: Bool? = nil, globalRank: Bool? = nil, socialLogin: Bool? = nil,
                     stakeFree: Bool? = nil, personWork: Bool? = nil, avatarFolder: Bool? = nil, chatGroupFormat: Bool? = nil,
                     teamPhoto: Bool? = nil, teamChatHide: Bool? = nil, teamGameBlocks: Bool? = nil, chatReactions: Bool? = nil,
                     chatUnsend: Bool? = nil, chatReply: Bool? = nil) {
            self.groupsUi = groupsUi
            self.teamChat = teamChat
            self.globalRank = globalRank
            self.socialLogin = socialLogin
            self.stakeFree = stakeFree
            self.personWork = personWork
            self.avatarFolder = avatarFolder
            self.chatGroupFormat = chatGroupFormat
            self.teamPhoto = teamPhoto
            self.teamChatHide = teamChatHide
            self.teamGameBlocks = teamGameBlocks
            self.chatReactions = chatReactions
            self.chatUnsend = chatUnsend
            self.chatReply = chatReply
        }

        private enum CodingKeys: String, CodingKey {
            case groupsUi, teamChat, globalRank, socialLogin, stakeFree, personWork, avatarFolder, chatGroupFormat, teamPhoto, teamChatHide
            case teamGameBlocks
            case chatReactions
            case chatUnsend
            case chatReply
        }

        /// 옛 칸은 지금처럼(합성 디코드와 같은 규칙) 읽고, `chatGroupFormat` · `teamPhoto` 만 너그럽게 — boolean 이 아니면 꺼짐(계약 §2-1).
        /// ★ 새 스위치를 더할 때는 CodingKeys 와 이 init **둘 다**에 적는다 — 한쪽만 적으면 그 칸은 늘 nil(꺼짐)로 읽힌다.
        package init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            groupsUi = try c.decodeIfPresent(Bool.self, forKey: .groupsUi)
            teamChat = try c.decodeIfPresent(Bool.self, forKey: .teamChat)
            globalRank = try c.decodeIfPresent(Bool.self, forKey: .globalRank)
            socialLogin = try c.decodeIfPresent(Bool.self, forKey: .socialLogin)
            stakeFree = try c.decodeIfPresent(Bool.self, forKey: .stakeFree)
            personWork = try c.decodeIfPresent(Bool.self, forKey: .personWork)
            avatarFolder = try c.decodeIfPresent(Bool.self, forKey: .avatarFolder)
            chatGroupFormat = (try? c.decodeIfPresent(Bool.self, forKey: .chatGroupFormat)) ?? nil
            teamPhoto = (try? c.decodeIfPresent(Bool.self, forKey: .teamPhoto)) ?? nil
            teamChatHide = (try? c.decodeIfPresent(Bool.self, forKey: .teamChatHide)) ?? nil
            teamGameBlocks = (try? c.decodeIfPresent(Bool.self, forKey: .teamGameBlocks)) ?? nil
            chatReactions = (try? c.decodeIfPresent(Bool.self, forKey: .chatReactions)) ?? nil
            chatUnsend = (try? c.decodeIfPresent(Bool.self, forKey: .chatUnsend)) ?? nil
            chatReply = (try? c.decodeIfPresent(Bool.self, forKey: .chatReply)) ?? nil
        }
    }

    package struct Me: Decodable, Equatable, Sendable {
        package var canCreateTeam: Bool?
        package var ageConfirmed: Bool?
        package var displayNamePending: Bool?
        package var tokenConsentNeeded: Bool?
        package var suspended: Suspension?
        package var isAdmin: Bool?
        /// 내가 동의한 약관 판 — 계약에 없음(질문 Q23).
        package var termsVersion: String?
    }

    package struct Limits: Decodable, Equatable, Sendable {
        package var teamsMax: Int?
        package var teamMemberCapDefault: Int?
    }

    package init(status: RPCStatus? = nil, contract: Int? = nil, mode: ServerMode? = nil, gate: GateMode? = nil,
                 release: Release? = nil, features: Features? = nil, me: Me? = nil, limits: Limits? = nil) {
        self.status = status
        self.contract = contract
        self.mode = mode
        self.gate = gate
        self.release = release
        self.features = features
        self.me = me
        self.limits = limits
    }

    /// 함수가 없는 서버(404·PGRST202) · 빌드를 모르는 개발 빌드에서 쓰는 값 = 지금 앱과 같은 화면.
    package static let legacyFallback = AppBootstrap(status: .ok, contract: 0, mode: .legacy, gate: .off)

    /// 모드의 정본(로그인 뒤). 모르는 값·없음 = legacy.
    package var resolvedMode: ServerMode { mode?.isGroup == true ? .group : .legacy }
}

package struct AppBootstrapRequest: Encodable, Sendable {
    package let pPlatform: String
    package let pBuild: Int
    package let pVersion: String

    package init(pPlatform: String, pBuild: Int, pVersion: String) {
        self.pPlatform = pPlatform
        self.pBuild = pBuild
        self.pVersion = pVersion
    }
}

/// 화면이 묻는 문 한 벌(전부 Bool, 판정은 여기 한 곳). 맥·아이폰·안드로이드가 같은 규칙을 써야 한다.
package struct GroupGates: Equatable, Sendable {
    package let mode: ServerMode
    /// 그룹 화면(목록·전환·만들기·설정·요청·리그 그룹판). false = 숨김(켜는 날까지).
    package let groupsUI: Bool
    package let teamChat: Bool
    package let globalRank: Bool
    package let socialLogin: Bool
    /// 판돈 없이(stake 0) — 대결 화면 문(게임 추가 몫이 읽음).
    package let stakeFree: Bool
    /// 근무 쓰기를 사람 키(on_conflict=user_id, team_id 없음)로 — 계약 §13-2 ◇41 `features.person_work`. **칸이 없으면 거짓**(팀 키).
    package let personWorkKeys: Bool
    /// 아바타 새 경로(◇41 `features.avatar_folder`). 칸이 없으면 거짓(지금 경로).
    package let avatarFolder: Bool
    /// 그룹 대화방 굵게 · 제목(`features.chat_group_format`) — group 모드 ∧ 참일 때만. 그 밖은 링크만(`groupChatFormat`).
    /// ★ **이번 실행에서 성공한 `app_bootstrap` 으로만** 판단한다(계약 §2-2 — 디스크에 둔 부트로 켜지 않는다. 맥은 저장한 부트로
    ///   `GroupGates` 를 짓는 길이 있으니 이 값은 지금 실행의 부트에서 읽는다).
    package let chatGroupFormat: Bool
    /// 그룹 대화방 말풍선이 쓸 꾸밈 폭.
    package var groupChatFormat: ChatMarkdownFormat { chatGroupFormat ? .full : .linksOnly }
    /// 그룹 사진 바꾸기 입구(`features.team_photo`). 칸이 없으면 거짓 — 입구를 숨긴다(그룹장이 `not_enabled` 오류를 보지 않게).
    package let teamPhoto: Bool
    /// 〔12-06 A46〕 대화방 '가리기' 메뉴(`features.team_chat_hide`) — group 모드 ∧ 참일 때만. 누구에게 보일지(그룹장 · 부그룹장)는 화면이 가른다.
    package let teamChatHide: Bool
    /// 〔GGL〕 그룹 게임 잠그기(`features.team_game_blocks`) — group 모드 ∧ 참일 때만. 거짓이면 막힘 · 설정 칸 · 자물쇠가 하나도 없다
    /// (`GameBlocks.of(switchOn:rows:)` 의 스위치 — 서버도 꺼짐이면 새 칸을 싣지 않는다, CONTRACT-GGL §1).
    package let teamGameBlocks: Bool
    /// 대화 이모지 반응(`features.chat_reactions`) — group 모드 ∧ 참일 때만(그룹 · 1:1 하나의 문). ★ chatGroupFormat 과 같이 **이번 실행에서
    /// 성공한 부트로만** 판단한다(지난 실행 저장본 · client_release 로 켜지 않는다 — 안드로이드 판 13 규칙).
    package let chatReactions: Bool
    /// 〔A06 · 1.0.27〕 보낸 글 10분 안 지우기(`features.chat_unsend`) — group 모드 ∧ 참일 때만(그룹 · 1:1 하나의 문).
    /// chatReactions 와 같이 **이번 실행에서 성공한 부트로만** 판단한다.
    package let chatUnsend: Bool
    /// 〔답장 · CONTRACT-reply-server §0〕 메시지에 답장하기(`features.chat_reply`) — group 모드 ∧ 참일 때만(그룹 · 1:1 하나의 문).
    /// chatReactions 와 같이 **이번 실행에서 성공한 부트로만** 판단한다.
    package let chatReply: Bool
    /// G 전용 동작(빠른 문구만·확성기 그룹 고르기·순위 범위 인자·팀 없는 개인 근무) — 질문 Q13 답 전까지는 모드로 가른다.
    package var isGroupMode: Bool { mode.isGroup }

    package init(bootstrap: AppBootstrap?) {
        let resolved = bootstrap ?? .legacyFallback
        let features = resolved.features
        mode = resolved.resolvedMode
        groupsUI = features?.groupsUi ?? false
        teamChat = features?.teamChat ?? false
        globalRank = features?.globalRank ?? false
        socialLogin = features?.socialLogin ?? false
        stakeFree = features?.stakeFree ?? false
        personWorkKeys = features?.personWork ?? false
        avatarFolder = features?.avatarFolder ?? false
        chatGroupFormat = resolved.resolvedMode.isGroup && features?.chatGroupFormat == true
        teamPhoto = features?.teamPhoto ?? false
        teamChatHide = resolved.resolvedMode.isGroup && features?.teamChatHide == true
        teamGameBlocks = resolved.resolvedMode.isGroup && features?.teamGameBlocks == true
        chatReactions = resolved.resolvedMode.isGroup && features?.chatReactions == true
        chatUnsend = resolved.resolvedMode.isGroup && features?.chatUnsend == true
        chatReply = resolved.resolvedMode.isGroup && features?.chatReply == true
    }

    package static let legacy = GroupGates(bootstrap: nil)
}

// MARK: - 426 판독 · 걸쇠 · 막기 판정(순수)

/// 응답 한 장이 '옛 판 막기'인가(계약 §7-3 A — HTTP 426 · code `AING_UPDATE_REQUIRED`). 공용 매핑(`serviceError`)과
/// 맥 `work_tick` 직접 송신이 **같은 판독**을 쓴다. 상태 426 **또는** 본문 code 중 하나만 보여도 잡는다(질문 Q1 —
/// Supabase 가 426 을 못 내면 다른 상태에 code 만 실릴 수 있다). PostgREST 의 `PTxxx` 꼴(`PT426`)도 같은 뜻으로 받는다.
package struct UpdateRequiredRefusal: Equatable, Sendable {
    package static let code = "AING_UPDATE_REQUIRED"
    package static let statusCode = 426

    /// 서버가 준 문구(공백 정리 · 빈 글자면 nil).
    package let message: String?

    package init(message: String?) { self.message = message }

    package static func detect(statusCode: Int, data: Data) -> UpdateRequiredRefusal? {
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let code: String? = {
            if let text = object?["code"] as? String { return text }
            return nil
        }()
        let codeMatches = code.map { $0.uppercased() == Self.code || $0.uppercased() == "PT426" } ?? false
        let errorCodeMatches = (object?["error_code"] as? String).map { $0.uppercased() == Self.code } ?? false
        guard statusCode == Self.statusCode || codeMatches || errorCodeMatches else { return nil }
        let message = [object?["message"], object?["msg"]]
            .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        return UpdateRequiredRefusal(message: message)
    }
}

/// 어디서든 HTTP 426(또는 본문 `code == "AING_UPDATE_REQUIRED"`)을 본 순간 세우는 걸쇠. 서비스의 `nonisolated let` 으로 둔다
/// (`WorkTickGate` 와 같은 결 — 잠금으로 보호되는 Sendable 클래스). 스토어마다 오류를 삼키는 곳이 많아서
/// 호출마다 잡는 방식으로는 막기 화면을 켤 수 없다 — 맥은 30초 박자·`UpdateCheckStore` 감시에서, 폰은 앞으로 올 때·5분마다 읽는다.
package final class UpdateRequiredLatch: @unchecked Sendable {
    package struct Snapshot: Equatable, Sendable {
        package let message: String?
        package let at: Date
    }

    private let lock = NSLock()
    private var state: Snapshot?

    package init() {}

    /// 426 을 본 자리(`serviceError` · 맥 `workTick` 직접 송신)가 부른다. 처음 본 메시지를 지킨다.
    package func trip(message: String?, at: Date = Date()) {
        lock.lock(); defer { lock.unlock() }
        if state == nil { state = Snapshot(message: message, at: at) }
    }

    /// 허용 경로가 아닌 `app_bootstrap` 이 2xx 로 오면(= 문지기가 더는 거절하지 않음 — 되돌리기·min_build 내림) 서비스가 비운다.
    package func clear() {
        lock.lock(); defer { lock.unlock() }
        state = nil
    }

    package var snapshot: Snapshot? {
        lock.lock(); defer { lock.unlock() }
        return state
    }
}

package struct UpdateBlock: Equatable, Sendable {
    package enum Reason: Equatable, Sendable {
        /// 내 판 < 서버 min_build(`client_release` 또는 `app_bootstrap.release`).
        case belowMinimumBuild
        /// 어떤 요청이 426 `AING_UPDATE_REQUIRED` 를 받았다(판 정보와 무관하게 서버가 거절 중).
        case serverRefused
    }
    package let reason: Reason
    package let minBuild: Int?
    package let latestVersion: String?
    package let downloadUrl: String?
    /// 서버가 준 문구(426 본문 message). 없으면 화면이 기기별 기본 문구를 쓴다(`UpdateGate.defaultMessage`).
    package let serverMessage: String?
}

package enum UpdateGateDecision: Equatable, Sendable {
    case open
    case blocked(UpdateBlock)

    package var isBlocked: Bool {
        if case .blocked = self { return true }
        return false
    }
}

/// 막기 판정 — **순수 함수**(시험이 직접 묻는다). 맥 막기 배선·아이폰 `MobileSessionStore.launch()`·안드로이드가 같은 규칙.
package enum UpdateGate {
    /// 이 판이 아는 계약 판. 서버가 더 높은 판을 말하면 '업데이트 권함'(막지는 않음).
    package static let knownContract = 1

    package static func defaultMessage(for platform: ClientPlatform) -> String {
        switch platform {
        // 계약 판 1 §13-2 ◇33 의 서버 문구와 같은 글자(서버가 message 를 안 실을 때의 기본값). 맥은 옛 맥 푸터 한 줄에 맞춘 20자.
        case .macos: return "메뉴에서 새 버전으로 업데이트해 주세요"
        case .ios: return "앱스토어에서 새 버전으로 업데이트해 주세요."
        case .android: return "플레이 스토어에서 새 버전으로 업데이트해 주세요."
        }
    }

    /// 규칙(계약 §7-2 · 폰 지금 규칙):
    /// ① 걸쇠(426)가 서 있으면 막는다 — 서버가 실제로 거절 중이다(빌드를 몰라도).
    /// ② 빌드를 모르면(개발 빌드) 판 비교로는 막지 않는다.
    /// ③ `client_release.status == ok` ∧ `min_build > 내 build` → 막음. `unknown_platform`·응답 없음·실패 = 막지 않음.
    /// ④ `app_bootstrap.release.min_build > 내 build` → 막음(로그인 뒤 값).
    package static func decide(myBuild: Int?, release: ClientRelease?, bootstrap: AppBootstrap?,
                               refusal: UpdateRequiredLatch.Snapshot?) -> UpdateGateDecision {
        let latestVersion = bootstrap?.release?.latestVersion ?? release?.latestVersion
        let downloadUrl = bootstrap?.release?.downloadUrl ?? release?.downloadUrl
        if let refusal {
            return .blocked(UpdateBlock(reason: .serverRefused, minBuild: bootstrap?.release?.minBuild ?? release?.minBuild,
                                        latestVersion: latestVersion, downloadUrl: downloadUrl, serverMessage: refusal.message))
        }
        guard let myBuild else { return .open }
        if let release, release.rpcStatus == .ok, let minBuild = release.minBuild, minBuild > myBuild {
            return .blocked(UpdateBlock(reason: .belowMinimumBuild, minBuild: minBuild, latestVersion: latestVersion,
                                        downloadUrl: downloadUrl, serverMessage: nil))
        }
        if let minBuild = bootstrap?.release?.minBuild, minBuild > myBuild {
            return .blocked(UpdateBlock(reason: .belowMinimumBuild, minBuild: minBuild, latestVersion: latestVersion,
                                        downloadUrl: downloadUrl, serverMessage: nil))
        }
        return .open
    }

    /// 서버 계약 판이 이 판보다 높은가(막지 않고 '새 버전이 있어요' 한 줄만).
    package static func contractAhead(release: ClientRelease?, bootstrap: AppBootstrap?) -> Bool {
        max(release?.contract ?? 0, bootstrap?.contract ?? 0) > knownContract
    }
}

// MARK: - '아직 없음' 판정 (CheckMobileKit `MobileDeviceRPC.isMissingFunction` 을 옮김)

package enum ServerCapability {
    /// 이 서버에 그 RPC 가 없는가(404 · PGRST202 → `.databaseSchemaMissing`). 그러면 새 함수는 nil 을 돌려주고
    /// 호출부는 '아직 없음'으로 접어 지금 동작을 지킨다. 다른 오류(401·5xx·426·네트워크)는 그대로 던진다.
    /// 옛 서버에 키를 하나 더 실은 요청(서명이 다름)도 PGRST202 라 같은 갈래로 접힌다 — 새 인자는 값이 있을 때만 싣는다.
    package static func isMissingFunction(_ error: Error) -> Bool {
        guard let serviceError = error as? SupabaseWorkServiceError else { return false }
        switch serviceError {
        case .databaseSchemaMissing, .invalidResponse(404):
            return true
        default:
            return false
        }
    }
}
