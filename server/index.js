// Warring Hands relay server.
//
// Puts players in a room by a 4-digit code and passes their messages to each
// other. It doesn't run the game: every device runs the same lockstep
// simulation and only exchanges orders, so this stays tiny.
//
// Messages are JSON over a WebSocket.
//
// Rooms with a lobby (up to MAX_PLAYERS; the game today):
//   {t: "create", lobby: true}  -> {t: "created", code}, then {t: "lobby", ...}
//   {t: "join", code}           -> everyone in the room gets {t: "lobby", code,
//                                  you, host, players: [{team}]} (or {t: "error", msg})
//                                  you = your place in the list, host = 0
//   {t: "team", team}           -> pick a team number (1-6); everyone gets the lobby again
//   {t: "go", map}              -> (the host, with 2+ players on 2+ teams) everyone gets
//                                  {t: "start", seat, seed, code, map, players, teams}
//                                  seat = your place in the list
//   A player who leaves before the start is taken off the list (the host
//   leaving closes the room: the others get {t: "error"}). After the start,
//   the others get {t: "left", seat}.
//
// Two-player rooms (older versions of the game):
//   {t: "create"}               -> {t: "created", code}
//   {t: "join", code}           -> both get {t: "start", seat, seed, code}
//   {t: "left"} when the other player disconnects.
//
// In a game, anything else (e.g. {t: "turn", ...}, {t: "hash", ...}) is passed
// to everyone else in the room as is, with `seat` added.
//
// HTTP GET on any path answers "ok" (for the host's health check).
// Run: npm start (PORT from the environment, default 8080).

const http = require("http");
const { WebSocketServer } = require("ws");

const PORT = Number(process.env.PORT) || 8080;
const MAX_MESSAGE = 64 * 1024;
const MAX_PLAYERS = 6;
const ROOM_WAIT_MS = 30 * 60 * 1000; // a room that never started expires after 30 min
const PING_MS = 25 * 1000;

// code -> {players: [ws...], lobby, started, created}
const rooms = new Map();

function newCode() {
  for (let i = 0; i < 1000; i++) {
    const code = String(Math.floor(1000 + Math.random() * 9000));
    if (!rooms.has(code)) return code;
  }
  return null;
}

function send(ws, msg) {
  if (ws && ws.readyState === ws.OPEN) ws.send(JSON.stringify(msg));
}

// The smallest team number nobody in the room has (everyone starts on their own team).
function freeTeam(room) {
  for (let t = 1; t <= MAX_PLAYERS; t++) {
    if (!room.players.some((p) => p.team === t)) return t;
  }
  return 1;
}

function sendLobby(code, room) {
  const players = room.players.map((p) => ({ team: p.team }));
  room.players.forEach((p, i) => send(p, { t: "lobby", code, you: i, host: 0, players, max: MAX_PLAYERS }));
}

function leave(ws) {
  const code = ws.room;
  ws.room = null;
  if (!code || !rooms.has(code)) return;
  const room = rooms.get(code);
  const others = room.players.filter((p) => p !== ws);
  if (room.lobby && !room.started) {
    if (room.players[0] === ws) {
      // The host left: the room closes.
      for (const p of others) {
        send(p, { t: "error", msg: "The host left the game" });
        p.room = null;
      }
      rooms.delete(code);
      return;
    }
    room.players = others;
    sendLobby(code, room);
    return;
  }
  if (room.lobby) {
    // In a game: the others carry on without this seat.
    for (const p of others) send(p, { t: "left", seat: ws.seat });
    room.players = others;
    if (room.players.length === 0) rooms.delete(code);
    return;
  }
  for (const p of others) {
    send(p, { t: "left" });
    p.room = null;
  }
  rooms.delete(code);
}

function handle(ws, msg) {
  if (msg.t === "create") {
    leave(ws);
    const code = newCode();
    if (!code) return send(ws, { t: "error", msg: "No free rooms, try again later" });
    const room = { players: [ws], lobby: msg.lobby === true, started: false, created: Date.now() };
    rooms.set(code, room);
    ws.room = code;
    ws.seat = 0;
    ws.team = 1;
    send(ws, { t: "created", code });
    if (room.lobby) sendLobby(code, room);
    return;
  }
  if (msg.t === "join") {
    const code = String(msg.code || "");
    const room = rooms.get(code);
    if (!room) return send(ws, { t: "error", msg: "No game with that code" });
    if (room.players.includes(ws)) return send(ws, { t: "error", msg: "That's your own game" });
    if (room.started) return send(ws, { t: "error", msg: "That game has already started" });
    const max = room.lobby ? MAX_PLAYERS : 2;
    if (room.players.length >= max) return send(ws, { t: "error", msg: "That game is full" });
    leave(ws);
    ws.room = code;
    ws.team = freeTeam(room);
    room.players.push(ws);
    if (room.lobby) return sendLobby(code, room);
    ws.seat = 1;
    room.started = true;
    const seed = Math.floor(Math.random() * 2147483647);
    room.players.forEach((p, seat) => send(p, { t: "start", seat, seed, code }));
    return;
  }
  const room = ws.room && rooms.get(ws.room);
  if (!room) return;
  if (room.lobby && !room.started) {
    if (msg.t === "team") {
      const team = Math.floor(Number(msg.team));
      if (team >= 1 && team <= MAX_PLAYERS) {
        ws.team = team;
        sendLobby(ws.room, room);
      }
      return;
    }
    if (msg.t === "go") {
      if (room.players[0] !== ws) return send(ws, { t: "error", msg: "Only the host can start" });
      const teams = room.players.map((p) => p.team);
      if (teams.length < 2) return send(ws, { t: "error", msg: "Wait for someone to join" });
      if (new Set(teams).size < 2) return send(ws, { t: "error", msg: "Everyone is on the same team" });
      room.started = true;
      const seed = Math.floor(Math.random() * 2147483647);
      const map = typeof msg.map === "string" ? msg.map.slice(0, 32) : "";
      room.players.forEach((p, seat) => {
        p.seat = seat;
        send(p, { t: "start", seat, seed, code: ws.room, map, players: teams.length, teams });
      });
    }
    return; // nothing else is passed on before the start
  }
  // In a game: pass it on to everyone else.
  msg.seat = ws.seat;
  for (const other of room.players) {
    if (other !== ws) send(other, msg);
  }
}

const server = http.createServer((req, res) => {
  res.writeHead(200, { "Content-Type": "text/plain" });
  res.end("ok");
});

const wss = new WebSocketServer({ server, maxPayload: MAX_MESSAGE });

wss.on("connection", (ws) => {
  ws.alive = true;
  ws.room = null;
  ws.on("pong", () => (ws.alive = true));
  ws.on("message", (data) => {
    let msg;
    try {
      msg = JSON.parse(data.toString());
    } catch {
      return;
    }
    if (msg && typeof msg === "object" && typeof msg.t === "string") handle(ws, msg);
  });
  ws.on("close", () => leave(ws));
});

// Drop dead connections and stale rooms.
const timer = setInterval(() => {
  for (const ws of wss.clients) {
    if (!ws.alive) {
      ws.terminate();
      continue;
    }
    ws.alive = false;
    ws.ping();
  }
  const now = Date.now();
  for (const [code, room] of rooms) {
    if (!room.started && now - room.created > ROOM_WAIT_MS) {
      for (const p of room.players) p.close();
      rooms.delete(code);
    }
  }
}, PING_MS);
wss.on("close", () => clearInterval(timer));

server.listen(PORT, () => console.log(`Warring Hands relay listening on ${PORT}`));

module.exports = { server, wss, rooms, MAX_PLAYERS };
