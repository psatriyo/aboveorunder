# Above or Under

A lightweight, single-page web tool to help anyone track whether their AI usage is pacing **under** or **above** their plan limits.

## What this project does

Given:
- when your limit **resets**, as a **day and time** or as the **"resets in" countdown** many providers show
- your usage as either **used so far %** or **remaining %**

it works out how much of the current window has passed, compares that with your usage, and says whether you are under pace, on pace, slightly above or above, and what to do about it.

### Features

- **Several limits:** track up to 8 side by side, tightest first. Each is weekly, monthly or a 5-hour window.
- **Leads with what to do:** how much you can use per day (or hour), or how long to pause.
- **Knows how old your number is:** it shows when you last updated it, marks the verdict as out of date after a day (an hour for 5-hour windows), and asks for a new number once the window has reset.
- **Days off:** even pace skips the weekdays you mark.
- **History:** your readings are kept in the browser and drawn against an even pace, with the previous window behind them. The projection uses your recent rate as well as the average.
- **Remembers your inputs** in localStorage, and keeps open tabs in step.
- **Works offline** and can be added to the Home Screen.
- **Calendar file** for the reset, and a **link** that fills in a limit.
- English / Bahasa Indonesia / Español, light and dark mode following your system, and a mobile layout.

### Links

Values after the `#` are filled in when the page opens, then removed from the address. Browsers don't send that part to the server. Handy for bookmarks, another device or an iPhone Shortcut:

```
https://limit.pyudi.com/#limit=Codex&used=42
https://limit.pyudi.com/#limit=Codex&window=week&reset=fri-21:00&used=42&off=sat,sun
```

| Key | Value |
| --- | --- |
| `limit` | Name. Updates the limit with that name, or adds it. Without it, the limit on screen is updated. |
| `window` | `week`, `h5` or `month`. Only used for a new limit. |
| `reset` | `fri-21:00` for weekly, `15-09:00` for monthly. |
| `in` | Countdown such as `2d5h30m`, in place of `reset`. |
| `used` or `left` | Whole percentage. |
| `off` | Days off, such as `sat,sun`. |

---

## Tech stack

- Plain **HTML + CSS + JavaScript** in one file
- No frameworks, no dependencies, no build step
- Runs directly in the browser, including from `file://`

---

## Project structure

- `index.html`: the whole app. Its `<script id="core">` holds constants, translations and the pure pace maths (no DOM), and the second script handles the UI.
- `test/core.test.js`: tests for the core script, run with Node's built-in test runner.
- `manifest.webmanifest`, `icons/`: what Add to Home Screen uses.
- `sw.js`: offline support. It asks the network first, so a new release shows right away.
- `og.jpg`: link preview image.
- `.github/workflows/test.yml`: runs the tests on every push and pull request.

---

## How the calculation works

1. Find the window containing now:
   - **weekly:** the saved reset moment, rolled forward or back by whole weeks
   - **monthly:** the reset day and time, using the last day in shorter months
   - **5 hours:** the saved start plus 5 hours. It doesn't repeat, because the next window starts with your next message.
2. `evenPace% = time passed / length of the window * 100`, counting only days that aren't days off.
3. If the visitor enters remaining usage, `used% = 100 - remaining%`. A number entered before the window began is dropped.
4. `difference = used% - evenPace%`, and the verdict is the first that fits:
   - `used% >= 100` → **limit reached**
   - under 2% of the window passed and at most 10% used → **too early to tell**
   - `|difference| < 1` → **on pace**
   - `difference < 0` → **under pace**
   - `difference < 10` → **slightly above**, otherwise **above pace**
5. The projection starts from the moment of your last reading. Its rate is the average so far, or the mean of that and your recent rate when an earlier reading is available.

A weekly reset is stored as a timestamp, so it stays put if you travel or the clocks change. A monthly one follows the local clock.

---

## Run locally

Option 1: open directly
- Double-click `index.html` in your file explorer.

Option 2: serve locally
```bash
python3 -m http.server 8000
```
Then open `http://localhost:8000`.

## Test

Requires Node 18 or newer; there is nothing to install.
```bash
npm test
```

---

## Deploy

This repo is GitHub Pages friendly (static files only).

- Push to the publishing branch (commonly `main`)
- Ensure Pages is enabled in repository settings
- `CNAME` sets the custom domain; the link preview tags in `index.html` point at it too

---

## Notes

This tool is provider-agnostic and for pacing guidance only. It depends on manually entering your usage percentage from whichever AI service you use.
