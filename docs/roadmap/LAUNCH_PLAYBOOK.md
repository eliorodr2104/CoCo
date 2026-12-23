# CoCo · Launch & Distribution Playbook

22 December 2026 · [Architecture roadmap](ARCHITECTURE_AUDIT.md) · [Milestone index](../issues/INDEX.md)

A practical playbook for earning developer trust, validating real workflow advantages, and building adoption for CoCo from zero, without relying on a pre-existing audience.

## Core thesis

Most successful developer tools grow through three distinct phases that are easy to confuse:

1. **Credibility before launch.** Developers trust tools built by people who already share honest, opinionated engineering work in public and visibly use their own product to build itself.
2. **Recurring utility inside real workflows.** Growth comes when the product becomes part of daily demonstrations (showing how to inspect a diff, recover a session, or switch agents without losing context) rather than standalone announcement posts.
3. **Frictionless recognition.** Only *after* users return repeatedly does it make sense to invite them to star the repository or share a workflow. Asking for social proof before establishing repeat utility measures noise instead of retention.

## Positioning from zero

Generic labels like *"native"*, *"cleaner"*, or *"multi-agent"* rarely give developers a concrete reason to switch from tools they already know. The sharper question for CoCo is:

> **When three agents are working at once, can you still tell exactly what you are approving?**

Target audience: **macOS developers** who juggle multiple concurrent agent conversations, read diffs carefully, and need reliable permission boundaries.

Core promise: **Interrupt, verify, and resume without losing your reading position or confusing projects.**

Key commercial advantage to preserve: **zero lock-in.** Users keep their existing provider subscriptions, CLI tools, and local workflows. Switching interfaces should have near-zero switching cost.

## What makes a developer switch (validation principles)

- **Show concrete pain, not feature lists.** Contrast two workflows on the same task, such as reading history mid-scroll while another agent requests write access and a third streams output.
- **Let users reproduce every claim.** Publish sample projects, exact setup steps, and failure cases alongside demos. Credibility comes from showing *where* CoCo loses as clearly as where it wins.
- **Dogfood publicly.** Use CoCo to build CoCo and record short, focused clips solving real bugs or reviewing real diffs.
- **Turn skeptics into useful conversations.** Answer technical comparisons (native AppKit vs. web stacks, local-first vs. remote runners, CLI vs. GUI boundaries) calmly and with measured data rather than hype.
- **Avoid premature star prompts.** Any optional in-app link to GitHub should wait until a user has completed multiple real sessions, and never interrupt an active task.

## Blind side-by-side evaluation protocol

Before making public performance or UX claims, validate the core hypothesis with a small, reproducible test (12 macOS developers who already run multi-agent coding workflows):

1. **Observe first.** Ask participants to recall the last time they lost context or nearly approved the wrong change. If that friction doesn't show up naturally, refine the positioning before building a launch campaign.
2. **Isolate the UI.** Prepare two equivalent demo repositories with no private data. Run on the same Mac, window size, provider, and model version. Separate model latency from UI responsiveness, alternate order and projects (6 participants per order).
3. **Assign a verifiable task.** Start mid-scroll in an active conversation. A second agent asks to edit a file while a third streams output. The participant must:
   - Identify the correct project and target file.
   - Reject an out-of-scope action.
   - Return to their original reading anchor.
   - Quote the exact line needing revision.
   Measure seconds to return, project-confusion errors, wrong approvals, and requests for help.
4. **Separate preference from retention.** Show unbranded A/B clips first for initial impressions, then publish paired interactive results (medians, failures, and where alternatives win). Seven days later, check which app participants opened spontaneously for a *second* real project.
5. **Pre-commit decision thresholds.**
   - Continue pushing the core promise if **≥ 8 / 12** participants return to the right reading position faster without extra approval errors, **and ≥ 6 / 12** reopen CoCo spontaneously within a week.
   - Investigate **every** improper approval before any public demo.
   - If clips win admiration but week-two retention lags, study the *second session* before increasing distribution.

## First 30 days (starting without an audience)

| Window | Focus | Signal to look for |
| --- | --- | --- |
| **Days 1–7** | Publish a reproducible multi-agent workflow benchmark useful even to people who never install CoCo. Ask experienced developers how they would tighten the method. | Concrete edge cases and feedback on what users refuse to give up in their current setup. |
| **Days 8–14** | Invite three distinct peers: a Swift maintainer who reviews many PRs, a developer sharing Claude/Codex workflows, and a writer covering macOS developer tools. Provide the demo repo with explicit freedom to publish flaws. | At least one independent run outside the author's Mac. |
| **Days 15–21** | Once the build meets quality gates, run the blind test. Publish a silent-friendly 20–30 s clip, the uncut recording, and reproducible test assets. Scope claims strictly to verified features. | Viewers can explain the difference in one sentence and reproduce it themselves. |
| **Days 22–30** | Share one case where CoCo lost, the fix that followed, and a re-test from the same developer (with consent). Pair a long-form walkthrough with a short highlight and the written protocol. | Spontaneous second projects, actionable bug reports, and unprompted third-party demos. |

### Demo hooks grounded in real footage

Use only uncut, real recordings and leave the verdict open:

- *"I left three agents running and went to lunch. When I got back, which one was about to touch the wrong file?"*
- *"Same Mac, same diff, two interfaces. Which one made the bad line obvious first?"*
- *"Someone showed me their fastest keyboard workflow in another tool. I re-ran the test using their shortcut."*

## Simple attribution funnel

Track five sequential signals without invasive telemetry; distinct links per write-up and a small opt-in feedback group are enough:

1. Visits
2. First run started
3. First task completed
4. Spontaneous return within 7 days
5. Unprompted public share / issue report

Read bottlenecks directly from the drop-off:
- High visits, few starts → simplify onboarding and CLI discovery.
- Completed first task, no return → inspect the second-project experience (persistence, workspace switching, diff review).
- Returning users, quiet externally → ask what single artifact they'd show a colleague.

## Product principle to preserve

Make every guide, comparison, and benchmark genuinely useful even to someone who stays on their existing tool. That keeps the cost of discovery low, earns peer trust early, and lets real usage carry the story.
