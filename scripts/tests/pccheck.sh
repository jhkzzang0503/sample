# 시험 묶음 pccheck — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh pccheck 로
# shellcheck shell=bash
# 묶음순서: 120
# 설명: pc-check.sh — 새 PC 점검: 다 있으면 「빠진 것 없음」 · 빠진 것만 출력 (가짜 gh · tools/ · 임시 git 설정 · #471)
# ============================================================ pccheck
t_pccheck() {
  echo "[pccheck] 새 PC 점검 — 빠진 것만 출력"
  local d="$W/pccheck"; mkrepo pccheck || { bad "시험 레포 준비 실패"; return; }
  local R="$d/work" t="$d/work/tools"
  mkdir -p "$d/stub" "$t/jdk-21/bin" "$t/node-v22" "$d/gradle/caches/modules-2" "$d/npm/_cacache"
  printf '#!/bin/sh\n[ ! -e "%s/nologin" ] || exit 1\ncase "$*" in\n  "auth status") [ ! -f "%s/scopes" ] || cat "%s/scopes" ;;\n  *viewerPermission*) [ ! -f "%s/role" ] || cat "%s/role" ;;\n  *hasWikiEnabled*) [ ! -f "%s/wiki" ] || cat "%s/wiki" ;;\nesac\nexit 0\n' "$d" "$d" "$d" "$d" "$d" "$d" "$d" > "$d/stub/gh"
  printf '#!/bin/sh\necho "openjdk version \\"21.0.2\\" 2024-01-16" >&2\n' > "$t/jdk-21/bin/java"
  printf '#!/bin/sh\necho v22.11.0\n' > "$t/node-v22/node"
  printf '#!/bin/sh\necho "%s/npm"\n' "$d" > "$t/node-v22/npm"
  chmod +x "$d/stub/gh" "$t/jdk-21/bin/java" "$t/node-v22/node" "$t/node-v22/npm"
  printf '[user]\n\tname = t\n\temail = t@t\n' > "$d/gitconfig"; : > "$d/empty"
  run() { ( cd "$R" && env -u WORKTREE_DIR -u JAVA_HOME PATH="$d/stub:$PATH" _AX_GITBASH_INNER=1 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="${GC:-$d/gitconfig}" GRADLE_USER_HOME="${GH_DIR:-$d/gradle}" bash scripts/pc-check.sh ); }
  check "push 막기 훅이 없으면 설치 명령 안내" 1 "없음: push 막기(pre-push) 훅" "GitHub 로그인" -- run
  ( . "$R/scripts/gh-lib.sh" && gh_install_prepush_hook "$R" ) || bad "훅 설치 실패"
  check "다 있으면 「빠진 것 없음」만" 0 "빠진 것 없음" "없음:" -- run
  touch "$d/nologin"
  check "gh 로그인만 없으면 그 항목만" 1 "없음: GitHub 로그인" "git user" -- run
  rm "$d/nologin"
  GC="$d/empty" GH_DIR="$d/no-gradle" check "git 사용자 · Gradle 캐시 없음" 1 "없음: git user.email" "GitHub 로그인" -- run
  grep -qF "없음: git user.name" <<< "$OUT" && grep -qF "없음: Gradle 캐시" <<< "$OUT" && ! grep -qF "빠진 것 없음" <<< "$OUT" && ok "빠진 항목 모두 · 「빠진 것 없음」 없음" || bad "빠진 항목 출력 이상" "$OUT"
  printf '#!/bin/sh\necho "openjdk version \\"17.0.1\\"" >&2\n' > "$t/jdk-21/bin/java"
  check "JDK 버전이 다르면 지금 버전 표시" 1 "없음: JDK 21 (지금: 17)" "Node 22" -- run
  # 도구 설정 점검 (#680) — 설정 파일 자리는 <작업 폴더 자리>/local.env 키 · 레포 밖 임시 폴더의 가짜 설정 파일로
  printf '#!/bin/sh\necho "openjdk version \\"21.0.2\\"" >&2\n' > "$t/jdk-21/bin/java"
  local LE="$d/ax-wt/local.env" HK="$d/cfg-hook.txt" DN="$d/cfg-deny.txt"; mkdir -p "$d/ax-wt"
  check "(경계) 설정 키가 없으면 「참고: 확인 못 함」 · 종료 0 · 빠진 것 없음" 0 "참고: 명령 직전 훅 연결 확인 못 함" "없음:" -- run
  grep -qF "참고: 금지 설정 확인 못 함" <<< "$OUT" && grep -qF "빠진 것 없음" <<< "$OUT" && ok "(경계) 금지 설정도 참고 · 빠진 것 없음 유지" || bad "(경계) 참고 줄 이상" "$OUT"
  printf 'HOOK_CONFIG_FILE=%s/nofile\nDENY_CONFIG_FILE=%s/nofile\n' "$d" "$d" > "$LE"
  check "(경계) 설정 파일을 못 찾으면 참고 · 종료 코드 0" 0 "참고: 명령 직전 훅 연결 확인 못 함" "없음:" -- run
  printf 'hooks: run scripts/other.sh\n' > "$HK"
  printf 'HOOK_CONFIG_FILE=%s\nDENY_CONFIG_FILE=%s\n' "$HK" "$DN" > "$LE"
  check "(정상) 훅 연결이 없으면 「없음: 명령 직전 훅 연결」 · 종료 1" 1 "없음: 명령 직전 훅 연결" "참고: 명령 직전" -- run
  printf 'hooks: bash scripts/foo-guide-inject.py\n' > "$HK"
  printf 'deny git push origin prod\ndeny git push --force\ndeny git tag -d\n' > "$DN"
  check "(정상) 훅 연결 · 금지 설정 세 가지가 있으면 알리지 않음" 0 "빠진 것 없음" "없음:" -- run
  printf 'deny git push origin dev\n' > "$DN"
  check "(정상) 금지 설정 A6 · A7 이 빠지면 그 항목만 알림" 1 "없음: 금지 설정 A6" "금지 설정 A5" -- run
  grep -qF "없음: 금지 설정 A7" <<< "$OUT" && ok "(정상) A7 도 알림" || bad "(정상) A7 알림 없음" "$OUT"
  : > "$DN"
  check "(정상) 금지 설정 파일이 비면 세 항목 모두" 1 "없음: 금지 설정 A5" "참고: 금지" -- run
  grep -qF "없음: 금지 설정 A6" <<< "$OUT" && grep -qF "없음: 금지 설정 A7" <<< "$OUT" && ok "(정상) 세 항목 모두 알림" || bad "(정상) 세 항목 알림 이상" "$OUT"
  # 권한 묶음 한 장 (#728) — 정한 것(local.env 의 USE_*) × 사실(가짜 gh 가 주는 값). 레포 밖 임시 폴더 · 토큰 줄은 가짜 출력에 일부러 섞는다
  : > "$LE"; rm -f "$d/role" "$d/scopes" "$d/wiki"
  check "(예외) local.env 가 비면 전부 「미정」 · 사실 못 읽으면 「확인 못 함」 · 종료 0" 0 "릴리스 — 정한 것 미정 · 사실 확인 못 함" "없음:" -- run
  printf 'WRITE\n' > "$d/role"; printf 'github.com\n  - Active account: true\n  - Token: gho_FAKESECRETVALUE\n  - Token scopes: '"'"'gist'"'"', '"'"'repo'"'"'\n' > "$d/scopes"
  check "(정상) 미정 + 권한 없음(릴리스 · 보드)은 「참고」로만 · 종료 0" 0 "참고: 릴리스 묶음 권한" "없음:" -- run
  grep -qF "참고: 보드 묶음 권한" <<< "$OUT" && ok "(정상) 보드도 참고" || bad "(정상) 보드 참고 없음" "$OUT"
  grep -qF "FAKESECRET" <<< "$OUT" && bad "(경계) 토큰 줄이 출력에 섞임" "$OUT" || ok "(경계) 출력에 토큰 줄 없음 · 범위 이름만 읽음"
  printf 'USE_RELEASE=0\nUSE_BOARD=0\n' > "$LE"
  check "(정상) 「안 씀」은 권한이 없어도 빠진 것으로 세지 않음 · 종료 0" 0 "릴리스 — 정한 것 안 씀 · 사실 없음" "없음:" -- run
  grep -qF "참고: 릴리스" <<< "$OUT" && bad "(정상) 안 씀인데 참고가 나옴" "$OUT" || ok "(정상) 안 씀은 참고도 없음"
  printf 'USE_RELEASE=1\nUSE_BOARD=1\n' > "$LE"
  check "(정상) 「씀」인데 권한이 없으면 빠진 것 · 종료 1" 1 "없음: 릴리스 묶음 권한" "참고: 릴리스" -- run
  grep -qF "없음: 보드 묶음 권한" <<< "$OUT" && ok "(정상) 보드도 빠진 것" || bad "(정상) 보드 빠진 것 없음" "$OUT"
  printf 'MAINTAIN\n' > "$d/role"; printf 'github.com\n  - Active account: true\n  - Token scopes: '"'"'project'"'"', '"'"'repo'"'"'\n' > "$d/scopes"; printf 'true\n' > "$d/wiki"
  check "(정상) 씀 + 있음이면 알리지 않음 · 「빠진 것 없음」" 0 "빠진 것 없음" "없음:" -- run
  rm -f "$d/scopes"; printf 'github.com\n  - Token: gho_FAKESECRETVALUE\n' > "$d/scopes"
  check "(예외) 범위 이름을 읽을 수 없으면 「확인 못 함」 · 종료 코드 그대로 0" 0 "보드 — 정한 것 씀 · 사실 확인 못 함" "없음:" -- run
  grep -qF "FAKESECRET" <<< "$OUT" && bad "(경계) 토큰 줄이 출력에 섞임" "$OUT" || ok "(경계) 범위 줄이 없어도 토큰 줄은 출력 안 함"
  printf 'USE_TOOLS=0\n' > "$LE"; printf 'hooks: run scripts/other.sh\n' > "$HK"; printf 'HOOK_CONFIG_FILE=%s\nDENY_CONFIG_FILE=%s\nUSE_TOOLS=0\n' "$HK" "$DN" > "$LE"
  check "(정상) 도구 연결 「안 씀」은 훅 · 금지 설정이 없어도 세지 않음" 0 "도구 연결 — 정한 것 안 씀" "없음:" -- run
  # 정한 것의 판정 순서 (#815) — local.env 의 USE_* > init.list 의 use 줄(board · wiki) > 미정
  : > "$LE"; printf 'MAINTAIN\n' > "$d/role"; printf 'true\n' > "$d/wiki"
  printf '# 묶음 결정\nuse :: wiki :: 0\nuse :: board :: 1\n' > "$R/scripts/init.list"
  check "(정상) init.list 의 use 줄 — local.env 에 줄이 없어도 위키 「안 씀」" 0 "위키 — 정한 것 안 씀" "" -- run
  grep -qF "보드 — 정한 것 씀" <<< "$OUT" && ok "(정상) init.list 의 board 1 → 보드 「씀」" || bad "(정상) 보드 씀 아님" "$OUT"
  printf 'USE_WIKI=1\n' > "$LE"
  check "(정상) local.env 의 USE_WIKI=1 이 init.list 의 0 을 이김" 0 "위키 — 정한 것 씀" "정한 것 안 씀" -- run
  rm -f "$R/scripts/init.list"; : > "$LE"
  check "(정상) use 줄이 없으면(init.list 없음) 지금과 같이 「미정」 · 맨 끝에 「정할 것:」 한 줄" 0 "위키 — 정한 것 미정" "" -- run
  [ "$(tail -1 <<< "$OUT")" = "정할 것: RELEASE BOARD WIKI TOOLS" ] && ok "(정상) 끝 줄 = 정할 것 넷" || bad "(정상) 끝 줄 이상" "$OUT"
  printf 'USE_RELEASE=1\nUSE_BOARD=0\nUSE_WIKI=0\nUSE_TOOLS=0\n' > "$LE"
  check "(정상) 모두 정해졌으면 「정할 것」 줄이 없음" 0 "빠진 것 없음" "정할 것" -- run
  # 무설치 도구(shellcheck · OSV-Scanner) 없음 알림 (#1290) — 참고만 · 빠진 것으로 세지 않음 · 받지 않음
  if command -v shellcheck >/dev/null 2>&1 || command -v osv-scanner >/dev/null 2>&1; then skip 3
  else
    cp "$HERE/tools.list" "$HERE/tools.sh" "$R/scripts/"; : > "$LE"
    check "(정상) shellcheck · osv-scanner 가 없으면 「참고」 로 알리고 받는 명령을 보임 · 종료 코드는 그대로 0" 0 "참고: shellcheck 없음" "없음:" -- run
    grep -qF "bash scripts/tools.sh get osv-scanner" <<< "$OUT" && [ ! -e "$R/tools/shellcheck" ] && ok "(정상) osv-scanner 도 알리고 저절로 받지 않음" || bad "(정상) osv-scanner 알림 · 받지 않음 이상" "$OUT"
    printf 'USE_TOOLS=0\n' > "$LE"
    check "(정상) 도구 연결 「안 씀」이면 알리지 않음" 0 "빠진 것 없음" "shellcheck 없음" -- run
  fi
}

bundle_pccheck() { t_pccheck; }
