# TripRank Paywall Research: Toggle vs Yearly Trial vs 50/50 Test

Research date: 2026-12-17. Written for a non-expert founder. Every claim is tagged **[data]**, **[case study]**, **[anecdote]**, or **[opinion]** so you can see what is solid and what is a guess. Nothing here was verified by me inside App Store Connect, RevenueCat, or Apple's systems. I only read public web pages.

---

## 1. TL;DR

**Recommendation: do NOT build option A (the "Free trial enabled" toggle) for iOS. Run option C (a 50/50 test) as ONE RevenueCat experiment, using plain plan cards instead of a toggle. Treat B (trial on yearly only) as one of the two arms, not a separate decision.**

Why, in order of importance:

1. **The toggle is effectively banned on iPhone.** Starting around January 2026, multiple vendors (RevenueCat, Adapty, Superwall) report Apple rejecting apps whose paywall has a switch that adds or removes a free trial, citing Guideline 3.1.2. Apple reportedly called it "confusing and misleading". Android and web still allow it. [case study, secondary sources, no primary Apple notice found]
2. **The toggle wins were real, but most of the win was the surrounding design**, not the switch. One reported test found the toggle version won by 19% on revenue per user, but isolating it showed the lift came from price framing, a "Most Popular" badge, and a bigger annual card. [anecdote, single mention, not independently verified] You can keep those and drop the switch.
3. **Your suspicion about price is partly right.** In the toggle designs people copied, flipping the switch usually did not just add a trial. It swapped the selected product (for example no-trial annual vs weekly-with-trial). Superwall says Apple told it the toggle was abused to silently switch plans. [anecdote, off-the-record, secondary]
4. **Weekly-with-trial vs yearly-with-trial is a genuine open question, and the data points both ways.** Across Adapty's 16,000+ apps, weekly + trial has the highest 12-month revenue per user, but annual has far better long-term retention, and it depends heavily on category. [data, vendor] Only your own test can settle it.
5. **Do not run both arms at the same time on the same screen as separate tests.** Run it as one experiment with two variants. RevenueCat puts each user into only one offering experiment anyway.

**Confidence:**
- "Drop the toggle on iOS": **high** (consistent across 4+ independent-ish sources, plus the Apple 3.1.2(c) wording), but I could not find Apple's own rejection text, so check with a TestFlight/App Review submission.
- "Run C as a single experiment": **medium-high** (standard practice, supported by RevenueCat docs).
- "Which arm will win": **low**. Nobody can tell you in advance. That is why you test.

---

## 2. Evidence table

| # | Claim | Evidence | Source | Year | Strength |
|---|---|---|---|---|---|
| 1 | Apple began rejecting iOS paywalls with a free-trial toggle, citing 3.1.2 | RevenueCat: began mid-January 2026, called "confusing and misleading"; Adapty: "no announcement, no documentation update, no grace period" | https://www.revenuecat.com/blog/growth/r-i-p-toggle-paywall-we-hardly-knew-ye/ , https://adapty.io/blog/your-toggle-paywall-is-about-to-get-rejected/ | 2026 | Case study (secondary; one RevenueCat page says "February 2026", so the exact start date is fuzzy) |
| 2 | Superwall says an off-the-record Apple talk confirmed: "Free trial toggles on paywalls are not allowed" | Superwall blog; A/B testing and remote paywall updates are said to be allowed | https://superwall.com/blog/external-checkout-a-b-testing-and-trial-toggles-confirmed-apples-rules-for-ios | 2026 | Anecdote (off the record, vendor) |
| 3 | The toggle was reportedly abused to silently switch the plan (e.g. monthly to annual) | Same Superwall post | link above | 2026 | Anecdote |
| 4 | Toggles still work on Google Play and web | RevenueCat, Adapty both say iOS-only enforcement | links above | 2026 | Case study |
| 5 | Flo replaced its "Enable free trial" toggle with a dedicated 14-day trial plan | RevenueCat April 23, 2026 update | https://www.revenuecat.com/blog/growth/r-i-p-toggle-paywall-we-hardly-knew-ye/ | 2026 | Case study |
| 6 | Toggle adopters reported big wins: weekly revenue about $2,500 to $5,300 (Adam Lyttle); 17% ARPU; 31% more install-to-trial and 64% revenue; 72% more install-to-trial (food app) | RevenueCat case studies (apps unnamed except Lyttle) | https://www.revenuecat.com/blog/growth/paywall-redesigns-case-studies , rip-toggle post above | 2024-25 | Case study (self-reported, redesigns changed many things at once) |
| 7 | Toggle win was mostly visual hierarchy: normalized annual price, "Most Popular" badge, larger annual card | "Fits" test, 19% ARPU win, per RevenueCat. My search for the original found nothing | RevenueCat rip-toggle post | 2026 | Anecdote (single secondary mention) |
| 8 | Apple's rule text: 3.1.2(c) rejection wording is that the app "promotes the free trial... more clearly and conspicuously than the billed amount" | Quoted by a developer in an Apple forum thread (the guidelines page itself, as I fetched it, did not show this sentence) | https://developer.apple.com/forums/thread/841626 | 2026 | Anecdote (developer quoting Apple's rejection) |
| 9 | Apple requires disclosing title, period, price, and Terms/Privacy links "clearly and conspicuously" in the purchase flow | RevenueCat summary of Schedule 2 section 3.8(b) | https://www.revenuecat.com/blog/engineering/schedule-2-section-3-8-b | 2024 | Case study (summary of Apple contract) |
| 10 | Each person gets only ONE introductory offer per subscription group | Apple App Store Connect Help | https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions | current | **Data (primary)** |
| 11 | Free trial lengths Apple allows: 3 days, 1 or 2 weeks, 1/2/3/6 months, 1 year | Same Apple page | link above | current | **Data (primary)** |
| 12 | Weekly + 3-day trial had the highest 12-month LTV of paywall setups tested; annual $79.99 with no trial had the lowest | Adapty State of In-App Subscriptions 2026 (16,000+ apps, $3B). Dollar figure inconsistent inside Adapty's own text ($49.27 vs $54.50) | https://adapty.io/blog/weekly-monthly-annual-subscription-plan/ , https://adapty.io/blog/free-trial-vs-direct-purchase-subscription-apps/ | 2026 | Data (vendor, internal inconsistency) |
| 13 | Weekly is 55.5% of subscription revenue (up from 43.3% in 2023); annual 22.5%; but Health & Fitness is annual-led (60.6%) | Adapty 2026 | https://adapty.io/blog/weekly-monthly-annual-subscription-plan/ | 2026 | Data (vendor) |
| 14 | Weekly + trial: 12-month LTV about $49 vs annual + trial about $37 (cross-category) | Adapty 2026 | https://adapty.io/blog/weekly-monthly-annual-subscription-plan/ | 2026 | Data (vendor, averages, not a head-to-head test) |
| 15 | Trial helps in Utilities, Health & Fitness, Education; HURTS in Productivity (-16%) and Lifestyle (-21%) 12-month LTV | Adapty 2026 | https://adapty.io/blog/free-trial-vs-direct-purchase-subscription-apps/ | 2026 | Data (vendor) |
| 16 | Annual plans: day-380 retention of trial subscribers about 19.9%; weekly about 5.5% | Adapty 2026 | https://adapty.io/blog/weekly-monthly-annual-subscription-plan/ | 2026 | Data (vendor). NOTE: another Adapty page says weekly 1-year retention is 19% with trial; the two do not agree, so treat retention figures as unreliable |
| 17 | Annual trial conversion rises with trial length: about 24% (4 days or less) to 45% (17-32 days); monthly plateaus around 10-16 days | RevenueCat, 17,000+ apps | https://www.revenuecat.com/blog/growth/free-trial-length | 2025 | Data (correlational, RevenueCat warns longer trial users self-select) |
| 18 | About 51-55% of 3-day-trial cancellations happen on day 0 | RevenueCat 2026 benchmarks (the 51% figure is as relayed by a secondary page; 55% from another) | https://www.revenuecat.com/blog/growth/free-trial-length | 2026 | Data (secondary, figures differ) |
| 19 | 32% of trials cancel within an hour, 44% within 24 hours; 79% of trials are 1-3 days | Adapty State of Paywalls 2026 | https://adapty.io/blog/paywall-optimization-tests/ | 2026 | Data (vendor) |
| 20 | Trial explainer/timeline screens raised ARPU 12-36% in winning tests; only 24% of paywalls show one | Adapty 2026 | same | 2026 | Data (vendor, winners only) |
| 21 | Annual-forward layouts (annual pre-selected with trial on it) raised ARPU 25-40% in winning tests; with weekly pre-selected 90% keep weekly, with annual pre-selected 46% keep annual | Adapty 2026 | same | 2026 | Data (vendor, winners only) |
| 22 | A new app that removed trials entirely and moved to 6 tiers doubled LTV per paying customer (about $35-40 to $50-60+) | RevenueCat blog, 2-month test, trials dropped to zero | https://www.revenuecat.com/blog/growth/should-your-app-stop-offering-free-trials | 2024-25 | Case study (one app) |
| 23 | Trial-related experiments increased LTV 59.6% of the time vs 45.5% for price and 34.6% for visual/copy | Adapty 2026 | https://adapty.io/blog/free-trial-vs-direct-purchase-subscription-apps/ | 2026 | Data (vendor) |
| 24 | Blinkist "honest" timeline paywall: +23% conversion, -55% complaints | Cited in a RevenueCat-sourced roundup | https://www.revenuecat.com/blog/growth/how-top-apps-approach-paywalls.md | n/d | Case study (vendor-relayed) |
| 25 | Cal AI ran 123 experiments / 424 variants; trial-to-paid improved 31% over 12 months; 57% of paywall viewers started a transaction | Superwall case study | https://superwall.com/case-studies/cal-ai | 2025-26 | Case study (vendor) |
| 26 | Apple pulled Cal AI from the US App Store mid-April 2026; reasons reported: external Stripe checkout without IAP, "weekly pricing more prominently than the actual billed amount", trial toggle obscuring renewal terms, second offer after declining | MWM and Paddle blog posts. Reinstated same day (MWM) or after four days (Paddle): sources disagree | https://mwm.ai/articles/apple-executes-compliance-pull-on-cal-ai-calorie-tracker-over-deceptive-billing-april-2026 , https://www.paddle.com/blog/what-cal-ai-taught-us-about-app2web | 2026 | Anecdote (commercial secondary sources; no Apple primary) |
| 27 | RevenueCat Experiments: up to 4 variants, min 10% audience, each customer in ONE offering experiment at a time, must display the `current` offering, custom paywalls must call `trackCustomPaywallImpression` | RevenueCat docs | https://www.revenuecat.com/docs/tools/experiments-v1/configuring-experiments-v1 | current | **Data (primary docs)** |
| 28 | Sample size: at a 5% baseline, a +20% relative lift needs about 9,000 paywall views per variant; +50% needs about 1,500. Run at least 7 days, at least 14 if judging trial-to-paid or D30 revenue. Peeking daily can inflate false positives to about 25-30% | Superwall | https://superwall.com/blog/how-to-ab-test-a-paywall | 2026 | Data/guidance (vendor) |
| 29 | Google Play requires, before enrollment: offer length, price after conversion, how/when it converts, cancel steps; a missing or hidden dismiss button is listed as a violation | Google Play Console help | https://support.google.com/googleplay/android-developer/answer/9900533?hl=en | current | **Data (primary)** |
| 30 | Making yearly the default and moving monthly behind "view all plans" raised yearly take-up 15-20%; showing annual as a monthly amount raised revenue per impression | Mojo, via RevenueCat | https://www.revenuecat.com/blog/growth/paywall-tests-grow-app-revenue/ | n/d | Case study |
| 31 | Refunds: trial refund rate by region 3-5% (APAC 5.3%); Photo & Video 6.4% global, 14.1% APAC; up to 14% of revenue in some category-region combos | Adapty 2026 | https://adapty.io/blog/free-trial-vs-direct-purchase-subscription-apps/ | 2026 | Data (vendor). I found NO refund data comparing weekly-trial vs yearly-trial directly |

**Reality check on the data:** almost all benchmarks come from companies that sell paywall tools (Adapty, RevenueCat, Superwall). Winning-test stats are survivorship-biased. None of the sources is a controlled head-to-head of "weekly with trial vs yearly with trial" for a single app.

---

## 3. Teardowns (what I found evidence for)

I could not open the live apps, so these come from published analyses. "Not verified" means I only have a search snippet or a secondary page.

### 3.1 Cal AI (calorie tracker, the app that popularised this style)
- **Layout:** trial-explainer sequence of about three screens (today, reminder, first charge) with AI food scanning shown before the trial. Plan chooser separate. Source: https://screensdesign.com/articles/cal-ai-onboarding-paywall-analysis/ and https://adapty.io/blog/paywall-newsletter-22/ (2025-26).
- **Price/trial:** yearly $29.99 with a 3-day trial, shown with a smaller $2.49/month equivalent; a separate $9.99 monthly option.
- **Copy:** main button "Try for $0.00" (Adapty also quotes "Try for $0.00, just $29.99 per year" in https://adapty.io/blog/high-performing-paywall-2026/).
- **Toggle:** two secondary sources say a "free trial toggle" obscured renewal terms and was one of Apple's complaints in April 2026. I could not confirm what the paywall looks like today. **Not verified.**
- **Scale of testing:** 123 experiments (Superwall case study above).
- **Lesson for you:** the winner here is the trial timeline and a yearly-first price, not the switch.

### 3.2 Flo (period/health tracker)
- **Before (not verified, one search snippet):** an "Enable free trial" toggle with "Not sure yet?" copy.
- **After (April 2026, RevenueCat):** a dedicated 14-day free trial plan among multiple plans, yearly pre-selected, button "Start 14-Day Free Trial".
- **Prices (Screens Design):** annual individual $59.99 after 14 days free; family $79.99; a later gift offer at $39.99. The analyst flags the "$5 monthly" equivalent as misreadable and the gift offer as conflicting with a free-trial button. https://screensdesign.com/articles/flo-onboarding-paywall-analysis/
- **Lesson:** this is the compliant version of a toggle: three visible plan cards, one clearly labelled as the trial plan.

### 3.3 Blinkist ("honest paywall", timeline)
- **Design:** a step timeline of what happens after tapping start (today full access, a reminder before the trial ends, then charge date) plus a promise to remind you.
- **Result reported:** +23% conversion, -55% complaints (vendor-relayed case study; I could not read the original).
- **Source:** https://www.revenuecat.com/blog/growth/how-top-apps-approach-paywalls.md
- **Lesson:** the safest and best-evidenced way to make a trial feel trustworthy.

### 3.4 HitMeal (calorie/body avatar app, a real toggle example)
- **Design:** 3D avatar showing weight, calories, water; badge "3x RESULTS FOR HALF THE PRICE"; a trial toggle letting users choose trial vs direct purchase on the same screen; $19.99 yearly vs $9.99 weekly (weekly makes yearly look cheap). About $400K revenue last month from about 90K downloads (Adapty's figures).
- **Not stated:** how the price or button text changed when the toggle moved. **Not verified.**
- **Source:** https://adapty.io/blog/paywall-newsletter-22/
- **Lesson:** weekly as a visible price anchor next to a cheap yearly plan is a common pattern. The toggle behaviour itself is unconfirmed.

### 3.5 Toggle archetype from RevenueCat redesign case studies (apps unnamed)
Four anonymous apps: a driver's-license prep app (trial toggle, short paywall, App Store reviews, weekly plan with price anchoring: +17.02% ARPU), a party game (toggle, two plans weekly/yearly, "SAVE 83%": +31% install-to-trial, +64% revenue), a food app (toggle, reviews, "SAVE 40%" on yearly: +72% install-to-trial), a crypto tracker (no toggle: conversion 2.7% to 3.24%). https://www.revenuecat.com/blog/growth/paywall-redesigns-case-studies
- **Typical mechanics per RevenueCat:** toggle OFF by default showing a cheaper-looking annual plan with no trial; ON switched to a weekly plan with a trial. Many users never flipped it and paid up front. https://www.revenuecat.com/blog/growth/r-i-p-toggle-paywall-we-hardly-knew-ye/
- **Lesson:** this is the direct answer to "does the price change?" Typically yes, because the plan changed too.

### 3.6 Strava (honest trial, 30 days)
- A DEV Community analysis describes a 30-day trial with no card needed, and a "first month free" message with less copy was tested in a June 2026 Lazyweb experiment. I could not open the Lazyweb page, only the search snippet. **Not verified.** https://dev.to/paywallpro/top-fitness-app-paywalls-ux-patterns-pricing-insights-2868 , https://lazyweb.com/research/strava-low-density-trial-paywall
- **Lesson:** low copy density near the trial button is a hypothesis worth testing, not a proven rule.

### 3.7 Duolingo (soft paywall)
- Side-by-side Free vs Super comparison plus a 14-day trial (Superwall, via search result). Product leaders say they favour clarity over persuasion (RevenueCat Sub Club podcast). https://www.revenuecat.com/blog/growth/cem-kansu-duolingo-sub-club-podcast-2026.md **Not verified at screen level.**

### 3.8 Others with a single useful detail
- **Babbel:** social proof line "75% of Babbel users accomplish their goal" citing a Yale study (Adapty). https://adapty.io/blog/high-performing-paywall-2026/
- **A fitness app (unnamed):** timeline "trial start, Day 5 reminder, Day 7 charge" under "7 days free then $35.99/year" (same Adapty page).
- **Calorie-app roundup (CalScan, Calo, Appediet, Lose It!, Calz):** annual with monthly equivalent, reminder toggles, 3-day and 7-day trials, trial timelines. https://screensdesign.com/articles/calorie-tracker-app-paywall-examples/
- **YouTube Music:** reportedly 60 experiments with the trial button text the most-iterated element (Lazyweb, inference not result). **Not verified.**
- **Pok Pok:** hard paywall for a kids app (RevenueCat). https://www.revenuecat.com/blog/growth/paywall-tests-grow-app-revenue/

### Patterns that repeat (with weak-to-medium evidence)
- Yearly pre-selected, shown as a monthly equivalent ([data] items 21, 30).
- One-screen layout, CTA as the only colored element (RevenueCat, anecdote).
- A trial timeline with a reminder promise.
- A "Most Popular" badge on the plan you want to sell (a RevenueCat roundup says it tested better than badging the cheapest).
- Social proof (rating, review) near the top. Adapty: winning social-proof tests lifted conversion 10-30%.

---

## 4. Pricing behaviour: how the toggle really worked

Three ways apps built the two toggle states:

| Pattern | OFF state | ON state | Price changes? | Source |
|---|---|---|---|---|
| **A. Plan swap** (most common per RevenueCat) | Annual, no trial, cheaper-looking | Weekly with trial | **Yes**, a different product | RevenueCat rip-toggle post |
| **B. Same product, offer toggled** (Adapty doc) | Plan card with no offer | Same plan card with a trial offer | No; same price, only the trial differs. Needs a promotional offer, not an introductory offer, because Apple applies intro offers automatically and they cannot be switched off | https://adapty.io/docs/paywall-with-trial-toggle.md |
| **C. Two separate products** (your guess: trial version costs more) | Cheaper product, no trial | Higher-priced product with trial | Yes | Plausible, but I found no named app confirming this. **Not verified.** |

Practical meaning for you:
- Your guess that "turn on trial = higher price" matches pattern A/C and is why Apple got uneasy: the user thinks they are only adding a free trial, but a different plan is being selected.
- Adapty's own guide warns that a pre-selected "on" toggle risks rejection as a dark pattern, and that a hidden card can stay selected and charge the wrong product.
- Because of Apple's one-intro-offer-per-subscription-group rule (item 10), a "trial vs no trial on the same product" toggle requires promotional offers, which is more complex and fragile than just showing two plans.

Trial on weekly vs yearly vs none (what the evidence supports):
- **Weekly + trial:** top 12-month LTV in Adapty's cross-app data; install-to-trial 9.8% weekly vs 1.8% annual at upper-mid pricing [data, vendor]. Weekly customers churn fast, so revenue depends on a steady stream of new users.
- **Yearly + trial:** higher quality subscribers (better retention), lower trial-start volume, and annual trial conversion improves with a longer trial (item 17). Annual-forward layouts with the trial on the yearly plan raised ARPU 25-40% in *winning* tests (item 21).
- **No trial:** best in Productivity and Lifestyle in Adapty's data and doubled LTV for one app (items 15, 22), but trial starts drop to zero, so ad-based growth becomes harder.
- **Category matters and I do not know yours.** A driving/trip tracker could be filed under Navigation, Lifestyle, Travel, or Health & Fitness. The data flips by category. See open questions.

Refunds/churn: no source I found compares refund rates of weekly-trial vs yearly-trial. Yearly purchases are larger and more likely to trigger "I forgot to cancel" refund requests, so track refunds closely. [opinion]

---

## 5. Recommended design spec for TripRank (dark UI)

Goal: keep the conversion mechanics that worked in toggle designs, remove anything Apple has rejected.

### 5.1 Layout (top to bottom, one screen, no scrolling on a normal phone)
1. **Close X**, top left or right, visible immediately (see 5.6).
2. **Title:** "Unlock TripRank Pro" (keep).
3. **Social proof line** (only if true, substantiated): App Store rating and review count, or a short real user quote.
4. **Five feature lines** (keep; trim to the three strongest if the screen is crowded).
5. **Two plan cards, stacked** (no switch):
   - **Yearly** card: pre-selected, "Most Popular" badge, big **$29.99/year**, smaller "$2.50/month".
   - **Weekly** card: **$4.99/week**.
   - The **trial badge** ("3 days free") sits on exactly one card, depending on the experiment arm.
6. **Trial timeline** (only when a trial is attached to the selected plan): Today = full access, Day 2 = reminder, Day 3 = first charge $X. Pull dates and prices from the store product, never hard-code.
7. **CTA button:** text per state (table below).
8. **Footer** directly under the CTA: billing sentence (table below) then Restore, Terms, Privacy.

### 5.2 Why no toggle
See section 1. If you want a "not sure yet" feel, give the user a second, honest path instead: a card labelled "Weekly, no commitment" or the trial timeline. Flo's solution (a dedicated trial plan) is the closest compliant analogue.

### 5.3 Text for each state (arm names are the experiment variants in section 6)

Prices below are in USD from your current setup. In the app, always render prices from RevenueCat's localized `StoreProduct` strings, never hard-code.

| State | Selected plan card | CTA | Footer line under CTA |
|---|---|---|---|
| **Arm W (control): weekly has the trial.** Weekly selected | Weekly card badge "3 days free", $4.99/week | "Start 3-day free trial" | "3 days free, then $4.99 per week. Renews weekly until you cancel. Cancel anytime in Settings." |
| Arm W, Yearly selected | Yearly card, no trial | "Continue" | "$29.99 billed once a year. Renews yearly until you cancel. Cancel anytime in Settings." |
| **Arm Y (test): yearly has the trial.** Yearly selected (default) | Yearly card badge "3 days free", $29.99/year | "Start 3-day free trial" | "3 days free, then $29.99 per year ($2.50/month). Renews yearly until you cancel. Cancel anytime in Settings." |
| Arm Y, Weekly selected | Weekly card, no trial | "Continue" | "$4.99 billed every week. Renews weekly until you cancel. Cancel anytime in Settings." |
| **User not eligible for a trial** (already used one in this subscription group) | No trial badge on either card | "Continue" | The no-trial footer for the selected plan |

Rules these lines follow:
- Billed amount is as large as, or larger than, the trial wording near the button (Apple 3.1.2(c) rejection language, item 8).
- Weekly prices are never the big headline on the yearly card ($2.50/month is smaller than $29.99/year).
- "SAVE 88%": keep only with a footnote or label "vs weekly plan billed for a year" ($4.99 x 52 = $259.48; $29.99 is 88% lower). A savings claim must be true and explainable. [opinion]
- Avoid "Try for Free" / "Try for $0.00" as the only large text. One developer was rejected under 3.1.2(c) with "Try for Free" as the CTA (item 8), though that thread had no resolution.

### 5.4 If you still want a toggle on Android only (not recommended)
Only worth it if the Android conversion data justify two code paths. If you do it: default OFF, same product price in both states (pattern B, promotional offer on Google's side), label "Free trial: 3 days" not "Free trial enabled", and show the post-trial price in the footer in both states. Google requires conversion timing and post-trial price to be clear (item 29). Parity between iOS and Android is easier to maintain, so I would skip it.

### 5.5 Other states
- **Loading:** show skeleton cards (grey placeholders), CTA disabled with "Loading plans...". No prices until the offering loads. Do not flash an old hard-coded price.
- **Offerings fetch error:** replace the cards with "We could not load plans. Check your connection." plus a Retry button, keep Restore and Close active. Never leave a CTA that buys something unknown.
- **Purchase in progress:** CTA shows a spinner and is disabled; plan cards locked; close X still works.
- **Purchase cancelled by user:** return to the same screen with no error banner.
- **Pending/deferred (Ask to Buy, SCA):** "Purchase is pending approval. You will get access once it is approved."
- **Restore:** a visible text button "Restore Purchases" (Apple 3.1.1 requires a restore mechanism). Success: "Purchases restored." and close. Nothing found: "No active subscription found for this Apple account."
- **Already subscribed:** do not show this paywall; show a management link.
- **Trial ineligible:** see table above.
- **Offline:** same as error state.

### 5.6 Close button timing
- I found **no controlled evidence** on delayed close buttons. [not verified]
- Google Play lists a missing or hidden dismiss option as a violation (item 29).
- **Recommendation [opinion]:** show the X immediately at normal contrast, 44x44pt tap target. A delayed close button may add a few seconds of exposure but risks a review rejection and an angry-review spike. If you want to test it, test it after the main experiment, on Android and iOS separately, and watch ratings.

### 5.7 Accessibility
- Dynamic Type: support up to the largest sizes without clipping the price or footer (scroll if needed; prices must stay readable).
- VoiceOver: each card reads as one element: "Yearly, 29 dollars 99 cents per year, 3 days free, then billed yearly, selected." The CTA reads the same trial and price phrase.
- Contrast: body and price text at least 4.5:1 on the dark background; the footer gray must pass, not just look subtle.
- Do not signal selection with color alone: add a check icon and a border thickness change.
- Respect Reduce Motion for any animated trial timeline.
- Close X: accessibility label "Close", min 44pt.
- Buttons in the footer (Restore, Terms, Privacy) at least 44pt tall.

---

## 6. A/B test plan (RevenueCat)

### 6.1 Question
"When we attach the free trial to the **yearly** plan instead of the **weekly** plan, does revenue per new user improve?"

### 6.2 Setup
1. **In App Store Connect / Play Console:** keep both products (weekly, yearly) in the **same subscription group** (so a user cannot hold two subscriptions, Apple 3.1.2(b)). Create the intro offers you need (weekly 3 days is existing; yearly 3 days is new; Apple allows 3 days, 1-2 weeks, etc.). Remember one intro offer per group per person, so a user who trialed weekly will not get the yearly trial later. That is fine inside a test but matters for re-showing the paywall.
2. **In RevenueCat:** create two Offerings:
   - `paywall_weekly_trial` (control): weekly with trial, yearly without. Same as today.
   - `paywall_yearly_trial` (treatment): yearly with trial, weekly without.
   Keep package identifiers the same between offerings so the paywall code does not need new logic, and render the trial badge from product data (is a free trial present AND is the user eligible), not from the offering name.
3. **Experiment:** New experiment, Variant A = control, Variant B = treatment, audience **New customers**, **All customers**, 50% each (the audience percentage is the share of users who enter the experiment; the minimum is 10%). Identify users before they hit the paywall so one person on two devices is not counted twice.
4. **App requirement:** display the `current` offering; call `trackCustomPaywallImpression` because TripRank uses a custom paywall (docs, item 27).
5. **Pre-launch check:** use RevenueCat's Offering Override on test devices to see both layouts in sandbox before enrolling real users.
6. **Remote Config:** use it only as a kill switch or for copy that is not part of the test (for example the social-proof line). Do **not** use Remote Config to randomly assign users as well; two independent randomizers will mix users. [opinion]
7. **Placements/targeting:** if you have multiple paywall placements (onboarding, after trip, locked feature), the experiment must name an offering for every placement. For the first test use the single highest-volume placement and nothing else.

### 6.3 Duration and size
- Superwall's guide: at a 5% baseline, detecting a +20% relative change needs about 9,000 views per variant; +50% needs about 1,500; at a 15% baseline +20% needs about 2,500. Fewer than 1,000 paywall views per week means only large effects are detectable. I do not know your traffic, so look at your current weekly paywall views in RevenueCat and use those numbers. [data, vendor guidance]
- Run at least **14 days**, and until trials have resolved plus a 30-day revenue read (D30). Fix the end date up front. Do not stop because it "looks significant" (peeking inflates false positives to about 25-30%).
- RevenueCat: no time limit, a stopped experiment cannot be restarted, results keep updating for 400 days. Pause rather than stop if you are unsure.

### 6.4 Metrics (in this order)
1. **Primary: revenue per enrolled user at D30 (net of refunds)**, then re-read at D60 and D90. Weekly revenue accrues slowly while yearly is collected up front, so compare at the same days since install, not at the end of the test.
2. Trial start rate (fast, noisy, over-promising trap).
3. Trial-to-paid conversion.
4. Early cancellations (day-0 cancel is common for 3-day trials, items 18-19).
5. Refund rate. Superwall's example sets a safety stop if refund rate diverges by more than 2 percentage points.
6. Segment check by country and acquisition channel.
7. Guardrail: app store rating and support tickets mentioning billing.

### 6.5 Decision rule (proposal [opinion], adapted from Superwall's example)
- Ship treatment if D30 revenue per user is at least **+5%** with p < 0.05 AND the refund rate is not worse by more than 2 points AND D60 has not reversed the result.
- If the result is flat ("no result"), choose the **yearly-trial** arm for retention and fewer weekly churn cycles, or keep control if you rely on volume. Make the call explicitly; don't just default.
- If weekly wins on D30 but yearly wins on D90, you have a cash-flow vs quality trade-off. Decide with your ad spend in mind.

### 6.6 Pitfalls of running both at once
- RevenueCat enrolls each customer in only one offering experiment at a time, so two simultaneous experiments on overlapping audiences split sample and slow both. (docs)
- Running the toggle idea (if you built it for Android) alongside the plan test changes two things at once. Test one variable.
- A user who is shown arm W, takes the weekly trial, and later sees the yearly arm is no longer trial-eligible. Keep users in their arm (RevenueCat does this) and do not mix.
- Reusing the same placement for a second test later without a gap contaminates the result (Superwall).
- Trial-length and plan changes together confound the result. For test 1, use 3 days on both arms; test 7 days on yearly as test 2 (annual trial conversion rises with length, item 17).
- Optional third arm "yearly, no trial" (the control's yearly) is informative but adds sample requirement; add after the first result.

---

## 7. Compliance checklist (Apple and Google)

Tick each before submitting.

**Apple App Store (Guideline 3.1.2 and Schedule 2)**
- [ ] No switch/toggle that adds or removes a free trial. (Items 1-3.)
- [ ] The paywall says what the user gets "for the price" before the subscribe request (3.1.2(c), quoted from Apple's guidelines page: https://developer.apple.com/app-store/review/guidelines/ ).
- [ ] Billed amount is at least as prominent as the trial and any per-week/per-month equivalent near the CTA (developer-quoted 3.1.2(c) rejection wording, item 8).
- [ ] Subscription title, period, price (and unit price where relevant) shown clearly in the purchase flow, with working Terms of Use and Privacy Policy links in the app (Schedule 2 3.8(b), RevenueCat summary).
- [ ] Trial length is stated, and the post-trial price and billing period appear next to the CTA.
- [ ] Apple's allowed trial lengths only (3 days, 1-2 weeks, ...).
- [ ] Trial only shown to eligible users (one per subscription group).
- [ ] Both plans in the same subscription group; user cannot accidentally buy two variants (3.1.2(b)).
- [ ] Restore Purchases visible (3.1.1).
- [ ] Subscription period at least 7 days and ongoing value (3.1.2(a)). Weekly is exactly 7 days, so OK.
- [ ] "SAVE x%" and social-proof claims are true and substantiated.
- [ ] No looping second offer after dismissal. A single, clearly escapable offer is the lower-risk pattern per Superwall; Adapty reports Apple rejecting some second-offer flows, so treat as risky.
- [ ] Do not label the trial button in a way that hides charge (for example, only "Try for Free" large with the price tiny).
- [ ] Remote/A-B variations are allowed per Superwall, but **every** variant must be compliant.

**Google Play** (https://support.google.com/googleplay/android-developer/answer/9900533?hl=en)
- [ ] Offer duration and price after conversion stated before enrollment.
- [ ] States how and when trial converts to paid.
- [ ] Cancellation steps clear.
- [ ] Clear notice of automatic paid enrollment at trial end.
- [ ] Dismiss button present and clearly visible.
- [ ] Prices and terms localized.
- [ ] Pricing at end of trial not small or hard to read.

**Wording that is likely safe** [opinion, based on above]: "3 days free, then $29.99 per year. Renews automatically. Cancel anytime in Settings."
**Wording to avoid:** "Free trial enabled" switch labels, "$0.00 today" without the later price nearby, per-week price bigger than the actual charge.

---

## 8. Sources by type (all URLs fetched or returned by search)

**Articles/blogs**
- RevenueCat, "R.I.P. toggle paywall": https://www.revenuecat.com/blog/growth/r-i-p-toggle-paywall-we-hardly-knew-ye/
- RevenueCat, paywall redesign case studies: https://www.revenuecat.com/blog/growth/paywall-redesigns-case-studies
- RevenueCat, free trial length: https://www.revenuecat.com/blog/growth/free-trial-length
- RevenueCat, should your app stop offering free trials: https://www.revenuecat.com/blog/growth/should-your-app-stop-offering-free-trials
- RevenueCat, paywall tests: https://www.revenuecat.com/blog/growth/paywall-tests-grow-app-revenue/
- RevenueCat, how top apps approach paywalls: https://www.revenuecat.com/blog/growth/how-top-apps-approach-paywalls.md
- RevenueCat, Schedule 2 3.8(b): https://www.revenuecat.com/blog/engineering/schedule-2-section-3-8-b
- RevenueCat State of Subscription Apps 2025/2026: https://www.revenuecat.com/state-of-subscription-apps-2026/ (I could not read the full reports; a secondary summary of the 2025 report is https://www.rocketshiphq.com/revenuecat-state-of-subscription-apps-2025-summary/)
- Adapty, toggle about to be rejected: https://adapty.io/blog/your-toggle-paywall-is-about-to-get-rejected/
- Adapty, free trial vs direct purchase: https://adapty.io/blog/free-trial-vs-direct-purchase-subscription-apps/
- Adapty, weekly/monthly/annual: https://adapty.io/blog/weekly-monthly-annual-subscription-plan/
- Adapty, State of Paywalls (tests): https://adapty.io/blog/paywall-optimization-tests/
- Adapty, high-performing paywall 2026: https://adapty.io/blog/high-performing-paywall-2026/
- Adapty, paywall newsletter 22 (Cal AI, HitMeal): https://adapty.io/blog/paywall-newsletter-22/
- Adapty docs, trial toggle: https://adapty.io/docs/paywall-with-trial-toggle.md
- Superwall, Apple rules confirmed: https://superwall.com/blog/external-checkout-a-b-testing-and-trial-toggles-confirmed-apples-rules-for-ios
- Superwall, how to A/B test: https://superwall.com/blog/how-to-ab-test-a-paywall
- Superwall, Cal AI case study: https://superwall.com/case-studies/cal-ai
- Paddle, Cal AI: https://www.paddle.com/blog/what-cal-ai-taught-us-about-app2web
- MWM, Cal AI removal: https://mwm.ai/articles/apple-executes-compliance-pull-on-cal-ai-calorie-tracker-over-deceptive-billing-april-2026
- Airbridge (repeats Adapty): https://www.airbridge.io/en/blog/weekly-vs-annual-subscription-app

**Galleries and teardown sites**
- Screens Design: Cal AI https://screensdesign.com/articles/cal-ai-onboarding-paywall-analysis/ ; Flo https://screensdesign.com/articles/flo-onboarding-paywall-analysis/ ; calorie apps https://screensdesign.com/articles/calorie-tracker-app-paywall-examples/ ; roundup https://screensdesign.com/articles/mobile-app-paywall-design-examples-2026/
- Mobbin subscription paywalls: https://mobbin.com/explore/mobile/screens/subscription-paywall
- Adapty paywall newsletter: https://adapty.io/paywall-newsletter/
- Nami paywall gallery: https://namiml.com/blog/20-mobile-paywall-examples-better-conversion
- PaywallPro (DEV Community teardown series): https://dev.to/paywallpro/top-fitness-app-paywalls-ux-patterns-pricing-insights-2868
- Apphud: https://apphud.com/blog/best-performing-paywallls
- Lazyweb Strava/YouTube Music research (not opened): https://lazyweb.com/research/strava-low-density-trial-paywall , https://app.lazyweb.com/research/youtube-music-paywall-cta-experiments

**GitHub / open source**
- SuperwallKit (iOS, MIT): https://github.com/superwall/superwall-ios (as listed by ecosyste.ms: https://awesome.ecosyste.ms/projects/github.com%2Fsuperwall%2Fsuperwall-ios)
- Nami iOS Figma paywall design: https://www.github.com/namiml/figma-ios-paywall-design
- FreemiumKit (SwiftUI): https://www.Github.com/FlineDev/FreemiumKit
- Adapty paywall loading guide: https://github.com/adaptyteam/paywall-loading-guide-iOS
- Open Paywall Gallery (screenshots of ~500 real paywalls, per Indie Hackers post): https://www.indiehackers.com/post/we-opened-part-of-our-paywall-research-database-as-a-free-github-repo-58cef50585
- Flutter: RevenueCat's purchases_ui_flutter https://pub.dev/documentation/purchases_ui_flutter and third-party paywall_kit https://pub.dev/packages/paywall_kit (license/status unverified, 0.1.0)
- I did not find a Flutter-specific *trial paywall* template worth recommending. Most free repos are static UI with no purchase, restore or entitlement logic. [opinion]

**Apple / Google primary**
- Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple intro offers help: https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions
- Apple forum, 3.1.2(c) rejection of "Try for Free": https://developer.apple.com/forums/thread/841626
- Google Play, trials and intro offers: https://support.google.com/googleplay/android-developer/answer/9900533?hl=en
- Google, building user trust: https://android-developers.googleblog.com/2020/04/building-user-trust-through-more.html
- RevenueCat Experiments docs: https://www.revenuecat.com/docs/tools/experiments-v1/configuring-experiments-v1 and https://www.revenuecat.com/docs/tools/experiments-v1/experiments-overview-v1

**Social/video/forums**
- X/Twitter: Adam Lyttle's "RIP paywall toggle" post is reported by RevenueCat; I could not open X itself. **Not verified directly.**
- YouTube: my search returned no usable teardown video with a transcript. **None cited.** Suggested manual searches: the RevenueCat "Sub Club" podcast/YouTube, Superwall and Adapty channels, and the RevenueCat webinar "Roast my paywall": https://www.revenuecat.com/webinars/roast-my-paywall-roasting-the-app-stores-biggest-subscription-apps
- Reddit: I did not find a usable r/iOSProgramming, r/indiehackers, r/SaaS or r/FlutterDev thread through search. **None cited.** The closest first-hand developer reports are on the Apple Developer Forums (link above) and the RevenueCat community: https://community.revenuecat.com/general-questions-7/paywall-with-toggle-to-enable-free-trial-7373
- Indie Hackers: only the paywall research GitHub repo post above; no result thread.

---

## 9. Open questions and what I could not verify

1. **Apple's primary notice.** I could not find Apple's own rejection text or a guideline revision about toggles. Everything about the toggle ban comes from vendors (RevenueCat, Adapty, Superwall) and developer anecdotes. Ask App Review via a TestFlight submission if you want 100% certainty, but the practical answer (don't build it) is the same.
2. **Exact start of the ban.** January 2026 (RevenueCat rip-toggle post, Adapty) vs February 2026 (another RevenueCat page).
3. **Cal AI's current paywall and the April 2026 removal.** Only from commercial secondary sources; they disagree on reinstatement timing (same day vs four days).
4. **What changes in price when the HitMeal toggle moves**, and which named apps used price pattern C (separate, pricier trial product). Not found.
5. **Weekly-trial vs yearly-trial head-to-head for one app.** None found. Data are cross-app averages.
6. **Conflicting numbers inside vendors' own pages**: Adapty weekly+trial LTV is $49.27 in one place and $54.50 in another; weekly retention numbers disagree; RevenueCat 3-day-trial day-0 cancellation is 51% vs 55% depending on the page. Use these directionally.
7. **Refund rates for weekly trial vs yearly trial.** No data. Track it in your own experiment.
8. **Category.** Which App Store category is TripRank in? Adapty says trials help in Utilities/Health & Fitness/Education and hurt in Productivity/Lifestyle. Worth checking your category and consider a later no-trial arm.
9. **Close-button delay effects, "second offer" safety, and Android-only toggle value.** No controlled data.
10. **Your traffic.** I cannot size the test without your weekly paywall views and your current trial start rate.
11. **Videos, Reddit and X.** Not accessible through my search tool; the unverified items above are the ones I could not corroborate with a first-hand source. If you or another agent can watch a few YouTube teardowns (Adapty and Superwall channels, RevenueCat Sub Club), please add them here.
12. **Product facts I assumed from your brief**: weekly $4.99 with 3-day trial, yearly $29.99 (no trial today), RevenueCat as the billing layer, a custom (not RevenueCat Paywalls UI) paywall in Flutter. If any of this is wrong, parts of section 6 change.
