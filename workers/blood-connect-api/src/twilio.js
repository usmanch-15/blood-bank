function base64(bytes) {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return globalThis.btoa(binary);
}

function constantTimeEqual(left, right) {
  if (typeof left !== 'string' || typeof right !== 'string' || left.length !== right.length) {
    return false;
  }
  let difference = 0;
  for (let index = 0; index < left.length; index++) {
    difference |= left.charCodeAt(index) ^ right.charCodeAt(index);
  }
  return difference === 0;
}

export async function twilioSignature(url, parameters, authToken) {
  const canonical = [...parameters.entries()]
    .sort(([left], [right]) => (left < right ? -1 : left > right ? 1 : 0))
    .reduce((value, [key, item]) => value + key + item, url);
  const key = await globalThis.crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(authToken),
    { name: 'HMAC', hash: 'SHA-1' },
    false,
    ['sign'],
  );
  const digest = await globalThis.crypto.subtle.sign(
    'HMAC',
    key,
    new TextEncoder().encode(canonical),
  );
  return base64(new Uint8Array(digest));
}

export async function hasValidTwilioSignature(request, parameters, env) {
  if (!env.TWILIO_AUTH_TOKEN || !env.TWILIO_WEBHOOK_BASE_URL) return false;
  const base = new URL(env.TWILIO_WEBHOOK_BASE_URL);
  if (base.protocol !== 'https:' && env.ENVIRONMENT !== 'local') return false;
  if (base.pathname !== '/' || base.search || base.hash) return false;
  const requestUrl = new URL(request.url);
  const canonicalUrl = `${base.origin}${requestUrl.pathname}${requestUrl.search}`;
  const expected = await twilioSignature(canonicalUrl, parameters, env.TWILIO_AUTH_TOKEN);
  return constantTimeEqual(request.headers.get('X-Twilio-Signature'), expected);
}

function workerUrl(env, pathname, query = {}) {
  if (!env.TWILIO_WEBHOOK_BASE_URL) throw new Error('Twilio webhook URL is not configured.');
  const base = new URL(env.TWILIO_WEBHOOK_BASE_URL);
  if (base.protocol !== 'https:' && env.ENVIRONMENT !== 'local') {
    throw new Error('Twilio webhook URL must use HTTPS.');
  }
  const url = new URL(pathname, base);
  for (const [key, value] of Object.entries(query)) url.searchParams.set(key, value);
  return url.toString();
}

function credentials(env) {
  const { TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_FROM_NUMBER } = env;
  if (!TWILIO_ACCOUNT_SID || !TWILIO_AUTH_TOKEN || !TWILIO_FROM_NUMBER) {
    throw new Error('Twilio Voice credentials are not configured.');
  }
  return { TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_FROM_NUMBER };
}

async function twilioPost(env, path, parameters) {
  const { TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN } = credentials(env);
  const response = await globalThis.fetch(
    `https://api.twilio.com/2010-04-01/Accounts/${encodeURIComponent(TWILIO_ACCOUNT_SID)}/${path}`,
    {
      method: 'POST',
      headers: {
        authorization: `Basic ${globalThis.btoa(`${TWILIO_ACCOUNT_SID}:${TWILIO_AUTH_TOKEN}`)}`,
        'content-type': 'application/x-www-form-urlencoded',
      },
      body: parameters instanceof URLSearchParams
        ? parameters
        : new URLSearchParams(parameters),
    },
  );
  if (!response.ok) throw new Error(`Twilio request failed (${response.status}).`);
  return response.json();
}

export async function startSosVoiceCall(env, { sosId, donorId, phoneNumber }) {
  const { TWILIO_FROM_NUMBER } = credentials(env);
  const callback = { sosId, donorId };
  const parameters = new URLSearchParams({
    To: phoneNumber,
    From: TWILIO_FROM_NUMBER,
    Url: workerUrl(env, '/twilio/voice', callback),
    Method: 'POST',
    StatusCallback: workerUrl(env, '/twilio/status', callback),
    StatusCallbackMethod: 'POST',
  });
  for (const event of ['initiated', 'ringing', 'answered', 'completed']) {
    parameters.append('StatusCallbackEvent', event);
  }
  return twilioPost(env, 'Calls.json', parameters);
}

export async function sendSosSms(env, { phoneNumber, bloodGroup }) {
  const { TWILIO_FROM_NUMBER } = credentials(env);
  return twilioPost(env, 'Messages.json', {
    To: phoneNumber,
    From: TWILIO_FROM_NUMBER,
    Body: `Urgent ${bloodGroup} blood request nearby. Open Blood Connect to respond.`,
  });
}

export function voicePrompt(env, sosId, donorId) {
  const action = workerUrl(env, '/twilio/voice/response', { sosId, donorId })
    .replaceAll('&', '&amp;');
  return `<?xml version="1.0" encoding="UTF-8"?><Response><Gather action="${action}" method="POST" numDigits="1" timeout="8"><Say>An urgent blood donation request is nearby. Press 1 to accept.</Say></Gather><Hangup/></Response>`;
}

export function voiceAcknowledgement(accepted) {
  const message = accepted
    ? 'Thank you. Your response has been recorded.'
    : 'Your response was not accepted.';
  return `<?xml version="1.0" encoding="UTF-8"?><Response><Say>${message}</Say><Hangup/></Response>`;
}
