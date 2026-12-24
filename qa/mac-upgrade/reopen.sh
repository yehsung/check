#!/bin/bash
# 켜져 있는 앱이 다른 자리의 자기 사본을 열 때 맥이 새 프로세스를 띄우는가. 창 없는 작은 앱으로 잰다. 사용: reopen.sh <빈 폴더>
set -u; W="$1"; mkdir -p "$W/src" "$W/dst"
cat > "$W/main.swift" <<'S'
import AppKit
let log = NSHomeDirectory() + "/reopen.log"
func note(_ s: String) { let h = FileHandle(forWritingAtPath: log)!; h.seekToEndOfFile(); h.write((s + "\n").data(using: .utf8)!) }
let here = Bundle.main.bundlePath, me = ProcessInfo.processInfo.processIdentifier
final class D: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_: Notification) {
        note("켜짐 pid \(me) \(here.contains("/src/") ? "옛 자리" : "새 자리")")
        guard here.contains("/src/") else { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { exit(0) }; return }
        let c = NSWorkspace.OpenConfiguration(); c.createsNewApplicationInstance = FileManager.default.fileExists(atPath: NSHomeDirectory() + "/reopen.new")
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: here.replacingOccurrences(of: "/src/", with: "/dst/")), configuration: c) { app, error in
            note("열기 답: \(app.map { "pid \($0.processIdentifier)" } ?? "없음")\(app?.processIdentifier == me ? " = 자기 자신" : "") 오류 \(error.map { "\($0)" } ?? "없음")"); exit(0)
        }
    }
}
let d = D(); NSApplication.shared.delegate = d; NSApplication.shared.setActivationPolicy(.accessory); NSApp.run()
S
mkdir -p "$W/src/Probe.app/Contents/MacOS"
cat > "$W/src/Probe.app/Contents/Info.plist" <<'S'
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.aingcheck.qa.probe</string><key>CFBundleExecutable</key><string>Probe</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>LSUIElement</key><true/></dict></plist>
S
xcrun swiftc -o "$W/src/Probe.app/Contents/MacOS/Probe" "$W/main.swift" || exit 1
codesign -s - --force "$W/src/Probe.app"; ditto "$W/src/Probe.app" "$W/dst/Probe.app"; : > ~/reopen.log
for mode in 지금처럼 새로띄우기 지금처럼 새로띄우기; do
  [ "$mode" = 새로띄우기 ] && touch ~/reopen.new || { [ -e ~/reopen.new ] && mv ~/reopen.new "$W/reopen.old"; }
  echo "── $mode" >> ~/reopen.log; open "$W/src/Probe.app"; sleep 4
  echo "새 자리 프로세스 $(pgrep -f "^$W/dst/Probe.app/" | wc -l | tr -d ' ')개" >> ~/reopen.log; sleep 5
done
cat ~/reopen.log
