#!/usr/bin/env bash
# 개발 PC 전용 — 설치하지 않고 풀어 둔 PostgreSQL(tools/pgsql)을 이 PC 에서 띄우고 끈다 (#1299). 운영 서버에는 쓰지 않는다:
# 주인 계정(board)이 관리자 권한이고, 비밀번호 없이 127.0.0.1 에서만 받는다(README 「PostgreSQL 준비」).
#
#   bash scripts/pg-local.sh init                 자료 폴더를 만들고 빈 데이터베이스 board 를 만든다 (처음 한 번)
#   bash scripts/pg-local.sh start                띄운다 (127.0.0.1 · 포트는 아래)
#   bash scripts/pg-local.sh stop                 끈다 — 이 자료 폴더로 띄운 것만
#   bash scripts/pg-local.sh status               떠 있는지 · 포트
#   bash scripts/pg-local.sh reset [--yes]        자료 폴더를 지우고 새로 만든다 — 먼저 무엇을 지우는지만 보이고(종료 4) --yes 를 붙여야 지운다
#   bash scripts/pg-local.sh backup [<폴더>]      꺼져 있을 때 자료 폴더를 통째로 복사한다 (기본 backend/data/pg-backup/<날짜-시각>) · 켜져 있으면 복사하지 않고 알린다
#   bash scripts/pg-local.sh restore <폴더> [--yes]   백업 폴더로 자료 폴더를 바꾼다 — 먼저 무엇을 덮어쓰는지만 보이고(종료 4) --yes 를 붙여야 바꾼다 · 꺼져 있을 때만
#   옵션(어느 명령에나): --data <폴더> · --port <번호>
#
#   실행 파일: 환경 변수 BOARD_PG_HOME → 레포 최상위 tools/pgsql → (이슈 작업 폴더면) 원래 레포 폴더의 tools/pgsql. bin/ 에 initdb · pg_ctl · postgres 가 있어야 한다
#             실행 파일 경로에 한글 등 영문이 아닌 글자가 있으면 띄우지 못한다 — 영문 경로로 옮긴다
#   자료 폴더: --data → 환경 변수 BOARD_PG_DATA → backend/data/pg (git 에 올리지 않는다)
#   포트:     --port → 환경 변수 BOARD_PG_PORT → 5432. 5432 가 아니면 서버를 띄울 때 BOARD_DB_URL=jdbc:postgresql://localhost:<포트>/board
#   reset · restore · backup 은 이 스크립트가 만든 자료 폴더(표시 파일 .pg-local)만 다룬다 — 표시가 없는 폴더는 지우거나 덮어쓰지 않고 멈춘다
#   restore 는 백업 폴더가 자료 폴더와 같거나 한쪽이 다른 쪽 안이면, 또 백업 폴더가 켜져 있는 자료 폴더면 멈춘다. 옆에 먼저 복사하고 다 된 뒤에 바꿔 끼운다(복사가 실패해도 지금 자료가 남는다)
#   stop · status 는 postmaster.pid 에 적힌 자료 폴더가 실제로 있는 다른 폴더면 「복사돼 온 pid 파일」로 보고 그 서버를 끄지 않는다. 적힌 경로를 풀 수 없으면(글자가 깨짐 등) pg_ctl status 를 따른다
#   init 은 옆 이름(<자료 폴더>.init-new.<번호>)으로 만들고 다 되면 이름을 바꾼다 — 끊겨 남은 .init-new.* · .restore-old.* · .restore-new.* 는 지우지 않고 알리기만 한다
#   백업은 같은 큰 판(17)의 같은 종류 PC 로만 되살릴 수 있다. 올린 사진 폴더(BOARD_UPLOAD_PATH)는 따로 복사한다
# 종료 코드: 0 됨 · 1 못 함(이유를 알림) · 2 쓰는 법이 틀림 · 4 미리보기만 함(--yes 필요)
set -u
HERE="$(cd "$(dirname "$0")" 2>/dev/null && pwd)" || exit 1
die() { echo "❌ $1" >&2; exit "${2:-1}"; }
MARK=".pg-local"
DBNAME="board"
DBUSER="board"

CMD="" YES=0 ARG="" DATA_OPT="" PORT_OPT=""
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) awk 'NR > 1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
    --yes) YES=1 ;;
    --data) [ $# -ge 2 ] || die "--data 뒤에 폴더가 없습니다" 2; DATA_OPT="$2"; shift ;;
    --port) [ $# -ge 2 ] || die "--port 뒤에 번호가 없습니다" 2; PORT_OPT="$2"; shift ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 쓰는 법)" 2 ;;
    *) if [ -z "$CMD" ]; then CMD="$1"; elif [ -z "$ARG" ]; then ARG="$1"; else die "인자가 너무 많습니다: $1" 2; fi ;;
  esac
  shift
done
[ -n "$CMD" ] || die "명령이 없습니다 — init · start · stop · status · reset · backup · restore (-h 로 쓰는 법)" 2

TOP="$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null)" || die "레포 폴더를 찾지 못했습니다"
MAIN="$TOP"
if COMMON="$(git -C "$TOP" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then MAIN="$(cd "$(dirname "$COMMON")" 2>/dev/null && pwd)" || MAIN="$TOP"; fi

has_bins() { [ -f "$1/bin/initdb.exe" ] || [ -f "$1/bin/initdb" ]; }
PGHOME="${BOARD_PG_HOME:-}"
if [ -z "$PGHOME" ]; then
  if has_bins "$TOP/tools/pgsql"; then PGHOME="$TOP/tools/pgsql"; else PGHOME="$MAIN/tools/pgsql"; fi
fi
has_bins "$PGHOME" || die "PostgreSQL 실행 파일이 없습니다: $PGHOME/bin — 다른 PC 의 tools/pgsql 폴더를 통째로 옮겨 놓거나 환경 변수 BOARD_PG_HOME 으로 가리키세요 (README 「PostgreSQL 준비」)"
PGHOME="$(cd "$PGHOME" && pwd)"
# 실행 파일 경로에 영문이 아닌 글자가 있으면 initdb 가 실패한다(FATAL: invalid byte sequence) — 띄우기 전에 알린다
if LC_ALL=C grep -q '[^ -~]' <<< "$PGHOME"; then
  die "PostgreSQL 실행 파일 경로에 영문 · 숫자가 아닌 글자가 있어 띄울 수 없습니다: $PGHOME — 영문 경로로 옮기거나 BOARD_PG_HOME 으로 영문 경로의 폴더를 가리키세요"
fi
bin() { if [ -f "$PGHOME/bin/$1.exe" ]; then echo "$PGHOME/bin/$1.exe"; else echo "$PGHOME/bin/$1"; fi; }
INITDB="$(bin initdb)" PGCTL="$(bin pg_ctl)" POSTGRES="$(bin postgres)"
[ -f "$PGCTL" ] && [ -f "$POSTGRES" ] || die "PostgreSQL 실행 파일이 모자랍니다(pg_ctl · postgres): $PGHOME/bin"

DATA="${DATA_OPT:-${BOARD_PG_DATA:-$TOP/backend/data/pg}}"
PORT="${PORT_OPT:-${BOARD_PG_PORT:-5432}}"
[[ "$PORT" =~ ^[0-9]+$ ]] && [ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ] || die "포트가 숫자(1~65535)가 아닙니다: $PORT" 2
case "$DATA" in /*|[A-Za-z]:[\\/]*) ;; *) DATA="$PWD/$DATA" ;; esac
if command -v cygpath >/dev/null 2>&1; then DATA="$(cygpath -u "$DATA")"; fi   # C:\… 로 받아도 셸 경로로 (dirname 이 역슬래시를 못 가른다)
DATA="${DATA%/}"
[ -n "$DATA" ] && [ "$DATA" != "/" ] || die "자료 폴더가 올바르지 않습니다" 2
LOGFILE="$DATA.log"      # 서버 로그 — 자료 폴더 옆(자료 폴더와 함께 git 에 올라가지 않는 자리)
OUTFILE="$DATA.out"      # initdb · pg_ctl 의 출력 — 화면에 바로 붙이면 Windows 에서 pg_ctl 이 돌아오지 않고 글자도 깨진다

# Windows 실행 파일에는 Windows 모양 경로를 준다
native() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi; }
ND="$(native "$DATA")"

exists() { [ -d "$DATA" ] && [ -n "$(ls -A "$DATA" 2>/dev/null)" ]; }
mine() { [ -f "$DATA/$MARK" ]; }
HAVE_CYG=0; command -v cygpath >/dev/null 2>&1 && HAVE_CYG=1
# 실제 경로로 푼다(없는 폴더면 빈 글자) — Windows 는 짧은 이름(8.3)을 긴 이름으로 펴고, 대소문자를 가리지 않으므로 소문자로 맞춘다
fold() { if [ "$HAVE_CYG" = 1 ]; then tr 'A-Z' 'a-z'; else cat; fi; }
real() {
  local p l; p="$(cd "$1" 2>/dev/null && pwd -P)" || return 0
  if [ "$HAVE_CYG" = 1 ] && l="$(cygpath -m -l "$p" 2>/dev/null)" && l="$(cygpath -u "$l" 2>/dev/null)" && [ -n "$l" ]; then p="$l"; fi
  printf '%s\n' "$p" | fold
}
# 아직 없는 폴더도 푼다 — 있는 데까지 올라가 실제 경로로 풀고 나머지 이름을 붙인다
real_path() {
  local p="$1" rest="" base
  while [ ! -d "$p" ]; do rest="/$(basename "$p")$rest"; p="$(dirname "$p")"; done
  base="$(real "$p")"; [ -n "$base" ] || return 0
  printf '%s%s\n' "${base%/}" "$(printf '%s' "$rest" | fold)"
}
# 같은 폴더인가 — 글자가 아니라 실제 폴더로 견준다(-ef). 표기가 달라도(짧은 이름 · 링크 · 대소문자) 같은 폴더면 같다
same_dir() { [ -d "$1" ] && [ -d "$2" ] && { [ "$1" -ef "$2" ] || [ "$(real "$1")" = "$(real "$2")" ]; }; }
# postmaster.pid 둘째 줄 = 그 서버의 자료 폴더. 폴더를 통째로 복사하면 pid 파일도 따라와 원래 서버를 가리킨다.
#   own     적힌 폴더가 이 폴더다
#   foreign 적힌 폴더가 실제로 있는 다른 폴더다 — 복사돼 온 pid 파일
#   unknown 적힌 경로를 풀 수 없다(Windows 의 PostgreSQL 은 한글을 PC 글자판(CP949)으로 적어 깨져 보일 수 있다) — 남의 것이라 단정하지 않고 pg_ctl status 를 따른다
#   none    pid 파일이 없다
pid_owner() {
  [ -f "$1/postmaster.pid" ] || { echo none; return 0; }
  local raw conv c d
  raw="$(sed -n '2p' "$1/postmaster.pid" 2>/dev/null | tr -d '\r')"
  conv="$(printf '%s' "$raw" | iconv -f CP949 -t UTF-8 2>/dev/null)" || conv=""   # 바꾸다 만 반쪽 글자는 쓰지 않는다
  for c in "$raw" "$conv"; do
    [ -n "$c" ] || continue
    d="$c"; if [ "$HAVE_CYG" = 1 ]; then d="$(cygpath -u "$c" 2>/dev/null)" || continue; fi
    [ -d "$d" ] || continue
    if same_dir "$d" "$1"; then echo own; else echo foreign; fi
    return 0
  done
  echo unknown
}
running_in() { [ -f "$1/postmaster.pid" ] && [ "$(pid_owner "$1")" != foreign ] && "$PGCTL" -D "$(native "$1")" status > /dev/null 2>&1 < /dev/null; }
running() { running_in "$DATA"; }
foreign_pid() { [ "$(pid_owner "$DATA")" = foreign ]; }
port_now() { sed -n '4p' "$DATA/postmaster.pid" 2>/dev/null | tr -d '\r '; }
port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
# 끊긴 init · restore 가 남긴 옆 폴더 — 지우지 않고 알리기만 한다. restore 가 남긴 것이 있으면 0
warn_leftovers() {
  local l
  l="$(ls -d "$DATA".init-new.* 2>/dev/null)"
  if [ -n "$l" ]; then
    echo "⚠ 앞선 init 이 끊겨 남은 폴더가 있습니다 — 쓰지 않고 지우지도 않습니다(필요 없으면 직접 지우세요):" >&2
    sed 's/^/   /' <<< "$l" >&2
  fi
  l="$(ls -d "$DATA".restore-old.* "$DATA".restore-new.* 2>/dev/null)"
  [ -n "$l" ] || return 1
  echo "⚠ 앞선 restore 가 끊겨 남은 폴더가 있습니다 — 지우지 않습니다:" >&2
  sed 's/^/   /' <<< "$l" >&2
  echo "   .restore-old.* = 바꾸기 전의 자료 폴더 · .restore-new.* = 가져오던 사본(끝까지 복사됐는지 알 수 없음 — 쓰지 말고 restore 를 다시 하세요)" >&2
  if ! exists; then
    local old; old="$(ls -d "$DATA".restore-old.* 2>/dev/null | head -n 1)"
    if [ -n "$old" ]; then echo "   지금 자료 폴더가 없습니다 — 바꾸기 전 것으로 되돌리려면: mv \"$old\" \"$DATA\"" >&2
    else echo "   지금 자료 폴더가 없습니다 — 백업이 있으면 restore 를 다시 하고, 없으면 남은 폴더를 직접 치운 뒤 init 하세요" >&2; fi
  fi
  return 0
}
need_mine() {
  exists || die "자료 폴더가 없습니다: $DATA — 먼저 bash scripts/pg-local.sh init"
  mine || die "이 스크립트가 만든 자료 폴더가 아닙니다(표시 파일 $MARK 없음): $DATA — 건드리지 않고 멈춥니다"
}
tail_out() { [ -f "$1" ] && tail -n 15 "$1" | sed 's/^/   /' >&2; }

# 옆 이름으로 만들고 다 되면 자료 폴더 이름으로 바꾼다 — 자료 폴더 자리에 있는 것은 지우지 않는다. 실패 · 중단하면 이번에 만들던 옆 폴더만 치운다
do_init() {
  if warn_leftovers && ! exists && [ "${RESETTING:-0}" != 1 ]; then
    die "끊긴 restore 가 남긴 폴더가 있어 새로 만들지 않고 멈춥니다 — 위 안내대로 되돌리거나 남은 폴더를 치운 뒤 다시 하세요"
  fi
  exists && die "자료 폴더가 이미 있습니다: $DATA — 새로 만들려면 reset"
  mkdir -p "$(dirname "$DATA")" || die "폴더를 만들지 못했습니다: $(dirname "$DATA")"
  local new="$DATA.init-new.$$" nn
  [ ! -e "$new" ] || die "만들 자리가 이미 있습니다: $new"
  nn="$(native "$new")"
  # shellcheck disable=SC2064
  trap "rm -rf \"$new\"; exit 130" INT TERM HUP
  "$INITDB" -D "$nn" -U "$DBUSER" -A trust -E UTF8 --locale-provider=builtin --builtin-locale=C.UTF-8 --locale=C > "$OUTFILE" 2>&1 < /dev/null \
    || { tail_out "$OUTFILE"; rm -rf "$new"; die "자료 폴더를 만들지 못했습니다(initdb) — 만들던 폴더는 치웠습니다 (출력: $OUTFILE)"; }
  # psql 이 없는 묶음이라 서버를 띄우지 않고 단일 사용자 모드로 데이터베이스를 만든다
  echo "CREATE DATABASE $DBNAME TEMPLATE template0 ENCODING 'UTF8' LOCALE_PROVIDER builtin BUILTIN_LOCALE 'C.UTF-8'" \
    | "$POSTGRES" --single -D "$nn" postgres >> "$OUTFILE" 2>&1 \
    || { tail_out "$OUTFILE"; rm -rf "$new"; die "데이터베이스 $DBNAME 을 만들지 못했습니다 — 만들던 폴더는 치웠습니다"; }
  # 단일 사용자 모드는 SQL 이 실패해도 종료 0 이다 — 그 데이터베이스로 들어가 보아 정말 있는지 확인한다
  "$POSTGRES" --single -D "$nn" "$DBNAME" >> "$OUTFILE" 2>&1 < /dev/null \
    || { tail_out "$OUTFILE"; rm -rf "$new"; die "데이터베이스 $DBNAME 이 만들어지지 않았습니다 — 만들던 폴더는 치웠습니다 (출력: $OUTFILE)"; }
  echo "pg-local.sh 가 만든 개발용 자료 폴더 — reset · restore 가 이 표시를 보고 지운다" > "$new/$MARK" || { rm -rf "$new"; die "표시 파일을 쓰지 못했습니다"; }
  if [ -d "$DATA" ]; then rmdir "$DATA" 2>/dev/null || { rm -rf "$new"; die "자료 폴더 자리가 비어 있지 않습니다: $DATA — 건드리지 않고 멈춥니다"; }; fi   # 빈 폴더일 때만 치워진다
  mv "$new" "$DATA" || die "만든 폴더의 이름을 바꾸지 못했습니다 — 만든 것은 여기 있습니다: $new"
  trap - INT TERM HUP
  echo "✅ 자료 폴더를 만들었습니다: $DATA (데이터베이스 $DBNAME · 계정 $DBUSER)"
}

do_start() {
  [ "${RESETTING:-0}" = 1 ] || warn_leftovers || true
  exists || die "자료 폴더가 없습니다: $DATA — 먼저 bash scripts/pg-local.sh init"
  if running; then echo "이미 떠 있습니다 — 포트 $(port_now) · 자료 폴더 $DATA"; return 0; fi
  if foreign_pid; then
    mine || die "postmaster.pid 가 다른 자료 폴더의 것이고, 이 스크립트가 만든 자료 폴더도 아닙니다: $DATA — 건드리지 않고 멈춥니다"
    echo "다른 자료 폴더에서 복사돼 온 postmaster.pid 를 치웁니다 (그 서버는 건드리지 않습니다)"
    rm -f "$DATA/postmaster.pid" || die "postmaster.pid 를 치우지 못했습니다: $DATA"
  fi
  port_busy "$PORT" && die "포트 $PORT 를 이미 다른 프로그램이 쓰고 있습니다 — --port <번호> 로 바꾸세요"
  "$PGCTL" -D "$ND" -l "$(native "$LOGFILE")" -o "-p $PORT -c listen_addresses=127.0.0.1" -w start > "$OUTFILE" 2>&1 < /dev/null \
    || { tail_out "$LOGFILE"; die "띄우지 못했습니다 — 서버 로그: $LOGFILE"; }
  echo "✅ 떴습니다 — 127.0.0.1:$PORT · 자료 폴더 $DATA"
  [ "$PORT" = 5432 ] || echo "   서버를 띄울 때: BOARD_DB_URL=jdbc:postgresql://localhost:$PORT/$DBNAME"
}

do_stop() {
  exists || die "자료 폴더가 없습니다: $DATA"
  if foreign_pid; then echo "떠 있지 않습니다 — 자료 폴더 $DATA (postmaster.pid 는 다른 자료 폴더에서 복사돼 온 것이라 그 서버를 끄지 않습니다)"; return 0; fi
  if ! running; then echo "떠 있지 않습니다 — 자료 폴더 $DATA"; return 0; fi
  "$PGCTL" -D "$ND" -m fast -w stop > "$OUTFILE" 2>&1 < /dev/null || { tail_out "$LOGFILE"; die "끄지 못했습니다 — 서버 로그: $LOGFILE"; }
  echo "✅ 껐습니다 — 자료 폴더 $DATA"
}

do_status() {
  warn_leftovers || true
  exists || { echo "자료 폴더 없음: $DATA (init 전)"; return 0; }
  if running; then echo "떠 있음 — 포트 $(port_now) · 자료 폴더 $DATA"
  elif foreign_pid; then echo "꺼져 있음 — 자료 폴더 $DATA (postmaster.pid 는 다른 자료 폴더에서 복사돼 온 것 — start 가 치웁니다)"
  else echo "꺼져 있음 — 자료 폴더 $DATA"; fi
}

do_reset() {
  need_mine
  if [ "$YES" != 1 ]; then
    echo "지울 것: $DATA (개발 DB 의 자료 전부 · 되돌릴 수 없음)"
    running && echo "  지금 떠 있음(포트 $(port_now)) — 끄고 지운 뒤 같은 포트로 다시 띄웁니다"
    echo "지우려면: bash scripts/pg-local.sh reset --yes"
    exit 4
  fi
  local was=0 was_port=""
  if running; then was=1; was_port="$(port_now)"; do_stop; fi   # 끄면 pid 파일이 없어지므로 포트를 먼저 적어 둔다
  rm -rf "$DATA" || die "자료 폴더를 지우지 못했습니다: $DATA"
  RESETTING=1; do_init
  [ "$was" = 1 ] || return 0
  # 떠 있던 포트로 다시 띄운다 — --port 를 따로 주었으면 그 포트
  if [ -z "$PORT_OPT" ] && [[ "$was_port" =~ ^[0-9]+$ ]]; then PORT="$was_port"; fi
  do_start
}

do_backup() {
  need_mine
  running && die "서버가 켜져 있어 복사하지 않았습니다 — 켜진 채 복사한 사본은 쓸 수 없습니다. 먼저 bash scripts/pg-local.sh stop"
  local dest="${ARG:-$(dirname "$DATA")/pg-backup/$(date +%Y%m%d-%H%M%S)}"
  [ -e "$dest" ] && die "백업 폴더가 이미 있습니다: $dest — 다른 이름을 주세요"
  mkdir -p "$(dirname "$dest")" || die "폴더를 만들지 못했습니다: $(dirname "$dest")"
  local src dst; src="$(real "$DATA")"; dst="$(real_path "$dest")"
  [ -n "$src" ] && [ -n "$dst" ] || die "경로를 풀지 못했습니다: $dest"
  case "$dst/" in "$src/"*) die "백업 폴더가 자료 폴더 안입니다: $dest — 자료 폴더 밖의 자리를 주세요" ;; esac
  cp -a "$DATA" "$dest" || die "복사하지 못했습니다: $dest"
  rm -f "$dest/postmaster.pid"   # 사본이 원래 자료 폴더의 서버를 가리키지 않게
  echo "✅ 백업했습니다: $dest (올린 사진 폴더는 따로 복사하세요)"
}

do_restore() {
  [ -n "$ARG" ] || die "되살릴 백업 폴더를 주세요 — bash scripts/pg-local.sh restore <폴더>" 2
  [ -d "$ARG" ] && [ -f "$ARG/PG_VERSION" ] && [ -f "$ARG/$MARK" ] || die "이 스크립트의 백업 폴더가 아닙니다(PG_VERSION · $MARK 없음): $ARG"
  # 백업 폴더와 자료 폴더를 실제 경로로 풀어 견준다 — 같은 폴더를 주면 지금 자료를 지운 뒤 복사할 것이 없어진다
  local src dst; src="$(real "$ARG")"; dst="$(real_path "$DATA")"
  [ -n "$src" ] && [ -n "$dst" ] || die "경로를 풀지 못했습니다: $ARG · $DATA"
  if same_dir "$ARG" "$DATA" || [ "$src" = "$dst" ]; then die "백업 폴더와 자료 폴더가 같은 폴더입니다: $DATA — 바꾸지 않고 멈춥니다"; fi
  case "$src/" in "$dst/"*) die "백업 폴더가 자료 폴더 안에 있습니다: $ARG — 바꾸지 않고 멈춥니다(자료 폴더 밖으로 옮긴 뒤 다시)" ;; esac
  case "$dst/" in "$src/"*) die "자료 폴더가 백업 폴더 안에 있습니다: $DATA — 바꾸지 않고 멈춥니다" ;; esac
  running_in "$ARG" && die "백업 폴더가 켜져 있는 자료 폴더입니다: $ARG — 켜진 채 복사한 사본은 쓸 수 없습니다. 먼저 bash scripts/pg-local.sh stop --data \"$ARG\""
  if exists; then
    mine || die "이 스크립트가 만든 자료 폴더가 아닙니다(표시 파일 $MARK 없음): $DATA — 덮어쓰지 않고 멈춥니다"
    running && die "서버가 켜져 있습니다 — 먼저 bash scripts/pg-local.sh stop"
  fi
  if [ "$YES" != 1 ]; then
    if exists; then echo "덮어쓸 것: $DATA (지금 개발 DB 의 자료 전부 · 되돌릴 수 없음)"; else echo "만들 것: $DATA"; fi
    echo "가져올 백업: $ARG"
    echo "바꾸려면: bash scripts/pg-local.sh restore \"$ARG\" --yes"
    exit 4
  fi
  # 옆 임시 이름으로 먼저 복사하고, 다 된 뒤에 바꿔 끼운다 — 복사가 실패해도 지금 자료 폴더가 남는다
  local new="$DATA.restore-new.$$" old="$DATA.restore-old.$$"
  [ ! -e "$new" ] && [ ! -e "$old" ] || die "임시 폴더 이름이 이미 있습니다: $new · $old"
  mkdir -p "$(dirname "$DATA")" || die "폴더를 만들지 못했습니다: $(dirname "$DATA")"
  cp -a "$ARG" "$new" || { rm -rf "$new"; die "백업을 복사하지 못했습니다 — 지금 자료 폴더는 그대로입니다: $DATA"; }
  rm -f "$new/postmaster.pid"   # 백업에 딸려 온 pid 파일이 다른 서버를 가리키지 않게
  if [ -d "$DATA" ]; then mv "$DATA" "$old" || { rm -rf "$new"; die "지금 자료 폴더를 옮기지 못했습니다 — 그대로 두었습니다: $DATA"; }; fi
  if ! mv "$new" "$DATA"; then
    if [ -d "$old" ]; then mv "$old" "$DATA" || die "되살리지 못했고 옛 자료 폴더는 여기 있습니다: $old (가져온 사본: $new)"; fi
    rm -rf "$new"; die "되살리지 못했습니다 — 지금 자료 폴더는 그대로입니다: $DATA"
  fi
  if [ -d "$old" ]; then rm -rf "$old" || echo "⚠ 옛 자료 폴더를 지우지 못했습니다 — 직접 지우세요: $old" >&2; fi
  echo "✅ 되살렸습니다: $DATA ← $ARG"
}

case "$CMD" in
  init) do_init ;;
  start) do_start ;;
  stop) do_stop ;;
  status) do_status ;;
  reset) do_reset ;;
  backup) do_backup ;;
  restore) do_restore ;;
  *) die "알 수 없는 명령: $CMD — init · start · stop · status · reset · backup · restore (-h 로 쓰는 법)" 2 ;;
esac
