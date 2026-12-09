# Assignment 7: Cost management — the meter is always running

Welcome to the seventh assignment! Your environment now builds, deploys, and monitors itself. One dimension is still invisible: **money**. Every architecture decision you have made — the B1 plan, the PostgreSQL server, the Log Analytics workspace, even the alert rules — has a price, and in the cloud the meter runs whether you are watching or not. This assignment teaches you to **read your bill before it arrives**: analyze where the money goes, sharpen your budget alerts, do an AI-assisted cost analysis with real savings proposals, and finally build **automated shutdown** so saving does not depend on human memory.

The exercise proceeds **step by step**: how a cloud bill is born, cost analysis on your own data, budget refinement, AI analysis, rightsizing with evidence, and shutdown automation. Type everything **yourself** — every step is explained: what it does and why.

> **Course principle, closing the loop:** the very first thing you built in Assignment 1 was a budget alert — before any app existed. Now, six assignments of resources later, that budget has real numbers to watch. This assignment is where the day-one safety net becomes an actual skill.

> **Cost note (of course):** this assignment mostly *removes* cost. The only additions are free: cost views, budget thresholds, one scheduled workflow, one alert processing rule.

The pictures in this assignment come from the course staff's test run (names `ture08`, region France Central, a few days of consumption). Yours will show your own names and your own numbers — the *shape* of each view is what matters. Portal views (Cost analysis, the budget, the plan's metrics, the processing rule) have CLI cross-checks next to them, so you can always confirm what the Portal draws.

---

## Additional material

<details>
<summary><strong>Show section</strong></summary>

**Theory materials** (Finnish, with an English version linked at the top of each page where one exists):
- [Azure Cost Management](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md)) - Meters, budgets, tags, rightsizing, hidden costs — **read this first**
- [Azure Monitor and Application Insights](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Monitoring-and-Application-Insights.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Monitoring-and-Application-Insights.md)) - The metrics rightsizing is based on
- [CI/CD](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md)) - The pipeline that will now also save you money
- [Azure Database for PostgreSQL](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#stop-start-ja-kustannusten-hallinta) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#stop-start-and-cost-management)) - Stop/start, pricing tiers, the 7-day auto-restart
- [Azure App Service](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/App-Service.md#app-service-plan--hintataso-ja-resurssit) *(Finnish)* - The SKU ladder and what each tier drops
- [Bicep — tag standard](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Bicep.md#kuvio-2-tagi-standardi) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Bicep.md#pattern-2-tag-standard)) - Where the tags Cost analysis groups by come from
- [Infrastructure as Code — idempotency](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Infrastructure-as-Code.md#idempotenssi) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Infrastructure-as-Code.md#idempotency)) - The property your stop workflow must have

**External links:**
- [Cost analysis quickstart](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/quick-acm-cost-analysis)
- [Budgets tutorial](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/tutorial-acm-create-budgets)
- [Azure Pricing Calculator](https://azure.microsoft.com/en-us/pricing/calculator/)
- [GitHub Actions: schedule trigger](https://docs.github.com/en/actions/writing-workflows/choosing-when-your-workflow-runs/events-that-trigger-workflows#schedule)
- [Alert processing rules](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-processing-rules)
- [Azure Retail Prices API](https://learn.microsoft.com/en-us/rest/api/cost-management/retail-prices/azure-retail-prices) - List prices as JSON, no login — the fact-checker for every € claim in this assignment
- [Cost Management query API](https://learn.microsoft.com/en-us/rest/api/cost-management/query/usage) and [`az rest`](https://learn.microsoft.com/en-us/cli/azure/use-azure-cli-rest-command) - The endpoint behind Cost analysis, and how to call any Azure API from the CLI
- [JMESPath in the Azure CLI](https://learn.microsoft.com/en-us/cli/azure/use-azure-cli-query) - The `--query` syntax every CLI snippet here uses
- [`az monitor metrics list`](https://learn.microsoft.com/en-us/cli/azure/monitor/metrics#az-monitor-metrics-list) - Intervals and aggregations for the rightsizing evidence
- [App Service limits](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/azure-subscription-service-limits#app-service-limits) - The F1 quota and the feature table per tier
- [crontab.guru](https://crontab.guru/) - Read a cron expression in plain English
- [Windows time zone IDs](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/default-time-zones) - `FLE Standard Time` and friends
- [PostgreSQL Flexible Server high availability](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/concepts-high-availability) and [Reservations vs. savings plans](https://learn.microsoft.com/en-us/azure/cost-management-billing/savings-plan/decide-between-savings-plan-reservation) - For the production quote in Exercise 1

</details>

---

## What do you need?

<details>
<summary><strong>Show section</strong></summary>

- The full environment from [Assignment 6](../06-Monitoring-and-Alerts/README.md): app + database + monitoring + alerts, deployed by your pipeline
- The **budget from Assignment 1** (`budget-cloud26-<your-name>`)
- The environment should have been **running for at least a day or two** — cost data lags 8–24 hours, so a freshly resurrected environment has nothing to analyze yet
- Azure CLI, signed in — the CLI snippets in this assignment use the course variables, set them once per terminal:

```powershell
$YourName       = "<your-name>"
$ResourceGroup  = "rg-cloud26-$YourName-dev"
$SubscriptionId = az account show --query id --output tsv
$Scope          = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroup"
```

</details>

---

## What are we building?

<details>
<summary><strong>Show section</strong></summary>

```
   YOUR RESOURCE GROUP                 COST MANAGEMENT
  ┌────────────────────┐
  │ App Service plan   │──┐   ┌─────────────────────────────────┐
  │ PostgreSQL server  │──┤   │ Cost analysis                   │
  │ Log Analytics      │──┼──►│  by resource / by tag / daily   │──► CSV ──► AI analysis
  │ App Insights       │──┤   └─────────────────────────────────┘    + savings proposals
  │ Availability test  │──┤   ┌─────────────────────────────────┐      (verified by YOU)
  │ Alert rules        │──┘   │ Budget: 50/80/100 % Actual      │
  └────────────────────┘      │        + 100 % Forecasted ──📧 │
           ▲                  └─────────────────────────────────┘
           │ az postgres flexible-server stop
  ┌────────┴─────────────────┐      ┌───────────────────────────┐
  │ GitHub Actions            │      │ Alert processing rule     │
  │ schedule: every evening   │      │ "quiet hours" — planned   │
  │ (OIDC, same as deploy)    │      │ downtime ≠ incident       │
  └───────────────────────────┘      └───────────────────────────┘
```

**Target state at the end of the assignment:**

1. You can say **which resource costs what** in your environment, and prove it with Cost analysis views
2. The budget has **Actual and Forecasted** thresholds, and you have seen the cost views it draws from
3. You have an **AI-assisted cost analysis** of your own consumption data with 2–3 savings proposals — each verified against the pricing calculator or your own data
4. A **rightsizing decision** exists, justified by monitoring data, not guesses
5. Every evening a **scheduled workflow stops the database**, and an **alert processing rule** keeps the planned downtime from paging you

</details>

---

## What do you return?

<details>
<summary><strong>Show section</strong></summary>

**All returns go to the Learn platform.** Submit only screenshots plus one short answers document — no code, no Bicep, no workflow files. Collect the items as you go; the same list is repeated under *Submission* at the end.

- [ ] Screenshot: Cost analysis **grouped by resource** (Step 3)
- [ ] Screenshot: Cost analysis **daily granularity**, with the day a cost change happened visible (Step 3)
- [ ] Screenshot: budget with its alert conditions — Actual 50/80/100 % **and Forecasted 100 %** (Step 5)
- [ ] Your cost analysis with 2–3 verified savings proposals, including the AI correction (Step 8 — in your answers document)
- [ ] Screenshots: plan CPU and memory metrics + your rightsizing decision with justification (Steps 9–10 — in your answers document)
- [ ] Screenshot: a successful **Nightly cost control** run started by the **schedule** (event `schedule`, not `workflow_dispatch`) (Step 11)
- [ ] Screenshot: alert processing rule with its window visible (Step 12)
- [ ] Exercise 1: calculator screenshot + your comparison answers
- [ ] Exercise 2: workflow run screenshots proving stop → night → start → health 200
- [ ] Exercise 3: your audited comparison and conclusion

Theory questions in [questions.md](questions.md) are **not** submitted — they are exam training (try first, then [example-answers.md](example-answers.md)).

</details>

---

# Guided section

## Guided section A — How your bill is born

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

You cannot manage what you cannot decompose. Before opening any tool, predict your own bill — then the tool becomes a way to check your understanding instead of a wall of numbers.

**CapEx vs. OpEx in one breath:** on-premises you buy a server (capital expense, sized once, sunk cost); in the cloud you rent capacity by the hour (operating expense, resized any day, running cost). The upside is flexibility. The downside is that **every developer now makes purchasing decisions daily** — usually without noticing. This assignment makes you notice.

### Step 1: Map your resources to meters

Azure bills by **meters** — a resource is not one price but a bundle of them. Fill in this table for your own environment (the wiki page and the pricing calculator are your sources; rough numbers are fine, thinking is the point):

| Resource | What meters run? | Runs while idle? | Your estimate €/month |
|----------|------------------|-------------------|------------------------|
| App Service plan (B1) | instance hours | **yes** — 24/7, traffic or not | |
| PostgreSQL Flexible Server (B1ms) | vCore hours **+ storage GB + backup** | compute: while started; **storage: always, even stopped** | |
| Log Analytics | ingested GB (first 5 GB/month free) | no | |
| Availability test | test executions | yes | |
| Alert rules (2) | fixed €/rule/month | yes | |
| **Total** | | | |

**Three words the price list speaks.** A **SKU** is the size class you choose for a resource — `F1`, `B1`, `S1` for a plan, `Standard_B1ms` for the database. A **meter** is one billable thing inside that SKU; one resource usually has several (the B1ms server bills compute hours, storage GB-months and backup GB-months separately). The **unit of measure** is what the meter counts in — `1 Hour`, `1 GB/Month`, `1/Execution`. Your bill is the sum of *meter × units × unit price*, and the table above is you listing the meters before Azure does.

📖 **Theory:** [SKU, meter and unit](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#sku-mittari-ja-mittayksikkö) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#sku-meter-and-unit-of-measure)) · [how the bill is born](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#miten-azure-lasku-syntyy-mittarit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#how-an-azure-bill-is-born-meters))

Two facts to internalize while filling it in:

1. **Provisioned ≠ used.** The plan and the database compute bill for *existing*, not for *doing work*. Zero requests, full price.
2. **Stopped ≠ deleted.** Your stopped database still bills for its storage. Only deletion is free — which is exactly why Assignment 4 made the environment resurrectable from Bicep.

**Where do the numbers come from?** The pricing calculator is one source. The other is the **Retail Prices API** — the same list prices as JSON, no login, filterable by region and service. The call below is a plain HTTP GET: `$filter` is an OData expression, `armRegionName` picks your region (the same SKU costs different amounts in different regions), `priceType eq 'Consumption'` means pay-as-you-go prices rather than reservation prices, and `currencyCode=EUR` saves you a conversion. One PowerShell call answers "what does a B1ms hour cost in my region?":

```powershell
$Region = "francecentral"   # your region — az group show --name $ResourceGroup --query location
$Filter = "armRegionName eq '$Region' and priceType eq 'Consumption' and " +
          "((serviceName eq 'Azure App Service' and skuName eq 'B1') or " +
          " (serviceName eq 'Azure Database for PostgreSQL' and contains(skuName,'B1MS')) or " +
          " (serviceName eq 'Azure Database for PostgreSQL' and contains(meterName,'Storage Data Stored')) or " +
          " (serviceName eq 'Azure Monitor' and contains(meterName,'Standard Web Test')))"
(Invoke-RestMethod "https://prices.azure.com/api/retail/prices?currencyCode=EUR&`$filter=$Filter").Items |
  Select-Object productName, skuName, meterName, retailPrice, unitOfMeasure | Format-Table -AutoSize
```

![Retail Prices API output: App Service Basic Plan - Linux B1 0.0162 per hour, PostgreSQL Flexible Server Burstable B1MS 0.0171 per hour, Storage Data Stored 0.1194 per GB/month, Standard Web Test Execution 0.0006 each](images/cli-retail-prices.png)

The course staff's numbers for France Central (November 2026, EUR): B1 Linux 0,0162 €/h ≈ **11,8 €/month**; B1ms 0,0171 €/h ≈ **12,5 €/month** while started; storage 32 GB × 0,1194 ≈ **2–4 €/month** stopped or not (the staff bill showed 0,07 €/day for it, the list price times a provisioned-storage allowance); Log Analytics 0 € under the 5 GB free tier; the two alert rules 0 € (the first ten monitored time series are free). And one line most students do not expect: the Retail Prices API lists the **availability test as a per-execution meter** — five locations every five minutes is 43 200 executions a month at 0,0006 € each, which would be in the same league as the plan. *Would*: on the staff run's first full day the bill showed no web-test line at all, so either the meter lags or it is not applied to that subscription. This is the whole point of section B — the list price is a prediction, the bill is the truth. Fill in your own column, then check it against reality.

📖 **Theory:** [list price vs. bill](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#listahinta-vs-lasku-retail-prices-api) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#list-price-vs-the-bill-the-retail-prices-api)) · [Retail Prices API](https://learn.microsoft.com/en-us/rest/api/cost-management/retail-prices/azure-retail-prices)

**The vocabulary, one line each** — the terms the rest of this assignment uses without stopping; every one is explained again where you first use it:

| Term | One line | Depth |
|------|----------|-------|
| **SKU / meter / unit** | What you pick / what is billed inside it / what it counts in | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#sku-mittari-ja-mittayksikkö) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#sku-meter-and-unit-of-measure)) |
| **List price vs. bill** | The API and the calculator predict; Cost analysis a few days later is the truth | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#listahinta-vs-lasku-retail-prices-api) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#list-price-vs-the-bill-the-retail-prices-api)) |
| **Cost analysis** | The Portal view of actual spend: scope, group by, granularity, download | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#cost-analysis--näkymän-tehokäyttö) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#getting-the-most-out-of-cost-analysis)) |
| **Accumulated vs. Daily** | Month-to-date line vs. one bar per day — "how much" vs. "when did it change" | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#accumulated-daily-ja-kaksi-ennustetta) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#accumulated-daily-and-the-two-forecasts)) |
| **Forecast (two of them)** | The chart's model needs days of data; the budget's `forecastSpend` is cruder and appears earlier | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#accumulated-daily-ja-kaksi-ennustetta) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#accumulated-daily-and-the-two-forecasts)) |
| **Tag / Untagged** | Cost allocation key set by Bicep; resources Azure creates for you have none | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#tagit-kustannusten-kohdistamisessa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#tags-for-cost-allocation)) |
| **Cost query API, `az rest`, `--query`** | The endpoint behind the Portal; a signed HTTP call from the CLI; JMESPath to shape the answer | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#sama-data-komentoriviltä-cost-management-api-ja-az-rest) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#the-same-data-from-the-command-line-the-cost-management-api-and-az-rest)) |
| **Budget: Actual vs. Forecasted** | An e-mail when spend, or the projection of spend, crosses a threshold — never a circuit breaker | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#budjetit-ja-hälytykset) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#budgets-and-alerts)) |
| **Rightsizing** | Matching capacity to *measured* need, one SKU step at a time, features included | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#rightsizing--oikea-sku-oikeaan-tarpeeseen) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#rightsizing--the-right-sku-for-the-real-need)) |
| **Platform metric, Avg vs. Max** | Free per-resource numbers; Avg is the level, Max is the spikes | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#todisteet-planin-cpu--ja-muistimetriikat) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#the-evidence-the-plans-cpu-and-memory-metrics)) |
| **Always On / F1 quota** | Features a cheaper tier drops: a warm process, and 60 CPU-minutes a day | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#ominaisuuskynnykset-always-on-ja-f1n-kiintiö) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#feature-thresholds-always-on-and-the-f1-quota)) |
| **Cron (UTC, best effort)** | GitHub's scheduler: five fields, always UTC, may run late, default branch only | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#github-actions-schedule-cron-utc-ja-best-effort) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#github-actions-schedule-cron-utc-and-best-effort)) |
| **Alert processing rule** | Alerts still fire and are recorded; notifications are suppressed in a window | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#hälytysten-vaimennus-alert-processing-rule) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#alert-suppression-the-alert-processing-rule)) |
| **Time zone ID** | Windows names such as `FLE Standard Time` (Helsinki); follows DST, cron does not | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#hälytysten-vaimennus-alert-processing-rule) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#alert-suppression-the-alert-processing-rule)) |
| **HA, reservation, savings plan** | Production price factors: a standby server, and discounts for a 1–3 year commitment | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#tuotannon-hintatekijät-ha-varaukset-ja-säästösuunnitelmat) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#production-price-factors-ha-reservations-and-savings-plans)) |

</details>

---

## Guided section B — Cost analysis: where did the money actually go?

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

Now check your predictions against reality. Cost analysis is the tool you should open **weekly** for the rest of your cloud career — small surprises caught early stay small.

### Step 2: Open the right scope

Portal → your resource group `rg-cloud26-<your-name>-dev` → **Cost Management** → **Cost analysis**.

**Scope matters:** opened from the resource group, you see course costs only. (Opened from the subscription, you would see everything — useful as a second look, and Assignment 1's Exercise 3 budget watches that level.)

> **Reminder — the data lags:** consumption data updates **8–24 hours behind**. Today's resources appear in tomorrow's numbers at the earliest. If today looks suspiciously cheap, that is the lag, not free cloud.

📖 **Theory:** [Cost analysis: scope, group by, granularity](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#cost-analysis--näkymän-tehokäyttö) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#getting-the-most-out-of-cost-analysis)) · [Cost analysis quickstart](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/quick-acm-cost-analysis)

![Portal Cost analysis, resource-group scope, November: accumulated cost 1,26 €, the 10 € monthly budget drawn as a red dashed line, and a "Forecast unavailable — 3 points is not enough cost training data" tooltip; donuts by service name (Azure Monitor 0,81, PostgreSQL 0,43, App Service 0,02), by location and by resource](images/portal-cost-analysis-accumulated.png)

Two things in the staff picture are worth noticing before you start grouping. The view is **Accumulated** — the month's running total as a rising line — and the budget from Step 5 shows up in it as the dashed line, so the view answers "how far from the limit am I" at a glance. And **Forecast unavailable** is normal in a young resource group: the chart needs more than a few days of data before it draws a forecast line. (The budget's own forecast in Step 5 is a separate, cruder estimate and appears earlier.) [wiki: Accumulated, Daily and the two forecasts](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#accumulated-daily-ja-kaksi-ennustetta) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#accumulated-daily-and-the-two-forecasts))

### Step 3: Three views, three questions

Work through these views and screenshot each:

| View | How | Question it answers |
|------|-----|---------------------|
| **Group by: Resource** | Change the grouping dropdown | Which resource is the top spender? (Expect the PostgreSQL server and the B1 plan to dominate) |
| **Granularity: Daily** | Switch from accumulated to daily bar chart | When did spending change? Find the day you scaled to B1 (Assignment 2) or created the database (Assignment 3) — your `git log` is literally visible in the bars |
| **Group by: Tag → Course** (or Environment) | Group by tag | Whose money is this? This only works because your Bicep tags every resource — try grouping by a tag you did *not* set, and see the "untagged" bucket real teams fight about |

![Portal Cost analysis, Granularity Daily, Group by Resource, 7 Oct – 5 Nov: nothing until 2 Nov, a small bar on 3 Nov, and a tall stacked bar on 4 Nov split between appi-cloud26 (light blue) and pg-cloud26 (dark blue); the legend lists every resource of the group](images/portal-cost-analysis-daily-by-resource.png)

The daily view is your `git log` drawn in euros: the group was empty until the Assignment 1 deploy, the database shows up the day it was created, and the tallest bar is the day the plan was scaled to B1 and the availability test started polling. Hover a bar to see the per-resource split.

![Portal Cost analysis, Group by tag environment: one stacked column series, legend "dev" and "Untagged" — most of the cost under the dev tag, a sliver untagged](images/portal-cost-analysis-by-tag.png)

Grouping by the `environment` tag in the staff run showed an **Untagged** bucket even though Bicep tags everything it creates. The resources Azure created *for* you — the availability web test, the smart-detection rule, the alert rules the Portal wizard made in Assignment 6 — did not inherit the tags. That sliver is harmless here and a real argument in a company with ten teams on one subscription; a tag policy that denies untagged resources is the usual fix. [wiki: tags](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#tagit-kustannusten-kohdistamisessa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#tags-for-cost-allocation))

**The same numbers from the CLI.** Cost analysis is a front end for the **Cost Management query API**, and you can ask it directly — handy for a screenshot, for a script, or when the Portal is slow. Two tools appear here for the first time. **`az rest`** sends a signed HTTP request to any Azure management endpoint using your `az login` token — the way to reach an API when no `az` command exists for it (or the command lives in a preview extension), and the honest view of what the Portal does behind a button. **`--query`** is a JMESPath expression that picks and reshapes the JSON answer before it is printed: `properties.rows` picks a path, `[].{name:name}` projects each array element, `[?x != null]` filters. The request body says *what* to sum: `type: ActualCost` (what was billed), `timeframe: MonthToDate`, `granularity` (`None` for totals, `Daily` for bars) and `grouping` (a `Dimension` such as `ResourceId`, or a `TagKey`). Month to date, one row per resource:

📖 **Theory:** [Cost query API, az rest, --query](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#sama-data-komentoriviltä-cost-management-api-ja-az-rest) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#the-same-data-from-the-command-line-the-cost-management-api-and-az-rest)) · [az rest](https://learn.microsoft.com/en-us/cli/azure/use-azure-cli-rest-command) · [JMESPath in the CLI](https://learn.microsoft.com/en-us/cli/azure/use-azure-cli-query)

```powershell
$Body = @{
  type      = "ActualCost"
  timeframe = "MonthToDate"
  dataset   = @{
    granularity = "None"
    aggregation = @{ totalCost = @{ name = "Cost"; function = "Sum" } }
    grouping    = @(@{ type = "Dimension"; name = "ResourceId" })
  }
} | ConvertTo-Json -Depth 5 -Compress
az rest --method post `
  --url "https://management.azure.com$Scope/providers/Microsoft.CostManagement/query?api-version=2023-11-01" `
  --body $Body `
  --query "properties.rows" --output table
```

The API answers with `columns` and `rows`; the table shows the rows in column order — here `Cost`, `ResourceId`, `Currency`:

![az rest Cost Management query: one row per resource with its month-to-date cost — the PostgreSQL server on top, the storage account at fractions of a cent, the app at zero before the plan was scaled to B1](images/cli-cost-by-resource.png)

Change the grouping to `@{ type = "TagKey"; name = "Course" }` and you get the tag view; `granularity = "Daily"` gives the bars of the daily chart:

![Same query grouped by the Course tag: one row — cost, course, cloud26, EUR — the whole month-to-date cost under one tag value, because every resource carries it](images/cli-cost-by-tag.png)

Compare the totals to your Step 1 estimates. Where were you most wrong? That gap is the lesson — typical surprises are the database costing more than the app, and storage billing while stopped.

</details>

---

## Guided section C — Budget check-up: from day-one guess to informed limit

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

The Assignment 1 budget was set before you knew what anything costs. Now you have real consumption. A budget based on data — with a **forecast** trigger — warns you *before* the limit breaks, not after.

### Step 4: Revisit the budget

Resource group → **Cost Management** → **Budgets** → open `budget-cloud26-<your-name>`.

1. Look at actual spend vs. the limit you guessed in week one. Was your day-one guess high or low?
2. Open **Edit budget** → adjust the amount if it is wildly off (a good course budget sits ~2× your normal monthly spend — tight enough to mean something, loose enough not to cry wolf)

### Step 5: Add the forecast trigger

A **budget** is a watch limit with e-mail notifications: Azure evaluates spend against it a few times a day (hours, not minutes — a different time scale from the metric alerts of Assignment 6) and notifies when a threshold is crossed. It never stops, throttles or deletes anything. Each threshold is either **Actual** (realised spend) or **Forecasted** (Azure's projection of the month-end total), and the notification goes to e-mail addresses and, optionally, the same **Action Group** your alerts use — one place for "whom to tell".

📖 **Theory:** [budgets and alerts](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#budjetit-ja-hälytykset) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#budgets-and-alerts)) · [Budgets tutorial](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/tutorial-acm-create-budgets)

In the budget's alert conditions, ensure you have **both** types:

| Type | Threshold | What it means |
|------|-----------|----------------|
| Actual | 50 % | Half spent — awareness |
| Actual | 80 % | Warning — investigate now |
| Actual | 100 % | Limit crossed — act |
| **Forecasted** | **100 %** | Azure's month-end *prediction* crosses the limit — **you get warned while there is still time to react** |

**Actual vs. Forecasted is the whole point:** an Actual alert reports damage already done; a Forecasted alert is an early-warning radar based on your spending trend. Production teams live on forecasted alerts.

> **Reminder — a budget never stops anything.** It emails. It does not freeze, throttle, or delete resources. The *reaction* is yours — which is why section F automates one.

Check also **Cost Management → Cost alerts**: if any budget threshold has fired during the course, it is listed here. Screenshot the budget with its alert conditions visible.

![Portal Budgets list for the resource group: budget-cloud26-ture08, Monthly, created 1 Nov 2026, expires 31 Oct 2027, Budget 10 €, Forecasted 0,33 €, Evaluated spend 1,26 €, Progress 12,61 %](images/portal-budget-list.png)

The list already tells the story — 12,61 % of the budget evaluated, forecast 0,33 € — but the alert conditions live one click deeper, on the budget itself, which is why the CLI check below is the reliable screenshot.

**Verify from the CLI** that the budget really has four conditions — the Portal form is easy to leave half-saved. Budgets live under the `Microsoft.Consumption` provider and the `az consumption budget` command is a preview extension, so this is `az rest` again (Step 3), this time a GET:

```powershell
az rest --method get `
  --url "https://management.azure.com$Scope/providers/Microsoft.Consumption/budgets/budget-cloud26-$YourName?api-version=2023-05-01" `
  --query "{amount:properties.amount, spent:properties.currentSpend.amount, forecast:properties.forecastSpend.amount, conditions:properties.notifications.*.{kind:thresholdType, threshold:threshold}}" `
  --output json
```

![az rest budget: amount 10, currentSpend 0, forecastSpend 0.12, four conditions — Actual 50, 80, 100 and Forecasted 100](images/cli-budget-show.png)

Notice the two numbers next to the conditions: `currentSpend` is the lagging actual, `forecastSpend` is Azure's projection — in the staff run the forecast had a value minutes after the budget was created, while the actual still read zero. That is the lag and the forecast in one JSON object.

</details>

---

## Guided section D — AI cost analysis: the consumption data speaks

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

The course requires a **short cost analysis with 2–3 savings proposals** — the deliverable every real project's steering group asks for. Consumption data is tabular and explainable: ideal AI material, *if* you audit the numbers. AI is a good analysis structurer and a bad price-list rememberer.

### Step 6: Export your data

In Cost analysis, set granularity to Daily, group by Resource, and click **Download** → CSV. Skim it first yourself: columns, date range, the totals you already know from Step 3. (Never hand AI data you have not looked at — you cannot audit an answer about data you never saw.)

### Step 7: Analyze with AI — then verify

Give the CSV (or paste its rows) to your AI tool:

```
This is the Azure consumption CSV for my student project resource group
(ASP.NET Core app on App Service B1, PostgreSQL Flexible Server B1ms,
Log Analytics + Application Insights, one availability test, two alert rules).

1. Break down the cost drivers: which resources dominate and by how much?
2. Are there anomalies or trend changes in the daily data? What might explain them?
3. Propose exactly 3 savings actions, ordered by impact, with an estimated
   €/month saving for each and the trade-off each one costs me.
```

**Now the part that separates you from a copy-paster** — verify each claim:

| AI claim type | How you verify |
|----------------|----------------|
| "Resource X dominates" | Your own Step 3 view — does the grouping agree? |
| "Saving: ~€Y/month" | [Pricing calculator](https://azure.microsoft.com/en-us/pricing/calculator/) or your own CSV — recompute it |
| "Trade-off is Z" | Think it through: what does the *course* need? (e.g. stopping the DB nightly costs you nighttime availability — fine here, fatal for a real service) |

### Step 8: Write the analysis

Condense into your answers document (this is a graded deliverable, ~half a page):

1. **Where the money goes:** top 3 cost drivers with real numbers from your data
2. **2–3 savings proposals:** action, verified €/month estimate, trade-off, and whether you will actually do it
3. **One AI correction:** at least one place where you corrected, tightened, or rejected something the AI claimed — with your evidence

</details>

---

## Guided section E — Rightsizing: evidence beats instinct

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

**Rightsizing** means matching capacity to *measured* need. You built the measurement system in Assignment 6 — now it pays for itself. The question: is your B1 plan oversized for actual load?

### Step 9: Get the evidence

Portal → App Service **plan** (`plan-cloud26-...`) → **Metrics**:

1. Metric: **CPU Percentage**, last 7 days, aggregation Avg (add Max as a second line)
2. Then the same for **Memory Percentage**

Screenshot both. A course app typically idles at a few percent CPU — you are paying for headroom nobody uses.

![Portal, plan-cloud26-ture08-dev → Metrics, Avg CPU Percentage, last 24 hours: a flat line around 5–10 % with two spikes to 60–70 % at deploy time, a dotted gap over the night where the plan reported nothing, and a 24-hour average of 10,9 %](images/portal-plan-cpu-metrics.png)

The staff chart above is the "last 24 hours" view; yours should use **last 7 days** so a single busy afternoon does not dominate the average. The spikes are deployments restarting the app, not users. The **dotted segments** are hours with no data: the plan was on F1 and the app had been stopped by the daily CPU quota (Step 10 tells that story) — a gap in a metric is itself evidence.

**What you are reading.** CPU and memory percentage are **platform metrics**: Azure records them for every resource for free, with or without an SDK, and for App Service the numbers that matter for pricing live on the **plan**, not the app. **Avg** is the level the app lives at; **Max** is the spikes — on a course app those are deployments and restarts, not users. The decision is made on the average, the spikes tell you whether the peak still fits the smaller tier. From the CLI the same series comes with `az monitor metrics list`; `--interval` accepts fixed steps only (`PT1M` … `PT6H`, `P1D`), so six-hour buckets are the readable choice for a week.

📖 **Theory:** [the evidence: plan metrics](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#todisteet-planin-cpu--ja-muistimetriikat) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#the-evidence-the-plans-cpu-and-memory-metrics)) · [platform metrics](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Monitoring-and-Application-Insights.md#azure-monitor--kokonaisuus) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Monitoring-and-Application-Insights.md#the-azure-monitor-family)) · [az monitor metrics list](https://learn.microsoft.com/en-us/cli/azure/monitor/metrics#az-monitor-metrics-list)

The same series from the CLI, six-hour averages and maxima — the numbers behind the chart, and the ones you quote in your decision:

```powershell
az monitor metrics list `
  --resource "plan-cloud26-$YourName-dev" --resource-group $ResourceGroup `
  --resource-type "Microsoft.Web/serverfarms" `
  --metric CpuPercentage --offset 7d --interval PT6H --aggregation Average Maximum `
  --query "value[0].timeseries[0].data[?average!=null].{time:timeStamp, avg:average, max:maximum}" `
  --output table
# then the same with --metric MemoryPercentage
```

![az monitor metrics list for the plan: CpuPercentage six-hour averages around 10 with maxima up to 99 at deploy time, MemoryPercentage averages around 70 with maxima of 91](images/cli-plan-metrics.png)

Read both lines before Step 10. In the staff run the CPU story was the expected one — single-digit averages, spikes only when the pipeline restarted the app — but **memory sat around 70 % of B1's 1,75 GB**. F1 gives 1 GB. "Capacity says yes" is not automatically true: check the metric that is closest to its ceiling, not the one everybody looks at.

### Step 10: The decision — and why it is not just about size

Could you drop B1 → F1 (free)? Capacity says yes. But recall what you *know* about the SKU ladder from Assignments 1–2 — cheaper tiers drop **features**, not just muscle. Two of them matter here. **Always On** keeps the app's process warm when nobody calls it; without it (F1, Shared) the app sleeps after about twenty idle minutes and the next request takes seconds. The **F1 quota** is 60 CPU-minutes per day; when it is spent, App Service stops the site until midnight UTC.

📖 **Theory:** [Always On and the F1 quota](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#ominaisuuskynnykset-always-on-ja-f1n-kiintiö) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#feature-thresholds-always-on-and-the-f1-quota)) · [App Service SKU ladder](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/App-Service.md#app-service-plan--hintataso-ja-resurssit) *(Finnish)* · [App Service limits](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/azure-subscription-service-limits#app-service-limits)


| You would lose on F1 | Which breaks |
|-----------------------|--------------|
| Always On | The app sleeps when idle → the availability test's first request after a quiet spell is slow or times out → flapping alerts |
| Scale out to 2 instances | The Assignment 2/3 scaling experiment — a course capability you still demo |
| 60 min/day compute quota | A traffic burst (or an eager availability test) can exhaust it → app goes dark until midnight — **this happened in the staff run**, see below |

The quota row is not hypothetical. After the staff environment went back to F1 with the Assignment 6 availability test still running (five locations, every five minutes, each call opening a database connection) plus a day of pipeline deploys, App Service switched the site off: `/health` answered an HTML page saying *Error 403 - This web app is stopped*, `az webapp show` reported `state: QuotaExceeded`, the next deploy failed with `Site Disabled (CODE: 403)`, and the quota reset time was midnight UTC. Nothing was broken — the free tier had simply been used up by *monitoring*.

![curl /health returns Error 403 - This web app is stopped; az webapp show state QuotaExceeded, usageState Exceeded, sku Free; the CpuTime quota resets at 2026-11-06T00:00:00](images/cli-quota-exceeded.png)

That is the real shape of a rightsizing decision: not "is F1 big enough for my users" but "is F1 big enough for my users *plus everything else that calls the app*" — and on this app the availability test is the biggest caller there is.

If you do decide to drop, the platform will make the feature point for you. The course staff scaled the test environment back to F1 through the pipeline and the deployment failed with `Conflict: Cannot update the site … because it uses AlwaysOn feature which is not allowed in the target compute mode.` Always On is a B1 feature, the Bicep switched it on when the plan went up, and ARM updates the *plan* before the *site* — so the plan refuses to shrink while the site still uses the feature. The fix is one explicit step before the deploy, which is also the honest way to record the decision:

```powershell
az webapp config set --resource-group $ResourceGroup --name "app-cloud26-$YourName-dev" --always-on false
```

Then merge the parameter change and let the pipeline do the rest. Downgrades have an order; upgrades do not.

Write your decision in the answers document: **stay on B1 or drop to F1, with the metric screenshots as evidence and the feature trade-offs addressed.** There is no single right answer — there is a right *way to decide*: measured load + feature floor + price, not vibes. (The same logic says the database stays on B1ms: it is already the smallest tier — the *floor* is a real thing.)

</details>

---

## Guided section F — Automated shutdown: savings that do not rely on memory

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

Your biggest controllable cost is the PostgreSQL compute outside working hours. "I'll remember to stop it" is not a mechanism — a schedule is. And you already own the perfect tool: the pipeline's OIDC login can run *any* Azure CLI command on a timer. One catch: your own monitoring will treat the planned stop as an incident — so you will also teach your alerts the difference.

### Step 11: The nightly stop workflow

**Cron, in GitHub's dialect.** A `schedule` trigger takes a five-field cron expression — minute, hour, day of month, month, day of week — so `0 18 * * *` is "18:00 every day". Four rules: the clock is **always UTC** (20:00 in Helsinki in winter, 21:00 in summer); runs are **best effort** and can start minutes or hours late; the schedule is read from the file on the **default branch** only; and GitHub switches schedules off after 60 days without repository activity. `workflow_dispatch` in the same file adds a *Run workflow* button, so you can test tonight's job now — and the stop step is written to be **idempotent**, the same property Bicep deployments have: running it against an already stopped server changes nothing and fails nothing.

📖 **Theory:** [cron, UTC and best effort](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#github-actions-schedule-cron-utc-ja-best-effort) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#github-actions-schedule-cron-utc-and-best-effort)) · [workflow triggers](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md#triggerit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md#triggers)) · [idempotency](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Infrastructure-as-Code.md#idempotenssi) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Infrastructure-as-Code.md#idempotency)) · [crontab.guru](https://crontab.guru/)

New branch. Create `.github/workflows/nightly-stop.yml`:

```yaml
name: Nightly cost control

on:
  schedule:
    - cron: '0 18 * * *' # 18:00 UTC = evening in Finland — cron is ALWAYS UTC
  workflow_dispatch: # manual trigger for testing right now

permissions:
  id-token: write # OIDC — same passwordless login as the deploy workflow
  contents: read

env:
  RESOURCE_GROUP: rg-cloud26-${{ vars.YOUR_NAME }}-dev
  PG_SERVER: pg-cloud26-${{ vars.YOUR_NAME }}-dev

jobs:
  stop-database:
    runs-on: ubuntu-latest
    steps:
      - name: Azure login (OIDC)
        uses: azure/login@v3
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

      - name: Stop PostgreSQL if it is running
        run: |
          state=$(az postgres flexible-server show \
            --resource-group "$RESOURCE_GROUP" \
            --name "$PG_SERVER" \
            --query state --output tsv)
          echo "Server state: $state"
          if [ "$state" = "Ready" ]; then
            az postgres flexible-server stop \
              --resource-group "$RESOURCE_GROUP" \
              --name "$PG_SERVER"
            echo "Database stopped. Compute billing ends here; storage still bills."
          else
            echo "Not in 'Ready' state — nothing to stop."
          fi
```

**Read it like an operator:**

| Detail | Why it is there |
|--------|------------------|
| `cron: '0 18 * * *'` | GitHub cron is **UTC** — 18:00 UTC is 20/21:00 in Finland. (Schedules are also best-effort: busy periods can delay a run by minutes) |
| `workflow_dispatch` | You are not waiting until tonight to test this |
| The state check | **Idempotence, again**: stopping a stopped server would fail the run. The workflow converges to "stopped" no matter the starting state |
| Same secrets as deploy | No new credentials. Scheduled runs execute on `main`, so the existing federated credential (`ref:refs/heads/main`) matches — this is why it works without touching Entra |

PR → gates → merge. (If another PR merged while yours was open, GitHub asks you to **Update branch** first — branch protection requires the branch to be up to date, and the required check runs again. The course staff hit exactly this.) Then test immediately: **Actions → Nightly cost control → Run workflow**. Watch it stop the database, then start the server again (`az postgres flexible-server start ...` — you need it for the rest of the course).

![Log of the first manual run: the OIDC subject claim repo:…:ref:refs/heads/main, Azure CLI login succeeds by using OIDC, Server state: Ready, Database stopped. Compute billing ends here; storage still bills.](images/actions-log-nightly-stop.png)

Read the login step's log once: the `subject claim` line is the exact string your federated credential trusts — `…:ref:refs/heads/main` — which is why a scheduled run on `main` needs nothing new.

**Prove the schedule, not just the button.** A manual run proves the OIDC login and the CLI command. It does not prove that GitHub will run the file *on its own* — and that is the whole point. Two ways to see a real scheduled run without waiting for tonight:

- Patient (recommended): merge today, come back tomorrow and open the run GitHub started at 18:00 UTC.
- Impatient: set the cron to about 20 minutes from now (`date -u` tells you the UTC time), merge, wait, then change it back to `0 18 * * *` in a second PR. Be warned: GitHub documents that scheduled runs can be delayed under load, and the course staff's test slot 12 minutes after the merge **never fired at all** — a freshly merged schedule may simply miss its first slot. The patient route costs nothing but a day.

Either way, filter the run list by the trigger:

```powershell
gh run list --workflow "Nightly cost control" --event schedule
```

![gh run list filtered to event schedule: one Nightly cost control run started by GitHub at 23:03 UTC — five hours after the 18:00 cron slot — with the OIDC subject claim and Database stopped in its log](images/actions-log-nightly-schedule.png)

The staff run's first scheduled execution came at **23:03 UTC for an 18:00 cron** — five hours late, but it came, it logged in with the same `ref:refs/heads/main` subject the deploy uses, and it stopped the server. Two lessons in one picture: the schedule works without any new credential, and GitHub's cron is a *best-effort* timer. If the stop must happen at a precise time, that is a job for an Azure-native scheduler (Logic Apps, Automation) — for a cost control that runs some time in the evening, best effort is fine.

Run it once more by hand while the server is already stopped — the log should say `Not in 'Ready' state — nothing to stop.` and the run stays green. That is the idempotence row of the table above, demonstrated:

![Manual re-run of Nightly cost control with the server already stopped: Server state: Stopped, Not in 'Ready' state — nothing to stop, job green](images/actions-log-nightly-idempotent.png)

### Step 12: Quiet hours — planned downtime is not an incident

Here is the trap you built for yourself: every evening at 18:00 UTC the database stops → `/health` fails → **the availability alert and possibly the 5xx alert fire and email you. Every. Single. Night.** Within a week you would stop reading them — and that is **alert fatigue**, the failure mode that kills monitoring (you met the concept in Assignment 6; now you have produced it — [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Monitoring-and-Application-Insights.md#hälytysväsymys-alert-fatigue-ja-resolved-ilmoitus) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Monitoring-and-Application-Insights.md#alert-fatigue-and-the-resolved-notification))).

The fix is not deleting the alerts — it is telling Azure that this window is *planned*. That is an **alert processing rule**: an Azure Monitor resource that sits on a scope (your resource group) and changes what happens to alerts that fire there — here, *remove all action groups* during a recurring window, so the alert still fires and is recorded but nobody is notified. Its schedule uses a **time zone ID** in Windows naming: Helsinki is `FLE Standard Time` (Finland, Lithuania, Estonia). The ID follows daylight saving, the UTC cron does not — which is why the window below is wider than the stop itself.

📖 **Theory:** [alert processing rule and time zones](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#hälytysten-vaimennus-alert-processing-rule) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#alert-suppression-the-alert-processing-rule)) · [Alert processing rules](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-processing-rules) · [Windows time zone IDs](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/default-time-zones)

In the Portal: **Monitor → Alerts → Alert processing rules → Create**:

| Setting | Value |
|---------|-------|
| Scope | your resource group |
| Rule type | **Suppress notifications** |
| Schedule | Recurring, daily **20:00 → 08:00**, time zone Helsinki — note the window must cover 18:00 UTC in **both** winter (20:00 Helsinki) and summer (21:00 Helsinki), because cron stays in UTC while your clock moves |
| Name | `apr-cloud26-quiet-hours` |

**What it does — and does not:** during the window, alerts still *fire* and are recorded in the alert history (the truth is preserved), but **no notifications** go out (your inbox is protected). Outside the window everything pages normally. This is exactly how real teams handle maintenance windows.

**The same rule from the CLI.** `az monitor alert-processing-rule` lives in a preview extension, so the course uses the REST API behind it — one `PUT`, which also makes the rule reproducible (and Bicep-able, the same resource type):

```powershell
$Body = @{
  location   = "Global"
  properties = @{
    scopes      = @($Scope)
    enabled     = $true
    description = "Planned nightly stop of the database is not an incident"
    actions     = @(@{ actionType = "RemoveAllActionGroups" })
    schedule    = @{
      timeZone    = "FLE Standard Time"   # Helsinki — the rule follows DST, cron does not
      recurrences = @(@{ recurrenceType = "Daily"; startTime = "20:00:00"; endTime = "08:00:00" })
    }
  }
} | ConvertTo-Json -Depth 6 -Compress
az rest --method put `
  --url "https://management.azure.com$Scope/providers/Microsoft.AlertsManagement/actionRules/apr-cloud26-quiet-hours?api-version=2021-08-08" `
  --body $Body `
  --query "{name:name, enabled:properties.enabled, timeZone:properties.schedule.timeZone, window:properties.schedule.recurrences[0]}" --output json
```

![az rest alert processing rule: apr-cloud26-quiet-hours enabled, time zone FLE Standard Time, one Daily recurrence 20:00:00 to 08:00:00](images/cli-apr-show.png)

![Portal, alert processing rule apr-cloud26-quiet-hours overview: Scope rg-cloud26-ture08-dev, Rule type Suppress notifications, Scheduling Recurring, "Every day from 8.00 pm to 8.00 am the next day (FLE Standard Time)", description "Planned nightly stop of the database is not an incident"](images/portal-apr-overview.png)

A window that crosses midnight is accepted as a single Daily recurrence — you do not need two rules for 20:00–23:59 and 00:00–08:00.

Verify the whole choreography once: run the stop workflow inside the quiet window (or temporarily widen the window), confirm **no email arrives**, check Monitor → Alerts that the fired alert *was recorded*, then start the server again. The Assignment 6 alert query shows the recorded truth — Fired, with a timestamp inside the window, and nothing in your inbox:

```powershell
az rest --method get `
  --url "https://management.azure.com/subscriptions/$SubscriptionId/providers/Microsoft.AlertsManagement/alerts?api-version=2019-05-05-preview&timeRange=1h" `
  --query "value[].{name:name, state:properties.essentials.monitorCondition, fired:properties.essentials.startDateTime}" `
  --output table
```

![Alerts list during the quiet window: avail-health and alert-cloud26-http5xx both Fired at 15:42 UTC, four minutes after the stop — recorded, but no e-mail was sent](images/cli-alerts-fired-suppressed.png)

In the staff run the stop finished at 15:38:49 UTC and both alerts were in *Fired* state at 15:42 — the same four-minute detection you measured in Assignment 6 — and the inbox stayed empty (checked the next day: no alert e-mail between 17:42 and 17:57 Helsinki time), because 15:42 UTC was 17:42 in Helsinki, inside the (temporarily widened) window.

Screenshot the processing rule and the workflow run.

> **What did this buy?** The database computes roughly 10 hours less per day — a 40 %+ cut to its compute line, the biggest item in your Step 3 view — for zero ongoing effort. Automation you merge once beats discipline you must remember daily.

</details>

---

# Independent exercises

## Exercise 1: The production quote

<details>
<summary><strong>Show section</strong></summary>

Your steering group asks: *"What would this cost as a real production service?"* Build the quote in the [Pricing Calculator](https://azure.microsoft.com/en-us/pricing/calculator/):

1. Same architecture, production-grade: App Service **P0v3 or S1** (Always On, slots, autoscale), PostgreSQL **General Purpose 2 vCore with high availability**, Log Analytics at ~5 GB/month ingestion, 2 availability tests
2. Screenshot the calculator's monthly total, then answer: what is the multiple vs. your student environment, which single line grew the most, and *why* (which feature are you actually paying for — hint: HA means a second server)
3. Name one production-scale saving lever that does **not** exist at course scale (reservations / savings plans) and what commitment it demands in exchange

Two concepts carry this exercise. **High availability** on Flexible Server means a *second, already running* server (a standby) in another availability zone, with automatic failover — so the compute line doubles; that is the feature you pay for, not "more database". **Reservations** and **savings plans** are the production-only discounts: 30–70 % off in exchange for a 1- or 3-year commitment to a SKU (reservation) or to an hourly spend (savings plan) — you give back the OpEx advantage of shrinking tomorrow. The [Pricing Calculator](https://azure.microsoft.com/en-us/pricing/calculator/) shows both: toggle HA on the PostgreSQL line and switch the plan's pricing from pay-as-you-go to a 1-year reservation to see the two numbers move.

📖 **Theory:** [production price factors](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md#tuotannon-hintatekijät-ha-varaukset-ja-säästösuunnitelmat) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md#production-price-factors-ha-reservations-and-savings-plans)) · [PostgreSQL HA](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#miksi-hallittu-tietokanta) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#why-a-managed-database)) · [Reservations vs. savings plans](https://learn.microsoft.com/en-us/azure/cost-management-billing/savings-plan/decide-between-savings-plan-reservation)

</details>

---

## Exercise 2: The morning start

<details>
<summary><strong>Show section</strong></summary>

The nightly stop has a missing half: the first person hitting the app in the morning finds it broken until someone starts the database.

1. Write `morning-start.yml`: schedule ~05:00 UTC, same OIDC pattern, `az postgres flexible-server start`, with the same idempotent state check (start only if `Stopped`)
2. Mind the gap: the server takes a few minutes to become `Ready` — make the workflow **wait and verify** by polling `/health` until it returns 200 (your deploy workflow's smoke test is the model to steal from — including its `--max-time 30` and `|| true`, so one slow or refused request does not kill the loop)
3. Prove the full cycle with workflow run screenshots: evening stop → quiet night → morning start → health green — and confirm your quiet-hours window covers the whole span
4. A model solution is in [Solution/](Solution/) — write yours first

![Morning start run log: Server state: Stopped, then the start step runs for about two minutes, then Polling /health — Attempt 1: /health -> 200, App is healthy — good morning](images/actions-log-morning-start.png)

One more reason the start must be *yours*: a stopped Flexible Server is **restarted by Azure after seven days** regardless (the `az postgres flexible-server stop` output warns about it), so "stopped" is never a permanent saving — only deletion is ([wiki: stop and start](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#stop-start-ja-kustannusten-hallinta) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#stop-start-and-cost-management))).

In the staff run the `start` command itself blocked for two minutes and returned only when the server was `Ready`, so the first poll already answered 200. Keep the polling step anyway: it is the proof that the *app* is usable, not just that a command returned — and the day the CLI starts returning early, or the app needs a restart to reconnect, the loop is what keeps the run honest.

</details>

---

## Exercise 3: Cost profiles — PaaS vs. serverless vs. containers

<details>
<summary><strong>Show section</strong></summary>

The Campus Events API could also run on Azure Functions (consumption plan) or Azure Container Apps. Different *cost shapes*, not just different prices:

1. Ask AI to compare App Service B1, Functions Consumption, and Container Apps (consumption) for this API at three loads: ~100 requests/**day**, ~100 requests/**minute**, and *zero traffic for a month*
2. Audit the two most interesting claims against the pricing calculator or pricing pages — find at least one place where the AI's numbers or assumptions were off, and correct it
3. Conclude in 3–4 sentences: which cost model wins at which traffic shape, and why does the answer flip between "steady" and "spiky"? (Key concept: paying for *provisioned time* vs. paying for *executions* — connect it to Step 1's "provisioned ≠ used")

📖 **Theory:** [Azure Functions — hosting models](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Functions.md#hosting-mallit) *(Finnish)* · [Container Apps pricing](https://learn.microsoft.com/en-us/azure/container-apps/billing) · [App Service pricing](https://azure.microsoft.com/en-us/pricing/details/app-service/linux/)

</details>

---

## Exercise 4: Theory questions

<details>
<summary><strong>Show section</strong></summary>

Answer the questions in [questions.md](questions.md).

</details>

---

# Summary — what did we learn?

| Concept | What we learned |
|--------|--------------|
| **CapEx → OpEx** | In the cloud every developer makes purchasing decisions daily — mostly without noticing |
| **Meters** | A resource is a bundle of meters; provisioned ≠ used, stopped ≠ deleted |
| **Cost analysis** | Group by resource / by tag / daily — the weekly habit that keeps surprises small; data lags 8–24 h |
| **Tags pay off** | Group-by-tag only works because Bicep tags everything — cost allocation was earned in Assignment 4 |
| **Budgets** | Actual = damage report, Forecasted = early warning; a budget alerts but never stops anything |
| **AI cost analysis** | Great analysis structurer, bad price-list rememberer — every € claim gets verified |
| **Rightsizing** | Measured load + feature floor + price; cheaper tiers drop features, not just muscle |
| **Automated shutdown** | The pipeline's OIDC login + cron = savings that need no memory; idempotent, like everything we ship |
| **Quiet hours** | Planned downtime must not page — suppress notifications, keep the record; self-inflicted alert fatigue is still alert fatigue |

---

## Submission

<details>
<summary><strong>Show section</strong></summary>

**All returns go to the Learn platform.** Submit only the items below — relevant screenshots, your answers, and links; no repos, no code files.

- [ ] Screenshot: Cost analysis **grouped by resource** (Step 3)
- [ ] Screenshot: Cost analysis **daily granularity**, with the day a cost change happened visible (Step 3)
- [ ] Screenshot: budget with its alert conditions — Actual 50/80/100 % **and Forecasted 100 %** (Step 5)
- [ ] Your cost analysis with 2–3 verified savings proposals, including the AI correction (Step 8 — in your answers document)
- [ ] Screenshots: plan CPU and memory metrics + your rightsizing decision with justification (Steps 9–10 — in your answers document)
- [ ] Screenshot: a successful **Nightly cost control** run started by the **schedule** (event `schedule`, not `workflow_dispatch`) (Step 11)
- [ ] Screenshot: alert processing rule with its window visible (Step 12)
- [ ] Exercise 1: calculator screenshot + your comparison answers
- [ ] Exercise 2: workflow run screenshots proving stop → night → start → health 200
- [ ] Exercise 3: your audited comparison and conclusion

Theory questions in [questions.md](questions.md) are **not** submitted — they are exam training (try first, then [example-answers.md](example-answers.md)).

**Checklist before submitting:**

- [ ] The workflows went in through a PR — gates green
- [ ] The quiet-hours window actually covers your cron times (UTC vs. Helsinki checked twice)
- [ ] The database is in the state your schedule says it should be right now
- [ ] Every €-figure you submit is verified — none rest on AI memory alone

</details>

---

## Next assignment

<details>
<summary><strong>Show section</strong></summary>

One password still survives in your environment: the app logs into PostgreSQL with `PG_PASSWORD`, and your admin API is open to anyone who finds the URL. In the next assignment the app gets its own **identity** — the database connection goes passwordless, the one secret that must exist moves into **Key Vault**, and the admin endpoints get locked. By the end, GitHub holds zero real secrets.

**[Assignment 8: Identity and secrets — killing the last password](../08-Identity-and-Secrets/README.md)**

</details>

---

## Support and troubleshooting

<details>
<summary><strong>Show section</strong></summary>

If you need help:
1. Cost views empty or too small? The 8–24 h lag is almost always the answer — analyze yesterday, not today
2. Scheduled workflow did not run? Check the Actions tab for the run — GitHub schedules are best-effort and can lag minutes; also confirm the workflow file is on `main` (schedules only run from the default branch)
3. Ask classmates or the teacher

**Common problems:**

| Problem | Solution |
|---------|----------|
| Cost analysis shows €0 | Data lag, or you are scoped to the wrong resource group / subscription |
| Group by tag shows "untagged" | The resource genuinely lacks the tag — check `az resource show --query tags`; tags come from your Bicep, so fix them there and redeploy |
| Forecasted alert never fires | Forecasting needs some days of history; a fresh or mostly-idle month may never project over the limit — that is correct behavior |
| Scheduled run: `az` login fails | Schedule runs on `main` — if OIDC works for deploys but not here, compare the `permissions` block; `id-token: write` must be in *this* workflow too |
| Stop step fails: bad state | Server was already stopped or mid-transition — the Step 11 state check handles this; make sure yours matches |
| Alert emails still arrive at night | Processing rule scope or window wrong — UTC cron vs. Helsinki window is the classic off-by-2/3-hours; check which time zone the rule uses |
| App broken in the morning | Exercise 2 not done, or the start workflow ran before the server finished starting — poll `/health`, do not assume |
| Forecasted condition saved, but never fires | Saving the condition always works (the staff run created all four at once); *firing* needs forecast data, and a fresh or mostly idle month may never project over the limit — correct behaviour |
| PR cannot be merged: "Required status check … is expected" | Another PR merged after you opened yours; branch protection wants your branch up to date. **Update branch** on the PR, wait for the check, merge |
| `gh run list --event schedule` is empty long after the cron time | Schedules only run from the default branch — is the file merged to `main`? Scheduled runs can also start several minutes late; and GitHub disables schedules in repositories with no activity for 60 days |
| `/health` answers an HTML page *Error 403 - This web app is stopped*; `az webapp show` says `QuotaExceeded` | F1's 60 CPU-minutes/day are used up (availability test + deploys + traffic). Wait for midnight UTC, or scale to B1 — the decision Step 10 is about |
| Scaling the plan down fails: `Conflict … uses AlwaysOn feature which is not allowed in the target compute mode` | The site still has a B1-only feature switched on. `az webapp config set --always-on false` first, then deploy again (Step 10) |
| `az rest` cost query answers `429 Too many requests` | The Cost Management query API is rate-limited to a handful of calls per minute per scope. Wait a minute and retry; do not put it in a loop |
| Availability test shows up as a cost line — or does not | The list price is per execution (5 locations × every 5 min ≈ 43 000/month ≈ 25 € at list price), but the staff run's bill showed no such line on day one. Check your own Cost analysis after a few days; if the line appears, fewer locations or a 15-minute interval cuts it — a rightsizing decision like any other |

**Wiki materials:**
- [Azure Cost Management](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Cost-Management.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Cost-Management.md))
- [Azure Monitor and Application Insights](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Monitoring-and-Application-Insights.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Monitoring-and-Application-Insights.md))
- [CI/CD](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md))
- [Azure Database for PostgreSQL](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md))

**External links:**
- [Cost analysis quickstart](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/quick-acm-cost-analysis)
- [Budgets tutorial](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/tutorial-acm-create-budgets)
- [Azure Pricing Calculator](https://azure.microsoft.com/en-us/pricing/calculator/)
- [Alert processing rules](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-processing-rules)
- [GitHub Actions: schedule trigger](https://docs.github.com/en/actions/writing-workflows/choosing-when-your-workflow-runs/events-that-trigger-workflows#schedule)
- [Azure Retail Prices API](https://learn.microsoft.com/en-us/rest/api/cost-management/retail-prices/azure-retail-prices)
- [JMESPath in the Azure CLI](https://learn.microsoft.com/en-us/cli/azure/use-azure-cli-query)

</details>
