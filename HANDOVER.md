# MAGSUN FARMS platform: handover

This is the written handover for running the farm platform. Keep it up to date when anything changes. Everything in it that depends on a person, an account or a decision is marked **to confirm** until it has been filled in.

## 1. What the platform is

A web app (one page, works on a phone or laptop, and keeps working without signal) that records the daily running of the farm: daily checks, mortality, eggs, medicines, vaccines, feed, weights, flocks, sales, customers, payments, suppliers, and accounts. Records go to a hosted database and wait on the phone until they can be uploaded when signal returns.

## 2. Where things live

| Item | Where | Who controls it |
|---|---|---|
| The app (code) | GitHub repository `ofefit/poultry-farm-platform`, branch `main` | Owner: **to confirm** |
| The live app | https://ofefit.github.io/poultry-farm-platform/ (GitHub Pages, from `main`) | Same as the repository |
| The database | Supabase project `poultry-farm` (reference `wqfkdpvdvpyacjhizpjc`) | Owner: **to confirm** |
| The database plan | Free plan at the time of writing. Paid plan with daily backups before go-live. | Owner |
| Connection settings | `config.js` in the repository. It holds only the **publishable** key. | Never put a service or secret key in this repository |

**Rule:** the owner is the only person with the Supabase and GitHub logins, and their recovery details are kept in a sealed envelope at the office: **to confirm**. A second administrator is named in section 9.

## 3. Roles

The app shows each role only the tabs it needs. The database enforces the same rules, so a user cannot do more by using the screens differently.

| Role | Who | What they can do |
|---|---|---|
| admin | Owner (Syrene) | Everything, including staff logins and user roles |
| manager | Farm managers | Operations: flocks, feed store, handlers, corrections, monthly report, can correct records |
| director | Operations director | Read finance, reports and the owner dashboard; does not record money |
| accountant | CFO | Money, suppliers, payments, accounts, prices; records payments |
| handler | Coop handlers | Daily recording: checks, mortality, eggs, medicine, weighings, stock counts, egg losses |
| auditor | Internal check | Read-only, including history |

Staff records are kept under their own login. Corrections are made by a manager or admin, and every change is in the History tab.

## 4. Daily routine

1. **Morning:** open the app on the Today tab. Work through the alerts: missing checks, temperatures out of range, withdrawals still running, vaccines due, stock counts due, supplier payments due.
2. **Daily round:** record all coops on one screen (temperatures, feed, water, mortality, eggs).
3. **Weekly:** stock counts (ingredients and eggs), hen and egg weighings, broiler weighings. The Payments due tab shows what to pay this week.
4. **Monthly:** check the Owner dashboard, reconcile the bank and mobile money accounts against the statements, and export the month's CSV reports to the backup folder (section 6).

## 5. Adding a staff member

1. In the Supabase dashboard, create the user under Authentication with an email and a temporary password. Send the password securely.
2. In the app, open the Users tab (admin) and add the staff member with their email, full name, phone and role.
3. Ask them to sign in and change the password.

To remove access, use Deactivate on the Users tab. Do not delete the user, so their past records stay linked to them.

## 6. Backups

- Until the database is on a paid plan with daily backups, export every month: the monthly report, sales, receivables, payments, supplier purchases, the money report, and the flocks list. Use the Export CSV buttons. Save the files in a dated folder on a second device.
- The app shows a backup reminder when the database is close to its size limit, and reminds you to export every 30 days.
- Before any change to the database (a new SQL file), export the affected tables first.

## 7. Running SQL (changing the database)

Changes to the database are made by running SQL files in the Supabase SQL Editor, one at a time, in this order. Each file can be run again safely.

1. `sql/farm_phase1_schema.sql`
2. `sql/phase1b_handlers_flocks.sql`
3. `sql/phase1c_audit_history.sql`
4. `sql/phase1d_handler_assignments.sql`
5. `sql/phase1e_backup_support.sql`
6. `sql/phase1f_feed_store.sql`
7. `sql/phase1g_vaccine_schedule.sql`
8. `sql/phase2_sales_receivables.sql`
9. `sql/phase3a_money.sql`
10. `sql/phase3b_petty_cash.sql`
11. `sql/phase3c_admin_users.sql`
12. `sql/phase3d_feed_mill.sql`
13. `sql/phase3e_ingredient_counts.sql`
14. `sql/phase3f_waste.sql`
15. `sql/phase3g_broiler_weighing.sql`
16. `sql/phase3h_weighing_age.sql`
17. `sql/phase3i_layer_weights.sql`
18. `sql/phase3j_flock_plans.sql`
19. `sql/phase3k_suppliers.sql`
20. `sql/phase3l_supplier_credit.sql`
21. `sql/phase3m_checks_and_log.sql`
22. `sql/phase3n_egg_stock_and_bird_check.sql`

Each run is recorded in the `schema_log` table. To see what has run, use: `select * from schema_log order by file_name;`

To check the security of the database, run: `select * from v_table_security;`. Every table should show OK. Anything else needs fixing before it's used.

**Test data** (`sql/test_data_*.sql`): fictional records, with names marked `TEST -`. Never run these on the live database except as part of a deliberate test. Clear them with `sql/test_data_cleanup.sql` before go-live.

## 8. Staging: testing changes before they reach the farm

Changes should be tested on a copy before they go live. Set up the staging copy once:

1. **Database:** in Supabase, create a second free project called `poultry-farm-staging`. In its SQL Editor, run the 22 files in section 7 in order, then `sql/test_data_seed.sql`.
2. **App:** create a second GitHub repository, `poultry-farm-platform-staging`, and copy the code into it. Edit its `config.js` so the Supabase address and publishable key are the staging project's. Turn on GitHub Pages for that repository from `main`.
3. **Workflow:**
   - Make a change in the main repository on a branch and test it on the staging app with the staging database.
   - Run the checks: sign in as each role, record one of each daily entry, check the dashboard, check the balances.
   - Only when it works, merge to `main` and run the SQL on the live project (after exporting the affected tables).

Never change the live database directly to test something.

## 9. Key people and decisions

| Role | Name | Contact |
|---|---|---|
| Owner and administrator | Syrene | **to confirm** |
| Second administrator (to be named) | **to confirm** | **to confirm** |
| Farm manager | **to confirm** | **to confirm** |
| Accountant (CFO) | **to confirm** | **to confirm** |
| Chief operations / director | **to confirm** | **to confirm** |

Decisions that shape the system, and why:

- Staff record stock counts without seeing the expected figure, so that a count is an honest check.
- Withdrawal periods for medicines are a warning, not a block. Overrides are kept in the records.
- Corrections are made by managers and admin only, and every change is kept in History.
- Costs count on the date they are bought. A credit purchase shows as a cost when bought, and reduces the cash only when paid.

## 10. Known limits

- Gross margin is not profit. Labour, depreciation and owner drawings are not yet in the profit view.
- Cheques are recorded on the date paid, not the date they clear.
- Cost per egg and cost per broiler are approximate: shared costs are split by birds placed.
- The lay % and hen counts are estimates from placed numbers, deaths and removals.
- Dressed broilers are sold by weight and are not matched to removals.
- Payroll, SSNIT and PAYE are planned for a later phase.

## 11. Data protection

The platform holds staff contact details and customer details. Under the Data Protection Act 2012 (Act 843), the business must have a privacy notice for staff and customers, keep only the data needed, control who can see it, and check whether it must register as a data controller. **To confirm:** privacy notice drafted and registration status checked.
