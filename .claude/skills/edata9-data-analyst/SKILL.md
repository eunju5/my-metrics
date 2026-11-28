---
name: edata9-data-analyst
description: "통신사 가상 데이터(이 폴더 data/ 의 parquet 12개, DuckDB)를 분석할 때 쓰는 회사 데이터 맥락. 고객과 방문자 구분, 테이블 관계와 조인 키, 지표 정의서(metrics/) 사용법, 자주 틀리는 함정을 담는다. 고객 · 해지 · 청구 · 사용량 · 상담 · 만족도(CSAT) · VOC · 방문 · 퍼널 · A/B 실험 · 캠페인 · 광고비에 관한 숫자를 세거나 SQL을 쓸 때, edata9-data 도구로 조회할 때 사용한다."
---

# edata9 통신사 데이터 분석

데이터는 통신사 가상 데이터다. 조회는 `edata9-data` MCP 도구(`list_tables` · `describe_table` · `query`)로 하며, 읽기 전용(SELECT · WITH 한 문장)이고 결과는 앞 20행만 돌아온다. 테이블 이름은 parquet 파일 이름과 같다(`customers`, `usage_monthly` …).

**지표를 세기 전에 `metrics/` 정의서를 먼저 찾아 읽는다.** 정의서가 있으면 그 SQL대로 세고, 답 첫 줄에 정의서 id를 적는다. 정의서가 없으면 세지 말고 분자 · 분모 · 기간 · 거르기 · 제외를 먼저 묻는다 (프로젝트 CLAUDE.md 규칙).

## SQL 방언: DuckDB

- 날짜 리터럴은 `DATE '2025-12-31'`, 월 문자열은 `strftime(d, '%Y-%m')`, 월 첫날은 `date_trunc('month', d)`.
- 조건부 집계는 `COUNT(*) FILTER (WHERE ...)`.
- 날짜 차이는 `datediff('day', a, b)`.
- `usage_monthly.year_month` 는 `'2025-12'` 형식의 **문자열**이다. 날짜와 비교할 땐 `strftime` 으로 맞춘다.
- `experiments.start_date` · `end_date` 는 **VARCHAR** 다. 비교 전에 `CAST(... AS DATE)`.

## 고객인가, 방문자인가

| 말 | 뜻 | 테이블 · ID |
|---|---|---|
| 고객 | 가입한 사람. 50,000명 | `customers.customer_id` |
| 방문자 | 웹 · 앱에 온 사람(가입 전 포함). 180,000명 | `sessions` · `funnel_events` · `experiment_assignments` 의 `visitor_id` |
| 상담원 | 문의를 응대한 직원. 120명 | `agents.agent_id` |

- 방문자 가운데 가입(첫결제)까지 간 6,485명만 `customers.visitor_id` 로 고객과 이어진다.
- **2025년 이전 가입 고객 43,515명은 `visitor_id` · `campaign_id` 가 비어 있다.** 방문 · 퍼널 · 실험 · 캠페인 분석은 2025년 가입 고객에만 닿는다.
- "고객 수"를 물으면 가입 고객인지 방문자인지, 그리고 어느 시점 기준인지(월말 유지 고객 등) 먼저 확인한다.

자세한 관계 → `references/entities.md`

## 거르기 기준 (모든 쿼리 공통)

- **공통으로 늘 빼야 할 데이터는 없다.** 테스트 · 내부 계정 플래그가 없고, 이름 · 금액 · 시간에서 테스트 값이나 음수도 찾지 못했다(2026-11 조회).
- 제외는 **지표마다** 정의서에 적혀 있다. 예: 상담 만족도는 퇴사 상담원(`agents.is_resigned`)이 응대한 문의를 뺀다. 정의서 없이 임의로 제외를 더하지 않는다.

## 지표

정의서 원본은 `metrics/*.json` (목록은 `metrics/index.json`). 요약과 사용법 → `references/metrics.md`

| 지표 | id | 단위 |
|---|---|---|
| 신규 가입 고객 수 | `new_customers` | 명 |
| 월말 유지 고객 수 | `month_end_retained_customers` | 명 |
| 활성 고객 비율 | `active_customer_rate` | % |
| 월 청구 합계 | `monthly_billing_total` | 원 |
| 고객당 매출 | `revenue_per_customer` (파생: 청구 합계 ÷ 월말 유지 고객) | 원 |
| 상담 만족도 | `csat_satisfied_rate` | % |

## 데이터 기간

정적 parquet 파일이라 갱신되지 않는다. 사건 데이터는 2025-01-01 ~ 2025-12-31.

| 테이블 | 기간 | 주의 |
|---|---|---|
| customers.signup_date | 2018-12-25 ~ 2025-12-31 | 해지일(churn_date)은 2025년 안에만 있다 |
| usage_monthly | 2025-01 ~ 2025-12 | 2025-01부터 시작 — 그 이전 사용 기록 없음 |
| csat_survey.survey_date | 2025-01-02 ~ 2026-01-03 | 상담 1~3일 뒤 응답이라 2026-01이 생긴다 |
| ad_spend.spend_date | 2025-01-09 ~ 2025-12-31 | |
| experiment_assignments | 2025-02-01 ~ 2025-12-31 | |

## 참고 파일

| 영역 | 파일 | 쓰는 때 |
|---|---|---|
| 대상 · 관계 | `references/entities.md` | 조인 키, 고객 · 방문자 · 상담원 관계 |
| 지표 | `references/metrics.md` | 정의서 요약, 버린 정의, 지표 간 의존 |
| 고객 · 청구 | `references/tables/customers_billing.md` | customers, usage_monthly |
| 상담 · VOC | `references/tables/support.md` | support_tickets, csat_survey, agents, voc |
| 유입 · 퍼널 · 실험 | `references/tables/acquisition.md` | sessions, funnel_events, experiments, experiment_assignments, campaigns, ad_spend |

## 자주 하는 실수

- **지금 상태 컬럼으로 지난 달을 센다**: `customers.is_churned`, `agents.is_resigned` 는 지금 시점 상태다. 지난 달 유지 고객은 `churn_date` 로 센다(`is_churned` 로 세면 1월이 6천 명 적다 — 월말 유지 고객 정의서의 버린 정의).
- **조인으로 행이 복제된다**: `usage_monthly`(고객 × 월)와 `support_tickets`(문의 1건)를 `customer_id` 로만 이어 더하면 청구가 문의 건수만큼 부푼다. 조인 전에 각 테이블의 grain(한 행이 무엇인지)을 `schema.json` 에서 본다.
- **기록 시작 달을 사건으로 읽는다**: usage_monthly 가 2025-01부터라 "첫 사용 달"로 신규를 세면 1월에 기존 고객 전원이 신규로 잡힌다.
- **`usage_monthly.is_active` 로 활성을 센다**: 모든 행이 TRUE 라 거르는 효과가 없다. 활성은 `active_customer_rate` 정의서(로그인 8회 이상)를 따른다.
- **설문 날짜로 월을 묶는다**: 상담 만족도의 월 기준은 문의 접수일(`support_tickets.created_date`)이다.
- **해지 달 사용량**: 해지한 고객도 해지한 달까지는 usage_monthly 행이 있다. 월 청구 합계는 그 달 중 해지한 고객의 청구를 뺀다.
