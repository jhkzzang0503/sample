#!/usr/bin/env bash
# 기존 시험 사례를 지우거나 고친 것을 글만 비교해 한 줄로 보인다 (#698 · 지침 3.18) — 시험을 돌리지 않고 · 막지 않음.
# scripts/tests/ 를 건드린 브랜치만 본다. 사례 = 시험 묶음의 check · fcheck · ok 줄의 첫 따옴표 이름. 기준은 base 와 ref 의 공통 조상(prod 가 앞서가도 prod 의 새 사례를 지운 것으로 보지 않음).
#   지움 = 기준에 있던 사례 이름이 ref 에서 줄었음 · 고침 = 이름은 남았는데 그 줄 글(기대값 · 명령)이 달라진 줄 수
#   bash scripts/test-change.sh <ref> [--base <기준>]      (기본 기준 origin/prod)
# 출력: 바뀐 것이 있을 때만 한 줄 — 「기존 시험: 지움 N · 고침 M줄 — 지움: <이름…> · 고침: <이름…>」(이름은 5개까지) · 없으면 출력 없음.
# 종료 코드: 0 (출력 있든 없든) · 2 인자 · git 오류
set -uo pipefail
die() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
# 종류: 검사
REF="" BASE="origin/prod"
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --base) [ $# -ge 2 ] || die "--base 뒤에 기준을 적으세요"; BASE="$2"; shift 2 ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) [ -z "$REF" ] || die "인자가 너무 많습니다: $1"; REF="$1"; shift ;;
  esac
done
[ -n "$REF" ] || die "ref 가 필요합니다"
git rev-parse --verify --quiet "$REF^{commit}" >/dev/null || die "$REF 를 찾을 수 없습니다"
MB="$(git merge-base "$BASE" "$REF" 2>/dev/null)" || die "기준 $BASE 와 $REF 의 공통 조상을 찾지 못했습니다"
[ -n "$(git diff --name-only "$MB" "$REF" -- scripts/tests/)" ] || exit 0   # 시험을 안 건드렸으면 여기서 끝
cases() { git grep -hE '(^|[^A-Za-z0-9_])(fcheck|check|ok)[[:space:]]+"' "$1" -- scripts/tests/ 2>/dev/null | tr -d '\r' || true; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
cases "$MB" > "$T/base"; cases "$REF" > "$T/ref"
LC_ALL=C awk '
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function nm(l,   s) {   # 줄에서 첫 check · fcheck · ok 뒤 따옴표 이름 (주석 줄은 건너뜀)
    if (l ~ /^[ \t]*#/) return ""
    if (!match(l, /(^|[^A-Za-z0-9_])(fcheck|check|ok)[ \t]+"[^"]*"/)) return ""
    s = substr(l, RSTART, RLENGTH); sub(/^[^"]*"/, "", s); sub(/"$/, "", s); return s
  }
  FNR == 1 { f++ }
  { l = trim($0); n = nm(l); if (n == "") next
    if (f == 1) { bc[n]++; bl[n SUBSEP l]++ } else { rc[n]++; rl[n SUBSEP l]++ } }
  END {
    for (k in bl) { m = bl[k] - rl[k]; if (m > 0) { split(k, p, SUBSEP); dd[p[1]] += m } }
    for (n in bc) {
      nb = bc[n] - rc[n]; if (nb < 0) nb = 0
      d = dd[n]
      if (rc[n] == 0) { rem++; rn[++nr] = n; continue }
      mod = d - nb; if (mod < 0) mod = 0
      if (nb > 0) { rem += nb; rn[++nr] = n }
      if (mod > 0) { mods += mod; mn[++nm_] = n }
    }
    if (rem + mods == 0) exit
    # 이름 순으로 5개까지
    out = "기존 시험: 지움 " rem+0 " · 고침 " mods+0 "줄"
    if (nr) out = out " — 지움: " list(rn, nr)
    if (nm_) out = out (nr ? " · " : " — ") "고침: " list(mn, nm_)
    print out
  }
  function list(a, c,   i, j, t, s, k) {
    for (i = 1; i <= c; i++) for (j = i + 1; j <= c; j++) if (a[j] < a[i]) { t = a[i]; a[i] = a[j]; a[j] = t }
    k = c > 5 ? 5 : c
    for (i = 1; i <= k; i++) s = s (i > 1 ? ", " : "") "「" a[i] "」"
    if (c > 5) s = s " 외 " c - 5 "건"
    return s
  }' "$T/base" "$T/ref"
exit 0
