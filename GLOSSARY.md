# Rhythm

A personal eating rhythm, urge, and weekly movement tracking domain for a single user.

## Language

### Eating and urges

**Intake**:
One caloric eating or drinking occasion, recorded with a timestamp, a Portion Rating, and an optional note. Water, black coffee, and plain tea are not Intakes, and every other food or drink with calories counts as one.
_Avoid_: Meal, snack, beverage, food log, entry

**Portion Rule**:
One line of free text written by the user that defines a planned portion, such as "one normal plate, no seconds".
_Avoid_: Portion guide, serving rule, calorie limit

**Portion Rating**:
A single judgement of an Intake against the Portion Rule, chosen from "smaller than planned", "as planned", or "larger than planned".
_Avoid_: Portion score, serving size, grade

**Urge**:
A recorded craving with a timestamp, a short note on what was craved, an intensity from 1 to 5, a trigger (bored, stressed, tired, hungry, social, or saw food), an outcome (rode it out, ate something, or swapped it), and an optional link to an Intake.
_Avoid_: Craving log, temptation, impulse

### Fasting, checks and targets

**Fasting Window**:
The overnight span from the last Intake of one day to the first Intake of the next day, counted toward the calendar day the fast ends. Water, black coffee, and plain tea do not break a Fasting Window.
_Avoid_: Fast timer, eating window

**Day Checks**:
The three independent checks shown side by side for a calendar day, with no combined daily verdict. They cover Intake count against the daily range (unlogged, under, pass, or over), Fasting Window against the pass target, and whether any Intake had a Portion Rating of "larger than planned".
_Avoid_: Daily score, streak, adherence status, daily verdict

**Targets**:
The user's goal values stored with the calendar day they take effect, so past days remain judged against the Targets in force on those days. Targets cover the daily Intake range, Fasting Window pass and stretch hours, weekly Home Workout and Brisk Walk counts, and the Portion Rule.
_Avoid_: Settings, rules, goals, thresholds

### Movement, review and reminders

**Movement**:
Weekly physical activity tracked in two kinds, Home Workout and Brisk Walk, sourced from Apple Health or manual ticks and counted against weekly Targets for a Monday to Sunday week.
_Avoid_: Workout streak, step count, exercise log

**Home Workout**:
A strength, functional strength, HIIT, core training, yoga, or Pilates workout lasting 15 minutes or more from Apple Health, or a manual tick for that day.
_Avoid_: Gym session, resistance training

**Brisk Walk**:
A walking workout lasting 30 minutes or more from Apple Health, or a manual tick for that day.
_Avoid_: Daily steps, stroll

**Weekly Review**:
A summary of a Monday to Sunday week calculated on demand from that week's Intakes, Urges, Day Checks, and Movement.
_Avoid_: Weekly report, AI summary, coach review

**Nudge**:
The single optional daily evening reminder that fires only when no Intake has been logged that day.
_Avoid_: Push alert, alarm, nag
