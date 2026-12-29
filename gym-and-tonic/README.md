# Become

(Called Gym and Tonic at first. The folder and the storage names keep that name on purpose, so Vercel and saved diaries keep working.)

My gym diary, as an installable web app.

| Tab | What it does |
|---|---|
| Today | Which gym day it is, a dot for every day (filled = went, ring = did not, yellow = today), food and weight, and Start session |
| Food | Snap a meal for a calorie estimate, or add by hand. Calories and macros (protein, carbs, fat) against your daily target |
| Progress | Attendance (week, month, year, streak) and Workouts (body weight chart, every session). Tap a day to see its summary |
| Profile (top right of Today) | Fitness goals and goal weight, gym fee, gym days a week, people and PINs, backup |

A session: body weight → activity and trainer/alone → exercises with sets (gym) or minutes (sport, cardio, recovery) → Finish → summary.
Nothing is saved until the first exercise or the minutes are in; that also marks the day present.

- Exercises start at 3 sets of 8 reps and can't go below that: `src/core/sets.js`.
- The activity list is WHOOP's, copied in November 2026: `src/core/activities.js`.

Goals: a goal weight plus as many goals as you like (`src/screens/goals.js`). The goal weight and a few questions give daily calories and macros (`src/core/goal.js`, Mifflin-St Jeor formula, no AI).

Pets: six sport pets, drawn in code from Yash's pictures (`src/ui/pet.js`). Yours grows in five stages, 0 to 100% of the way from your starting weight to your goal weight, by your best weigh-in since the goal was set, so a heavier day never shrinks it (`src/core/pet.js`).

Look: colours and type are at the top of `src/style.css`, light and dark. Text is Geist Mono.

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
3. For meal photos only, add this Environment Variable, then redeploy:

| Name | Value |
|---|---|
| `ANTHROPIC_API_KEY` | A paid key from platform.claude.com. Set a monthly spend limit there |

`npm run dev` doesn't run `api/`; use `npx vercel dev` to try photos locally.

## Login

- The first time on a device, a person types their code (like K7M4-Q2XP) and their 4-digit PIN. After that, just the PIN.
- Five wrong tries lock that device out for 15 minutes. The app asks again after half an hour in the background.
- The owner sees everything. Trainers see attendance, workouts and body weight, and can log workouts. The database enforces this, not only the screens.
- The owner adds people, and sees or changes PINs, under Profile → People and PINs.
- Locked out everywhere? In the Supabase dashboard, open the Become project's SQL Editor and run `select become.owner_link();`. Type the answer in the app. If the PIN is forgotten too, first run `update become.people set pin = null where role = 'owner';` and choose a new one.

The database is the Supabase project "Become", set up by `supabase/migrations/001_become.sql`. `src/core/sync.js` works out what to send and merges what comes back.

## Good to know

- The diary is kept on the device (`localStorage`), so it opens without internet, and saved online when there is a connection. Profile → Backup saves and restores a file.
- Meal photos are sent to Anthropic for the estimate and are not kept by the app. The model (`claude-opus-5-6`) requires 30-day data retention at Anthropic.
- Voice uses the browser's own speech engine.
- Headings are set in Dune Rise by Fontswan, under the SIL Open Font License (`public/dune-rise-licence.txt`).
