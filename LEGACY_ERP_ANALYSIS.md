# AmanaFreight ERP — Complete Reverse-Engineering & Gap Analysis
**Legacy system:** "Gears ERP" (MS Access/VB front-end + MySQL 5.x back-end, 810 tables, 1,019 forms, 2,766 queries, 301 reports, dumped 2018)
**Interim rebuild:** amanaerp (NestJS 10 + Prisma 5 + MySQL, 35 models) + Angular 19 Xintra starter
**Target:** AmanaFreight ERP (NestJS 10 + TypeORM + MySQL/MariaDB + Angular 19) for Amana Freight Solution LLC, Oman (3PL freight forwarder)

---

## PART A — MODULE-BY-MODULE REVERSE ENGINEERING OF THE LEGACY ERP

### A1. Company & Administration (20 tables)
Core: `companymaster` (multi-company tree: MasterLevel/CompanyLevel/masterComapanyID, isGroup flag, reportingCurrency + localCurrencyID, embedded company policies: item-issue tolerance, PO add-on %, depreciation run date, mandatory-attachment flag), `companydetails`, `companyprofile`, `shareholdersmaster`/`shareholdingdetails` (holding % used in GL for related-party splits), `web_companygroups`, `web_subcompanies`, `systempolicy`, `productversion`.
**Business rules:** Every transactional table carries `companyID`; group companies consolidate via masterComapanyID; company row also stores per-company report SQL (reportingCriteria longtext) — an anti-pattern we will not carry forward.

### A2. Financial Year & Financial Period (4 tables)
`companyfinanceyear` (bigginingDate/endingDate, isActive/isCurrent/isClosed, closedBy/closedDate), `companyfinanceperiod` (per company **and per department**, dateFrom/dateTo, isActive/isCurrent/isClosed), `companyfinanceyearperiodmaster` (the month template rows per year).
**Business rules (from VBA in Form_ERP_JVMaster and CompanyFinancePeriod forms):**
- Every financial document stores `companyFinanceYearID`, `companyFinancePeriodID` and denormalized FY/period dates.
- On confirm: "Selected document date is not within the active financial period" hard-stop.
- Closing a period sets isClosed=1 and blocks posting; year close blocks all its periods.

### A3. User & Security (22 tables)
`usermaster` (username PK, plaintext-ish password varchar(60), userleverID), `userlevels`, `rights` (action catalog: view/add/edit/delete/approve/print), `rightsgroups` + `groupsrights` (group × form × right), `menurights` (per-employee per-form rights + grandAccessYN), `menumaster`/`menuprofile` (navigation per company), `formnames` (form registry = the "module.action" universe), `sessions`, `resetpassword`, `approvaldeligation` (delegate approvals between employees with date range).
**Business rules:** Rights are evaluated per FORM per ACTION; approval rights are separate (approvalgroups); users are linked to employees (`employeesrights`); idle-time auto-logout (Form_DetectIdleTime).

### A4. Masters (31 tables + party masters)
`countrymaster`, `currencymaster` (DecimalPlaces!, isLocal, ExchangeRate) + `currencyconversion` (pair rates), `departmentmaster`, `serviceline`/`servicelinedepartment` (profit-center dimension carried on every GL line as serviceLineCode), `units`/`erp_unitsconversion`, `itemmaster` + categories, `warehousemaster`/`warehousebinlocationmaster`/`warehouseassigned`, `erp_location`, `erp_address`/`erp_addresstype`, `glmaster`, `defaultaccount` (**system account mapping: AR control, AP control, VAT, FX gain/loss, WAC variance — keyed defaults exactly like our SystemConfig/hard-coded control accounts**), `controlaccounts` (AR/AP/Bank/Stock control types), `erp_taxmaster`/`erp_taxtype`/`erp_taxdetail` (percent-based tax codes — pre-VAT era but structure fits Oman VAT), `yesnoselection` (lookup), `emailtemplate`.
**Business rules:** One centralized master per entity, referenced by system code everywhere; customer/supplier each carry their GL control account (`custGLaccount`, `liabilityAccount`); masters go through confirm→approve before becoming usable (`isApproved`,`approvedBy`).

### A5. Customers (5 tables) / Suppliers (10 tables)
`customermaster` (customerCodeSystem PK + CutomerCode unique, custGLaccount, creditLimit, creditDays, isCustomerActive), `customercontacts`, `customercurrency`, `customerassigned` (per-company assignment), `customerdepartments`.
`suppliermaster` (supplierCodeSystem, primary/secondarySupplierCode, liabilityAccount, currency, creditLimit, creditPeriod, category/sub-category, registrationNumber+expiry, isSupplierForiegn, isCriticalYN, isDirect for petty-cash vendors, confirm+approve chain), `suppliercontactdetails`, `suppliercurrency`, `suppliercategorymaster/sub`, `supplierattachments`, `suppliercritical`.

### A6. Sales & CRM (36 tables)
`crm_projectmaster` = the opportunity/lead pipeline (client, opportunityType, salesstageId, confidenceLevel, probability, expectedRevenue, weightedRevenue, WonLost + crm_reasonwonlost, bidDueDate), `crm_salesstage`, `crm_confidencelevel`, `crm_competitors` + opportunity-competitor links, `crm_tender*` (tender docs + attachments), `crm_clientcontact`, `crm_assignemployee` (salesperson assignment), `sd_master_header/detail` (sales documents), `freebilling`/`performa*` (proforma invoicing), `crm_projectupdates` (activity log).
**Business rules:** weightedRevenue = expectedRevenue × probability; stage progression tracked; won/lost with mandatory reason; oil-field specific fields (rigs, wells) are domain noise we drop.

### A7. General Ledger (33 tables)
`chartofaccounts` (AccountCode PK, masterAccount hierarchy, catogaryBLorPL ('BL'/'PL'), controllAccountYN, isBank, approval chain, AllocationID), `erp_jvmaster` + `erp_jvdetail` (jvType 0 normal/1 accrual/2 recurring/3 salary; isReverseAccYN for auto-reversal; confirm→approve→post; **debit=credit hard validation**; referred-back copies in `*referredback` tables), `erp_recurringjvmaster/detail`, `erp_consolejvmaster/detail` (consolidation JVs), **`erp_generalledger` = single posting ledger for ALL documents** (documentID+documentSystemCode+documentCode source link, glCode, tri-currency: Trans/Local/Rpt amounts + ERs, sign convention credit=minus/debit=plus, serviceLineCode dimension, hideForTax, isPdcChequeYN), `erp_allocation_master` + `erp_chartofaccountallocation*` (overhead allocation), `erp_budgetmaster/erp_budjetdetails`, `erp_templates*` (financial statement templates: BS/PL line → GL code mapping, used by all MPR reports), `erp_matchdocument*` (invoice↔CN/receipt matching), `erp_cashflowdetails`, `erp_taxmaster/taxtype/taxdetail`, `accountstype`.
**Business rules (verified in VBA):**
1. JV cannot save unless totDebit = totCredit; on post, GL rows re-validated ("credit and debit is not matching in the general ledger").
2. Posting = insert into erp_generalledger with the tri-currency amounts; reversal = flipped debit/credit copy.
3. Document must be confirmed before approval; approval per erp_approvallevel value band; "referred back" reverts and archives to *refferedback table (audit).
4. Every line carries serviceLine (department/profit-center) → P&L by service line.
5. Financial statements are template-driven (erp_templatesmaster/glcode) — BS/PL/monthly/group-level all from the same GL.

### A8. Accounts Receivable (23 tables)
`erp_custinvoicedirect` + `det` (direct customer invoice: FY/period stamps, dueDate, PONumber, tri-currency booking amounts, isPerforma, confirm→approve→post, cancel with reason, invoice tracking link), `erp_directinvoicedetails/master`, `erp_creditnote` + details (+matching flags matchInvoice/matchingConfirmed), `erp_customerreceivepayment` + `erp_custreceivepaymentdet` (receipt against invoices: bank, cheque no/date, **treasury collected → treasury cleared → bank cleared/reconciliation life-cycle**, allocation detail rows), `erp_directreceiptdetails`, **`erp_accountsreceivableledger` = AR subledger** (one row per document: invoice amount in 4 currencies, fullyInvoiced/selectedToPayment flags, lock), `erp_customerinvoicetracking*` (dispatch/submission tracking of physical invoices), `erp_dso_followup*` (DSO collection follow-up threads), `billingusagecharges`.
**Business rules:** AR subledger drives aging (30/60/90/120+ buckets — AR_SubLedger_Aging* reports), statement = subledger running balance; receipts allocate to invoices (partial allowed, over-allocation blocked), unallocated = advance; credit note must be matched to invoice before affecting aging; FX difference on settlement posted to FX GL via defaultaccount.

### A9. Accounts Payable (25 tables)
`erp_bookinvsuppmaster/det` (supplier invoice booking against GRV/PO, tri-currency), `erp_paysupplierinvoicemaster/detail` (BPV payment voucher: bank, cheque, payee, pays booked invoices with allocation detail), `erp_directpaymentmaster/details` (payment w/o booking), `erp_advancepaymentdetails` + `erp_purchaseorderadvpayment` (PO advances, knocked off at booking), `erp_debitnote` + details (with matching), **`erp_accountspayableledger` = AP subledger** (invoiceType 0 booking/1 payment, fullyInvoice, lock), `erp_expenseclaim*` (employee expense claims → AP), `erp_supplieraging*`, `erp_unbilledgrv*` (GRV received not yet invoiced = accrual reports).
**Business rules:** 3-way match PO → GRV → Supplier-invoice booking (booked qty/value validated against GRV); unbilled GRV accrual report reconciles to GL; payments require booking unless "direct"; PDC (post-dated cheque) flag defers bank clearing; supplier advances tracked per PO and auto-offset.

### A10. Banking (10 tables)
`erp_bankmaster` (bank registry), `erp_bankassigned` (bank per company), `erp_bankaccount` (account no, currency, IBAN/SWIFT, cheque book manual+printed ranges, **glCodeLinked**, isDefault per currency, approval), `erp_bankreconcilemaster/details` + `erp_bankreconciliationadjustment` (statement vs book: uncleared deposits/payments, adjustments), `erp_bankmemopayee/supplier`, `erp_chequeprintertemplates` (cheque printing layouts per printer), `hrms_bankmaster` (HR salary banks).
**Business rules:** Every bank account maps 1:1 to a GL code; receipts/payments hit the bank GL; reconciliation marks GL rows cleared and computes adjusted balance; cheque numbers issued from account ranges.

### A11. Purchase (33 tables)
`erp_purchaserequest(+details)` (PR by department/service line, priority, delivery location, buyer, confirm→approve, close when fully ordered), `erp_purchaseorderprocess*` (PR→PO consolidation workbench), `erp_purchaseordermaster(+details)` (supplier snapshot, payment/delivery/penalty terms, addresses, tri-currency, add-on cost distribution `erp_poaddons`+`erp_addoncost*`, advance-payment terms `erp_popaymentterms`), `erp_grvmaster(+details)` (goods receipt against PO, DO person/vehicle capture, WAC costing `erp_grvwac`, referred-back archive), `erp_purchasereturn*`, `erp_potrackingpr`/`erp_grvtrackingpo` (traceability links), `erp_purchaseorderconversation`.
**Business rules:** PR→PO→GRV→Booking-Invoice→Payment chain with per-step approval bands; add-on costs (freight/duty) distributed over item values into landed cost; GRV posts stock at WAC and Dr Stock / Cr GRV-accrual; PO cannot exceed... (min/max qty checks per item: ERP_PurchaseRequestItemMinMaxQtyCheck).

### A12. Inventory (27 tables)
`itemmaster` (+categories, units, barcode, finance category → GL mapping), `warehousemaster` + bin locations, **`erp_itemledger`** (every movement: documentID/code, warehouse, item, inOutQty, WAC local/rpt — running weighted-average cost), `erp_itemissuemaster/details` (+issue types, against jobs/departments), `erp_itemreturn*`, `erp_stockreceive*` (non-PO receipts), `erp_stocktransfer*` (warehouse→warehouse), `erp_stockadjustment(+details)` (with approval), `erp_receivedetails`, `erp_catalogue*` (supplier catalogues/prices), `mitmaster/mitdetails`/`motmaster/motdetails` (material in/out transfer notes).
**Business rules:** WAC recomputed on every receipt; issues at current WAC; stock valuation report = item ledger aggregation; adjustment tolerance policy from companymaster; item ledger symbol per control account.

### A13. Fixed Assets (17 tables)
`erp_fa_asset_master` (asset code, origin document (GRV/booking), category/sub 1-3, dateAQ/dateDEP, dep %, months, cost, custodian UNITASSIGN/USEDBY + histories), `erp_fa_category(+sub)`, `erp_fa_financecategory` (GL mapping: cost/accum-dep/dep-expense), `erp_fa_depmaster` + `erp_fa_assetdepreciationperiods` (monthly straight-line depreciation run per period, posts JV), `erp_fa_asset_disposalmaster/detail` (disposal with gain/loss), `erp_fa_assetcost` (cost additions), asset register reports.
**Business rules:** Depreciation run per period (policy day from companymaster) generates GL; assets born from GRV/booking lines flagged as capex; disposal computes NBV vs proceeds → gain/loss GL.

### A14. HRMS (250 tables — largest module)
Employee master (`hrms_employeedetails` + ~40 satellite detail tables: family, education, languages, certifications, documents+expiry, bank details, career/status/manager histories), org (departments, designations, grades + `hrms_gradepayrate*`), leave (`hrms_leave*`: entitlement, accrual policy/runs, applications with document approval, balances), payroll (`hrms_salaryprocess*`, `hrms_payslip*`, monthly additions/deductions, OT calculation `hrms_ot*`, job bonus, desert allowance, split salary, loans `hrms_loanmanagement*`, final settlement, **`hrms_journalvoucher`/`hrms_jvmaster/jvdetails` — payroll posts to GL via GL-code mapping tables `hrms_glcodesfor*`**), attendance (`fingerprint_*`, activity sheets), recruitment (`*_recruitment_*`, candidates, jobs), training (course calendar/roster/mandatory courses), performance (`hr_pa_*` objectives/appraisals, promotions), payroll bank transfers (WPS letters), SSO/social insurance, income tax tables.
**Business rules:** Salary process per period → payslips → bank transfer letter + salary JV (Dr expense GLs per allowance type / Cr salary payable & deductions); leave accrual monthly per policy; document expiry reminders.

### A15. Document Management (10 tables)
Two systems: (1) `erp_documentattachments` — polymorphic attachments (documentID + documentSystemCode → any transaction, description, expiry date, physical file name); (2) `dms_*` — standalone DMS (folder tree via parentFolderID/isFolder, category, validity dates, isPublic, per-file permissions `dms_file_permission`, files stored as BLOB).
Plus `erp_documentmanagement` = **number-series registry**: per company + documentID + financial year: starting serial, digits, and `noOfApprovals` (approval levels needed) + email reminder days. `erp_documentmaster` = document-type catalog (PR, PO, GRV, PV, SI, DN, JV, DI, CN, INV, BRV, FA, FAD, LOG, EX, …).
**Business rules:** Numbering = {docID}/{company}/{FY}/{serial padded to N digits}; attachments mandatory per company policy flag before confirm; document reminders emailed.

### A16/A17. Workflow & Approval (7 tables)
`erp_approvallevel` (per company+department+serviceLine+documentID: value band valueFrom–valueTo → noOfLevels), `approvalgroups` (named approval level groups per document), `erp_approvalrollmaster` (roll = ordered levels; approvalGroupID per level) + `erp_approvalrolldetails` (employees in each roll level), `erp_documentapproved` (one row per document per level per approver: confirm date, approve/reject + comments + date, delegation flag, PC vs web), `approvaldeligation` (temporary delegation), `erp_approvalqueries` (clarification threads on pending approvals).
**Business rules (the heart of the legacy ERP):** Confirm (maker) → route by document value into the matching approvallevel band → sequential roll levels, each satisfied by any member of its approval group → fully approved sets approved=1+postedDate and posts GL/stock; reject = referred back (archived copy, serial retained, status reset); delegation substitutes approvers between dates; every pending approval appears on the user's dashboard and email.

### A18. Dashboard (13 tables + webgraph tables)
`dashboardcategory/news/report(+category)/dashboarreportassigned` (configurable dashboard of reports per user), `dashborad_finance_bs`(+drilldown), `erp_financialswebgraph`, `erp_topcustomerswebgraph`, `erp_topsupplierswebgraph`, `erp_noofpogeneratedwebgraph`, `hrms_*webgraph` (headcount, salary distribution/trend, localization, staff turnover), `reportingtemplate*webgraph`.
**Business rules:** Graph tables are pre-aggregated nightly snapshots; dashboard = assigned report tiles + pending approvals + recent activities + alerts (`erp_alert`).

### A19. Reports (301 report definitions + `mpr_*` 37 tables)
Finance: Trial Balance (ERP_qry_TB_format1), GL report, template-driven BS & PL (detail/monthly/group/consolidated), cash-flow (qry_cf_*), JV report. AR: aging summary/detail (incl >120), customer ledger/statement/balance, collection reports, sales register/ledger, DSO reports, invoice prints (several company-specific layouts). AP: supplier aging/ledger/statement/balance, unbilled GRV, PDC cheques, payment invoice, direct payment, cheque printing (Epson templates), bank transfer letters. Purchase: PR/PO/GRV reports, PO spend/saving analysis, top suppliers, advance payments, customs payment report. Inventory: stock ledger/valuation/aging/movement, item issue/return, warehouse items, stock taking. FA: asset register. HRMS: payslips, leave, headcount, WPS letters, final settlement, ~60 reports. `mpr_*` tables = Monthly Performance Report engine (P&L/BS/ratios/AR-AP aging/asset/spend snapshots per month for management pack).

### A20. Audit Trail (8 tables)
`sys_log` (event, user, category, type, description, IP, branch, company, user-agent — the central audit), `erp_recentactivities` (per-user activity feed), `hrms_audittrail`, `erp_dev_logs`, `erp_errormessageshistory`, ChangeLog form; plus the `*refferedback` archive-copy pattern (13 tables) preserving pre-modification document snapshots — the legacy's document-versioning audit.

### A21. Logistics (6 tables) — the ONLY freight-related legacy module
`erp_logisticmaster`: shipment attached to **inbound purchase orders** (shipping mode, mode of import, airway bill no, bill of entry no/date, customs invoice + duty amounts, agent (a supplier), agent DO no/date, agent fee, weights/volumes, arrival dates), `erp_logisticdetails` (PO items shipped, GRV status), `erp_logisticmodeofimport`, `erp_logisticshippingmode`, `erp_logisticshippingstatus`, `erp_logisticstatusmaster`.
**Important:** This is inbound-logistics-for-own-purchases. It is NOT freight-forwarding job management (no house/master bills, no customer shipments, no job P&L). Confirms freight operations are net-new.

---

## PART B — MODULE DEPENDENCY MAP

```
                          ┌────────────────────────────────────────────────┐
                          │ 1. COMPANY & ADMIN (companymaster, policies)   │
                          └──────┬─────────────────────────────────────────┘
              ┌──────────────────┼───────────────────────┐
   ┌──────────▼─────────┐ ┌─────▼──────────────┐ ┌───────▼────────────────┐
   │ 2. FIN YEAR/PERIOD │ │ 3. USER & SECURITY │ │ 4. MASTERS             │
   │ (year→periods,     │ │ (users→groups→     │ │ currency→FX rates      │
   │  open/close)       │ │  form rights)      │ │ COA→default accounts   │
   └──────────┬─────────┘ └─────┬──────────────┘ │ dept/serviceline, tax  │
              │                 │                │ locations, units, items│
              │                 │                └───────┬────────────────┘
              │   ┌─────────────┴───────────┐            │
              │   │ 15. DOC MGMT/NUMBERING  │◄───────────┤ (doc types, series
              │   │ 16/17. WORKFLOW/APPROVAL│            │  per FY, approval
              │   └───────────┬─────────────┘            │  levels by value)
              │               │                          │
   ┌──────────▼───────────────▼──────────────────────────▼──────────────┐
   │                     TRANSACTIONAL LAYER                            │
   │  5. Customers ──► 6. Sales&CRM ──► [FF: Quote→JOB]                 │
   │  5. Suppliers ──► 11. Purchase (PR→PO→GRV) ──► 12. Inventory (WAC) │
   │                          │                        │                │
   │  21. Logistics(inbound)──┘     13. Fixed Assets ◄─┘ (capex GRV)    │
   │  14. HRMS (payroll)────────────────────┐                           │
   └──────────┬─────────────┬───────────────┼───────────────────────────┘
              │             │               │
   ┌──────────▼───┐  ┌──────▼───────┐  ┌────▼─────────────┐
   │ 7. AR        │  │ 8. AP        │  │ Salary JV / Dep JV│
   │ inv→receipt  │  │ book→pay     │  └────┬─────────────┘
   │ AR subledger │  │ AP subledger │       │
   └──────┬───────┘  └──────┬───────┘       │
          │    ┌────────────┘               │
   ┌──────▼────▼────────────────────────────▼───┐     ┌──────────────────┐
   │ 9. BANKING (accounts→GL link, recon, PDC)  │     │ 20. AUDIT TRAIL  │
   └──────┬─────────────────────────────────────┘     │ (all modules)    │
   ┌──────▼─────────────────────────────────────┐     └──────────────────┘
   │ 6. GENERAL LEDGER (erp_generalledger)      │
   │ single posting spine: JV + every subsystem │
   └──────┬─────────────────────────────────────┘
   ┌──────▼──────────────────┐  ┌────────────────────────┐
   │ 19. REPORTS (TB,BS,PL,  │  │ 18. DASHBOARDS         │
   │ aging, statements, MPR) │  │ (webgraphs, approvals) │
   └─────────────────────────┘  └────────────────────────┘
```

Key integration conventions the legacy enforces (and we preserve):
1. **Single GL spine** — every module posts to one general ledger with source `documentID + documentSystemCode + documentCode`.
2. **Tri-currency on every financial row** — Transaction / Local / Reporting amounts + exchange rates.
3. **AR/AP subledgers** — party-wise open-item ledgers separate from GL, driving aging/statements/allocation.
4. **Confirm → Approve (value-banded, multi-level) → Post** life-cycle for every document; referred-back archive.
5. **FY/period stamps** on every document; posting blocked outside open period.
6. **Number series** per document type per company per FY.
7. **Service line / department dimension** on every GL line for profit-center P&L.
8. **createdUser/PC/DateTime + modified + timestamp** audit columns everywhere + sys_log events.

---

## PART C — THE ANSWERS

### C1. Modules that ALREADY EXIST in the legacy ERP
Company & multi-company admin · Financial Year/Period with open-close · User & security (form-level rights, groups, delegation) · Masters (currency+rates, COA, tax, departments/service lines, locations, units, items, banks) · Customers & Suppliers with contacts, credit control, GL links · Sales & CRM (opportunity pipeline, stages, win/loss, tenders, proforma) · General Ledger (JV incl. recurring/accrual/consolidation, budgets, statement templates, allocation) · AR (invoices, credit notes, receipts w/ allocation & treasury/bank clearing, subledger, aging, DSO) · AP (booking, payments, debit notes, advances, expense claims, subledger, aging, unbilled GRV) · Banking (accounts, cheque printing, reconciliation, PDC) · Purchase (PR→PO→GRV→return, landed cost) · Inventory (WAC item ledger, issues/transfers/adjustments) · Fixed Assets (register, monthly depreciation, disposal) · HRMS (full HR + payroll + GL integration) · Document management (attachments + DMS + numbering) · Workflow & approvals (value-banded, multi-level, delegation, referred-back) · Dashboards (report tiles + webgraphs) · 301 reports · Audit trail.

### C2. Modules that exist but REQUIRE IMPROVEMENT (modernization, keeping the business logic)
| Module | Keep (business logic) | Improve |
|---|---|---|
| Company/Admin | company + policies concept | Drop embedded SQL-in-table; move policies to SystemConfig; InnoDB; single-company-first with branch/dept |
| FY/Period | year→12 periods, date-in-open-period rule, close blocks posting | Simple 3-state (Open/Locked/Closed); FK integrity; no denormalized FY dates on documents (keep periodId only) |
| User & Security | rights-per-action model, delegation idea | usermaster plaintext → PBKDF2; sessions → JWT + refresh rotation; form rights → RBAC `module.action` permissions; lockout policy |
| Masters | centralized masters, GL links on parties/banks, currency decimal places | REST APIs, server-side pagination, audit via interceptor not 6 columns |
| GL | debit=credit, single ledger, tri-currency, source links, reversal-as-flip, statement templates→standard BS/PL/TB/CF, service-line dimension | Proper FKs + indexes (legacy MyISAM had almost none), decimal(18,3) not double, voucher types, period FK |
| AR/AP | subledger + open-item allocation, aging buckets, over-allocation block, matching, FX diff on settlement, advances | Merge "direct" vs "booking" variants into one invoice/receipt/payment model with allocations; VAT lines |
| Banking | account↔GL 1:1, reconciliation clear-flags on ledger rows, fund transfer | Drop cheque-printer templates (print → PDF later); PDC as a status |
| Sales & CRM | lead→opportunity stages, probability/weighted value, win/loss reasons, activities | Re-shape to freight sales: Lead → Inquiry → Rate Request → Quotation (versioned) → Job conversion |
| Workflow/Approval | value bands, sequential levels, group-or-user approvers, delegation, escalation-by-reminder | Generic ApprovalWorkflow/Level/Request/Action tables; notifications in-app+email |
| DMS | polymorphic attachments (entity+id), expiry, numbering registry | File storage on disk/S3 path (not BLOB), versioning (isLatest/parent) |
| Dashboards | pending approvals, top customers/suppliers, finance graphs | Live queries instead of snapshot webgraph tables |
| Reports | TB, BS, PL, cash flow, GL, AR/AP aging + ledgers + statements, sales register, VAT-style tax detail | Rebuilt as API endpoints on the new GL/subledgers |
| Audit | sys_log central event log, activity feed, before-image (refferedback) | One AuditLog table with JSON before/after |

### C3. Modules that are COMPLETELY NEW (no legacy equivalent)
- **Freight Operations**: Air (MAWB/HAWB, flights), Ocean (MBL/HBL, containers FCL/LCL), Customs clearance (bill of entry as a *service to customers* — legacy only had it for own imports), Transportation (transport legs, drivers, vehicles, POD).
- **Logistics Job Management**: Job file (per shipment), milestones/templates, tasks, job-level charge sheet (estimate vs actual, sell vs buy), job closing control.
- **Job Costing / Profitability**: revenue & cost per job, GP%, uninvoiced-charge control (legacy costed manufacturing jobs `op_job_*`/`mfq_*`, not freight files).
- **Freight masters**: ports/airports, container types, package types, incoterms, commodities, shipment types/status, charge codes with sell/cost GL mapping, milestone templates, agents-as-supplier-type, IATA/SCAC codes.
- **Oman VAT (5%)**: legacy dump pre-dates VAT (2018; Oman VAT 2021) — tax tables exist but VAT input/output accounts, VAT return report are new.
- **Notifications engine** (in-app + email queue, milestone/overdue/approval alerts) — legacy had email reminders only.
- Modern platform: REST API, JWT, Angular SPA, server-side pagination.
- §15 future list (WMS-full, portals, mobile, AI ETA, OCR, BI) — planned, not in this phase.

### C4. Tables that can be REUSED (concept/columns preserved → new normalized equivalents)
Direct carry-over (renamed/typed, business meaning identical): companymaster→Company(+Branch), companyfinanceyear/period→FinancialYear/FinancialPeriod, usermaster+rights+groupsrights→User/Role/Permission/UserRole/RolePermission, approvaldeligation→(approverUserId override), currencymaster+currencyconversion→Currency+ExchangeRate, chartofaccounts→ChartOfAccount, defaultaccount→system account config, erp_taxmaster→TaxCode, departmentmaster/serviceline→Department/OrgDimension, countrymaster/erp_location→Country/State/City/Location, customermaster+customercontacts→Customer+CustomerContact, suppliermaster+suppliercontactdetails→Supplier+SupplierContact, erp_bankmaster+erp_bankaccount→BankAccount(glAccountCode), erp_jvmaster/detail+erp_generalledger→GlVoucher+GlEntry, erp_custinvoicedirect(+det)→ArInvoice(+Line), erp_creditnote→ArInvoice(docKind CRN), erp_customerreceivepayment(+det)→Receipt(+Allocation), erp_bookinvsuppmaster→ApInvoice, erp_debitnote→ApInvoice(DBN), erp_paysupplierinvoicemaster(+detail)→Payment(+Allocation), erp_accountsreceivable/payableledger→derived from invoice.balance (open-item), erp_documentmanagement→NumberSeries, erp_documentmaster→RefMaster(VOUCHER/DOCUMENT_TYPE), erp_documentattachments+dms_file_uploads→EDocument, erp_approvallevel/rollmaster/rolldetails/documentapproved→ApprovalWorkflow/Level/Request/Action, sys_log/erp_recentactivities→AuditLog, crm_projectmaster/salesstage/reasonwonlost→Lead/Inquiry/Quotation(+status/lostReason), erp_bankreconcile*→GlEntry recon fields, emailtemplate→SystemConfig EMAIL group.
Deferred with their modules (Phase-2, reusable as-is when needed): itemmaster/warehouse/itemledger family, purchase family, erp_fa_* family, hrms_* family, fleet_* (→ Vehicle/Driver masters partially reused now).

### C5. NEW tables required (freight-forwarding additions — already in the new entity layer)
Job, JobContainer, JobMilestone, MilestoneTemplate, JobCharge, JobTask, TransportLeg, Driver, Vehicle, ChargeCode, RefMaster (container/package types, incoterms, commodities, shipment types/statuses), Lead/Inquiry/RateRequest/Quotation/QuotationCharge/SalesActivity (freight-shaped), Notification, EDocument (versioned), plus VAT accounts in COA (20501/20502) and FX account. Schema is EXTENDED, not replaced: all legacy financial concepts (tri-currency, subledger, period stamps, approval, numbering) are preserved columns/relations in the new tables.

### C6. APIs that can be reused
Legacy has NO APIs (Access/VB direct-to-MySQL). From the interim amanaerp NestJS app, reused after Prisma→TypeORM port (same routes/contracts): /api/auth (login/refresh/logout), /api/masters/*, /api/customers, /api/suppliers, /api/sales/*, /api/jobs/*, /api/finance/*, /api/gl/*, /api/dashboard/*. The Angular core (erp-auth.service, guard, interceptor, jobs & dashboard screens) is reused and extended.

### C7. Reports that already exist (legacy) → carried into the new build
Existing in legacy and re-implemented on the new GL: Trial Balance, P&L, Balance Sheet, Cash Flow, GL/voucher report, Bank Book & Reconciliation, AR aging (summary/detail), Customer ledger/statement, Collection report, Sales register, AP aging, Supplier ledger/statement, Tax/VAT detail (modernized to Oman VAT return), JV listing. Existing in legacy but deferred with their modules: stock valuation/ledger, PO analysis, asset register, unbilled GRV, all HRMS reports, MPR monthly pack, DSO pack, cheque prints.

### C8. Client requirements (All-Module.MD) already covered by the LEGACY ERP
§1 System Administration, §2 User & Security, §3 Masters (except logistics masters), §8 Finance (GL/AR/AP/Banking — everything except job-costing-by-shipment and VAT), §9 Finance & CRM reports (large overlap), §10 Finance dashboard (partially), §11 Workflow & Approvals, §13 Multi-currency (fully — tri-currency throughout), §7 Document management (attachments/numbering; not versioning). Roughly: the entire **financial backbone and administration ≈ 45% of the requirement** is proven legacy functionality we preserve.

### C9. Client requirements that still NEED DEVELOPMENT (net-new)
§3 Logistics Masters (ports, container/package types, incoterms, charge codes, milestones, agents/carriers) · §4 Sales & CRM in freight shape (inquiry→rate request→versioned quotation→job conversion, win/loss analytics) · §5 Freight Operations (Air/Ocean/Customs/Transportation) · §6 Logistics Job Management (job file, milestones, tasks, tracking, closing) · §8 Job Costing (estimate vs actual, GP per job, unbilled control) · §7 document versioning per job · §9 Operations reports (job registers, shipment tracking, profitability) · §10 Management + Operational dashboards (funnel, GP by product, workload, delayed jobs) · §12 Notifications · §14 Oman VAT 5% + VAT return · plus the modern web platform itself. §15 remains future scope per client.

---

## PART D — IMPLEMENTATION DECISIONS THIS ANALYSIS LOCKS IN
1. **Preserve** the legacy architecture: single GL spine, AR/AP open-item subledgers, tri-currency columns, period locking, value-banded approvals, number series per doc type, party↔GL control links, bank↔GL 1:1, polymorphic attachments, before/after audit. All already reflected in the new TypeORM entity layer.
2. **Extend, don't replace**: freight tables (Job & friends) reference the same Customer/Supplier/COA/Currency/Period masters; JobCharge → ArInvoice/ApInvoice → GlVoucher reuses the legacy posting pattern (SI/PI/CN/DN/RV/PV/JV document types match legacy erp_documentmaster codes).
3. **Improvements only where allowed**: InnoDB + FKs + indexes on (companyId, docDate, partyId, jobId, accountCode), DECIMAL(18,3) money, PBKDF2 + JWT, REST + pagination, Angular UI, JSON audit — no business-logic redesign.
4. Purchase/Inventory/FA/HRMS/Fleet/QHSE/Manufacturing legacy modules are **out of current scope** (client §15/implicit) but the schema conventions keep them addable without breaking changes.
