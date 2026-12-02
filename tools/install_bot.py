"""Install the portfolio receiver into the operator's existing Bot of War checkout."""
import argparse
from pathlib import Path

PORTFOLIO = r"""
type PortfolioPosition = { id: string; quantity: number; basis: number; price?: number; name: string };
type Portfolio = {
  owner: string; name: string; time: number; sequence: number; id: string;
  cash: number; worth?: number; oldest?: number; positions: PortfolioPosition[];
};

function parsePortfolio(lines: string[], stamp: number) {
  const fail = () => { throw new CoinError('The portfolio export contains invalid values. Run /gc sync again.'); };
  const readNumber = (value: string | undefined, min: number, max: number) => {
    const result = Number(value);
    if (!value || !/^-?\d+$/.test(value) || !Number.isSafeInteger(result) || result < min || result > max) fail();
    return result;
  };
  const limit = 9_000_000_000_000;
  const [header, ...rows] = lines;
  const [balance, value, oldestText, ...extra] = (header ?? '').split('\t');
  if (extra.length || rows.length > 4096) fail();
  const cash = readNumber(balance, -limit, limit);
  const worth = value === '-' ? undefined : readNumber(value, -limit, limit);
  const oldest = oldestText === '-' ? undefined : readNumber(oldestText, 1, stamp);
  const seen = new Set<string>();
  let computed = cash;
  let missing = false;
  const positions = rows.map(row => {
    const [id, count, cost, mark, name, ...extra] = row.split('\t');
    if (!id || !/^(?:[1-9]\d{0,7}|METALS|HERBS|CLOTH)$/.test(id) || seen.has(id) ||
        !name || name.length > 96 || /[\x00-\x1f|]/.test(name) || extra.length) return fail() as never;
    seen.add(id);
    const quantity = readNumber(count, 1, 1_000_000_000);
    const price = mark === '-' ? undefined : readNumber(mark, 1, limit);
    const basis = readNumber(cost, 0, limit);
    if (price === undefined) missing = true;
    else computed += price * quantity;
    if (!Number.isSafeInteger(computed)) fail();
    return { id, quantity, basis, price, name };
  });
  if ((missing ? worth !== undefined : worth !== computed) ||
      (!missing && positions.length > 0 && oldest === undefined)) fail();
  return { cash, worth, oldest, positions };
}
"""

IMPORT = r"""
      if (portfolio) {
        const portfolios = ledger.portfolios ??= {};
        const old = portfolios[characterGuid];
        if ((old && (old.owner !== user.id || characterKey(old.name) !== key)) ||
            Object.entries(portfolios).some(([otherGuid, row]) => otherGuid !== characterGuid && characterKey(row.name) === key)) {
          throw new CoinError('This portfolio conflicts with an existing character link.');
        }
        if (old && (time < old.time || (time === old.time && sequence <= old.sequence))) {
          delete uploads[uploadKey];
          return 'An equal or newer portfolio is already saved. Use /war portfolio to view it.';
        }
        portfolios[characterGuid] = {
          owner: user.id, name, time, sequence, id: id!, ...parsePortfolio(lines, time),
        };
        delete uploads[uploadKey];
        return 'Private portfolio saved. Use /war portfolio to view cash and holdings.';
      }
"""

VIEW = r"""
  async portfolio(owner: string): Promise<string> {
    const ledger = await this.ledger();
    const rows = Object.values(ledger.portfolios ?? {}).filter(row => row.owner === owner)
      .sort((a, b) => a.name.localeCompare(b.name));
    if (!rows.length) return 'No portfolio saved. Run /gc sync in WoW, then paste the export with /war sync.';
    const money = (value?: number) => value === undefined ? 'Awaiting price' : (value / 10000).toFixed(4) + ' $GC';
    const escape = (name: string) => name.replace(/([\\*_~|<>])/g, '\\$1');
    const lines: string[] = [];
    let size = 0;
    for (const row of rows) {
      const times = ' · reported <t:' + row.time + ':R>' + (row.oldest ? ' · oldest quote <t:' + row.oldest + ':R>' : '');
      const next = ['**' + escape(row.name) + '**' + times, 'Cash ' + money(row.cash) + ' · Worth ' + money(row.worth),
        ...row.positions.map(p => escape(p.name) + ' × ' + p.quantity + ' · ' + money(p.price === undefined ? undefined : p.price * p.quantity))];
      for (const line of next) {
        if (size + line.length > 1900) return [...lines, 'More holdings are available in WoW.'].join('\n');
        lines.push(line);
        size += line.length + 1;
      }
    }
    return lines.join('\n');
  }
"""

def replace(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f"Expected one match for {old!r}; inspect this bot version")
    return source.replace(old, new)


def update_coin(source):
    source = replace(source, "uploads: Record<string, Upload> };",
                     "uploads: Record<string, Upload>; portfolios?: Record<string, Portfolio> };")
    source = replace(source, "export class CoinError extends Error {}", "export class CoinError extends Error {}\n" + PORTFOLIO)
    source = replace(source, "const payload = Buffer.from(JSON.stringify({ ...user, name })).toString('base64url');",
                     "const group = createHmac('sha256', Buffer.from(ledger.secret, 'hex'))\n"
                     "        .update('Gondor standings group v1.' + user.id).digest('hex').slice(0, 24);\n"
                     "      const payload = Buffer.from(JSON.stringify({ ...user, name, group })).toString('base64url');")
    source = replace(source, "In WoW, run /gpvp link and paste this character’s link code into the box:",
                     "In WoW, paste this character’s private link code into /gpvp link and /gc link:")
    source = replace(source, r"/^GC2\.", r"/^(GC2|GC3)\.")
    source = replace(source, "const [, id, part, count, data] = match;",
                     "const [, version, id, part, count, data] = match;\n"
                     "    const portfolio = version === 'GC3';\n"
                     "    const uploadKey = portfolio ? 'portfolio:' + user.id : user.id;")
    source = source.replace("ledger.uploads[user.id]", "uploads[uploadKey]")
    source = replace(source, "const previous = uploads[uploadKey];", "const uploads = ledger.uploads;\n      const previous = uploads[uploadKey];")
    source = replace(source, "(format !== undefined && format !== 'awards')",
                     "(portfolio ? format !== 'portfolio' : format !== undefined && format !== 'awards')")
    source = replace(source, "if (existing && (time < existing.time", IMPORT + "      if (existing && (time < existing.time")
    source = replace(source, "async balance(owner: string)", VIEW + "\n  async balance(owner: string)")
    source = replace(source, "Paste a complete chunk from /gpvp sync.", "Paste a complete chunk from /gpvp sync or /gc sync.")
    return source


def update_commands(source):
    source = replace(source, "    .addSubcommand(s => s.setName('link')",
                     "    .addSubcommand(s => s.setName('portfolio').setDescription('Privately view your Gondor Coin portfolio'))\n"
                     "    .addSubcommand(s => s.setName('link')")
    source = replace(source, "Paste one chunk from Gondor PvP", "Paste one chunk from Gondor PvP or Gondor Coin")
    source = replace(source, "c?.name === 'war' && c?.type === 1 &&",
                     "c?.name === 'war' && c?.type === 1 &&\n"
                     "    c.options?.some((o:{name:string;type:number})=>o.name==='portfolio' && o.type===1) &&")
    return source


def update_discord(source):
    source = replace(source, "command === 'link' || command === 'sync'", "command === 'link' || command === 'sync' || command === 'portfolio'")
    return replace(source, ": await coin.balance(user.id);", ": command === 'portfolio' ? await coin.portfolio(user.id)\n            : await coin.balance(user.id);")


def update_shorts(source):
    source = replace(source, "const cash = readNumber(balance, -limit, limit);",
                     "const cash = readNumber(balance, -9e15, 9e15);")
    source = replace(source, "readNumber(value, -limit, limit)", "readNumber(value, -9e15, 9e15)")
    source = replace(source, "const quantity = readNumber(count, 1, 1_000_000_000);",
                     "const quantity = readNumber(count, -1_000_000_000, 1_000_000_000);\n"
                     "    if (quantity === 0 || (quantity < 0 && /^[A-Z]+$/.test(id))) fail();")
    source = replace(source, "else computed += price * quantity;",
                     "else {\n"
                     "      const markedValue = price * quantity;\n"
                     "      if (!Number.isSafeInteger(markedValue)) fail();\n"
                     "      computed += markedValue;\n"
                     "    }")
    source = replace(source, "      const next = ['**'",
                     "      const locked = row.positions.reduce((sum, p) => sum + (p.quantity < 0 ? 2 * p.basis : 0), 0);\n"
                     "      const cash = locked ? 'Available ' + money(row.cash - locked) + ' · Locked ' + money(locked)\n"
                     "        : 'Cash ' + money(row.cash);\n"
                     "      const next = ['**'")
    source = replace(source, "'Cash ' + money(row.cash) + ' · Worth '", "cash + ' · Worth '")
    return replace(source, "escape(p.name) + ' × ' + p.quantity",
                   "(p.quantity < 0 ? 'Short ' : '') + escape(p.name) + ' × ' + Math.abs(p.quantity)")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bot", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    updates = {}
    for name, edit, marker in [
        ("gondor-coin.ts", update_coin, "async portfolio(owner:"),
        ("commands.ts", update_commands, "setName('portfolio')"),
        ("discord.ts", update_discord, "await coin.portfolio("),
    ]:
        path = args.bot / "src" / name
        source = path.read_text(encoding="utf-8")
        updated = source if marker in source else edit(source)
        if name == "gondor-coin.ts" and "const locked = row.positions.reduce(" not in updated:
            updated = update_shorts(updated)
        if updated == source:
            print(f"{name} already integrated")
            continue
        updates[path] = updated
        print(f"{name} ready")
    if not args.check:
        for path, content in updates.items():
            path.write_text(content, encoding="utf-8")


if __name__ == "__main__":
    main()
