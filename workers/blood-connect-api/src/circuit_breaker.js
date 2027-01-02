/**
 * Lightweight per-isolate circuit breaker for outbound service calls (FCM, Turnstile, etc.).
 * Transitions: CLOSED -> OPEN (after threshold failures) -> HALF_OPEN (single probe after cooldown) -> CLOSED.
 */
export class CircuitBreaker {
  constructor({ failureThreshold = 5, resetTimeoutMs = 30_000, nowFn = () => Date.now() } = {}) {
    this.failureThreshold = failureThreshold;
    this.resetTimeoutMs = resetTimeoutMs;
    this.nowFn = nowFn;
    this.state = 'CLOSED';
    this.failures = 0;
    this.openedAt = 0;
    this.halfOpenInFlight = false;
  }

  canRequest() {
    if (this.state === 'CLOSED') return true;
    if (this.state === 'OPEN' && this.nowFn() - this.openedAt >= this.resetTimeoutMs) {
      this.state = 'HALF_OPEN';
      this.halfOpenInFlight = true;
      return true;
    }
    if (this.state === 'HALF_OPEN' && !this.halfOpenInFlight) {
      this.halfOpenInFlight = true;
      return true;
    }
    return false;
  }

  recordSuccess() {
    this.failures = 0;
    this.openedAt = 0;
    this.halfOpenInFlight = false;
    this.state = 'CLOSED';
  }

  recordFailure() {
    this.failures += 1;
    this.halfOpenInFlight = false;
    if (this.state === 'HALF_OPEN' || this.failures >= this.failureThreshold) {
      this.state = 'OPEN';
      this.openedAt = this.nowFn();
    }
  }
}

export const fcmCircuitBreaker = new CircuitBreaker({ failureThreshold: 5, resetTimeoutMs: 30_000 });
