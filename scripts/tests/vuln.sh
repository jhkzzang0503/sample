# 시험 묶음 vuln — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh vuln 으로
# shellcheck shell=bash
# 묶음순서: 55
# 설명: check-vuln.sh — 종료 코드 가르기(없음 0 · 있음 1 · 검사 못 함 2) · 실행 파일 없음 · 잠금 파일 없음 · 잠금이 build.gradle 과 다름 · 가짜 실행 파일만 씀(네트워크 없음)
# ============================================================ vuln
t_vuln() {
  echo "[vuln] 취약점 확인 — 실패를 「문제 없음」으로 읽지 않는다 (가짜 osv-scanner)"
  local R="$W/vuln-repo" FB="$W/fake-osv.sh"; mkdir -p "$R/scripts" "$R/backend" "$R/frontend" || { bad "시험 폴더 준비 실패"; return; }
  git -C "$R" init -q || { bad "시험 레포 준비 실패"; return; }
  cp "$HERE/check-vuln.sh" "$HERE/use-tools.sh" "$R/scripts/"
  printf '#!/bin/sh\necho gradle "$@"\n[ -z "$FAKE_GRADLE_OUT" ] || echo "$FAKE_GRADLE_OUT"\nexit 0\n' > "$R/backend/gradlew"; chmod +x "$R/backend/gradlew"
  echo 'x:y:1=runtimeClasspath' > "$R/backend/gradle.lockfile"; echo '{}' > "$R/frontend/package-lock.json"
  printf '#!/bin/sh\necho "fake osv-scanner $*"\nexit "${FAKE_RC:-0}"\n' > "$FB"; chmod +x "$FB"
  export OSV_SCANNER_BIN="$FB"
  local c="$R/scripts/check-vuln.sh"
  FAKE_RC=0 check "취약점 없음 → 종료 0" 0 "취약점 없음" "" -- bash "$c"
  FAKE_RC=1 check "취약점 있음 → 종료 1" 1 "취약점이 있습니다" "취약점 없음" -- bash "$c"
  FAKE_RC=128 check "검사할 것이 없음(128) → 종료 2 · 「없음」으로 끝나지 않음" 2 "검사하지 못함" "✅" -- bash "$c"
  FAKE_RC=129 check "목록을 못 받음(129 · 인터넷) → 종료 2" 2 "검사하지 못함" "✅" -- bash "$c"
  FAKE_RC=127 check "실행 오류(127) → 종료 2" 2 "검사하지 못함" "✅" -- bash "$c"
  FAKE_RC=0 check "--offline 은 실행 파일에 그대로 넘김" 0 "--offline" "" -- bash "$c" --offline
  FAKE_RC=0 check "알 수 없는 인자 → 종료 2" 2 "알 수 없는 인자" "" -- bash "$c" --nope
  FAKE_RC=0 FAKE_GRADLE_OUT='\--- org.flywaydb:flyway-core:10.10.0 FAILED' check "잠금이 build.gradle 과 다름 → 종료 2 · 고치는 명령 안내" 2 "--write-locks" "✅" -- bash "$c"
  mv "$R/backend/gradle.lockfile" "$R/backend/gradle.lockfile.x"
  FAKE_RC=0 check "서버 잠금 파일 없음 → 종료 2" 2 "gradle.lockfile 이 없음" "✅" -- bash "$c"
  mv "$R/backend/gradle.lockfile.x" "$R/backend/gradle.lockfile"
  OSV_SCANNER_BIN="$W/없는-파일" FAKE_RC=0 check "실행 파일 없음 → 종료 2" 2 "실행 파일이 없음" "✅" -- bash "$c"
  unset OSV_SCANNER_BIN
  # --get : 해시 맞음 · 틀림 · 이미 있음 (가짜 파일 · file:// 주소 — 시험 모드에서만 주소 · 해시를 바꿀 수 있음)
  printf 'FAKE-EXE\n' > "$W/fake-dl.bin"
  local H D="$R/tools/osv-scanner/osv-scanner_windows_amd64.exe"; H="$(sha256sum "$W/fake-dl.bin" | cut -d' ' -f1)"
  CHECK_VULN_TEST_URL="file://$(cd "$W" && pwd)/fake-dl.bin" CHECK_VULN_TEST_SHA256="0000000000000000000000000000000000000000000000000000000000000000" check "--get 해시가 다르면 종료 2 · 파일을 두지 않음" 2 "해시가 다름" "받음" -- bash "$c" --get
  [ ! -e "$D" ] && [ ! -e "$D.part" ] && ok "해시가 다르면 받은 파일이 남지 않음" || bad "해시가 다른데 파일이 남음"
  CHECK_VULN_TEST_URL="file://$(cd "$W" && pwd)/fake-dl.bin" CHECK_VULN_TEST_SHA256="$H" check "--get 해시가 맞으면 받아서 둠" 0 "해시 일치" "" -- bash "$c" --get
  [ -f "$D" ] && ok "받은 파일이 tools/osv-scanner/ 에 있음" || bad "받은 파일이 없음"
  CHECK_VULN_TEST_URL="file://$W/없는.bin" CHECK_VULN_TEST_SHA256="$H" check "--get 이미 있고 해시가 맞으면 다시 받지 않음(주소가 틀려도 성공)" 0 "이미 있음" "" -- bash "$c" --get
  rm -f "$D"
  # 작업 폴더(worktree)에서 돌려도 원래 레포 폴더의 tools/osv-scanner/ 를 찾는다
  git -C "$R" add -A && git -C "$R" commit -qm init && git -C "$R" worktree add -q "$W/vuln-wt" -b wt 2>/dev/null || { bad "시험 worktree 준비 실패"; return; }
  mkdir -p "$R/tools/osv-scanner"; cp "$FB" "$R/tools/osv-scanner/osv-scanner_windows_amd64.exe"
  FAKE_RC=0 check "작업 폴더에서 돌려도 원래 레포의 tools/osv-scanner/ 를 씀" 0 "fake osv-scanner scan source" "" -- bash "$W/vuln-wt/scripts/check-vuln.sh"
}

bundle_vuln() { t_vuln; }
