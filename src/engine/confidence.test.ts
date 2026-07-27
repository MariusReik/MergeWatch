import { describe, expect, it } from 'vitest';
import { confidenceMultiplier } from './confidence.js';

describe('confidenceMultiplier', () => {
  it('down-weights lower confidence monotonically', () => {
    expect(confidenceMultiplier('high')).toBe(1);
    expect(confidenceMultiplier('medium')).toBe(0.6);
    expect(confidenceMultiplier('low')).toBe(0.3);
  });

  it('treats an unavailable signal as neutral, never negative', () => {
    // Design principle 2: a missing signal must not lower a score.
    expect(confidenceMultiplier('unavailable')).toBe(0);
  });
});
