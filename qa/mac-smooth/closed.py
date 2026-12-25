# closed.py <결과 폴더> — 빨간 단추로 창을 닫은 뒤 화면 신호(6)가 끊겼는지. 닫기 앞에는 들었어야 한다(안 그러면 헛초록).
import re, struct, sys
d = open(sys.argv[1] + '/frames.bin', 'rb').read()
beats = [r[1] for r in (struct.unpack_from('<4d', d, i * 32) for i in range(len(d) // 32)) if r[0] == 6]
m = re.search(r'닫기 누름 ([0-9.]+) 단계 (-?\d+)', open(sys.argv[1] + '/journal.txt', encoding='utf-8').read())
if not m: print('닫기를 못 눌러 봄'); sys.exit(1)
at = float(m[1]); before = sum(at - 1 < b < at for b in beats); after = [b - at for b in beats if b > at]; late = sum(b > 0.5 for b in after)
line = f'{sys.argv[1].split("/")[-1]}: 닫기 앞 1초에 들은 신호 {before} · 닫은 뒤 마지막 신호 {max(after, default=0):.2f}초 · 0.5초 넘어서 {late} · 닫을 때 단계 {m[2]}'
print(line); open(sys.argv[1] + '/closed.txt', 'w', encoding='utf-8').write(line + '\n')
sys.exit(0 if before >= 30 and late == 0 and m[2] == '1' else 1)
