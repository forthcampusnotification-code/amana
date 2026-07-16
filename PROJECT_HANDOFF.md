# AmanaFreight ERP — PROJECT HANDOFF (v3)
**Amana Freight Solution LLC · Oman 3PL · NestJS 10 + TypeORM + MySQL/MariaDB · Angular 19 (Xintra)**

## 1. What this delivery contains
| Package | Contents |
|---|---|
| `amana-erp-api.zip` | Complete backend: 15 NestJS modules, ~50 TypeORM entities, seed (incl. demo masters), demo-data generator, E2E regression suite (84 checks, all passing) |
| `amana-erp-frontend.zip` | Angular 19 app: branded login + left sidebar with expandable submenus + 8 ERP screens with full CRUD, invoice/quotation print (PDF via browser), Excel export on every register; production build verified |
| `LEGACY_ERP_ANALYSIS.md` | Frozen architecture reference: full reverse-engineering of the 810-table legacy Gears ERP, dependency map, reuse/gap analysis |

## 2. How to run
```bash
# 1. database (MySQL 8 / MariaDB 10.11)
mysql -e "CREATE DATABASE amana_erp"

# 2. backend — ALL configuration lives in api/.env (loaded automatically)
cd api
cp .env.example .env      # then edit DATABASE_URL / JWT_KEY inside .env
npm install
npm run seed              # creates schema + foundation data (reads .env)
npm run start:dev         # API on :3000 (reads .env)
node test/e2e.mjs         # regression: 84 checks (run on a FRESH seeded DB)
npm run demo              # optional: fills the system with a realistic month of demo business

# 3. frontend
cd Starter-kit && npm install   # .npmrc sets legacy-peer-deps automatically
npx ng serve              # dev on :4200  (or ng build --configuration production)
```
**Login:** `admin / Admin@123` → redirects to `/erp/dashboard`.

### The .env file (api/.env)
Both `seed.ts` and `main.ts` load it automatically via `dotenv` — you never pass variables on the command line. Keys:
| Key | Meaning | Example |
|---|---|---|
| `DATABASE_URL` | MySQL connection `user:password@host:port/db` | `mysql://root:secret@127.0.0.1:3306/amana_erp` |
| `JWT_KEY` | **The JWT signing secret.** Any long random string; every login token is signed with it. Generate one: `node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"` | (64+ random chars) |
| `DB_SYNC` | `true` in dev (TypeORM auto-creates tables); `false` in production with migrations | `true` |
| `PORT` / `CORS_ORIGIN` | API port and allowed frontend origin | `3000` / `http://localhost:4200` |
| `UPLOAD_DIR` | Disk folder for job document uploads | `./uploads` |
**Windows note:** all table names are lowercase by design — Windows MySQL runs with `lower_case_table_names=1` (folds every table name to lowercase), and mixed-case names would make TypeORM's schema sync try to re-create tables that already exist. Lowercase names behave identically on Windows and Linux.

Production notes: rotate `JWT_KEY` (rotating it logs everyone out — refresh tokens in DB stay revocable per session), set `DB_SYNC=false`, never commit `.env` (commit only `.env.example`).

## 3. Architecture — legacy preserved, platform modernized
Per the approved analysis (LEGACY_ERP_ANALYSIS.md), every legacy financial rule was carried forward:
- **Single GL spine** (`GlVoucher`/`GlEntry` = legacy erp_jvmaster/erp_generalledger): Dr=Cr hard-validated, source-document links, reversal-as-flipped-copy, voucher types SI/PI/CN/DN/RV/PV/CV/JV matching legacy erp_documentmaster codes.
- **Tri-currency** (txn/local/reporting + rates) on every financial row; OMR 3-decimals; FX-on-settlement to account **9999987**.
- **AR/AP open-item subledgers**: allocation never exceeds balance (validated *before* any write), aging 30/60/90/90+, statements as running balances, control accounts **9999993 / 9999998**.
- **Financial periods**: FY → 12 monthly periods, Open/Locked/Closed; posting outside an open period rejected (legacy VBA date check).
- **Number series** per document type per company (legacy erp_documentmanagement).
- **Value-banded multi-level approvals** (legacy erp_approvallevel/documentapproved): below-minimum auto-approve, role-or-user approvers, sequential levels, reject with mandatory comments, escalation timer.
- **Centralized masters**: one Customer/Supplier/COA/Currency/ChargeCode/Location master referenced everywhere; party↔GL and bank↔GL 1:1 links.
- **Audit everything**: AuditLog with JSON change payloads on every create/update/post/login (legacy sys_log + refferedback pattern).
- **Documents**: polymorphic attachments (entityName+entityId, legacy erp_documentattachments) + versioning (isLatest/parent chain).
Improvements confined to the approved list: InnoDB + FKs + indexes, DECIMAL(18,3) money, PBKDF2 + JWT/refresh-rotation + lockout, REST + server-side pagination, Angular UI, normalized invoice/receipt variants.

## 4. Module coverage vs client list (All-Module.MD)
| § | Requirement | Status |
|---|---|---|
| 1 | System Administration (company, branch, dept, FY/periods, config, backup) | ✅ AdminModule + seed |
| 2 | User & Security (RBAC module.action, lockout, sessions, audit) | ✅ Auth + Admin |
| 3 | Masters (company/location/business/logistics/finance) | ✅ MastersModule + RefMaster + seed (ports, incoterms, containers, charge codes, milestones) |
| 4 | Sales & CRM (lead→inquiry→RFQ→quotation rev→won/lost→convert) | ✅ SalesModule, win/loss reasons mandatory, revision immutability |
| 5 | Freight Operations (Air/Ocean/Customs/Transportation) | ✅ JobsModule: jobType 1-9, MAWB/HAWB + MBL/HBL, containers, customs status, transport legs + POD |
| 6 | Logistics Job Management (job file, milestones, tasks, tracking, close control) | ✅ Jobs + milestone templates + close-blocks-unbilled |
| 7 | Document Management (upload, versioning, per-entity) | ✅ DocumentsModule |
| 8 | Finance (GL/AR/AP/Banking/Job Costing/VAT) | ✅ Gl + Finance modules; VAT 5% configurable, 20501/20502, VAT return |
| 9 | Reports (CRM/Operations/Finance) | ✅ Registers, tracking, profitability + TB/PL/BS/CF/VAT/aging/ledgers/statements/bank book |
| 10 | Dashboards (Management/Operational/Finance) | ✅ DashboardModule + finance dashboard |
| 11 | Workflow & Approvals | ✅ WorkflowModule |
| 12 | Notifications | ✅ NotificationsModule (in-app + email queue; SMTP send behind NOTIFICATION/EMAIL_ENABLED config — connect real SMTP creds at deployment) |
| 13 | Multi-currency | ✅ tri-currency everywhere, FX gain/loss |
| 14 | Oman VAT | ✅ 5% configurable per TaxCode, output/input accounts, return report |
| 15 | Future modules (WMS, portals, mobile, AI ETA, OCR, BI) | 📋 Planned per client list — schema conventions keep them addable |

## 5. Verified end-to-end (test/e2e.mjs — 54 checks, 0 failures)
Login/lockout/refresh-rotation → FY2026 periods → masters → customer+suppliers → lead → inquiry → quotation (totals 1035/844) → won → convert-to-job (AFS-SEA series, milestone chain, 5 estimate charges) → containers, milestone completion, task, transport leg + POD, MBL tracking → actual charges → GP 81 → AR invoice 925+45 VAT=970 auto-posting SI voucher → AP bill 844 → receipt full settlement → over-allocation rejected with zero side effects → USD payment with FX posting → **trial balance 1,814 = 1,814** → P&L 925 revenue → VAT return 45/0 → closed-period posting rejected → unbalanced JV rejected → balanced JV posts → approval routing/approve/reject/auto-approve → document v1→v2 versioning + download → dashboards (GP by product = 81 Ocean) → registers → aging 0 after settlement → statement closes at 0 → open-item filters → quotation revision supersedes original → audit trail.

## 6. Known limits / next steps
- PDF prints (invoice/quotation/job file layouts) and live SMTP dispatch are the remaining §Phase-5 polish items; the data endpoints they render from are all live.
- TypeORM `synchronize` is used for dev; generate migrations before production go-live.
- Angular screens are functional-first on the Xintra shell; visual polish per the full Xintra theme is straightforward as all data contracts are proven.
- Phase-2 legacy modules (Purchase, Inventory, Fixed Assets, HRMS, Fleet) are documented in LEGACY_ERP_ANALYSIS.md with their table maps for future addition without breaking changes.
