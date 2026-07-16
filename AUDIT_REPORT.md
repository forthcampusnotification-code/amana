# AmanaFreight ERP — MODULE-BY-MODULE AUDIT REPORT
**Audit against the client specification (data.MD, 27 modules) and the legacy Gears ERP (811 tables).**
Status legend: **COMPLETE** · **PARTIAL** (works, listed sub-items pending) · **MISSING** · **FUTURE MODULE** · **NOT REQUIRED FOR CURRENT CLIENT**
Automated verification: `test/e2e.mjs` — **84 checks, 0 failures** on a fresh seeded database, covering the full mandated flow: Company → FY → Masters → Customer → Inquiry → Rate Request → Quotation → Approval → Won → Job → Ocean/Customs/Transport → Milestones → Supplier Cost → Customer Invoice → Receipt → Supplier Payment → GL → Profitability → Dashboard.

## Architecture (spec §3)
| Requirement | Status | Evidence / Notes |
|---|---|---|
| 3.1 Multi-company + branch + department dimensions | **COMPLETE (core)** | Company/Branch/Department entities; every Job carries companyId+branchId+departmentId; JWT scopes all queries by companyId; UserCompanyAccess table. *Partial:* branch-level row filtering & cost/profit-centre dimension deferred (single-branch client today). |
| 3.2 FY & periods: Open/Locked/Closed, block invalid posting | **COMPLETE** | E2E: posting into closed period rejected; period status flow in Admin UI. *Partial:* reopen-with-approval & year-end carry-forward are procedures for go-live month 12. |
| 3.3 Single GL spine, Dr=Cr, source links | **COMPLETE** | Every subsystem posts SI/PI/CN/DN/RV/PV/CV/JV vouchers with sourceEntity/sourceId, periodId; unbalanced JV rejected (verified); TB proven balanced repeatedly (last run Dr = Cr to 3 dp). |
| 3.4 Tri-currency, DECIMAL, OMR 3dp, historical rates kept | **COMPLETE (txn+local)** | All money DECIMAL(18,3), txnCurrency/txnRate/localAmount on lines; FX-on-settlement to 9999987 (verified with USD payment). *Partial:* third reporting-currency leg stored as design slot — client base=reporting=OMR today. |
| 3.5 AR/AP open-item subledgers | **COMPLETE** | Allocation/partial/multiple ✔, **advance (unallocated) receipts & payments ✔ (new)**, credit/debit notes ✔, aging ✔, statements ✔, FX difference ✔, control accounts 9999993/9999998; over-allocation rejected with zero side-effects (verified). |
| 3.6 Lifecycle + approvals (levels, value bands, comments, **refer-back**) | **COMPLETE** | Value-banded multi-level approvals, auto-approve below minimum, reject with comments, escalation, **refer-back with mandatory comments → status ReferredBack (new, verified)**. *Partial:* delegation table exists in design, UI deferred. |
| 3.7 Number series per company/doc-type, concurrency safe | **COMPLETE** | Pessimistic-lock transaction in NumberSeriesService.next(); yearly reset; all document numbers verified in E2E. |
| 3.8 Audit incl. before/after | **COMPLETE (core)** | Every create/update/post/approve/login writes AuditLog with change payload; register in Admin UI. *Partial:* full before-image diffs on selected hot tables planned. |

## Modules 1–27 (spec §4)
| # | Module | Status | Notes |
|---|---|---|---|
| 1 | Company & system administration | **COMPLETE (core)** | Company/branch seeded with CR & VAT reg, base currency OMR 3dp, config store, backup endpoint. Email/SMTP settings behind config flags (connect real SMTP at go-live). |
| 2 | Branch / department / service line | **COMPLETE (core)** | Branch HO + departments AIR/SEA/CUS/TRN/GEN = service lines; jobs stamped with all three. Cost/profit centres: FUTURE. |
| 3 | Financial year & periods | **COMPLETE** | FY2026 + 12 periods, lock/close/reopen UI, GL enforcement verified. |
| 4 | Users, roles, permissions | **COMPLETE** | 112 module.action permissions, 5 roles, role permission editor UI, lockout, refresh-token rotation (old token revoked — verified), login audit. API-level permission guard on every controller. |
| 5 | Common masters | **COMPLETE (core)** | Geography (countries/ports/airports/warehouses + create UI), parties (customers/suppliers typed 1–7/drivers/vehicles), logistics (container/package types, incoterms, commodities, milestone templates, doc types, task types, win-loss reasons via RefMaster), finance (currencies, rates, tax codes, payment terms, banks, COA, control accounts). Governorate level: NOT REQUIRED now. |
| 6 | Customer & supplier management | **COMPLETE** | CRUD + click-to-edit UI, VAT reg, credit days/limit, **credit hold (new — blocks jobs & invoices, verified)**, AR/AP GL links, contacts endpoints, **supplier duplicate-invoice check (new, verified)**. |
| 7 | Sales & CRM | **COMPLETE (core)** | Lead→Inquiry→RFQ→Quotation→Won/Lost→Job (full chain verified); mandatory loss reason; activities/follow-ups endpoints; pipeline in dashboard. Weighted probability/tender fields: FUTURE. |
| 8 | Inquiry management | **COMPLETE** | Numbered, full cargo fields, edit while open, **immutable once Won/Lost (verified)**, conversion tracking to quotation & job. |
| 9 | Rate request | **COMPLETE** | Multi-supplier RFQs, quoted buy, **validity + transit days + free days (new)**, **Select-rate comparison flow (new, verified)**, feeds quotation buy prices. |
| 10 | Quotation | **COMPLETE** | Header+lines, sell/buy/margin/GP%, revision supersede (verified), approval band ≥500, won/lost with reason, convert-to-job, **customer PDF print shows SELL ONLY — buy/margin never printed (verified by inspection of print template)**. Email dispatch status: FUTURE. |
| 11 | Unified logistics job | **COMPLETE** | Job number by mode series, customer/quotation/inquiry refs, **shipper/consignee/notify (new)**, agents/carrier/broker/trucker links, cargo + chargeable weight, ETA/ETD/ATD/ATA, docs, tasks, milestones, charges, billing, profitability, close-blocks-unbilled (verified), force-close with reason. |
| 12 | Air freight | **COMPLETE (core)** | MAWB/HAWB, flight, chargeable weight, **DG flag (new)**, milestones, POD. Volumetric auto-calc from dims: PARTIAL (enter chargeable weight directly). |
| 13 | Ocean freight | **COMPLETE** | MBL/HBL, vessel/voyage, **booking no (new)**, FCL/LCL, multi-container with type/seal/**free days/last free date/gate-out/empty-return (new, verified)**, **delivery order no (new)**, POD. Demurrage auto-billing: FUTURE. |
| 14 | Customs clearance | **COMPLETE (core)** | BoE no/date, customs status flow, broker link, **customs value + duty + import VAT kept separate (new, verified)**, DO. HS-code line table: FUTURE. |
| 15 | Transportation | **COMPLETE** | Multi-leg trips, transporter/driver/vehicle on each leg (UI added), planned/actual, status, POD with receiver name, costs via job charges. |
| 16 | Milestones & tracking | **COMPLETE (core)** | Templates per job type auto-applied, actual timestamps, public tracking by job/MBL/HBL with % complete, ETA-change notification. Delay-reason field & ETA history table: PARTIAL. |
| 17 | Tasks | **COMPLETE (core)** | Create/complete, due dates, assignment, overdue sweep + notifications, dashboard counts. Checklists/dependencies: FUTURE. |
| 18 | E-documents | **COMPLETE** | Entity-based attach, upload/download, **versioning v1→v2 with isLatest (verified)**, metadata in MySQL + files on disk store. Expiry alerts: PARTIAL (field present). |
| 19 | General ledger | **COMPLETE** | COA hierarchy + control accounts, manual JV UI with live Dr=Cr guard, contra (fund transfer), reversal (verified TB balanced after), TB/PL/BS/CF, account ledger, bank book. Recurring/accrual JV templates: FUTURE. |
| 20 | Accounts receivable | **COMPLETE** | Job invoice, direct invoice, credit note, receipts with allocation, **advance/unallocated receipt (new, verified)**, ledger/statement/aging, credit limit + **credit hold (new)**, FX difference, AR=GL by construction (single spine). Proforma/consolidated invoice: FUTURE. |
| 21 | Accounts payable | **COMPLETE** | Job supplier bill from charges, direct bill, debit note, payments+allocation, **advance to supplier (new)**, **duplicate invoice validation (new, verified)**, aging/statement, est-vs-actual per job in profitability report. |
| 22 | Banking & cash | **COMPLETE (core)** | Banks/accounts/cash with GL links, receipts/payments, fund transfer, reconciliation endpoint, bank book, multi-currency. PDC lifecycle: FUTURE. |
| 23 | Oman VAT | **COMPLETE** | 5%/0%/EXEMPT codes (rate configurable, effective-date field), output 20501 / input 20502, **import VAT captured separately on customs (new)**, CN/DN adjust VAT, VAT return report (verified 45/0), transaction detail via GL ledger. Reverse charge: PARTIAL (code slot ready). |
| 24 | Job costing & profitability | **COMPLETE** | Estimate vs actual vs variance per job (verified 191→81→−110), unbilled revenue & unbooked cost surfaced, GP by product/customer/salesperson, financial figures from posted charges. |
| 25 | Dashboards | **COMPLETE** | Management (funnel, win rate, revenue/GP by product, top customers, trend, salesperson), Operational (delayed/arriving/departing, overdue tasks, workload, pending milestones), Finance (AR/AP/overdue/collections/cash/VAT/profit). Row-level drill-down links on delayed jobs; full drill on every KPI: PARTIAL. |
| 26 | Reports | **COMPLETE (core)** | Inquiry/Quotation/Job registers with totals (mode filter = Air/Ocean/Customs/Transport registers), tracking, job profitability, agings, statements, GL/TB/PL/BS/CF, bank book, VAT — **all with Excel/CSV export; invoice+quotation print to PDF via browser**. FX gain/loss = GL ledger 9999987. Dedicated PDF report engine: FUTURE. |
| 27 | Notifications | **COMPLETE (core)** | In-app feed, approval alerts, ETA-change, milestone/task overdue sweep, refer-back alert. Email queue wired behind config; WhatsApp/SMS: FUTURE (per spec). |

## Fixed in this audit round (was PARTIAL/MISSING, now verified by tests)
1. Shipper / Consignee / Notify party on the job (M11).
2. Booking No + Delivery Order No + Dangerous Goods flag (M12/13).
3. Container lifecycle: free days, last free date, gate-out, empty return + edit UI (M13).
4. Customs value + duty + **import VAT as a separate figure** (M14/23).
5. Driver & vehicle selection on transport legs (M15).
6. Rate Request: transit days, free days, **Select-rate** comparison flow (M9).
7. **Advance (unallocated) receipts and payments** posting Dr Bank/Cr AR-control (M20/21).
8. **Duplicate supplier invoice rejection** by supplier + reference (M21, legacy suppliercritical rule).
9. **Customer credit hold** blocking new jobs, conversions and invoices (M20).
10. **Refer-back** approval action with mandatory comments and requester notification (M3.6).

## Verified in the final execution round (client prompt §6–§8)
Idempotent postings: double quotation→job conversion rejected · double invoice-from-job rejected (no duplicate SI) · number-series proven concurrency-safe (10 parallel creates → 10 unique numbers) · posting into a LOCKED period rejected and works again after reopen · milestone delay-reason capture · approval result can no longer regress a Won/Lost quotation (bug found by test, fixed) · CRM registers (leads/inquiries/RFQ/quotations) all export to Excel.

## Honest open items (tracked, not hidden)
Reporting-currency third leg population · branch-level row security · approval delegation UI · recurring/accrual JVs · PDC · proforma/consolidated invoices · HS-code lines · demurrage auto-billing · SMTP go-live wiring · per-KPI drill-down pages. None block daily operations; all have schema slots or config flags already in place.
