import CheckCore
import Foundation

// 〔1.0.20 · DV-14 · 명세 10 '앱 있음 · 로그인 전'〕 초대 링크(`/g/<코드>`)를 로그아웃 상태에서 열면 링크를 보관하고(앱 모델 — 로그인 뒤 같은
// 초대 시트), 로그인 화면 위에 띠를 띄우고, 가입 화면 '초대 코드' 칸에 코드를 미리 채운다.
//  · 그룹 이름은 로그인 전에도 되는 `team_preview`(anon)로 묻는다. 켜는 날 전엔 서버가 일부러 not_enabled 를 준다(◇39) → 이름 없는 띠.
//  · 가입하며 그 코드로 들어갔으면(team_join 처리됨) 로그인 뒤 시트를 다시 띄우지 않는다.

/// 로그아웃 상태에서 받은 초대 한 건.
package struct MobileSignedOutInvite: Equatable, Sendable {
    /// 다듬은 코드(`normalizeInviteCode`).
    package let code: String
    /// 미리보기가 준 그룹 이름(모르면 nil — 켜는 날 전 · 옛 서버 · 망 실패).
    package var groupName: String?
    /// 미리보기가 말한 문제(없는 코드 · 만료 · 횟수 다 씀 · 가득) — 띠가 이 글로 바뀐다.
    package var problem: String?
    /// 〔그룹 사진 1.0.23 · 계약 group-photo-1206 §8-3-6〕 미리보기가 준 그룹 사진 주소(anon · 비공개 포함). 꼴이 틀리거나 없으면 nil.
    package var photoURL: URL?
    /// 〔1.0.25 · GGL §3-2〕 로그인 전 초대 미리보기에도 막힌 게임 한 줄(키만 — 사람 정보 없음). 문제가 있으면 nil.
    package var gameBlocksLine: String?

    package init(code: String, groupName: String? = nil, problem: String? = nil, photoURL: URL? = nil, gameBlocksLine: String? = nil) {
        self.gameBlocksLine = gameBlocksLine
        self.code = code
        self.groupName = groupName
        self.problem = problem
        self.photoURL = photoURL
    }

    /// 띠에 그룹 표지를 세울 이름 — 문제가 없고 · 이름을 알고 · **사진이 있을 때만**(계약 §8-3-6). 그 밖(문제 · 이름 모름 · 사진 없음)은 nil =
    /// 지금 봉투 그대로. 사진 주소가 있으면 받는 중 · 받기 실패에도 봉투로 되돌리지 않고 표지 부품이 첫 글자 네모를 그린다(§8-5-5).
    package var badgeName: String? {
        guard problem == nil, let groupName, !groupName.isEmpty, photoURL != nil else { return nil }
        return groupName
    }

    /// 띠 글자.
    package var bannerText: String {
        if let problem { return problem }
        if let groupName, !groupName.isEmpty { return MobileInviteBannerText.named(groupName) }
        return MobileInviteBannerText.generic
    }

    /// 미리보기 답 → 띠 재료(이름 · 문제). 모르는 답 · 켜는 날 전(not_enabled)은 이름 없는 띠.
    /// `projectURL` 이 nil 이면 사진 주소를 만들지 않는다(봉투 그대로).
    package static func resolved(code: String, response: GroupPreviewResponse?, projectURL: URL? = nil) -> MobileSignedOutInvite {
        guard let response else { return MobileSignedOutInvite(code: code) }
        switch response.status ?? .ok {
        case .ok:
            let photoURL = projectURL.flatMap { GroupPhoto.url(path: response.team?.photoPath, projectURL: $0) }
            return MobileSignedOutInvite(code: code, groupName: response.team?.name, photoURL: photoURL,
                                         gameBlocksLine: GamesTakedown.preJoinLine(response.team?.gameBlocks?.keys))
        case .notFound: return MobileSignedOutInvite(code: code, problem: GroupsText.previewNotFound)
        case .expired: return MobileSignedOutInvite(code: code, problem: GroupsText.joinExpired)
        case .usedUp: return MobileSignedOutInvite(code: code, problem: GroupsText.joinUsedUp)
        case .full: return MobileSignedOutInvite(code: code, problem: GroupsText.joinFull)
        default: return MobileSignedOutInvite(code: code)
        }
    }
}

package enum MobileInviteBannerText {
    package static func named(_ name: String) -> String { "'\(name)' 초대를 받았어요 · 로그인하거나 가입하면 이어서 볼 수 있어요" }
    package static let generic = "그룹 초대를 받았어요 · 로그인하거나 가입하면 이어서 볼 수 있어요"
}

extension MobileSessionStore {
    /// 로그아웃 상태에서 초대 링크를 보관했다 — 띠를 세우고 그룹 이름을 anon 미리보기로 묻는다. 로그인 상태 · 빈 코드면 아무것도 안 한다.
    /// 같은 코드를 다시 받으면 묻지 않는다. 늦게 온 답(그 사이 로그인 · 다른 코드)은 버린다. 반환 Task 는 시험이 기다리는 손잡이다.
    @discardableResult
    package func noteSignedOutInvite(code raw: String) -> Task<Void, Never>? {
        let code = SupabaseWorkService.normalizeInviteCode(raw)
        guard !code.isEmpty, !isSignedIn else { return nil }
        guard signedOutInvite?.code != code else { return nil }
        signedOutInvite = MobileSignedOutInvite(code: code)
        inviteJoinedAtSignUp = nil
        invitePreviewSerial &+= 1
        let serial = invitePreviewSerial
        let service = self.service
        return Task { @MainActor [weak self] in
            let response = try? await service.previewGroup(code: code)
            guard let self, self.invitePreviewSerial == serial, !self.isSignedIn, self.signedOutInvite?.code == code else { return }
            self.signedOutInvite = MobileSignedOutInvite.resolved(code: code, response: response ?? nil, projectURL: service.projectURL)
        }
    }

    /// 가입하며 이 코드로 그룹에 들어갔다(가입 스토어가 합류 성공 뒤 부른다).
    package func noteInviteJoinedAtSignUp(code raw: String) {
        let code = SupabaseWorkService.normalizeInviteCode(raw)
        guard !code.isEmpty else { return }
        inviteJoinedAtSignUp = code
    }

    /// 로그인했다 — 띠를 내린다. 보관한 초대가 가입하며 이미 처리한 코드면 true(앱 모델이 시트를 다시 띄우지 않는다).
    @discardableResult
    package func takeSignedOutInvite(route code: String?) -> Bool {
        let joined = code.map { SupabaseWorkService.normalizeInviteCode($0) }.flatMap { $0 == inviteJoinedAtSignUp ? true : nil } ?? false
        signedOutInvite = nil
        inviteJoinedAtSignUp = nil
        invitePreviewSerial &+= 1
        return joined
    }
}
