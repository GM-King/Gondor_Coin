import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root.parent / "PetMaxxing" / ".test-runtime"))

from lupa.lua51 import LuaRuntime

runtime = LuaRuntime()
for file in root.rglob("*.lua"):
    runtime.execute("assert(loadstring(...))", file.read_text(encoding="utf-8"))

runtime.globals().addonPath = (root / "Gondor_Coin_Exchange").as_posix()
runtime.globals().loaderPath = (root / "Gondor_Coin" / "Loader.lua").as_posix()
pvp_path = root.parent / "Gondor_PvP"
if pvp_path.is_dir():
    runtime.globals().pvpPath = pvp_path.as_posix()
runtime.execute((root / "tests" / "exchange.lua").read_text(encoding="utf-8"))
runtime.execute((root / "tests" / "journal.lua").read_text(encoding="utf-8"))
runtime.execute((root / "tests" / "ui.lua").read_text(encoding="utf-8"))
print("Gondor Coin offline tests passed.")
