"""Round-trip a real Lua portfolio export through the installed TypeScript receiver."""
import base64
import hashlib
import hmac
import json
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root.parent / "PetMaxxing" / ".test-runtime"))
from lupa.lua51 import LuaRuntime

bot = Path(sys.argv[1]).resolve()
secret = "01" * 32
user = {"id": "200000000000000001", "username": "test"}
name = "Test Oak"
stamp = 1796200000
encode = lambda data: base64.urlsafe_b64encode(data).decode().rstrip("=")
payload = encode(json.dumps({**user, "name": "test oak"}).encode())
signature = encode(hmac.new(bytes.fromhex(secret), ("Gondor Coin link v2." + payload).encode(), hashlib.sha256).digest())
link = "GCL2." + payload + "." + signature
lua = LuaRuntime()
lua.globals().modulePath = (root / "Gondor_Coin_Exchange").as_posix()
lua.globals().testToken = link
lua.globals().testStamp = stamp
chunks = lua.execute("""
local E = {}
for _, module in ipairs({"Model", "Sync"}) do
    assert(loadfile(modulePath .. "/" .. module .. ".lua"))("Gondor_Coin_Exchange", E)
end
E.playerName = function() return "Test-Oak" end
E.name = function(id) return id == 2770 and "Copper Ore" or "Arcane Crystal" end
E.portfolio = {link=testToken, trades={{id=2770,qty=2,price=10000},{id=12363,qty=-2,price=20000,action="short"}}}
E.market = {valuations={[2770]={price=12500,at=testStamp-600},[12363]={price=25000,at=testStamp-900}}}
E.earned = function() return 10 end
GetServerTime = function() return testStamp end
UnitGUID = function() return "Player-6801-123"
end
return E.export()
""")
script = r"""
import { strict as assert } from 'node:assert';
import { readFileSync } from 'node:fs';
import { GondorCoin } from './src/gondor-coin.ts';
const { secret, user, stamp, chunks } = JSON.parse(readFileSync(0,'utf8'));
const other = { id: '200000000000000002', username: 'other' };
let state = { secret, links: {'test oak':user,'other oak':other}, characters:{}, uploads:{} };
const coin = new GondorCoin('guild', async () => [], async () => structuredClone(state),
  async (_, values) => { state = structuredClone(values); }, () => stamp * 1000);
await assert.rejects(coin.import(other, chunks[0]), /does not match/);
for (const chunk of chunks) await coin.import(user, chunk);
assert.match(await coin.portfolio(user.id), /Available 4\.0000.*Locked 8\.0000.*Worth 9\.5000/s);
assert.match(await coin.portfolio(user.id), /Copper Ore × 2/);
assert.match(await coin.portfolio(user.id), /Short Arcane Crystal × 2/);
assert.match(await coin.portfolio(other.id), /No portfolio saved/);
assert.match(await coin.import(user, chunks[0]), /equal or newer/);
assert.deepEqual(state.characters, {});
console.log('Lua export imported privately by Bot of War.');
"""
subprocess.run([
    "node", "--import", "tsx", "--input-type=module", "-e", script
], input=json.dumps({"secret": secret, "user": user, "stamp": stamp, "chunks": list(chunks.values())}),
    text=True, cwd=bot, check=True)
