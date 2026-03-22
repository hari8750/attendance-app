const { onRequest } = require("firebase-functions/v2/https");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");

if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;

const DEFAULT_SMARTFLO_CLICK_TO_CALL_URL =
  "https://api-smartflo.tatateleservices.com/v1/click_to_call";
const DEFAULT_SMARTFLO_CALL_RECORDS_URL =
  "https://api-smartflo.tatateleservices.com/v1/call/records";
const DEFAULT_SMARTFLO_RECORDINGS_URL =
  "https://api-smartflo.tatateleservices.com/v1/recordings";
const DEFAULT_OPENAI_MODEL = "gpt-4.1-mini";

const VALID_OUTCOMES = new Set([
  "CONNECTED",
  "NO_ANSWER",
  "CALLBACK",
  "FOLLOW_UP",
  "INTERESTED",
  "NOT_INTERESTED",
]);

function text(value, fallback = "") {
  if (typeof value === "string") {
    const clean = value.trim();
    return clean || fallback;
  }
  if (typeof value === "number" || typeof value === "boolean") {
    const clean = String(value).trim();
    return clean || fallback;
  }
  return fallback;
}

function stringList(value) {
  if (!Array.isArray(value)) {
    return [];
  }
  const unique = new Set();
  for (const item of value) {
    const token = text(item);
    if (token) {
      unique.add(token);
    }
  }
  return [...unique];
}

function compactMessagingData(value) {
  if (!value || typeof value !== "object") {
    return {};
  }
  const payload = {};
  for (const [rawKey, rawValue] of Object.entries(value)) {
    const key = text(rawKey).slice(0, 64);
    if (!key) {
      continue;
    }
    if (typeof rawValue === "string" || typeof rawValue === "number" || typeof rawValue === "boolean") {
      const clean = text(rawValue).slice(0, 500);
      if (clean) {
        payload[key] = clean;
      }
    }
  }
  return payload;
}

function isInvalidFcmTokenCode(code) {
  const normalized = text(code).toLowerCase();
  if (!normalized) {
    return false;
  }
  return (
    normalized.includes("registration-token-not-registered") ||
    normalized.includes("invalid-registration-token") ||
    normalized.includes("invalid-argument")
  );
}

function intValue(value, fallback = 0) {
  if (typeof value === "number") {
    return Number.isFinite(value) ? Math.trunc(value) : fallback;
  }
  if (typeof value === "string") {
    const parsed = Number.parseInt(value.trim(), 10);
    if (!Number.isNaN(parsed)) {
      return parsed;
    }
  }
  return fallback;
}

function toDigits(raw) {
  return text(raw).replace(/[^0-9]/g, "");
}

function maskError(err) {
  const message = err instanceof Error ? err.message : String(err);
  return message.replace(/^Exception:\s*/i, "").trim();
}

function applyCors(req, res) {
  res.set("Access-Control-Allow-Origin", "*");
  res.set(
    "Access-Control-Allow-Headers",
    "Content-Type, Authorization, x-api-key, x-webhook-secret"
  );
  res.set("Access-Control-Allow-Methods", "POST, OPTIONS");
  if (req.method === "OPTIONS") {
    res.status(204).send("");
    return true;
  }
  return false;
}

function jsonBody(req) {
  if (req.body && typeof req.body === "object") {
    return req.body;
  }
  if (typeof req.body === "string") {
    try {
      return JSON.parse(req.body);
    } catch (_) {
      return {};
    }
  }
  return {};
}

function ensurePost(req, res) {
  if (req.method !== "POST") {
    res.status(405).json({ success: false, message: "Use POST method." });
    return false;
  }
  return true;
}

function ensureAgentApiKey(req, res) {
  const expected = text(process.env.AGENT_API_KEY);
  if (!expected) {
    return true;
  }
  const byHeader = text(req.get("x-api-key"));
  const auth = text(req.get("authorization"));
  const bearer = auth.toLowerCase().startsWith("bearer ")
    ? auth.substring(7).trim()
    : "";
  if (byHeader === expected || bearer === expected) {
    return true;
  }
  res
    .status(401)
    .json({ success: false, message: "Invalid or missing API key." });
  return false;
}

function ensureWebhookSecret(req, res) {
  const expected = text(process.env.SMARTFLO_WEBHOOK_SECRET);
  if (!expected) {
    return true;
  }
  const secret = text(req.get("x-webhook-secret"), text(req.query.secret));
  if (secret === expected) {
    return true;
  }
  res.status(401).json({ success: false, message: "Invalid webhook secret." });
  return false;
}

function decodeBody(raw) {
  const body = text(raw);
  if (!body) {
    return null;
  }
  try {
    const parsed = JSON.parse(body);
    if (parsed && typeof parsed === "object") {
      return parsed;
    }
  } catch (_) {
    return null;
  }
  return null;
}

function looksSuccessResponse(body) {
  if (!body || typeof body !== "object") {
    return true;
  }
  const success = body.success ?? body.ok;
  if (typeof success === "boolean") {
    return success;
  }
  if (typeof success === "number") {
    return success !== 0;
  }
  if (typeof success === "string") {
    const token = success.trim().toLowerCase();
    if (token === "true" || token === "success" || token === "ok") {
      return true;
    }
    if (token === "false" || token === "failed" || token === "error") {
      return false;
    }
  }
  const status = text(body.status).toLowerCase();
  if (status === "success" || status === "ok") {
    return true;
  }
  if (status === "failed" || status === "error") {
    return false;
  }
  return true;
}

function authorizationCandidates(rawAuthorization) {
  const raw = text(rawAuthorization);
  if (!raw) {
    return [];
  }
  if (raw.toLowerCase().startsWith("bearer ")) {
    return [raw];
  }
  return [raw, `Bearer ${raw}`];
}

function smartfloHeaders({
  authToken = "",
  authHeaderName = "Authorization",
  extraHeaders = {},
}) {
  const headers = {
    Accept: "application/json",
    "Content-Type": "application/json",
  };
  Object.entries(extraHeaders).forEach(([key, value]) => {
    const cleanKey = text(key);
    const cleanValue = text(value);
    if (cleanKey && cleanValue) {
      headers[cleanKey] = cleanValue;
    }
  });

  const normalizedHeaderName = text(authHeaderName, "Authorization");
  const token = text(authToken);
  if (token) {
    headers[normalizedHeaderName] = token;
  }
  return headers;
}

function extractCallIdFromBody(body) {
  if (!body || typeof body !== "object") {
    return "";
  }
  const pick = (source) => {
    for (const key of ["call_id", "callId", "id", "uuid", "cdr_id"]) {
      const value = text(source[key]);
      if (value) {
        return value;
      }
    }
    return "";
  };
  const direct = pick(body);
  if (direct) {
    return direct;
  }
  for (const key of ["data", "result", "response", "payload"]) {
    if (body[key] && typeof body[key] === "object") {
      const nested = pick(body[key]);
      if (nested) {
        return nested;
      }
    }
  }
  return "";
}

function buildSmartfloPayloadCandidates({
  agentNumber,
  customerNumber,
  callerId = "",
  extraPayload = {},
}) {
  const base = [
    {
      destination_number: customerNumber,
      agent_number: agentNumber,
      ...(callerId ? { caller_id: callerId } : {}),
    },
    {
      agent_number: agentNumber,
      customer_number: customerNumber,
      ...(callerId ? { caller_id: callerId } : {}),
    },
    {
      from: agentNumber,
      to: customerNumber,
      ...(callerId ? { caller_id: callerId } : {}),
    },
  ];
  const seen = new Set();
  const payloads = [];
  for (const candidate of base) {
    const payload = { ...candidate, ...extraPayload };
    const signature = JSON.stringify(payload);
    if (!seen.has(signature)) {
      seen.add(signature);
      payloads.push(payload);
    }
  }
  return payloads;
}

function parseUrl(value, fallback) {
  const raw = text(value, fallback);
  try {
    return new URL(raw).toString();
  } catch (_) {
    return fallback;
  }
}

function normalizeOutcome(raw) {
  const token = text(raw).toUpperCase().replace(/[-\s]+/g, "_");
  if (VALID_OUTCOMES.has(token)) {
    return token;
  }
  if (token === "NOTINTERESTED" || token === "NOT_INTRESTED") {
    return "NOT_INTERESTED";
  }
  if (token === "NOANSWER") {
    return "NO_ANSWER";
  }
  if (token === "FOLLOWUP") {
    return "FOLLOW_UP";
  }
  return "CONNECTED";
}

function statusFromOutcome(outcome) {
  const safe = normalizeOutcome(outcome);
  switch (safe) {
    case "NO_ANSWER":
      return "NO_ANSWER";
    case "CALLBACK":
      return "CALLBACK";
    case "FOLLOW_UP":
      return "FOLLOW_UP";
    case "INTERESTED":
      return "INTERESTED";
    case "NOT_INTERESTED":
      return "NOT_INTERESTED";
    default:
      return "CONNECTED";
  }
}

function inferOutcomeFromSignals({ disposition = "", status = "", durationSec = 0 }) {
  const token = `${text(disposition).toLowerCase()} ${text(status).toLowerCase()}`;
  if (
    token.includes("not interested") ||
    token.includes("rejected") ||
    token.includes("closed_lost")
  ) {
    return "NOT_INTERESTED";
  }
  if (
    token.includes("interested") ||
    token.includes("converted") ||
    token.includes("closed_won")
  ) {
    return "INTERESTED";
  }
  if (token.includes("callback") || token.includes("call back")) {
    return "CALLBACK";
  }
  if (token.includes("follow")) {
    return "FOLLOW_UP";
  }
  if (
    token.includes("busy") ||
    token.includes("no answer") ||
    token.includes("missed") ||
    token.includes("not connected")
  ) {
    return "NO_ANSWER";
  }
  if (durationSec <= 0) {
    return "NO_ANSWER";
  }
  return "CONNECTED";
}

function extractRecords(body) {
  if (!body || typeof body !== "object") {
    return [];
  }
  const keys = ["records", "call_records", "cdrs", "result", "results", "data"];
  let rows = [];
  for (const key of keys) {
    const value = body[key];
    if (Array.isArray(value)) {
      rows = value;
      break;
    }
    if (value && typeof value === "object") {
      for (const nestedKey of keys) {
        if (Array.isArray(value[nestedKey])) {
          rows = value[nestedKey];
          break;
        }
      }
    }
  }
  return rows.filter((item) => item && typeof item === "object");
}

function parseDate(value) {
  if (typeof value === "number") {
    if (value > 1000000000000) {
      return new Date(value);
    }
    if (value > 1000000000) {
      return new Date(value * 1000);
    }
  }
  if (typeof value === "string") {
    const clean = value.trim();
    if (!clean) {
      return null;
    }
    const parsed = new Date(clean);
    if (!Number.isNaN(parsed.getTime())) {
      return parsed;
    }
    const asInt = Number.parseInt(clean, 10);
    if (!Number.isNaN(asInt)) {
      if (asInt > 1000000000000) {
        return new Date(asInt);
      }
      if (asInt > 1000000000) {
        return new Date(asInt * 1000);
      }
    }
  }
  return null;
}

function mapSmartfloRecord(item) {
  const durationSec = intValue(
    item.duration,
    intValue(item.duration_sec, intValue(item.billsec, 0))
  );
  return {
    recordId: text(item.call_id, text(item.id, text(item.uuid))),
    fromNumber: text(item.from, text(item.from_number, text(item.customer_number))),
    toNumber: text(
      item.to,
      text(item.to_number, text(item.destination_number, text(item.call_to_number)))
    ),
    status: text(item.status, text(item.call_status)),
    disposition: text(item.disposition, text(item.hangup_cause)),
    durationSec,
    startedAt:
      parseDate(item.start_time || item.started_at || item.startTime || item.call_time) ||
      null,
    raw: item,
  };
}

function pickSmartfloRecord(records, { customerNumber = "", callId = "" }) {
  const cleanCallId = text(callId);
  if (cleanCallId) {
    const byId = records.find((item) => text(item.recordId) === cleanCallId);
    if (byId) {
      return byId;
    }
  }
  const customerDigits = toDigits(customerNumber);
  if (!customerDigits) {
    return null;
  }
  const match = (raw) => {
    const digits = toDigits(raw);
    if (!digits) {
      return false;
    }
    if (digits === customerDigits) {
      return true;
    }
    const lastA = digits.length > 10 ? digits.slice(-10) : digits;
    const lastB = customerDigits.length > 10 ? customerDigits.slice(-10) : customerDigits;
    return lastA === lastB;
  };
  const matched = records.filter((item) => match(item.toNumber) || match(item.fromNumber));
  if (!matched.length) {
    return null;
  }
  matched.sort((a, b) => {
    const first = a.startedAt instanceof Date ? a.startedAt.getTime() : 0;
    const second = b.startedAt instanceof Date ? b.startedAt.getTime() : 0;
    return second - first;
  });
  return matched[0];
}

function extractRecordingUrl(raw) {
  if (!raw || typeof raw !== "object") {
    return "";
  }
  const urlLike = (value) => {
    const token = text(value);
    if (token.startsWith("http://") || token.startsWith("https://")) {
      return token;
    }
    return "";
  };

  for (const key of [
    "recording_url",
    "recordingUrl",
    "recording",
    "recording_file_url",
    "recordingFileUrl",
    "media_url",
    "file_url",
    "url",
  ]) {
    const direct = raw[key];
    if (typeof direct === "string") {
      const candidate = urlLike(direct);
      if (candidate) {
        return candidate;
      }
    }
    if (direct && typeof direct === "object") {
      const nested = extractRecordingUrl(direct);
      if (nested) {
        return nested;
      }
    }
  }
  return "";
}

function extractRecordingFileName({ recordingUrl, raw }) {
  if (raw && typeof raw === "object") {
    for (const key of [
      "recording_file_name",
      "recordingFileName",
      "filename",
      "file_name",
      "name",
    ]) {
      const value = text(raw[key]);
      if (value) {
        return value;
      }
    }
  }
  try {
    const parsed = new URL(recordingUrl);
    const segments = parsed.pathname.split("/").filter(Boolean);
    return segments.length ? segments[segments.length - 1] : "";
  } catch (_) {
    return "";
  }
}

function extractOutputText(data) {
  if (!data || typeof data !== "object") {
    return "";
  }
  const direct = text(data.output_text);
  if (direct) {
    return direct;
  }
  if (!Array.isArray(data.output)) {
    return "";
  }
  const parts = [];
  for (const item of data.output) {
    if (!item || typeof item !== "object") {
      continue;
    }
    const content = Array.isArray(item.content) ? item.content : [];
    for (const chunk of content) {
      if (!chunk || typeof chunk !== "object") {
        continue;
      }
      const token = text(chunk.text, text(chunk.output_text));
      if (token) {
        parts.push(token);
      }
    }
  }
  return parts.join("\n").trim();
}

async function openaiJsonOrFallback({ prompt, fallback }) {
  const apiKey = text(process.env.OPENAI_API_KEY);
  if (!apiKey) {
    return fallback();
  }
  const model = text(process.env.OPENAI_MODEL, DEFAULT_OPENAI_MODEL);
  try {
    const response = await fetch("https://api.openai.com/v1/responses", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model,
        input: prompt,
      }),
    });
    const raw = await response.text();
    const decoded = decodeBody(raw);
    if (!response.ok || !decoded) {
      return fallback();
    }
    const outputText = extractOutputText(decoded);
    if (!outputText) {
      return fallback();
    }
    try {
      const maybeJson = JSON.parse(outputText);
      return maybeJson && typeof maybeJson === "object" ? maybeJson : fallback();
    } catch (_) {
      return fallback();
    }
  } catch (_) {
    return fallback();
  }
}

async function buildAgentPlan(payload) {
  const fallback = () => {
    const firstName = text(payload.customerName).split(/\s+/).filter(Boolean)[0] || "sir/maam";
    const status = text(payload.status, "NEW").toUpperCase();
    const priority = text(payload.priority, "MEDIUM").toUpperCase();
    const obType = text(payload.obType, "ALL").toUpperCase();
    const script = [
      `Namaste ${firstName} ji, main Calling Team se bol raha/rahi hoon.`,
      status === "CALLBACK"
        ? "Aapne callback request ki thi, usi ke liye connect hua/hui hoon."
        : "Aapki enquiry ke next step ke liye connect hua/hui hoon.",
      `Priority ${priority} hai, isliye aaj clear next action lock karte hain.`,
      `Context: ${obType}.`,
      "Agar abhi busy hain to exact callback time note kar deta/deti hoon.",
    ].join("\n");
    return {
      script,
      questions: [
        "Current blocker kya hai?",
        "Aaj ka actionable next step kya lock karein?",
        "Callback/follow-up ka exact time kya rahega?",
      ],
      objectionReplies: [
        "Agar abhi busy ho to 30-second summary dekar callback slot lock kar lete hain.",
        "Agar not interested ho to closure reason note karke follow-up stop kar dete hain.",
      ],
    };
  };

  const prompt = [
    "You are a Hindi tele-calling planner for a sales/onboarding call.",
    "Return ONLY compact JSON with keys: script (string), questions (string[]), objectionReplies (string[]).",
    "Keep lines short and practical.",
    JSON.stringify({
      customerName: text(payload.customerName),
      status: text(payload.status, "NEW"),
      priority: text(payload.priority, "MEDIUM"),
      obType: text(payload.obType, "ALL"),
    }),
  ].join("\n");
  const plan = await openaiJsonOrFallback({ prompt, fallback });
  return {
    script: text(plan.script, fallback().script),
    questions: Array.isArray(plan.questions) ? plan.questions.map((q) => text(q)).filter(Boolean) : fallback().questions,
    objectionReplies: Array.isArray(plan.objectionReplies)
      ? plan.objectionReplies.map((q) => text(q)).filter(Boolean)
      : fallback().objectionReplies,
  };
}

async function summarizeTranscript({
  transcript = "",
  fallbackOutcome = "CONNECTED",
  fallbackSummary = "",
}) {
  const cleanTranscript = text(transcript);
  const safeFallback = {
    outcome: normalizeOutcome(fallbackOutcome),
    summary: text(fallbackSummary, "Call completed. Summary not available."),
    nextAction: "Follow up as per CRM workflow.",
  };
  if (!cleanTranscript) {
    return safeFallback;
  }
  const prompt = [
    "You are a Hindi CRM call summarizer.",
    "Return ONLY compact JSON with keys: outcome, summary, nextAction.",
    `Allowed outcome values: ${Array.from(VALID_OUTCOMES).join(", ")}`,
    "Keep summary <= 2 lines.",
    `Transcript:\n${cleanTranscript}`,
  ].join("\n");
  const parsed = await openaiJsonOrFallback({
    prompt,
    fallback: () => safeFallback,
  });
  return {
    outcome: normalizeOutcome(text(parsed.outcome, safeFallback.outcome)),
    summary: text(parsed.summary, safeFallback.summary),
    nextAction: text(parsed.nextAction, safeFallback.nextAction),
  };
}

async function initiateSmartfloCall({
  endpoint,
  authToken,
  authHeaderName,
  extraHeaders,
  extraPayload,
  agentNumber,
  customerNumber,
  callerId,
}) {
  const headers = smartfloHeaders({
    authToken,
    authHeaderName,
    extraHeaders,
  });
  const authValue =
    text(headers.Authorization) ||
    text(headers.Authorization) ||
    text(headers[authHeaderName]);
  if (!authValue) {
    return {
      success: false,
      message: "Smartflo authorization token missing.",
      statusCode: null,
      responseBody: null,
      attemptedPayload: null,
      callId: "",
    };
  }

  const candidates = authorizationCandidates(authValue);
  const payloads = buildSmartfloPayloadCandidates({
    agentNumber,
    customerNumber,
    callerId,
    extraPayload,
  });
  let lastError = null;
  let lastStatusCode = null;
  let lastBody = null;
  let lastPayload = null;

  for (const auth of candidates) {
    const requestHeaders = {
      ...headers,
      [text(authHeaderName, "Authorization")]: auth,
    };
    for (const payload of payloads) {
      lastPayload = payload;
      try {
        const response = await fetch(endpoint, {
          method: "POST",
          headers: requestHeaders,
          body: JSON.stringify(payload),
        });
        const rawBody = await response.text();
        const decoded = decodeBody(rawBody);
        lastStatusCode = response.status;
        lastBody = decoded;
        if (!response.ok) {
          continue;
        }
        if (decoded && !looksSuccessResponse(decoded)) {
          continue;
        }
        return {
          success: true,
          message: text(decoded?.message, "Smartflo click-to-call initiated."),
          statusCode: response.status,
          responseBody: decoded,
          attemptedPayload: payload,
          callId: extractCallIdFromBody(decoded),
        };
      } catch (e) {
        lastError = e;
      }
    }
  }

  return {
    success: false,
    message: lastBody
      ? text(lastBody.message, JSON.stringify(lastBody))
      : lastError
      ? maskError(lastError)
      : "Smartflo click-to-call failed.",
    statusCode: lastStatusCode,
    responseBody: lastBody,
    attemptedPayload: lastPayload,
    callId: "",
  };
}

async function fetchSmartfloRecordsLike({
  endpoint,
  authToken,
  authHeaderName,
  extraHeaders,
}) {
  if (!endpoint || !authToken) {
    return [];
  }
  const headers = smartfloHeaders({
    authToken,
    authHeaderName,
    extraHeaders,
  });
  const authValue = text(headers[text(authHeaderName, "Authorization")]);
  const variants = authorizationCandidates(authValue);
  for (const auth of variants) {
    try {
      const requestHeaders = {
        ...headers,
        [text(authHeaderName, "Authorization")]: auth,
      };
      const response = await fetch(endpoint, {
        method: "GET",
        headers: requestHeaders,
      });
      if (!response.ok) {
        continue;
      }
      const raw = await response.text();
      const decoded = decodeBody(raw);
      const rows = extractRecords(decoded);
      return rows.map(mapSmartfloRecord);
    } catch (_) {
      // Try next auth variant.
    }
  }
  return [];
}

async function enrichFromSmartfloSession(sessionData) {
  const customerNumber = text(sessionData.customerNumber);
  const callId = text(sessionData.callId);
  const authToken = text(sessionData.smartfloAuthToken, text(process.env.SMARTFLO_AUTH_TOKEN));
  const authHeaderName = text(
    sessionData.smartfloAuthHeaderName,
    text(process.env.SMARTFLO_AUTH_HEADER_NAME, "Authorization")
  );
  const extraHeaders =
    sessionData.smartfloExtraHeaders && typeof sessionData.smartfloExtraHeaders === "object"
      ? sessionData.smartfloExtraHeaders
      : {};

  if (!authToken) {
    return {
      callId,
      durationSec: intValue(sessionData.durationSec, 0),
      recordingUrl: text(sessionData.recordingUrl),
      recordingFileName: text(sessionData.recordingFileName),
      status: text(sessionData.smartfloStatus),
      disposition: text(sessionData.smartfloDisposition),
    };
  }

  const recordsEndpoint = parseUrl(
    sessionData.smartfloCallRecordsUrl,
    text(process.env.SMARTFLO_CALL_RECORDS_URL, DEFAULT_SMARTFLO_CALL_RECORDS_URL)
  );
  const recordingsEndpoint = parseUrl(
    sessionData.smartfloRecordingsUrl,
    text(process.env.SMARTFLO_RECORDINGS_URL, DEFAULT_SMARTFLO_RECORDINGS_URL)
  );

  const records = await fetchSmartfloRecordsLike({
    endpoint: recordsEndpoint,
    authToken,
    authHeaderName,
    extraHeaders,
  });
  const matchedRecord = pickSmartfloRecord(records, {
    customerNumber,
    callId,
  });
  let recordingUrl = matchedRecord ? extractRecordingUrl(matchedRecord.raw) : "";
  let recordingRaw = matchedRecord ? matchedRecord.raw : null;

  if (!recordingUrl) {
    const recordings = await fetchSmartfloRecordsLike({
      endpoint: recordingsEndpoint,
      authToken,
      authHeaderName,
      extraHeaders,
    });
    const matchedRecording = pickSmartfloRecord(recordings, {
      customerNumber,
      callId: matchedRecord ? matchedRecord.recordId : callId,
    });
    if (matchedRecording) {
      recordingRaw = matchedRecording.raw;
      recordingUrl = extractRecordingUrl(matchedRecording.raw);
    }
  }

  const safeCallId = text(
    matchedRecord ? matchedRecord.recordId : callId,
    callId
  );
  return {
    callId: safeCallId,
    durationSec: matchedRecord ? intValue(matchedRecord.durationSec, 0) : 0,
    recordingUrl,
    recordingFileName: recordingUrl
      ? extractRecordingFileName({ recordingUrl, raw: recordingRaw })
      : "",
    status: matchedRecord ? text(matchedRecord.status) : "",
    disposition: matchedRecord ? text(matchedRecord.disposition) : "",
  };
}

async function upsertCrmCallLog({ sessionId, sessionData, derived }) {
  const leadId = text(sessionData.leadId);
  if (!leadId) {
    return null;
  }
  const leadRef = db.collection("crm_leads").doc(leadId);
  const logsRef = db.collection("crm_call_logs");
  const existing = await logsRef.where("aiSessionId", "==", sessionId).limit(1).get();
  const isNew = existing.empty;
  const logRef = isNew ? logsRef.doc() : existing.docs[0].ref;

  const outcome = normalizeOutcome(derived.outcome);
  const status = statusFromOutcome(outcome);
  const notes = text(derived.summary);
  const callId = text(derived.callId);
  const recordingUrl = text(derived.recordingUrl);
  const recordingFileName = text(derived.recordingFileName);
  const durationSec = intValue(derived.durationSec, 0);
  const customerName = text(sessionData.customerName, leadId);
  const customerNumber = text(sessionData.customerNumber);
  const agentUid = text(sessionData.agentUid, "ai-agent");
  const agentName = text(sessionData.agentName, "AI Agent");
  const nextAction = text(derived.nextAction);
  const finalNotes = [
    notes,
    nextAction ? `Next Action: ${nextAction}` : "",
    callId ? `Smartflo Call ID: ${callId}` : "",
  ]
    .filter(Boolean)
    .join("\n");

  const batch = db.batch();
  batch.set(
    logRef,
    {
      logId: logRef.id,
      aiSessionId: sessionId,
      leadId,
      leadCustomerName: customerName,
      leadPhone: customerNumber,
      agentId: agentUid,
      agentName,
      outcome,
      leadStatus: status,
      durationSec,
      notes: finalNotes,
      recordingUrl: recordingUrl || null,
      recordingFileName: recordingFileName || null,
      smartfloCallId: callId || null,
      source: "AI_SMARTFLO_PHASE1",
      callAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      ...(isNew ? { createdAt: FieldValue.serverTimestamp() } : {}),
    },
    { merge: true }
  );

  const leadUpdate = {
    status,
    lastOutcome: outcome,
    lastCallNotes: finalNotes,
    lastCallDurationSec: durationSec,
    lastCallAt: FieldValue.serverTimestamp(),
    lastCallRecordingUrl: recordingUrl || null,
    lastCallRecordingFileName: recordingFileName || null,
    smartfloLastCallId: callId || null,
    updatedAt: FieldValue.serverTimestamp(),
    ...(isNew ? { callCount: FieldValue.increment(1) } : {}),
  };
  batch.set(leadRef, leadUpdate, { merge: true });
  await batch.commit();
  return { logId: logRef.id, leadId, status, outcome };
}

async function finalizeSession({ sessionRef, sessionData, webhookPayload = {} }) {
  const smartflo = await enrichFromSmartfloSession(sessionData);
  const transcript = text(
    webhookPayload.transcript,
    text(webhookPayload.conversation, text(sessionData.lastTranscript))
  );
  const fallbackOutcome = inferOutcomeFromSignals({
    disposition: smartflo.disposition,
    status: smartflo.status,
    durationSec: smartflo.durationSec,
  });
  const fallbackSummary = smartflo.durationSec > 0
    ? `AI call completed (${smartflo.durationSec}s).`
    : "AI call attempted. Detailed summary unavailable.";
  const aiSummary = await summarizeTranscript({
    transcript,
    fallbackOutcome,
    fallbackSummary,
  });

  const derived = {
    outcome: aiSummary.outcome,
    summary: aiSummary.summary,
    nextAction: aiSummary.nextAction,
    callId: text(smartflo.callId, text(sessionData.callId)),
    durationSec: intValue(smartflo.durationSec, intValue(sessionData.durationSec, 0)),
    recordingUrl: text(smartflo.recordingUrl, text(sessionData.recordingUrl)),
    recordingFileName: text(
      smartflo.recordingFileName,
      text(sessionData.recordingFileName)
    ),
  };
  const crmResult = await upsertCrmCallLog({
    sessionId: sessionRef.id,
    sessionData,
    derived,
  });
  await sessionRef.set(
    {
      status: "COMPLETED",
      outcome: derived.outcome,
      summary: derived.summary,
      nextAction: derived.nextAction,
      callId: derived.callId || null,
      durationSec: derived.durationSec,
      recordingUrl: derived.recordingUrl || null,
      recordingFileName: derived.recordingFileName || null,
      smartfloStatus: smartflo.status || null,
      smartfloDisposition: smartflo.disposition || null,
      transcript: transcript || null,
      crmLogId: crmResult ? crmResult.logId : null,
      finalizedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true }
  );
  return { derived, crmResult };
}

async function findSessionRef({ sessionId = "", callId = "" }) {
  const cleanSessionId = text(sessionId);
  if (cleanSessionId) {
    const ref = db.collection("ai_calling_sessions").doc(cleanSessionId);
    const snap = await ref.get();
    if (snap.exists) {
      return { ref, data: snap.data() || {} };
    }
  }
  const cleanCallId = text(callId);
  if (!cleanCallId) {
    return null;
  }
  const query = await db
    .collection("ai_calling_sessions")
    .where("callId", "==", cleanCallId)
    .limit(1)
    .get();
  if (query.empty) {
    return null;
  }
  return {
    ref: query.docs[0].ref,
    data: query.docs[0].data() || {},
  };
}

exports.startSmartfloAiCall = onRequest(
  { region: "asia-south1", timeoutSeconds: 60 },
  async (req, res) => {
    if (applyCors(req, res) || !ensurePost(req, res) || !ensureAgentApiKey(req, res)) {
      return;
    }
    const payload = jsonBody(req);
    const leadId = text(payload.leadId);
    const customerName = text(payload.customerName, leadId || "Customer");
    const customerNumber = text(payload.customerNumber);
    const agentNumber = text(payload.agentNumber);
    const callerId = text(payload.callerId);
    const agentUid = text(payload.agentUid, "ai-agent");
    const agentName = text(payload.agentName, "AI Agent");
    const obType = text(payload.obType, "ALL");
    const status = text(payload.status, "NEW");
    const priority = text(payload.priority, "MEDIUM");

    if (!leadId || !customerNumber || !agentNumber) {
      res.status(400).json({
        success: false,
        message: "leadId, customerNumber aur agentNumber required hain.",
      });
      return;
    }

    const smartfloEndpoint = parseUrl(
      payload.smartfloClickToCallUrl,
      text(process.env.SMARTFLO_CLICK_TO_CALL_URL, DEFAULT_SMARTFLO_CLICK_TO_CALL_URL)
    );
    const smartfloAuthToken = text(
      payload.smartfloAuthToken,
      text(process.env.SMARTFLO_AUTH_TOKEN)
    );
    const smartfloAuthHeaderName = text(
      payload.smartfloAuthHeaderName,
      text(process.env.SMARTFLO_AUTH_HEADER_NAME, "Authorization")
    );
    const smartfloExtraHeaders =
      payload.smartfloExtraHeaders && typeof payload.smartfloExtraHeaders === "object"
        ? payload.smartfloExtraHeaders
        : {};
    const smartfloExtraPayload =
      payload.smartfloExtraPayload && typeof payload.smartfloExtraPayload === "object"
        ? payload.smartfloExtraPayload
        : {};

    const agentPlan = await buildAgentPlan({
      customerName,
      status,
      priority,
      obType,
    });

    const smartfloResult = await initiateSmartfloCall({
      endpoint: smartfloEndpoint,
      authToken: smartfloAuthToken,
      authHeaderName: smartfloAuthHeaderName,
      extraHeaders: smartfloExtraHeaders,
      extraPayload: smartfloExtraPayload,
      agentNumber,
      customerNumber,
      callerId,
    });

    const sessionRef = db.collection("ai_calling_sessions").doc();
    await sessionRef.set(
      {
        sessionId: sessionRef.id,
        leadId,
        customerName,
        customerNumber,
        agentUid,
        agentName,
        agentNumber,
        callerId: callerId || null,
        obType,
        statusContext: status,
        priorityContext: priority,
        status: smartfloResult.success ? "CALL_INITIATED" : "CALL_INIT_FAILED",
        message: smartfloResult.message,
        callId: text(smartfloResult.callId),
        smartfloStatusCode: smartfloResult.statusCode,
        smartfloResponseBody: smartfloResult.responseBody || null,
        smartfloAttemptedPayload: smartfloResult.attemptedPayload || null,
        smartfloClickToCallUrl: smartfloEndpoint,
        smartfloCallRecordsUrl: text(
          payload.smartfloCallRecordsUrl,
          text(process.env.SMARTFLO_CALL_RECORDS_URL, DEFAULT_SMARTFLO_CALL_RECORDS_URL)
        ),
        smartfloRecordingsUrl: text(
          payload.smartfloRecordingsUrl,
          text(process.env.SMARTFLO_RECORDINGS_URL, DEFAULT_SMARTFLO_RECORDINGS_URL)
        ),
        smartfloAuthToken,
        smartfloAuthHeaderName,
        smartfloExtraHeaders,
        smartfloExtraPayload,
        agentPlan,
        source: "SMARTFLO_AI_PHASE1",
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );

    if (!smartfloResult.success) {
      res.status(502).json({
        success: false,
        message: smartfloResult.message,
        statusCode: smartfloResult.statusCode || null,
        sessionId: sessionRef.id,
      });
      return;
    }

    res.status(200).json({
      success: true,
      message: "AI phase-1 call initiated.",
      sessionId: sessionRef.id,
      callId: text(smartfloResult.callId),
      agentPlan,
    });
  }
);

exports.smartfloAiWebhook = onRequest(
  { region: "asia-south1", timeoutSeconds: 60 },
  async (req, res) => {
    if (applyCors(req, res) || !ensurePost(req, res) || !ensureWebhookSecret(req, res)) {
      return;
    }
    const payload = jsonBody(req);
    const callId = text(payload.call_id, text(payload.callId, text(payload.id)));
    const sessionId = text(payload.sessionId);
    const session = await findSessionRef({ sessionId, callId });
    if (!session) {
      res.status(202).json({
        success: true,
        message: "Webhook received; session not found yet.",
      });
      return;
    }

    const eventToken = text(
      payload.event,
      text(payload.status, text(payload.call_status, "event"))
    )
      .toLowerCase()
      .replace(/\s+/g, "_");
    const sessionRef = session.ref;
    const mergedSession = { ...session.data, ...(payload.sessionData || {}) };
    const eventRef = sessionRef.collection("events").doc();
    await eventRef.set({
      eventId: eventRef.id,
      event: eventToken,
      callId: callId || text(session.data.callId),
      payload,
      createdAt: FieldValue.serverTimestamp(),
    });

    await sessionRef.set(
      {
        updatedAt: FieldValue.serverTimestamp(),
        status: "WEBHOOK_RECEIVED",
        lastWebhookEvent: eventToken,
        callId: callId || text(session.data.callId) || null,
        lastTranscript: text(payload.transcript, text(payload.conversation)) || null,
      },
      { merge: true }
    );

    const shouldFinalize = [
      "completed",
      "ended",
      "hangup",
      "disconnected",
      "call_completed",
    ].some((token) => eventToken.includes(token));

    if (!shouldFinalize) {
      res.status(200).json({ success: true, message: "Webhook event saved." });
      return;
    }

    try {
      const result = await finalizeSession({
        sessionRef,
        sessionData: mergedSession,
        webhookPayload: payload,
      });
      res.status(200).json({
        success: true,
        message: "Session finalized from webhook.",
        outcome: result.derived.outcome,
      });
    } catch (e) {
      logger.error("Finalize from webhook failed", e);
      await sessionRef.set(
        {
          status: "FINALIZE_FAILED",
          finalizeError: maskError(e),
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
      res.status(500).json({
        success: false,
        message: maskError(e),
      });
    }
  }
);

exports.syncSmartfloAiSession = onRequest(
  { region: "asia-south1", timeoutSeconds: 90 },
  async (req, res) => {
    if (applyCors(req, res) || !ensurePost(req, res) || !ensureAgentApiKey(req, res)) {
      return;
    }
    const payload = jsonBody(req);
    const sessionId = text(payload.sessionId);
    const callId = text(payload.callId);
    const found = await findSessionRef({ sessionId, callId });
    if (!found) {
      res.status(404).json({
        success: false,
        message: "Session not found.",
      });
      return;
    }
    try {
      const result = await finalizeSession({
        sessionRef: found.ref,
        sessionData: found.data,
        webhookPayload: payload,
      });
      res.status(200).json({
        success: true,
        message: "Session synced.",
        sessionId: found.ref.id,
        outcome: result.derived.outcome,
        crmLogId: result.crmResult ? result.crmResult.logId : "",
      });
    } catch (e) {
      logger.error("Manual sync failed", e);
      res.status(500).json({
        success: false,
        message: maskError(e),
      });
    }
  }
);

exports.pushUserNotification = onDocumentCreated(
  { document: "user_notifications/{notificationId}", region: "asia-south1" },
  async (event) => {
    const snap = event.data;
    if (!snap) {
      return;
    }
    const payload = snap.data() || {};
    const userId = text(payload.userId);
    const title = text(payload.title);
    const body = text(payload.body);
    if (!userId || !title) {
      return;
    }

    try {
      const userSnap = await db.collection("users").doc(userId).get();
      if (!userSnap.exists) {
        await snap.ref.set(
          {
            pushStatus: "SKIPPED_USER_NOT_FOUND",
            pushUpdatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
        return;
      }

      const userData = userSnap.data() || {};
      const tokens = stringList([
        ...stringList(userData.fcmTokens),
        text(userData.fcmToken),
      ]).slice(0, 500);
      if (!tokens.length) {
        await snap.ref.set(
          {
            pushStatus: "SKIPPED_NO_TOKEN",
            pushUpdatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
        return;
      }

      const result = await admin.messaging().sendEachForMulticast({
        tokens,
        notification: {
          title,
          body: body || "-",
        },
        android: {
          priority: "high",
        },
        apns: {
          headers: {
            "apns-priority": "10",
          },
          payload: {
            aps: {
              sound: "default",
            },
          },
        },
        data: {
          notificationId: snap.id,
          type: text(payload.type, "INFO"),
          ...compactMessagingData(payload.data),
        },
      });

      const invalidTokens = [];
      result.responses.forEach((response, index) => {
        if (response.success) {
          return;
        }
        const code = text(response.error && response.error.code);
        if (isInvalidFcmTokenCode(code)) {
          invalidTokens.push(tokens[index]);
        }
      });

      if (invalidTokens.length) {
        await db.collection("users").doc(userId).set(
          {
            fcmTokens: FieldValue.arrayRemove(...invalidTokens),
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      }

      await snap.ref.set(
        {
          pushStatus: result.failureCount > 0 ? "PARTIAL" : "SENT",
          pushSuccessCount: result.successCount,
          pushFailureCount: result.failureCount,
          pushUpdatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
    } catch (error) {
      logger.error("Push user notification failed", error);
      await snap.ref.set(
        {
          pushStatus: "FAILED",
          pushError: maskError(error),
          pushUpdatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
    }
  }
);
