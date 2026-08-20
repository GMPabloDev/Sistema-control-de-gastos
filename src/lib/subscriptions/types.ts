import type { Currency } from '$lib/accounts/types';

export const subscriptionPeriodStatuses = ['generated', 'failed', 'skipped'] as const;
export type SubscriptionPeriodStatus = (typeof subscriptionPeriodStatuses)[number];

export const upcomingSubscriptionStatuses = ['upcoming', 'failed'] as const;
export type UpcomingSubscriptionStatus = (typeof upcomingSubscriptionStatuses)[number];

export type DecimalAmount = string;

export type Subscription = {
	id: number;
	user_id: string;
	name: string;
	account_id: number;
	category_id: number;
	category_type: 'expense';
	payment_channel_id: number | null;
	amount: DecimalAmount;
	billing_day: number;
	first_charge_on: string;
	next_charge_on: string | null;
	cancelled_at: string | null;
	created_at: string;
};

export type SubscriptionInput = {
	name: string;
	accountId: number;
	categoryId: number;
	paymentChannelId: number | null;
	amount: DecimalAmount;
	billingDay: number;
	firstChargeOn: string;
};

export type SubscriptionPeriod = {
	id: number;
	user_id: string;
	subscription_id: number;
	period_month: string;
	due_on: string;
	status: SubscriptionPeriodStatus;
	snapshot_name: string;
	snapshot_account_id: number;
	snapshot_category_id: number;
	snapshot_category_type: 'expense';
	snapshot_payment_channel_id: number | null;
	snapshot_amount: DecimalAmount;
	attempt_count: number;
	failure_code: string | null;
	last_attempted_at: string;
	generated_at: string | null;
	resolved_at: string | null;
	created_at: string;
};

export type UpcomingSubscription = {
	subscription_id: number;
	period_id: number | null;
	name: string;
	due_on: string;
	amount: DecimalAmount;
	currency: Currency;
	account_name: string;
	status: UpcomingSubscriptionStatus;
	failure_code: string | null;
};

export type UpcomingSubscriptionSummary = {
	currency: Currency;
	amount: DecimalAmount;
	count: number;
};

export type SubscriptionServiceResult<T> = {
	data: T | null;
	error: string | null;
};
