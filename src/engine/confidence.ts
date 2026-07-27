/**
 * The signal contract (ADR-003).
 *
 * Every signal is a pure function over a prefetched context and returns one of
 * these. Raw `value` is persisted so scoring can be re-run when weights change,
 * without new API calls.
 */
export type Confidence = 'high' | 'medium' | 'low' | 'unavailable';

export interface SignalResult {
  /** Stable identifier, e.g. `test_tampering`. */
  id: string;
  /** Raw observation, persisted for re-scoring. */
  value: unknown;
  /** Normalised contribution in [-1, 1]; negative is concerning. */
  contribution: number;
  confidence: Confidence;
  /** Human-readable, shown to the maintainer verbatim. */
  explanation: string;
}

const MULTIPLIER: Record<Confidence, number> = {
  high: 1,
  medium: 0.6,
  low: 0.3,
  unavailable: 0,
};

/**
 * How much a signal's contribution counts, given its confidence.
 *
 * An `unavailable` signal contributes exactly zero: a missing signal is
 * neutral, never negative (design principle 2). These multipliers are a
 * starting point to be replaced by measurement in the Sprint 5 validation pass.
 */
export function confidenceMultiplier(confidence: Confidence): number {
  return MULTIPLIER[confidence];
}
