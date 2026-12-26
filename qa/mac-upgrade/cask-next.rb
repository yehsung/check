# Homebrew Cask 템플릿.
# scripts/release-brew.sh 가 version/sha256/owner 자리표시자를 릴리즈 값으로 치환해
# tap 저장소(<owner>/homebrew-check)의 Casks/aing-check.rb 로 복사합니다.
# 직접 수정할 필요는 없습니다. 배포 흐름은 docs/release.md 참고.
cask "aing-check" do
  version "__VERSION__"
  sha256 "__SHA256__"

  url "https://github.com/__GH_OWNER__/check/releases/download/v#{version}/aing-check.zip"
  name "aing-check"
  desc "Menu bar work timer with groups, chat and mini-games"
  homepage "https://aing-check.com"

  depends_on macos: :sonoma

  # 배포 zip 은 aing-check/ 폴더 아래에 aing-check.app 을 담는다 (설치하기.command 동봉).
  app "aing-check/aing-check.app"

  # 앱은 Developer ID 서명 + 공증 + 스테이플되어 있으므로 quarantine 조치 불필요.

  # 삭제/업그레이드 시 실행 중인 앱을 먼저 종료한다(앱의 종료 훅이 근무중이면 퇴근 동기화 후 종료).
  uninstall quit: "kingcheck"

  # 삭제 시 정리: Bundle ID 는 kingcheck.
  zap trash: [
    "~/Library/Preferences/kingcheck.plist",
    "~/Library/Caches/kingcheck",
    "~/Library/HTTPStorages/kingcheck",
    "~/Library/Saved Application State/kingcheck.savedState",
  ]

  # 설치 끝에 앱을 여는 단계는 두지 않는다. brew(6.0.16 부터)는 설치 뒤 단계를 격리해서 돌리고 그 안에서 앱 열기를 막는다 —
  # 늦춰서 다시 열어도 같고, 새로 까는 사람에게 영어 오류만 보였다. 업그레이드 때 켜져 있던 앱을 다시 켜는 일은 brew 가
  # 위 uninstall quit 을 보고 스스로 한다. 처음 까는 사람에게는 brew 가 맨 끝에 보여 주는 이 안내로 알린다.
  caveats <<~EOS
    앱이 안 보이면 응용 프로그램에서 aing-check를 열어 주세요. 화면 맨 위 메뉴 막대에 나타나요.
  EOS
end
