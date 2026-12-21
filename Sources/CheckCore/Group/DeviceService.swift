import Foundation

// 기기 등록 — 공용(계약 판 1 §3-1 `register_device(…, p_platform)` · §9 '기기 등록: 맥 macos · 아이폰').
// CheckMobileKit/Session/MobileDeviceService.swift 에서 옮겼다(설계 정본 §3-2 · §5): 응답 · 요청 모델과 `registerDevice(…platform:)`.
// 아이폰 호출 자리(`MobileSessionStore`)는 무수정이다 — 지금 서명(플랫폼 인자 없음)은 CheckMobileKit 에 한 줄 전달로 남아
// 'ios' 를 넘긴다. 알림 설정 저장(`set_push_prefs`)·해제(`unregister_device`)는 폰만 부르므로 그 파일에 그대로 둔다.
//
// 맥(새 판)은 `platform: .macos` 로 **토큰 없이** 부른다 — 판 분포 · 푸시 판정에 들어간다(◇). 옛 서버는 platform CHECK 에
// 'macos' 가 없어 거절한다(23514) — 그 오류는 호출부가 조용히 버린다. 함수가 없는 서버는 `ServerCapability.isMissingFunction`.
//
// ⚠️ 아이폰 바이너리 글자 금지(ios/scripts/check-release-app.sh): 판 번호 칸은 `pAppBuild` · `pAppVersion` 에서 인코더가 만든다 —
//    스네이크 글자를 리터럴로 쓰지 않는다.

/// `register_device` · `set_push_prefs` 가 돌려주는 알림 종류별 켜짐. 모르는 키는 무시, 없는 키는 켜짐(서버 기본값).
/// `teamChat`(그룹 대화방 알림, 판 1)은 **옵셔널**이다 — nil 이면 보낼 때 키가 빠져(지금 바이트 그대로) 옛 서버 · 옛 시험이 흔들리지
/// 않고, 받을 때 키가 없으면 nil(= 켜짐, `isTeamChatOn`).
/// 〔아이폰 1.0.25 · B02〕 가입 요청 · 가입 결과(g1_07 §11) · 대결 신청 일곱(체스 20261005160000 · 여섯 g1_07a §5b)도 같은 꼴의 옵셔널이다 —
/// 서버 `set_push_prefs` 는 보낸 boolean 키만 **병합**하므로, 건드리지 않은 칸(nil)은 키째 빠져 서버 값이 그대로 남는다. 맥은 보내지 않는다(받기만).
package struct PushPrefs: Codable, Equatable, Sendable {
    package var message: Bool
    package var gomokuInvite: Bool
    package var feedbackReply: Bool
    package var teamChat: Bool?
    package var teamJoinRequest: Bool?
    package var teamJoinResult: Bool?
    package var chessInvite: Bool?
    package var tetrisInvite: Bool?
    package var reversiInvite: Bool?
    package var crossyDuelInvite: Bool?
    package var alkkagiInvite: Bool?
    package var rummyInvite: Bool?
    package var mahjongInvite: Bool?
    /// 〔아이폰 1.0.27 · A09〕 신고 검토 마침(`report_done`). 앱에 따로 줄이 없다 — '제보 답장' 줄이 `feedbackReply` 와 함께 쓴다.
    /// nil 이면 키째 빠진다(지금 바이트 그대로). 서버 `set_push_prefs` 가 이 키를 모르면 조용히 버린다(오류 아님).
    package var reportDone: Bool?

    package init(message: Bool = true, gomokuInvite: Bool = true, feedbackReply: Bool = true, teamChat: Bool? = nil,
                 teamJoinRequest: Bool? = nil, teamJoinResult: Bool? = nil, chessInvite: Bool? = nil, tetrisInvite: Bool? = nil,
                 reversiInvite: Bool? = nil, crossyDuelInvite: Bool? = nil, alkkagiInvite: Bool? = nil, rummyInvite: Bool? = nil,
                 mahjongInvite: Bool? = nil, reportDone: Bool? = nil) {
        self.message = message
        self.gomokuInvite = gomokuInvite
        self.feedbackReply = feedbackReply
        self.teamChat = teamChat
        self.teamJoinRequest = teamJoinRequest
        self.teamJoinResult = teamJoinResult
        self.chessInvite = chessInvite
        self.tetrisInvite = tetrisInvite
        self.reversiInvite = reversiInvite
        self.crossyDuelInvite = crossyDuelInvite
        self.alkkagiInvite = alkkagiInvite
        self.rummyInvite = rummyInvite
        self.mahjongInvite = mahjongInvite
        self.reportDone = reportDone
    }

    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        message = (try? c.decodeIfPresent(Bool.self, forKey: .message)) ?? true
        gomokuInvite = (try? c.decodeIfPresent(Bool.self, forKey: .gomokuInvite)) ?? true
        feedbackReply = (try? c.decodeIfPresent(Bool.self, forKey: .feedbackReply)) ?? true
        teamChat = try? c.decodeIfPresent(Bool.self, forKey: .teamChat)
        teamJoinRequest = try? c.decodeIfPresent(Bool.self, forKey: .teamJoinRequest)
        teamJoinResult = try? c.decodeIfPresent(Bool.self, forKey: .teamJoinResult)
        chessInvite = try? c.decodeIfPresent(Bool.self, forKey: .chessInvite)
        tetrisInvite = try? c.decodeIfPresent(Bool.self, forKey: .tetrisInvite)
        reversiInvite = try? c.decodeIfPresent(Bool.self, forKey: .reversiInvite)
        crossyDuelInvite = try? c.decodeIfPresent(Bool.self, forKey: .crossyDuelInvite)
        alkkagiInvite = try? c.decodeIfPresent(Bool.self, forKey: .alkkagiInvite)
        rummyInvite = try? c.decodeIfPresent(Bool.self, forKey: .rummyInvite)
        mahjongInvite = try? c.decodeIfPresent(Bool.self, forKey: .mahjongInvite)
        reportDone = try? c.decodeIfPresent(Bool.self, forKey: .reportDone)
    }

    /// 그룹 대화방 알림이 켜져 있나(키가 없으면 켜짐 — 서버 기본값).
    package var isTeamChatOn: Bool { teamChat ?? true }
}

package struct RegisterDeviceResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let deviceId: String?
    package let pushPrefs: PushPrefs?
    /// `unauthorized` 일 때 까닭(A45 12-08 — `device_removed` · `session_ended`). 옛 서버 · 다른 status 면 nil.
    /// 읽기는 `SignedInDeviceWire.sessionEnd(_:)` 한 곳이다.
    package let reason: String?
}

/// register_device 본문. nil 인 칸은 키가 빠진다(합성 Encodable) → 서버 기본값 null — **토큰이 nil 이면 서버가 기존 토큰을 유지한다.**
package struct RegisterDeviceRequest: Encodable, Equatable, Sendable {
    package let pInstallationId: String
    package let pPlatform: String
    package let pAppBuild: Int
    package let pAppVersion: String?
    package let pApnsToken: String?
    package let pApnsEnv: String?

    package init(pInstallationId: String, pPlatform: String, pAppBuild: Int, pAppVersion: String?, pApnsToken: String?, pApnsEnv: String?) {
        self.pInstallationId = pInstallationId
        self.pPlatform = pPlatform
        self.pAppBuild = pAppBuild
        self.pAppVersion = pAppVersion
        self.pApnsToken = pApnsToken
        self.pApnsEnv = pApnsEnv
    }

    /// 토큰과 환경은 **함께** 싣거나 함께 뺀다(서버 제약: 둘 다 null 이거나 둘 다 값). 맥은 둘 다 nil.
    package init(installationID: String, platform: ClientPlatform, appBuild: Int, appVersion: String?,
                 apnsToken: String?, apnsEnvironment: String?) {
        self.init(
            pInstallationId: installationID,
            pPlatform: platform.rawValue,
            pAppBuild: appBuild,
            pAppVersion: appVersion,
            pApnsToken: apnsEnvironment == nil ? nil : apnsToken,
            pApnsEnv: apnsToken == nil ? nil : apnsEnvironment
        )
    }
}

extension SupabaseWorkService {
    package nonisolated static let registerDevicePath = "/rest/v1/rpc/register_device"

    /// 기기 등록(설치마다 한 행 upsert). **profiles 의 판 번호 칸을 쓰지 않는다** — 서버가 단언한다(계약 1.4).
    /// 지금 함수를 옮긴 것이라 **던지는 꼴 그대로**다(옛 서버 · 함수 없음은 호출부가 `ServerCapability.isMissingFunction` 으로 접는다).
    /// `platform` 에는 기본값이 없다 — 폰 시험이 맥에서 돌아 `ClientPlatform.current` 가 macos 이기 때문(폰 전달 함수가 'ios' 를 넘긴다).
    package func registerDevice(
        accessToken: String,
        installationID: String,
        platform: ClientPlatform,
        appBuild: Int,
        appVersion: String?,
        apnsToken: String?,
        apnsEnvironment: String?
    ) async throws -> RegisterDeviceResponse {
        let data = try await send(
            path: Self.registerDevicePath,
            method: "POST",
            body: RegisterDeviceRequest(installationID: installationID, platform: platform, appBuild: appBuild, appVersion: appVersion,
                                        apnsToken: apnsToken, apnsEnvironment: apnsEnvironment),
            accessToken: accessToken,
            prefer: nil
        )
        return try decoder.decode(RegisterDeviceResponse.self, from: data)
    }
}
