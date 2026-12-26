"""사람이 터미널에서 치는 것처럼 명령을 돌리고, [y/n] 을 물으면 y 를 누른다. 사용: tty.py <초> <명령>   (끝값 = 명령의 끝값, 시간이 다 되면 124)
마지막 줄에 물은 횟수와 물은 글을 적는다."""
import os, pty, re, select, signal, sys, time
limit, command = float(sys.argv[1]), sys.argv[2]
pid, fd = pty.fork()
if pid == 0: os.execvp("zsh", ["zsh", "-c", command])
end, seen, asked, code = time.time() + limit, "", [], None
while True:
    if time.time() > end: os.kill(pid, signal.SIGKILL); code = 124; break
    if select.select([fd], [], [], 0.5)[0]:
        try: data = os.read(fd, 65536)
        except OSError: break
        if not data: break
        text = data.decode("utf-8", "replace"); sys.stdout.write(text.replace("\r\n", "\n").replace("\r", "\n")); sys.stdout.flush(); seen += text
        if "[y/n]" in seen:
            line = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", seen[:seen.rindex("[y/n]") + 5]).strip().splitlines()[-1]
            asked.append(line.strip()); seen = ""; time.sleep(1); os.write(fd, b"y")
status = os.waitpid(pid, 0)[1]
if code is None: code = os.waitstatus_to_exitcode(status)
print(f"\nASKED|{len(asked)}번|" + " / ".join(asked)); sys.exit(code if code >= 0 else 128 - code)
