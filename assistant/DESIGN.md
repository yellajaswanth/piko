# Piko Assistant — Design

A personal iOS AI chat assistant with a **privacy-aware model selection engine**: every request is classified on-device, routed only to models its sensitivity allows, scrubbed of personal details before it reaches a cloud model, and sent to the model a learning router picks.

Status: design agreed 2026-11-12, nothing built yet.

---

## 1. Product scope

| Decision | Choice |
|---|---|
| Audience | Just me. TestFlight / sideload. No accounts, no billing. |
| Keys | Bring-your-own API keys, stored in Keychain. |
| What sets it apart | Personal integrations. MVP: **Calendar + Reminders** (EventKit). |
| Integration permissions | Read freely; every create/edit/delete shows a confirmation card first. |
| Inputs | Text, images/camera, voice in/out, files/PDFs. |
| Platform | SwiftUI + SwiftData, iOS 26+ (needs Apple Foundation Models and SpeechAnalyzer). |

## 2. Architecture overview

```
┌──────────────────────── iOS app (all routing happens here) ───────────────────────┐
│                                                                                    │
│  Input (text / image / voice→STT / PDF→text)                                       │
│        │                                                                           │
│        ▼                                                                           │
│  Classifier (Apple FM + rules) ──► tier + task type + modality + features         │
│        │                                                                           │
│        ▼                                                                           │
│  Privacy filter ──► allowed model set (hard constraint)                            │
│        │                                                                           │
│        ▼                                                                           │
│  Contextual bandit (priors from registry) ──► chosen model                         │
│        │                                                                           │
│        ├── on-device ──► Apple Foundation Models                                   │
│        └── cloud ──► Redactor (pseudonymize) ──► Provider adapter ──► rehydrate    │
│                                                                                    │
│  Reply + routing chip ──► feedback ──► bandit update + Outbox                      │
│  SwiftData (local only)        EventKit tools (confirm on write)                   │
└────────────────────────────────────────────────────────────────────────────────────┘
            ▲ signed registry.json (daily poll)          │ feedback batches (opt-in)
            │                                            ▼
┌──────────────── Harness service (cloud VM, Python in Docker) ─────────────────────┐
│  Eval suite · Artificial Analysis ingest · prior fitting · registry signing        │
│  Object storage (S3/R2): registry.json, ingest inbox                               │
│  (Parked) LoRA / fine-tuning jobs                                                  │
└────────────────────────────────────────────────────────────────────────────────────┘
```

Rule of thumb: **the app makes decisions; the harness measures and publishes.** Each has one job; they talk only through the JSON formats in `schema/`.

## 3. Privacy-aware model selection

### 3.1 Sensitivity levels

| Tier | Where it may run | Redaction |
|---|---|---|
| **Private** | On-device only (Apple Foundation Models). | n/a |
| **Personal** | Cloud models from the three direct providers. | PII pseudonymized before sending; real values restored on-device. |
| **Public** | Any allowed model. | None. |

**When Private is too much for the on-device model** (long PDF, hard reasoning, unsupported modality): the app says so and offers **"Scrub & send to cloud"** or **Cancel**. It never moves a request to the cloud by itself.

### 3.2 Classifier

- Runs fully on-device before anything leaves the phone.
- Apple Foundation Models (guided generation into a typed struct) plus deterministic rules: regex for PII patterns, NaturalLanguage entity tagging, content-type rules (e.g. EventKit tool results are at least Personal; photos with faces are at least Personal).
- Output: `tier`, `taskType`, `modality`, `lengthBucket`, plus the features the bandit uses.
- User override per message; overrides count as feedback for the bandit.

### 3.3 Redactor

- Applies to every cloud-bound request at the **Personal** tier.
- Text: names → `[PERSON_1]`, emails, phones, addresses, account/card numbers → typed placeholders. The real values for each placeholder are kept only on the phone, for that conversation.
- Images: Vision face detection → blur; Vision text recognition → blur detected PII text.
- The reply is restored on-device by swapping the placeholders back.
- The same redactor re-checks Public transcripts before upload (§5.3).

### 3.4 Model selection (contextual bandit)

- **Constraint first:** the privacy filter shrinks the candidates to the allowed set; the bandit never sees anything else.
- **Algorithm:** LinUCB or Thompson sampling in Swift, on-device. It learns live and starts from the registry priors.
- **Context features:** task type, modality, tier, length bucket (more can be added later through a schema version).
- **Reward** (weighted blend):
  - + thumbs up, copy, continuing the conversation
  - − thumbs down, regenerate, switching model, changing tier/model from the chip
  - − normalized cost, − normalized latency
- **Exploration budget:** a daily spend cap; once it's hit, the bandit only takes its current best pick.

### 3.5 Routing UX

Every reply shows a chip: `tier · model · N redactions`. Tap it to see why it was routed that way, re-route to another model, or change the tier. Changes count as feedback for the bandit.

## 4. Providers

- `ChatProvider` protocol covering streaming, tools, images, files.
- Adapters: **Apple Foundation Models** (on-device), **Anthropic**, **OpenAI**, **Google**, all direct APIs (no OpenRouter, so each provider's data-retention terms are clear to the engine).
- Each model's privacy attributes (retention, training use) come from the registry.

## 5. Harness service (separate)

### 5.1 Responsibilities

- Personal eval suite run against candidate models.
- Pull benchmarks from Artificial Analysis (quality, speed, price) as heuristics.
- Fit bandit priors from eval scores, AA data and uploaded feedback.
- Build, sign (Ed25519; private key lives only on the harness) and publish `registry.json`.
- Ingest endpoint for feedback batches.
- (Parked) LoRA / fine-tuning jobs, also in the cloud.

### 5.2 Deployment

Python in Docker on a small cloud VM. `registry.json` and the ingest inbox live in object storage (S3/R2), so the phone can reach them from anywhere. The same container runs locally on the Mac for development.

### 5.3 App ↔ harness contract (`schema/`)

- **`registry.schema.json`:** schema version, models (provider, ID, modalities, context window, cost, latency, privacy attributes), per-task quality scores, bandit priors, signature. The app polls daily, verifies the signature, and falls back to a copy bundled in the app.
- **`feedback.schema.json`:**
  - **All tiers:** features only — task type, modality, tier, length bucket, model, reward parts, cost, latency. Never content.
  - **Public tier:** the full transcript as well.
- **Upload pipeline:** Public transcripts are re-run through the redactor → held in a **24 h outbox** (reviewable and purgeable in Settings) → batch-uploaded over TLS with an auth token. Anything the re-check flags is dropped.

## 6. Modalities

| Input | Handling |
|---|---|
| Text | Streaming Markdown and code rendering. |
| Images / camera | Classified (faces/documents raise the tier); Vision redaction before cloud. |
| Voice | On-device SpeechAnalyzer for input; AVSpeechSynthesizer (or Personal Voice) for replies. Audio never leaves the phone; the transcript goes through normal classification. |
| Files / PDFs | Text extracted on-device with PDFKit, then classified, redacted and routed like text. Long documents may exceed the Private tier (§3.1). |

## 7. Storage

- SwiftData, **local only**, with Data Protection (`completeUntilFirstUserAuthentication`) and an optional Face ID app lock.
- Keys in Keychain.
- The only data leaving the phone is cloud model calls (scrubbed by tier) and the opt-in feedback upload.

## 8. Integrations (MVP)

- **Calendar + Reminders** via EventKit, exposed to models as tools.
- Tool results are at least Personal tier, so calendar data never reaches a cloud model unscrubbed.
- Writes always show a confirmation card.

## 9. Repo layout

```
assistant/
  DESIGN.md          ← this file
  ios/               SwiftUI app + Swift packages
    Packages/
      Providers/     ChatProvider protocol + adapters
      Classifier/
      Redactor/
      Router/        privacy filter + bandit
      Registry/      fetch, verify, bundled fallback
      Integrations/  EventKit tools
  harness/           Python service, Dockerfile
  schema/            registry + feedback JSON Schemas (the contract)
```

## 10. Milestones

1. **M1 — Chat UX.** A polished chat app on **Apple Foundation Models** only: streaming, Markdown/code, conversation list, SwiftData storage, Face ID lock. Built on the `ChatProvider` protocol from day one so the router slots in without UI changes.
2. **M2 — Router spine.** Classifier, privacy filter, redactor + restore, the Anthropic/OpenAI/Google adapters, routing chip, bundled static registry.
3. **M3 — Learning loop.** On-device bandit, feedback capture, outbox + upload; harness v1 (evals, AA ingest, prior fitting, signed registry publishing).
4. **M4 — Modalities.** Images/camera with Vision redaction, voice in/out, files/PDFs.
5. **M5 — Integrations.** Calendar + Reminders tools with confirmation cards.

## 11. Parked

HomeKit · Piko / Pi-hole tools · remote MCP servers · Contacts / Health / Photos · LoRA / fine-tuning (target model decided once eval data exists) · iCloud sync · OpenRouter / long-tail models.

## 12. Open risks

- **Apple FM capability ceiling:** Private-tier quality depends on the on-device model; watch how often the "too much for on-device" prompt appears.
- **Wrongly marked Public:** relies on the classifier plus the upload re-check; the 24 h outbox is the last line of defense.
- **Bandit cold start:** one user produces little feedback; priors from the harness carry most of the weight early on.
