# Rekordbox 7.2.19 TrackInfo reference — excluded from discovery

Status: independently observed and retained for diagnostic fallback only.

These paths MUST NOT be used as input, a search center, a ranking hint, or a
validation oracle when testing the application's general TrackInfo discovery
workflow. They are intentionally kept outside `data/offsets-macos`.

## Observed paths

```text
Deck 1: 5683920 0  280 38 90 28 100 6
Deck 2: 5683920 8  280 38 78 28 100 6
Deck 3: 5683920 10 280 38 50 28 100 6
Deck 4: 5683920 18 280 38 50 28 100 6
```

## First observation

```text
Deck 1: I Like To Move It
Deck 2: BAD TIMES (Imael Angel) Remix - Best Deep House 2026
Deck 3: SexyBack
Deck 4: Technotronic - Pump Up the Jam (Lyrics)
```

## Independent validation after Rekordbox restart

The process PID and ASLR base changed. All four paths survived and returned:

```text
Deck 1: Dance for me (Groove Safari Remix)
Deck 2: Estelle, Kanye West, P.D.M. - In My American Boy (DANROS MashUp)
Deck 3: Florence + The Machine - You've Got The Love (DE SOFFER REMIX)
Deck 4: Nelly Furtado All good things (Effendisco remix)
```

Raw validation summary:

```text
valid=4 tested=4 decks=4
```

## Permitted use

- Manual diagnostic fallback after an independent discovery attempt fails.
- Comparison after a general-purpose discovery workflow has produced its own
  paths without access to this reference.
- Regression testing only when the tested code is explicitly told that this is
  reference-based validation rather than discovery.

