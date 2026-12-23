#!/usr/bin/env python3
"""시험 녹화에서 앱 화면이 정말 밝았는지 · 어두웠는지 잰다(0~100: 화면 왼쪽 가장자리가 밝은 장면의 비율).

휴대폰만 밝게 바꾸고 앱은 어두운 채로 '밝은 모드 통과'라고 적은 일이 있었다(12-23). 앱 기본은 휴대폰과 상관없이 어둡다.
사용: app-brightness.py <녹화.mp4 | 화면 사진(.jpg)이 든 폴더>
"""
import os
import subprocess
import sys

W, H = 20, 40
source = ["-framerate", "1", "-pattern_type", "glob", "-i", os.path.join(sys.argv[1], "*.jpg")] if os.path.isdir(sys.argv[1]) else ["-i", sys.argv[1]]
raw = subprocess.run(["ffmpeg", "-v", "error", *source, "-vf", f"fps=1,scale={W}:{H}:flags=area,format=gray", "-f", "rawvideo", "-"],
                     capture_output=True, check=True).stdout
frames = [raw[i:i + W * H] for i in range(0, len(raw) - W * H + 1, W * H)]


def edge(frame):  # 왼쪽 가장자리 한 줄(위 · 아래 막대를 뺀 가운데)의 중앙값
    column = sorted(frame[y * W] for y in range(8, 34))
    return column[len(column) // 2]


bright = sum(edge(f) > 190 for f in frames)
print(round(100 * bright / len(frames)) if frames else -1)
