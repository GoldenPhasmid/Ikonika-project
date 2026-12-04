# Store screenshots

One set of eight screens serves every store listing: the App Store, Google Play and the Microsoft
Store. Each screen is posed by launch settings rather than by hand, so any platform that can launch
the app with environment variables can retake the set the same way.

## The set

The order is the listing order. Every screen runs on a seeded copy of a real learning history (see
[Data](#data)) with the French dictionary installed.

| # | Screen | What it shows | Launch setting |
| --- | --- | --- | --- |
| 1 | Today | Lufi held on a Paw Boop frame | `IKONIKA_STORE_SHOT_LUFI=paw-boop:32:Happy` |
| 2 | Flip | "le lit" revealed at rest: a gender-coloured noun, its phonetic, an example | `IKONIKA_STORE_SHOT_PRACTICE=flip` |
| 3 | Book | A full page of *Les Malheurs de Sophie*, unknown words highlighted, read-aloud paused on one sentence | `IKONIKA_STORE_SHOT_BOOK=Les Malheurs de Sophie\|poup\|bois blanc` |
| 4 | Dictionary word | "glace": four meanings, topic tags, the learner's own card | `IKONIKA_STORE_SHOT_WORD=glace:noun` |
| 5 | Sentence tiles | "Build from the translation", three of eight tiles placed | `IKONIKA_STORE_SHOT_SENTENCE=compose:3:254301` |
| 6 | Vocabulary | Not started, learning and learned counts, progress rings at every stage | `IKONIKA_STORE_SHOT_SCREEN=vocabulary` |
| 7 | Free library | The free books shelf | `IKONIKA_STORE_SHOT_SCREEN=reader:free` |
| 8 | Account | Streak, goals, study time, the calendar grid, recall rate | `IKONIKA_STORE_SHOT_SCREEN=settings:account` |

Every launch also sets `IKONIKA_STORE_SHOT_LUFI=paw-boop:32:Happy`, `IKONIKA_STORE_SHOT_SWIPE=0` and
`IKONIKA_STORE_SHOT_CARD=lit`, and passes `-headless -keep-dictionaries -database-file=<seeded db>`.
Each setting writes a line containing "store shot" to the log once its screen is posed; the
capture scripts wait for that line.

### What each setting does

- `IKONIKA_STORE_SHOT_LUFI=clip:frame:eyes` stops Lufi on one frame of a clip with the given eyes.
- `IKONIKA_STORE_SHOT_PRACTICE=flip` opens that practice drill from launch.
  `IKONIKA_STORE_SHOT_CARD=lit` puts the card with that target word first, and Flip shows its word
  side. `IKONIKA_STORE_SHOT_SWIPE=0` reveals the card and holds it dragged that share of the screen
  width, negative toward "I forgot". The set uses 0: any drag looked like a broken layout.
- `IKONIKA_STORE_SHOT_BOOK=title|chapter|sentence` opens the Reader and downloads the free book with
  that title if it is missing. It turns on unknown-word highlighting, scrolls to the first chapter
  whose title contains the second part, and pauses read-aloud on the sentence holding the third.
  The parts are plain ASCII fragments ("poup" for "poupée"), since a Windows launch script garbles
  accents. The pause needs the platform's speech to start playing first.
- `IKONIKA_STORE_SHOT_WORD=headword:partOfSpeech` opens the dictionary on that word. "glace" is
  feminine in every meaning, so its headword carries the gender colour; "livre" splits across
  genders and reads as "mixed".
- `IKONIKA_STORE_SHOT_SENTENCE=exercise:placed:sentenceId` starts that sentence exercise once its
  sentences are ready. It swaps the sentence into the picked set, shows it first and places that
  many answer tiles. 254301 is "Sa maison est au pied de la montagne."
- `IKONIKA_STORE_SHOT_SCREEN=screen:section` opens any screen `resetTo` knows by name. The section
  part works on two screens. `reader:free` switches the Reader to its free books, since the default
  shelf lists the account's own books. `settings:account` opens the Account page scrolled to the
  language stats, past a sign-in card that a build without sync shows greyed out.

## Store requirements

| Store | Device | Size | Count | Notes |
| --- | --- | --- | --- | --- |
| App Store | iPhone 6.9" | 1320 x 2868 portrait (also 1290 x 2796, 1260 x 2736) | 1 to 10 | PNG or JPEG, no alpha |
| App Store | iPad 13" | 2064 x 2752 portrait (also 2048 x 2732) | 1 to 10 | Required because the app runs on iPad |
| Google Play | Phone | Each side 320 to 3840 px, long side at most 2.3 times the short | 2 to 8 | Recommendations need at least four at 1080 x 1920 or more, in 9:16 |
| Google Play | Large screens (tablet, Chromebook) | 1080 to 7680 px, 16:9 or 9:16 | 4 to 8 | One section covers 7-inch and 10-inch tablets |
| Microsoft Store | Desktop | 1366 x 768 or larger, up to 3840 x 2160 | 1 to 10 | PNG; captions up to 200 characters; no added logos or marketing text |

Sources: Apple's screenshot specifications in App Store Connect help, Google Play's "Add preview
assets" help page and Microsoft's "App screenshots, images, and trailers" page, read 2026-12-04.

The Pixel emulator captures 1080 x 2400, which Google Play accepts but is not 9:16. A listing that
should qualify for recommendations needs the captures framed or cropped to 9:16.

## Platforms

| Platform | How the set is taken | State |
| --- | --- | --- |
| iPhone 6.9" | The iOS workflow with `screenshots` ticked | Wired, not yet run |
| iPad 13" | The same job, on an iPad Pro 13-inch simulator | Wired, not yet run; the tablet layout is untested with every setting |
| Android phone | The settings reach the app through the `extraenvvars` launch extra, as `scripts/tools/walk-android.py` passes its walks | No capture script yet |
| Android tablet | As the phone, on a tablet emulator | No capture script yet; tablet layout untested |
| Windows desktop | None | The settings live in the mobile QML; the desktop screens have none |
| Desktop preview | Debug app with `-mobile` through Ghost | Used to pose every screen so far |

### iOS

The iOS workflow runs in the public `GoldenPhasmid/Ikonika-project`, since its macOS jobs skip a
private repository. Copy the work into its `ios-dev` branch with `publish-snapshot.py`, commit it
there, and start the workflow on `ios-dev` with `screenshots` ticked. It runs a `screenshots` job
per device: it boots that simulator, sets the status bar to 9:41 with a full battery and installs
the French dictionary. It then runs `.github/actions/simulator-walk.py shots`, which launches the app once per screen with a
fresh copy of the seeded database, and saves each capture as PNG plus a JPEG copy without the
alpha channel the App Store refuses. The job keeps `screenshots-iphone` and `screenshots-ipad` as
artifacts, each image with its log. A screen whose log line never appears gets one more try
on a rebooted simulator, since a stalled simulator launches the app but never draws it. A screen
that fails twice fails the job, and its image is still kept.

### Desktop preview

`build-msvc.ps1` builds the Debug app; launch it with the settings above plus `-mobile` on a Ghost
hidden desktop. The capture is the phone layout at the window's size, not a store size: use it to
judge a pose, not as the listing image.

## Data

The screens run on a real learning history, which must not sit in the public repository in the
clear. `.github/actions/screenshot-backup.enc` holds it. `scripts/tools/pack-screenshot-backup.py
pack` strips what no screen shows, then compresses and encrypts the rest with AES-256. It strips
search history, cloud and favourite books, book cards, erasures, deleted cards and the reminder
text. It keeps the sync journal, which the Account recall rate reads. The `SCREENSHOT_DB_KEY`
Actions secret of `Ikonika-project` holds the passphrase. To use a newer backup, pack it under a
new passphrase and replace both.

`scripts/tools/seed-screenshot-stats.py` turns the unpacked backup into the screenshot database. It
rewrites the daily stats as an imperfect habit, with missed days, light days and a short recent
streak. It marks cards past the learned stability as learned, and stages a finished review so the
Vocabulary list opens on a spread of progress. It fills the history up to the day it runs, so seed
on the day of the capture: a database seeded a day early breaks the streak and leaves today's cell
reading "No study". The seeded database lives in `build/app-store/`, which git ignores.

## Content rules

- Show only public-domain books. The account's own shelf holds copyrighted titles, which is why
  shot 7 opens the free books.
- Show no account name or email. The headless launch is signed out, and shot 8 scrolls past the
  account card.
- Keep the status bar at 9:41 on iOS.
