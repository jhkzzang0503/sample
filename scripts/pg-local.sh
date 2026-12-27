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
running() { [ -f "$DATA/postmaster.pid" ] && "$PGCTL" -D "$ND" status > /dev/null 2>&1 < /dev/null; }
port_now() { sed -n '4p' "$DATA/postmaster.pid" 2>/dev/null; }
port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
need_mine() {
  exists || die "자료 폴더가 없습니다: $DATA — 먼저 bash scripts/pg-local.sh init"
  mine || die "이 스크립트가 만든 자료 폴더가 아닙니다(표시 파일 $MARK 없음): $DATA — 건드리지 않고 멈춥니다"
}
tail_out() { [ -f "$1" ] && tail -n 15 "$1" | sed 's/^/   /' >&2; }

do_init() {
  exists && die "자료 폴더가 이미 있습니다: $DATA — 새로 만들려면 reset"
  mkdir -p "$(dirname "$DATA")" || die "폴더를 만들지 못했습니다: $(dirname "$DATA")"
  "$INITDB" -D "$ND" -U "$DBUSER" -A trust -E UTF8 --locale-provider=builtin --builtin-locale=C.UTF-8 --locale=C > "$OUTFILE" 2>&1 < /dev/null \
    || { echo "   (출력: $OUTFILE)" >&2; die "자료 폴더를 만들지 못했습니다(initdb)"; }
  # psql 이 없는 묶음이라 서버를 띄우지 않고 단일 사용자 모드로 데이터베이스를 만든다
  echo "CREATE DATABASE $DBNAME TEMPLATE template0 ENCODING 'UTF8' LOCALE_PROVIDER builtin BUILTIN_LOCALE 'C.UTF-8'" \
    | "$POSTGRES" --single -D "$ND" postgres >> "$OUTFILE" 2>&1 \
    || { tail_out "$OUTFILE"; die "데이터베이스 $DBNAME 을 만들지 못했습니다"; }
  echo "pg-local.sh 가 만든 개발용 자료 폴더 — reset · restore 가 이 표시를 보고 지운다" > "$DATA/$MARK" || die "표시 파일을 쓰지 못했습니다"
  echo "✅ 자료 폴더를 만들었습니다: $DATA (데이터베이스 $DBNAME · 계정 $DBUSER)"
}

do_start() {
  exists || die "자료 폴더가 없습니다: $DATA — 먼저 bash scripts/pg-local.sh init"
  if running; then echo "이미 떠 있습니다 — 포트 $(port_now) · 자료 폴더 $DATA"; return 0; fi
  port_busy "$PORT" && die "포트 $PORT 를 이미 다른 프로그램이 쓰고 있습니다 — --port <번호> 로 바꾸세요"
  "$PGCTL" -D "$ND" -l "$(native "$LOGFILE")" -o "-p $PORT -c listen_addresses=127.0.0.1" -w start > "$OUTFILE" 2>&1 < /dev/null \
    || { tail_out "$LOGFILE"; die "띄우지 못했습니다 — 서버 로그: $LOGFILE"; }
  echo "✅ 떴습니다 — 127.0.0.1:$PORT · 자료 폴더 $DATA"
  [ "$PORT" = 5432 ] || echo "   서버를 띄울 때: BOARD_DB_URL=jdbc:postgresql://localhost:$PORT/$DBNAME"
}

do_stop() {
  exists || die "자료 폴더가 없습니다: $DATA"
  if ! running; then echo "떠 있지 않습니다 — 자료 폴더 $DATA"; return 0; fi
  "$PGCTL" -D "$ND" -m fast -w stop > "$OUTFILE" 2>&1 < /dev/null || { tail_out "$LOGFILE"; die "끄지 못했습니다 — 서버 로그: $LOGFILE"; }
  echo "✅ 껐습니다 — 자료 폴더 $DATA"
}

do_status() {
  exists || { echo "자료 폴더 없음: $DATA (init 전)"; return 0; }
  if running; then echo "떠 있음 — 포트 $(port_now) · 자료 폴더 $DATA"; else echo "꺼져 있음 — 자료 폴더 $DATA"; fi
}

do_reset() {
  need_mine
  if [ "$YES" != 1 ]; then
    echo "지울 것: $DATA (개발 DB 의 자료 전부 · 되돌릴 수 없음)"
    running && echo "  지금 떠 있음 — 끄고 지운 뒤 다시 띄웁니다"
    echo "지우려면: bash scripts/pg-local.sh reset --yes"
    exit 4
  fi
  local was=0
  if running; then was=1; do_stop; fi
  rm -rf "$DATA" || die "자료 폴더를 지우지 못했습니다: $DATA"
  do_init
  [ "$was" = 0 ] || do_start
}

do_backup() {
  need_mine
  running && die "서버가 켜져 있어 복사하지 않았습니다 — 켜진 채 복사한 사본은 쓸 수 없습니다. 먼저 bash scripts/pg-local.sh stop"
  local dest="${ARG:-$(dirname "$DATA")/pg-backup/$(date +%Y%m%d-%H%M%S)}"
  [ -e "$dest" ] && die "백업 폴더가 이미 있습니다: $dest — 다른 이름을 주세요"
  mkdir -p "$(dirname "$dest")" && cp -a "$DATA" "$dest" || die "복사하지 못했습니다: $dest"
  echo "✅ 백업했습니다: $dest (올린 사진 폴더는 따로 복사하세요)"
}

do_restore() {
  [ -n "$ARG" ] || die "되살릴 백업 폴더를 주세요 — bash scripts/pg-local.sh restore <폴더>" 2
  [ -f "$ARG/PG_VERSION" ] && [ -f "$ARG/$MARK" ] || die "이 스크립트의 백업 폴더가 아닙니다(PG_VERSION · $MARK 없음): $ARG"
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
  if exists; then rm -rf "$DATA" || die "자료 폴더를 지우지 못했습니다: $DATA"; fi
  mkdir -p "$(dirname "$DATA")" && cp -a "$ARG" "$DATA" || die "되살리지 못했습니다: $DATA"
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
