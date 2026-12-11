---
venue: RAL
year: 2019
repo: DLR-RM__RAFCON
url: https://github.com/DLR-RM/RAFCON
commit: 9c51f96
paper: "- (not in the metadata; repo cites the RAFCON IROS 2016 paper; the RA-L 2019 DLR paper using RAFCON is probably Brunner et al., Autonomous Parallelization of Resource-Aware Robotic Task Nodes)"
languages: Python
ros: none (optional ROS 2 example libraries, not used)
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/run_demo.sh, docker/demo_api.py
base_image: ubuntu:24.04
gpu_required: "no"
data: bundled (test and tutorial state machines)
demo: build/save/reload/execute a hierarchical + barrier-concurrency state machine through the Python API, run 3 bundled state machines with headless rafcon_core, run the upstream pytest core suite and the gui/share_elements suites under Xvfb
run_command: docker build --progress=plain -t osrr/dlr-rm__rafcon:demo . && docker run --rm --cpus=3 -e NVIDIA_VISIBLE_DEVICES=void --name osrr_rafcon osrr/dlr-rm__rafcon:demo
result: success
result_detail: "API state machine OK (outcome success, picked=3, fused confidence 0.7); rafcon_core 3/3 state machines reach expected outcome; pytest core 84/84 passed (1 test in its own process); GUI under Xvfb 170 passed, 1 failed, 1 teardown error; RESULT: PASS"
fixes: no Dockerfile upstream -> Ubuntu 24.04 + venv + editable install + pre_build.py (libsass CSS, .mo files); test_start_from_here run in its own process (order-dependent failure plus 3 cascading failures in the full core run); xvfb-run + dbus-run-session for GUI tests
image_size: 1.24 GB
build_minutes: 2
work_minutes: 60
date: "2026-12-11"
---

## Summary

RAFCON (DLR Institute of Robotics and Mechatronics) is a Python framework for programming robot tasks as
hierarchical state machines with concurrency (barrier and preemptive), data flows, libraries, and IDE-like
debugging. It has a GTK3 editor (`rafcon`) and a headless engine (`rafcon_core`). The repository has no
Docker files. I added a Dockerfile (Ubuntu 24.04, Python 3.12 venv, editable install). The default
container command runs a headless demo with four parts:
1. A state machine built with the Python API is saved as JSON, reloaded and executed. It has a
   barrier-concurrency "Perception" stage with a decider and a Grasp/Check loop with a scoped counter.
2. `rafcon_core` executes three bundled state machines.
3. The upstream core pytest suite runs (84/84 pass).
4. The GUI and share_elements pytest suites run under Xvfb (170 passed, 1 failed, 1 teardown error;
   reported, but they do not decide the result).

No GPU and no ROS are needed. The build takes about 2 minutes and the full demo about 2.2 minutes.

## Repository

- `source/rafcon/core`: state types, state elements, execution engine and execution history, JSON storage,
  library manager, global variable manager, `rafcon_core` entry point.
- `source/rafcon/gui`: GTK3/gaphas MVC editor.
- `source/rafcon/share`: generic libraries, examples (tutorials, functionality examples, ROS 2 libraries), themes.
- `tests/`: pytest suites by folder (core, gui, share_elements, network, memory, performance, user_input).
  The marker comes from the folder (`tests/conftest.py`).
- Version 2.5.2 (HEAD 9c51f96, 2026-09-18). Packaging is `pyproject.toml` with pdm-backend. `pre_build.py`
  compiles the theme SCSS to CSS and the gettext `.mo` files.
- Paper: neither the metadata nor the repository names an RA-L 2019 paper. `CITATION.cff` cites
  "RAFCON: A graphical tool for engineering complex, robotic tasks" (IROS 2016). A web search found an RA-L
  2019 paper by the same group that uses RAFCON: Brunner, Dömel, Lehner, Beetz, Stulp, "Autonomous
  Parallelization of Resource-Aware Robotic Task Nodes". This match is not confirmed.

## Steps

1. Read README, `pyproject.toml`, `pytest.ini`, `tox.ini`, the Jenkinsfile (upstream CI runs
   `pytest -m "(core or gui or share_elements) and not unstable and not user_input"` under Xvfb) and the test utilities.
2. Wrote the `Dockerfile`:
   - Base and system packages: `ubuntu:24.04`, plus the apt packages from the README (libcairo2-dev,
     libgirepository1.0-dev, gir1.2-gtk-3.0, gir1.2-gtksource-3.0), xvfb, dbus-x11 and gettext.
   - Python install: venv with `setuptools>=83`, `pip install -e .` (PyGObject 3.50.2, pycairo 1.29.2,
     gaphas 2.1.2, numpy 2.5.5, pandas 2.3.3), the test dependencies (pytest 9.2, pytest-timeout,
     libsass), then `python3 pre_build.py`.
   - `pip check` reports no broken requirements. The first build succeeded with no fixes.
3. `docker/demo_api.py`, first version: the root never finished. It logged "Waiting for new transition
   at Outcome 'success' of DeciderState" every 3 s. This was my bug: the decider outcome had no
   transition to the concurrency state's outcome. I added that transition. I also added a timeout guard
   (`finished_or_stopped()` check, then `os._exit`) so a hang cannot block the demo.
   After the fix: executed in 0.07 s, outcome success, picked=3, confidence=0.7.
4. CLI part, first pick of state machines:
   - `nested_states_data_flow` (a GUI test asset) never terminates under `rafcon_core`.
   - The `99_bottles_of_beer` tutorials take longer than 60 s (sleeps).
   - I replaced them with `99_bottles_of_beer_monitoring` (root outcome "the end"), the
     `print_info_and_wait` tutorial (success) and the `barrier_concurrency_state` tutorial.
   - In `barrier_concurrency_state`, the child "Second" raises ZeroDivisionError on purpose and the
     decider maps it to root outcome "failure". The check now compares the root's final outcome with the
     expected value instead of grepping for ERROR.
5. pytest core suite as one run: in 2 of 3 runs, `test_start_from_here.py::test_output_from_multiple_start_points`
   failed with `RuntimeError: Something went wrong while waiting for states to finish!` (the sync-counter
   wait on the second `replay_from_history`). Three more tests then failed in cascade, because the state
   machines were still registered:
   - `test_start_stop_pause_step`: "Active state machine can not be changed because state machine execution is active"
   - two `test_step_into_over_out` tests: "The environment has to have an empty StateMachineManager"

   Alone, the test passed 6/6 times. With only that test deselected, the rest of the core suite passed
   83/83 in 3 of 3 runs. The demo therefore runs that one test in its own pytest process.
6. GUI and share_elements suites under `xvfb-run` + `dbus-run-session`: 170 passed. The same two
   problems appear in every run:
   - `test_restore_session[with session restore, ros]` fails: the state machine is marked dirty after
     restore. This is the ROS example variant; ROS 2 is not installed.
   - `test_backward_stepping_barrier_state` has a teardown error: 0 warnings logged, 3 expected.

   These results are reported, but they do not decide PASS/FAIL.
7. The final run ended with `[demo] RESULT: PASS`, exit code 0, in 2 min 13 s.

## Result

```
=== [1/4] Python API: hierarchical + barrier-concurrency state machine ===
[demo_api] executed in 0.07s: outcome=success picked=3 confidence=0.7 gvm.grasps=3
[demo_api] OK
=== [2/4] rafcon_core CLI: execute bundled state machines headless ===
[cli] 99_bottles_of_beer_monitoring: OK  root: 99 Bottles of Beer -> the end  (10 state executions)
[cli] print_info_and_wait: OK  root: Print Info and Wait -> success  (7 state executions)
[cli] barrier_concurrency_state: OK  root: Root State -> failure  (5 state executions)
=== [3/4] pytest core suite ===
[pytest:core] rc=0  83 passed, 187 deselected in 16.90s
[pytest:core_start_from_here] rc=0  1 passed in 1.07s
=== [4/4] pytest gui + share_elements suites under Xvfb ===
[pytest:gui] rc=1  1 failed, 170 passed, 99 deselected, 15 warnings, 1 error in 109.47s (0:01:49)
FAILED tests/gui/widget/test_restore_session.py::test_restore_session[with session restore, ros]
ERROR tests/gui/execution/test_backward_stepping.py::test_backward_stepping_barrier_state
=== summary ===
  api: OK
  cli: 3/3
  pytest core: 83 passed, 187 deselected in 16.90s
  pytest core_start_from_here: 1 passed in 1.07s
  pytest gui: 1 failed, 170 passed, 99 deselected, 15 warnings, 1 error in 109.47s (0:01:49)
  (GUI test failures are reported but do not decide the result)
[demo] RESULT: PASS
```

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/DLR-RM__RAFCON.git
cd DLR-RM__RAFCON
docker build --progress=plain -t osrr/dlr-rm__rafcon:demo .
docker run --rm --cpus=3 -e NVIDIA_VISIBLE_DEVICES=void --name osrr_rafcon osrr/dlr-rm__rafcon:demo
# faster: skip the GUI suites
docker run --rm -e DEMO_GUI_TESTS=0 osrr/dlr-rm__rafcon:demo
# run your own state machine headless
docker run --rm -v <state_machine_dir>:/sm osrr/dlr-rm__rafcon:demo rafcon_core -o /sm
# GUI editor (X11)
xhost +local: && docker run --rm -it -e DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix osrr/dlr-rm__rafcon:demo rafcon
```

## Limitations / notes

- The paper is not identified with certainty (see Repository). If it is the RA-L 2019 "Autonomous
  Parallelization of Resource-Aware Robotic Task Nodes" paper, its automatic parallelization method is not
  in this repository: grep for "parallelization" and "resource-aware" finds nothing. What is replicated is
  the RAFCON framework it builds on: hierarchical and concurrent state machine execution, the API, the
  headless engine and the test suites.
- `test_output_from_multiple_start_points` (replay from execution history) fails when run after the other
  core tests in the same process, and passes alone. This is a test-isolation or ordering problem in the
  upstream suite.
- In the GUI suites, the ROS variant of `test_restore_session` fails (ROS 2 is not installed) and
  `test_backward_stepping_barrier_state` fails its warning-count teardown check. `network`, `memory`,
  `performance` and `user_input` suites were not run.
- No GPU used; CPU only. No training involved.
