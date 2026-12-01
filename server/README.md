# Yaadi reader

A small Dart server that reads a photographed or PDF household paper into a
Yaadi card. The phone sends one file; the server asks Claude to fill a fixed
schema, checks the answer against Yaadi's rules and sends back the card. The
user checks every value before anything is saved.

It started as the proxy in our
[flutter-ai-chat-starter](https://github.com/OrientalTechSolutions/flutter-ai-chat-starter)
project: the same `.env` handling, body limits and safe error messages, with
the chat streaming replaced by one non-streaming read.

## What it keeps

Nothing. No copy of the file, no log of what was read, no database. Each
read writes one log line with the outcome, the media type, the size in
kilobytes, the time taken, the model and the token counts. Upstream error
bodies are reduced to their error type before logging, because they can echo
the request. The tests check that a read's log line contains none of the
paper's values.

Anthropic receives the file to read it. Its retention terms for API inputs
and outputs apply; check the current ones on Anthropic's privacy and
commercial terms pages before stating them in the app.

## Run it locally

```bash
cd server
cp .env.example .env     # then add ANTHROPIC_API_KEY
dart pub get
dart run bin/server.dart
```

```bash
curl http://localhost:8080/health
# {"status":"ok","reading":true}
```

> [!WARNING]
> The server listens on all interfaces so a phone on your Wi-Fi can reach
> it, which also lets anyone else on that network spend your API credit. Set
> `HOST=127.0.0.1` when you only test from this machine.

## `POST /read`

```json
{"mediaType": "image/jpeg", "data": "<base64>", "today": "2026-12-01", "language": "en"}
```

- `mediaType`: `image/jpeg`, `image/png`, `image/webp` or `application/pdf`.
  The first bytes must match it.
- `data`: the file in base64, at most 8 MB decoded. The app scales photos to
  2576 px on the long edge before sending.
- `today`: the phone's local date, so a due date without a year resolves.
- `language`: `en` or `ur`, the language the title is written in. Sources
  are always copied as printed.
- Header `x-yaadi-key`: required when `APP_KEY` is set.

The answer is a card:

```json
{
  "readable": true,
  "kind": "bill",
  "category": "electricity",
  "fields": {
    "title":       {"value": "LESCO electricity bill", "source": "LESCO", "confident": true},
    "amountMinor": {"value": 845000, "source": "Payable within due date 8,450", "confident": true},
    "currency":    {"value": "PKR", "source": "Rs.", "confident": true},
    "dueOn":       {"value": "2026-12-10", "source": "Due Date 10-DEC-26", "confident": true},
    "reference":   {"value": "04 11135 1234567 U", "source": "REFERENCE NO 04 11135 1234567 U", "confident": true}
  }
}
```

Each kind carries only the fields it uses: a bill has an amount, an
appointment a time (`dueMinute`, minutes after midnight), an expiry a date. A
**medicine** card has only its name: Yaadi never suggests a dose or a time,
so the user types those. A value that breaks a rule (a date that does not
exist, an amount with a comma, a title over 120 characters, a reference over
40) comes back as `null` with its source and `confident: false`.

| Status | When |
| --- | --- |
| 400 | The body is not a valid read request; the message says which part |
| 401 | `APP_KEY` is set and the header is missing or wrong |
| 413 | The body or file is over the limit |
| 422 | Claude declined to read the file; the app offers typing it in |
| 429 | This address has used its reads for the hour |
| 502, 503, 504 | Anthropic failed, was busy or took longer than 120 seconds |

## Configuration

| Variable | Default | Notes |
| --- | --- | --- |
| `ANTHROPIC_API_KEY` | none | Without it `/read` answers 503 |
| `APP_KEY` | none | Checked against `x-yaadi-key`. Anyone can pull it out of the app, so it only keeps out casual traffic |
| `CLAUDE_MODEL` | `claude-opus-5-5` | Any Claude model with vision, PDF input and structured outputs |
| `CLAUDE_EFFORT` | `medium` | `low`, `medium`, `high`, `xhigh` or `max` |
| `READS_PER_HOUR` | `30` | Per client address, rolling, per server instance |
| `HOST`, `PORT` | `0.0.0.0`, `8080` | Cloud Run sets `PORT` |

Requests opt in to Anthropic's server-side refusal fallback
(`fallbacks: "default"` with the `server-side-fallback-2026-07-01` beta
header): if a safety classifier declines, Anthropic retries on a fallback
model inside the same request. Remove both from `lib/src/claude_reader.dart`
if you switch to a model that rejects them.

## Deploy to Cloud Run

```bash
gcloud run deploy yaadi-reader \
  --source . \
  --region europe-west1 \
  --allow-unauthenticated \
  --max-instances 2 \
  --set-secrets ANTHROPIC_API_KEY=anthropic-api-key:latest,APP_KEY=yaadi-app-key:latest
```

`--max-instances` caps the bill if the address leaks: the rate limit counts
per instance.

## Before a public launch

- Replace `APP_KEY` with Play Integrity (Android) and App Attest (iOS) tokens
  checked here, and limit reads per install rather than per address.
- Set a monthly spend limit on the Anthropic workspace that holds the key.

## Tests

```bash
dart test
```

They use a fake Anthropic API, so they run offline and need no key.
