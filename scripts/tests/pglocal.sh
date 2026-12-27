# 시험 묶음 pglocal — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh pglocal 로
# shellcheck shell=bash
# 묶음순서: 56
# 설명: pg-local.sh — 지우기 · 덮어쓰기 안전장치(미리보기 4 → --yes · 표시 없는 폴더는 멈춤 · 켜진 채 backup · restore 멈춤) · 영문이 아닌 실행 파일 경로 · 실행 파일 없음 (가짜 initdb · pg_ctl)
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
FAKE
  cat > "$FK/bin/postgres" <<'FAKE'
#!/bin/sh
echo "postgres $*" >> "$FAKE_PG_CALLS"; cat > /dev/null
FAKE
  cat > "$FK/bin/pg_ctl" <<'FAKE'
#!/bin/sh
echo "pg_ctl $*" >> "$FAKE_PG_CALLS"
act="" d=""
while [ $# -gt 0 ]; do case "$1" in -D) d="$2"; shift ;; -l|-o|-m) shift ;; -w) ;; *) act="$1" ;; esac; shift; done
case "$act" in
  status) [ -f "$d/postmaster.pid" ] || exit 3 ;;
  start) printf '1\n%s\n0\n5999\n' "$d" > "$d/postmaster.pid" ;;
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
  # 실행 파일 — 영문이 아닌 경로 · 없음
  local H="$W/한글 경로/pgsql"; mkdir -p "$H"; cp -r "$FK/bin" "$H/"; : > "$FAKE_PG_CALLS"
  BOARD_PG_HOME="$H" check "실행 파일 경로에 한글 — 띄우기 전에 알리고 멈춤" 1 "영문 · 숫자가 아닌 글자" "" -- bash "$c" init --data "$W/pg-data3"
  [ ! -s "$FAKE_PG_CALLS" ] && [ ! -e "$W/pg-data3" ] && ok "한글 경로면 initdb 를 부르지 않음" || bad "한글 경로인데 실행 파일을 부름"
  BOARD_PG_HOME="$W/없는폴더" check "실행 파일 없음 — 이유를 알리고 멈춤" 1 "실행 파일이 없습니다" "" -- bash "$c" start --data "$D"
  check "알 수 없는 명령 → 종료 2" 2 "알 수 없는 명령" "" -- bash "$c" wipe --data "$D"
  unset FAKE_PG_CALLS BOARD_PG_HOME
}
bundle_pglocal() { t_pglocal; }
