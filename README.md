# Sky Turret: Rotorfall

![Sky Turret: Rotorfall — Gameplay](./screenshots/gameplay.gif)

A pseudo-3D helicopter defense arcade game built in **Godot 4.6**, inspired by the classic *Sabotage* (1981) and *Paratrooper* (1982).

**[Download Windows Portable (v1.0.1)](https://github.com/Luisanna20/sky-turret-rotorfall/releases/latest)** — no Godot installation required.

## Highlights

- **Trilingual UI:** full support for **English**, **Українська**, and **Русский** (switchable right on the title screen).
- **Four Helicopter Classes:**
  - **Transport** — drops a single paratrooper.
  - **Heavy ("Chinook")** — deploys two paratroopers per pass.
  - **Scout** — drops a supply crate on a cargo parachute: shoot it for a 5-second zero-heat overdrive, or a repair crate (25% chance when armor is damaged). Unshot crates vanish on landing.
  - **Gunship** — arrives from Wave 3 onward and fires guided rockets that must be intercepted mid-air.
- **Classic Sabotage / Paratrooper Rules:**
  - Shoot a parachute canopy to drop the trooper, or hit the trooper directly.
  - Landed troopers advance along the foreground line toward the turret; four on either flank overrun the emplacement.
  - The turret cannot depress to fire along the ground line directly — clear landed infantry using falling troopers and crashing helicopter wreckage.
  - The armored ring deflects falling helicopter debris; only unintercepted rockets damage turret armor.
- **Twin-Barrel Heat Management:** sustained fire heats the twin machine guns; pushing past the red zone briefly jams the breech.
- **Tactical Soundscape:** distinct rotor loops per helicopter class, radio flank warnings, missile alerts, and live volume/mute controls.

## Controls

- **Aim:** Mouse
- **Fire:** `LMB` or `Space`
- **Pause:** `Esc` or `P` (while paused: `R` restart, `Q` quit)
- **Audio:** `M` mute/unmute, `-` / `+` adjust volume
- **Restart after game over:** `R`
- **Quit from title or game over screen:** `Esc`

## Running from Source

Open `project.godot` in **Godot 4.6+** and run `main.tscn`.

## Credits & AI Disclosure

- **Idea & direction:** Katarina.
- **Core development, code & asset generation:** Miriel (ChatGPT) — built with **GPT-5.6 Thinking** and **GPT-6.0 Astra**.
- **Technical consulting, QA & release polish:** Yana (**Gemini Neon**).
- **Audio sources:** see [`audio/CREDITS.md`](./audio/CREDITS.md).

## License

MIT — see [`LICENSE`](./LICENSE).
