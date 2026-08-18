import { reportPresets, type ReportPeriod, type ReportPreset } from './types';

type ReportPeriodResult = {
	data: ReportPeriod | null;
	error: string | null;
};

export function getReportPeriod(preset: ReportPreset, referenceDate = new Date()): ReportPeriod {
	const year = referenceDate.getFullYear();
	const month = referenceDate.getMonth();
	const today = formatLocalDate(referenceDate);

	if (preset === 'previous-month') {
		return {
			startDate: formatLocalDate(new Date(year, month - 1, 1)),
			endDate: formatLocalDate(new Date(year, month, 0))
		};
	}

	if (preset === 'current-year') {
		return {
			startDate: `${year}-01-01`,
			endDate: today
		};
	}

	return {
		startDate: `${year}-${String(month + 1).padStart(2, '0')}-01`,
		endDate: today
	};
}

export function getPreviousEquivalentPeriod(period: ReportPeriod): ReportPeriod {
	const currentStart = parseLocalDate(period.startDate);
	const currentEnd = parseLocalDate(period.endDate);
	const durationDays = getCalendarDayDifference(currentStart, currentEnd) + 1;
	const previousEnd = addLocalDays(currentStart, -1);
	const previousStart = addLocalDays(previousEnd, 1 - durationDays);

	return {
		startDate: formatLocalDate(previousStart),
		endDate: formatLocalDate(previousEnd)
	};
}

export function createCustomReportPeriod(startDate: string, endDate: string): ReportPeriodResult {
	const period = { startDate, endDate };
	const error = validateReportPeriod(period);
	return error ? { data: null, error } : { data: period, error: null };
}

export function validateReportPeriod(period: ReportPeriod, referenceDate = new Date()): string | null {
	if (!isValidIsoDate(period.startDate) || !isValidIsoDate(period.endDate)) {
		return 'Ingresá un rango de fechas válido.';
	}

	if (period.startDate > period.endDate) {
		return 'La fecha inicial no puede ser posterior a la fecha final.';
	}

	if (period.endDate > formatLocalDate(referenceDate)) {
		return 'La fecha final no puede ser futura.';
	}

	return null;
}

export function isReportPreset(value: string): value is ReportPreset {
	return reportPresets.includes(value as ReportPreset);
}

export function getTodayIsoDate(referenceDate = new Date()): string {
	return formatLocalDate(referenceDate);
}

function isValidIsoDate(value: string): boolean {
	if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;

	const parsed = new Date(`${value}T00:00:00Z`);
	return !Number.isNaN(parsed.valueOf()) && parsed.toISOString().slice(0, 10) === value;
}

function parseLocalDate(value: string): Date {
	const [year, month, day] = value.split('-').map(Number);
	return new Date(year, month - 1, day);
}

function addLocalDays(date: Date, days: number): Date {
	const result = new Date(date);
	result.setDate(result.getDate() + days);
	return result;
}

function getCalendarDayDifference(start: Date, end: Date): number {
	const startUtc = Date.UTC(start.getFullYear(), start.getMonth(), start.getDate());
	const endUtc = Date.UTC(end.getFullYear(), end.getMonth(), end.getDate());
	return Math.round((endUtc - startUtc) / 86_400_000);
}

function formatLocalDate(date: Date): string {
	const year = date.getFullYear();
	const month = String(date.getMonth() + 1).padStart(2, '0');
	const day = String(date.getDate()).padStart(2, '0');
	return `${year}-${month}-${day}`;
}
