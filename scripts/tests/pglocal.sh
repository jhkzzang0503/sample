# 시험 묶음 pglocal — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh pglocal 로
# shellcheck shell=bash
# 묶음순서: 93
# 설명: pg-local.sh — 지우기 · 덮어쓰기 안전장치(미리보기 4 → --yes · 표시 없는 폴더는 멈춤 · 켜진 채 backup · restore 멈춤 · 같은 폴더 · 켜진 원본 · 복사돼 온 pid) · 끊긴 init(옆 이름으로 만듦 · 남의 폴더 안 지움) · 한글 경로의 pid 파일(CP949) · 남은 restore 폴더 안내 · reset 포트 · 영문이 아닌 실행 파일 경로 · 실행 파일 없음 (가짜 initdb · pg_ctl)
# ============================================================ pglocal
t_pglocal() {
  echo "[pglocal] 개발 PC 용 PostgreSQL — 지우고 덮어쓰는 명령의 안전장치 (가짜 initdb · pg_ctl · postgres)"
  local R="$W/pg-repo" FK="$W/fakepg" D="$W/pg-data" BK="$W/pg-bk"
  mkdir -p "$R/scripts" "$FK/bin" || { bad "시험 폴더 준비 실패"; return; }
  git -C "$R" init -q || { bad "시험 레포 준비 실패"; return; }
  cp "$HERE/pg-local.sh" "$R/scripts/"
  # 가짜 실행 파일 — initdb 는 -D 폴더에 PG_VERSION 을 만들고, pg_ctl 은 postmaster.pid 로 켜짐 · 꺼짐을 흉내 낸다. 부른 것은 calls 에 남긴다
  cat > "$FK/bin/initdb" <<'FAKE'
#!/bin/sh
echo "initdb $*" >> "$FAKE_PG_CALLS"
while [ $# -gt 0 ]; do [ "$1" = -D ] && { d="$2"; }; shift; done
mkdir -p "$d" && echo 17 > "$d/PG_VERSION"
[ -z "$FAKE_INITDB_FAIL" ] || exit 1
FAKE
  cat > "$FK/bin/postgres" <<'FAKE'
#!/bin/sh
echo "postgres $*" >> "$FAKE_PG_CALLS"
d="" db=""
while [ $# -gt 0 ]; do case "$1" in -D) d="$2"; shift ;; --single) ;; *) db="$1" ;; esac; shift; done
sql="$(cat)"
# 실제와 같이 SQL 이 실패해도 종료 0 — 만든 데이터베이스는 파일로 흉내 내고, 없는 데이터베이스로 들어가면 종료 1
case "$sql" in *"CREATE DATABASE"*) [ -n "$FAKE_PG_NO_DB" ] || : > "$d/fake-db-board" ;; esac
[ "$db" = postgres ] || [ -f "$d/fake-db-$db" ] || exit 1
FAKE
  cat > "$FK/bin/pg_ctl" <<'FAKE'
#!/bin/sh
echo "pg_ctl $*" >> "$FAKE_PG_CALLS"
act="" d="" port=5432
while [ $# -gt 0 ]; do case "$1" in -D) d="$2"; shift ;; -o) port="$(echo "$2" | sed -n 's/^-p \([0-9]*\).*/\1/p')"; shift ;; -l|-m) shift ;; -w) ;; *) act="$1" ;; esac; shift; done
case "$act" in
  status) [ -f "$d/postmaster.pid" ] || exit 3 ;;
  start) # 실제 Windows 판은 자료 폴더의 한글을 CP949 로 적는다 — FAKE_PID_CP949 면 그렇게, FAKE_PID_DIR 이 있으면 그 글자를 적는다
    line="${FAKE_PID_DIR:-$d}"
    { printf '1\n'; if [ -n "$FAKE_PID_CP949" ]; then printf '%s\n' "$line" | iconv -f UTF-8 -t CP949; else printf '%s\n' "$line"; fi; printf '0\n%s\n' "$port"; } > "$d/postmaster.pid" ;;
  stop) rm -f "$d/postmaster.pid" ;;
esac
FAKE
  chmod +x "$FK/bin/initdb" "$FK/bin/postgres" "$FK/bin/pg_ctl"
  export FAKE_PG_CALLS="$W/pg-calls" BOARD_PG_HOME="$FK"; : > "$FAKE_PG_CALLS"
  local c="$R/scripts/pg-local.sh"
  check "init — 자료 폴더와 표시 파일을 만듦" 0 "자료 폴더를 만들었습니다" "" -- bash "$c" init --data "$D"
  [ -f "$D/.pg-local" ] && ok "init 뒤 표시 파일(.pg-local)이 있음" || bad "표시 파일이 없음"
  echo keep > "$D/내자료"
  # reset — 미리보기 → --yes
  check "reset — --yes 없이는 지우지 않고 종료 4" 4 "지울 것" "" -- bash "$c" reset --data "$D"
  [ -f "$D/내자료" ] && ok "reset 미리보기 뒤 자료가 그대로" || bad "미리보기인데 자료가 지워짐"
  # 켜진 채 backup · restore 는 멈춘다
  check "start (가짜)" 0 "떴습니다" "" -- bash "$c" start --data "$D" --port 5999
  check "backup — 켜져 있으면 복사하지 않고 알림" 1 "켜져 있어 복사하지 않았습니다" "" -- bash "$c" backup "$BK" --data "$D"
  [ ! -e "$BK" ] && ok "켜진 채 backup 은 사본을 만들지 않음" || bad "켜진 채 사본이 만들어짐"
  check "stop — 이 자료 폴더로 끔" 0 "껐습니다" "" -- bash "$c" stop --data "$D"
  check "backup — 꺼져 있으면 복사" 0 "백업했습니다" "" -- bash "$c" backup "$BK" --data "$D"
  [ -f "$BK/내자료" ] && [ -f "$BK/.pg-local" ] && ok "백업에 자료와 표시 파일이 있음" || bad "백업 내용이 모자람"
  check "backup — 같은 이름의 백업 폴더가 있으면 덮어쓰지 않음" 1 "이미 있습니다" "" -- bash "$c" backup "$BK" --data "$D"
  check "reset --yes — 지우고 새로 만듦" 0 "자료 폴더를 만들었습니다" "" -- bash "$c" reset --yes --data "$D"
  [ ! -e "$D/내자료" ] && [ -f "$D/.pg-local" ] && ok "reset 뒤 옛 자료는 없고 새 자료 폴더" || bad "reset 결과가 다름"
  # restore — 미리보기 → --yes
  check "restore — --yes 없이는 덮어쓰지 않고 종료 4" 4 "덮어쓸 것" "" -- bash "$c" restore "$BK" --data "$D"
  [ ! -e "$D/내자료" ] && ok "restore 미리보기 뒤 자료 폴더가 그대로" || bad "미리보기인데 덮어씀"
  check "start (가짜)" 0 "떴습니다" "" -- bash "$c" start --data "$D" --port 5999
  check "restore --yes — 켜져 있으면 멈춤" 1 "켜져 있습니다" "" -- bash "$c" restore "$BK" --yes --data "$D"
  check "stop" 0 "껐습니다" "" -- bash "$c" stop --data "$D"
  check "restore --yes — 백업으로 바꿈" 0 "되살렸습니다" "" -- bash "$c" restore "$BK" --yes --data "$D"
  [ -f "$D/내자료" ] && ok "restore 뒤 백업의 자료가 돌아옴" || bad "되살린 자료가 없음"
  # 이 스크립트가 만들지 않은 폴더는 지우거나 덮어쓰지 않는다
  local O="$W/남의폴더"; mkdir -p "$O"; echo 17 > "$O/PG_VERSION"; echo x > "$O/중요"
  check "reset --yes — 표시 없는 폴더는 지우지 않고 멈춤" 1 "만든 자료 폴더가 아닙니다" "" -- bash "$c" reset --yes --data "$O"
  check "restore --yes — 표시 없는 폴더는 덮어쓰지 않고 멈춤" 1 "만든 자료 폴더가 아닙니다" "" -- bash "$c" restore "$BK" --yes --data "$O"
  check "backup — 표시 없는 폴더는 다루지 않음" 1 "만든 자료 폴더가 아닙니다" "" -- bash "$c" backup "$W/pg-bk2" --data "$O"
  [ -f "$O/중요" ] && ok "표시 없는 폴더의 파일이 그대로" || bad "표시 없는 폴더가 바뀜"
  check "restore — 백업 폴더가 아니면 멈춤(자료 폴더는 그대로)" 1 "백업 폴더가 아닙니다" "" -- bash "$c" restore "$O" --yes --data "$D"
  [ -f "$D/내자료" ] && ok "잘못된 백업을 줘도 자료 폴더가 그대로" || bad "자료 폴더가 바뀜"
  # restore — 같은 폴더 · 한쪽이 다른 쪽 안 (실제 경로로 풀어 견준다 · 고치기 전에는 지금 자료가 통째로 사라졌다)
  check "restore --yes — 백업 폴더가 지금 자료 폴더면 멈춤" 1 "같은 폴더" "" -- bash "$c" restore "$D" --yes --data "$D"
  [ -f "$D/내자료" ] && [ -f "$D/.pg-local" ] && ok "같은 폴더를 줘도 자료가 그대로" || bad "같은 폴더를 주자 자료가 사라짐"
  ln -s "$D" "$W/pg-link" 2>/dev/null
  if [ -L "$W/pg-link" ]; then
    check "restore --yes — 다른 이름(링크)으로 준 같은 폴더도 멈춤" 1 "같은 폴더" "" -- bash "$c" restore "$W/pg-link" --yes --data "$D"
    [ -f "$D/내자료" ] && ok "링크로 줘도 자료가 그대로" || bad "링크로 주자 자료가 사라짐"
  fi
  cp -a "$BK" "$D/안쪽백업"
  check "restore --yes — 백업 폴더가 자료 폴더 안이면 멈춤" 1 "자료 폴더 안에 있습니다" "" -- bash "$c" restore "$D/안쪽백업" --yes --data "$D"
  [ -f "$D/내자료" ] && ok "안쪽 백업을 줘도 자료가 그대로" || bad "안쪽 백업을 주자 자료가 사라짐"
  rm -rf "$D/안쪽백업"
  check "restore --yes — 자료 폴더가 백업 폴더 안이면 멈춤" 1 "백업 폴더 안에 있습니다" "" -- bash "$c" restore "$BK" --yes --data "$BK/sub/pg"
  check "backup — 백업 자리가 자료 폴더 안이면 멈춤" 1 "자료 폴더 안입니다" "" -- bash "$c" backup "$D/in-bk" --data "$D"
  [ ! -e "$D/in-bk" ] && ok "자료 폴더 안에 사본을 만들지 않음" || bad "자료 폴더 안에 사본이 생김"
  # restore — 복사가 실패해도 지금 자료가 남는다 (가짜 cp 가 실패)
  mkdir -p "$W/badbin"; printf '#!/bin/sh\nexit 1\n' > "$W/badbin/cp"; chmod +x "$W/badbin/cp"
  PATH="$W/badbin:$PATH" check "restore --yes — 복사가 실패하면 지금 자료 폴더는 그대로" 1 "지금 자료 폴더는 그대로" "" -- bash "$c" restore "$BK" --yes --data "$D"
  [ -f "$D/내자료" ] && [ -z "$(ls -d "$D".restore-* 2>/dev/null)" ] && ok "복사 실패 뒤 자료가 남고 임시 폴더가 없음" || bad "복사 실패 뒤 자료가 없거나 임시 폴더가 남음"
  # 켜져 있는 폴더를 원본으로 · 복사돼 온 postmaster.pid
  local S="$W/pg-src"
  check "init (원본용)" 0 "자료 폴더를 만들었습니다" "" -- bash "$c" init --data "$S"
  check "start (원본 · 가짜)" 0 "떴습니다" "" -- bash "$c" start --data "$S" --port 6001
  check "restore --yes — 원본이 켜져 있는 자료 폴더면 멈춤" 1 "켜져 있는 자료 폴더" "" -- bash "$c" restore "$S" --yes --data "$D"
  [ -f "$D/내자료" ] && ok "켜진 원본을 줘도 자료가 그대로" || bad "켜진 원본으로 덮어씀"
  local CP="$W/pg-copied"; cp -a "$S" "$CP"; : > "$FAKE_PG_CALLS"   # 켜진 폴더를 통째로 복사한 사본 — pid 파일이 원본을 가리킨다
  check "stop — 복사돼 온 pid 파일로는 끄지 않음" 0 "그 서버를 끄지 않습니다" "" -- bash "$c" stop --data "$CP"
  grep -q " stop" "$FAKE_PG_CALLS" && bad "복사돼 온 pid 파일로 pg_ctl stop 을 부름" || ok "pg_ctl stop 을 부르지 않음"
  [ -f "$S/postmaster.pid" ] && ok "원본 서버는 그대로 떠 있음" || bad "원본 서버가 꺼짐"
  check "status — 복사돼 온 pid 파일이면 꺼져 있음으로" 0 "꺼져 있음" "떠 있음" -- bash "$c" status --data "$CP"
  check "restore --yes — pid 파일이 딸린 꺼진 사본은 받되 pid 파일을 뺌" 0 "되살렸습니다" "" -- bash "$c" restore "$CP" --yes --data "$W/pg-from-copy"
  [ -f "$W/pg-from-copy/PG_VERSION" ] && [ ! -e "$W/pg-from-copy/postmaster.pid" ] && ok "되살린 폴더에 postmaster.pid 가 없음" || bad "되살린 폴더에 postmaster.pid 가 남음"
  check "start — 복사돼 온 pid 파일을 치우고 띄움" 0 "복사돼 온 postmaster.pid 를 치웁니다" "" -- bash "$c" start --data "$CP" --port 6002
  check "stop — 자기 pid 파일이면 끔" 0 "껐습니다" "" -- bash "$c" stop --data "$CP"
  check "stop (원본)" 0 "껐습니다" "" -- bash "$c" stop --data "$S"
  # reset — 떠 있던 포트로 다시 띄운다
  check "start (6001)" 0 "127.0.0.1:6001" "" -- bash "$c" start --data "$S" --port 6001
  check "reset --yes — 떠 있던 포트(6001)로 다시 띄움" 0 "127.0.0.1:6001" "" -- bash "$c" reset --yes --data "$S"
  check "status — reset 뒤에도 6001" 0 "포트 6001" "" -- bash "$c" status --data "$S"
  check "reset --yes --port — 포트를 주면 그 포트" 0 "127.0.0.1:6003" "" -- bash "$c" reset --yes --data "$S" --port 6003
  check "stop" 0 "껐습니다" "" -- bash "$c" stop --data "$S"
  # init — 실패 · 중단되면 만들던 폴더를 치운다 (남으면 init 도 reset 도 못 한다)
  local I="$W/pg-init"
  FAKE_INITDB_FAIL=1 check "init — initdb 가 실패하면 만들던 폴더를 치움" 1 "만들던 폴더는 치웠습니다" "" -- bash "$c" init --data "$I"
  [ ! -e "$I" ] && [ -z "$(ls -d "$I".init-new.* 2>/dev/null)" ] && ok "실패한 init 뒤 폴더가 없음" || bad "실패한 init 이 폴더를 남김"
  FAKE_PG_NO_DB=1 check "init — 데이터베이스가 안 만들어졌으면(SQL 실패 · 종료 0) 실패로 끝냄" 1 "만들어지지 않았습니다" "" -- bash "$c" init --data "$I"
  [ ! -e "$I" ] && ok "데이터베이스 없는 폴더를 남기지 않음" || bad "데이터베이스 없는 폴더가 남음"
  check "init — 실패 뒤 다시 하면 됨" 0 "자료 폴더를 만들었습니다" "" -- bash "$c" init --data "$I"
  # init 은 옆 이름으로 만들고 이름을 바꾼다 — 자료 폴더 자리에 있는 남의 폴더는 무엇이 남아 있어도 지우지 않는다
  local K="$W/pg-other"; mkdir -p "$K"; echo x > "$K/남의것"; : > "$K.init"; mkdir -p "$K.init-new.999"   # 옛 표시 · 끊긴 init 이 남긴 옆 폴더
  check "init — 표시 없는 폴더가 있으면(옆에 무엇이 남아 있어도) 지우지 않고 멈춤" 1 "이미 있습니다" "" -- bash "$c" init --data "$K"
  [ -f "$K/남의것" ] && ok "남의 폴더가 그대로" || bad "init 이 표시 없는 폴더를 지움"
  [ -d "$K.init-new.999" ] && ok "끊긴 init 이 남긴 옆 폴더를 지우지 않음" || bad "남은 옆 폴더를 지움"
  check "status — 끊긴 init 이 남긴 옆 폴더를 알림" 0 "init-new.999" "" -- bash "$c" status --data "$K"
  FAKE_INITDB_FAIL=1 check "init — 실패해도 자료 폴더 자리에 아무것도 남기지 않음" 1 "만들던 폴더는 치웠습니다" "" -- bash "$c" init --data "$W/pg-clean"
  [ ! -e "$W/pg-clean" ] && [ -z "$(ls -d "$W"/pg-clean.init-new.* 2>/dev/null)" ] && ok "실패한 init 뒤 옆 폴더도 없음" || bad "실패한 init 이 폴더를 남김"
  mkdir -p "$W/pg-empty"
  check "init — 빈 폴더 자리에는 만듦" 0 "자료 폴더를 만들었습니다" "" -- bash "$c" init --data "$W/pg-empty"
  # 한글 · 공백 경로 — pid 파일에 CP949 로 적혀도 자기 서버로 본다 (고치기 전에는 「꺼져 있음」 → stop 안 됨 · 켜진 채 backup · start 가 pid 파일을 지움)
  if command -v iconv >/dev/null 2>&1; then
    local HD="$W/한글 자료/pg"; mkdir -p "$W/한글 자료"
    check "init (한글 · 공백 경로)" 0 "자료 폴더를 만들었습니다" "" -- bash "$c" init --data "$HD"
    FAKE_PID_CP949=1 check "start (한글 경로 · pid 파일은 CP949)" 0 "127.0.0.1:6010" "" -- bash "$c" start --data "$HD" --port 6010
    check "status — CP949 로 적힌 자기 pid 파일이면 떠 있음" 0 "떠 있음 — 포트 6010" "" -- bash "$c" status --data "$HD"
    check "backup — 한글 경로에서도 켜져 있으면 복사하지 않음" 1 "켜져 있어 복사하지 않았습니다" "" -- bash "$c" backup "$W/한글-bk" --data "$HD"
    : > "$FAKE_PG_CALLS"
    check "start 한 번 더 — 이미 떠 있음(pid 파일을 지우지 않음)" 0 "이미 떠 있습니다" "치웁니다" -- bash "$c" start --data "$HD" --port 6010
    [ -f "$HD/postmaster.pid" ] && ! grep -q " start" "$FAKE_PG_CALLS" && ok "켜진 서버의 pid 파일이 그대로 · 다시 띄우지 않음" || bad "켜진 서버의 pid 파일을 지우거나 다시 띄움"
    FAKE_PID_CP949=1 check "reset --yes — 한글 경로에서도 끄고 같은 포트로" 0 "127.0.0.1:6010" "" -- bash "$c" reset --yes --data "$HD"
    : > "$FAKE_PG_CALLS"
    check "stop — 한글 경로의 자기 서버를 끔" 0 "껐습니다" "" -- bash "$c" stop --data "$HD"
    grep -q " stop" "$FAKE_PG_CALLS" && ok "pg_ctl stop 을 부름" || bad "pg_ctl stop 을 부르지 않음"
    # CP949 로 적힌 남의 폴더(실제로 있는 다른 폴더)는 남의 pid
    FAKE_PID_CP949=1 check "start (한글 원본)" 0 "떴습니다" "" -- bash "$c" start --data "$HD" --port 6010
    cp -a "$HD" "$W/한글 자료/사본"; : > "$FAKE_PG_CALLS"
    check "stop — CP949 로 적힌 다른 폴더의 pid 파일로는 끄지 않음" 0 "그 서버를 끄지 않습니다" "" -- bash "$c" stop --data "$W/한글 자료/사본"
    grep -q " stop" "$FAKE_PG_CALLS" && bad "남의 pid 파일로 pg_ctl stop 을 부름" || ok "pg_ctl stop 을 부르지 않음"
    check "stop (한글 원본)" 0 "껐습니다" "" -- bash "$c" stop --data "$HD"
  else skip 12; fi
  # 적힌 경로를 풀 수 없으면(없는 폴더 · 깨진 글자) 남의 것이라 단정하지 않고 pg_ctl status 를 따른다
  local U="$W/pg-unknown"
  check "init (풀 수 없는 pid 용)" 0 "자료 폴더를 만들었습니다" "" -- bash "$c" init --data "$U"
  FAKE_PID_DIR="/없는/폴더" check "start (pid 파일에 풀 수 없는 경로)" 0 "떴습니다" "" -- bash "$c" start --data "$U" --port 6011
  check "status — 풀 수 없는 경로면 pg_ctl status 를 따라 떠 있음" 0 "떠 있음" "" -- bash "$c" status --data "$U"
  check "backup — 풀 수 없는 경로여도 켜져 있으면 복사하지 않음" 1 "켜져 있어 복사하지 않았습니다" "" -- bash "$c" backup "$W/pg-unknown-bk" --data "$U"
  check "stop — 풀 수 없는 경로여도 끔" 0 "껐습니다" "" -- bash "$c" stop --data "$U"
  # 다른 표기의 같은 폴더(링크) — 글자가 아니라 실제 폴더로 견준다
  ln -s "$U" "$W/pg-unknown-link" 2>/dev/null
  if [ -L "$W/pg-unknown-link" ]; then
    check "start (링크로 준 자료 폴더)" 0 "떴습니다" "" -- bash "$c" start --data "$W/pg-unknown-link" --port 6012
    check "status — 다른 표기의 같은 폴더도 떠 있음" 0 "떠 있음 — 포트 6012" "" -- bash "$c" status --data "$U"
    check "stop — 다른 표기로도 끔" 0 "껐습니다" "" -- bash "$c" stop --data "$U"
  fi
  # 끊긴 restore 가 남긴 옆 폴더 — 자료 폴더가 없으면 경로와 되돌리는 법을 알리고 init 은 만들지 않는다
  local Z="$W/pg-cut"; mkdir -p "$Z.restore-old.77" "$Z.restore-new.77"; echo 17 > "$Z.restore-old.77/PG_VERSION"
  check "status — 남은 restore 폴더와 되돌리는 법을 알림" 0 "되돌리려면: mv" "" -- bash "$c" status --data "$Z"
  check "init — 남은 restore 폴더가 있으면 만들지 않고 멈춤" 1 "새로 만들지 않고 멈춥니다" "" -- bash "$c" init --data "$Z"
  [ ! -e "$Z" ] && [ -d "$Z.restore-old.77" ] && [ -d "$Z.restore-new.77" ] && ok "자료 폴더를 만들지 않고 남은 폴더도 그대로" || bad "남은 restore 폴더가 있는데 만들거나 지움"
  check "start — 남은 restore 폴더를 알리고 멈춤" 1 "restore-old.77" "" -- bash "$c" start --data "$Z"
  mkdir -p "$S.restore-new.88"
  check "status — 자료 폴더가 있어도 복사 중 끊겨 남은 사본을 알림" 0 "restore-new.88" "" -- bash "$c" status --data "$S"
  check "reset --yes — 남은 사본이 있어도 지운 뒤 새로 만듦(자료 폴더 없이 끝나지 않음)" 0 "자료 폴더를 만들었습니다" "" -- bash "$c" reset --yes --data "$S"
  # 실행 파일 — 영문이 아닌 경로 · 없음
  local H="$W/한글 경로/pgsql"; mkdir -p "$H"; cp -r "$FK/bin" "$H/"; : > "$FAKE_PG_CALLS"
  BOARD_PG_HOME="$H" check "실행 파일 경로에 한글 — 띄우기 전에 알리고 멈춤" 1 "영문 · 숫자가 아닌 글자" "" -- bash "$c" init --data "$W/pg-data3"
  [ ! -s "$FAKE_PG_CALLS" ] && [ ! -e "$W/pg-data3" ] && ok "한글 경로면 initdb 를 부르지 않음" || bad "한글 경로인데 실행 파일을 부름"
  BOARD_PG_HOME="$W/없는폴더" check "실행 파일 없음 — 이유를 알리고 멈춤" 1 "실행 파일이 없습니다" "" -- bash "$c" start --data "$D"
  check "알 수 없는 명령 → 종료 2" 2 "알 수 없는 명령" "" -- bash "$c" wipe --data "$D"
  unset FAKE_PG_CALLS BOARD_PG_HOME
}
bundle_pglocal() { t_pglocal; }
