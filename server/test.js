// Checks the relay: create, join, start, passing messages, leaving, errors.
// Run: npm test
process.env.PORT = process.env.PORT || "18765";
const { server, wss } = require("./index.js");
const WebSocket = require("ws");

const url = `ws://localhost:${process.env.PORT}`;
let failures = 0;
function check(label, ok) {
  console.log((ok ? "PASS " : "FAIL ") + label);
  if (!ok) failures++;
}

function client() {
  return new Promise((resolve) => {
    const ws = new WebSocket(url);
    ws.inbox = [];
    ws.waiters = [];
    ws.on("message", (d) => {
      const msg = JSON.parse(d.toString());
      const w = ws.waiters.shift();
      if (w) w(msg);
      else ws.inbox.push(msg);
    });
    ws.on("open", () => resolve(ws));
  });
}
function next(ws) {
  return new Promise((resolve, reject) => {
    if (ws.inbox.length) return resolve(ws.inbox.shift());
    const t = setTimeout(() => reject(new Error("timeout")), 2000);
    ws.waiters.push((m) => {
      clearTimeout(t);
      resolve(m);
    });
  });
}
const sendTo = (ws, m) => ws.send(JSON.stringify(m));

(async () => {
  const a = await client();
  const b = await client();
  sendTo(a, { t: "create" });
  const created = await next(a);
  check("create gives a 4-digit code", created.t === "created" && /^\d{4}$/.test(created.code));
  sendTo(b, { t: "join", code: "0000" });
  const bad = await next(b);
  check("a wrong code is refused", bad.t === "error");
  sendTo(b, { t: "join", code: created.code });
  const sa = await next(a);
  const sb = await next(b);
  check("joining starts the game for both", sa.t === "start" && sb.t === "start");
  check("...with seats 0 and 1 and the same seed", sa.seat === 0 && sb.seat === 1 && sa.seed === sb.seed);
  const c = await client();
  sendTo(c, { t: "join", code: created.code });
  check("a third player can't join", (await next(c)).t === "error");
  sendTo(a, { t: "turn", tick: 5, cmds: [{ type: "move" }] });
  const got = await next(b);
  check("orders are passed to the other player, with the sender's seat",
    got.t === "turn" && got.tick === 5 && got.seat === 0 && got.cmds.length === 1);
  sendTo(b, { t: "hash", tick: 100, h: 42 });
  const gotHash = await next(a);
  check("...both ways", gotHash.t === "hash" && gotHash.seat === 1 && gotHash.h === 42);
  a.close();
  check("when one leaves, the other is told", (await next(b)).t === "left");
  b.close();
  c.close();

  // Rooms with a lobby: up to six, team numbers, the host starts.
  const h = await client();
  sendTo(h, { t: "create", lobby: true });
  const made = await next(h);
  const lobby0 = await next(h);
  check("a lobby room: the code, then the player list (just the host, team 1)",
    made.t === "created" && lobby0.t === "lobby" && lobby0.players.length === 1 && lobby0.players[0].team === 1 && lobby0.you === 0);
  const guests = [];
  for (let i = 0; i < 5; i++) {
    const g = await client();
    sendTo(g, { t: "join", code: made.code });
    guests.push(g);
    await next(h); // the host sees each join
    for (const other of guests) await next(other);
  }
  const extra = await client();
  sendTo(extra, { t: "join", code: made.code });
  check("six fit, a seventh is turned away", (await next(extra)).t === "error");
  sendTo(guests[0], { t: "go" });
  check("only the host can start", (await next(guests[0])).t === "error");
  // Everyone on team 1: can't start.
  for (const g of guests) sendTo(g, { t: "team", team: 1 });
  let last;
  for (let i = 0; i < 5; i++) last = await next(h);
  for (const g of guests) for (let i = 0; i < 5; i++) await next(g);
  check("players pick team numbers, and everyone sees them", last.players.every((p) => p.team === 1));
  sendTo(h, { t: "go" });
  check("...all on one team can't start", (await next(h)).t === "error");
  sendTo(guests[4], { t: "team", team: 2 });
  await next(h);
  for (const g of guests) await next(g);
  // A guest leaves before the start: off the list.
  guests[3].close();
  const after = await next(h);
  for (const g of [guests[0], guests[1], guests[2], guests[4]]) await next(g);
  check("someone leaving the lobby is taken off the list", after.t === "lobby" && after.players.length === 5);
  sendTo(h, { t: "go", map: "big" });
  const starts = [await next(h)];
  for (const g of [guests[0], guests[1], guests[2], guests[4]]) starts.push(await next(g));
  check("the host starts: everyone gets their seat, the same seed and map, and the teams",
    starts.every((m, i) => m.t === "start" && m.seat === i && m.seed === starts[0].seed && m.map === "big"
      && m.players === 5 && m.teams.join() === "1,1,1,1,2"));
  const late = await client();
  sendTo(late, { t: "join", code: made.code });
  check("no joining once it's started", (await next(late)).t === "error");
  sendTo(guests[1], { t: "turn", tick: 9 });
  const relayed = [await next(h), await next(guests[0]), await next(guests[2]), await next(guests[4])];
  check("orders go to everyone else, with the sender's seat", relayed.every((m) => m.t === "turn" && m.tick === 9 && m.seat === 2));
  guests[2].close();
  const told = [await next(h), await next(guests[0]), await next(guests[1]), await next(guests[4])];
  check("someone leaving mid-game: the rest are told which seat", told.every((m) => m.t === "left" && m.seat === 3));
  for (const w of [h, extra, late, ...guests]) w.close();
  wss.close();
  server.close();
  console.log("FAILURES: " + failures);
  process.exit(failures ? 1 : 0);
})().catch((e) => {
  console.log("FAIL " + e.message);
  process.exit(1);
});
