#!/usr/bin/env bash
# 무설치 도구 갖추기 (#1290) — 목록(scripts/tools.list)에 적힌 도구를 레포 최상위 tools/ 에 받고 · 확인하고 · 내부망으로 옮길 묶음을 만든다.
# 평소 명령은 저절로 받지 않는다 — 받는 것은 이 명령을 사람이 실행했을 때뿐이다. 작업 폴더에서 돌려도 원래 레포 폴더의 tools/ 하나를 함께 쓴다.
#
#   bash scripts/tools.sh get [--replace] [--vuln-db] [<이름>…]   받기(인터넷 PC) — 이름이 없으면 받는 도구(file · zip) 전부. 이미 있고 해시가 맞으면 받지 않는다.
#                                    크기 · 해시가 목록과 다르면 제자리에 두지 않고 종료 2. 목록과 다른 파일이 이미 있으면 무엇이 다른지 알리고 멈춘다(--replace 로 바꿈).
#                                    --vuln-db : 취약점 자료(Maven · npm · 합쳐서 수백 MB)도 받는다 — 이것만 받으려면 이름에 data 종류를 준다
#   bash scripts/tools.sh check [--full] [<이름>…]                있는지 · 크기 · 버전만 봄(1~2초) · --full 은 해시까지 견줌. 종료 0 이상 없음 · 1 없거나 다름 · 2 목록 오류
#   bash scripts/tools.sh bundle <묶음 파일> [--vuln-db] [<이름>…]  내부망으로 옮길 묶음(.tar.gz)을 만든다 — 없는 file · zip 은 먼저 받는다. 취약점 자료는 --vuln-db 일 때만 넣는다(자료가 없으면 먼저 받음)
#   bash scripts/tools.sh unpack <묶음 파일> [--overwrite]       묶음을 tools/ 에 푼다(인터넷 불필요) — 풀기 전에 안의 경로 · 해시를 확인하고, 이미 있는 도구가 다르면 알리고 멈춘다(--overwrite 로 덮음). 푼 뒤 해시까지 확인한다
#   bash scripts/tools.sh path <이름>                              그 도구의 tools/ 안 파일 경로를 출력(스크립트용)
# tools/ 는 git 에 올리지 않는다. 관리자 권한 · PATH · PC 설정은 건드리지 않는다.
# 종류: PC 차리기
set -u
HERE="$(cd "$(dirname "$0")" 2>/dev/null && pwd)" || exit 2
# shellcheck disable=SC1091
TOOLS_LIB_ONLY=1 . "$HERE/use-tools.sh" || exit 2
LIST="$HERE/tools.list"
[ "${GH_LIB_TEST:-}" = 1 ] && LIST="${TOOLS_TEST_LIST:-$LIST}"   # 시험 모드(tests/common.sh)에서만 가짜 목록 — 실제 실행에서는 환경 변수로 바꿀 수 없다
die() { echo "❌ $*" >&2; exit 2; }
TD="$(tools_dir "$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null || echo "$HERE/..")")" || die "tools/ 자리를 찾지 못함"
TMPS=(); trap 'rm -rf "${TMPS[@]:-/nonexistent-tools-tmp}"' EXIT
trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM   # 끊으면 바로 끝낸다(정리는 EXIT 에서) — 다음 도구를 이어서 받지 않는다
trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; TRIMMED="${s%"${s##*[![:space:]]}"}"; }   # 하위 셸 없이(Windows 에서 하위 셸이 느림) — 결과는 $TRIMMED
sha_of() { sha256sum "$1" | cut -d' ' -f1; }
size_of() { stat -c %s "$1" 2>/dev/null || { local n; n="$(wc -c < "$1")"; echo "${n//[[:space:]]/}"; }; }

# ---- 목록 읽기 ----
N=(); K=(); V=(); U=(); S=(); H=(); P=(); L=(); X=()
load_list() {
  [ -f "$LIST" ] || die "목록 파일이 없음: $LIST"
  local line a b c d e f g h i n=0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"; n=$((n+1))
    case "$line" in ''|'#'*|[[:space:]]*'#'*) continue ;; esac
    IFS='|' read -r a b c d e f g h i <<< "$line"
    trim "$a"; a="$TRIMMED"; trim "$b"; b="$TRIMMED"; trim "$c"; c="$TRIMMED"; trim "$d"; d="$TRIMMED"; trim "$e"; e="$TRIMMED"
    trim "$f"; f="$TRIMMED"; trim "$g"; g="$TRIMMED"; trim "$h"; h="$TRIMMED"; trim "$i"; i="$TRIMMED"
    [ -n "$a" ] && [ -n "$g" ] || die "목록 $n 째 줄: 이름 · 둘 자리가 비었음"
    case "$b" in file|zip|local|data) ;; *) die "목록 $n 째 줄($a): 종류는 file · zip · local · data 중 하나" ;; esac
    case "$g" in /*|*..*) die "목록 $n 째 줄($a): 둘 자리는 tools/ 안의 경로여야 함" ;; esac
    if [ "$b" = file ] || [ "$b" = zip ]; then
      [[ "$e" =~ ^[0-9]+$ ]] && [[ "$f" =~ ^[0-9a-f]{64}$ ]] || die "목록 $n 째 줄($a): 크기(숫자) · sha256(64자)가 필요함"
      case "$d" in https://*) ;; file://*) [ "${GH_LIB_TEST:-}" = 1 ] || die "목록 $n 째 줄($a): 주소는 https:// 여야 함" ;; *) die "목록 $n 째 줄($a): 주소는 https:// 여야 함" ;; esac
      [ "$b" != zip ] || [[ "$i" =~ ^[^=]+=[0-9a-f]{64}$ ]] || die "목록 $n 째 줄($a): zip 의 풀기 칸은 「zip 안 경로=sha256」"
    fi
    N+=("$a"); K+=("$b"); V+=("$c"); U+=("$d"); S+=("$e"); H+=("$f"); P+=("$g"); L+=("$h"); X+=("$i")
  done < "$LIST"
  [ "${#N[@]}" -gt 0 ] || die "목록에 도구가 없음: $LIST"
}
SEL=()   # 고른 줄 번호
select_names() {   # select_names <종류 규칙: dl(받는 것) | all> <이름…>
  local mode="$1" i n; shift; SEL=()
  if [ "$#" -eq 0 ]; then
    for i in "${!N[@]}"; do case "${K[$i]}" in file|zip) SEL+=("$i") ;; local) [ "$mode" = all ] && SEL+=("$i") ;; esac; done
  else
    for n in "$@"; do
      for i in "${!N[@]}"; do [ "${N[$i]}" = "$n" ] && { SEL+=("$i"); continue 2; }; done
      die "목록에 없는 이름: $n (목록: ${N[*]})"
    done
  fi
}

# ---- 받은 기록(tools/.installed.tsv: 이름 · 버전) ----
REC="$TD/.installed.tsv"
rec_get() { [ -f "$REC" ] && awk -F'\t' -v n="$1" '$1==n{v=$2} END{if(v!="")print v}' "$REC"; true; }
rec_set() {   # rec_set <이름> <버전>
  local t; mkdir -p "$TD" || return 1; t="$(mktemp "$TD/.rec.XXXXXX")" || return 1
  { [ -f "$REC" ] && awk -F'\t' -v n="$1" '$1!=n' "$REC"; printf '%s\t%s\n' "$1" "$2"; } > "$t" && mv -f "$t" "$REC" || { rm -f "$t"; return 1; }
}
HOWTO() { echo "   받기(인터넷 PC): bash scripts/tools.sh get $1 · 내부망: 인터넷 PC 에서 bash scripts/tools.sh bundle <묶음 파일> 로 만들어 옮기고 bash scripts/tools.sh unpack <묶음 파일>"; }

# ---- zip ----
PY=""; PYDONE=0
find_py() { [ "$PYDONE" = 1 ] && return 0; PYDONE=1; local c; for c in python3 python; do command -v "$c" >/dev/null 2>&1 && "$c" -I -c 'import zipfile' >/dev/null 2>&1 && { PY="$c"; break; }; done; }   # zip 을 다룰 때만 찾음
unzip_member() {
  find_py   # unzip_member <zip> <폴더> <zip 안 경로>
  if [ -n "$PY" ]; then "$PY" -I -c 'import sys,zipfile; zipfile.ZipFile(sys.argv[1]).extract(sys.argv[3], sys.argv[2])' "$1" "$2" "$3"
  elif command -v unzip >/dev/null 2>&1; then unzip -q -o "$1" "$3" -d "$2"
  else echo "zip 을 풀 도구가 없음(python 또는 unzip 이 필요)" >&2; return 1; fi
}
zip_ok() {   # 받은 자료 zip 이 온전한지 — 머리 글자 + 가능하면 전체 검사
  find_py
  [ "$(head -c 2 "$1")" = "PK" ] || return 1
  if [ -n "$PY" ]; then "$PY" -I -c 'import sys,zipfile; sys.exit(1 if zipfile.ZipFile(sys.argv[1]).testzip() else 0)' "$1"
  elif command -v unzip >/dev/null 2>&1; then unzip -tq "$1" >/dev/null; else return 0; fi
}
want_final_sha() { if [ "${K[$1]}" = zip ]; then echo "${X[$1]#*=}"; else echo "${H[$1]}"; fi; }   # 둘 자리 파일이 가져야 할 sha256

fetch() {   # fetch <주소> <파일> [<머리글 파일>] — 받다 끊기면 파일을 남기지 않음
  curl -fL --silent --show-error --connect-timeout 20 ${3:+-D "$3"} -o "$2" "$1" || { rm -f "$2"; return 1; }
}

# ---- get ----
get_one() {   # get_one <줄 번호> <바꾸기 0|1> — 0 · 2
  local i="$1" repl="$2" name="${N[$1]}" dest="$TD/${P[$1]}" fin want tmp dir member got rec
  fin="$(want_final_sha "$i")"
  if [ -f "$dest" ]; then
    got="$(sha_of "$dest")"
    if [ "$got" = "$fin" ]; then rec_set "$name" "${V[$i]}"; echo "이미 있음 — 해시가 맞아 다시 받지 않음: $name ${V[$i]} ($dest)"; return 0; fi
    rec="$(rec_get "$name")"
    echo "이미 있으나 목록과 다름: $name — 있는 것: 버전 ${rec:-기록 없음} · $(size_of "$dest") 바이트 · sha256 ${got:0:12}… / 목록: 버전 ${V[$i]} · sha256 ${fin:0:12}…" >&2
    [ "$repl" = 1 ] || { echo "❌ 덮어쓰지 않음 — 바꾸려면 --replace (받아서 해시가 맞을 때만 바꿈)" >&2; return 2; }
  fi
  mkdir -p "$TD" || { echo "❌ 폴더를 만들지 못함: $TD" >&2; return 2; }
  # 임시 이름은 실행마다 다르게 — 두 창이 겹쳐도 남의 반쪽 파일을 「해시 일치」로 두지 않는다
  tmp="$(mktemp "$TD/.get-$name.XXXXXX")" && dir="$(mktemp -d "$TD/.get-$name.XXXXXX")" || { echo "❌ 임시 파일을 만들지 못함: $TD" >&2; return 2; }
  TMPS+=("$tmp" "$dir")
  echo "받는 중: ${U[$i]} → $dest"
  fetch "${U[$i]}" "$tmp" || { echo "❌ $name: 받지 못함(인터넷 · 주소) — 제자리에 두지 않음" >&2; HOWTO "$name" >&2; return 2; }
  want="${S[$i]}"; got="$(size_of "$tmp")"
  [ "$got" = "$want" ] || { rm -f "$tmp"; echo "❌ $name: 크기가 다름(받은 것 $got · 목록 $want) — 받은 파일을 지웠고 제자리에 두지 않음" >&2; return 2; }
  got="$(sha_of "$tmp")"
  [ "$got" = "${H[$i]}" ] || { rm -f "$tmp"; echo "❌ $name: 해시가 다름(받은 것 $got · 목록 ${H[$i]}) — 받은 파일을 지웠고 제자리에 두지 않음" >&2; return 2; }
  if [ "${K[$i]}" = zip ]; then
    member="${X[$i]%%=*}"
    unzip_member "$tmp" "$dir" "$member" >/dev/null 2>&1 && [ -f "$dir/$member" ] || { rm -rf "$tmp" "$dir"; echo "❌ $name: zip 에서 $member 를 꺼내지 못함 — 제자리에 두지 않음" >&2; return 2; }
    got="$(sha_of "$dir/$member")"
    [ "$got" = "$fin" ] || { rm -rf "$tmp" "$dir"; echo "❌ $name: 꺼낸 $member 의 해시가 다름(꺼낸 것 $got · 목록 $fin) — 제자리에 두지 않음" >&2; return 2; }
    tmp="$dir/$member"
  fi
  mkdir -p "$(dirname "$dest")" && chmod 755 "$tmp" 2>/dev/null; mv -f "$tmp" "$dest" || { echo "❌ $name: 제자리에 두지 못함: $dest" >&2; return 2; }
  rm -rf "$tmp" "$dir"
  rec_set "$name" "${V[$i]}"
  echo "✅ 받음 · 해시 일치: $name ${V[$i]} (sha256 ${fin:0:12}…): $dest"
}
INFO="$TD/vulndb/INFO.tsv"   # 취약점 자료 기록: 이름 · 받은 날(UTC) · 자료 시각(서버가 알려 준 것 · 없으면 -) · 크기 · sha256
get_data() {   # get_data <줄 번호>
  local i="$1" name="${N[$1]}" dest="$TD/${P[$1]}" tmp hdr cl lm got t
  mkdir -p "$(dirname "$dest")" "$TD/vulndb" || { echo "❌ 폴더를 만들지 못함" >&2; return 2; }
  tmp="$(mktemp "$TD/vulndb/.get-$name.XXXXXX")" && hdr="$(mktemp "$TD/vulndb/.get-$name.XXXXXX")" || { echo "❌ 임시 파일을 만들지 못함" >&2; return 2; }
  TMPS+=("$tmp" "$hdr")
  echo "받는 중(취약점 자료 · 클 수 있음): ${U[$i]}"
  fetch "${U[$i]}" "$tmp" "$hdr" || { echo "❌ $name: 받지 못함 — 제자리에 두지 않음" >&2; return 2; }
  cl="$(tr -d '\r' < "$hdr" 2>/dev/null | awk 'tolower($1)=="content-length:"{v=$2} END{print v}')"
  lm="$(tr -d '\r' < "$hdr" 2>/dev/null | sed -n 's/^[Ll]ast-[Mm]odified: *//p' | tail -1)"
  got="$(size_of "$tmp")"
  [ -z "$cl" ] || [ "$cl" = "$got" ] || { rm -f "$tmp"; echo "❌ $name: 크기가 다름(받은 것 $got · 서버가 알린 것 $cl) — 제자리에 두지 않음" >&2; return 2; }
  zip_ok "$tmp" || { rm -f "$tmp"; echo "❌ $name: 온전한 zip 이 아님 — 제자리에 두지 않음" >&2; return 2; }
  chmod 644 "$tmp" 2>/dev/null; mv -f "$tmp" "$dest" || { echo "❌ $name: 제자리에 두지 못함" >&2; return 2; }
  t="$(mktemp "$TD/vulndb/.info.XXXXXX")" || return 2
  { [ -f "$INFO" ] && awk -F'\t' -v n="$name" '$1!=n' "$INFO"; printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$(date -u +%Y-%m-%d)" "${lm:--}" "$got" "$(sha_of "$dest")"; } > "$t" && mv -f "$t" "$INFO" || { rm -f "$t"; return 2; }
  echo "✅ 받음: $name ($got 바이트 · 자료 시각 ${lm:-서버가 알리지 않음})"
}
cmd_get() {
  local repl=0 db=0 names=() a i rc=0
  for a in "$@"; do case "$a" in --replace) repl=1 ;; --vuln-db) db=1 ;; -*) die "알 수 없는 옵션: $a (-h)" ;; *) names+=("$a") ;; esac; done
  load_list; select_names dl "${names[@]}"
  if [ "$db" = 1 ]; then for i in "${!N[@]}"; do [ "${K[$i]}" = data ] && { case " ${SEL[*]:-} " in *" $i "*) ;; *) SEL+=("$i") ;; esac; }; done; fi
  for i in "${SEL[@]}"; do
    case "${K[$i]}" in
      file|zip) get_one "$i" "$repl" || rc=2 ;;
      data) get_data "$i" || rc=2 ;;
      local) echo "건너뜀: ${N[$i]} 는 받는 길이 없음(이미 tools/ 에 있는 것을 확인 · 묶기만)" ;;
    esac
  done
  exit "$rc"
}

# ---- check ----
check_one() {   # check_one <줄 번호> <전체 0|1> — 0 이상 없음 · 1 없거나 다름
  local i="$1" full="$2" name="${N[$1]}" dest="$TD/${P[$1]}" rec got f d
  case "${K[$i]}" in
    file|zip)
      if [ ! -f "$dest" ]; then echo "❌ $name ${V[$i]} — 없음"; HOWTO "$name"; return 1; fi
      rec="$(rec_get "$name")"
      if [ -n "$rec" ] && [ "$rec" != "${V[$i]}" ]; then echo "❌ $name — 버전이 다름: 있는 것 $rec · 목록 ${V[$i]} (바꾸려면 bash scripts/tools.sh get --replace $name)"; return 1; fi
      if [ "${K[$i]}" = file ] && [ "$(size_of "$dest")" != "${S[$i]}" ]; then echo "❌ $name — 크기가 다름: 있는 것 $(size_of "$dest") · 목록 ${S[$i]} (바뀌었거나 받다 만 파일 · 다시: bash scripts/tools.sh get --replace $name)"; return 1; fi
      if [ "$full" = 1 ] || [ "${K[$i]}" = zip ]; then   # zip 에서 꺼낸 것은 작고 목록에 크기가 없어 빠른 확인도 해시를 본다
        got="$(sha_of "$dest")"
        [ "$got" = "$(want_final_sha "$i")" ] || { echo "❌ $name — 해시가 다름(있는 것 ${got:0:12}… · 목록 $(want_final_sha "$i" | cut -c1-12)…): $dest"; return 1; }
        echo "✅ $name ${V[$i]} — 있음 · 해시 맞음"
      else echo "✅ $name ${V[$i]} — 있음$([ -n "$rec" ] || echo ' (받은 기록 없음 — 손으로 둔 것이면 --full 로 해시 확인)')"; fi ;;
    local)
      d=""; for f in "$TD"/${P[$i]}; do [ -d "$f" ] && { d="$f"; break; }; done
      if [ -z "$d" ]; then echo "— ${N[$i]} — 없음 (묶기만 하는 도구 · PC 에 설치한 것을 써도 됨)"; return 0; fi
      if [ "${X[$i]}" != "-" ] && ! compgen -G "$d/${X[$i]}" >/dev/null; then echo "❌ ${N[$i]} — $d 에 ${X[$i]} 가 없음(덜 풀렸거나 폴더가 다름)"; return 1; fi
      if [ "$full" = 1 ] && [ -f "$TD/.manifest/${N[$i]}.tsv" ]; then
        ( cd "$TD" && sha256sum -c --quiet "$TD/.manifest/${N[$i]}.tsv" >/dev/null 2>&1 ) || { echo "❌ ${N[$i]} — 풀 때 기록한 해시와 다른 파일이 있음: $d"; return 1; }
        echo "✅ ${N[$i]} — 있음 · 파일 해시 맞음 ($d)"
      else echo "✅ ${N[$i]} — 있음 ($d)$([ "$full" = 1 ] && echo ' · 해시 기록 없음(손으로 둔 것)')"; fi ;;
  esac
}
check_data() {   # check_data <줄 번호> <전체 0|1> <이름을 줬나 0|1> — 0 이상 없음(이름 없이 본 「받은 적 없음」 포함) · 1 없거나 다름
  local i="$1" name="${N[$1]}" dest="$TD/${P[$1]}" row day size sha
  row="$([ -f "$INFO" ] && awk -F'\t' -v n="$name" '$1==n{v=$2 "\t" $4 "\t" $5} END{print v}' "$INFO")"
  if [ ! -f "$dest" ] && [ -z "$row" ]; then
    [ "$3" = 0 ] && return 0
    echo "❌ $name — 취약점 자료 없음 (받기: bash scripts/tools.sh get --vuln-db · 내부망: bundle --vuln-db 로 만든 묶음을 unpack)"; return 1
  fi
  [ -f "$dest" ] && [ -n "$row" ] || { echo "❌ $name — 자료 파일 또는 받은 기록(INFO.tsv)이 없음: $dest"; return 1; }
  IFS=$'\t' read -r day size sha <<< "$row"
  if [ "$2" = 1 ]; then [ "$(sha_of "$dest")" = "$sha" ] || { echo "❌ $name — 해시가 다름(받은 기록과): $dest"; return 1; }
  else [ "$(size_of "$dest")" = "$size" ] || { echo "❌ $name — 크기가 다름(받은 기록과): $dest"; return 1; }; fi
  echo "✅ $name — 있음 · 받은 날 $day$([ "$2" = 1 ] && echo ' · 해시 맞음')"
}
vuln_info() {   # 취약점 자료 한 줄씩(없으면 안내)
  if [ -f "$INFO" ]; then awk -F'\t' '{printf "취약점 자료: %s · 받은 날 %s · 자료 시각 %s · %s 바이트\n", $1,$2,$3,$4}' "$INFO"
  else echo "— 취약점 자료: 없음 (내부망 취약점 확인에 필요 · bash scripts/tools.sh get --vuln-db 또는 bundle --vuln-db)"; fi
}
cmd_check() {
  local full=0 names=() a i rc=0
  for a in "$@"; do case "$a" in --full) full=1 ;; -*) die "알 수 없는 옵션: $a (-h)" ;; *) names+=("$a") ;; esac; done
  load_list; select_names all "${names[@]}"
  for i in "${SEL[@]}"; do
    if [ "${K[$i]}" = data ]; then check_data "$i" "$full" 1 || rc=1; else check_one "$i" "$full" || rc=1; fi
  done
  if [ "${#names[@]}" -eq 0 ]; then   # 이름 없이: --full 은 받아 둔 자료도 견준다(받은 적이 없으면 막지 않음)
    if [ "$full" = 1 ]; then for i in "${!N[@]}"; do [ "${K[$i]}" != data ] || check_data "$i" 1 0 || rc=1; done; fi
    vuln_info
  fi
  exit "$rc"
}

# ---- bundle ----
cmd_bundle() {
  local out="" db=0 names=() a i f d t flist mf line sp
  for a in "$@"; do case "$a" in --vuln-db) db=1 ;; -*) die "알 수 없는 옵션: $a (-h)" ;; *) if [ -z "$out" ]; then out="$a"; else names+=("$a"); fi ;; esac; done
  [ -n "$out" ] || die "사용: bash scripts/tools.sh bundle <묶음 파일.tar.gz> [--vuln-db] [<이름>…]"
  [ ! -e "$out" ] || die "이미 있는 파일이라 덮어쓰지 않음: $out"
  [ -d "$(dirname "$out")" ] || die "묶음을 둘 폴더가 없음: $(dirname "$out")"
  load_list; select_names all "${names[@]}"
  t="$(mktemp -d)" || die "임시 폴더를 만들지 못함"; TMPS+=("$t"); flist="$t/files"; mf="$t/MANIFEST.tsv"; : > "$flist"
  printf '# tools 묶음 · 만든 때 %s(UTC)\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$mf"
  for i in "${SEL[@]}"; do
    case "${K[$i]}" in
      file|zip)
        [ -f "$TD/${P[$i]}" ] || { echo "묶기 전에 받음: ${N[$i]}"; get_one "$i" 0 || die "${N[$i]} 를 받지 못해 묶지 못함"; }
        [ "$(sha_of "$TD/${P[$i]}")" = "$(want_final_sha "$i")" ] || die "${N[$i]}: tools/ 의 파일이 목록과 다름 — 묶지 않음(bash scripts/tools.sh get --replace ${N[$i]})"
        printf '%s\t%s\t%s\t%s\n' "${N[$i]}" "${V[$i]}" "${P[$i]}" "$(want_final_sha "$i")" >> "$mf"; printf '%s\0' "${P[$i]}" >> "$flist" ;;
      local)
        d=""; for f in "$TD"/${P[$i]}; do [ -d "$f" ] || continue; d="${f#"$TD"/}"
          while IFS= read -r line; do sp="${line#* }"; sp="${sp#[ \*]}"; printf '%s\t%s\t%s\t%s\n' "${N[$i]}" "${V[$i]}" "$sp" "${line%% *}" >> "$mf"; printf '%s\0' "$sp" >> "$flist"; done < <(cd "$TD" && find "$d" -type f -print0 | xargs -0 -n 64 -P 8 sha256sum)
        done
        [ -n "$d" ] || echo "빠짐: ${N[$i]} — tools/ 에 없음(묶기만 하는 도구)" ;;
    esac
  done
  if [ "$db" = 1 ]; then
    for i in "${!N[@]}"; do [ "${K[$i]}" = data ] && { [ -f "$TD/${P[$i]}" ] && [ -f "$INFO" ] || get_data "$i" || die "취약점 자료를 받지 못해 묶지 못함"; }; done
    for i in "${!N[@]}"; do [ "${K[$i]}" = data ] || continue
      line="$(check_data "$i" 1 1)" || die "$line — 망가진 자료는 묶지 않음(다시 받기: bash scripts/tools.sh get --vuln-db)"
      printf '%s\t%s\t%s\t%s\n' vulndb - "${P[$i]}" "$(sha_of "$TD/${P[$i]}")" >> "$mf"; printf '%s\0' "${P[$i]}" >> "$flist"; done
    printf '%s\t%s\t%s\t%s\n' vulndb - vulndb/INFO.tsv "$(sha_of "$INFO")" >> "$mf"; printf '%s\0' vulndb/INFO.tsv >> "$flist"
  fi
  [ "$(grep -vc '^#' "$mf")" -gt 0 ] || die "묶을 것이 없음(tools/ 에 목록의 도구가 하나도 없음)"
  TMPS+=("$out.part")   # 끊겨도 반쪽 묶음을 남기지 않음
  tar -czf - -C "$t" MANIFEST.tsv -C "$TD" --null -T "$flist" > "$out.part" || { rm -f "$out.part"; die "묶음을 만들지 못함"; }
  mv -f "$out.part" "$out" || { rm -f "$out.part"; die "묶음을 제자리에 두지 못함: $out"; }
  echo "✅ 묶음 만듦: $out ($(size_of "$out") 바이트 · 파일 $(grep -vc '^#' "$mf")개)"
  awk -F'\t' '!/^#/ && !s[$1]++ {printf "  - %s %s\n", $1, $2}' "$mf"
  [ "$db" = 1 ] && vuln_info || echo "  취약점 자료는 넣지 않음(--vuln-db 로 넣음)"
  echo "다음: 이 파일을 내부망 PC 로 옮겨 — bash scripts/tools.sh unpack $(basename "$out")"
  return 0
}

# ---- unpack ----
cmd_unpack() {
  local pk="" over=0 a names types i line st mf bad=0 conflicts="" p sha name ver rc=0
  for a in "$@"; do case "$a" in --overwrite) over=1 ;; -*) die "알 수 없는 옵션: $a (-h)" ;; *) [ -z "$pk" ] && pk="$a" || die "묶음 파일은 하나만" ;; esac; done
  [ -n "$pk" ] && [ -f "$pk" ] || die "사용: bash scripts/tools.sh unpack <묶음 파일.tar.gz> [--overwrite] (파일이 없음: ${pk:-—})"
  # (tar 는 파일을 표준 입출력으로 주고받는다 — GNU tar 가 C:/… 를 「C 라는 다른 컴퓨터」로 읽는 것을 피함)
  # 1) 안의 경로 · 종류 — .. · 절대 경로 · 링크 · 장치 파일이 하나라도 있으면 아무것도 풀지 않는다
  names="$(tar -tzf - < "$pk" 2>/dev/null)" || die "묶음을 읽지 못함(.tar.gz 가 아니거나 깨짐): $pk"
  types="$(tar -tzvf - < "$pk" 2>/dev/null | cut -c1)"
  # 파일이 많아도(PostgreSQL 은 천 개가 넘음) 느려지지 않게 — 파일마다 명령을 띄우지 않고 한 번에 거른다
  line="$(grep -E -m3 '^/|^.:|(^|/)\.\.(/|$)' <<< "$names")" && { printf '❌ 묶음 안의 경로가 tools/ 밖을 가리킴: %s\n' "$line" >&2; bad=1; }
  line="$(grep -v -m3 '^[-d]' <<< "$types")" && { echo "❌ 묶음 안에 파일이 아닌 것(링크 · 장치)이 있음" >&2; bad=1; }
  [ "$bad" = 0 ] || die "풀지 않음 — 위험한 항목이 있는 묶음"
  mkdir -p "$TD" || die "폴더를 만들지 못함: $TD"
  # 2) 임시 자리에 풀어 해시를 모두 견준다 — 맞은 뒤에만 제자리로
  st="$(mktemp -d "$TD/.unpack-XXXXXX")" || die "임시 폴더를 만들지 못함"; TMPS+=("$st")
  tar -xzf - --no-same-owner -C "$st" < "$pk" || die "묶음을 풀지 못함 — 제자리에 두지 않음"
  mf="$st/MANIFEST.tsv"; [ -f "$mf" ] || die "묶음에 MANIFEST.tsv 가 없음 — 이 명령으로 만든 묶음이 아님"
  grep -v '^#' "$mf" | awk -F'\t' 'NF!=4{exit 1}' || die "MANIFEST.tsv 모양이 이상함 — 풀지 않음"
  grep -v '^#' "$mf" | awk -F'\t' '{print $4 "  " $3}' > "$st/.sums"
  ( cd "$st" && sha256sum -c --quiet .sums >/dev/null 2>&1 ) || die "묶음 안 파일의 해시가 장부와 다름(옮기다 깨졌거나 바뀜) — 제자리에 두지 않음"
  [ "$( (cd "$st" && find . -type f ! -name MANIFEST.tsv ! -name .sums | sed 's,^\./,,' | LC_ALL=C sort) | md5sum)" = "$(grep -v '^#' "$mf" | cut -f3 | LC_ALL=C sort | md5sum)" ] || die "묶음에 장부에 없는 파일이 섞였음 — 제자리에 두지 않음"
  # 2-1) 받는 도구(file · zip)는 두기 전에 지금 목록과 견준다 — 다르면 아무것도 두지 않는다(--overwrite 여도)
  load_list
  for i in "${!N[@]}"; do case "${K[$i]}" in file|zip) ;; *) continue ;; esac
    line="$(awk -F'\t' -v n="${N[$i]}" -v p="${P[$i]}" -v s="$(want_final_sha "$i")" '!/^#/ && ($1==n || $3==p) && ($3!=p || $4!=s) {print $1 " " $2; exit}' "$mf")"
    [ -z "$line" ] || die "묶음의 $line 이(가) 지금 목록(${N[$i]} ${V[$i]})의 해시 · 자리와 다름 — 아무것도 두지 않음. 같은 판의 레포(scripts/tools.list)에서 묶었는지 확인하세요"
  done
  # 3) 이미 있는 것이 다르면 알리고 멈춤 — 이미 있는 파일만 모아 sha256sum 한 번으로 견준다
  : > "$st/.have"
  while IFS=$'\t' read -r name ver p sha; do [ -f "$TD/$p" ] && printf '%s  %s\n' "$sha" "$p" >> "$st/.have"; done < <(grep -v '^#' "$mf")
  if [ -s "$st/.have" ]; then
    conflicts="$(cd "$TD" && LC_ALL=C sha256sum -c --quiet "$st/.have" 2>/dev/null | sed -n 's/: FAILED.*$//p')"
  fi
  if [ -n "$conflicts" ] && [ "$over" = 0 ]; then
    echo "❌ 이미 있는 도구와 달라서 풀지 않음 (다른 파일 $(grep -c . <<< "$conflicts")개):" >&2; head -5 <<< "$conflicts" | sed 's/^/  - /' >&2
    echo "   덮어쓰려면 --overwrite (tools/ 의 해당 파일이 묶음의 것으로 바뀜)" >&2; exit 2; fi
  # 4) 제자리로 + 기록
  mv "$mf" "$st.manifest"; TMPS+=("$st.manifest"); mf="$st.manifest"; rm -f "$st/.sums" "$st/.have"
  cp -Rf "$st/." "$TD/" || die "제자리에 두다가 실패 — 일부만 바뀌었을 수 있음 · 원인(권한 · 디스크 · 같은 이름의 폴더)을 고친 뒤 같은 명령을 다시 실행하세요: $TD"
  mkdir -p "$TD/.manifest"
  for name in $(grep -v '^#' "$mf" | cut -f1 | sort -u); do
    [ "$name" = vulndb ] && continue
    grep -v '^#' "$mf" | awk -F'\t' -v n="$name" '$1==n{print $4 "  " $3}' > "$TD/.manifest/$name.tsv"
    rec_set "$name" "$(grep -v '^#' "$mf" | awk -F'\t' -v n="$name" '$1==n{print $2; exit}')"
  done
  echo "✅ 풀었음: $TD (파일 $(grep -vc '^#' "$mf")개)"
  # 5) 푼 직후 해시까지 견줌 — 목록의 도구는 목록(이름 · 버전 · 해시)과도 맞춰 본다
  names="$(grep -v '^#' "$mf" | cut -f1 | sort -u)"   # 묶음에 든 도구 이름
  for i in "${!N[@]}"; do case "${K[$i]}" in data) continue ;; esac
    grep -qx "${N[$i]}" <<< "$names" || continue
    check_one "$i" 1 || rc=1
  done
  grep -q '^vulndb' "$mf" && vuln_info
  exit "$rc"
}

cmd_path() {
  local i; [ "$#" -eq 1 ] || die "사용: bash scripts/tools.sh path <이름>"
  load_list; for i in "${!N[@]}"; do [ "${N[$i]}" = "$1" ] && { echo "$TD/${P[$i]}"; exit 0; }; done
  die "목록에 없는 이름: $1"
}

cmd="${1:-}"; [ "$#" -eq 0 ] || shift
case "$cmd" in
  get) cmd_get "$@" ;;
  check) cmd_check "$@" ;;
  bundle) cmd_bundle "$@" ;;
  unpack) cmd_unpack "$@" ;;
  path) cmd_path "$@" ;;
  -h|--help|"") awk 'NR>1 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "$0"; [ -n "$cmd" ] || exit 2 ;;
  *) die "알 수 없는 명령: $cmd (-h)" ;;
esac
