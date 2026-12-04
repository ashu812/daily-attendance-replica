import { DurableObject } from 'cloudflare:workers';
import { authResponse, isPilotRoute } from './auth.mjs';
import { createHostedPilot, hostedRequest } from './hosted_auth.mjs';

export class PilotAuthentication extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.handle = createHostedPilot({
      sql: ctx.storage.sql,
      clientId: env.TRUECALLER_ANDROID_CLIENT_ID,
      testerHmacKey: env.DAILY_ATTENDANCE_TESTER_HMAC_KEY,
      testerFingerprints: env.DAILY_ATTENDANCE_TESTER_FINGERPRINTS,
    });
  }

  fetch(request) {
    return this.handle(hostedRequest(request));
  }
}

export default {
  async fetch(request, env) {
    if (new URL(request.url).protocol !== 'https:') {
      return authResponse(426, { error: 'https_required' });
    }
    const { method, path } = hostedRequest(request);
    if (!isPilotRoute(method, path)) return authResponse(404, { error: 'not_found' });
    if (method === 'POST' && path === '/auth/start') {
      const key = request.headers.get('CF-Connecting-IP') ?? 'unknown';
      const { success } = await env.AUTH_START_LIMITER.limit({ key });
      if (!success) return authResponse(429, { error: 'try_again' });
    }
    const id = env.PILOT_AUTH.idFromName('pilot-authentication-v1');
    return env.PILOT_AUTH.get(id).fetch(request);
  },
};
