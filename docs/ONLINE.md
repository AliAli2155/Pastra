# Online play with a game server (an older plan)

This plan was written when the game was still offline. Online play has been built since, with Firebase
and without a game server (see the README and [ONLINE_SETUP.md](ONLINE_SETUP.md)). The plan is kept
because a server of its own would still be the way to rule out cheating by the host.

## What is ready for it

| Part | Where | Use on a server |
|---|---|---|
| Rules in plain Dart (no Flutter) | `lib/engine/` | Runs on the server as it is; the server applies the rules, so nobody can cheat |
| State that can be written as JSON | `GameState.toJson / fromJson` | The state is sent over the network and a game can go on where it stopped |
| A move is one card id | `PastraEngine.applyMove(state, card)` | The client sends only `{"type":"play","card":17}`; the engine works out what is captured |
| A view for each player | `GameState.redactedFor(seat)` | Every client gets only its own hand; the other hands and the deck are `-1` |
| Kind of seat | `SeatKind.remote` (`lib/game/seats.dart`) | For players on other devices |

## Suggested design

```
Flutter client  ──WebSocket──►  Dart server (shelf + web_socket_channel)
                                  ├─ rooms / matching (4-digit room code)
                                  ├─ uses lib/engine as a package
                                  └─ sends redactedFor(seat) after every move
```

1. Move `lib/engine/` into a Dart package of its own, `packages/pastra_engine`, used by the app and the
   server with a `path:` dependency.
2. A small Dart server in `server/`: create and join rooms, give out seats, watch the turn and the time,
   and run `applyMove`, `needsDeal` and `roundCardsExhausted`.
3. Give `GameController` a `GameTransport` interface: a local game calls the engine directly, an online
   game sends the move to the server and shows the state that comes back. The animations stay the same,
   as the screen is drawn from the state alone (`TableLayout`).
4. Lost connections: the player returns to the same seat with a token. Until then the computer can play
   for them (`SeatKind.bot`).
5. Hosting: the Dart server can run on Fly.io, Render or a small VPS. With Firebase the engine would
   have to be turned into JavaScript, so a Dart server is the better way to share it.

## Messages (draft)

```json
// client → server
{"type": "join", "room": "4821", "name": "Ali"}
{"type": "play", "card": 17}

// server → client
{"type": "state", "seat": 0, "state": { ...GameState.redactedFor(0).toJson()... },
 "last": {"seat": 1, "card": 30, "captured": [4, 17], "pastra": 0}}
```
