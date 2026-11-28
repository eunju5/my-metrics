# 유입 · 퍼널 · 실험 테이블

웹 · 앱 방문부터 가입(첫결제)까지, 그리고 캠페인 · 광고비 · A/B 실험. 단위는 **방문자(visitor_id)** 이고, 고객과는 2025년 가입 고객 6,485명만 이어진다.

정의서가 있는 지표는 아직 없다. 전환율 · CPA · 실험 효과를 세기 전에 정의를 먼저 묻는다.

## sessions
**한 행**: 방문 세션 1회 (294,064행) · **기본키**: `session_id` · 방문자 180,000명

| 컬럼 | 설명 | 주의 |
|---|---|---|
| visitor_id | 방문자 | |
| session_date | 방문일 (2025년) | |
| acquisition_channel · campaign_id | 그 방문의 유입 채널 · 캠페인 | campaign_id 는 182,116건에만 |
| device | desktop · mobile · tablet | |
| is_first_visit | 방문자의 첫 방문 | 방문자마다 정확히 1건 |
| duration_sec | 체류 시간(초) | |

## funnel_events
**한 행**: 퍼널 단계 도달 1건 (301,053행) · **기본키**: `event_id`

| step_order | funnel_step | 도달 행 수 |
|---|---|---|
| 1 | 랜딩방문 | 180,000 |
| 2 | 요금제조회 | 81,164 |
| 3 | 신청시작 | 18,989 |
| 4 | 신청완료 | 7,686 |
| 5 | 개통 | 6,729 |
| 6 | 첫결제 | 6,485 |

- `session_id` 로 sessions 와 이어진다(모두 매칭). `event_timestamp`(TIMESTAMP) 와 `event_date` 가 있다.
- 첫결제 방문자 6,485명 = `customers.visitor_id` 가 있는 고객. 첫결제일과 가입일이 다른 고객이 26명 있다.

## experiments · experiment_assignments
- `experiments`: 실험 5개. `start_date` · `end_date` 는 **VARCHAR** (CAST 필요). `target_funnel_step`, `primary_metric`, `guardrail_metric` 이 적혀 있다.
- `experiment_assignments`: 실험 × 방문자 (257,395행). 한 방문자는 한 실험에 variant(control · treatment) 하나. 배정일은 모두 실험 기간 안.

| 실험 | 기간 | 대상 단계 |
|---|---|---|
| EXP-001 | 2025-02-01 ~ 03-31 | 요금제조회 |
| EXP-002 | 2025-04-01 ~ 06-30 | 신청시작 |
| EXP-003 | 2025-05-01 ~ 10-31 | 신청완료 |
| EXP-004 | 2025-07-01 ~ 09-30 | 신청시작 |
| EXP-005 | 2025-10-01 ~ 12-31 | 신청시작 |

EXP-002 · 003 · 004 는 기간이 겹친다. 방문자 90,552명이 두 개 이상의 실험에 배정됐으니, 효과를 비교할 때 다른 실험 배정이 섞이는지 확인한다.

## campaigns · ad_spend
- `campaigns`: 캠페인 1개 = 1행 (120). 채널 · 목적(리타게팅 · 인지 · 전환) · 기간 · 대상 연령 · 총예산.
- `ad_spend`: 캠페인 × 일 (5,984행, 2025-01-09 ~ 12-31). impressions · clicks · spend. 클릭 > 노출, 음수 지출 없음.

## 예시 쿼리

### 퍼널 단계별 방문자 수
```sql
SELECT step_order, funnel_step, COUNT(DISTINCT visitor_id) AS visitors
FROM funnel_events
GROUP BY 1, 2 ORDER BY 1
```

### 실험 variant 별 대상 단계 도달 방문자 (기간 안 이벤트만)
```sql
WITH e AS (
  SELECT experiment_id, target_funnel_step,
         CAST(start_date AS DATE) AS s, CAST(end_date AS DATE) AS e
  FROM experiments
)
SELECT a.experiment_id, a.variant,
       COUNT(DISTINCT a.visitor_id) AS assigned,
       COUNT(DISTINCT f.visitor_id) AS reached_target
FROM experiment_assignments a
JOIN e ON e.experiment_id = a.experiment_id
LEFT JOIN funnel_events f
  ON f.visitor_id = a.visitor_id
 AND f.funnel_step = e.target_funnel_step
 AND f.event_date BETWEEN a.assigned_at AND e.e
GROUP BY 1, 2 ORDER BY 1, 2
```
전환율로 비교하려면 분자 · 분모 · 기간을 정의서로 먼저 정한다.

### 캠페인별 광고비와 가입 고객
```sql
SELECT k.campaign_id, k.acquisition_channel,
       SUM(d.spend) AS spend,
       (SELECT COUNT(*) FROM customers c WHERE c.campaign_id = k.campaign_id) AS customers
FROM campaigns k
JOIN ad_spend d ON d.campaign_id = k.campaign_id
GROUP BY 1, 2 ORDER BY spend DESC
LIMIT 20
```
가입 고객을 ad_spend 와 바로 조인하면 일 수만큼 복제되므로 서브쿼리로 따로 센다.

## 함정

1. **방문자와 고객 섞기**: sessions · funnel_events 의 visitor_id 대부분은 고객이 아니다. 2025년 이전 가입 고객은 방문 기록이 없다.
2. **ad_spend 와 고객 직접 조인**: ad_spend 는 캠페인 × 일이라 고객 수가 일 수만큼 부푼다.
3. **experiments 날짜를 문자열로 비교**: `CAST(start_date AS DATE)` 후 비교한다.
