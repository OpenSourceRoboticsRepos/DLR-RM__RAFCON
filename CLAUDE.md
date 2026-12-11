# CLAUDE.md

## What this is

RAFCON (RMC Advanced Flow Control, DLR Institute of Robotics and Mechatronics) is a Python framework for
programming robot tasks as **hierarchical state machines** with concurrency (barrier and preemptive
concurrency states), data flows, scoped/global variables, reusable libraries and IDE-like debugging
(step into/over/out, backward stepping, breakpoints, execution history). It ships a GTK3 graphical editor
(`rafcon`) and a headless core (`rafcon_core`). State machines are stored as folders of JSON files plus
one `script.py` per execution state. Python >= 3.9, middleware-independent (ROS 2 usable from inside states).

## Build

```bash
sudo apt install python3-dev python3-pip libcairo2-dev pkg-config libgirepository1.0-dev \
                 gir1.2-gtk-3.0 gir1.2-gtksource-3.0
pip install "setuptools>=83" && pip install -e .     # deps from pyproject.toml (pdm-backend)
pip install pytest pytest-timeout libsass && python3 pre_build.py   # CSS from SCSS + .mo translation files
```

## Run

- GUI: `rafcon [-o <state machine folder>]`
- Headless: `rafcon_core -o <state machine folder> [-s <start state path>] [-c <config dir>]`
- API: `rafcon.core.states.*` (ExecutionState, HierarchyState, BarrierConcurrencyState,
  PreemptiveConcurrencyState, LibraryState), `rafcon.core.state_machine.StateMachine`,
  `rafcon.core.storage.storage.save/load_state_machine_to/from_path`, and the singletons in
  `rafcon.core.singleton` (state_machine_manager, state_machine_execution_engine, global_variable_manager,
  library_manager).
- Tests: `pytest tests -m "core and not unstable"`; GUI tests need an X server (`xvfb-run`). The marker
  (`core`, `gui`, `share_elements`, `network`) is set from the test folder in `tests/conftest.py`.

## Architecture

- `source/rafcon/core/` - model and engine: `states/` (state types), `state_elements/` (ports, outcomes,
  transitions, data flows, scoped variables), `execution/` (execution engine, execution history),
  `storage/` (JSON persistence), `library_manager.py`, `global_variable_manager.py`, `start.py` (`rafcon_core`).
- `source/rafcon/gui/` - GTK3 MVC editor (models/views/controllers, gaphas-based graphical editor in `mygaphas/`).
- `source/rafcon/share/` - generic libraries (wait, dialogs, print_info, execution_control), themes, icons.
- `tests/` - pytest suites by folder (core, gui, share_elements, network, memory, performance, user_input);
  bundled test state machines in `tests/assets/unit_test_state_machines/`.

## Docker (replication)

Files added for the replication (untracked): `Dockerfile`, `.dockerignore`, `docker/run_demo.sh`,
`docker/demo_api.py`, this `CLAUDE.md`.

```bash
docker build --progress=plain -t osrr/dlr-rm__rafcon:demo .
docker run --rm --cpus=3 -e NVIDIA_VISIBLE_DEVICES=void --name osrr_rafcon osrr/dlr-rm__rafcon:demo
```

Ubuntu 24.04, Python 3.12 venv in `/opt/venv`, editable install of `/rafcon`. The default command runs
`docker/run_demo.sh`: (1) `demo_api.py` builds a hierarchical state machine (barrier-concurrency
"Perception" with a decider, a Grasp/Check loop with a scoped counter, global variable), saves it as JSON,
reloads, executes it and checks outcome/outputs; (2) `rafcon_core` executes three bundled state machines
headless; (3) `pytest` core suite; (4) gui + share_elements suites under Xvfb (`DEMO_GUI_TESTS=0` skips;
failures there are reported but do not decide the result). Prints `[demo] RESULT: PASS|FAIL`.
CPU only; no GPU, no ROS needed.

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/dlr-rm__rafcon:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/dlr-rm__rafcon:demo osrr/dlr-rm__rafcon:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
