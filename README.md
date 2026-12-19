# rockbox-gym

A Lua plugin for [Rockbox](https://www.rockbox.org/) that turns your iPod into a gym log: follow your weekly routines, log sets, weight and reps with the click wheel, track cardio by time and distance, no phone needed.

Built for the **iPod Video (5th / 5.5th generation)**. It only uses the standard Rockbox Lua API, so it should work on any device running Rockbox.

## Features

- **Routines**: split your program into workouts (e.g. *Upper A*, *Lower A*, *Run*), each with its own exercises
- **Goals per exercise**: target sets, rep range and rest time, with progress shown as `2/4` and `ok` when done
- **Strength sets**: weight (kg) and reps adjusted with the wheel; previous values are pre-filled
- **Cardio**: log duration and optional distance
- **Rest timer**: starts after each set, counts toward the exercise's rest time and beeps when it's over
- Each entry is written to disk immediately, so nothing is lost if the battery dies
- Daily summary with total sets, volume (weight × reps) and cardio minutes
- Undo last entry, with confirmation
- **Water tracker**: log each drink in ml and see today's total against a daily goal
- Everything exported as CSV, ready for Excel, pandas or R

## Installation

1. Install Rockbox on your iPod with [Rockbox Utility](https://www.rockbox.org/wiki/RockboxUtility).
2. Connect the iPod to your computer and create a `workout` folder at the root.
3. Copy `workout.lua` to `/workout/workout.lua`.
4. Copy `examples/exercises.txt` to `/workout/exercises.txt` and edit it with your own program. If the file doesn't exist, the plugin creates a sample one.
5. On the iPod: **Files → workout → workout.lua**.

> Tip: hold **Select** on `workout.lua` and choose *Add to shortcuts* for quicker access.

Set the iPod's clock in **Settings → System → Time & Date**, since each entry's date comes from it.

## Writing your routines

`exercises.txt` is plain text, one exercise per line:

```
[Upper A]
Bench press          | 4x8-10   | 90
Lat pulldown         | 4x8-12   | 90
Triceps pushdown     | 3x10-12  | 0
Barbell curl         | 3x10-12  | 60
Cardio: Incline walk | 25-30 min

[Run]
Cardio: Easy run     | 35-45 min
```

| Part | Meaning |
|---|---|
| `[Name]` | Starts a new workout/routine |
| `Name` | Exercise name (shown on screen; keep it short) |
| `4x8-10` | Goal: 4 sets of 8–10 reps. The number before `x` is used for progress |
| `90` | Rest in seconds. Optional (default 90). Use `0` for the first exercise of a superset |
| `Cardio:` | Prefix that switches the exercise to time + distance logging |
| `# ...` | Comment line, ignored |

The same exercise can appear in more than one routine (e.g. *Leg curl* on two leg days): its history is shared, so the last weight used is always pre-filled.

For timed holds such as planks, set the weight to 0 and use the reps field for seconds.

## Controls

| Button | Action |
|---|---|
| Wheel | Navigate menus / adjust values |
| Select | Confirm / move to the next field |
| Menu | Go back (exits the plugin from the main menu) |

### Logging

1. **Start workout** → choose the routine → choose the exercise (the cursor starts at the first unfinished one)
2. **Strength**: set weight → Select → set reps → Select → **[ Save set ]**
3. **Cardio**: set minutes → Select → set distance (optional, 0.1 km per click) → Select → **[ Save ]**

After saving a set, the cursor returns to the weight with the same values and the rest timer starts.

### Water

**Water** shows today's total, a progress bar toward the daily goal and your last drinks.

- Wheel: change the amount (50 ml per click; starts at your last drink, or 250 ml)
- Select: add a drink with that amount
- Hold Select: delete the last drink, with confirmation

## Files on the iPod

```
/workout/
├── workout.lua       # the plugin
├── workout.csv       # log of every entry (created automatically)
├── water.csv         # water log: date,time,ml (created automatically)
└── exercises.txt     # your routines
```

### CSV format

```csv
date,time,routine,exercise,set,weight_kg,reps,minutes,km
2026-12-11,18:42,Upper A,Bench press,1,40.0,10,,
2026-12-11,18:44,Upper A,Bench press,2,40.0,8,,
2026-12-11,19:20,Upper A,Incline walk,1,,,30,2.4
```

Strength rows fill `weight_kg` and `reps`; cardio rows fill `minutes` and, if logged, `km`.

`water.csv` has one row per drink:

```csv
date,time,ml
2026-12-11,09:15,250
2026-12-11,11:40,500
```

Reading it in Python:

```python
import pandas as pd

df = pd.read_csv("workout.csv", parse_dates=["date"])
strength = df[df["minutes"].isna()].assign(volume=lambda d: d["weight_kg"] * d["reps"])
cardio = df[df["minutes"].notna()]

strength.groupby(["date", "exercise"])["volume"].sum()
cardio.groupby("date")[["minutes", "km"]].sum()
```

## Configuration

At the top of `workout.lua`:

| Variable | Default | Description |
|---|---|---|
| `WEIGHT_STEP` | `10` | Increment per click, in tenths of a kg (`5` = 0.5 kg, `25` = 2.5 kg) |
| `START_WEIGHT` | `200` | Starting weight for an exercise with no history (20.0 kg) |
| `DEFAULT_REPS` | `10` | Starting reps when the goal has no rep range |
| `DEFAULT_REST` | `90` | Rest in seconds when the line doesn't specify one |
| `DEFAULT_MIN` | `30` | Starting minutes for a cardio with no history or goal |
| `REST_BEEP` | `true` | Beep when the rest time is over |
| `WATER_GOAL` | `2500` | Daily water goal in ml |
| `WATER_STEP` | `50` | Water amount change per click, in ml |
| `WATER_CUP` | `250` | Starting drink amount when there is no history |

> Rockbox Lua only supports integers, so weight and distance are handled internally in tenths.

## Notes

- Commas in names are replaced with `;` so they don't break the CSV.
- Any language works in `exercises.txt`, as long as your Rockbox font has the characters you use.

## License

MIT
