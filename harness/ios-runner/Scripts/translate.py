#!/usr/bin/env python3
"""The shared scenario steps (spec/arm-toml.md) as the ops the iPhone runner plays, with the arm's [targets].

translate.py <spec/scenarios/sNN-name.json> <arms/.../arm-ios.toml>: the runner's JSON on stdout.
Exit: 0 ok, 1 a step or file it cannot read, 3 the arm does not place a target the scenario needs (the caller marks the
cell pending with the message).
"""
import json
import sys
import tomllib

SWIPE_REACH = 0.3  # above and below a point target; a rectangle is swiped over its middle 60 percent
DRAG_HOLD_MS = 600  # a touch screen picks up a card or starts a selection only after a long press
# A finger covers a screen far slower than the Mac's wheel: the Reader's end and the last of the 10,000 photos lie past
# the scenario's limit, which is the Mac's.
END_WHEEL_S = 1500


def flatten(table, prefix=""):
    """[targets] photos.cell = [...] is a nested table in TOML; give it back its dotted name."""
    out = {}
    for key, value in table.items():
        if isinstance(value, dict):
            out.update(flatten(value, f"{prefix}{key}."))
        else:
            out[prefix + key] = value
    return out


class Unplaced(Exception):
    pass


def floor(steps):
    """What a hello twin plays (labdrive's Scenario.floor): the steps before the first that needs a named place."""
    for i, step in enumerate(steps):
        places = [step.get("target"), *step.get("targets", []), step.get("from"), step.get("to")]
        if step["op"] == "type" or step.get("expect"):
            places.append(step.get("watch"))
        if step["op"] == "goto" or any(isinstance(place, str) for place in places):
            return steps[:i]
    return steps


def measured(steps):
    """The KPIs the steps time (spec/arm-toml.md), in step order."""
    found = []
    for step in steps:
        kpi = step.get("kpi", [])
        found += [kpi] if isinstance(kpi, str) else kpi
    return found


def translate(scenario, targets, text_return=False):
    def box(name):
        if name not in targets:
            raise Unplaced(name)
        value = targets[name]
        if len(value) not in (2, 4):
            raise ValueError(f"target {name} is [x, y] or [x, y, width, height]")
        return value

    def centre(name):
        value = box(name)
        if len(value) == 2:
            return [round(value[0], 4), round(value[1], 4)]
        return [round(value[0] + value[2] / 2, 4), round(value[1] + value[3] / 2, 4)]

    def wheel(step):
        x, y = centre(step["target"])
        value = box(step["target"])
        reach = value[3] * SWIPE_REACH if len(value) == 4 else SWIPE_REACH
        ends = {"from": [x, round(min(y + reach, 0.95), 4)], "to": [x, round(max(y - reach, 0.05), 4)]}
        # The runner gives each swipe the speed the Mac's cosine pulse has at that moment.
        move = {"op": "wheel", "seconds": step["seconds"], "velocity": step["velocity"],
                "floor": step.get("floor", step["velocity"]), "pulse_s": step.get("pulse_s", 2), **ends}
        if "until" in step:
            move["until"] = step["until"]
            move["seconds"] = max(step["seconds"], END_WHEEL_S)
        return [{"op": "mark", "name": "scroll-start"}, move, {"op": "mark", "name": "scroll-end"}]

    def times(count, ops):
        return ops if count == 1 else [{"op": "repeat", "n": count, "ops": ops}]

    launch = {"reset": False}
    ops = []
    for step in scenario["steps"]:
        op = step["op"]
        if op == "reset":
            launch["reset"] = True
        elif op == "launch":
            launch["goto"] = step["screen"]
        elif op == "wait_ready":
            ops.append({"op": "wait_ready", "timeout_s": step.get("timeout_s", 30)})
        elif op == "goto":
            x, y = centre("nav." + step["screen"])
            ops.append({"op": "tap", "x": x, "y": y})
        elif op == "settle":
            # A settle that times idle-cpu is the same wait, measured by XCTest's CPU metric.
            kind = "cpu" if "idle-cpu" in measured([step]) else "wait"
            ops.append({"op": kind, "ms": round(step["seconds"] * 1000)})
        elif op == "wheel":
            ops += wheel(step)
        elif op == "key":
            # The same key on a hardware keyboard: the arm answers it as it does on the Mac.
            *modifiers, key = step["key"].split("+")
            press = {"op": "key", "key": key}
            if modifiers:
                press["modifiers"] = modifiers
            elif key == "return" and text_return:
                press["via"] = "text"
            if step.get("expect") == "dismiss":
                press["expect"] = "dismiss"
            ops += times(step.get("count", 1), [press])
        elif op == "click":
            taps = []
            for name in step["targets"] if "targets" in step else [step["target"]]:
                x, y = centre(name)
                taps.append({"op": "tap", "x": x, "y": y, "clicks": step.get("clicks", 1)})
            ops += times(step.get("count", 1), taps)
        elif op == "drag":
            drag = {"op": "drag", "from": centre(step["from"]), "to": centre(step["to"]), "hold_ms": DRAG_HOLD_MS}
            ops += times(step.get("count", 1), [drag])
        elif op == "type":
            ops.append({"op": "type", "text": step["text"], "interval_ms": step.get("interval_ms", 150)})
        elif op == "snap":
            ops.append({"op": "snap", "name": step["name"]})
        else:
            raise ValueError(f"unknown step {op}")
    return {"id": scenario["id"], "launch": launch, "ops": ops}


def main():
    # --targets <arm.toml>: only the flattened [targets], for the a11y walk.
    if len(sys.argv) == 3 and sys.argv[1] == "--targets":
        with open(sys.argv[2], "rb") as handle:
            print(json.dumps(flatten(tomllib.load(handle).get("targets", {}))))
        return 0
    # --kpis <scenario.json> <arm.toml>: the KPIs of the steps this arm plays, a hello twin's cut applied.
    if len(sys.argv) == 4 and sys.argv[1] == "--kpis":
        with open(sys.argv[2], "rb") as handle:
            steps = json.load(handle)["steps"]
        with open(sys.argv[3], "rb") as handle:
            if tomllib.load(handle).get("hello_of"):
                steps = floor(steps)
        print(" ".join(measured(steps)))
        return 0
    if len(sys.argv) != 3:
        print("usage: translate.py <scenario.json> <arm.toml>", file=sys.stderr)
        return 2
    scenario_path, arm_path = sys.argv[1:]
    try:
        with open(scenario_path, "rb") as handle:
            scenario = json.load(handle)
        with open(arm_path, "rb") as handle:
            arm = tomllib.load(handle)
        targets = flatten(arm.get("targets", {}))
        if arm.get("hello_of"):
            scenario["steps"] = floor(scenario["steps"])
        print(json.dumps(translate(scenario, targets, arm.get("text_return", False))))
    except Unplaced as missing:
        arm = arm_path.split("/arms/")[-1]
        print(f"scenario {scenario['id']} needs target {missing}, which {arm} does not place", file=sys.stderr)
        return 3
    except (OSError, KeyError, ValueError) as error:
        print(f"translate: {scenario_path}: {type(error).__name__}: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
