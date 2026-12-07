# In-app labelling

The training label in `features_labeled.parquet` is `phubbing = proximity_flag`: it says
whether someone was nearby, not whether the phone use was phubbing. The app now collects
real answers so that a later model can learn the actual question: *given someone is near,
is this phone use phubbing?*

## How answers are collected

| Prompt | When | Buttons → answer |
|---|---|---|
| **Nudge feedback** | On every nudge the app delivers (banner stays 10 s) | Fair → `phubbing`, It was fine → `fine`, I'm alone → `alone` |
| **Check-in** | Bluetooth says someone is near, the user unlocked or switched app, and no nudge fired. Asked **regardless of the model score**, so labels also cover moments the model missed. | Yes, a bit → `phubbing`, No, it's fine → `fine`, I'm alone → `alone` |

Closing a prompt or letting it time out records `ignored`.

Check-in limits (`CheckInConfig`): at most 3 a day, at least 45 min apart, 35 % chance on
each eligible event, never during quiet hours. Users can turn check-ins off in
Settings → Your data → *Help improve detection*. Nudge feedback is always offered.

## Where the data lives

`labels.jsonl` in the app's private support directory, one JSON object per prompt. Nothing
is sent off the phone. *Delete all my data* removes the file. Phase 3 moves the records
into the drift database with the same fields.

Settings → *Export my answers* writes `phubb_labels_<timestamp>.csv`. On Android it goes
to `Android/data/<package>/files/`, which you can copy over USB.

## CSV columns

| Column | Meaning |
|---|---|
| `prompted_at_ms`, `answered_at_ms` | When the prompt appeared / was answered (empty if ignored) |
| `prompt` | `nudge` or `checkIn` |
| `answer` | `phubbing`, `fine`, `alone`, `ignored` |
| `label` | `1` = phubbing, `0` = fine, empty = no label (`alone` / `ignored`) |
| `event_at_ms`, `event_type`, `app_package` | The phone event that triggered the prompt |
| `proximity`, `rssi` | Bluetooth state at the event |
| `score`, `threshold` | Model probability and the flag threshold in force |
| `unlock_freq_1h` … `is_weekend` | The 8 raw (unscaled) model features, same names and order as `FEATURE_COLUMNS` in `phubb_free/model/preprocessing.py` |

## Using the labels

- Rows with a `label` are training/evaluation rows for the "someone is near" case.
  Keep a hand-checked slice as the real test set.
- `prompt == nudge` rows are biased towards high scores (a nudge only fires above the
  threshold); `checkIn` rows are not. Evaluate on check-ins, or weight by prompt type.
- `alone` answers are Bluetooth false positives: feed them back into the Phase 1 proximity
  evaluation.
- The fraction of `ignored` prompts tells you whether the check-in rate is too high.
