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

bundle_runner() { t_runner; }
