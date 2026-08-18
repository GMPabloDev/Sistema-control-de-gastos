import { describe, expect, test } from 'bun:test';
import { getPreviousEquivalentPeriod } from './report-period';

describe('getPreviousEquivalentPeriod', () => {
	test('returns the immediately preceding range with the same inclusive duration', () => {
		expect(
			getPreviousEquivalentPeriod({ startDate: '2026-08-01', endDate: '2026-08-18' })
		).toEqual({ startDate: '2026-07-14', endDate: '2026-07-31' });
	});

	test('crosses the year boundary without changing the duration', () => {
		expect(
			getPreviousEquivalentPeriod({ startDate: '2026-01-01', endDate: '2026-01-31' })
		).toEqual({ startDate: '2025-12-01', endDate: '2025-12-31' });
	});

	test('handles a one-day period', () => {
		expect(
			getPreviousEquivalentPeriod({ startDate: '2026-03-01', endDate: '2026-03-01' })
		).toEqual({ startDate: '2026-02-28', endDate: '2026-02-28' });
	});

	test('handles leap-year dates using calendar days', () => {
		expect(
			getPreviousEquivalentPeriod({ startDate: '2024-03-01', endDate: '2024-03-02' })
		).toEqual({ startDate: '2024-02-28', endDate: '2024-02-29' });
	});
});
