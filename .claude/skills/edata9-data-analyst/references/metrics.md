# 지표

**원본은 `metrics/*.json` 정의서다.** 이 파일은 찾기 쉽게 요약한 것이고, 정의서와 다르면 정의서를 따른다. 정의서는 사람이 정한 것이라 임의로 바꾸지 않는다.

## 정의서 읽는 법

- `elements`: 분자 · 분모 · 기간 · 거르기 · 제외 · 최소 표본(문장)
- `sql`: 실제로 세는 쿼리. `{month}`(`'2025-12'`) · `{month_start}` · `{month_end}` 를 기준월로 바꿔 돌린다
- 비율 지표는 `numerator ÷ denominator × 100`. 분모가 `min_sample.value` 미만이면 값을 내지 않는다
- `kind: derived` 는 SQL 없이 `inputs` 의 다른 정의서 값을 `formula` 로 계산한다
- `rejected`: 검토했다가 버린 정의와 이유. 사용자가 그 방식을 제안하면 버린 이유를 알려 준다
- `unanswerable`: 이 지표로 답할 수 없는 것

## 요약

| 지표 (id) | 분자 | 분모 | 기간 기준 | 제외 | 최소 표본 |
|---|---|---|---|---|---|
| 신규 가입 고객 수 (`new_customers`) | 가입일이 그 달인 고객 수 | 없음 | signup_date | 없음 | 없음 |
| 월말 유지 고객 수 (`month_end_retained_customers`) | 가입일 ≤ 말일, 해지일 없음 또는 > 말일 | 없음 | 말일 | 없음 | 없음 |
| 활성 고객 비율 (`active_customer_rate`) | 월말 유지 고객 중 그 달 로그인 8회 이상 | 월말 유지 고객 | year_month | 그 달 해지 고객 (저절로) | 1,000 |
| 월 청구 합계 (`monthly_billing_total`) | 월말 유지 고객의 billing_amount 합 | 없음 | year_month | 그 달 중 해지한 고객의 청구 | 없음 |
| 고객당 매출 (`revenue_per_customer`) | 월 청구 합계 | 월말 유지 고객 수 | 입력 정의서 | 입력 정의서 | 없음 |
| 상담 만족도 (`csat_satisfied_rate`) | 설문 응답 문의 중 csat ≥ 4 | 설문 응답 문의 | 문의 접수일 created_date | 퇴사 상담원이 응대한 문의 | 300 |

## 지표끼리의 의존

- **월말 유지 고객**(`signup_date <= 말일 AND (churn_date IS NULL OR churn_date > 말일)`) 조건은 월말 유지 고객 수 · 활성 고객 비율(분모) · 월 청구 합계(대상)가 함께 쓴다. `churn_date` 의 뜻이 바뀌면 이 셋과 고객당 매출이 모두 달라진다.
- 고객당 매출은 SQL 에 `churn_date` 가 보이지 않지만 입력 정의서를 통해 의존한다.

## 정의서가 없는 지표

이탈률, 해지율, ARPU(고객당 매출과 같은지 확인 필요), NPS, 전환율, 광고 효율(CPA · ROAS), VOC 부정 비율 등은 아직 정의서가 없다. 세지 말고 분자 · 분모 · 기간 · 거르기 · 제외 · 최소 표본을 먼저 묻는다.
