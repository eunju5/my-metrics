# -*- coding: utf-8 -*-
"""csv/ 의 CSV 12개로 SQLite DB(telco.db)를 처음부터 다시 만든다.

    python tools/build_telco_db.py                      # csv/ → telco.db
    python tools/build_telco_db.py --csv-dir 새폴더 --out telco.db

하는 일
  1. tools/telco_schema.sql 로 빈 DB를 만든다 (STRICT 테이블, CHECK, 외래 키, 인덱스).
  2. CSV를 부모 테이블부터 넣는다. 빈 칸은 NULL, true/false 는 1/0, 숫자 컬럼은 int/float 로 바꾼다.
     타입 · NOT NULL · CHECK · UNIQUE 를 어긴 행이 있으면 «파일:줄 번호»를 알려 주고 멈춘다.
  3. 외래 키는 넣는 동안 끄고, 다 넣은 뒤 PRAGMA foreign_key_check 로 테이블마다 어긴 행 수를 센다.
  4. 테이블마다 CSV 행 수 · DB 행 수 · 외래 키 위반 행 수를 표로 찍는다.

안전장치
  - 임시 파일(<out>.building)에 만들고, 행 수가 모두 같고 외래 키 위반이 0일 때만 <out> 을 교체한다.
    하나라도 어긋나면 기존 <out> 은 그대로 두고 종료 코드 1로 끝난다 (임시 파일은 지운다).
  - SQLite는 외래 키 검사를 연결마다 켜야 한다. DB를 고칠 때는 `PRAGMA foreign_keys = ON;` 을 먼저 실행한다.
  - STRICT 테이블이라 SQLite 3.37 이상에서만 열린다.
"""
import argparse
import csv
import os
import sqlite3
import sys

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCHEMA = os.path.join(HERE, "tools", "telco_schema.sql")

# 부모 → 자식 순서 (외래 키는 끄고 넣지만, 순서를 지켜 두면 읽기 쉽다)
TABLES = [
    "campaigns", "ad_spend", "agents", "experiments", "customers", "usage_monthly",
    "support_tickets", "csat_survey", "voc", "sessions", "funnel_events", "experiment_assignments",
]
CHUNK = 20000


class LoadError(Exception):
    pass


def convert(value, decl, where):
    """CSV 문자열 하나를 선언 타입에 맞게 바꾼다. 빈 칸은 NULL."""
    if value == "":
        return None
    try:
        if decl == "INTEGER":
            if value == "true":
                return 1
            if value == "false":
                return 0
            return int(value)
        if decl == "REAL":
            return float(value)
    except ValueError:
        raise LoadError(f"{where}: {decl} 로 바꿀 수 없는 값 {value!r}") from None
    return value


def read_csv(path, columns, types):
    """CSV를 읽어 테이블 컬럼 순서의 행 목록과 CSV 행 수를 돌려준다."""
    with open(path, encoding="utf-8-sig", newline="") as f:  # BOM이 붙어 와도 읽는다
        reader = csv.reader(f)
        header = next(reader)
        missing, extra = set(columns) - set(header), set(header) - set(columns)
        if missing or extra or len(header) != len(set(header)):
            raise LoadError(f"{path}: 헤더가 스키마와 다름 (없는 컬럼 {sorted(missing)}, 남는 컬럼 {sorted(extra)})")
        idx = [header.index(c) for c in columns]
        rows = []
        for line_no, row in enumerate(reader, start=2):
            if len(row) != len(header):
                raise LoadError(f"{path}:{line_no}: 필드 수 {len(row)}개 (헤더는 {len(header)}개)")
            rows.append([convert(row[i], types[c], f"{path}:{line_no} {c}") for i, c in zip(idx, columns)])
    return rows


def load_table(con, table, csv_dir):
    info = con.execute(f"PRAGMA table_info({table})").fetchall()
    columns = [r[1] for r in info]
    types = {r[1]: r[2] for r in info}
    path = os.path.join(csv_dir, table + ".csv")
    if not os.path.exists(path):
        raise LoadError(f"{path}: 파일이 없음")
    rows = read_csv(path, columns, types)
    sql = f"INSERT INTO {table} ({', '.join(columns)}) VALUES ({', '.join('?' * len(columns))})"
    for start in range(0, len(rows), CHUNK):
        chunk = rows[start:start + CHUNK]
        before = con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        try:
            con.executemany(sql, chunk)
        except sqlite3.Error as e:
            # executemany 는 실패한 행 직전까지 넣고 멈춘다 → 늘어난 행 수로 실패한 행을 찾는다
            done = con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0] - before
            line_no = start + done + 2  # +1 헤더, +1 줄 번호는 1부터
            raise LoadError(f"{path}:{line_no}: {e} — 값 {rows[start + done]}") from None
    return len(rows)


def build(csv_dir, out):
    tmp = out + ".building"
    if os.path.exists(tmp):
        os.remove(tmp)
    con = sqlite3.connect(tmp)
    try:
        con.execute("PRAGMA foreign_keys = OFF")  # 다 넣은 뒤 한꺼번에 검사해 위반 수를 센다
        with open(SCHEMA, encoding="utf-8") as f:
            con.executescript(f.read())
        csv_rows = {}
        for t in TABLES:
            csv_rows[t] = load_table(con, t, csv_dir)
        con.commit()

        db_rows = {t: con.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0] for t in TABLES}
        fk_bad = {t: set() for t in TABLES}
        fk_detail = {}
        for table, rowid, parent, fkid in con.execute("PRAGMA foreign_key_check"):
            fk_bad[table].add(rowid)
            fk_detail[(table, parent)] = fk_detail.get((table, parent), 0) + 1
        integrity = con.execute("PRAGMA integrity_check").fetchone()[0]
        con.execute("ANALYZE")
        con.commit()
    except BaseException:
        con.close()
        os.remove(tmp)
        raise
    con.close()

    # 표
    print(f"\nCSV: {os.path.relpath(csv_dir, HERE)}  →  DB: {os.path.relpath(out, HERE)}\n")
    print("| 테이블 | CSV 행 수 | DB 행 수 | 외래 키 위반 행 |")
    print("|---|---:|---:|---:|")
    for t in TABLES:
        print(f"| {t} | {csv_rows[t]:,} | {db_rows[t]:,} | {len(fk_bad[t]):,} |")
    total_csv, total_db = sum(csv_rows.values()), sum(db_rows.values())
    total_fk = sum(len(v) for v in fk_bad.values())
    print(f"| **합계** | **{total_csv:,}** | **{total_db:,}** | **{total_fk:,}** |")
    for (table, parent), n in sorted(fk_detail.items()):
        print(f"  - {table} → {parent}: {n:,}건이 상대 테이블에 없음")
    print(f"\nintegrity_check: {integrity}")

    ok = total_fk == 0 and integrity == "ok" and all(csv_rows[t] == db_rows[t] for t in TABLES)
    if not ok:
        os.remove(tmp)
        print(f"\n실패: 검사를 통과하지 못해 {os.path.basename(out)} 을 바꾸지 않았습니다.")
        return False
    os.replace(tmp, out)
    print(f"\n완료: {out} ({os.path.getsize(out) / 1024 / 1024:,.1f} MB)")
    return True


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description="csv/ 의 CSV로 telco.db 를 다시 만든다")
    p.add_argument("--csv-dir", default=os.path.join(HERE, "csv"))
    p.add_argument("--out", default=os.path.join(HERE, "telco.db"))
    a = p.parse_args()
    if sqlite3.sqlite_version_info < (3, 37):
        sys.exit(f"SQLite {sqlite3.sqlite_version} 은 STRICT 테이블을 지원하지 않습니다 (3.37 이상 필요)")
    try:
        ok = build(os.path.abspath(a.csv_dir), os.path.abspath(a.out))
    except LoadError as e:
        print(f"\n실패: {e}\n기존 DB 파일은 바꾸지 않았습니다.")
        sys.exit(1)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
