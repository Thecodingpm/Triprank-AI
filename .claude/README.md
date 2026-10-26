# Claude Code setup

This repository uses a layered Claude Code configuration:

1. Root `CLAUDE.md` contains short, durable TripPulse facts and safety constraints.
2. Global `~/.claude/skills/` contains reusable workflows shared across repositories.
3. `.claude/skills/` contains TripPulse-specific Flutter/Firebase/release procedures.
4. `.claude/commands/` contains only explicit gates that are useful to invoke by name.

The application code and existing `.claude/settings.local.json` were preserved. No MCP server, plugin installer, hook, background process, or paid image API was added.

Existing Claude project memory also contains a standing preference to auto-push a final design iteration after a secret scan. This setup does not copy that volatile preference into `CLAUDE.md`, change it, or add automation; review it as session/project memory before any future push.

## Global skills

| Skill | Origin and status | Activation |
| --- | --- | --- |
| `brainstorming` | Vendored from `obra/superpowers` (MIT), reviewed | Ambiguous or creative feature/design work |
| `planning` | Adapted from `obra/superpowers` writing-plans | Multi-step, risky, architectural work |
| `executing-plans` | Adapted from `obra/superpowers` executing-plans | Implementing an existing plan |
| `systematic-debugging` | Vendored from `obra/superpowers` (MIT), reviewed | Bugs, failures, unexpected behavior |
| `test-driven-development` | Vendored from `obra/superpowers` (MIT), reviewed | Behavior changes and bug fixes |
| `verification-before-completion` | Vendored from `obra/superpowers` (MIT), reviewed | Before completion/pass/fixed claims |
| `code-review` | Adapted from Superpowers review workflows | Meaningful changes and pre-merge review |
| `git-safety` | Custom, informed by Superpowers and Matt Pocock guardrails | Broad edits, branch/commit/push work |
| `frontend-design` | Adapted from official `anthropics/skills` | UI/design work; pair with project conventions |
| `flutter-animation` | Custom, informed by Flutter APIs and frontend-design | Flutter motion and animation |
| `skill-creator` | Vendored from official `anthropics/skills` | Creating or improving skills |

Pinned source snapshots used during setup: Superpowers `b739a8a`, Anthropic skills `dbd4588`, and Matt Pocock skills `5beb35b`. Re-review upstream changes before updating files.

## Project skills

- `flutter-project`: Riverpod/go_router architecture, testing, lifecycle, and Dart verification.
- `firebase-review`: Auth, Firestore, Storage, rules, indexes, Functions, security, and cost.
- `performance-audit`: measured Flutter, map/GPS, animation, network, and Firestore performance review.
- `release-check`: non-destructive release readiness and explicit evidence reporting.

Skills are selected from their frontmatter descriptions when the request matches. They can also be invoked explicitly by name in Claude Code. A skill body should stay focused; move large references into a `references/` folder only when a real need appears.

## Explicit commands

- `/verify`: run the completion evidence gate for the current work.
- `/release-check`: run the project release checklist.
- `/ui-review`: inspect a UI change against the existing design system and accessibility states.
- `/animate`: apply the Flutter animation workflow to the requested interaction.

Commands are thin entry points, not second copies of the skills.

## Safe maintenance

Before updating a vendored skill, inspect the upstream diff, especially scripts, hooks, network calls, credential access, and install instructions. Copy only the required Markdown/resources, preserve local adaptations, validate frontmatter, and review the resulting diff. Do not run third-party installers blindly. To disable a skill, rename its directory outside the active skills path or remove only that skill after confirming it is not referenced by another skill.

## Daily workflow

Use a short request for small changes. For a bug, provide the symptom and reproduction; debugging, tests, and verification should activate naturally. For a significant feature, expect a concise plan, incremental implementation, focused tests, review, and final evidence. For UI or motion, mention the screen and desired interaction; the design and animation skills should preserve the current visual language. For Firebase changes, include the data flow if known so the security/cost review can be precise.

Token efficiency is intentional: inspect targeted files first, follow imports outward only as needed, skip generated output/caches, use targeted tests while iterating, and broaden checks only when risk justifies it.

## Future integrations

Potential next additions are GitHub/PR review, Firebase emulator helpers, browser/Playwright testing, and documentation lookup. Add an MCP only when it is reputable, clearly useful, low-overhead, and its permissions are understood.

For future image generation, keep the boundary explicit: Claude/Argon plans and requests an approved image tool; the image model returns PNG/JPEG/SVG into a project-owned assets directory; Flutter references the checked-in asset. Use environment variables or managed credentials, never hardcoded keys, and require a human-approved provider/tool before adding it.
