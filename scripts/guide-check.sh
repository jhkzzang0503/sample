#!/usr/bin/env bash
# 지침 점검 (#379) — 지침 크기 · 중복 후보 · 지침 → 스크립트 오류 후보 · 깨진 가리키기 · 삭제 후보를 출력한다. 읽기만 하고 아무것도 바꾸지 않는다.
# 결과는 모두 「후보」다 — 고칠지 · 지울지는 사람이 정한다. 후보가 있어도 종료 코드는 0 (막지 않음).
#
#   bash scripts/guide-check.sh                     전부 (size · dup · cmd · refs · unused)
#   bash scripts/guide-check.sh size                크기 — 세션별 기본 읽기 합계 · 파일별 · 400자(글자 기준) 넘는 줄 수
#   bash scripts/guide-check.sh dup [--top <N>]     중복 — 핵심어가 나오는 파일 · 줄 수, 다른 파일끼리 비슷한 문장 상위 N 쌍 (기본 20)
#   bash scripts/guide-check.sh cmd                 지침 · 스크립트 안내문에 적힌 스크립트 · 하위 명령 · 옵션이 실제로 없는 것
#   bash scripts/guide-check.sh refs                가리킨 절 번호(3.15-6 · AGENTS 9) · 파일(docs/… · scripts/…)이 없는 것
#   bash scripts/guide-check.sh unused              지침에 언급 없는 하위 명령 · 옵션 (삭제 후보)
#   --ref <브랜치 · 태그 · 커밋>   작업 폴더 대신 그 커밋의 내용을 본다 (체크아웃하지 않음)
#   --diff <기준>                  PR 본문용 두 줄만 — 「지침 크기: 전 → 후」 · 「지침 점검: … N건」 (pr.sh 가 씀 · 후 = --ref 또는 작업 폴더)
#
# 보는 지침: AGENTS.md · README.md · docs/ 의 .md (docs/requests 제외). 크기의 「전체」는 AGENTS · 공통 · docs/guide.
# 한계: 지침의 명령은 코드 표시(백틱 · 코드 블록) 안에서만, 스크립트의 안내문은 「bash scripts/…」 모양만 본다. <번호> · … · 변수 · 따옴표 안은 자리표시로 보고 건너뛴다.
#       스크립트 쪽은 case 문의 하위 명령 · 옵션만 본다. 이름은 맞는데 뜻이 어긋난 규칙은 잡지 못한다.
# 종료 코드: 0 점검함 (후보가 있어도) · 2 인자 · git 오류
set -uo pipefail
die() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
usage() { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; }

WHAT=all REF="" BASE="" TOP=20
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --ref) [ $# -ge 2 ] || die "--ref 뒤에 브랜치 · 태그 · 커밋을 적으세요"; REF="$2"; shift 2 ;;
    --diff) [ $# -ge 2 ] || die "--diff 뒤에 기준을 적으세요"; BASE="$2"; shift 2 ;;
    --top) [ $# -ge 2 ] && [[ "$2" =~ ^[1-9][0-9]*$ ]] || die "--top 뒤에 1 이상의 수를 적으세요"; TOP="$2"; shift 2 ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) WHAT="$1"; shift ;;
  esac
done
case "$WHAT" in all|size|dup|cmd|refs|unused) ;; *) die "점검은 size · dup · cmd · refs · unused 중 하나: $WHAT" ;; esac
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "git 레포 안에서 실행하세요"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
export LC_ALL=C   # awk 종류(gawk · mawk)와 관계없이 바이트로 다룬다 — 글자 수는 UTF-8 이어지는 바이트를 빼고 센다

# ---- 볼 파일 — 작업 폴더 또는 커밋에서 꺼낸 임시 사본 ----
tree() {   # tree <ref 또는 빈 값> <이름>  → TREE = 파일이 있는 폴더
  [ -n "$1" ] || { TREE="$ROOT"; return 0; }
  git -C "$ROOT" rev-parse --verify --quiet "$1^{commit}" >/dev/null || die "커밋을 찾을 수 없습니다: $1"
  local p=() f
  for f in AGENTS.md README.md docs scripts; do git -C "$ROOT" cat-file -e "$1:$f" 2>/dev/null && p+=("$f"); done
  [ "${#p[@]}" -gt 0 ] || die "$1 에 지침 파일이 없습니다"
  TREE="$TMP/$2"; mkdir -p "$TREE"
  git -C "$ROOT" archive "$1" -- "${p[@]}" | tar -x -C "$TREE" || die "$1 의 파일을 꺼내지 못했습니다"
}
docs_of() { ( cd "$1" && for f in AGENTS.md README.md docs/*.md docs/guide/*.md; do [ -f "$f" ] && echo "$f"; done; true ); }
scripts_of() { ( cd "$1" && for f in scripts/*.sh scripts/tests/*.sh; do [ -f "$f" ] && echo "$f"; done; true ); }

# ---- 1. 크기 — 줄마다: 파일 <탭> 바이트 <탭> 줄 수 <탭> 400자 넘는 줄 수, 이어서 S(이슈 세션) · O(원래 세션) · A(전체) 합계 ----
# 이슈 세션 기본 = start.sh 첫 지시의 「읽을 파일」 중 항상 읽는 4개 (목표 35KB · #441) · secure-coding 은 코드를 고칠 때만이라 따로
size_data() {   # size_data <폴더>
  local fs; mapfile -t fs < <(docs_of "$1")
  [ "${#fs[@]}" -gt 0 ] || die "지침 파일이 없습니다: $1"
  ( cd "$1" && awk '
    { sub(/\r$/, ""); b[FILENAME] += length($0) + 1; n[FILENAME]++
      l = $0; gsub(/[\200-\277]/, "", l); if (length(l) > 400) w[FILENAME]++ }
    function grp(k, list,   a, i, m, sb, sw) { m = split(list, a, " "); for (i = 1; i <= m; i++) { sb += b[a[i]]; sw += w[a[i]] } printf "%s\t%d\t-\t%d\n", k, sb, sw }
    END {
      for (i = 1; i < ARGC; i++) { f = ARGV[i]; printf "%s\t%d\t%d\t%d\n", f, b[f], n[f], w[f]; if (f ~ /^docs\/guide\//) g = g " " f }
      c = "AGENTS.md docs/ai-work-guide.md"
      grp("S", c " docs/guide/issue-work.md docs/guide/issue-session.md")
      grp("C", "docs/secure-coding.md")
      grp("O", c " docs/guide/origin-session.md docs/guide/release.md docs/guide/issue-admin.md")
      grp("A", c g)
    }' "${fs[@]}" )
}
show_size() {
  echo "== 1. 크기 =="
  size_data "$1" | awk -F'\t' '
    $1 == "S" { t = "이슈 세션 기본 (AGENTS · 공통 · issue-work · issue-session)" }
    $1 == "C" { t = "코드를 고칠 때 더 읽음 (secure-coding)" }
    $1 == "O" { t = "원래 세션 기본 (AGENTS · 공통 · origin-session · release · issue-admin)" }
    $1 == "A" { t = "전체 (AGENTS · 공통 · docs/guide)" }
    $1 ~ /^[SCOA]$/ { s = s sprintf("  %7.1fKB  400자 초과 %3d줄  %s\n", $2 / 1000, $4, t); next }
    { printf "  %7.1fKB  400자 초과 %3d줄  %s (%d줄)\n", $2 / 1000, $4, $1, $3 }
    END { printf "%s", s }'
}

# ---- 2. 중복 ----
KEYWORDS="첫 지시|혼입|닫는 키워드|서명 줄|포괄 지시|배포 완료 처리|인계 블록|범위 변경|운영 범위|바꾼 스크립트를 부르는 묶음"
show_dup() {
  local fs; mapfile -t fs < <(docs_of "$1")
  echo "== 2. 중복 후보 =="
  echo "-- 핵심어 (파일 수 · 줄 수 · 파일별)"
  ( cd "$1" && awk -v kw="$KEYWORDS" '
    BEGIN { m = split(kw, k, "|") }
    { for (i = 1; i <= m; i++) if (index($0, k[i])) { t[i]++; c[i, FILENAME]++ } }
    END { for (i = 1; i <= m; i++) { if (!t[i]) continue; s = ""; n = 0
        for (j = 1; j < ARGC; j++) if (c[i, ARGV[j]]) { n++; f = ARGV[j]; sub(/.*\//, "", f); s = s " " f ":" c[i, ARGV[j]] }
        printf "  %s — 파일 %d · 줄 %d ·%s\n", k[i], n, t[i], s } }' "${fs[@]}" )
  # 문장 단위로 나눠(마침표 · 세미콜론 · 줄표) 이어진 낱말 3개짜리 묶음이 5개 이상 · 짧은 쪽의 40% 이상 겹치는 쌍. 제목 · 머리말 인용 · 목차표 행은 빼고 본다
  ( cd "$1" && awk '
    FNR == 1 { code = 0 }
    /^[ \t]*```/ { code = !code; next }
    code || /^#/ || /^> .*나눈 파일이다/ || /^\|.*\| `docs\/[^|]*\|[^|]*\|[ \r]*$/ { next }
    { sub(/\r$/, ""); l = $0; gsub(/[*`"()|]|「|」/, " ", l); gsub(/\342\200\224/, "\n", l); gsub(/[.;:] /, "\n", l)
      m = split(l, u, "\n"); for (i = 1; i <= m; i++) add(u[i]) }
    function add(s,   w, c, j, n, sh) {
      gsub(/·|[][,.:;#>]/, " ", s); gsub(/\342\200\246/, " ", s); c = split(s, w, " "); if (c < 6) return
      U++; uf[U] = FILENAME; ul[U] = FNR; gsub(/[ \t]+/, " ", s); ut[U] = s
      for (j = 1; j <= c - 2; j++) { sh = w[j] " " w[j+1] " " w[j+2]; if ((U, sh) in had) continue; had[U, sh] = 1; un[U]++; at[sh] = at[sh] " " U; cnt[sh]++ }
    }
    END {
      for (sh in at) { if (cnt[sh] < 2 || cnt[sh] > 12) continue
        n = split(at[sh], a, " "); for (i = 1; i < n; i++) for (j = i + 1; j <= n; j++) if (uf[a[i]] != uf[a[j]]) p[a[i] " " a[j]]++ }
      for (x in p) { split(x, a, " "); mn = un[a[1]] < un[a[2]] ? un[a[1]] : un[a[2]]
        if (p[x] >= 5 && p[x] / mn >= 0.4) printf "%d\t%d\t%s:%d\t%s\t%s:%d\t%s\n", p[x], 100 * p[x] / mn, uf[a[1]], ul[a[1]], ut[a[1]], uf[a[2]], ul[a[2]], ut[a[2]] }
    }' "${fs[@]}" ) | sort -t$'\t' -k1,1nr -k2,2nr -k3,3 -k5,5 > "$TMP/dup"
  DUPN="$(wc -l < "$TMP/dup" | tr -d ' ')"
  echo "-- 비슷한 문장 — 모두 $DUPN 쌍 중 상위 $TOP (겹친 낱말 묶음 수 · 짧은 쪽 기준 비율)"
  head -n "$TOP" "$TMP/dup" | awk -F'\t' '{ printf "  [%d · %d%%] %s ↔ %s\n      %s\n", $1, $2, $3, $5, $4 }'
}

# ---- 3 · 4 의 재료 — 스크립트의 case 문에서 하위 명령 · 옵션 ----
# 줄: F <이름>(파일 있음) · I <이름> <source 하는 파일> · O <이름> <옵션> <줄> <dead 또는 -> · W <이름> <단어> <줄> <자리 1~3>
# dead = 쓰면 바로 die 하는 옵션(없앤 옵션 안내). 자리: CMD · WHAT · N 은 첫째, SUB 는 CMD 가 있으면 둘째 · 없으면 첫째, SCOPE 둘째, STEP 은 셋째 (start.sh next <번호> <단계>)
facts() {   # facts <폴더>
  local ss; mapfile -t ss < <(scripts_of "$1")
  [ "${#ss[@]}" -gt 0 ] || return 0
  ( cd "$1" && awk '
    function words(pat, v,   a, i, m, x) {
      gsub(/^[ \t]+/, "", pat); m = split(pat, a, "|")
      for (i = 1; i <= m; i++) { x = a[i]; if (x ~ /^[a-z][a-z-]+$/) { W++; wn[W] = nm; ww[W] = x; wl[W] = FNR; wv[W] = v } } }
    FNR == 1 { nm = FILENAME; sub(/.*\//, "", nm); print "F\t" nm; blk = ""; test = (FILENAME ~ /\/tests\//) }
    test || /^[ \t]*#/ { next }
    { sub(/\r$/, "") }
    /^[ \t]*(\.|source) .*[a-z-]+\.sh"/ { s = $0; sub(/\.sh".*/, ".sh", s); sub(/.*\//, "", s); print "I\t" nm "\t" s }
    { # 옵션 — 줄 처음 · 「in 」 · 「;; 」 뒤의 -x|--yy)
      r = " " $0
      while (match(r, /(^ [ \t]*| in +|;; *)-[A-Za-z-][A-Za-z|-]*\)/)) {
        p = substr(r, RSTART, RLENGTH); r = substr(r, RSTART + RLENGTH); sub(/^[^-]*/, "", p); sub(/\)$/, "", p)
        m = split(p, a, "|"); for (i = 1; i <= m; i++) if (a[i] ~ /^-[A-Za-z]$|^--[a-z]/ && a[i] != "-h" && a[i] != "--help") print "O\t" nm "\t" a[i] "\t" FNR "\t" (r ~ /^ *die / ? "dead" : "-") } }
    blk != "" { match($0, /^ */); if (RLENGTH <= ind && $0 ~ /^ *esac/) blk = ""
      else if (RLENGTH <= ind + 2 && match($0, /^ *[a-z][a-z|-]*\)/)) words(substr($0, 1, RLENGTH - 1), blk) }
    match($0, /case "\$(CMD|SUB|WHAT|N|STEP|SCOPE)" in/) {
      v = substr($0, RSTART + 7, RLENGTH - 11); if (v == "CMD") cmd[nm] = 1
      r = substr($0, RSTART + RLENGTH)
      if (r ~ /^[ \t]*$/) { blk = v; match($0, /^ */); ind = RLENGTH }
      else { m2 = split(r, q, ";;"); for (k = 1; k <= m2; k++) { if (q[k] ~ /^ *esac/) break; if (match(q[k], /^[^)]*\)/)) words(substr(q[k], 1, RLENGTH - 1), v) } } }
    END { for (i = 1; i <= W; i++) { v = wv[i]; pos = v == "STEP" ? 3 : v == "SCOPE" || (v == "SUB" && cmd[wn[i]]) ? 2 : 1
        if (!((wn[i], ww[i], pos) in d)) { d[wn[i], ww[i], pos] = 1; print "W\t" wn[i] "\t" ww[i] "\t" wl[i] "\t" pos } } }' "${ss[@]}" )
}

# ---- 3. 지침 · 안내문 → 스크립트 — 「파일:줄 <탭> 이유 <탭> 명령」 ----
cmd_data() {   # cmd_data <폴더>
  local fs; mapfile -t fs < <(docs_of "$1"; scripts_of "$1" | grep -v /tests/)
  facts "$1" > "$TMP/facts"
  # test-scripts.sh 의 하위 명령 = 묶음 파일 이름 (case 문에 없음 · #470). 「언급 없음」(unused)에는 넣지 않는다
  ( cd "$1" && for f in scripts/tests/*.sh; do b="${f##*/}"; b="${b%.sh}"; [ "$b" = common ] || [ ! -f "$f" ] || printf 'W\ttest-scripts.sh\t%s\t1\t1\n' "$b"; done ) >> "$TMP/facts"
  ( cd "$1" && awk -F'\t' '
    function known(s, o,   i, m, a) { if ((s, o) in opt) return opt[s, o]; m = split(inc[s], a, " "); for (i = 1; i <= m; i++) if ((a[i], o) in opt) return opt[a[i], o]; return "" }
    function hit(why, t) { gsub(/[ \t]+/, " ", t); sub(/^ /, "", t); print FILENAME ":" FNR "\t" why "\t" substr(t, 1, 160) }
    function word(s, w, pos,   a, i, m) { if (!((s, pos) in has)) return; m = split(w, a, "|")
      for (i = 1; i <= m; i++) if (a[i] ~ /^[a-z][a-z-]+$/ && !((s, a[i], pos) in wd)) hit(s " 에 없는 하위 명령 " a[i], cur) }
    function args(s, t,   a, i, j, m, k, b, x, n) {   # 한 스크립트의 인자
      gsub(/\\\|/, "|", t); gsub(/"[^"]*"/, "<>", t); gsub(/<[^>]*>/, "<>", t); gsub(/\$\{[^}]*\}|\$[A-Za-z_]+/, "<>", t); gsub(/·|「|」|`/, " ; ", t); gsub(/[][()]/, " ", t)
      if (match(t, / #| \| |;|&&/)) t = substr(t, 1, RSTART - 1)
      m = split(t, a, " "); n = 0
      for (i = 1; i <= m; i++) { x = a[i]
        if (x ~ /^-/) { n = 9; k = split(x, b, /[|=]/); for (j = 1; j <= k; j++) if (b[j] ~ /^--[a-z][a-z-]*$|^-[A-Za-z]$/ && b[j] != "-h" && b[j] != "--help") {
            v = known(s, b[j]); if (v == "") hit(s " 에 없는 옵션 " b[j], cur); else if (v == "dead") hit(s " 에서 없앤 옵션 " b[j], cur) } }
        else if (++n <= 3) word(s, x, n) } }
    function lone(t,   o) {   # 스크립트 이름 없이 적힌 옵션 — 어느 스크립트에도 없을 때만 (어느 것을 말하는지는 모른다)
      while (match(t, /--[a-z][a-z-]*/)) { o = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH); if (!(o in any)) hit("어느 스크립트에도 없는 옵션 " o, cur) } }
    function seg(t, after,   s, p) {   # 코드 조각 하나
      if (after ~ /^ ?(는|은|이|가)? ?(없|거부)/) return      # 「`pr.sh --tests` 는 없다」 — 없다고 적은 것
      cur = t
      if (t ~ /^--[a-z]/) { lone(t); return }
      while (match(t, /[A-Za-z0-9_.-]+\.sh/)) { s = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH)
        if (!(s in file)) { if (s ~ /^[a-z]/) hit("없는 스크립트 " s, cur); continue }
        p = match(t, /[A-Za-z0-9_.-]+\.sh/) ? substr(t, 1, RSTART - 1) : t
        if (p ~ /^[ ]/) args(s, p) } }
    NR == FNR { if ($1 == "F") file[$2] = 1; else if ($1 == "I") inc[$2] = inc[$2] " " $3
      else if ($1 == "O") { opt[$2, $3] = $5; any[$3] = 1 } else if ($1 == "W") { wd[$2, $3, $5] = 1; has[$2, $5] = 1 } next }
    FNR == 1 { code = 0; sh = (FILENAME ~ /\.sh$/) }
    { sub(/\r$/, "") }
    sh { if ($0 ~ /^[ \t]*#/) next     # 스크립트가 출력하는 안내문의 명령 (실제 실행은 $HERE/… 모양이라 걸리지 않음)
      l = $0; gsub(/\\"[^"]*\\"/, "<>", l); gsub(/\\`/, "`", l)
      while (match(l, /bash scripts\//)) { l = substr(l, RSTART + RLENGTH); t = l; sub(/["\047`].*/, "", t); if (match(t, /bash scripts\//)) t = substr(t, 1, RSTART - 1); seg(t, "") }
      next }
    /^[ \t]*```/ { code = !code; next }
    code { seg($0, ""); next }
    { m = split($0, c, "`"); for (z = 2; z <= m; z += 2) seg(c[z], c[z+1]) }' "$TMP/facts" "${fs[@]}" )
}
show_cmd() {
  echo "== 3. 지침 · 안내문 → 스크립트 오류 후보 =="
  cmd_data "$1" > "$TMP/cmd"; CMDN="$(wc -l < "$TMP/cmd" | tr -d ' ')"
  awk -F'\t' '{ printf "  %s  %s — %s\n", $1, $2, $3 } END { if (!NR) print "  없음" }' "$TMP/cmd"
}

# ---- 4. 가리키기 — 절 번호(3.x · 4.x · 10.x · 11.x 와 그 안의 번호 · AGENTS 일하는 규칙 번호) · 파일 경로. 「파일:줄 <탭> 없는 것」 ----
refs_data() {   # refs_data <폴더>
  local fs; mapfile -t fs < <(docs_of "$1"; scripts_of "$1" | grep -v /tests/)
  ( cd "$1" && { find docs scripts -type f 2>/dev/null | awk '{ print "P " $0 }'; echo "==="; } > "$TMP/paths"
    awk '
    function miss(t) { if (!((FILENAME, FNR, t) in d)) { d[FILENAME, FNR, t] = 1; print FILENAME ":" FNR "\t" t } }
    FILENAME != cf { cf = FILENAME; if (cf in did) pass = 2; did[cf] = 1; fn = 0; code = 0; sec = ""; sh = (cf ~ /\.sh$/) }
    { fn++; sub(/\r$/, "") }
    cf == ARGV[1] { if ($1 == "P") path[$2] = 1; next }
    pass != 2 {                                  # 첫 번째 읽기 — 있는 절 번호 모으기
      if (sh) next
      if ($0 ~ /^[ \t]*```/) { code = !code; next }
      if (code) next
      if ($0 ~ /^##+ /) { sec = ""; if ($2 ~ /^[0-9]+(\.[0-9]+)?\.?$/) { sec = $2; sub(/\.$/, "", sec); def[sec] = 1 } else if (cf == "AGENTS.md" && $0 ~ /일하는 규칙/) sec = "A" }
      else if (sec != "" && match($0, /^(\*\*)?[0-9]+\. /)) { x = $0; sub(/^\*\*/, "", x); sub(/\..*/, "", x); def[sec "-" x] = 1 }
      next }
    { l = $0
      while (match(l, /(docs|scripts)\/[A-Za-z0-9_\/.-]+\.(md|sh|cmd)/)) { x = substr(l, RSTART, RLENGTH); l = substr(l, 1, RSTART - 1) " " substr(l, RSTART + RLENGTH); if (!(x in path)) miss(x) }
      l = $0
      while (match(l, /AGENTS(\.md)? [0-9]+/)) { x = substr(l, RSTART, RLENGTH); l = substr(l, RSTART + RLENGTH); sub(/.* /, "", x); if (!(("A-" x) in def)) miss("AGENTS " x) }
      l = " " $0; if (sh) { if (!match(l, /지침 [0-9]/)) next; l = substr(l, RSTART) }   # 스크립트는 「지침 3.x」 뒤만
      while (match(l, /[^0-9A-Za-z.\/#-](3|4|10|11)\.[0-9]+(-[0-9]+|의 [0-9]+번)?/)) {
        x = substr(l, RSTART + 1, RLENGTH - 1); l = substr(l, RSTART + RLENGTH); if (l ~ /^(\.[0-9]|[0-9A-Za-z%])/) continue
        sub(/^[\200-\277]+/, "", x); y = x; sub(/의 /, "-", y); sub(/번$/, "", y); if (!(y in def)) miss(x) } }' "$TMP/paths" "${fs[@]}" "${fs[@]}" )
}
show_refs() {
  echo "== 4. 깨진 가리키기 (없는 절 번호 · 파일) =="
  refs_data "$1" > "$TMP/refs"; REFN="$(wc -l < "$TMP/refs" | tr -d ' ')"
  awk -F'\t' '{ printf "  %s  %s\n", $1, $2 } END { if (!NR) print "  없음" }' "$TMP/refs"
}

# ---- 5. 지침에 언급 없음 — 아래 중 하나면 쓰는 것으로 본다 ----
#   ① 지침 · 다른 스크립트의 같은 줄에 스크립트 이름과 함께 있음 ② 그 스크립트에만 있는 옵션이고 지침 어디든 나옴
#   ③ 스크립트가 오류 안내(die)에서 요구함 — 「… 에만」 · 「쓰지 않」 안내는 빼고 ④ 기본값 ⑤ 같은 case 줄의 다른 이름(-m|--message)이 쓰임
show_unused() {
  local fs ss; mapfile -t fs < <(docs_of "$1"); mapfile -t ss < <(scripts_of "$1")
  echo "== 5. 지침에 언급 없음 (삭제 후보 — 지울지는 사람이 정함) =="
  facts "$1" > "$TMP/facts"
  ( cd "$1" && awk -F'\t' '
    NR == FNR { if ($1 == "O" || $1 == "W") { if (($2, $3) in seen) next; seen[$2, $3] = 1; N++; sn[N] = $2; wo[N] = $3; ln[N] = $4; ty[N] = $1; dd[N] = ($1 == "O" && $5 == "dead"); all[$3] = 1; nm[$2] = 1
        if ($1 == "O") own[$3]++ } next }
    FNR == 1 { f = FILENAME; sub(/.*\//, "", f); test = (FILENAME ~ /\/tests\//); sh = (FILENAME ~ /\.sh$/) }
    sh && !test && /^[ \t]*#/ { next }
    sh && !test { r = $0; while (match(r, /(WHAT|CMD|SUB|SCOPE)=[a-z][a-z-]+/)) { x = substr(r, RSTART, RLENGTH); r = substr(r, RSTART + RLENGTH); sub(/.*=/, "", x); use[f, x] = 1 }
      if ($0 !~ /^[ \t]*-[^)]*\)/ && match($0, /(^|[ \t{|&])die "/)) { r = substr($0, RSTART); if (r !~ /쓰지 않|에만/) { gsub(/[^A-Za-z0-9_.-]+/, " ", r); m = split(r, t, " "); for (i = 1; i <= m; i++) if (t[i] ~ /^-/) use[f, t[i]] = 1 } } }
    { l = $0; gsub(/[^A-Za-z0-9_.-]+/, " ", l); m = split(l, t, " "); k = 0
      for (i = 1; i <= m; i++) if (t[i] in nm && t[i] != f) names[++k] = t[i]
      for (i = 1; i <= m; i++) if (t[i] in all) { if (test) inT[t[i]] = 1; else { if (!sh) inD[t[i]] = 1; for (j = 1; j <= k; j++) use[names[j], t[i]] = 1 } } }
    END { for (i = 1; i <= N; i++) if (((sn[i], wo[i]) in use) || (ty[i] == "O" && own[wo[i]] == 1 && (wo[i] in inD))) grp[sn[i], ln[i], ty[i]] = (ty[i] == "O") ? 1 : 0
      for (i = 1; i <= N; i++) { if (((sn[i], wo[i]) in use) || grp[sn[i], ln[i], "O"] == 1 && ty[i] == "O") continue
        printf "  scripts/%s:%d  %s%s\n", sn[i], ln[i], wo[i], dd[i] ? " (없앤 옵션 안내만 남음)" : (wo[i] in inT) ? " (시험에는 나옴)" : "" } }' "$TMP/facts" "${fs[@]}" "${ss[@]}" ) > "$TMP/unused"
  UNUSEDN="$(wc -l < "$TMP/unused" | tr -d ' ')"
  if [ "$UNUSEDN" = 0 ]; then echo "  없음"; else cat "$TMP/unused"; fi
}

# ---- PR 본문용 두 줄 ----
if [ -n "$BASE" ]; then
  tree "$BASE" base; size_data "$TREE" > "$TMP/size.old" || exit 2
  tree "$REF" head; size_data "$TREE" > "$TMP/size.new" || exit 2
  awk -F'\t' '$1 !~ /^[SOA]$/ { next } NR == FNR { b[$1] = $2; w[$1] = $4; next } { nb[$1] = $2; nw[$1] = $4 }
    function kb(k) { return sprintf("%.1f → %.1fKB", b[k] / 1000, nb[k] / 1000) }
    END { printf "지침 크기: 이슈 세션 %s · 원래 세션 %s · 전체 %s · 400자 초과 %d → %d줄\n", kb("S"), kb("O"), kb("A"), w["A"], nw["A"] }' "$TMP/size.old" "$TMP/size.new"
  cmd_data "$TREE" > "$TMP/cmd" && refs_data "$TREE" > "$TMP/refs" || exit 2
  echo "지침 점검: 지침 → 스크립트 오류 후보 $(wc -l < "$TMP/cmd" | tr -d ' ')건 · 깨진 가리키기 $(wc -l < "$TMP/refs" | tr -d ' ')건"
  exit 0
fi

tree "$REF" head
SUM=()
echo "지침 점검 — ${REF:-작업 폴더 $(git rev-parse --short=9 HEAD 2>/dev/null)} · 모두 후보이며 사람이 판단"
case "$WHAT" in all|size) echo; show_size "$TREE" ;; esac
case "$WHAT" in all|dup) echo; show_dup "$TREE"; SUM+=("비슷한 문장 ${DUPN}쌍") ;; esac
case "$WHAT" in all|cmd) echo; show_cmd "$TREE"; SUM+=("오류 후보 ${CMDN}건") ;; esac
case "$WHAT" in all|refs) echo; show_refs "$TREE"; SUM+=("깨진 가리키기 ${REFN}건") ;; esac
case "$WHAT" in all|unused) echo; show_unused "$TREE"; SUM+=("언급 없음 ${UNUSEDN}건") ;; esac
[ "${#SUM[@]}" = 0 ] || { echo; printf '요약:'; printf ' %s ·' "${SUM[@]}" | sed 's/ ·$//'; echo; }
exit 0
