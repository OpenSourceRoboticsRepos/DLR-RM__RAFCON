#!/usr/bin/env python3
"""RAFCON API demo (headless): programmatically build a hierarchical state machine with a
barrier-concurrency 'perception' stage and a loop, save it as JSON, reload it, execute it and
check the outputs. Prints '[demo_api] OK' / '[demo_api] FAIL: ...'."""
import os, sys, tempfile, time

import rafcon.core.singleton as sg
from rafcon.core.states.execution_state import ExecutionState
from rafcon.core.states.hierarchy_state import HierarchyState
from rafcon.core.states.barrier_concurrency_state import BarrierConcurrencyState, UNIQUE_DECIDER_STATE_ID
from rafcon.core.state_machine import StateMachine
from rafcon.core.storage import storage


def exec_state(name, code, inputs=(), outputs=(), outcomes=()):
    s = ExecutionState(name)
    for n, t in inputs:
        s.add_input_data_port(n, t)
    for n, t in outputs:
        s.add_output_data_port(n, t)
    for o_id, o in outcomes:
        s.add_outcome(o, o_id)
    s.script_text = "def execute(self, inputs, outputs, gvm):\n" + "\n".join("    " + l for l in code.splitlines()) + "\n"
    return s


def build():
    root = HierarchyState("PickTask")
    root.add_input_data_port("n_objects", "int", 3)
    out_picked = root.add_output_data_port("picked", "int")
    out_conf = root.add_output_data_port("confidence", "float")
    counter = root.add_scoped_variable("counter", "int", 0)

    # concurrent perception: two sensors in parallel, decider fuses their confidences
    perc = BarrierConcurrencyState("Perception")
    p_out = perc.add_output_data_port("confidence", "float")
    cam = exec_state("Camera", "self.preemptive_wait(0.05)\noutputs['c'] = 0.8\nreturn 0", outputs=[("c", "float")])
    lid = exec_state("Lidar", "self.preemptive_wait(0.05)\noutputs['c'] = 0.6\nreturn 0", outputs=[("c", "float")])
    perc.add_state(cam)
    perc.add_state(lid)
    dec = perc.states[UNIQUE_DECIDER_STATE_ID]
    d_cam = dec.add_input_data_port("cam", "float")
    d_lid = dec.add_input_data_port("lidar", "float")
    d_out = dec.add_output_data_port("confidence", "float")
    dec.script_text = ("def execute(self, inputs, outputs, gvm):\n"
                       "    assert self.get_outcome_for_state_name('Camera').name == 'success'\n"
                       "    outputs['confidence'] = (inputs['cam'] + inputs['lidar']) / 2.0\n"
                       "    return 0\n")
    perc.add_data_flow(cam.state_id, list(cam.output_data_ports)[0], dec.state_id, d_cam)
    perc.add_data_flow(lid.state_id, list(lid.output_data_ports)[0], dec.state_id, d_lid)
    perc.add_data_flow(dec.state_id, d_out, perc.state_id, p_out)
    perc.add_transition(dec.state_id, 0, perc.state_id, 0)
    root.add_state(perc)

    grasp = exec_state("Grasp", "gvm.set_variable('grasps', (gvm.get_variable('grasps') or 0) + 1)\n"
                                "outputs['counter'] = inputs['counter'] + 1\nreturn 0",
                       inputs=[("counter", "int")], outputs=[("counter", "int")])
    check = exec_state("Check", "return 'more' if inputs['counter'] < inputs['n'] else 'done'",
                       inputs=[("counter", "int"), ("n", "int")], outcomes=[(1, "more"), (2, "done")])
    root.add_state(grasp)
    root.add_state(check)

    root.set_start_state(perc.state_id)
    root.add_transition(perc.state_id, 0, grasp.state_id, None)
    root.add_transition(grasp.state_id, 0, check.state_id, None)
    root.add_transition(check.state_id, 1, grasp.state_id, None)
    root.add_transition(check.state_id, 2, root.state_id, 0)

    g_in = list(grasp.input_data_ports)[0]
    g_out = list(grasp.output_data_ports)[0]
    c_ins = {p.name: pid for pid, p in check.input_data_ports.items()}
    n_in = [pid for pid, p in root.input_data_ports.items() if p.name == "n_objects"][0]
    root.add_data_flow(root.state_id, counter, grasp.state_id, g_in)
    root.add_data_flow(grasp.state_id, g_out, root.state_id, counter)
    root.add_data_flow(root.state_id, counter, check.state_id, c_ins["counter"])
    root.add_data_flow(root.state_id, n_in, check.state_id, c_ins["n"])
    root.add_data_flow(root.state_id, counter, root.state_id, out_picked)
    root.add_data_flow(perc.state_id, p_out, root.state_id, out_conf)
    return StateMachine(root)


def main():
    sm = build()
    path = tempfile.mkdtemp(prefix="rafcon_demo_sm_")
    storage.save_state_machine_to_path(sm, path)
    print(f"[demo_api] saved state machine to {path}")
    sm2 = storage.load_state_machine_from_path(path)
    print(f"[demo_api] reloaded: root '{sm2.root_state.name}' with {len(sm2.root_state.states)} child states")
    sg.state_machine_manager.add_state_machine(sm2)
    t0 = time.time()
    sg.state_machine_execution_engine.start(sm2.state_machine_id)
    sg.state_machine_execution_engine.join(timeout=30)
    if not sg.state_machine_execution_engine.finished_or_stopped():
        print("[demo_api] FAIL: state machine did not finish within 30 s")
        sys.stdout.flush(); os._exit(1)
    dt = time.time() - t0
    root = sm2.root_state
    picked, conf = root.output_data.get("picked"), root.output_data.get("confidence")
    outcome = root.final_outcome.name if root.final_outcome else None
    grasps = sg.global_variable_manager.get_variable("grasps")
    print(f"[demo_api] executed in {dt:.2f}s: outcome={outcome} picked={picked} confidence={conf} gvm.grasps={grasps}")
    ok = outcome == "success" and picked == 3 and grasps == 3 and conf is not None and abs(conf - 0.7) < 1e-9
    print("[demo_api] OK" if ok else "[demo_api] FAIL: unexpected outputs")
    sg.state_machine_manager.remove_state_machine(sm2.state_machine_id)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
