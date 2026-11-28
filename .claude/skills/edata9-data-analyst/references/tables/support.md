# 상담 · VOC 테이블

고객 문의, 상담 후 만족도 설문, 상담원, VOC.

## support_tickets
**한 행**: 문의 1건 (32,789행) · **기본키**: `ticket_id`

| 컬럼 | 형식 | 설명 | 주의 |
|---|---|---|---|
| customer_id · agent_id | VARCHAR | 고객 · 응대 상담원 | 모두 매칭 |
| created_date | DATE | 접수일 (2025년) | 상담 만족도의 월 기준 |
| contact_channel | VARCHAR | 앱 · 이메일 · 전화 · 챗봇 | |
| ticket_category | VARCHAR | 가입변경 · 기타 · 요금 · 품질 · 해지 | |
| duration_min · resolution_hours | | 상담 시간 · 해결 시간 | |
| status | VARCHAR | 완료 · 진행중 · 보류 | 진행중 · 보류 문의에도 설문이 있다 |
| is_recontact | BOOLEAN | 재문의 여부 | |

## csat_survey
**한 행**: 설문 1건 (9,687행) · **기본키**: `survey_id` · 문의 1건에 최대 1건

| 컬럼 | 형식 | 설명 | 주의 |
|---|---|---|---|
| ticket_id | VARCHAR | 설문 대상 문의 | |
| customer_id | VARCHAR | | 문의의 customer_id 와 항상 같다 |
| survey_date | DATE | 응답일. 접수 1~3일 뒤 | 2026-01-03까지 있다. 월 기준으로 쓰지 않는다 |
| csat | INTEGER | 1~5 | 5점 46%, 1점 15% — 평균보다 비율로 본다 |
| nps | INTEGER | 0~10 | csat 와 상관 0.92 |
| comment | VARCHAR | 정해진 문장 12개 | 70% 비어 있음. 문장이 점수로 결정돼 추가 정보가 적다 |

## agents
**한 행**: 상담원 1명 (120행) · **기본키**: `agent_id`

| 컬럼 | 설명 | 주의 |
|---|---|---|
| team | 가입팀 · 요금팀 · 일반 · 품질팀 · 해지방어팀 | |
| is_resigned | **지금** 퇴사 상태 (13명) | 퇴사일이 없다. 지난 달 계산에도 지금 상태로 걸러진다 |
| job_satisfaction · burnout_score · training_hours · hire_date | 상담원 속성 | |

## voc
**한 행**: VOC 접수 1건 (7,718행) · **기본키**: `voc_id`

- `voc_type`(문의 · 불만 · 제안 · 칭찬), `voc_category`, `sentiment`(긍정 · 부정 · 중립), `content`(본문).
- support_tickets 와 이어지는 키가 없다. 고객(`customer_id`)으로만 이어진다.

## 예시 쿼리

### 상담 만족도 (csat_satisfied_rate 정의서)
```sql
SELECT COUNT(*) FILTER (WHERE s.csat >= 4) AS numerator, COUNT(*) AS denominator
FROM support_tickets t
JOIN csat_survey s ON s.ticket_id = t.ticket_id
JOIN agents a ON a.agent_id = t.agent_id
WHERE t.created_date BETWEEN DATE '2025-12-01' AND DATE '2025-12-31'
  AND NOT a.is_resigned
```

### 채널별 상담 만족도 (같은 정의서를 채널로 나눔)
```sql
SELECT t.contact_channel,
       COUNT(*) FILTER (WHERE s.csat >= 4) AS numerator,
       COUNT(*) AS denominator
FROM support_tickets t
JOIN csat_survey s ON s.ticket_id = t.ticket_id
JOIN agents a ON a.agent_id = t.agent_id
WHERE t.created_date BETWEEN DATE '2025-01-01' AND DATE '2025-12-31'
  AND NOT a.is_resigned
GROUP BY 1 ORDER BY 1
```
분모가 300 미만인 칸은 값을 내지 않는다(정의서의 최소 표본).

### 팀별 문의 수와 설문 응답률
```sql
SELECT a.team, COUNT(*) AS tickets, COUNT(s.survey_id) AS surveys,
       ROUND(100.0 * COUNT(s.survey_id) / COUNT(*), 1) AS response_rate
FROM support_tickets t
JOIN agents a ON a.agent_id = t.agent_id
LEFT JOIN csat_survey s ON s.ticket_id = t.ticket_id
GROUP BY 1 ORDER BY 1
```

## 함정

1. **상담 만족도를 고객 비율로 읽기**: 분모는 설문에 응답한 *문의*다. "고객 열 명 중 일곱 명"이 아니다.
2. **survey_date 로 월 묶기**: 12월 말 문의의 설문이 2026-01로 넘어간다. 월 기준은 `created_date`.
3. **설문 없는 문의를 분모에 넣기**: `LEFT JOIN csat_survey` 후 `COUNT(*)` 는 응답률에 따라 움직이는 숫자가 된다(정의서의 버린 정의 ①).
