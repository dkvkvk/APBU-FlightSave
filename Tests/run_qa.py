"""Offline tests. The selected Lua source is read once and runs only with mocked game and disk APIs."""
from pathlib import Path
import argparse
import hashlib
import importlib
import sys

BASE = Path(__file__).resolve().parent
TEMP = BASE.parent / ".qa-runtime"
if TEMP.exists():
    sys.path.insert(0, str(TEMP))
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")
parser = argparse.ArgumentParser(description="Offline save mod checks / 离线存档测试")
parser.add_argument("script", type=Path, help="path to the mod's Scripts/main.lua")
parser.add_argument("--lua", choices=("54", "55"), default="54")
parser.add_argument("--inspector", action="store_true", help="check for automatic debug changes")
parser.add_argument("--json", action="store_true", help="check the JSON module alone")
parser.add_argument("--window", action="store_true", help="exercise the embedded menu via simulated UMG controls")
parser.add_argument("--fixture", type=Path, help="optional anonymized end-to-end save sample")
args = parser.parse_args()
try:
    runtime = importlib.import_module("lupa.lua"+args.lua)
except ModuleNotFoundError:
    parser.error("需要 Lupa 2.9。可在独立环境用 uv run --no-project --with lupa==2.9 python run_qa.py 运行。")

raw = args.script.read_bytes()
if len(raw) > 1024*1024 or b"\0" in raw:
    parser.error("需要 1 MiB 以内的 Lua 文本")
source = raw.decode("utf-8-sig")
lua = runtime.LuaRuntime(register_eval=False, register_builtins=False, max_memory=96*1024*1024)
print("Lua %d.%d | SHA256 %s | %s" % (*lua.lua_version, hashlib.sha256(raw).hexdigest(), args.script.name), flush=True)
lua.execute((BASE/"mock_game.lua").read_text(encoding="utf-8"), name="@mock_game.lua", mode="t")
lua.globals().source = "" if args.json else source
for name in ("crew", "flightdesk"):
    script = args.script.with_name(name+".lua")
    if not args.json and script.is_file():
        lua.globals()[name+"_source"] = script.read_text(encoding="utf-8-sig")
if args.fixture:
    lua.globals().fixture = args.fixture.read_text(encoding="utf-8-sig")
module = args.script if args.json else args.script.with_name("json.lua")
if module.is_file():
    payload = module.read_bytes()
    if len(payload) > 1024*1024 or b"\0" in payload:
        parser.error("需要 1 MiB 以内的 JSON 处理模块源码")
    lua.globals().json_source = payload.decode("utf-8-sig")
    if not args.json:
        print("json.lua  SHA256", hashlib.sha256(payload).hexdigest(), flush=True)
suite = "test_json.lua" if args.json else ("test_inspector.lua" if args.inspector else "test_save.lua")
if args.window:
    suite = "test_window.lua"
    lua.execute((BASE/"mock_umg.lua").read_text(encoding="utf-8"), name="@mock_umg.lua", mode="t")
failed = lua.execute((BASE/suite).read_text(encoding="utf-8"), name="@"+suite, mode="t")
sys.exit(1 if failed else 0)
