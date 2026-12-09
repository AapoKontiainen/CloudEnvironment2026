# Assignment 7 — Example answers (theory)

**Do not submit these.** They are training for the exam, and they are useful knowledge in the software industry. Answer the questions in [questions.md](questions.md) **in your own words first**, then open this file and compare.

A few sentences is enough. You will be asked to explain why a stopped database still costs money, what a Forecasted budget alert needs before it can fire, and why the quiet-hours rule suppresses notifications instead of disabling the alert rules.

The € figures below are from the course staff's test run (France Central, pay-as-you-go list prices, November 2026, read from the public [Retail Prices API](https://learn.microsoft.com/en-us/rest/api/cost-management/retail-prices/azure-retail-prices)). Yours will differ by region and by date — the *method* is what you are graded on.

---

## The cloud billing model

### Question 1: CapEx vs. OpEx — for a developer

**See:** Guided section A and [Cost Management wiki — CapEx vs. OpEx](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#capex-vs-opex--miksi-pilvilasku-on-erilainen).

**CapEx** is buying capacity up front (a server, sized once, paid once, written off over years). **OpEx** is renting capacity by the hour and paying for what exists each month. The shift matters to a developer because in the cloud *the code decides the bill*: `sku: 'B1'` in `main.bicep`, `az postgres flexible-server create`, the `retentionInDays` of a workspace — each one is a purchase order nobody in finance ever sees. Examples of purchasing decisions you made in this course: scaling the plan F1 → B1 (Assignment 2), creating the PostgreSQL server (Assignment 3), choosing 30-day retention for Log Analytics (Assignment 6), adding an availability test from five locations (Assignment 6).

### Question 2: Provisioned ≠ used, stopped ≠ deleted

**See:** Step 1 and [wiki — how the bill is born](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#miten-azure-lasku-syntyy-mittarit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#how-an-azure-bill-is-born-meters)).

**Provisioned ≠ used:** the App Service plan B1 bills about 0,016 €/h (Linux, France Central) for *existing*, 24/7, whether it serves one request or a million. Zero traffic, full price. **Stopped ≠ deleted:** the PostgreSQL server's compute meter (B1ms, ≈ 0,017 €/h) stops when the server is stopped, but its storage meter (32 GB × ≈ 0,12 €/GB/month ≈ 3,8 €/month) and backup storage keep running. The resources that bill while the whole app is idle: the plan (always), the database storage (always), the database compute (while started), the availability test (every 5 minutes from five locations, idle or not), and the metric alert rules (fixed monthly price, beyond the free ones).

### Question 3: The stopped server's meter

**See:** Step 1, Assignment 4 (resurrection from Bicep).

The **storage** meter keeps running (and backup storage above the free allowance): the data has to live somewhere even when nothing is computing. The only way to bring a resource to exactly zero is to **delete** it. That is acceptable in your setup because the environment is defined in Bicep and delivered by the pipeline: delete the resource group on Friday, redeploy on Monday, and only the data is lost — which in a course environment is seeded test data. In a real project you would export the database first (or accept the storage cost as the price of keeping the data).

## Cost analysis and allocation

### Question 4: The 8–24 hour lag

**See:** Step 2 and [wiki — Cost analysis (the lag note)](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#cost-analysis--näkymän-tehokäyttö) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#getting-the-most-out-of-cost-analysis)).

Example mistake: a team scales up on Monday morning for a load test, looks at Cost analysis on Monday afternoon, sees "nothing changed", concludes the bigger SKU is cheap, and leaves it running for a week. The real numbers appear Tuesday. The **Forecasted** budget alert partially compensates because it extrapolates the *trend* of the data that has arrived: once Tuesday's spike is in, the month-end projection jumps and the alert fires days before the Actual threshold would — you learn about the overspend on day 2, not day 20. It does not remove the lag, it shortens the time between the mistake and the warning.

### Question 5: The tag chain

**See:** Step 3, Assignment 4 (`var tags` in `main.bicep`) and [wiki — tags](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#tagit-kustannusten-kohdistamisessa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#tags-for-cost-allocation)).

The chain: `main.bicep` defines one `tags` object (`Course`, `Environment`, `Owner`, `ManagedBy`) → every resource in the template gets `tags: tags` → the pipeline deploys the template, so every deployment reapplies the same tags → Cost analysis can group by `Course` or `Environment` and attribute every euro. The mechanism keeps the tags consistent because nobody types them: a resource cannot exist in your resource group without passing through the template. In an organization that skipped it, the "untagged" bucket is the biggest bar in the chart — hundreds of resources created by hand, in the Portal, by people who have left — and the monthly finance meeting turns into archaeology.

### Question 6: Cost spike date + git log

**See:** Step 3 (daily granularity) and [wiki — Accumulated vs. Daily](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#accumulated-daily-ja-kaksi-ennustetta) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#accumulated-daily-and-the-two-forecasts)).

Daily cost is a time series of *what existed each day*; `git log` on `main` is a time series of *what you changed and when*. Lining them up turns "costs went up around the 12th" into "the PR that scaled the plan to B1 merged on the 12th at 14:05". The property that makes the git log reliable is that **every environment change goes through a PR into `main` and the pipeline deploys from `main`** (branch protection, Assignment 5): there is no other path to Azure, so the commit history is the complete change history. Hand-made Portal changes would break the pairing — which is one more argument against them.

## Budgets and alerts

### Question 7: Actual vs. Forecasted

**See:** Step 5 and [wiki — budgets](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#budjetit-ja-hälytykset) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#budgets-and-alerts)).

An **Actual** alert compares money already spent this period to the threshold: it fires after the fact. A **Forecasted** alert compares Azure's month-end *projection* (current spend extrapolated along the recent trend) to the threshold: it is the early-warning system. To produce the projection Azure needs some days of consumption history in the period; a brand-new budget or a mostly idle month may never project above the limit, which is correct behaviour, not a bug. In the staff run the budget showed a forecast within minutes of creation (based on the two days of history that already existed) while *current spend* still read 0 — the lag again.

### Question 8: Budget alert vs. Http5xx alert

**See:** Step 5, Assignment 6 Step 13.

| | Budget alert | Http5xx metric alert |
|---|---|---|
| Evaluated | A few times per day, on cost data that is 8–24 h old | Every minute, on a 5-minute window of near-real-time metrics |
| A "fire" means | Spending (or its forecast) crossed a share of a monthly limit | The app returned server errors in the last 5 minutes |
| Correct reaction | Open Cost analysis, find the driver, decide (scale down, stop, delete, raise the budget consciously) — a decision within days | Open Failures, find the exception, fix the dependency — an action within minutes |
| Protects against | Slow bleed: an oversized SKU, a forgotten resource | Outage: the service is broken right now |

Same transport (e-mail from `azure-noreply`), completely different clocks.

### Question 9: Why a budget never stops anything

**See:** Step 5 reminder and [wiki — a budget never stops anything](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#budjetit-ja-hälytykset) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#budgets-and-alerts)).

A budget is a *watchdog*, not a circuit breaker, because Azure cannot know which of your resources is safe to kill. Scenario: an e-commerce site on Black Friday crosses 100 % of a budget set in a quiet month. A hard stop would take the site down at the moment it earns the most — the lost revenue dwarfs the overspend. Other examples: a hospital system, a database whose deletion loses data. The *reaction* has to be a human (or an automation you wrote with full knowledge of the system, like the nightly stop that targets exactly one server you chose).

## Rightsizing and cost design

### Question 10: Your rightsizing decision

**See:** Steps 9–10 and [wiki — Always On and the F1 quota](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#ominaisuuskynnykset-always-on-ja-f1n-kiintiö) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#feature-thresholds-always-on-and-the-f1-quota)).

Staff run: the plan's CPU average stayed around 10 % with spikes to 99 % only at deploy time — but memory averaged about 70 % of B1's 1,75 GB with maxima above 90 %. F1 offers 1 GB, so the capacity question is not a clear yes: the .NET runtime plus the App Insights SDK already occupies most of what F1 would give. The feature floors that mattered: **Always On** (without it the app sleeps and the availability test's first request after a quiet spell times out — flapping alerts), **scale-out** (the Assignment 2 experiment, still demoed), and F1's **60 min/day compute quota** (the availability test alone calls the app 1 440 times a day). Decision in the staff run: stay on B1 while the course runs, drop to F1 the day the monitoring is torn down — and watch memory after the drop. (When the staff did drop, the deployment refused until Always On was switched off by hand: the feature floor is enforced by the platform, not just by your reasoning.) The general rule: "cheapest SKU that fits the CPU graph" is incomplete because (a) CPU is rarely the first ceiling — memory was, here — and (b) tiers differ in **features**, not only in muscle — the cheapest tier that satisfies both the measured load *and* the feature floor is the right one, and the floor is a real thing (B1ms is already the smallest PostgreSQL tier, so there is nothing to drop to).

### Question 11: Steady vs. spiky traffic

**See:** Exercise 3.

In a **provisioned** model (App Service plan) you pay for *time*: the instance exists 730 hours a month at a fixed hourly price, regardless of requests. In a **consumption** model (Functions Consumption plan, Container Apps consumption) you pay for *executions and execution-seconds*, with a free grant each month. At ~100 requests/day the consumption model costs essentially nothing while B1 costs its full ≈ 12 €/month; at ~100 requests/minute (4,3 million a month) the executions add up while B1 still costs the same 12 € — the fixed price becomes the bargain. The answer flips because one bill scales with *time* and the other with *work*: steady, dense traffic favours paying for time; sparse or spiky traffic favours paying for work. Zero traffic for a month makes the difference brutal: B1 ≈ 12 €, consumption ≈ 0 €.

## Automation and operations

### Question 12: Reusing the OIDC identity + the state check

**See:** Step 11, Assignment 5 section F and [wiki — cron, UTC and best effort](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#github-actions-schedule-cron-utc-ja-best-effort) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#github-actions-schedule-cron-utc-and-best-effort)).

A scheduled run executes on the **default branch** (`main`), so GitHub issues the workflow a token whose subject is `repo:<owner>/<repo>:ref:refs/heads/main` — exactly the subject the deploy pipeline's federated credential already trusts. No new credential, secret or Entra ID change is needed; `permissions: id-token: write` in the new workflow file is the only requirement (the staff run proved it with a real `schedule`-triggered run). Without the state check, the second night in a row — or any manual run while the server is already stopped — would call `stop` on a stopped server, the CLI would return an error, and the run would go red; you would get a failure e-mail for a non-problem every night. With the check the workflow is idempotent: it converges to "stopped" from any starting state and reports "nothing to stop" instead of failing.

### Question 13: Suppress notifications vs. disable the alert rules

**See:** Step 12 and [wiki — alert processing rule](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#hälytysten-vaimennus-alert-processing-rule) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#alert-suppression-the-alert-processing-rule)).

An alert processing rule with *Suppress notifications* leaves the alert rules evaluating and the alerts **firing and being recorded** in Monitor → Alerts; it only removes the action groups for the window, so no e-mail or push goes out. Disabling the rules instead stops evaluation: nothing fires, nothing is recorded. What is preserved by suppression: the truth (the history shows the database was down every night from 20:00, and would show a *real* incident that happened to start at 21:00). What is protected: your inbox, and with it your reflex to read alerts. What you lose with the disable shortcut: you must remember to re-enable every morning (an automation you now have to build and monitor), and during the window you are blind — a genuine outage at 23:00 looks exactly like the planned stop. Alert fatigue comes from alerts that carry no information; a nightly e-mail about a stop you scheduled yourself is the purest example. Suppression removes the noise without removing the signal.

---

## Worked examples for the written deliverables

These are the course staff's answers to the parts of the assignment that are written, not screenshotted. Use them to calibrate the level of detail.

### Step 1 — meters and list prices (France Central, EUR, pay-as-you-go)

| Resource | Meter | List price | ≈ €/month (730 h) |
|----------|-------|-----------|-------------------|
| App Service plan B1 (Linux) | instance hour | 0,0162 €/h | **11,8** |
| PostgreSQL B1ms compute | vCore hour | 0,0171 €/h | **12,5** while started; 0 while stopped |
| PostgreSQL storage 32 GB | GB/month | 0,1194 €/GB | **3,8** — stopped or not |
| PostgreSQL backup storage | GB/month | 0,0898 €/GB | 0 — the backup allowance equals the provisioned storage |
| Log Analytics ingestion | per GB | 2,48 €/GB, first 5 GB/month free | 0 for a course app (megabytes) |
| Availability standard test | per execution (list price) | 0,0006 € | 5 locations × every 5 min = 43 200 executions ≈ **26 at list price** — but the staff run's first full day showed **no web-test line** in the bill; treat it as "check your own Cost analysis" |
| Metric alert rules (2) | per monitored time series/month | 0,0898 €, first 10 free | 0 |
| **Total, database always on** | | | **≈ 28 € + the availability test** |

The two surprises for most students: the database costs *more* than the app (compute + storage vs. compute only), and the availability test — "a free-looking tick box" — has a per-execution list price that could rival the plan. Whether it is actually billed is exactly what Cost analysis is for.

### Step 8 — cost analysis (staff run, written form)

**Where the money goes (month to date, resource group scope):** 1) PostgreSQL Flexible Server — about 70 % of the total, compute hours while the server was started plus storage; 2) App Service plan B1 — the remainder once the plan was scaled from F1 (before that: 0 €); 3) everything else (storage account, Log Analytics, App Insights) rounds to zero at course volumes. The daily view shows the database line dropping to the storage floor on the days the server was stopped.

**Savings proposals:** (a) *Stop the database outside working hours* — nightly stop 18:00 → 05:00 UTC removes 11 of 24 compute hours ≈ 5,7 €/month, trade-off: no nighttime availability (fine for a course, fatal for a service). Done: section F. (b) *Drop the plan to F1 after the monitoring assignment* ≈ 11,8 €/month, trade-off: lose Always On and scale-out, availability test may flap. Deferred until the course ends. (c) *Reduce the availability test to 1 location or 15-minute frequency* — 43 200 → 2 880 executions/month, ≈ 24 €/month if the per-execution price holds, trade-off: slower detection, no multi-region evidence. Decision: 15 minutes from 3 locations as a compromise.

**AI correction:** the AI's first draft quoted the B1 plan at "about 13 $/month (Windows)" — the environment is Linux, 0,0162 €/h ≈ 11,8 €, which the Retail Prices API confirmed. It also called the availability test "free" — the API lists a per-execution meter, so the claim was marked *unverified* rather than accepted; the first day's bill showed no such line, so the AI may turn out right for the wrong reason.

### Exercise 1 — the production quote (list prices, France Central)

| Line | Course environment | Production quote |
|------|-------------------|------------------|
| App Service plan | B1 Linux ≈ 11,8 € | S1 Linux 0,0808 €/h ≈ **59 €** (P0v3 is in the same range; both bring Always On, slots and autoscale) |
| PostgreSQL compute | B1ms ≈ 12,5 € | General Purpose 2 vCore 0,1849 €/h ≈ 135 €, **× 2 with zone-redundant HA ≈ 270 €** |
| PostgreSQL storage | 32 GB ≈ 3,8 € | 128 GB ≈ 15 €, × 2 with HA |
| Log Analytics | free tier | 5 GB/month, first 5 GB free → ≈ 0 €; 10 GB ≈ 12 € |
| Availability tests | 1 | 2 |
| **Order of magnitude** | ≈ 30 € | **≈ 350–400 €/month — roughly 12 ×** |

The line that grew the most is the database: two vCores instead of a burstable one, *and a second server you never log in to* — HA is a standby replica in another availability zone, so you pay the compute twice to survive a zone failure. The production-scale lever that does not exist at course scale: **reservations / savings plans** — committing to 1 or 3 years of a given compute amount in exchange for roughly 30–60 % off; the commitment is the price (you pay whether you use it or not), which is exactly the opposite of the stop/start flexibility this assignment exploited.

### Exercise 3 — cost shapes (staff comparison)

| Load | App Service B1 (provisioned) | Functions Consumption (executions + GB-s) | Container Apps consumption (vCPU-s + GiB-s, scale to zero) |
|------|------------------------------|-------------------------------------------|------------------------------------------------------------|
| ~100 requests/day (3 000/month) | ≈ 12 € — fixed | ≈ 0 € — inside the free grant (1 million executions, 400 000 GB-s) | ≈ 0 € — inside the free grant (180 000 vCPU-s, 360 000 GiB-s) |
| ~100 requests/minute (4,3 M/month) | ≈ 12 € — still fixed | executions above the grant ≈ 0,6 €, plus GB-seconds that depend on how long each request runs and how much memory it holds — a few € for a fast API, far more for a slow one | depends almost entirely on whether replicas stay warm: a replica that never scales to zero costs ≈ 0,25 vCPU × 730 h ≈ 30 € and up |
| Zero traffic for a month | ≈ 12 € | 0 € | 0 € (scale to zero) — unless `minReplicas` is 1 |

Conclusion: at sparse traffic the consumption models win because you pay for *work* and the work rounds to nothing; at steady, dense traffic the provisioned plan wins because its price is capped and the per-execution bill keeps growing; the answer flips because one meter counts *hours* and the other counts *invocations and resource-seconds*. The two most common AI errors to audit: quoting Functions' free grant in the wrong unit (it is per *month*, per subscription) and assuming Container Apps scales to zero by default (it does only if `minReplicas` is 0, and a cold start follows). Connect it to Step 1: B1 is "provisioned ≠ used" in its purest form.
