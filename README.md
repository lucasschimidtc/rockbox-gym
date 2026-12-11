# rockbox-workout

A Lua plugin for [Rockbox](https://www.rockbox.org/) that turns your iPod into a gym log: track exercises, sets, weight and reps with the click wheel, no phone needed.

Built for the **iPod Video (5th / 5.5th generation)**. It only uses the standard Rockbox Lua API, so it should work on any device running Rockbox.

## Features

- Log sets with weight (kg) and reps, adjusted with the wheel
- Each set is written to disk as soon as you save it, so nothing is lost if the battery dies
- Weight and reps from your previous set are pre-filled
- Rest timer that starts as soon as you save a set
- Shows today's sets and, if you haven't done the exercise yet today, what you did last time
- Daily summary with total volume (weight × reps)
- Undo last set, with confirmation
- Exercise list editable on a PC or with the Rockbox on-screen keyboard
- Everything exported as CSV, ready for Excel, pandas or R

## Installation

1. Install Rockbox on your iPod with [Rockbox Utility](https://www.rockbox.org/wiki/RockboxUtility).
2. Connect the iPod to your computer and create a `workout` folder at the root.
3. Copy `workout.lua` to `/workout/workout.lua`.
4. (Optional) Copy `examples/exercises.txt` to `/workout/exercises.txt` and edit it as you like. If the file doesn't exist, the plugin creates one with the default list.
5. On the iPod: **Files → workout → workout.lua**.

> Tip: hold **Select** on `workout.lua` and choose *Add to shortcuts* for quicker access.

Set the iPod's clock in **Settings → System → Time & Date**, since each set's date comes from it.

## Controls

| Button | Action |
|---|---|
| Wheel | Navigate menus / adjust weight and reps |
| Select | Confirm / move to the next field |
| Menu | Go back (exits the plugin from the main menu) |

### Logging a set

1. **Log a set** → choose the exercise
2. Turn the wheel to set the **weight** → Select
3. Turn the wheel to set the **reps** → Select
4. Select on **[ Save set ]**

After saving, the cursor returns to the weight with the same values, and the rest timer starts.

## Files on the iPod

```
/workout/
├── workout.lua       # the plugin
├── workout.csv       # log of every set (created automatically)
└── exercises.txt     # exercise list, one per line
```

### CSV format

```csv
date,time,exercise,set,weight_kg,reps
2026-12-11,18:42,Bench press,1,40.0,10
2026-12-11,18:44,Bench press,2,40.0,8
```

Reading it in Python:

```python
import pandas as pd

df = pd.read_csv("workout.csv", parse_dates=["date"])
df["volume"] = df["weight_kg"] * df["reps"]
df.groupby(["date", "exercise"])["volume"].sum()
```

## Configuration

At the top of `workout.lua`:

| Variable | Default | Description |
|---|---|---|
| `WEIGHT_STEP` | `10` | Increment per click, in tenths of a kg (`5` = 0.5 kg, `25` = 2.5 kg) |
| `START_WEIGHT` | `200` | Starting weight for an exercise with no history (20.0 kg) |
| `DEFAULT_REPS` | `10` | Starting reps for an exercise with no history |

> Rockbox Lua only supports integers, so weight is handled internally in tenths of a kg.

## Notes

- Commas in exercise names are replaced with `;` so they don't break the CSV.
- Any language works in `exercises.txt`, as long as your Rockbox font has the characters you use.

## License

MIT
