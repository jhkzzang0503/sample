# 시험 묶음 runner — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh runner 로
# shellcheck shell=bash
# 묶음순서: 100
# 설명: wsl-run.sh WSL 실행기 — WSL 경로 · Git Bash 경로 · 환경 실패면 Git Bash 로 다시 · 시험 실패는 다시 안 돌림 · 바깥 NO_WSL 무시 · 직접 읽기 멈춤 · 배포 고르기 · 점검 (가짜 wsl.exe · #448)
# 설명: WSL 이 있으면 묶음을 WSL 에서 돌린다(「실행: WSL」 한 줄 · 없거나 --gitbash 면 Git Bash · release(빌드 사례) 는 항상 Git Bash · releasedry 는 WSL) — 시험은 실제 네트워크에 접속하지 않음
# ============================================================ runner (#448)
# WSL 실행기(wsl-run.sh) — 가짜 wsl.exe(WSL_EXE)로 Windows · WSL 두 경로를 같은 PC 에서 돌린다. 진짜 WSL 은 쓰지 않는다.
t_runner() {
  echo "[runner] WSL 실행기 — WSL 경로 · Git Bash 경로 · 환경 실패 · 시험 실패 · 바깥 NO_WSL · 배포 고르기 (가짜 wsl.exe)"
  local R="$W/runner" stub="$W/runner/stub"
  mkdir -p "$stub" "$R/app" || { bad "시험 폴더 준비 실패"; return; }
  # 가짜 wsl.exe — 호출을 기록 · -l -q 는 FAKE_DISTROS · -d <배포> -e <명령…> 은 이 PC 에서 그대로 실행
  #   FAKE_BAD 에 든 배포는 git 이 없는 것처럼 · FAKE_BROKEN=1 이면 아무것도 실행하지 않고 실패(wsl.exe 오류 흉내)
  cat > "$stub/wsl.exe" <<'FAKE'
#!/usr/bin/env bash
echo "$*" >> "$FAKE_LOG"
[ -z "${FAKE_BROKEN:-}" ] || { echo "Wsl/Service/E_FAIL" >&2; exit 1; }
if [ "$1" = -l ]; then printf '%s\n' ${FAKE_DISTROS:-}; exit 0; fi
[ "$1" = -d ] && [ "$3" = -e ] || exit 1
d="$2"; shift 3
case " ${FAKE_BAD:-} " in *" $d "*) printf 'git\n@@ok\n'; exit 0 ;; esac
case " ${FAKE_DISTROS:-} " in *" $d "*) ;; *) echo "배포 없음: $d" >&2; exit 1 ;; esac
exec env -i PATH="$PATH" HOME="$HOME" TMPDIR="${TMPDIR:-/tmp}" "$@"   # 진짜 wsl.exe 처럼 바깥 환경 변수를 넘기지 않음
FAKE
  chmod +x "$stub/wsl.exe"
  # Git Bash 에는 wslpath 가 없다 — cygpath 로 대신하는 가짜 (WSL 에서 돌 때는 진짜 wslpath 그대로)
  command -v wslpath >/dev/null 2>&1 || printf '#!/bin/sh\n[ "$1" = -u ] && shift\ncygpath -u "$1"\n' > "$stub/wslpath"
  chmod +x "$stub"/* 2>/dev/null
  # 실행기를 부르는 작은 스크립트 — WSL 로 실행되면 거기서 끝 · 아니면 Git Bash 로 inner.sh
  cat > "$R/app/driver.sh" <<'EOF'
#!/usr/bin/env bash
D="$(cd "$(dirname "$0")" && pwd)"
. "$1/wsl-run.sh" && wsl_dispatch "$D" inner.sh
bash "$D/inner.sh"
EOF
  cat > "$R/app/inner.sh" <<'EOF'
echo "inner allow=${ALLOW_WSL:-} runner=${AX_RUNNER:-} fwd=${TOOL_TESTS_X:-} other=${OTHER_X:-} dir=$(basename "$(pwd)")" | tee -a "$TOOL_TESTS_RUNS"
exit "${TOOL_TESTS_RC:-0}"
EOF
  export FAKE_LOG="$R/wsl.log" TOOL_TESTS_RUNS="$R/runs"
  # 시험 바깥의 실행기 상태(AX_RUNNER · ALLOW_WSL)를 지우고 가짜 wsl.exe · 시험용 저장 파일로
  drv() { env -u AX_RUNNER -u ALLOW_WSL -u NO_WSL -u _AX_GITBASH_INNER -u WSL_DISTRO WSL_EXE="$stub/wsl.exe" WSL_PROBE_FILE="$R/probe" PATH="$stub:$PATH" "$@" bash "$R/app/driver.sh" "$HERE"; }
  reset() { rm -f "$R/probe" "$FAKE_LOG" "$TOOL_TESTS_RUNS"; }

  reset
  check "WSL 있으면 「실행: WSL」 · 안쪽에서만 ALLOW_WSL · 접두어 변수만 넘김 · 같은 폴더" 0 "inner allow=1 runner=wsl fwd=a other= dir=app" "실행: Git Bash" -- drv FAKE_DISTROS=Ubuntu TOOL_TESTS_X=a OTHER_X=b
  grep -q '^실행: WSL (Ubuntu)$' <<< "$OUT" && [ "$(grep -c . "$TOOL_TESTS_RUNS")" = 1 ] && [ "$(cat "$R/probe")" = "ok Ubuntu" ] \
    && ok "WSL 로 한 번만 실행 · 점검 결과 저장(ok Ubuntu)" || bad "WSL 실행 횟수 · 저장 이상" "$OUT"$'\n'"$(cat "$R/probe" 2>/dev/null)"
  : > "$FAKE_LOG"
  drv FAKE_DISTROS=Ubuntu >/dev/null 2>&1
  ! grep -q -- '-l -q' "$FAKE_LOG" && ok "두 번째부터는 저장값을 씀(배포 목록을 다시 묻지 않음)" || bad "매번 점검함" "$(cat "$FAKE_LOG")"

  reset
  check "시험 실패(종료 1)는 그대로 · Git Bash 로 다시 돌리지 않음" 1 "실행: WSL" "Git Bash 로 다시" -- drv FAKE_DISTROS=Ubuntu TOOL_TESTS_RC=1
  [ "$(grep -c . "$TOOL_TESTS_RUNS")" = 1 ] && ok "시험 실패 뒤 실행 1번" || bad "시험 실패 뒤 다시 실행함" "$(cat "$TOOL_TESTS_RUNS")"

  reset; echo "ok Ubuntu" > "$R/probe"
  check "환경 실패(wsl.exe 오류)면 알리고 Git Bash 로 다시" 0 "WSL 실행 실패(환경" "" -- drv FAKE_DISTROS=Ubuntu FAKE_BROKEN=1
  grep -q 'inner allow= runner=gitbash' <<< "$OUT" && [ "$(grep -c . "$TOOL_TESTS_RUNS")" = 1 ] && [ ! -e "$R/probe" ] \
    && ok "환경 실패 — Git Bash 로 1번 · ALLOW_WSL 없음 · 저장값 지움(다음에 다시 점검)" || bad "환경 실패 뒤 처리 이상" "$OUT"

  reset
  reset
  check "WSL 배포가 없으면 Git Bash 로 지금처럼" 0 "실행: Git Bash (WSL 없음" "실행: WSL" -- drv FAKE_DISTROS=
  [ "$(cat "$R/probe")" = none ] && ok "배포 없음 — 저장(none)" || bad "배포 없음 저장 이상" "$(cat "$R/probe" 2>/dev/null)"

  reset
  check "기본 배포에 git 이 없으면 다음 배포(bash · git 있는 것)를 씀" 0 "실행: WSL (Ubuntu)" "" -- drv "FAKE_DISTROS=docker-desktop Ubuntu" FAKE_BAD=docker-desktop
  grep -q -- '-d Ubuntu -e bash' "$FAKE_LOG" && ok "고른 배포를 -d 로 지정해 실행" || bad "-d 배포 지정 없음" "$(cat "$FAKE_LOG")"
  reset
  check "WSL_DISTRO 로 배포 지정" 0 "실행: WSL (Debian)" "" -- drv "FAKE_DISTROS=Ubuntu Debian" WSL_DISTRO=Debian
  check "점검 명령 — 빠진 것 출력" 0 "없음: git" "" -- env WSL_EXE="$stub/wsl.exe" WSL_PROBE_FILE="$R/probe" FAKE_DISTROS=docker-desktop FAKE_BAD=docker-desktop bash "$HERE/wsl-run.sh" check
  # Windows 전용 묶음(release · build.sh 가 Windows tools/ 로 산출물) — 항상 Git Bash · dry-run 만 쓰는 releasedry 는 WSL (#1016)
  ( . "$HERE/wsl-run.sh" && wsl_windows_only release && ! wsl_windows_only brief && ! wsl_windows_only releasedry ) && ok "release 는 Windows 전용 묶음(Git Bash) · brief · releasedry 는 아님" || bad "Windows 전용 묶음 목록 이상"
  # WSL 에서 도는 releasedry 는 빌드가 도는 호출(--dry-run 없는 release.sh)을 갖지 않는다 — WSL 에는 Windows 의 node · npm 이 없음 (#1016)
  [ -f "$HERE/tests/releasedry.sh" ] && [ "$(grep -cE -- '-- bash scripts/release\.sh' "$HERE/tests/releasedry.sh")" -gt 0 ] && ! grep -qv -- '--dry-run' < <(grep -E -- '-- bash scripts/release\.sh' "$HERE/tests/releasedry.sh") && ok "releasedry 묶음의 release.sh 호출은 모두 --dry-run" || bad "releasedry 에 빌드가 도는 release.sh 호출이 있거나 묶음 파일이 없음"
  # --gitbash (#1011) — test-scripts.sh 사본 + 가짜 묶음 · 가짜 wsl.exe. WSL 이 있어도 wsl.exe 를 부르지 않고 Git Bash · 하위 묶음도 이어받음 · WSL 이 없으면 건너뜀(종료 0)
  local S="$R/scripts"
  mkdir -p "$S/tests" && cp "$HERE/test-scripts.sh" "$HERE/wsl-run.sh" "$S/" && cp "$HERE/tests/common.sh" "$S/tests/" || { bad "--gitbash 시험 폴더 준비 실패"; return; }
  printf '# 묶음순서: 1\nbundle_g1() { ok "g1 gb=${_AX_GITBASH_INNER:-없음}"; }\n' > "$S/tests/g1.sh"
  printf '# 묶음순서: 2\nbundle_g2() { ok "g2 gb=${_AX_GITBASH_INNER:-없음}"; }\n' > "$S/tests/g2.sh"
  gb() { env -u AX_RUNNER -u ALLOW_WSL -u NO_WSL -u _AX_GITBASH_INNER -u WSL_DISTRO WSL_EXE="$stub/wsl.exe" WSL_PROBE_FILE="$R/probe" PATH="$stub:$PATH" "$@"; }
  reset
  check "--gitbash — WSL 이 있어도 wsl.exe 를 부르지 않고 Git Bash 로 (묶음 하나)" 0 "g1 gb=1" "실행: WSL" -- gb FAKE_DISTROS=Ubuntu bash "$S/test-scripts.sh" --gitbash g1
  grep -q '실행: Git Bash' <<< "$OUT" && [ ! -s "$FAKE_LOG" -o -z "$(grep -- '-e bash' "$FAKE_LOG" 2>/dev/null)" ] && ok "--gitbash — 「실행: Git Bash」 · WSL 안쪽 실행(-e bash) 없음" || bad "--gitbash 인데 WSL 로 실행" "$OUT"$'\n'"$(cat "$FAKE_LOG" 2>/dev/null)"
  reset
  check "--gitbash — 동시 실행 하위 묶음도 Git Bash 를 이어받음 (묶음 둘)" 0 "g2 gb=1" "실행: WSL" -- gb FAKE_DISTROS=Ubuntu bash "$S/test-scripts.sh" --gitbash g1 g2
  [ "$(grep -c 'gb=1' <<< "$OUT")" = 2 ] && [ -z "$(grep -- '-e bash' "$FAKE_LOG" 2>/dev/null)" ] && ok "--gitbash — 하위 묶음 둘 다 Git Bash 표시 · WSL 안쪽 실행 없음" || bad "하위 묶음이 Git Bash 표시를 이어받지 않음" "$OUT"
  reset
  check "--gitbash 없이는 같은 PC 에서 WSL 로 돈다(비교용)" 0 "실행: WSL (Ubuntu)" "gb=1" -- gb FAKE_DISTROS=Ubuntu bash "$S/test-scripts.sh" g1
  reset
  check "--gitbash — WSL 이 없으면 건너뜀을 알리고 아무것도 안 돌고 종료 0" 0 "건너뜀" "g1 gb" -- gb FAKE_DISTROS= bash "$S/test-scripts.sh" --gitbash g1
  grep -q '^결과:' <<< "$OUT" && bad "WSL 이 없는데 시험이 돎" "$OUT" || ok "--gitbash — WSL 없음: 시험 결과 줄 없음"
  # 환경 실패로 Git Bash 가 된 실행은 장부에도 Git Bash (#1364) · 실행기 없이 공용 파일을 직접 읽으면 멈춤
  cp "$HERE/test-cache.sh" "$HERE/gate-log.sh" "$S/"; reset; echo "ok Ubuntu" > "$R/probe"
  gb FAKE_DISTROS=Ubuntu FAKE_BROKEN=1 TEST_LEDGER_FILE="$R/ledger.tsv" env -u TEST_SCRIPTS_INNER bash "$S/test-scripts.sh" g1 >/dev/null 2>&1
  [ "$(cut -f6 "$R/ledger.tsv" 2>/dev/null)" = "Git Bash(자동)" ] && ok "환경 실패 뒤 장부의 실행 환경 = Git Bash(자동)" || bad "장부의 실행 환경 이상" "$(cat "$R/ledger.tsv" 2>/dev/null)"
  # 바깥의 NO_WSL · AX_RUNNER — 맨 위 실행에서 지우고 WSL 로 돈다 (#1364)
  local v
  for v in NO_WSL=1 AX_RUNNER=gitbash; do
    reset
    check "바깥의 $v 은 무시 — WSL 로 돌고 한 줄 알림" 0 "바깥의 ${v%=*} 은(는) 무시합니다" "실행: Git Bash" -- gb FAKE_DISTROS=Ubuntu "$v" env -u _AX_FROM_RUNNER -u TEST_SCRIPTS_INNER TEST_LEDGER_FILE="$R/l-$v" bash "$S/test-scripts.sh" g1
    [ "$(cut -f6 "$R/l-$v" 2>/dev/null)" = WSL ] && grep -q '^실행: WSL (Ubuntu)$' <<< "$OUT" && ok "$v — 안쪽이 WSL 에서 돌고 장부 한 줄" || bad "$v — WSL 로 안 돌거나 장부 이상" "$OUT"$'\n'"$(cat "$R/l-$v" 2>/dev/null)"
  done
  rm -f "$R/ledger.tsv"; reset
  gb FAKE_DISTROS=Ubuntu TEST_LEDGER_FILE="$R/ledger.tsv" env -u TEST_SCRIPTS_INNER bash "$S/test-scripts.sh" --gitbash g1 >/dev/null 2>&1
  [ "$(cut -f6 "$R/ledger.tsv" 2>/dev/null)" = "Git Bash(지정)" ] && ok "--gitbash 로 돈 것은 장부에 Git Bash(지정)" || bad "--gitbash 장부 이상" "$(cat "$R/ledger.tsv" 2>/dev/null)"
  check "실행기 없이 시험 공용 파일을 직접 읽으면 까닭 · 옳은 명령을 알리고 멈춤" 2 "bash scripts/test-scripts.sh <묶음>" "읽은 뒤" -- env -u _AX_FROM_RUNNER bash -c '. "$1"; echo "읽은 뒤"' _ "$HERE/tests/common.sh"
  # --only (#1364) — 사례 함수 하나만 WSL 에서 · 저장 결과를 읽지도 남기지도 않음 · 장부에 사례 이름
  printf 't_one() { ok "하나 ran"; }\nt_two() { ok "둘 ran"; }\nt_empty() { :; }\nbundle_g3() { t_one; t_two; }\n' > "$S/tests/g3.sh"
  git -C "$R" init -q && git -C "$R" add scripts && git -C "$R" -c user.name=t -c user.email=t@t commit -qm s || bad "--only 시험 레포 준비 실패"
  only() { gb FAKE_DISTROS=Ubuntu TEST_LEDGER_FILE="$R/only.tsv" env -u TEST_SCRIPTS_INNER -u TOOL_TESTS_NO_CACHE bash "$S/test-scripts.sh" g3 "$@"; }
  reset; rm -rf "$R/only.tsv" "$R/.git/tool-tests-cache"
  check "--only — 그 사례만 WSL 에서 돎" 0 "둘 ran" "하나 ran" -- only --only t_two
  [ "$(cut -f3,6 "$R/only.tsv" 2>/dev/null)" = "g3:t_two	WSL" ] && [ -z "$(ls "$R/.git/tool-tests-cache" 2>/dev/null)" ] && ok "--only — 장부에 「묶음:사례」 · 저장 결과를 남기지 않음" || bad "--only 장부 · 저장 이상" "$(cat "$R/only.tsv" 2>/dev/null)"
  only >/dev/null 2>&1
  check "--only — 묶음의 저장 결과가 있어도 재사용하지 않고 돌림" 0 "둘 ran" "(재사용)" -- only --only t_two
  check "--only — 없는 이름이면 있는 이름을 보이고 실패" 2 "t_one" "ran" -- only --only t_none
  check "--only — 이름이 비면 전체를 돌지 않고 실패" 2 "--only 뒤에" "ran" -- only --only ""
  check "--only — 돈 사례가 없으면 실패" 1 "돈 사례가 없음" "" -- only --only t_empty
  # git 레포가 아닌 사본의 실행은 장부에 남기지 않음 (#1364) — 옛 코드 확인용 사본이 진짜 장부에 「실패」로 섞이지 않게
  mkdir -p "$W/runner-copy" && cp -r "$S" "$W/runner-copy/" || bad "사본 준비 실패"
  lg() { gb FAKE_DISTROS=Ubuntu GATE_LOG_FILE="$1/gate-log.tsv" env -u TEST_SCRIPTS_INNER -u TEST_LEDGER_FILE bash "$2/test-scripts.sh" g1 >/dev/null 2>&1; }
  reset; mkdir -p "$R/nl" "$R/yl"; lg "$R/nl" "$W/runner-copy/scripts"; lg "$R/yl" "$S"
  [ ! -e "$R/nl/test-ledger.tsv" ] && [ -s "$R/yl/test-ledger.tsv" ] && ok "장부 — git 레포가 아닌 사본은 남기지 않고 레포에서는 남김" || bad "사본 장부 이상" "$(cat "$R/nl/test-ledger.tsv" "$R/yl/test-ledger.tsv" 2>&1)"
  unset FAKE_LOG TOOL_TESTS_RUNS
}

# ============================================================ runner — 복사본 (#1404)
# check-mix.sh · check-security.sh 를 WSL 디스크의 복사본에서 — 가짜 wsl.exe(이 PC 에서 그대로 실행) · 로컬 origin. 진짜 WSL · 네트워크는 쓰지 않는다.
# 안쪽의 git 은 「진짜 레포(작업 레포)를 대면 실패(99)하고 적는」 가짜를 거친다 — WSL 의 git 이 진짜 레포에 닿지 않음을 본다.
t_copy() {
  echo "[runner] 복사본에서 돌리기 (#1404) — 처음 만들기 · 받기 · 부른 쪽 판 · Git Bash 로 돌아오기 · 끊김 · 함께 받기 · 진짜 레포 그대로"
  mkrepo cp || { bad "시험 레포 준비 실패"; return; }
  local d="$W/cp" work="$W/cp/work" stub="$W/cp/stub" C="$W/cp/copies" rg ra before snap0 snap1 a b n u
  mkdir -p "$stub/in" || { bad "시험 폴더 준비 실패"; return; }
  branch "$work" issue/5-x prod docs/a.md "#5 문서" || { bad "시험 브랜치 준비 실패"; return; }
  git -C "$work" checkout -q prod && git -C "$work" worktree add -q "$d/wt5" issue/5-x 2>/dev/null || { bad "시험 작업 폴더 준비 실패"; return; }
  rg="$(command -v git)"
  # 안쪽 git — 진짜 레포(…/cp/work · …/cp/wt5)를 대면 실패 · 표시 파일이 있으면 받기를 흉내(로그인 필요 · 느림)
  cat > "$stub/in/git" <<EOF
#!/usr/bin/env bash
hit() { echo "\$1: \$(pwd) — \$2" >> "$d/poison.log"; exit 99; }
case "\$(pwd -P 2>/dev/null)/" in */cp/work/*|*/cp/wt5/*) hit cwd "\$*" ;; esac
for a in "\$@" "\${GIT_DIR:-}" "\${GIT_WORK_TREE:-}"; do case "\$a" in */cp/work*|*/cp/wt5*|*\\\\cp\\\\work*|*\\\\cp\\\\wt5*) hit arg "\$*" ;; esac; done
[ ! -e "$d/nocommit" ] || case " \$* " in *" commit-tree "*) echo "fatal: unable to auto-detect email address" >&2; exit 128 ;; esac
case " \$* " in *" fetch "*)
  [ ! -e "$d/notags" ] || case " \$* " in *" --tags "*) exit 1 ;; esac
  [ ! -e "$d/noauth" ] || { echo "fatal: could not read Username for 'https://example.invalid': terminal prompts disabled" >&2; exit 128; }
  [ ! -e "$d/slow" ] || sleep 6
  [ ! -e "$d/nofetch" ] || { echo "fatal: unable to access: Could not resolve host" >&2; exit 128; } ;;
esac
exec "$rg" "\$@"
EOF
  ra="$(command -v awk)"
  printf '#!/bin/sh\n[ ! -e "%s/oldawk" ] || case "$*" in *"{36,}"*) exit 1 ;; esac\nexec "%s" "$@"\n' "$d" "$ra" > "$stub/in/awk"
  cat > "$stub/wsl.exe" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "\$FAKE_LOG"
[ -z "\${FAKE_BROKEN:-}" ] || { echo "Wsl/Service/E_FAIL" >&2; exit 1; }
if [ "\$1" = -l ]; then [ -z "\${FAKE_HANG:-}" ] || exec sleep 4; printf '%s\n' \${FAKE_DISTROS:-}; exit 0; fi
[ "\$1" = -d ] && [ "\$3" = -e ] || exit 1
shift 3
if [ -n "\${FAKE_RC:-}" ]; then case " \$* " in *" -- "*) env -i PATH="$stub/in:\$PATH" HOME="\$HOME" TMPDIR="\${TMPDIR:-/tmp}" GIT_ALLOW_PROTOCOL=file "\$@"; exit "\$FAKE_RC" ;; esac; fi
exec env -i PATH="$stub/in:\$PATH" HOME="\$HOME" TMPDIR="\${TMPDIR:-/tmp}" GIT_ALLOW_PROTOCOL=file "\$@"
EOF
  printf '#!/bin/sh\necho "gh $*" >> "%s/gh.log"\ncase "$1" in --version) exit 0 ;; esac\nexit 1\n' "$d" > "$stub/gh"
  command -v wslpath >/dev/null 2>&1 || printf '#!/bin/sh\n[ "$1" = -u ] && shift\ncygpath -u "$1"\n' > "$stub/wslpath"
  chmod +x "$stub"/* "$stub/in/git" "$stub/in/awk"
  # (시험 묶음이 WSL 에서 돌 때는 바깥의 ALLOW_WSL 을 그대로 둔다 — Git Bash 로 돌아온 대상 스크립트가 멈추지 않게)
  # 어디서 돌았는지 적는 작은 스크립트 — 실행기를 스스로 부른다(대상 스크립트와 같은 모양)
  cat > "$work/scripts/probe.sh" <<'EOF'
#!/usr/bin/env bash
. "$(dirname "$0")/wsl-run.sh"; WSL_COPY_ENV=("X_IN=a b"); WSL_COPY_PATHENV=("P_IN=$(cd "$(dirname "$0")" && pwd)/probe.sh" "N_IN=/dev/null"); wsl_copy_dispatch "$0" "$@" || :
echo "probe where=${AX_RUNNER:-gitbash} allow=${ALLOW_WSL:-} x=${X_IN:-} p=$([ -f "${P_IN:-/nonexistent}" ] && echo 읽힘) n=${N_IN:-} who=${GIT_AUTHOR_NAME:-}/${GIT_COMMITTER_EMAIL:-} ab=$(git rev-parse --short origin/prod 2>/dev/null | tr -d '\n' | wc -c | tr -d ' ') top=$(basename "$(git rev-parse --show-toplevel)") gone=$(git rev-parse --verify -q origin/issue/9-gone >/dev/null && echo 있음 || echo 없음) tag=$(git tag -l 'PROD-*' | head -1) args=$*" | tee -a "$PROBE_LOG"
case "${1:-}" in rc*) exit "${1#rc}" ;; hang) [ "${AX_RUNNER:-}" != wsl ] || sleep 12 ;; die) [ "${AX_RUNNER:-}" != wsl ] || { kill -9 "$PPID"; sleep 0.3; } ;; esac
exit 0
EOF
  export FAKE_LOG="$d/wsl.log" PROBE_LOG="$d/runs"
  # 받는 주소 — Git Bash 의 git 은 /tmp/… 인자를 Windows 경로로 바꿔 적으므로 처음부터 그 모양으로 준다(복사본의 origin 비교가 글자 비교라서)
  local U="$d/origin.git"; ! command -v cygpath >/dev/null 2>&1 || U="$(cygpath -m "$U")"
  cpr() { ( cd "$work" && env -u AX_RUNNER -u NO_WSL -u _AX_GITBASH_INNER -u WSL_DISTRO -u WSL_COPY WSL_EXE="$stub/wsl.exe" WSL_PROBE_FILE="$d/probe" WSL_COPY_OFF_FILE="$d/off" \
      WSL_COPY_DIR="$C" WSL_COPY_URL="$U" WSL_COPY_GH="$stub/gh" WSL_COPY_FWD=PROBE_LOG FAKE_DISTROS=Ubuntu PATH="$stub:$PATH" "$@" ); }
  runs() { grep -c . "$PROBE_LOG" 2>/dev/null || true; }
  fresh() { rm -f "$PROBE_LOG" "$FAKE_LOG" "$d/noauth" "$d/slow" "$d/nofetch" "$d/notags" "$d/nocommit" "$d/oldawk" "$d/off" "$d/wsl-slow"; }
  mine() { cpr bash scripts/wsl-run.sh check 2>/dev/null | sed -n 's/^복사본: \(.*\) ([^(]*)$/\1/p' | head -1; }   # 이 레포의 복사본 자리
  state() { { git -C "$work" for-each-ref; git -C "$work" worktree list --porcelain; git -C "$work" rev-parse --abbrev-ref HEAD; cksum < "$work/.git/index"; cksum < "$d/wt5/.git"; ls "$work/.git/worktrees"; } 2>&1 | cksum; }

  # ---- 정상: 처음 만들고 복사본에서 돎 · 결과 글 · 종료 코드가 Git Bash 와 같음
  fresh
  check "정상 — 혼입 검사가 복사본에서 돎 · 처음 한 번 만든다고 알림" 0 "혼입 검사: 통과" "실행: Git Bash" -- cpr bash scripts/check-mix.sh issue/5-x 5
  grep -qF "실행: WSL 복사본 (Ubuntu)" <<< "$OUT" && grep -qF "복사본을 처음 만듭니다" <<< "$OUT" && [ "$(find "$C" -maxdepth 1 -name '*-repo' -type d | wc -l)" = 1 ] \
    && ok "「실행: WSL 복사본」 · 처음 만들기 알림 · 복사본 폴더 하나" || bad "복사본 실행 표시 · 폴더 이상" "$OUT"$'\n'"$(ls "$C" 2>&1)"
  a="$(cpr bash scripts/check-mix.sh issue/5-x 5 2>"$d/err")"; n=$?; b="$(cd "$work" && WSL_COPY=0 bash scripts/check-mix.sh issue/5-x 5 2>/dev/null)"
  [ "$n" = 0 ] && [ -n "$a" ] && [ "$a" = "$b" ] && ! grep -qF "처음 만듭니다" "$d/err" && ok "혼입 검사 — 복사본 결과 글 = Git Bash 결과 글 · 두 번째에는 만들기 알림 없음" || bad "혼입 검사 결과 글이 다름" "$a"$'\n'"--"$'\n'"$b"
  a="$(cpr bash scripts/check-security.sh issue/5-x 2>"$d/err")"; n=$?; b="$(cd "$work" && WSL_COPY=0 bash scripts/check-security.sh issue/5-x 2>/dev/null)"
  [ "$n" = 0 ] && [ "$a" = "$b" ] && grep -qF "실행: WSL 복사본" "$d/err" && grep -qF "보안 검사:" <<< "$a" && ok "보안 검사 — 복사본에서 돌고 결과 글 = Git Bash 결과 글" || bad "보안 검사 결과 글이 다름" "$a"$'\n'"--"$'\n'"$b"$'\n'"$(cat "$d/err")"
  ( cd "$work" && git checkout -q -b issue/6-bad prod && echo x >> docs/a.md && git commit -qam "번호 없는 커밋" && git push -q origin issue/6-bad 2>/dev/null && git checkout -q prod ) || bad "실패 브랜치 준비 실패"
  fresh
  check "예외 — 검사 실패(1)는 복사본 결과 그대로 · Git Bash 로 다시 돌리지 않음" 1 "혼입 검사: 실패" "실행: Git Bash" -- cpr bash scripts/check-mix.sh issue/6-bad 6
  check "예외 — 없는 브랜치(종료 2)도 그대로 · 통과로 읽히지 않고 다시 돌리지 않음" 2 "origin 에 이슈 브랜치가 없습니다" "실행: Git Bash" -- cpr bash scripts/check-mix.sh issue/404-none 404

  # ---- 받기: 돌 때마다 지금 것 · 지워진 브랜치는 사라짐 · 태그
  ( cd "$work" && git checkout -q -b issue/9-gone prod && git commit -q --allow-empty -m "#9 x" && git push -q origin issue/9-gone 2>/dev/null && git checkout -q prod && git tag -a PROD-20261201-01 -m p && git push -q origin PROD-20261201-01 2>/dev/null ) || bad "받기 시험 준비 실패"
  fresh; git -C "$work" config core.abbrev 11   # 이 레포의 커밋 줄임 글자 수(큰 레포 흉내) — 복사본에서도 같아야 결과 글이 같다
  check "정상 — 돌 때마다 받는다: 새 브랜치 · 태그가 복사본에 보임 · 부른 쪽이 준 값 · 경로가 넘어감 · /dev/null 은 그대로 · 커밋 줄임 글자 수가 이 레포와 같음" 0 "where=wsl allow=1 x=a b p=읽힘 n=/dev/null who=copy-check/copy-check@localhost ab=11 top=" "gone=없음" -- cpr bash scripts/probe.sh
  grep -qF "tag=PROD-20261201-01" <<< "$OUT" && ok "태그도 받음" || bad "태그를 받지 못함" "$OUT"
  git -C "$work" config --unset core.abbrev
  git -C "$work" push -q origin --delete issue/9-gone 2>/dev/null
  check "정상 — origin 에서 지워진 브랜치는 복사본에서도 사라짐(--prune)" 0 "gone=없음" "gone=있음" -- cpr bash scripts/probe.sh
  fresh; : > "$d/nofetch"
  check "예외 — 받지 못하면 옛 복사본으로 돌지 않고 Git Bash 로 · 까닭 한 줄" 0 "실행: Git Bash (GitHub 에서 받지 못함" "where=wsl" -- cpr bash scripts/probe.sh
  grep -qF "where=gitbash" <<< "$OUT" && [ "$(runs)" = 1 ] && ok "받기 실패 — Git Bash 로 1번" || bad "받기 실패 뒤 처리 이상" "$OUT"
  fresh; : > "$d/slow"
  check "예외 — 받기가 정한 시간에 안 끝나면 그만두고 Git Bash 로" 0 "안에 끝나지 않음" "where=wsl" -- cpr WSL_COPY_WAIT=1 bash scripts/probe.sh
  rm -f "$d/slow" "$FAKE_LOG"
  check "그 뒤 얼마 동안은 WSL 을 부르지 않고 Git Bash (명령마다 기다리지 않게)" 0 "조금 전 시간 안에 답하지 않음" "where=wsl" -- cpr bash scripts/probe.sh
  [ ! -s "$FAKE_LOG" ] && ok "시간 초과 기억 — wsl.exe 호출 0" || bad "시간 초과를 기억했는데 wsl.exe 를 부름" "$(cat "$FAKE_LOG")"
  check "기억한 시간이 지나면 다시 복사본에서 돎" 0 "where=wsl" "" -- cpr WSL_SLOW_KEEP=0 bash scripts/probe.sh
  fresh; : > "$d/noauth"
  check "예외 — 로그인 없이 받을 수 없는 레포: 한 번 알리고 Git Bash" 0 "로그인 없이 받을 수 없는 레포" "where=wsl" -- cpr bash scripts/probe.sh
  rm -f "$d/noauth" "$FAKE_LOG"
  check "그 뒤에는 시도하지 않고 조용히 Git Bash (알림 없음 · wsl.exe 를 부르지 않음)" 0 "where=gitbash" "실행:" -- cpr bash scripts/probe.sh
  [ ! -s "$FAKE_LOG" ] && ok "기억된 레포 — wsl.exe 호출 0" || bad "기억됐는데 wsl.exe 를 부름" "$(cat "$FAKE_LOG")"
  check "점검 명령이 그 기억을 지움 · 복사본 자리를 보임" 0 "기억을 지움" "" -- cpr bash scripts/wsl-run.sh check
  grep -qF "복사본: $C/" <<< "$OUT" && ok "점검 — 복사본 자리 · 크기 한 줄" || bad "점검에 복사본 줄 없음" "$OUT"
  check "기억을 지운 뒤에는 다시 복사본에서 돎" 0 "where=wsl" "" -- cpr bash scripts/probe.sh

  # ---- 부른 쪽 판: 작업 폴더에서 고친(커밋 안 한) 검사가 돈다 — 복사본에는 스크립트가 없다
  sed -i '2i echo "판: 부른 쪽 고친 것"' "$work/scripts/check-mix.sh"
  check "정상 — 도는 스크립트는 부른 쪽 판(커밋 안 한 수정 포함)" 0 "판: 부른 쪽 고친 것" "실행: Git Bash" -- cpr bash scripts/check-mix.sh issue/5-x 5
  git -C "$work" checkout -q -- scripts/check-mix.sh
  [ -z "$(find "$C" -name 'check-mix.sh' 2>/dev/null)" ] && ok "복사본에는 체크아웃된 스크립트가 없음(옛 판이 돌 길 없음)" || bad "복사본에 스크립트 사본이 있음"

  # ---- 올리지 않은 것 · 끈 호출은 Git Bash
  : > "$FAKE_LOG"
  check "예외 — check-security.sh HEAD(올리지 않은 커밋)는 Git Bash 에서" 0 "보안 검사:" "WSL 복사본" -- cpr bash scripts/check-security.sh HEAD
  git -C "$work" branch -q localbase prod
  check "예외 — 기준이 origin · 릴리스 태그가 아니면(로컬 브랜치) Git Bash 에서" 0 "혼입 검사:" "WSL 복사본" -- cpr bash scripts/check-mix.sh issue/5-x 5 --base localbase
  check "예외 — WSL_COPY=0(승인 직전 재확인이 넣음)이면 옮기지 않음" 0 "혼입 검사: 통과" "WSL 복사본" -- cpr WSL_COPY=0 bash scripts/check-mix.sh issue/5-x 5
  [ ! -s "$FAKE_LOG" ] && ok "세 호출 모두 wsl.exe 를 부르지 않음" || bad "Git Bash 여야 할 호출이 wsl.exe 를 부름" "$(cat "$FAKE_LOG")"
  check "예외 — 복사본에 있어야 할 커밋이 없으면 옮기지 않음(--prior 가 조용히 빠지지 않게)" 0 "복사본에 필요한 커밋이 없음" "WSL 복사본" -- cpr bash scripts/check-security.sh issue/5-x --prior 1234567890123456789012345678901234567890

  # ---- 환경 실패 넷 → Git Bash 로 1번 · 까닭 한 줄
  fresh; rm -f "$d/probe"
  check "예외 — WSL 없음 → Git Bash · 까닭" 0 "실행: Git Bash (WSL 없음" "where=wsl" -- cpr FAKE_DISTROS= bash scripts/probe.sh
  rm -f "$d/probe"; echo "ok Ubuntu" > "$d/probe"
  check "예외 — WSL 실패(wsl.exe 오류) → Git Bash · 까닭" 0 "실행: Git Bash (WSL 실행 실패" "where=wsl" -- cpr FAKE_BROKEN=1 bash scripts/probe.sh
  check "예외 — gh.exe 를 부르지 못함 → Git Bash · 까닭" 0 "실행: Git Bash (WSL 에서 gh.exe 를 부르지 못함" "where=wsl" -- cpr WSL_COPY_GH="$d/no-such-gh.exe" bash scripts/probe.sh
  check "예외 — 디스크 여유 모자람 → Git Bash · 까닭" 0 "실행: Git Bash (WSL 디스크 여유가 모자람" "where=wsl" -- cpr WSL_COPY_MIN_KB=99999999999999 bash scripts/probe.sh
  [ "$(runs)" = 4 ] && [ "$(grep -c 'where=gitbash' "$PROBE_LOG")" = 4 ] && ok "환경 실패 넷 — 각각 Git Bash 로 한 번씩만 돎" || bad "환경 실패 뒤 실행 횟수 이상" "$(cat "$PROBE_LOG" 2>/dev/null)"
  fresh
  check "예외 — 스크립트 실패(종료 1)는 그대로 · 다시 돌리지 않음" 1 "where=wsl" "실행: Git Bash" -- cpr bash scripts/probe.sh rc1
  check "예외 — 스크립트 오류(종료 2)도 그대로 · 다시 돌리지 않음" 2 "where=wsl" "실행: Git Bash" -- cpr bash scripts/probe.sh rc2
  [ "$(runs)" = 2 ] && ok "실패 · 오류 뒤 실행 1번씩" || bad "실패 뒤 다시 실행함" "$(cat "$PROBE_LOG")"
  fresh
  check "예외 — 시작한 뒤 WSL 이 끊기면(끝 표시 없음) 통과가 아니라 종료 2 · 다시 돌리지 않음" 2 "끊겼습니다" "실행: Git Bash" -- cpr bash scripts/probe.sh die
  [ "$(runs)" = 1 ] && ok "끊긴 뒤 Git Bash 로 다시 돌리지 않음(출력이 두 번 나가지 않게)" || bad "끊긴 뒤 실행 횟수 이상" "$(cat "$PROBE_LOG")"

  # ---- 함께 받기 · 다른 레포
  fresh; rm -rf "$C"
  ( cpr bash scripts/check-mix.sh issue/5-x 5 > "$d/p1.out" 2>&1; echo $? > "$d/p1.rc" ) & ( cpr bash scripts/check-mix.sh issue/5-x 5 > "$d/p2.out" 2>&1; echo $? > "$d/p2.rc" ) & wait
  [ "$(cat "$d/p1.rc")$(cat "$d/p2.rc")" = 00 ] && grep -qF "혼입 검사: 통과" "$d/p1.out" && grep -qF "혼입 검사: 통과" "$d/p2.out" && [ "$(find "$C" -maxdepth 1 -mindepth 1 -type d | wc -l)" = 1 ] \
    && ok "경계 — 둘이 함께 처음 만들고 받아도 둘 다 통과 · 복사본 하나 · 덜 된 폴더 없음" || bad "함께 돌 때 깨짐" "$(cat "$d/p1.out" "$d/p2.out")"$'\n'"$(ls "$C")"
  ( cpr bash scripts/probe.sh > "$d/p1.out" 2>&1; echo $? > "$d/p1.rc" ) & ( cpr bash scripts/check-security.sh issue/5-x > "$d/p2.out" 2>&1; echo $? > "$d/p2.rc" ) & wait
  [ "$(cat "$d/p1.rc")$(cat "$d/p2.rc")" = 00 ] && grep -qF "where=wsl" "$d/p1.out" && grep -qF "보안 검사:" "$d/p2.out" && ok "경계 — 있는 복사본을 둘이 함께 받아도 서로 깨뜨리지 않음" || bad "함께 받을 때 깨짐" "$(cat "$d/p1.out" "$d/p2.out")"
  n="$(find "$C" -maxdepth 1 -mindepth 1 -type d)"
  check "경계 — 다른 origin 의 레포는 다른 복사본을 씀" 0 "where=wsl" "" -- cpr WSL_COPY_URL="$U/." bash -c 'git remote set-url origin "$1" && bash scripts/probe.sh; rc=$?; git remote set-url origin "$2"; exit $rc' _ "$d/other.git" "$(git -C "$work" config --get remote.origin.url)"
  [ "$(find "$C" -maxdepth 1 -mindepth 1 -type d | wc -l)" = 2 ] && ok "복사본 폴더 둘(origin 마다 하나)" || bad "다른 레포가 같은 복사본을 씀" "$(ls "$C")"
  "$rg" -C "$n" remote set-url origin "$d/somewhere-else.git"
  check "경계 — 복사본의 origin 이 이 레포와 다르면 쓰지 않음" 0 "복사본의 origin 이 이 레포와 다름" "where=wsl" -- cpr bash scripts/probe.sh
  "$rg" -C "$n" config remote.origin.url "$U"
  check "지우기 명령 — 이 레포의 복사본만 지움" 0 "지움: $n" "" -- cpr bash scripts/wsl-run.sh copy-rm
  [ ! -d "$n" ] && [ "$(find "$C" -maxdepth 1 -mindepth 1 -type d | wc -l)" = 1 ] && ok "이 레포 것만 지워지고 다른 레포 복사본은 남음" || bad "지우기 범위 이상" "$(ls "$C")"

  # ---- 두 번째 눈 1회차 (#1404 재작업): 틀렸는데 통과로 나오는 길
  # (1) 부른 쪽이 스스로 받는다 — 원격 dev 가 앞서 있을 때 pr.sh 의 충돌 사전 확인이 새 dev 를 본다(검사가 복사본에서 돌아도)
  ( cd "$work" && git checkout -q -b dev prod && git push -q origin dev 2>/dev/null && git checkout -q -b issue/7-c prod && echo mine > docs/c.md && git add docs/c.md && git commit -qm "#7 c" && git push -q origin issue/7-c 2>/dev/null && git checkout -q prod \
    && git clone -q "$d/origin.git" "$d/other-clone" 2>/dev/null && cd "$d/other-clone" && git checkout -q dev && echo theirs > docs/c.md && git add -A && git commit -qm "#1 theirs" && git push -q origin dev 2>/dev/null ) || bad "앞선 dev 준비 실패"
  # 시험 레포의 prod 판 혼입 검사가 「시작할 때 본 이 레포의 origin/dev」를 적게 한다 — pr.sh 가 검사를 부르기 전에 스스로 받았는지 보려는 것(검사가 받아 주는 것에 기대지 않음)
  ( cd "$work" && sed -i '2i [ -z "${MIXSEEN:-}" ] || [ -n "${AX_RUNNER:-}" ] || git rev-parse origin/dev >> "$MIXSEEN" 2>/dev/null || :' scripts/check-mix.sh && git commit -qam "시험: 검사 시작 때 본 dev 적기" && git push -q origin prod 2>/dev/null ) || bad "prod 판 검사 준비 실패"
  fresh; rm -f "$d/mixseen"
  check "(막을 것 1) 원격 dev 가 앞서 있을 때 — 혼입 검사는 복사본에서 돌고 pr.sh 충돌 사전 확인은 새 dev 를 봄" 1 "충돌 파일: docs/c.md" "충돌 사전 확인: 없음" -- cpr MIXSEEN="$d/mixseen" bash scripts/pr.sh issue/7-c 7 dev --dry-run
  grep -qF "실행: WSL 복사본" <<< "$OUT" && [ "$(head -1 "$d/mixseen" 2>/dev/null)" = "$(git -C "$d/other-clone" rev-parse HEAD)" ] && ok "pr.sh 가 검사를 부르기 전에 스스로 받음 — 혼입 검사가 시작할 때 이미 이 레포의 origin/dev 가 새 것 · 검사는 복사본에서 돎" || bad "pr.sh 가 스스로 받지 않음(검사가 시작할 때 origin/dev 가 옛것) 또는 복사본에서 돌지 않음" "본 것: $(cat "$d/mixseen" 2>&1) · 새 dev: $(git -C "$d/other-clone" rev-parse HEAD)"$'\n'"$OUT"
  # (2 · 4) 주소의 계정 · 토큰 — 받는 주소 · 열쇠 · 이름 · 기억 · 알림 · 로그 어디에도 남지 않음 · github.com 이 아니면 받는 주소 없음
  org() { ( . "$HERE/wsl-run.sh"; _wsl_copy_origin "$1" | tr '\037' '|' ); }
  a="$(org 'https://someone:FAKEPW1404@github.com/Own/Rep.git')"
  [[ "$a" == "github.com/own/rep|https://github.com/Own/Rep.git|Own/Rep|"*"-Rep" ]] && ! grep -qE "FAKEPW1404|someone" <<< "$a" && ok "(막을 것 2) 계정 · 토큰이 든 github 주소 → 깨끗한 https 주소 · 열쇠 · 이름에 계정 없음" || bad "주소 읽기에 계정이 남음" "$a"
  [[ "$(org 'git@github.com:o/r.git')" == "github.com/o/r|https://github.com/o/r.git|o/r|"* ]] && ok "ssh 모양 github 주소 → https 로 받음" || bad "ssh 주소 읽기 이상" "$(org 'git@github.com:o/r.git')"
  b=""; for u in 'https://github.com.evil.example/o/r.git' 'https://evil.example/github.com/o/r' 'https://github.com@evil.example/o/r.git' 'https://tok:FAKEPW1404@ghe.example/o/r.git' 'git@notgithub.com:o/r.git' "$d/origin.git"; do
    a="$(org "$u")"; [[ "$a" == other/*"||"*"-repo" ]] && ! grep -qE "FAKEPW1404|evil|ghe\.example" <<< "$a" || b="$b $u → $a"
  done
  [ -z "$b" ] && ok "(4) 호스트가 정확히 github.com 이 아니면 받는 주소 없음 · 열쇠 · 이름은 해시뿐" || bad "github.com 이 아닌 주소를 받으려 함(또는 글자가 남음)" "$b"
  u="$(git -C "$work" remote get-url origin)"; git -C "$work" remote set-url origin 'https://someone:FAKEPW1404@github.com/o/r.git'
  fresh; : > "$d/noauth"
  check "(막을 것 2) 계정이 든 주소로 「받을 수 없는 레포」가 기억될 때" 0 "로그인 없이 받을 수 없는 레포" "FAKEPW1404" -- cpr bash scripts/probe.sh
  [ -s "$d/off" ] && ! grep -rqE "FAKEPW1404|someone" "$d/off" "$FAKE_LOG" "$C" 2>/dev/null && ok "기억 파일 · wsl.exe 에 넘긴 인자 · 복사본 폴더 어디에도 계정 · 토큰이 없음" || bad "계정 · 토큰이 남음" "$(grep -rE "FAKEPW1404|someone" "$d/off" "$FAKE_LOG" 2>&1 | head -3)"
  git -C "$work" remote set-url origin "$u"
  fresh
  check "(4) origin 이 github.com 이 아니면 받지 않고 Git Bash · 한 번 알림" 0 "origin 이 github.com 이 아님" "where=wsl" -- cpr WSL_COPY_URL= bash scripts/probe.sh
  check "그 뒤에는 조용히 Git Bash" 0 "where=gitbash" "실행:" -- cpr WSL_COPY_URL= bash scripts/probe.sh
  # (3) 멈춘 WSL — 배포 점검 · 본 실행에도 시간 제한
  fresh; rm -f "$d/probe"
  check "(3) 배포 점검이 답하지 않으면 정한 시간에 그만두고 Git Bash" 0 "WSL 이 시간 안에 답하지 않음" "where=wsl" -- cpr FAKE_HANG=1 WSL_PROBE_WAIT=1 bash scripts/probe.sh
  [ ! -e "$d/probe" ] && [ -s "$d/wsl-slow" ] && ok "「WSL 없음」으로 저장하지 않고 잠깐만 기억" || bad "점검 시간 초과 뒤 저장 이상" "$(cat "$d/probe" 2>&1)"
  : > "$FAKE_LOG"
  check "점검 명령이 그 기억을 지움" 0 "기억을 지움" "" -- cpr bash scripts/wsl-run.sh check
  fresh
  check "(3) 본 실행이 한도를 넘으면 통과가 아니라 종료 2 · 다시 돌리지 않음" 2 "안에 끝나지 않았습니다" "실행: Git Bash" -- cpr WSL_COPY_RUN_WAIT=5 bash scripts/probe.sh hang
  [ "$(runs)" = 1 ] && [ -s "$d/wsl-slow" ] && ok "한도 초과 — 실행 1번 · 시간 초과를 기억" || bad "한도 초과 뒤 처리 이상" "$(cat "$PROBE_LOG" 2>&1)"
  # (5) 끝 표시가 0 이어도 wsl.exe 의 종료 코드가 0 이 아니면 종료 2
  fresh
  check "(5) 끝 표시 0 · wsl.exe 종료 코드 7 → 통과가 아니라 종료 2 · 다시 돌리지 않음" 2 "끝 표시(0)와 다릅니다" "실행: Git Bash" -- cpr FAKE_RC=7 bash scripts/probe.sh
  [ "$(runs)" = 1 ] && ok "종료 코드가 어긋난 뒤 다시 돌리지 않음" || bad "어긋난 뒤 실행 횟수 이상" "$(cat "$PROBE_LOG" 2>&1)"
  # (6) 태그 — 못 받으면 주의 줄 · 기준이 태그인데 복사본의 태그가 다르면 옮기지 않음
  fresh; : > "$d/notags"
  check "(6) 태그 받기 실패 — 주의 한 줄(Git Bash 길과 같게)" 0 "주의: 일부 태그를 받지 못했습니다" "" -- cpr bash scripts/probe.sh
  check "(6) 기준이 태그인데 태그를 받지 못하면 옮기지 않음" 0 "복사본이 태그를 받지 못했거나" "WSL 복사본" -- cpr bash scripts/check-mix.sh issue/5-x 5 --base PROD-20261201-01
  grep -qF "혼입 검사: 통과" <<< "$OUT" && ok "그 검사는 Git Bash 에서 끝까지 돎" || bad "태그 실패 뒤 Git Bash 로 돌지 않음" "$OUT"
  fresh; n="$(mine)"
  check "(6) 기준 태그가 같으면 복사본에서 돎" 0 "실행: WSL 복사본" "실행: Git Bash" -- cpr bash scripts/check-mix.sh issue/5-x 5 --base PROD-20261201-01
  [ -d "$n" ] && "$rg" -C "$n" tag -f PROD-20261201-01 "$("$rg" -C "$n" rev-parse origin/issue/6-bad)" >/dev/null 2>&1 || bad "복사본 태그 옮기기 준비 실패" "$n"
  check "(6) 복사본의 기준 태그가 이 레포와 다르면 옮기지 않음(옛 태그로 판정하지 않음)" 0 "복사본이 태그를 받지 못했거나" "WSL 복사본" -- cpr bash scripts/check-mix.sh issue/5-x 5 --base PROD-20261201-01
  "$rg" -C "$n" tag -f PROD-20261201-01 "$(git -C "$work" rev-parse 'PROD-20261201-01^{commit}')" >/dev/null 2>&1
  # (7) 만들다 끊긴 폴더 — 하루 넘은 것만 · 이 스크립트가 만든 이름만
  mkdir -p "$n.new-123" "$n.new-456" "$n.new-abc" "$C/elsewhere.new-123" && touch -d '3 days ago' "$n.new-123" "$n.new-abc" "$C/elsewhere.new-123"
  fresh; cpr bash scripts/probe.sh >/dev/null 2>&1
  if command -v flock >/dev/null 2>&1; then
    [ ! -d "$n.new-123" ] && [ -d "$n.new-456" ] && [ -d "$n.new-abc" ] && [ -d "$C/elsewhere.new-123" ] && ok "(7) 만들다 끊긴 폴더 — 하루 넘은 이 레포 것만 지움 · 새것 · 다른 이름 · 다른 레포 것은 둠" || bad "끊긴 폴더 정리 범위 이상" "$(ls "$C")"
  else
    [ -d "$n.new-123" ] && [ -d "$n.new-456" ] && ok "(7) 잠금 도구(flock)가 없으면 끊긴 폴더를 지우지 않음" || bad "잠금 없이 폴더를 지움" "$(ls "$C")"
  fi
  rm -rf "$n.new-123" "$n.new-456" "$n.new-abc" "$C/elsewhere.new-123"
  # (10) awk 가 검사 정규식 모양({n,})을 모르면 옮기지 않음
  fresh; : > "$d/oldawk"
  check "(10) WSL 의 awk 가 {n,} 을 모르면 옮기지 않음(비밀값 검사가 조용히 놓치지 않게)" 0 "awk 가 검사 정규식" "WSL 복사본" -- cpr bash scripts/check-security.sh issue/5-x
  fresh; : > "$d/nocommit"
  check "(재작업 2) WSL 에서 모의 커밋(commit-tree)을 못 만들면 옮기지 않음(순서 충돌 확인이 조용히 빠지지 않게)" 0 "모의 커밋(git commit-tree)을 만들지 못함" "where=wsl" -- cpr bash scripts/probe.sh
  fresh

  # ---- 진짜 레포 그대로 — 셋을 한 번씩 복사본에서 돌리는 앞뒤로 브랜치 · 태그 · 작업 폴더 연결 · 색인이 같다
  snap0="$(state)"
  cpr bash scripts/check-mix.sh issue/5-x 5 >/dev/null 2>&1; cpr bash scripts/check-security.sh issue/5-x >/dev/null 2>&1; cpr bash scripts/probe.sh > "$d/last.out" 2>&1
  snap1="$(state)"
  grep -qF "where=wsl" "$d/last.out" && [ -n "$snap0" ] && [ "$snap0" = "$snap1" ] && ok "경계 — 복사본에서 돌린 앞뒤로 진짜 레포의 브랜치 · 태그 · 작업 폴더 연결 · 색인이 같음" || bad "진짜 레포가 달라짐(또는 복사본에서 돌지 않음)" "$snap0 / $snap1"$'\n'"$(cat "$d/last.out")"
  git -C "$work" branch -q -D localbase 2>/dev/null; rm -f "$work/scripts/probe.sh"; rm -rf "$d/other-clone"
  [ ! -s "$d/poison.log" ] && ok "경계 — 안쪽(WSL)의 git 이 진짜 레포 · 이슈 작업 폴더에 한 번도 닿지 않음" || bad "WSL 의 git 이 진짜 레포를 댐" "$(cat "$d/poison.log")"
  before="$(git -C "$work" rev-parse origin/issue/5-x)"
  [ "$(git -C "$d/wt5" rev-parse HEAD 2>/dev/null)" = "$before" ] && grep -qF "wt5" <<< "$(git -C "$work" worktree list --porcelain)" && ok "경계 — 이슈 작업 폴더 연결이 그대로 열림" || bad "작업 폴더 연결이 달라짐" "$(git -C "$work" worktree list 2>&1)"
  unset FAKE_LOG PROBE_LOG
}

bundle_runner() { t_runner; t_copy; }
