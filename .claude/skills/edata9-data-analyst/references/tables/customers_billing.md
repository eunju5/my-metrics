# 고객 · 청구 테이블

가입 고객과 월별 사용 · 청구. 유지 고객, 신규 가입, 청구, 활성 지표가 모두 여기서 나온다.

## customers
**한 행**: 고객 1명 (50,000행) · **기본키**: `customer_id`

| 컬럼 | 형식 | 설명 | 주의 |
|---|---|---|---|
| customer_id | VARCHAR | 고객 ID | |
| visitor_id | VARCHAR | 웹 방문자 ID | 2025년 가입 고객만 있음 (43,515명 비어 있음) |
| signup_date | DATE | 가입일 | 2018-12-25 ~ 2025-12-31 |
| acquisition_channel | VARCHAR | 가입 채널 (검색 · 디스플레이 · 오프라인 · 제휴 · 추천) | |
| campaign_id | VARCHAR | 가입 캠페인 | 2025년 가입 고객만 있음 |
| plan_type | VARCHAR | 요금제 (5G스탠다드 · 5G프리미엄 · LTE기본 · LTE무제한 · 알뜰) | |
| monthly_fee | INTEGER | 월 요금 | |
| age_group · region · device_os | VARCHAR | 연령대 · 지역 · OS | |
| is_churned | BOOLEAN | **지금** 해지 상태인지 | 지난 달 계산에 쓰지 않는다 |
| churn_date | DATE | 해지일 | 2025년 안에만 있음. 비어 있으면 해지 안 함. is_churned 와 정확히 일치 |

## usage_monthly
**한 행**: 고객 × 월 (523,825행) · **기본키**: (`customer_id`, `year_month`), 중복 없음

| 컬럼 | 형식 | 설명 | 주의 |
|---|---|---|---|
| year_month | VARCHAR | `'2025-01'` ~ `'2025-12'` | 문자열 |
| billing_amount | INTEGER | 그 달 청구 금액 | 0 · 음수 없음. 수납 여부는 알 수 없음 |
| app_login_count | INTEGER | 앱 로그인 횟수 | 활성 고객 비율이 쓴다 (8회 이상) |
| data_gb · voice_min · sms_count · service_count | | 사용량 | |
| is_active | BOOLEAN | | **모든 행이 TRUE** — 쓸모없음 |

- 가입 전 달 · 해지 후 달의 행은 없다. 해지한 달의 행은 대부분 있다(해지 고객 중 240명만 해지 달 행이 없음).

## 예시 쿼리

### 월말 유지 고객 수 (month_end_retained_customers 정의서)
```sql
SELECT COUNT(*) AS numerator
FROM customers
WHERE signup_date <= DATE '2025-12-31'
  AND (churn_date IS NULL OR churn_date > DATE '2025-12-31')
```

### 요금제별 활성 고객 비율 (active_customer_rate 정의서를 요금제로 나눔)
```sql
WITH base AS (
  SELECT customer_id, plan_type FROM customers
  WHERE signup_date <= DATE '2025-12-31'
    AND (churn_date IS NULL OR churn_date > DATE '2025-12-31')
), u AS (
  SELECT customer_id, app_login_count FROM usage_monthly WHERE year_month = '2025-12'
)
SELECT b.plan_type,
       COUNT(*) FILTER (WHERE u.app_login_count >= 8) AS numerator,
       COUNT(*) AS denominator,
       ROUND(100.0 * COUNT(*) FILTER (WHERE u.app_login_count >= 8) / COUNT(*), 2) AS rate
FROM base b LEFT JOIN u ON u.customer_id = b.customer_id
GROUP BY b.plan_type ORDER BY b.plan_type
```
분모가 1,000 미만인 요금제는 값을 내지 않는다(정의서의 최소 표본).

### 월별 해지 고객 수 (정의서 없음 — 개수만)
```sql
SELECT strftime(churn_date, '%Y-%m') AS month, COUNT(*) AS churned
FROM customers WHERE churn_date IS NOT NULL
GROUP BY 1 ORDER BY 1
```
해지율로 바꾸려면 분모를 정해야 한다(정의서 없음).

## 함정

1. **is_churned 로 지난 달 유지 고객 세기**
   - 틀림: `WHERE is_churned = FALSE AND signup_date <= DATE '2025-01-31'`
   - 맞음: `WHERE signup_date <= DATE '2025-01-31' AND (churn_date IS NULL OR churn_date > DATE '2025-01-31')`
2. **usage_monthly 의 첫 달을 신규 가입으로 읽기**: 기록이 2025-01부터라 1월에 기존 고객 전원이 첫 사용으로 잡힌다. 신규는 `signup_date` 로 센다.
