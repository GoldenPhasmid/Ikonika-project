"""Even out a copy of a trainer database's daily stats for store screenshots.

Real histories make a poor Account screen: one heavy review day sets the scale and flattens every
other cell to the lightest colour, rows written before schema 42 carry no study time, and days
studied in another language leave gaps. This rewrites one language pair's DailyStats as a
plausible, imperfect habit: missed days that cluster on weekends, light days with a quick review
only, a short unbroken recent streak, a daily goal met on about half the days, and study time in
proportion to the words seen.

Real days keep their counts, capped so no single day dwarfs the rest, though some are dropped as
missed; missing days are filled. Cards that reached the learned stability are marked learned, as
their next review would: a schema migration put them back on the schedule, which leaves My
Vocabulary showing none learned. A spread of cards, learned through barely started, is then marked
changed last, as a review session just finished would leave them, so the top of My Vocabulary
shows progress at every stage rather than the words added most recently. The daily reminder is
turned off, or the app opens on the system's notification permission prompt.
Every row is written under the database's own device id. The input file is never changed.

Usage:
    python scripts/tools/seed-screenshot-stats.py INPUT OUTPUT [--language fr] [--native en]
        [--from 2026-08-10] [--to today] [--goal 20] [--seed 7] [--learned-stability 90]
"""

import argparse
import datetime
import random
import shutil
import sqlite3
import sys

Epoch = datetime.date(1970, 1, 1)
StreakDays = 12
MissChance = 0.10
WeekendMissChance = 0.28
LightDayChance = 0.18
GoalChance = 0.55
BusiestDay = 130
SecondsPerWord = 11
LastReviewed = [(4, 2), (3, 3), (2, 2), (1, 2)]


def ToDay(Date):
    return (Date - Epoch).days


def ParseDate(Text):
    if Text == "today":
        return datetime.date.today()
    if Text == "yesterday":
        return datetime.date.today() - datetime.timedelta(days=1)
    return datetime.date.fromisoformat(Text)


def Main():
    Parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    Parser.add_argument("input")
    Parser.add_argument("output")
    Parser.add_argument("--language", default="fr")
    Parser.add_argument("--native", default="en")
    Parser.add_argument("--from", dest="first", default="2026-08-10")
    Parser.add_argument("--to", dest="last", default="today")
    Parser.add_argument("--goal", type=int, default=20)
    Parser.add_argument("--seed", type=int, default=7)
    Parser.add_argument("--learned-stability", type=float, default=90)
    Arguments = Parser.parse_args()

    shutil.copyfile(Arguments.input, Arguments.output)
    Connection = sqlite3.connect(Arguments.output)

    Columns = {Row[1] for Row in Connection.execute("PRAGMA table_info(DailyStats)")}
    if not Columns:
        sys.exit("No DailyStats table in " + Arguments.input)
    if "StudySeconds" not in Columns:
        # Same statement as the schema 42 migration, which skips the column once it exists.
        Connection.execute("ALTER TABLE DailyStats ADD COLUMN StudySeconds INTEGER NOT NULL DEFAULT 0")

    DeviceRow = Connection.execute("SELECT Value FROM LocalState WHERE Key = 'DeviceId'").fetchone()
    if DeviceRow is None:
        sys.exit("No DeviceId in LocalState of " + Arguments.input)
    DeviceId = DeviceRow[0]

    Pair = (Arguments.language, Arguments.native)
    Real = {}
    for Day, Learned, Reviewed in Connection.execute(
        "SELECT Day, SUM(LearnedCount), SUM(ReviewedCount) FROM DailyStats "
        "WHERE TargetLanguage = ? AND NativeLanguage = ? GROUP BY Day",
        Pair,
    ):
        Real[Day] = (Learned, Reviewed)

    First = ToDay(ParseDate(Arguments.first))
    Last = ToDay(ParseDate(Arguments.last))
    if First > Last:
        sys.exit("--from is after --to")

    Random = random.Random(Arguments.seed)
    Rows = []
    for Day in range(First, Last + 1):
        InStreak = Day > Last - StreakDays
        IsWeekend = (Epoch + datetime.timedelta(days=Day)).weekday() >= 5
        # Early weeks are lighter, as a habit forming would be.
        Ramp = min(1.0, 0.55 + 0.45 * (Day - First) / max(1, Last - First - 30))

        # Real days can be dropped too, or the recent months read as one unbroken run.
        if not InStreak and Random.random() < (WeekendMissChance if IsWeekend else MissChance):
            continue
        if Day in Real:
            Learned, Reviewed = Real[Day]
            Reviewed = min(Reviewed, Random.randint(70, 105))
            if Learned == 0 and Random.random() < 0.25:
                Learned = Arguments.goal
        elif Random.random() < LightDayChance:
            Learned = 0
            Reviewed = Random.randint(8, 25)
        else:
            Learned = Arguments.goal if Random.random() < GoalChance else Random.choice([0, 5, 10, 15])
            Reviewed = int(Random.randint(25, 95) * Ramp)

        Words = Learned + Reviewed
        if Words == 0:
            continue
        Words = min(Words, BusiestDay)
        Reviewed = Words - Learned

        Seconds = int(Words * SecondsPerWord * Random.uniform(0.8, 1.25))
        Evening = datetime.datetime.combine(Epoch + datetime.timedelta(days=Day), datetime.time(19, Random.randint(0, 59)))
        Updated = int(Evening.timestamp() * 1000)
        Sessions = (1 if Learned else 0) + (1 if Reviewed else 0)
        Rows.append((Day, *Pair, DeviceId, Learned, Reviewed, 0, Arguments.goal, Updated, Sessions, Seconds))

    with Connection:
        Connection.execute(
            "DELETE FROM DailyStats WHERE TargetLanguage = ? AND NativeLanguage = ? AND Day BETWEEN ? AND ?",
            (*Pair, First, Last),
        )
        Connection.executemany(
            "INSERT INTO DailyStats (Day, TargetLanguage, NativeLanguage, DeviceId, LearnedCount, ReviewedCount, "
            "DueCount, GoalCount, LastUpdatedDate, CompletedSessions, StudySeconds) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            Rows,
        )
        Strong = [Row[0] for Row in Connection.execute(
            "SELECT Id FROM Cards WHERE TargetLanguage = ? AND NativeLanguage = ? AND Deleted = 0 "
            "AND CompletedDate IS NULL AND Stability >= ?",
            (*Pair, Arguments.learned_stability),
        )]
        Connection.executemany(
            "UPDATE Cards SET LeitnerStage = 4, CompletedDate = ?, DueDate = NULL WHERE Id = ?",
            [(Last - Random.randint(0, 40), CardId) for CardId in Strong],
        )
        Connection.execute("UPDATE SyncedSettings SET Value = 'false' WHERE Key = 'reminder/enabled'")
        Reviewed = []
        for Stage, Count in LastReviewed:
            StageCards = [Row[0] for Row in Connection.execute(
                "SELECT Id FROM Cards WHERE TargetLanguage = ? AND NativeLanguage = ? AND Deleted = 0 "
                "AND LeitnerStage = ? AND Stability IS NOT NULL ORDER BY Id",
                (*Pair, Stage),
            )]
            Reviewed += Random.sample(StageCards, min(Count, len(StageCards)))
        Random.shuffle(Reviewed)
        Now = int(datetime.datetime.now().timestamp() * 1000)
        Connection.executemany(
            "UPDATE Cards SET LastUpdatedDate = ? WHERE Id = ?",
            [(Now - Index * 60000, CardId) for Index, CardId in enumerate(Reviewed)],
        )
    Connection.close()

    Goals = sum(1 for Row in Rows if Row[4] >= Arguments.goal)
    Minutes = sum(Row[10] for Row in Rows) // 60
    print(f"{len(Rows)} days written, {Last - First + 1 - len(Rows)} missed, {Goals} goals reached, "
          f"{Minutes // 60} h {Minutes % 60} min studied, {len(Strong)} cards marked learned")


if __name__ == "__main__":
    Main()
