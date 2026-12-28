# Become

(Called Gym and Tonic at first. The folder and the storage names keep that name on purpose, so Vercel and saved diaries keep working.)

My gym diary, as an installable web app.

| Tab | What it does |
|---|---|
| Today | Which gym day it is, a dot for every day (purple = went, empty = did not), and Start session |
| Food | Snap a meal for a calorie estimate, or add by hand. Calories and macros (protein, carbs, fat) against your goal |
| Progress | Attendance (week, month, year, streak) and Workouts (body weight chart, every session) |
| Profile (top right of Today) | Goal, gym fee, gym days a week, backup |

A session: day, activity and trainer/alone → body weight → exercises with sets (gym) or minutes (sport, cardio, recovery) → Finish.
Nothing is saved until the first exercise or the minutes are in; that also marks the day present.

- Exercises start at 3 sets of 8 reps and can't go below that: `src/core/sets.js`.
- The activity list is WHOOP's, copied in November 2026: `src/core/activities.js`.

Goal: a few questions give daily calories and macros (`src/core/goal.js`, Mifflin-St Jeor formula, no AI).

## Run

```bash
npm install
npm run dev
```

```bash
npm test
```

## Put it on Vercel

1. Vercel → Add New Project → import this repo.
2. Set **Root Directory** to `gym-and-tonic`. Everything else is automatic.
3. For meal photos only, add two Environment Variables, then redeploy:

| Name | Value |
|---|---|
| `ANTHROPIC_API_KEY` | A paid key from platform.claude.com. Set a monthly spend limit there |
| `GYM_PASSCODE` | A long passcode you make up, at least 8 characters. The app asks for it once |

`npm run dev` doesn't run `api/`; use `npx vercel dev` to try photos locally.

## Good to know

- The diary lives only in the browser (`localStorage`), on one device. Profile → Backup saves and restores a file.
- Meal photos are sent to Anthropic for the estimate and are not kept by the app. The model (`claude-opus-5-6`) requires 30-day data retention at Anthropic.
- Voice uses the browser's own speech engine.
- Headings are set in Dune Rise by Fontswan, under the SIL Open Font License (`public/dune-rise-licence.txt`).
