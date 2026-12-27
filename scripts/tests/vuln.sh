# 시험 묶음 vuln — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh vuln 으로
# shellcheck shell=bash
# 묶음순서: 55
# 설명: check-vuln.sh — 종료 코드 가르기(없음 0 · 있음 1 · 검사 못 함 2) · 실행 파일 없음 · 해시 · 잠금 · 화면 파일이 비었거나 낡음 · --get(tools.sh 호출 · 해시 맞음 · 틀림 · 받다 만 파일) · --offline 자료 없음 · 자료 날짜 · 가짜 실행 파일만 씀(네트워크 없음)
# ============================================================ vuln
t_vuln() {
  echo "[vuln] 취약점 확인 — 실패를 「문제 없음」으로 읽지 않는다 (가짜 osv-scanner)"
  local R="$W/vuln-repo" FB="$W/fake-osv.sh"; mkdir -p "$R/scripts" "$R/backend" "$R/frontend" || { bad "시험 폴더 준비 실패"; return; }
  git -C "$R" init -q || { bad "시험 레포 준비 실패"; return; }
  cp "$HERE/check-vuln.sh" "$HERE/use-tools.sh" "$HERE/tools.sh" "$R/scripts/"
  # 가짜 gradlew — printRuntimeLibs 에 FAKE_LIBS(기본: 잠금과 같은 한 개) 를 「LIB …」로 찍고 FAKE_GRADLE_RC 로 끝남
  printf '#!/bin/sh\n[ "${FAKE_GRADLE_RC:-0}" = 0 ] || { echo "Could not resolve"; exit "$FAKE_GRADLE_RC"; }\nfor l in ${FAKE_LIBS:-x:y:1}; do echo "LIB $l"; done\nexit 0\n' > "$R/backend/gradlew"; chmod +x "$R/backend/gradlew"
  echo 'x:y:1=runtimeClasspath' > "$R/backend/gradle.lockfile"
  echo '{"packages":{"":{"name":"x"},"node_modules/a":{"version":"1.0.0"}}}' | sed 's/{"packages"/{\n"packages"/;s/,"node_modules/,\n    "node_modules/' > "$R/frontend/package-lock.json"
  printf '#!/bin/sh\necho "fake osv-scanner $* db=${OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY:-}"\nexit "${FAKE_RC:-0}"\n' > "$FB"; chmod +x "$FB"
  local FH; FH="$(sha256sum "$FB" | cut -d' ' -f1)"
  export OSV_SCANNER_BIN="$FB"
  local c="$R/scripts/check-vuln.sh"
  FAKE_RC=0 check "취약점 없음 → 종료 0 · 서버 · 화면 개수를 보임" 0 "서버 1개 · 화면 1개" "" -- bash "$c"
  FAKE_RC=1 check "취약점 있음 → 종료 1" 1 "취약점이 있습니다" "취약점 없음" -- bash "$c"
  FAKE_RC=128 check "검사할 것이 없음(128) → 종료 2 · 「없음」으로 끝나지 않음" 2 "검사하지 못함" "✅" -- bash "$c"
  FAKE_RC=129 check "목록을 못 받음(129 · 인터넷) → 종료 2" 2 "검사하지 못함" "✅" -- bash "$c"
  FAKE_RC=127 check "실행 오류(127) → 종료 2" 2 "검사하지 못함" "✅" -- bash "$c"
  FAKE_RC=0 check "알 수 없는 인자 → 종료 2" 2 "알 수 없는 인자" "" -- bash "$c" --nope
  check "-h 는 설명만(코드 줄이 섞이지 않음)" 0 "종료 코드" "set -u" -- bash "$c" -h
  # 잠금 · 화면 파일
  FAKE_RC=0 FAKE_GRADLE_RC=1 check "gradle 이 잠금과 다르다며 실패 → 종료 2 · 고치는 명령 안내" 2 "--write-locks" "✅" -- bash "$c"
  FAKE_RC=0 FAKE_LIBS="x:y:2" check "잠금과 지금 푼 목록이 다름(잠금을 안 고침 · 설정이 빠짐) → 종료 2" 2 "다름" "✅" -- bash "$c"
  FAKE_RC=0 FAKE_LIBS="x:y:1 x:z:1" check "푼 목록에 잠금에 없는 것이 더 있음 → 종료 2" 2 "다름" "✅" -- bash "$c"
  cp "$R/backend/gradle.lockfile" "$W/lock.bak"; echo 'empty=' > "$R/backend/gradle.lockfile"
  FAKE_RC=0 check "서버 잠금이 비었음(0개) → 종료 2" 2 "하나도 없음" "✅" -- bash "$c"
  cp "$W/lock.bak" "$R/backend/gradle.lockfile"
  cp "$R/frontend/package-lock.json" "$W/npm.bak"; echo '{"packages":{"":{"name":"x"}}}' > "$R/frontend/package-lock.json"
  FAKE_RC=0 check "화면 잠금에 라이브러리 0개 → 종료 2" 2 "하나도 없음" "✅" -- bash "$c"
  cp "$W/npm.bak" "$R/frontend/package-lock.json"
  mv "$R/backend/gradle.lockfile" "$R/backend/gradle.lockfile.x"
  FAKE_RC=0 check "서버 잠금 파일 없음 → 종료 2" 2 "gradle.lockfile 이 없음" "✅" -- bash "$c"
  mv "$R/backend/gradle.lockfile.x" "$R/backend/gradle.lockfile"
  OSV_SCANNER_BIN="$W/없는-파일" FAKE_RC=0 check "실행 파일 없음 → 종료 2" 2 "실행 파일이 없음" "✅" -- bash "$c"
  unset OSV_SCANNER_BIN
  # 실행 파일 받기 — 받는 코드는 tools.sh 한 곳이라 --get 은 그것을 부른다(받기 사례 전체는 tools 묶음) · 시험 모드에서만 가짜 목록을 쓸 수 있음
  printf 'FAKE-EXE\n' > "$W/fake-dl.bin"
  local WD U; WD="$(cd "$W" && { cygpath -m "$PWD" 2>/dev/null || pwd; })"; case "$WD" in /*) U="file://$WD" ;; *) U="file:///$WD" ;; esac   # Git Bash 의 curl 은 C:/… 모양이 필요
  local H D="$R/tools/osv-scanner/osv-scanner_windows_amd64.exe" LST="$W/vuln-tools.list"; H="$(sha256sum "$W/fake-dl.bin" | cut -d' ' -f1)"
  mklist() {   # mklist <osv-scanner 의 sha256> [<크기를 잴 파일 · 기본 받을 가짜 파일>]
    printf 'osv-scanner | file | v1 | %s/fake-dl.bin | %s | %s | osv-scanner/osv-scanner_windows_amd64.exe | MIT | -\nosv-db-maven | data | - | %s/fake-dl.bin | - | - | vulndb/osv-scanner/Maven/all.zip | x | -\n' "$U" "$(wc -c < "${2:-$W/fake-dl.bin}" | tr -d ' ')" "$1" "$U" > "$LST"
  }
  export TOOLS_TEST_LIST="$LST"
  mklist "0000000000000000000000000000000000000000000000000000000000000000"
  check "--get 해시가 다르면 종료 2 · 파일을 두지 않음" 2 "해시가 다름" "✅" -- bash "$c" --get
  [ -z "$(find "$R/tools" -type f 2>/dev/null)" ] && ok "해시가 다르면 tools/ 에 아무것도 남지 않음" || bad "해시가 다른데 파일이 남음: $(find "$R/tools" -type f)"
  mklist "$H"
  check "--get 해시가 맞으면 tools.sh 가 받아서 둠" 0 "해시 일치" "" -- bash "$c" --get
  [ -f "$D" ] && ok "받은 파일이 tools/osv-scanner/ 에 있음" || bad "받은 파일이 없음"
  rm -f "$D"
  # 받다 만 파일 · 바뀐 파일은 실행하지 않는다
  mkdir -p "$R/tools/osv-scanner"; printf 'partial' > "$R/tools/osv-scanner/osv-scanner_windows_amd64.exe.part"; printf 'partial' > "$R/tools/osv-scanner/.get-osv-scanner.part"
  FAKE_RC=0 check "받다 만 파일만 있음 → 실행하지 않고 종료 2 · 받는 명령과 내부망 할 일을 알림" 2 "내부망" "fake osv-scanner" -- env -u OSV_SCANNER_BIN PATH="$(dirname "$(command -v git)"):/usr/bin:/bin" "$BASH" "$c"
  rm -f "$R/tools/osv-scanner/"*.part "$R/tools/osv-scanner/".get-*
  cp "$FB" "$D"; FH="$(sha256sum "$FB" | cut -d' ' -f1)"; mklist "$FH" "$FB"
  FAKE_RC=0 check "tools/ 의 파일 해시가 맞으면 실행" 0 "fake osv-scanner scan source" "" -- env -u OSV_SCANNER_BIN bash "$c"
  printf '#!/bin/sh\necho 바뀐파일\n' > "$D"
  FAKE_RC=0 check "tools/ 의 파일이 바뀜 → 실행하지 않고 종료 2" 2 "목록과 다름" "바뀐파일" -- env -u OSV_SCANNER_BIN bash "$c"
  cp "$FB" "$D"
  # --offline : 자료가 없으면 멈추고, 있으면 그 폴더로 돌리고 자료 날짜를 결과에 보임
  FAKE_RC=0 check "--offline 인데 취약점 자료가 없으면 종료 2 · 자료 받는 길과 내부망 할 일을 알림" 2 "내부망 취약점 자료가 없음" "fake osv-scanner" -- env -u OSV_SCANNER_BIN -u OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY bash "$c" --offline
  mkdir -p "$R/tools/vulndb/osv-scanner/Maven"; printf 'x' > "$R/tools/vulndb/osv-scanner/Maven/all.zip"
  printf 'osv-db-maven\t2026-12-01\tMon, 30 Nov 2026 10:00:00 GMT\t1\tabc\n' > "$R/tools/vulndb/INFO.tsv"
  FAKE_RC=0 check "--offline 은 tools/vulndb 의 자료로 돌리고 자료의 받은 날을 보임" 0 "받은 날 2026-12-01" "" -- env -u OSV_SCANNER_BIN bash "$c" --offline
  grep -qF "scan source --no-resolve --offline" <<< "$OUT" && grep -qF "db=$R/tools/vulndb" <<< "$OUT" && ok "--offline 을 실행 파일에 넘기고 자료 폴더를 환경 변수로 줌" || bad "--offline · 자료 폴더 전달 이상" "$OUT"
  export OSV_SCANNER_BIN="$FB"
  FAKE_RC=0 check "--offline 에 OSV_SCANNER_BIN 을 줘도 자료는 tools/vulndb 의 것(날짜를 보임)" 0 "받은 날 2026-12-01" "" -- bash "$c" --offline
  unset OSV_SCANNER_BIN
  rm -rf "$R/tools"
  # 작업 폴더(worktree)에서 돌려도 원래 레포 폴더의 tools/osv-scanner/ 를 찾는다 — 작업 폴더를 먼저 만들고 그 뒤에 원래 레포에만 가짜 파일을 둔다(작업 폴더 안에는 없다)
  rm -rf "$R/tools"
  git -C "$R" add -A && git -C "$R" commit -qm init && git -C "$R" worktree add -q "$W/vuln-wt" -b wt 2>/dev/null || { bad "시험 worktree 준비 실패"; return; }
  mkdir -p "$R/tools/osv-scanner"; cp "$FB" "$D"; mklist "$FH" "$FB"
  [ ! -e "$W/vuln-wt/tools" ] && ok "작업 폴더 안에는 tools/ 가 없음(시험 준비 확인)" || bad "작업 폴더 안에 tools/ 가 있음 — 시험이 원래 레포를 찾는지 증명하지 못함"
  FAKE_RC=0 check "작업 폴더에서 돌려도 원래 레포의 tools/osv-scanner/ 를 씀" 0 "fake osv-scanner scan source" "" -- env -u OSV_SCANNER_BIN bash "$W/vuln-wt/scripts/check-vuln.sh"
}

bundle_vuln() { t_vuln; }
