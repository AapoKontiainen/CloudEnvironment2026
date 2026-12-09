# Assignment 7 — What to return and theory

## What to return

**All returns go to the Learn platform.** Submit only the screenshots and written notes below. Do not upload code or workflow files.

Theory questions further down this file are **not submitted**. They are training for the exam, and they are useful knowledge in the software industry. Write your own answers first — you will be asked why a stopped database still costs money and why the quiet-hours rule suppresses notifications instead of disabling the alerts. Example answers are in [example-answers.md](example-answers.md) — use them to check yourself, not as a copy-paste.

**Where the money goes (sections A–C)**

- [ ] Screenshot: Cost analysis **grouped by resource** (Step 3)
- [ ] Screenshot: Cost analysis **daily granularity**, with the day a cost change happened visible (Step 3)
- [ ] Screenshot: budget with its alert conditions — Actual 50/80/100 % **and Forecasted 100 %** (Step 5)

**Analysis and decisions (sections D–E)**

- [ ] In your answers document: your cost analysis with 2–3 verified savings proposals, including the AI correction (Step 8)
- [ ] Screenshots: plan CPU and memory metrics + your rightsizing decision with justification, in your answers document (Steps 9–10)

**Automation (section F)**

- [ ] Screenshot: a successful **Nightly cost control** run that was started by the **schedule** (event `schedule`, not `workflow_dispatch`) (Step 11)
- [ ] Screenshot: alert processing rule with its window visible (Step 12)

**Exercises**

- [ ] Exercise 1: calculator screenshot + your comparison answers
- [ ] Exercise 2: workflow run screenshots proving stop → night → start → health 200
- [ ] Exercise 3: your audited comparison and conclusion

Written work that is not a screenshot (cost analysis, rightsizing decision, exercise answers) goes in your Learn answers document.

---

# Theory questions

Answer in your own words. Short answers are fine (2–5 sentences), but they must show you understand the *why*, not just the *what*.

## The cloud billing model

1. Explain CapEx vs. OpEx and why the shift matters *to a developer specifically* — not just to the finance department. Give one decision you made during this course that was, in effect, a purchasing decision.

2. Explain the difference between "provisioned ≠ used" and "stopped ≠ deleted" with one concrete resource from your environment for each. Which of your resources bills even when the whole app is idle?

3. Your stopped PostgreSQL server still produces cost. What meter keeps running, and what is the only way to bring a resource's cost to exactly zero? Why is that acceptable in your setup (think: what Assignment 4 made possible)?

## Cost analysis and allocation

4. Cost data lags 8–24 hours. Describe one concrete mistake a team could make because of this lag, and how the Forecasted budget alert partially compensates for it.

5. Grouping costs by tag only worked because of decisions made three assignments ago. Explain the chain: where do your tags come from, why does that mechanism keep them consistent, and what does the "untagged" bucket look like in an organization that skipped it?

6. In the daily granularity view you could see cost changes line up with your own actions (scaling to B1, creating the database). Why is "cost spike date + git log" such an effective diagnostic pair — and what property of your workflow makes the git log a reliable record of environment changes?

## Budgets and alerts

7. Explain Actual vs. Forecasted budget alerts. Which one is an early-warning system, and what data does Azure need before it can produce it?

8. A budget alert and the Http5xx metric alert from Assignment 6 are both "alerts that email you", but they operate on different time scales and protect against different failure modes. Contrast them: evaluation frequency, what a "fire" means, and what your correct reaction to each is.

9. Why does a budget deliberately *not* stop or delete resources when the limit is exceeded? Describe one scenario where an automatic hard stop would cause more damage than the overspend it prevents.

## Rightsizing and cost design

10. Summarize your own rightsizing decision (Step 10): what did the metrics say, what feature floors were relevant, and what did you decide? Then explain the general rule: why is "cheapest SKU that fits the CPU graph" an incomplete decision method?

11. Exercise 3 compared provisioned (App Service) and consumption (Functions) cost models. Explain why the cheaper option flips between steady traffic and spiky traffic — what are you actually paying for in each model?

## Automation and operations

12. Your nightly stop workflow reuses the deploy pipeline's OIDC identity, and it checks the server state before acting. Explain both choices: why no new credentials were needed for scheduled runs, and what would happen without the state check.

13. The quiet-hours processing rule *suppresses notifications* instead of *disabling the alert rules*. Explain the difference and why it matters — what is preserved, what is protected, and what would you lose with the disable-the-alerts shortcut? Connect your answer to alert fatigue.
