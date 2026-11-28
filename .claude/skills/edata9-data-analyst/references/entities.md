# 대상과 관계

## 대상

| 대상 | 정의 | 주 테이블 | ID | 수 |
|---|---|---|---|---|
| 고객 | 가입한 사람. 해지해도 행은 남는다 | `customers` | `customer_id` (`C000001` 형식) | 50,000 |
| 방문자 | 웹 · 앱 방문자. 가입 전 사람 포함 | `sessions` | `visitor_id` | 180,000 |
| 세션 | 방문 1회 | `sessions` | `session_id` | 294,064 |
| 상담원 | 문의를 응대한 직원 | `agents` | `agent_id` (`AG001` 형식) | 120 |
| 문의 | 상담 1건 | `support_tickets` | `ticket_id` (`T000001` 형식) | 32,789 |
| 캠페인 | 마케팅 캠페인 1개 | `campaigns` | `campaign_id` | 120 |
| 실험 | A/B 실험 1개 | `experiments` | `experiment_id` (`EXP-001` ~ `EXP-005`) | 5 |

## 고객과 방문자

- `customers.visitor_id` 는 **2025년 가입 고객 6,485명에게만** 있다. 2025년 이전 가입 43,515명은 비어 있다(`campaign_id` 도 같다).
- `funnel_events` 에서 `첫결제` 에 도달한 방문자 6,485명이 바로 이 고객들이다.
- 재가입 고객을 알려 주는 컬럼은 없다. 같은 사람이 다시 가입했는지 데이터로 알 수 없다.

## 관계 (값을 조회해 확인한 것)

| 부모 → 자식 | 조인 키 | 확인 결과 |
|---|---|---|
| customers → usage_monthly | `customer_id` | 523,825행 모두 매칭. 사용 기록 없는 고객 15명 |
| customers → support_tickets | `customer_id` | 32,789건 모두 매칭 |
| customers → csat_survey | `customer_id` | 모두 매칭. 단 상담의 customer_id 와 항상 같아 support_tickets 를 거쳐도 된다 |
| customers → voc | `customer_id` | 7,718건 모두 매칭 |
| agents → support_tickets | `agent_id` | 모두 매칭. 상담원 120명 모두 문의 있음 |
| support_tickets → csat_survey | `ticket_id` | 1 : 0..1 (문의 1건에 설문 최대 1건). 문의의 약 30%에 설문 |
| sessions → funnel_events | `session_id` | 모두 매칭 |
| campaigns → ad_spend | `campaign_id` | 모두 매칭. ad_spend 는 캠페인 × 일 |
| campaigns → sessions | `campaign_id` | 세션 182,116건에 campaign_id 있음, 모두 매칭 |
| campaigns → customers | `campaign_id` | 2025년 가입 고객 6,485명. 고객의 acquisition_channel 과 캠페인의 채널이 모두 같다 |
| customers ↔ sessions · funnel_events · experiment_assignments | `visitor_id` | 고객 쪽은 6,485명만. 방문자 대부분은 고객이 아니다 |
| experiments → experiment_assignments | `experiment_id` | 실험 × 방문자. 한 방문자는 한 실험에 variant 하나 |

## 같은 이름, 다른 뜻

- `acquisition_channel` 은 customers · campaigns · sessions 에 모두 있다. 고객의 것은 가입 채널, 세션의 것은 그 방문의 유입 채널이다.
- `contact_channel` 은 support_tickets 와 voc 에 있다(앱 · 이메일 · 전화 · 챗봇). 문의와 VOC 는 서로 이어지는 키가 없다.
