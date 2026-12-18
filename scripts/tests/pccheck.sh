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
  printf '#!/bin/sh\n[ ! -e "%s/nologin" ]\n' "$d" > "$d/stub/gh"
  printf '#!/bin/sh\necho "openjdk version \\"21.0.2\\" 2024-01-16" >&2\n' > "$t/jdk-21/bin/java"
  printf '#!/bin/sh\necho v22.11.0\n' > "$t/node-v22/node"
  printf '#!/bin/sh\necho "%s/npm"\n' "$d" > "$t/node-v22/npm"
  chmod +x "$d/stub/gh" "$t/jdk-21/bin/java" "$t/node-v22/node" "$t/node-v22/npm"
  printf '[user]\n\tname = t\n\temail = t@t\n' > "$d/gitconfig"; : > "$d/empty"
  run() { ( cd "$R" && env -u WORKTREE_DIR -u JAVA_HOME PATH="$d/stub:$PATH" NO_WSL=1 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="${GC:-$d/gitconfig}" GRADLE_USER_HOME="${GH_DIR:-$d/gradle}" bash scripts/pc-check.sh ); }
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
}

bundle_pccheck() { t_pccheck; }
