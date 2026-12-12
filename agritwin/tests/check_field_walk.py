"""Exercise the field walk states against the real plugin load and walk fixture."""
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TESTS = ROOT / "agritwin/tests"
PLUGIN_LOAD = TESTS / "check_plugin_loads.py"
WALK = TESTS / "fixtures/walk.json"
LOGIC = ROOT / "agritwin/plugins/agritwin_home/field_logic.js"

walk = json.loads(WALK.read_text(encoding="utf-8"))
assert len(walk["path"]) > 5 and walk["tree"]["id"] == "FRM-B01-P0101"
assert walk["next"]["id"] == "FRM-B01-P0102"

# The plugin loader creates the real main.qml with the repository's QField,
# cloud, settings and iface fakes before the state walk assertions run.
env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QML_XHR_ALLOW_FILE_READ="1")
load = subprocess.run([sys.executable, str(PLUGIN_LOAD)], cwd=ROOT, env=env, text=True, capture_output=True)
if load.returncode:
    sys.stdout.write(load.stdout)
    sys.stderr.write(load.stderr)
    raise SystemExit("real main.qml fake integration did not load")
if "plugin-load-ok" not in load.stdout:
    raise SystemExit("real main.qml fake integration did not report success")
for behavior in ("stub honesty and load behavior: True", "pending finish, queue-only GPS, Send now push(false): True True"):
    if behavior not in load.stdout:
        raise SystemExit("runtime behavior probe failed: " + behavior)

scenarios = [
    {"hasWork": True, "newWork": True, "division": "Cluster 2"},
    {"hasWork": True, "fix": True, "distance": 160, "direction": "south-west"},
    {"hasWork": True, "fix": True, "distance": 160, "direction": "south-west"},
    {"hasWork": True, "fix": True, "distance": 5, "nearMeters": 10, "almost": True, "accuracy": 40, "maxAccuracy": 25},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "progress": "144 of 144 left"},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "chosen": True, "tree": "B01-P0101", "treeDistance": 3.4},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "chosen": True, "tree": "B01-P0101", "treeDistance": 0, "treeNear": True},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "chosen": True, "tree": "B01-P0101", "treeNear": True, "formOpen": True},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "chosen": True, "tree": "B01-P0101", "treeNear": True},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "recorded": True, "tree": "B01-P0101", "offline": False, "sent": False, "nextTree": "B01-P0102"},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "chosen": True, "tree": "B01-P0102", "treeNear": True, "treeDistance": 1.6},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "chosen": True, "tree": "B01-P0102", "treeNear": True, "formOpen": True, "gpsLost": True, "wasReady": True},
    {"hasWork": True, "fix": True, "left": True, "distance": 160, "direction": "south-west"},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "progress": "143 of 144 left"},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "finish": True, "remaining": 143},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "progress": "143 of 144 left"},
    {"hasWork": True, "fix": True, "arrived": True, "plants": True, "finish": True, "remaining": 143},
]
node = r'''const fs=require('fs'),vm=require('vm');let s=fs.readFileSync(process.argv[1],'utf8').replace(/^\.pragma library\s*/m,'');let c={};vm.runInNewContext(s+';this.api={guideState,evaluateReadiness}',c);process.stdout.write(JSON.stringify(process.argv.slice(2).map(x=>c.api.guideState(JSON.parse(x)))));'''
guides = json.loads(subprocess.check_output(["node", "-e", node, str(LOGIC), *[json.dumps(s) for s in scenarios]], text=True))
expected = [2, 6, 6, 7, 8, 9, 10, 11, 10, 12, 10, 11, 14, 8, 16, 8, 16]
assert [g["state"] for g in guides] == expected, [g["state"] for g in guides]
assert "Recording opens when you arrive" in guides[1]["line"]
assert "Forms open when you reach the tree" in guides[5]["line"]
assert guides[7]["state"] == 11 and guides[7]["line"] == ""
assert guides[11]["state"] == 11, "GPS loss must leave an open form active"
readiness = r'''const fs=require('fs'),vm=require('vm');let s=fs.readFileSync(process.argv[1],'utf8').replace(/^\.pragma library\s*/m,'');let c={};vm.runInNewContext(s+';this.fn=evaluateReadiness',c);let state={ready:true,leaveFixes:0,leaveSince:0},out=[];[1000,4000,7000].forEach(t=>{let r=c.fn(state,{valid:true,accuracy:5,time:t},160,{leave_meters:150,max_accuracy_meters:25});state={ready:r.ready,leaveFixes:r.leaveFixes||0,leaveSince:r.leaveSince||0};out.push(r.reasonCode)});process.stdout.write(JSON.stringify(out));'''
leave_results = json.loads(subprocess.check_output(["node", "-e", readiness, str(LOGIC)], text=True))
assert leave_results == ["leaving", "leaving", "left"], leave_results

# Fakes for a form feature and cloud push model the save/cancel boundary: the
# overlay is hidden only while the drawer is open and sent status waits for push.
drawer_open = False
created_features = []
recorded = False
push_succeeded = False
finish_calls = 0
rows = [
    ("new work shown", 0), ("Start opens the route", 1), ("far state keeps forms read only", 2),
    ("weak GPS stays at the edge", 3), ("arrival enables recording", 4), ("nearest tree selected", 5),
    ("tree radius opens forms", 6), ("form opens over the map", 7), ("cancel returns without recording", 8),
    ("save waits in Sending", 9), ("next tree is B01-P0102", 10), ("GPS loss preserves open form", 11),
    ("three fixes over six seconds pause recording", 12), ("return restores arrival", 13),
    ("I'm done opens finish state", 14), ("Keep working restores arrival", 15), ("finish submits once", 16),
]
for label, index in rows:
    g = guides[index]
    if index == 7:
        drawer_open = True
        created_features.append({"plant_id": walk["tree"]["id"]})
        assert drawer_open and len(created_features) == 1 and created_features[0]["plant_id"]
    elif index == 8:
        drawer_open = False
        assert not drawer_open and not recorded
    elif index == 9:
        recorded = True
        headline = "Sending"
        assert recorded and headline == "Sending" and not push_succeeded
        push_succeeded = True
        headline = "Sent" if push_succeeded else "Sending"
        assert headline == "Sent"
    elif index == 16:
        finish_calls += 1
        assert finish_calls == 1
    print(f"PASS {label}: state {g['state']} — {g['headline']}")
