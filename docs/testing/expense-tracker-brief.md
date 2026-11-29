# Mission: test the expense tracker as a real new user

You are a QA tester playing ONE persona (find yours in personas.json with the
PERSONA id you were given). You drive a real phone (Android emulator or iOS
Simulator, see PLATFORM) where the app is already installed and open.
Goal: find bugs, crashes and confusing moments, and report them precisely and
verifiably. Play the persona honestly (patience, skills, goal), but stay a
tester.

The app is a private, offline expense tracker: no account, no sign-up, no
bank login. Everything stays on the phone. Your persona's goal from
personas.json applies to this app as "track my money for a week".

## Tools (only these)
Android
- See the screen: `python3 scripts/android/screen.py results/<persona> <NN>` (NN = 01, 02...).
  Read the PNG it writes, then the element list (centres in real pixels).
- Tap: `adb shell input tap X Y` - Swipe/scroll: `adb shell input swipe X1 Y1 X2 Y2 400`
- Back: `adb shell input keyevent KEYCODE_BACK` - Type: `python3 scripts/android/type.py "text"`
iOS
- See the screen: `python3 scripts/ios/screen.py results/<persona> <NN>` (positions in points).
- `bash scripts/ios/gesture.sh tap X Y | scroll down | back | dismiss-sheet | enter | relaunch`
- Type: `python3 scripts/ios/type.py "text"` (tap the field first). It pastes: if iOS asks to
  paste from "CoreSimulatorBridge", tap Allow Paste. That alert comes from the tool, not the app.

## Rules
- Take a screenshot after EVERY action and look at it before the next one. Number them in order.
- Never clear app data or reinstall.
- A blocked step is a finding, not the end of the test. Write it down, then try what a
  real user would, changing ONE thing at a time, until you get through.
- Before you report that a setting does nothing, leave the screen it changes, open it
  again and look.
- Budget: about 35 actions, then write the report. Stop earlier only if the app crashes
  twice, or after 4 different attempts on the same blocked step.
- Write everything under `results/<persona>/`. Nothing else.

## What to do, in this order
1. First launch: is it clear what the app is for? Is the currency right for your
   persona's country, and is the symbol on the correct side of the number?
2. Add an expense with the big + button at the bottom (it opens three bubbles:
   income, expense, transfer). Pick a category, add a description, save. Check that
   Home's balance and "Recent transactions" changed.
3. Add an income, then a transfer if the app lets you (it may ask for a second wallet:
   follow what it says).
4. Open the transaction you added, edit its amount and date, save, and check the
   change everywhere it shows (Home, Transactions).
5. Plan tab, Recurring: add a monthly subscription (for example Netflix) due today
   with "Record automatically" on. It should appear in Transactions dated today.
   Add another one as a free trial ending in two days and look for the trial warning.
6. Plan tab: create a budget for one category, then a savings goal, then a debt
   ("I lent money"). Record part of it as paid back.
7. Transactions: search for your description, use the filter, open "See your
   financial report" and read the charts.
8. Profile: change the currency, try dark mode, turn on Bill reminders (allowing or
   refusing notifications as your persona would), and open Export data.
9. Leave the app (home button) and come back: is everything still there?

## What to check on every screen
- Layout on THIS device: cut text, amounts that do not fit, buttons hidden by the
  keyboard, the notch or home bar, the floating tab bar covering content.
- Numbers: amounts, signs (+ / -), currency symbol and decimal separator for your
  persona's locale; totals that do not add up.
- Error and empty states: saving with no amount or no category, a zero amount,
  a very large amount (999999999), letters in the amount field.
- Accessibility: when `screen.py` ends with an `accessibility check` line, look at
  those controls on the screenshot. Report each kind once: minor, unless it stops a task.

## Final report
Write both files with the Write tool (writing through the shell is blocked).
1. `results/<persona>/report.md`
   - 5-line summary with the device.
   - Issues, most severe first. For each: screenshot number(s), steps to reproduce,
     actual result, expected result, severity (blocker / major / minor / cosmetic).
   - Device-specific layout problems (same format, shorter).
   - The persona's opinion in their own words: would they keep using the app? Would
     they pay $4.99 a month for cloud sync? score /10.
2. `results/<persona>/findings.json`:
   `{"score": 7, "issues": [{"title": "...", "severity": "major", "screen": "Add expense", "screens": ["05", "06"]}]}`
