# TripRank Onboarding Redesign — Personalization, Payoff & Trust Before the Paywall

## Intent and why

TripRank's current onboarding (`lib/ui/onboarding/onboarding_screen.dart`, 10 steps)
is functional but generic — nothing in it reacts to what the person just told it,
there's no payoff moment, and no trust signal. Right after it finishes, the user
hits a hard paywall (`EnroadPaywallView`, `allowDismiss: false`) with zero
investment built up. The user's own assessment: "it sucks, honestly."

A competitor onboarding was screen-recorded and analyzed during this project
(a family screen-time app, "SocialLite") and showed a transferable pattern:
personalize using the user's own answers, build to a personalized payoff,
show real trust proof, *then* ask. Its content (screen-time guilt framing,
25-40 screens) does not transfer to a driving app and will not be copied.

This project is about making TripRank's *existing* 10-step onboarding earn the
paywall ask that already sits right after it — not building a new funnel from
scratch, and not changing the monetization model.

## Goals

- Keep the existing 10-step structure and its functional purpose (vehicle
  type, name/avatar, country, drive frequency, account save, info screens,
  location permission, goal, "ready" screen). Polish, don't replace.
- Reuse the existing "how often do you drive" / "what's your goal" answers
  (already collected in steps 4 and 8) to personalize a new payoff screen —
  no new data collection beyond what's already asked, unless the builder
  finds one additional light input clearly worth adding.
- Add a **personalized payoff screen**, inserted after step 8 and before the
  final "ready" step: a projected driver-score range framed positively and
  safety-neutrally (never framed around speed, risk, or danger — see
  anti-goals). The score-counting/arc-filling visual on this screen is the
  **one signature animated moment** of the flow, built with the existing
  `NeonProgressRing` widget (`lib/ui/widgets/neon_progress_ring.dart`) —
  a neutral, already-animated (`TweenAnimationBuilder`, easeOutCubic) glow
  ring with no speed/dashboard connotation. (Correction from an earlier
  draft of this doc: "AVG SCORE" on Analytics/Reports is a plain stat card,
  not a dial — there is no existing circular score visual to match. The
  app *does* have a tachometer/speedometer-styled arc used on the paywall
  and HUD cockpit screens; that one must **not** be reused here, since its
  visual register is the same car-dashboard/speed imagery the anti-goals
  below are steering away from.)
- `lib/ui/onboarding/animations/` already contains three fully-built but
  completely unreferenced widgets from an earlier onboarding attempt —
  `AnalyticsAnimation`, `AchievementAnimation`, `MapRouteAnimation`. None is
  a drop-in match for the payoff dial (they're ambient/looping decorative
  animations, not a one-shot count-to-a-value dial), but they're real,
  working, on-brand assets worth reusing as background decoration or for
  other moments in this flow rather than building from scratch. Check them
  before writing new animation code.
- Add a **real-review trust screen**, styled as a native review card, using
  TripRank's actual live Play Store reviews (4.8★, e.g. the Shahzaib Shahid
  review) — not fabricated copy. Placed immediately before the existing
  paywall step.
- A short celebration (confetti) on the final "ready" step, using the
  `lottie` package (already a dependency — see `pubspec.yaml:43`) and a
  free Lottie confetti asset with a transparent background.
- Consistent transition timing/easing across all onboarding steps. Spend
  the "wow" budget on the one signature moment (the payoff dial), not on
  animating every screen equally.

## Non-goals

- Not rebuilding onboarding into a long multi-screen marketing funnel.
- Not changing where or whether the hard paywall appears — it stays
  immediately after onboarding, exactly as today. (Softening/removing the
  hard paywall was discussed separately in this project and is explicitly
  out of scope here.)
- Not reworking any post-onboarding app screens — user's own words: "the
  app is still pretty good after that."
- Not copying SocialLite's literal screens, copy, or visual assets.

## Anti-goals (failure even if it technically works)

- Any copy or visual implying unsafe driving, speed, or risk stats. TripRank
  was already rejected once by Apple for reckless-driving-adjacent content
  (see `ec9aa1c`, `eb32798` in git history) — the payoff screen's framing
  must stay positive/safety-oriented only.
- A fabricated or overly specific numeric claim on the payoff screen (e.g.
  a precise dollar savings figure with no real basis). The projected score
  must read as a typical/illustrative range, not a guarantee.
- Over-animating every screen — if everything moves, nothing feels special.
- Noticeably increasing total time-to-complete onboarding.

## Constraints

- Flutter/Riverpod/go_router, reuse existing onboarding step machinery and
  styling in `lib/ui/onboarding/onboarding_screen.dart` rather than a parallel
  implementation.
- `lottie: ^3.3.1` is already a dependency — no new package needed for the
  confetti moment.
- The review screen must use real, current review content already visible
  on TripRank's live Play Store listing — not invented quotes.
- Must pass `dart format`, `flutter analyze`, and existing onboarding tests;
  follow this repo's `flutter-project` and `flutter-animation` skill
  conventions for the new animated payoff dial.

## Decisions already made

- **Paywall position: unchanged.** Still shown immediately after onboarding
  completes, hard-gated as today. (My recommendation during brainstorming;
  the alternative — softening the hard paywall itself — stays a separate,
  not-yet-decided topic.)
- **Signature moment: a native counting/arc-filling score dial** on the new
  payoff screen, reusing the app's existing circular-score visual language
  rather than an imported Rive/Lottie gauge. (My recommendation; flagged
  below for the user to confirm or correct.)
- **Completion celebration: Lottie confetti**, free asset, transparent
  background, played once on the final "ready" step.
- **Three structural additions**, inserted between the existing step 8
  ("what's your goal") and the existing final "ready" step: the payoff
  screen, then the review screen, then onward to the unchanged paywall step.

## What's left to the builder

- Exact copy/wording for the new payoff and review screens.
- The exact (simple, defensible) formula behind the projected score range —
  e.g. derived from vehicle type + stated drive frequency, not a real
  predictive model. Must stay illustrative, not a guaranteed-outcome claim.
- Exact animation timings/curves for the dial and for step transitions
  (default to `NeonProgressRing`'s existing easeOutCubic/1400ms unless
  there's a clear reason to change it).
- Exact Lottie confetti asset selection (e.g. from
  https://lottiefiles.com/free-animations/confetti) and its license check.

## Decided during builder check (my call, flag if wrong)

- **New screens use the same tap-to-continue pattern as every existing
  onboarding step** (an enabled/disabled "Continue" button), not an
  auto-advancing timer. This keeps the anti-goal ("don't noticeably
  increase time-to-complete," since the user controls pacing) and existing
  accessibility behavior intact, and matches the existing step machinery
  constraint already in this doc.
- **The review-trust screen is platform-aware with a safe fallback**: show
  a review actually sourced from the store the user is currently on (Play
  Store content on Android, App Store content on iOS) when available;
  if the current platform doesn't yet have enough review content, fall
  back to a generic trust badge (star rating + review count, no single
  quoted review) rather than showing an out-of-platform review verbatim.

## Open question for the user (blocking)

- **Is it okay to show a real reviewer's actual name/handle and quote
  as an in-app testimonial**, the way it's already public on the Play
  Store listing — or should it be anonymized/paraphrased instead? Citing
  a public store review inside a paywall-adjacent marketing moment is a
  different use than the store listing itself, and only the user can make
  that call.
