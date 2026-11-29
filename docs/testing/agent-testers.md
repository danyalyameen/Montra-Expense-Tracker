# AI testers on real emulators and simulators

Two layers of on-device testing, both on GitHub's free runners (this repo is
public):

1. **Emulator workflow** (`.github/workflows/emulator.yml`, in this repo,
   runs on every push): a scripted walk through the app on two Android
   emulators, with screenshots. No model, no secrets, free.
2. **mobile-agent-testers** (a separate repo, run when you want): Claude
   Code agents use the app like real people on up to 20 phones at once,
   Android and iOS, in many languages, and write bug reports with
   screenshots. Source: <https://github.com/pierridotite/mobile-agent-testers>
   (MIT, 2.7k stars). Its Claude Code skill is installed in
   `.claude/skills/mobile-agent-testers` (SkillSpector: SAFE).

## What mobile-agent-testers needs from you

Everything with credentials happens on your Mac, never in a chat:

- The GitHub CLI (`brew install gh`, then `gh auth login`) and openssl
  (already on macOS).
- Claude access for the agents: either your Claude Pro/Max subscription
  (`claude setup-token` gives a token) or an Anthropic API key.
  `setup.sh` asks for it in your terminal and stores it as a GitHub secret.
- About $0.15 to $0.55 of model usage per phone per run (their published
  runs). With a subscription, 20 phones at once can use a 5-hour window in
  about 15 minutes; run 4 to 8 at a time.

Reports, screenshots and build logs are encrypted with a key that stays on
your Mac, because logs of a public repo are public.

## One-time setup (on your Mac)

```bash
gh repo create expense-tracker-testers --public --template pierridotite/mobile-agent-testers --clone
```

```bash
cd expense-tracker-testers && ./setup.sh
```

Copy this app's brief into the testers repo:

```bash
mkdir -p briefs && curl -fsSL https://raw.githubusercontent.com/danyalyameen/Montra-Expense-Tracker/main/docs/testing/expense-tracker-brief.md -o briefs/expense-tracker.md && git add briefs && git commit -m "Brief for the expense tracker" && git push
```

(Until this branch is merged, take the file from
`claude/pensive-hawking-v4mvdy` instead of `main`.)

## Running it

A first run, 4 Android phones that cover the riskiest layouts (small phone,
200% text, Hindi, dark mode) and 2 iPhones:

```bash
gh workflow run agent-testers.yml -f source_repo=danyalyameen/Montra-Expense-Tracker -f ref=claude/pensive-hawking-v4mvdy -f app_dir=. -f app_id=com.example.expense_tracker -f framework=flutter -f brief=briefs/expense-tracker.md -f android_personas=anna,grace,ravi,malik -f ios_personas=clara,sven
```

Then download and decrypt the reports:

```bash
bash scripts/collect.sh $(gh run list --workflow agent-testers.yml -L 1 --json databaseId -q '.[0].databaseId')
```

Open `runs/<id>/SUMMARY.md`, and share it (or the folder) in a Claude Code
session on this repo to turn confirmed issues into fixes.

Good next runs: `lucia` (tablet), `layla` and `amira` (Arabic, right to
left), `mehmet` (Turkish text, emoji, very long input), `noah` (largest iOS
text), `kenji` (flaky network, leaving the app mid-task).

Once the app id changes from `com.example.expense_tracker` to the real one,
update `app_id`.
