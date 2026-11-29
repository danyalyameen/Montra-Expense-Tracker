# Third-party agent skills

Skills in `.claude/skills/` copied from public GitHub repositories, with
their licenses. Each was scanned with
[NVIDIA SkillSpector](https://github.com/NVIDIA/SkillSpector) v2.13.7
(static analysis, `--no-llm`) and the findings were reviewed by hand before
installing. Scanned on 2026-11-28.

| Skill(s) | Source (commit) | License | Scan verdict | Review notes |
|---|---|---|---|---|
| hallmark | Nutlope/hallmark (`04977e1`) | MIT | CRITICAL, 26 findings | False positives: font CDN links in HTML examples, photo names in `photos.json`, linter regexes, a safety checklist flagged as SSRF. Real behaviour: its Node scripts use the network (puppeteer, fonts, photos) and `imagegen.mjs` calls Together AI **only if `TOGETHER_API_KEY` is set**; do not set it. Written for websites; its principles (tokens only, transform/opacity motion, reduced-motion fallbacks, no tracked-caps labels) apply to the app too. |
| ponytail, ponytail-review, ponytail-audit, ponytail-help, ponytail-debt, ponytail-gain | DietrichGebert/ponytail (`ebd8654`) | MIT | SAFE (all 6) | Skills only. The upstream plugin's hooks were **not** installed, so nothing runs automatically. |
| security-audit | cloudflare/security-audit-skill (`c1c8a8c`) | MIT | CRITICAL, 14 findings | False positives: it is a security-audit skill, so its checklists mention credentials and debug modes, and its tests reject paths like `/etc/passwd`. |
| skill-inspector | NVIDIA/SkillSpector (`636e429`) | Apache-2.0 | CAUTION (coverage only) | Only "referenced file not fully analysed" findings. Uses the `skillspector` CLI. |
| animate, animation-performance, animation-vocabulary, apple-design, ask-emil, emil-design-eng, find-animation-opportunities, gestures, learn-taste, remove-animations | emilkowalski/skills (`64eb3de`) | MIT | SAFE | Web-first animation guidance; the principles carry over to Flutter. Skipped from this repo: choreograph and improve-animations (DO_NOT_INSTALL, not yet reviewed), review-animations, break-ui, prototype and mobile-native (CAUTION), and animate-expo, ask-sonner, pick-ui-library and write-swift (other stacks). |
| karpathy-guidelines | multica-ai/andrej-karpathy-skills (`2c60614`) | MIT (per README; no LICENSE file upstream) | SAFE | |
| accessibility-engineering, debugging-and-error-recovery, documentation-and-adrs, frontend-ui-engineering, incremental-implementation, performance-optimization, planning-and-task-breakdown, test-driven-development, deprecation-and-migration | addyosmani/agent-skills (`e997ac5`) | MIT | SAFE (all 9) | Skipped from this repo: security-and-hardening and shipping-and-launch (DO_NOT_INSTALL, not yet reviewed) and 13 CAUTION skills. |
| mobile-agent-testers | pierridotite/mobile-agent-testers (`8922361`) | MIT | SAFE (0/100) | Instructions only, no scripts. It sets up a separate public testers repo whose workflow runs Claude Code agents on emulators and simulators; the user runs `setup.sh` and handles every credential themselves. See `docs/testing/agent-testers.md`. |

## Not installed yet

- Scan timed out (5 minutes each): Leonxlnx/taste-skill and the main
  ui-ux-pro-max skill; need a longer scan before a decision.
- Flagged and not yet reviewed by hand: the DO_NOT_INSTALL and CAUTION skills
  noted above, mattpocock/skills (35 of 39 SAFE, 4 flagged) and
  obra/superpowers (8 of 15 SAFE).
- anthropics/skills: mostly document tools (docx, pptx, xlsx, pdf) that this
  project does not need.

Not planned: affaan-m/ECC (replaces the agent harness with its own hooks,
memory and instincts), JuliusBrussee/caveman (forces terse replies),
awesome-* lists (lists, not skills).

## Vetting a new skill

```bash
python3 -m venv .venv-skills && .venv-skills/bin/pip install skillspector
.venv-skills/bin/skillspector scan path/to/skill --no-llm
```

Treat any finding as something to read, not a verdict: review the flagged
lines, then install only the skill folders you need, never upstream hooks.
