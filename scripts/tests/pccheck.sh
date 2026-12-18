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
}

bundle_pccheck() { t_pccheck; }
