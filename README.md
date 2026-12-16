# Necromancy skill mod for RuneScape: Dragonwilds

Raise what you kill, or harvest its soul and save it for a fight that deserves it.

An unofficial fan mod, not affiliated with or endorsed by Jagex. Nothing is playable yet.

- **Design and plan:** [docs/SPEC.md](docs/SPEC.md)
- **Start here with Claude Code:** [docs/KICKOFF.md](docs/KICKOFF.md)

## Setup (Windows)

1. Install Python 3.10+, then run `python -m pip install -r requirements.txt`.
2. Install UE4SS 4.0.0 or newer and RuneSchema 1.0.2 or newer. Skills and spells need RuneSchema 1.0.
3. Copy `config.example.ini` to `config.ini` and check the paths.
4. Run `make schemas`, `make doctor` and `make test`.

`make dev` validates, installs and starts the game. Close the game before installing.
