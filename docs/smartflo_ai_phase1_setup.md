# Smartflo AI Calling Agent (Phase-1)

यह setup `attendance_app` के लिए है। Phase-1 में flow यह है:

1. App से `startSmartfloAiCall` endpoint hit होता है.
2. Backend Smartflo click-to-call शुरू करता है और `ai_calling_sessions` में session लिखता है.
3. Smartflo webhook आने पर `smartfloAiWebhook` session finalize करता है.
4. Finalization में CRM log (`crm_call_logs`) और lead status (`crm_leads`) auto update होते हैं.

## Firebase Functions Deploy

1. `attendance_app/functions` में dependencies install करें:
   - `npm install`
2. Functions deploy करें:
   - `firebase deploy --only functions`

## Required Environment Variables (Functions)

इनको Firebase Functions env/secrets में set करें:

- `SMARTFLO_AUTH_TOKEN`
- `SMARTFLO_AUTH_HEADER_NAME` (default: `Authorization`)
- `SMARTFLO_CLICK_TO_CALL_URL` (optional)
- `SMARTFLO_CALL_RECORDS_URL` (optional)
- `SMARTFLO_RECORDINGS_URL` (optional)
- `AGENT_API_KEY` (recommended, app/backend auth के लिए)
- `SMARTFLO_WEBHOOK_SECRET` (recommended, webhook protection के लिए)
- `OPENAI_API_KEY` (optional, AI script+summary improve करने के लिए)
- `OPENAI_MODEL` (optional, default `gpt-4.1-mini`)

## Endpoints

- `startSmartfloAiCall` (POST)
- `smartfloAiWebhook` (POST)
- `syncSmartfloAiSession` (POST)

## Employee Profile Fields (Firestore `users`/profile doc)

CRM app को AI mode trigger करने के लिए:

- `smartfloAiPhase1Enabled: true`
- `smartfloAiPhase1StartUrl: "https://<region>-<project>.cloudfunctions.net/startSmartfloAiCall"`
- `smartfloAiPhase1ApiKey: "<AGENT_API_KEY>"`

## Smartflo Webhook Target

Smartflo में webhook URL सेट करें:

- `https://<region>-<project>.cloudfunctions.net/smartfloAiWebhook?secret=<SMARTFLO_WEBHOOK_SECRET>`

अगर webhook available नहीं है तो fallback के लिए app/backend से:

- `syncSmartfloAiSession` call करें (sessionId या callId के साथ).

## Notes

- Phase-1 में AI call planning + Smartflo orchestration + auto CRM logging शामिल है.
- Full duplex live voice conversation (real-time STT/TTS loop) के लिए Smartflo media streaming/websocket support जरूरी होगा (Phase-2).
