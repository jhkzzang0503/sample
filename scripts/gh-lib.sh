#!/usr/bin/env bash
# GitHub 공통 도우미 — start.sh · pr.sh · release.sh 가 source 로 불러 쓴다 (직접 실행하지 않음).
# 인증은 사람이 한 번: gh auth login (브라우저) · 보드를 쓰면 gh auth refresh -s project.
# 토큰 값은 출력하지 않는다. AI가 대신 로그인하지 않는다.

# gh 찾기 (Git Bash PATH 에 없으면 기본 설치 위치)
if command -v gh >/dev/null 2>&1; then GH=gh
elif [ -x "/c/Program Files/GitHub CLI/gh.exe" ]; then GH="/c/Program Files/GitHub CLI/gh.exe"
else printf 'ERROR: gh(GitHub CLI) 가 없습니다 — 설치 후 사람이 gh auth login\n' >&2; return 2 2>/dev/null || exit 2
fi
# gh 가 붙이는 안내(hint) 문구는 걸러 낸다 (오류 메시지는 그대로)
gh_() { "$GH" "$@" 2> >(grep -vE '^hint:|gh event listen|^  - (It prints|Add `--timeout|Events carry|It misses|See `gh event|Event subscriptions)' >&2); }

gh_auth_check() {
  gh_ auth status >/dev/null 2>&1 || { printf 'ERROR: GitHub 로그인이 필요합니다 — 사람이 직접 실행: gh auth login\n' >&2; return 2; }
}

# origin 의 owner/repo
gh_repo() {
  local u; u="$(git remote get-url origin 2>/dev/null)" || return 2
  u="${u%.git}"; u="${u#*github.com[:/]}"; printf '%s' "$u"
}
